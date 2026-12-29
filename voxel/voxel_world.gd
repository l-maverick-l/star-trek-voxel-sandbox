class_name VoxelWorld
extends Node3D
## Streaming Procedural Star Trek Planet Manager (supports all 57 canonical planets).
## Handles terrain generation, starter Starfleet outpost, Forward+ Volumetric Fog,
## day/night sky cycle, peaceful native creatures, friendly outpost NPCs, and 1/8 chiseling.

signal planet_changed(planet_def: Dictionary)
signal status_message(msg: String)

const LOAD_RADIUS := 3 # 7x7 chunks = 112m x 112m live area around player
const CHUNKS_PER_FRAME := 2

var current_planet: Dictionary = {}
var chunks: Dictionary = {} # Vector2i -> VoxelChunk
var _pending_coords: Array[Vector2i] = []
var _noise_h: FastNoiseLite
var _noise_detail: FastNoiseLite
var _noise_ore: FastNoiseLite

var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _sky_mat: ProceduralSkyMaterial
var _celestial_sky: CelestialSky
var _entities_root: Node3D
var _creatures: Array[Dictionary] = []
var _npcs: Array[Dictionary] = []

var time_of_day: float = 0.34 # 0..1 (0.25=dawn, 0.5=noon, 0.75=dusk, 0.0=midnight)
var day_speed: float = 0.0025
var _last_player_chunk: Vector2i = Vector2i(99999, 99999)
var _spawn_y: float = 14.0


func _ready() -> void:
	_setup_atmosphere()
	_entities_root = Node3D.new()
	_entities_root.name = "WorldEntities"
	add_child(_entities_root)
	beam_to_planet(GameState.current_planet_id)


func _process(delta: float) -> void:
	# Smooth day/night sky cycle
	time_of_day = fposmod(time_of_day + delta * day_speed, 1.0)
	_update_day_night()

	# Stream pending chunks smoothly without stuttering
	var built := 0
	while _pending_coords.size() > 0 and built < CHUNKS_PER_FRAME:
		var cc: Vector2i = _pending_coords.pop_front()
		if not chunks.has(cc):
			_create_chunk(cc)
			built += 1

	# Rebuild any dirty chunks (from player placing/breaking/chiseling)
	for cc in chunks.keys():
		var ch: VoxelChunk = chunks[cc]
		if ch.is_dirty:
			ch.rebuild_mesh(self)

	_tick_peaceful_life(delta)


func _setup_atmosphere() -> void:
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = _sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.68
	env.glow_enabled = true
	env.glow_intensity = 0.80
	env.glow_bloom = 0.25
	env.ssao_enabled = true
	# Layered atmospheric haze: aerial-perspective distance fog + Volumetric Fog god-rays!
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.011
	env.fog_aerial_perspective = 0.65
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.018
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_length = 96.0
	_env.environment = env
	add_child(_env)

	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.light_energy = 1.45
	add_child(_sun)

	_celestial_sky = CelestialSky.new()
	_celestial_sky.name = "CelestialSky"
	add_child(_celestial_sky)


func beam_to_planet(planet_id: String) -> void:
	var pdef: Dictionary = AssetCatalog.planets_by_id.get(planet_id, {})
	if pdef.is_empty() and AssetCatalog.planets.size() > 0:
		pdef = AssetCatalog.planets[0]
	current_planet = pdef
	GameState.current_planet_id = String(pdef.get("id", "earth"))

	# Clear previous planet chunks & entities
	for cc in chunks.keys():
		(chunks[cc] as Node).queue_free()
	chunks.clear()
	_pending_coords.clear()
	for child in _entities_root.get_children():
		child.queue_free()
	_creatures.clear()
	_npcs.clear()
	_last_player_chunk = Vector2i(99999, 99999)

	# Seed deterministic FastNoiseLite generators from planet ID
	var pseed: int = absi(hash(GameState.current_planet_id)) + GameState.world_seed
	_noise_h = FastNoiseLite.new()
	_noise_h.seed = pseed
	_noise_h.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_h.frequency = 0.018
	_noise_h.fractal_octaves = 4

	_noise_detail = FastNoiseLite.new()
	_noise_detail.seed = pseed + 137
	_noise_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_detail.frequency = 0.09

	_noise_ore = FastNoiseLite.new()
	_noise_ore.seed = pseed + 911
	_noise_ore.noise_type = FastNoiseLite.TYPE_CELLULAR
	_noise_ore.frequency = 0.14

	# Apply planet atmosphere & Volumetric Fog
	var env_cfg: Dictionary = pdef.get("environment", {})
	_sky_mat.sky_top_color = Color(String(env_cfg.get("sky_top", "#2563eb")))
	_sky_mat.sky_horizon_color = Color(String(env_cfg.get("sky_bot", "#e0f2fe")))
	_sky_mat.ground_horizon_color = Color(String(env_cfg.get("sky_mid", "#7dd3fc")))
	_sky_mat.ground_bottom_color = Color(String(env_cfg.get("sky_top", "#1e3a5f"))).darkened(0.6)
	var fog_col := Color(String(env_cfg.get("fog_hex", "#b6d8f2")))
	_env.environment.fog_light_color = fog_col
	_env.environment.fog_density = clampf(float(env_cfg.get("fog_density", 0.0014)) * 7.2, 0.006, 0.018)
	_env.environment.volumetric_fog_albedo = fog_col
	_env.environment.volumetric_fog_density = clampf(float(env_cfg.get("fog_density", 0.0014)) * 11.0, 0.010, 0.032)
	_sun.light_color = Color(String(env_cfg.get("sun_color", "#fff4db")))

	# Build center 3x3 chunks synchronously so player spawns immediately onto solid ground
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			_create_chunk(Vector2i(dx, dz), false)

	_build_starter_outpost()

	for cc in chunks.keys():
		(chunks[cc] as VoxelChunk).rebuild_mesh(self)

	_spawn_peaceful_life()
	if _celestial_sky != null:
		_celestial_sky.build_for_planet(current_planet)
	planet_changed.emit(current_planet)
	status_message.emit("Transporter lock complete: %s (%.2fg)" % [String(pdef.get("name", "")), get_gravity_g()])


func get_gravity_g() -> float:
	var env_cfg: Dictionary = current_planet.get("environment", {})
	return clampf(float(env_cfg.get("gravity_g", 1.0)), 0.35, 1.6)


func get_spawn_position() -> Vector3:
	return Vector3(2.5, _spawn_y + 1.4, 2.5)


func update_player_position(world_pos: Vector3) -> void:
	if _celestial_sky != null:
		_celestial_sky.position = Vector3(world_pos.x, 0.0, world_pos.z)
	var pc := Vector2i(floori(world_pos.x / float(VoxelChunk.W)), floori(world_pos.z / float(VoxelChunk.D)))
	if pc == _last_player_chunk:
		return
	_last_player_chunk = pc
	_pending_coords.clear()

	# Unload distant chunks
	var to_unload: Array[Vector2i] = []
	for cc in chunks.keys():
		if maxi(abs(cc.x - pc.x), abs(cc.y - pc.y)) > LOAD_RADIUS + 2:
			to_unload.append(cc)
	for cc in to_unload:
		(chunks[cc] as Node).queue_free()
		chunks.erase(cc)

	# Queue nearby chunks sorted nearest-first
	var wanted: Array[Vector2i] = []
	for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var c := Vector2i(pc.x + dx, pc.y + dz)
			if not chunks.has(c):
				wanted.append(c)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(pc) < b.distance_squared_to(pc)
	)
	_pending_coords = wanted


func _terrain_height(wx: int, wz: int) -> int:
	# Flatten gently around the starter outpost pad at (0..7, 0..7)
	var dist_outpost := Vector2(wx - 3.0, wz - 3.0).length()
	var n := _noise_h.get_noise_2d(float(wx), float(wz))
	var d := _noise_detail.get_noise_2d(float(wx), float(wz)) * 2.0
	var raw_h := 11.0 + n * 8.5 + d
	if dist_outpost < 10.0:
		var t := clampf((dist_outpost - 5.0) / 5.0, 0.0, 1.0)
		raw_h = lerpf(11.0, raw_h, t)
	return clampi(int(round(raw_h)), 3, VoxelChunk.H - 6)


func _create_chunk(cc: Vector2i, build_now: bool = true) -> void:
	var ch := VoxelChunk.new()
	ch.chunk_coord = cc
	ch.position = Vector3(cc.x * VoxelChunk.W, 0, cc.y * VoxelChunk.D)
	add_child(ch)
	chunks[cc] = ch

	var pal: Dictionary = current_planet.get("block_palette", {})
	var b_surf := String(pal.get("surface", "earth_grass"))
	var b_sub := String(pal.get("subsurface", "earth_soil"))
	var b_rock := String(pal.get("rock", "earth_stone"))
	var b_liq := String(pal.get("liquid", "earth_water"))
	var b_flora := String(pal.get("flora", "earth_leaves"))
	var b_ore := String(pal.get("scannable_mineral", "ore_dilithium"))
	var b_arch := String(pal.get("architecture", "sf_tng_hull"))

	var base_x := cc.x * VoxelChunk.W
	var base_z := cc.y * VoxelChunk.D
	var water_level := 8

	for lz in range(VoxelChunk.D):
		for lx in range(VoxelChunk.W):
			var wx := base_x + lx
			var wz := base_z + lz
			var h := _terrain_height(wx, wz)

			for ly in range(h + 1):
				var bid := b_rock
				if ly == h:
					bid = b_surf if h >= water_level else b_sub
				elif ly >= h - 2:
					bid = b_sub
				else:
					# Exposed scannable mineral veins in cliff faces & underground
					if _noise_ore.get_noise_3d(float(wx), float(ly), float(wz)) > 0.42:
						bid = b_ore
				ch.set_macro(lx, ly, lz, bid)

			# Fill valleys below water_level with planet liquid (water / lava / silver-blood / morphogenic gold!)
			if h < water_level:
				for ly in range(h + 1, water_level + 1):
					ch.set_macro(lx, ly, lz, b_liq)

			# Deterministic alien flora / crystal spires / mineral outcrops outside the outpost pad
			var dist_outpost := Vector2(wx - 3.0, wz - 3.0).length()
			if dist_outpost > 9.0 and h >= water_level and lx >= 2 and lx <= 13 and lz >= 2 and lz <= 13:
				var hsh: int = absi(hash(Vector3i(wx, h, wz))) % 100
				if hsh == 7:
					# Alien tree / spire
					var trunk_h: int = 3 + (absi(hash(wx * 31 + wz)) % 3)
					var trunk_blk := "earth_wood" if b_surf == "earth_grass" else b_arch
					for ty in range(1, trunk_h + 1):
						ch.set_macro(lx, h + ty, lz, trunk_blk)
					for fy in range(trunk_h, trunk_h + 2):
						for fz in range(-1, 2):
							for fx in range(-1, 2):
								if fy == trunk_h + 1 and abs(fx) + abs(fz) > 1:
									continue
								ch.set_macro(lx + fx, h + fy, lz + fz, b_flora)
				elif hsh == 42:
					# Glowing scannable mineral outcrop
					ch.set_macro(lx, h + 1, lz, b_ore)
					if (wx + wz) % 2 == 0:
						ch.set_macro(lx, h + 2, lz, b_ore)

	if build_now:
		ch.rebuild_mesh(self)
		# Mark adjacent chunks dirty so chunk-border faces cull seamlessly
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = cc + dir
			if chunks.has(nb):
				(chunks[nb] as VoxelChunk).is_dirty = true


func _build_starter_outpost() -> void:
	## Places a cozy Starfleet Transporter Pad & Outpost Arch built from real 1/8 carved patterns!
	var y := 11
	_spawn_y = float(y + 1)
	var pal: Dictionary = current_planet.get("block_palette", {})
	var trim_blk := String(pal.get("architecture", "sf_tng_hull"))

	# 7x7 raised outpost deck
	for dz in range(0, 7):
		for dx in range(0, 7):
			var is_edge := (dx == 0 or dx == 6 or dz == 0 or dz == 6)
			set_macro_block(Vector3i(dx, y, dz), trim_blk if is_edge else "sf_tng_carpet", false)
			for clear_y in range(y + 1, y + 6):
				set_macro_block(Vector3i(dx, clear_y, dz), "", false)

	# 1/8 Carved Starfleet Transporter Pad in the center + LCARS Consoles + Replicator Alcove + SOLID Connected Arch!
	set_carved_pattern(Vector3i(3, y + 1, 3), "transporter_pad_hex", "sf_ds9_alloy", "sf_transporter_pad", 0, false)
	set_carved_pattern(Vector3i(1, y + 1, 1), "lcars_console_angled", "sf_tng_wall", "sf_lcars_amber", 0, false)
	set_carved_pattern(Vector3i(5, y + 1, 1), "lcars_console_angled", "sf_tng_wall", "sf_lcars_cyan", 0, false)
	set_carved_pattern(Vector3i(3, y + 1, 0), "replicator_alcove", "sf_tng_wall", "sf_replicator_back", 0, false)
	# Full-height pillars (y+1, y+2, y+3) solidly connecting into the overhead lit beam at y+3 (ZERO floating gap!)
	for py in [y + 1, y + 2, y + 3]:
		set_carved_pattern(Vector3i(0, py, 3), "bulkhead_pillar_oct", "sf_voy_hull", "sf_lcars_cyan", 0, false)
		set_carved_pattern(Vector3i(6, py, 3), "bulkhead_pillar_oct", "sf_voy_hull", "sf_lcars_cyan", 0, false)
	for ax in range(1, 6):
		set_carved_pattern(Vector3i(ax, y + 3, 3), "ceiling_beam_lit", "sf_voy_corridor", "sf_ceiling_light", 0, false)


func _spawn_peaceful_life() -> void:
	var pid := String(current_planet.get("id", "earth"))
	var native_creatures: Array = []
	for c in AssetCatalog.creatures:
		var habs: Array = c.get("habitat_planets", [])
		if habs.has(pid):
			native_creatures.append(c)
	if native_creatures.is_empty():
		native_creatures = [AssetCatalog.creatures[0], AssetCatalog.creatures[14], AssetCatalog.creatures[19]]

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash(pid)) + 42

	# Spawn 6 peaceful roaming native creatures
	for i in range(6):
		var cdef: Dictionary = native_creatures[i % native_creatures.size()]
		var ang := i * TAU / 6.0 + 0.4
		var rad := rng.randf_range(12.0, 24.0)
		var wx := int(round(3.0 + cos(ang) * rad))
		var wz := int(round(3.0 + sin(ang) * rad))
		var wy := float(_terrain_height(wx, wz) + 1)
		var node := VoxelCreatureBuilder.new()
		_entities_root.add_child(node)
		node.build_creature(cdef)
		node.position = Vector3(float(wx) + 0.5, wy, float(wz) + 0.5)
		_creatures.append({
			"node": node,
			"home": node.position,
			"angle": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.6, 1.4),
			"turn_t": rng.randf_range(1.5, 4.0),
		})

	# Spawn 2 friendly Outpost NPCs strolling near the transporter pad
	for i in range(2):
		var npc_idx: int = (absi(hash(pid)) + i * 5) % AssetCatalog.npc_presets.size()
		var preset: Dictionary = AssetCatalog.npc_presets[npc_idx]
		var rdef: Dictionary = AssetCatalog.races_by_id.get(preset["race_id"], AssetCatalog.races[0])
		var a: Dictionary = rdef["anatomy"]
		var udef: Dictionary = AssetCatalog.uniforms_by_id.get(preset["uniform"], AssetCatalog.uniform_styles[0])
		var rig := VoxelCharacterRig.new()
		_entities_root.add_child(rig)
		rig.build_from_config({
			"body_layout": a.get("body_layout", "biped"),
			"head_shape": a.get("head_shape", "standard"),
			"ear_style": a.get("ear_style", "human"),
			"forehead_feature": a.get("forehead_feature", "none"),
			"nose_feature": a.get("nose_feature", "human"),
			"antennae_style": a.get("antennae_style", "none"),
			"skin_pattern": a.get("skin_pattern", "none"),
			"hair_style": "short_neat",
			"uniform_id": preset["uniform"],
			"skin_color": a.get("skin_palette", ["#e6bc98"])[0],
			"hair_color": a.get("hair_palette", ["#241c18"])[0],
			"eye_color": a.get("eye_palette", ["#3a5f8a"])[0],
			"uniform_primary": udef.get("primary", "#9f2431"),
			"uniform_secondary": udef.get("secondary", "#16191f"),
			"uniform_trim": udef.get("trim", "#e2b857"),
			"height_scale": a.get("height_scale", 1.0),
			"build_scale": a.get("build_scale", 1.0),
			"accessories": preset.get("accessories", []),
		})
		var start_p := Vector3(1.5 + i * 4.0, _spawn_y, 5.2)
		rig.position = start_p
		_npcs.append({"node": rig, "home": start_p, "phase": float(i) * 2.4})


func _tick_peaceful_life(delta: float) -> void:
	for entry in _creatures:
		var n: Node3D = entry["node"]
		entry["turn_t"] = float(entry["turn_t"]) - delta
		if float(entry["turn_t"]) <= 0.0:
			entry["turn_t"] = randf_range(2.0, 5.0)
			var to_home: Vector3 = (entry["home"] as Vector3) - n.position
			if to_home.length() > 8.0:
				entry["angle"] = atan2(to_home.x, to_home.z)
			else:
				entry["angle"] = float(entry["angle"]) + randf_range(-1.2, 1.2)
		var ang: float = entry["angle"]
		var spd: float = entry["speed"]
		n.position.x += sin(ang) * spd * delta
		n.position.z += cos(ang) * spd * delta
		var gh := float(_terrain_height(int(floor(n.position.x)), int(floor(n.position.z))) + 1)
		n.position.y = lerpf(n.position.y, gh, clampf(delta * 5.0, 0.0, 1.0))
		n.rotation.y = lerp_angle(n.rotation.y, ang + PI, clampf(delta * 3.0, 0.0, 1.0))

	for npc in _npcs:
		npc["phase"] = float(npc["phase"]) + delta * 0.55
		var ph: float = npc["phase"]
		var rig: Node3D = npc["node"]
		var home: Vector3 = npc["home"]
		var target := home + Vector3(sin(ph) * 1.6, 0.0, cos(ph * 0.7) * 1.2)
		var move := target - rig.position
		if move.length() > 0.02:
			rig.rotation.y = lerp_angle(rig.rotation.y, atan2(move.x, move.z), clampf(delta * 4.0, 0.0, 1.0))
		rig.position = rig.position.lerp(target, clampf(delta * 1.5, 0.0, 1.0))


func _update_day_night() -> void:
	if _sun == null or _env == null:
		return
	var sun_angle := (time_of_day - 0.25) * TAU
	_sun.rotation = Vector3(-sun_angle, 0.55, 0.0)
	var day_factor := clampf(sin(sun_angle) * 1.35 + 0.15, 0.0, 1.0)
	_sun.light_energy = lerpf(0.08, 1.50, day_factor)
	_env.environment.ambient_light_energy = lerpf(0.24, 0.78, day_factor)
	if _celestial_sky != null:
		var env_cfg: Dictionary = current_planet.get("environment", {})
		var haze_day := Color(String(env_cfg.get("fog_hex", "#7dd3fc")))
		var haze_night := Color(String(env_cfg.get("sky_top", "#0b182e"))).darkened(0.45)
		_celestial_sky.update_lighting(_sun.global_basis.z, haze_night.lerp(haze_day, day_factor), day_factor)


func is_macro_opaque(wx: int, wy: int, wz: int) -> bool:
	var cc := Vector2i(floori(float(wx) / float(VoxelChunk.W)), floori(float(wz) / float(VoxelChunk.D)))
	if not chunks.has(cc):
		return false
	var ch: VoxelChunk = chunks[cc]
	return ch.is_opaque_local(posmod(wx, VoxelChunk.W), wy, posmod(wz, VoxelChunk.D))


func _get_chunk_for_world(wpos: Vector3i) -> VoxelChunk:
	var cc := Vector2i(floori(float(wpos.x) / float(VoxelChunk.W)), floori(float(wpos.z) / float(VoxelChunk.D)))
	return chunks.get(cc, null) as VoxelChunk


func _mark_neighbors_dirty(wpos: Vector3i) -> void:
	var lx := posmod(wpos.x, VoxelChunk.W)
	var lz := posmod(wpos.z, VoxelChunk.D)
	var cc := Vector2i(floori(float(wpos.x) / float(VoxelChunk.W)), floori(float(wpos.z) / float(VoxelChunk.D)))
	if lx == 0 and chunks.has(cc + Vector2i(-1, 0)):
		(chunks[cc + Vector2i(-1, 0)] as VoxelChunk).is_dirty = true
	if lx == VoxelChunk.W - 1 and chunks.has(cc + Vector2i(1, 0)):
		(chunks[cc + Vector2i(1, 0)] as VoxelChunk).is_dirty = true
	if lz == 0 and chunks.has(cc + Vector2i(0, -1)):
		(chunks[cc + Vector2i(0, -1)] as VoxelChunk).is_dirty = true
	if lz == VoxelChunk.D - 1 and chunks.has(cc + Vector2i(0, 1)):
		(chunks[cc + Vector2i(0, 1)] as VoxelChunk).is_dirty = true


func set_macro_block(wpos: Vector3i, block_id: String, mark_neighbors: bool = true) -> void:
	if wpos.y < 1 or wpos.y >= VoxelChunk.H:
		return
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return
	ch.set_macro(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D), block_id)
	if mark_neighbors:
		_mark_neighbors_dirty(wpos)


func set_carved_pattern(wpos: Vector3i, pattern_id: String, primary: String, accent: String, orientation: int, mark_neighbors: bool = true) -> void:
	if wpos.y < 1 or wpos.y >= VoxelChunk.H:
		return
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return
	var pdef: Dictionary = PatternBuffer.patterns_by_id.get(pattern_id, {})
	if pdef.is_empty():
		return
	var grid: PackedByteArray = PatternBuffer.decode_grid(pdef)
	ch.set_micro_cell(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D), primary, accent, orientation, grid)
	if mark_neighbors:
		_mark_neighbors_dirty(wpos)


func chisel_micro_voxel(wpos: Vector3i, sub: Vector3i, slot_value: int, mirror_x: bool, active_mat: String) -> bool:
	if wpos.y < 1 or wpos.y >= VoxelChunk.H:
		return false
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return false
	var lx := posmod(wpos.x, VoxelChunk.W)
	var lz := posmod(wpos.z, VoxelChunk.D)
	var cell := ch.ensure_micro_from_block(lx, wpos.y, lz, active_mat)
	var grid: PackedByteArray = cell["grid"]

	# If adding material with a different block than primary, store it in accent slot (2)
	var write_slot := slot_value
	if slot_value > 0:
		if String(cell["primary"]) == active_mat:
			write_slot = 1
		else:
			cell["accent"] = active_mat
			write_slot = 2

	var sx := clampi(sub.x, 0, 7)
	var sy := clampi(sub.y, 0, 7)
	var sz := clampi(sub.z, 0, 7)
	grid[sy * 64 + sz * 8 + sx] = write_slot
	if mirror_x:
		var mx := 7 - sx
		grid[sy * 64 + sz * 8 + mx] = write_slot

	# If completely carved away, turn back into air
	var any_solid := false
	for b in grid:
		if b != 0:
			any_solid = true
			break
	if not any_solid:
		ch.set_macro(lx, wpos.y, lz, "")
	else:
		ch.is_dirty = true
	_mark_neighbors_dirty(wpos)
	return true


func capture_micro_pattern(wpos: Vector3i) -> Dictionary:
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return {}
	var k := Vector3i(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D))
	if not ch.micro_cells.has(k):
		return {}
	var cell: Dictionary = ch.micro_cells[k]
	var pat_name := "Carved Pattern #%d" % (PatternBuffer.patterns.size() + 1)
	var saved: Dictionary = PatternBuffer.register_custom_pattern(
		pat_name,
		String(cell["primary"]),
		String(cell["accent"]),
		(cell["grid"] as PackedByteArray).duplicate()
	)
	status_message.emit("Saved '%s' to Replicator Pattern Buffer!" % pat_name)
	return saved
