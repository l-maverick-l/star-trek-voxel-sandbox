class_name VoxelWorld
extends Node3D
## Streaming Procedural Star Trek Planet Manager (supports all 57 canonical planets).
## Uses Godot WorkerThreadPool for stutter-free off-thread chunk generation & meshing,
## 8 distinct biome terrain profiles, 8 distinct alien flora/landform suites,
## diverse multi-species native fauna, and animated outpost NPCs.

signal planet_changed(planet_def: Dictionary)
signal status_message(msg: String)

const LOAD_RADIUS := 3 # 7x7 chunks = 112m x 112m live area around player
const MAX_INFLIGHT_TASKS := 3

var current_planet: Dictionary = {}
var current_biome_profile: String = "temperate_rolling"
var chunks: Dictionary = {} # Vector2i -> VoxelChunk
var _pending_coords: Array[Vector2i] = []
var _inflight_coords: Dictionary = {} # Vector2i -> true
var _ready_queue: Array[Dictionary] = []
var _ready_mutex: Mutex = Mutex.new()
var _planet_gen_epoch: int = 0
var _gen_cfg: Dictionary = {}

var _noise_h: FastNoiseLite
var _noise_detail: FastNoiseLite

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


func _exit_tree() -> void:
	_planet_gen_epoch += 1
	_ready_mutex.lock()
	_ready_queue.clear()
	_ready_mutex.unlock()


func _process(delta: float) -> void:
	# Smooth day/night sky cycle
	time_of_day = fposmod(time_of_day + delta * day_speed, 1.0)
	_update_day_night()

	# 1. Dispatch up to MAX_INFLIGHT_TASKS background chunk-generation workers
	while _pending_coords.size() > 0 and _inflight_coords.size() < MAX_INFLIGHT_TASKS:
		var cc: Vector2i = _pending_coords.pop_front()
		if chunks.has(cc) or _inflight_coords.has(cc):
			continue
		_inflight_coords[cc] = true
		WorkerThreadPool.add_task(_worker_generate_chunk.bind(cc, _planet_gen_epoch, _gen_cfg))

	# 2. Commit AT MOST 1 finished background chunk per frame so framerate stays silky smooth!
	var ready_payload: Dictionary = {}
	_ready_mutex.lock()
	while _ready_queue.size() > 0:
		var item: Dictionary = _ready_queue.pop_front()
		if int(item.get("epoch", -1)) == _planet_gen_epoch:
			ready_payload = item
			break
	_ready_mutex.unlock()

	if not ready_payload.is_empty():
		var cc: Vector2i = ready_payload["cc"]
		_inflight_coords.erase(cc)
		if not chunks.has(cc):
			var dist_ok := _last_player_chunk.x == 99999 or maxi(absi(cc.x - _last_player_chunk.x), absi(cc.y - _last_player_chunk.y)) <= LOAD_RADIUS + 2
			if dist_ok:
				_commit_chunk_payload(ready_payload)

	# 3. Rebuild player-edited chunks immediately (urgent), and budget non-urgent dirty rebuilds to 1/frame
	var non_urgent_done := 0
	for cc in chunks.keys():
		var ch: VoxelChunk = chunks[cc]
		if ch.is_urgent_dirty:
			ch.rebuild_mesh(self)
		elif ch.is_dirty and non_urgent_done == 0:
			ch.rebuild_mesh(self)
			non_urgent_done += 1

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


static func classify_biome_profile(biome_type: String) -> String:
	match biome_type:
		"desert_volcanic", "red_canyon", "arid_frontier", "wasteland_dunes", \
		"arid_plaza", "arid_monolith", "desert_badlands", "alpine_mesa", "subterranean_mining":
			return "mesa_canyon"
		"volcanic_crags", "plasma_asteroid", "dark_tidally_locked", "silver_blood_crater", \
		"tundra_crags", "industrial_wastes", "misty_mountains", "craggy_highland", "barren_frontier":
			return "volcanic_crags"
		"glacial_ice", "frozen_mining", "cryo_citadel":
			return "glacial_ridges"
		"tropical_archipelago", "azure_coast", "coastal_islands", "jungle_tropical":
			return "tropical_islands"
		"cybernetic_megastructure", "ancient_dome", "ancient_ruins", "chroniton_steppe", \
		"crystal_palace", "diplomatic_rock":
			return "cybernetic_grid"
		"organic_dimension", "morphogenic_ocean", "perpetual_rain_swamp":
			return "organic_ocean"
		"crystalline_thermal", "arid_crystalline", "biolum_caverns", "nebula_pillars", \
		"hydroponic_cavern", "wormhole_frontier", "violet_enclave":
			return "crystal_basin"
		_:
			return "temperate_rolling"


static func _make_noise_pair(pseed: int, profile: String) -> Array:
	var nh := FastNoiseLite.new()
	nh.seed = pseed
	nh.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nh.fractal_octaves = 4
	match profile:
		"mesa_canyon": nh.frequency = 0.015
		"volcanic_crags": nh.frequency = 0.024
		"glacial_ridges": nh.frequency = 0.016
		"tropical_islands": nh.frequency = 0.020
		"cybernetic_grid": nh.frequency = 0.018
		"organic_ocean": nh.frequency = 0.022
		"crystal_basin": nh.frequency = 0.019
		_: nh.frequency = 0.017

	var nd := FastNoiseLite.new()
	nd.seed = pseed + 137
	nd.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nd.frequency = 0.085
	return [nh, nd]


static func _sample_terrain_height(wx: int, wz: int, nh: FastNoiseLite, nd: FastNoiseLite, profile: String) -> int:
	var fx := float(wx)
	var fz := float(wz)
	var n: float = nh.get_noise_2d(fx, fz)
	var d: float = nd.get_noise_2d(fx, fz)
	var raw_h := 11.0

	match profile:
		"mesa_canyon":
			# Flat-top sandstone/basalt mesas with steep canyon walls
			var base := 11.5 + n * 10.5
			var terraced := floorf(base / 3.2) * 3.2
			var frac := fposmod(base, 3.2) / 3.2
			var smooth_step := clampf((frac - 0.72) / 0.28, 0.0, 1.0)
			raw_h = terraced + smooth_step * 3.2 + d * 0.65
		"volcanic_crags":
			# Sharp ridged volcanic peaks and sunken caldera trenches
			var ridge := 1.0 - absf(n)
			var sharp := pow(clampf(ridge, 0.0, 1.0), 1.9) * 14.0
			raw_h = 6.5 + sharp + d * 2.2
		"glacial_ridges":
			# Sweeping sculpted glacier crests & frozen ice basins
			var wave := sin(fx * 0.075 + n * 3.0) * 3.4
			raw_h = 11.0 + n * 6.5 + wave + d * 1.1
		"tropical_islands":
			# Low sandy atolls, coral lagoons, and gently rising coastal hills
			var island := n * 7.8 + 0.4
			raw_h = 9.4 + (island * 1.15 if island > 0.0 else island * 0.75) + d * 0.9
		"cybernetic_grid":
			# Geometric stepped Borg / ancient tech platforms & orthogonal conduit trenches
			var gx := floorf(fx / 10.0) * 10.0
			var gz := floorf(fz / 10.0) * 10.0
			var cell_n := nh.get_noise_2d(gx, gz)
			var tier := roundf((cell_n + 0.6) * 3.5) * 2.0
			var trench_x := absi(posmod(wx, 10))
			var trench_z := absi(posmod(wz, 10))
			var trench_dip := -2.5 if (trench_x == 0 or trench_z == 0) else 0.0
			raw_h = 10.0 + tier + trench_dip
		"organic_ocean":
			# Undulating organic reef islands emerging from luminous liquid seas
			var swell := sin(fx * 0.06) * cos(fz * 0.06) * 2.2
			raw_h = 9.8 + n * 6.5 + swell + d * 1.4
		"crystal_basin":
			# Terraced amphitheater basins with dramatic monolithic crystal shelves
			var bowl := absf(n) * 12.0
			var step := floorf(bowl / 2.5) * 2.5
			raw_h = 8.0 + step + d * 1.3
		_:
			# Class-M rolling hills & lush valleys
			raw_h = 11.2 + n * 7.8 + d * 1.8

	# Flatten smoothly around the starter outpost pad at (0..7, 0..7)
	var dx := fx - 3.0
	var dz := fz - 3.0
	var dist_sq := dx * dx + dz * dz
	if dist_sq < 121.0:
		var dist := sqrt(dist_sq)
		var t := clampf((dist - 5.2) / 5.8, 0.0, 1.0)
		raw_h = lerpf(11.0, raw_h, t)

	return clampi(int(round(raw_h)), 3, VoxelChunk.H - 7)


func beam_to_planet(planet_id: String) -> void:
	var pdef: Dictionary = AssetCatalog.planets_by_id.get(planet_id, {})
	if pdef.is_empty() and AssetCatalog.planets.size() > 0:
		pdef = AssetCatalog.planets[0]
	current_planet = pdef
	GameState.current_planet_id = String(pdef.get("id", "earth"))
	current_biome_profile = classify_biome_profile(String(pdef.get("biome_type", "temperate_class_m")))

	# Bump epoch so any in-flight worker tasks from the old planet are safely discarded
	_planet_gen_epoch += 1
	_ready_mutex.lock()
	_ready_queue.clear()
	_ready_mutex.unlock()
	_inflight_coords.clear()
	_pending_coords.clear()

	# Clear previous planet chunks & entities
	for cc in chunks.keys():
		(chunks[cc] as Node).queue_free()
	chunks.clear()
	for child in _entities_root.get_children():
		child.queue_free()
	_creatures.clear()
	_npcs.clear()
	_last_player_chunk = Vector2i(99999, 99999)

	# Build thread-safe generation snapshot config
	var pseed: int = absi(hash(GameState.current_planet_id)) + GameState.world_seed
	var np := _make_noise_pair(pseed, current_biome_profile)
	_noise_h = np[0]
	_noise_detail = np[1]

	var pal: Dictionary = current_planet.get("block_palette", {})
	var water_lvl := 8
	if current_biome_profile == "organic_ocean":
		water_lvl = 10
	elif current_biome_profile == "tropical_islands":
		water_lvl = 9
	elif current_biome_profile == "mesa_canyon":
		water_lvl = 6
	elif current_biome_profile == "cybernetic_grid":
		water_lvl = 7

	_gen_cfg = {
		"planet_id": GameState.current_planet_id,
		"pseed": pseed,
		"biome_profile": current_biome_profile,
		"water_level": water_lvl,
		"b_surf": String(pal.get("surface", "earth_grass")),
		"b_sub": String(pal.get("subsurface", "earth_soil")),
		"b_rock": String(pal.get("rock", "earth_stone")),
		"b_liq": String(pal.get("liquid", "earth_water")),
		"b_flora": String(pal.get("flora", "earth_leaves")),
		"b_ore": String(pal.get("scannable_mineral", "ore_dilithium")),
		"b_arch": String(pal.get("architecture", "sf_tng_hull")),
	}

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

	# Build center 3x3 chunks synchronously using fast pure-data generator so spawn is instant
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cc := Vector2i(dx, dz)
			var payload := _generate_chunk_data(cc, _planet_gen_epoch, _gen_cfg, false)
			_commit_chunk_payload(payload, false)

	_build_starter_outpost()

	for cc in chunks.keys():
		(chunks[cc] as VoxelChunk).rebuild_mesh(self)

	_spawn_peaceful_life()
	if _celestial_sky != null:
		_celestial_sky.build_for_planet(current_planet)
	planet_changed.emit(current_planet)
	status_message.emit("Transporter lock complete: %s (%s | %.2fg)" % [
		String(pdef.get("name", "")), current_biome_profile.replace("_", " ").capitalize(), get_gravity_g()
	])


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
		if maxi(absi(cc.x - pc.x), absi(cc.y - pc.y)) > LOAD_RADIUS + 2:
			to_unload.append(cc)
	for cc in to_unload:
		(chunks[cc] as Node).queue_free()
		chunks.erase(cc)

	# Queue nearby chunks sorted nearest-first
	var wanted: Array[Vector2i] = []
	for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var c := Vector2i(pc.x + dx, pc.y + dz)
			if not chunks.has(c) and not _inflight_coords.has(c):
				wanted.append(c)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(pc) < b.distance_squared_to(pc)
	)
	_pending_coords = wanted


func _terrain_height(wx: int, wz: int) -> int:
	return _sample_terrain_height(wx, wz, _noise_h, _noise_detail, current_biome_profile)


func _worker_generate_chunk(cc: Vector2i, epoch: int, cfg: Dictionary) -> void:
	if epoch != _planet_gen_epoch:
		return
	var payload := _generate_chunk_data(cc, epoch, cfg, true)
	_ready_mutex.lock()
	if epoch == _planet_gen_epoch:
		_ready_queue.append(payload)
	_ready_mutex.unlock()


static func _fast_hash3(x: int, y: int, z: int, pseed: int) -> int:
	var h: int = (x * 73856093) ^ (y * 19349663) ^ (z * 83492791) ^ (pseed * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	return absi(h ^ (h >> 16))


static func _generate_chunk_data(cc: Vector2i, epoch: int, cfg: Dictionary, build_arrays: bool) -> Dictionary:
	## 100% thread-safe terrain + distinct biome flora + precomputed mesh array builder!
	var pseed: int = int(cfg["pseed"])
	var profile: String = String(cfg["biome_profile"])
	var water_level: int = int(cfg["water_level"])
	var b_surf: String = String(cfg["b_surf"])
	var b_sub: String = String(cfg["b_sub"])
	var b_rock: String = String(cfg["b_rock"])
	var b_liq: String = String(cfg["b_liq"])
	var b_flora: String = String(cfg["b_flora"])
	var b_ore: String = String(cfg["b_ore"])
	var b_arch: String = String(cfg["b_arch"])

	var np := _make_noise_pair(pseed, profile)
	var nh: FastNoiseLite = np[0]
	var nd: FastNoiseLite = np[1]

	var macro_ids := PackedInt32Array()
	macro_ids.resize(VoxelChunk.W * VoxelChunk.H * VoxelChunk.D)
	var palette: Array[String] = []
	var palette_lookup: Dictionary = {}

	var get_pid := func(bid: String) -> int:
		if bid == "":
			return 0
		if palette_lookup.has(bid):
			return int(palette_lookup[bid])
		palette.append(bid)
		var pid := palette.size()
		palette_lookup[bid] = pid
		return pid

	var set_cell := func(lx: int, ly: int, lz: int, bid: String) -> void:
		if lx < 0 or lx >= VoxelChunk.W or ly < 1 or ly >= VoxelChunk.H or lz < 0 or lz >= VoxelChunk.D:
			return
		macro_ids[(ly * VoxelChunk.D + lz) * VoxelChunk.W + lx] = get_pid.call(bid)

	var pid_surf: int = get_pid.call(b_surf)
	var pid_sub: int = get_pid.call(b_sub)
	var pid_rock: int = get_pid.call(b_rock)
	var pid_liq: int = get_pid.call(b_liq)
	var pid_ore: int = get_pid.call(b_ore)
	var pid_arch: int = get_pid.call(b_arch)

	var base_x := cc.x * VoxelChunk.W
	var base_z := cc.y * VoxelChunk.D
	var stride_y := VoxelChunk.W * VoxelChunk.D

	var heights := PackedInt32Array()
	heights.resize(VoxelChunk.W * VoxelChunk.D)

	# 1. Generate terrain columns (zero slow 3D noise calls!)
	for lz in range(VoxelChunk.D):
		for lx in range(VoxelChunk.W):
			var wx := base_x + lx
			var wz := base_z + lz
			var h := _sample_terrain_height(wx, wz, nh, nd, profile)
			heights[lz * VoxelChunk.W + lx] = h
			var col_off := lz * VoxelChunk.W + lx

			for ly in range(h + 1):
				var chosen := pid_rock
				if ly == h:
					if profile == "cybernetic_grid" and (posmod(wx, 10) == 1 or posmod(wz, 10) == 1):
						chosen = pid_arch
					elif h >= water_level:
						chosen = pid_surf
					else:
						chosen = pid_sub
				elif ly >= h - 2:
					chosen = pid_sub
				elif ly >= h - 5:
					# Exposed cliff/shallow scannable mineral veins via fast integer hash
					if (_fast_hash3(wx, ly, wz, pseed) % 37) == 0:
						chosen = pid_ore
				macro_ids[ly * stride_y + col_off] = chosen

			if h < water_level:
				for ly in range(h + 1, water_level + 1):
					macro_ids[ly * stride_y + col_off] = pid_liq

	# 2. Place biome-distinct alien flora, rock formations, and glowing mineral outcrops
	for lz in range(2, VoxelChunk.D - 2):
		for lx in range(2, VoxelChunk.W - 2):
			var wx := base_x + lx
			var wz := base_z + lz
			var dx := float(wx) - 3.0
			var dz := float(wz) - 3.0
			if dx * dx + dz * dz < 88.0:
				continue # Keep starter outpost clearing unobstructed

			var h := heights[lz * VoxelChunk.W + lx]
			var hsh := _fast_hash3(wx, h, wz, pseed + 53) % 1000

			if h >= water_level:
				if hsh < 14:
					_place_biome_flora_raw(set_cell, profile, lx, h, lz, hsh, b_surf, b_rock, b_flora, b_arch, b_ore)
				elif hsh >= 420 and hsh <= 425:
					# Scannable glowing mineral crystal cluster
					set_cell.call(lx, h + 1, lz, b_ore)
					if hsh % 2 == 0:
						set_cell.call(lx, h + 2, lz, b_ore)
					if hsh == 422:
						set_cell.call(lx + 1, h + 1, lz, b_ore)
				elif hsh >= 700 and hsh <= 708:
					# Small biome ground detail (boulder / shrub / crystal shard)
					var detail_blk := b_flora if (hsh % 2 == 0) else b_rock
					set_cell.call(lx, h + 1, lz, detail_blk)
			elif profile == "tropical_islands" and h >= water_level - 3 and hsh < 18:
				# Underwater coral reef pillars!
				set_cell.call(lx, h + 1, lz, "risa_coral")
				set_cell.call(lx, h + 2, lz, "risa_coral")
				if hsh % 2 == 0:
					set_cell.call(lx + 1, h + 2, lz, "risa_coral")

	var buckets: Dictionary = {}
	if build_arrays:
		# Compute exact neighbor column heights along the 4 edges so border faces cull off-thread!
		var edge_px := PackedInt32Array(); edge_px.resize(VoxelChunk.D)
		var edge_nx := PackedInt32Array(); edge_nx.resize(VoxelChunk.D)
		var edge_pz := PackedInt32Array(); edge_pz.resize(VoxelChunk.W)
		var edge_nz := PackedInt32Array(); edge_nz.resize(VoxelChunk.W)
		for i in range(VoxelChunk.D):
			edge_px[i] = maxi(_sample_terrain_height(base_x + VoxelChunk.W, base_z + i, nh, nd, profile), water_level)
			edge_nx[i] = maxi(_sample_terrain_height(base_x - 1, base_z + i, nh, nd, profile), water_level)
		for i in range(VoxelChunk.W):
			edge_pz[i] = maxi(_sample_terrain_height(base_x + i, base_z + VoxelChunk.D, nh, nd, profile), water_level)
			edge_nz[i] = maxi(_sample_terrain_height(base_x + i, base_z - 1, nh, nd, profile), water_level)

		buckets = VoxelChunk.build_macro_arrays_pure(macro_ids, palette, edge_px, edge_nx, edge_pz, edge_nz)

	return {
		"cc": cc,
		"epoch": epoch,
		"macro_ids": macro_ids,
		"palette": palette,
		"palette_lookup": palette_lookup,
		"buckets": buckets,
	}


static func _place_biome_flora_raw(
	set_cell: Callable,
	profile: String,
	lx: int,
	h: int,
	lz: int,
	variant: int,
	b_surf: String,
	b_rock: String,
	b_flora: String,
	b_arch: String,
	b_ore: String
) -> void:
	match profile:
		"temperate_rolling":
			var trunk := "earth_wood" if (b_surf == "earth_grass" or b_surf == "briar_patch_grass" or b_surf == "genesis_turf") else b_arch
			if variant % 3 == 0:
				# Tall Conical Pine / Redwood Spire
				var th := 5 + (variant % 3)
				for ty in range(1, th + 1):
					set_cell.call(lx, h + ty, lz, trunk)
				for ring_y in range(2, th + 1):
					var rad := 2 if ring_y <= 3 else 1
					for fz in range(-rad, rad + 1):
						for fx in range(-rad, rad + 1):
							if absi(fx) + absi(fz) <= rad + (1 if rad == 2 else 0):
								if fx != 0 or fz != 0:
									set_cell.call(lx + fx, h + ring_y, lz + fz, b_flora)
				set_cell.call(lx, h + th + 1, lz, b_flora)
				set_cell.call(lx, h + th + 2, lz, b_flora)
			elif variant % 3 == 1:
				# Wide Broadleaf Oak with rounded 5x5 layered canopy
				var th := 4 + (variant % 2)
				for ty in range(1, th + 1):
					set_cell.call(lx, h + ty, lz, trunk)
				for fy in range(th - 1, th + 2):
					var rad := 2 if fy == th else 1
					for fz in range(-rad, rad + 1):
						for fx in range(-rad, rad + 1):
							if rad == 2 and absi(fx) == 2 and absi(fz) == 2:
								continue
							set_cell.call(lx + fx, h + fy, lz + fz, b_flora)
			else:
				# Lush Twin Shrub + Mossy Stone Cairn
				set_cell.call(lx, h + 1, lz, b_rock)
				set_cell.call(lx + 1, h + 1, lz, b_flora)
				set_cell.call(lx - 1, h + 1, lz, b_flora)
				set_cell.call(lx, h + 2, lz, b_flora)

		"tropical_islands":
			if variant % 2 == 0:
				# Curved Leaning Tropical Palm Tree with 4-way arching fronds!
				var dir_x := 1 if (variant % 4 == 0) else -1
				set_cell.call(lx, h + 1, lz, "earth_wood")
				set_cell.call(lx, h + 2, lz, "earth_wood")
				set_cell.call(lx + dir_x, h + 3, lz, "earth_wood")
				set_cell.call(lx + dir_x, h + 4, lz, "earth_wood")
				set_cell.call(lx + dir_x, h + 5, lz, "earth_wood")
				var cx := lx + dir_x
				var top_y := h + 6
				set_cell.call(cx, top_y, lz, b_flora)
				for arm in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					set_cell.call(cx + arm.x, top_y, lz + arm.y, b_flora)
					set_cell.call(cx + arm.x * 2, top_y, lz + arm.y * 2, b_flora)
					set_cell.call(cx + arm.x * 2, top_y - 1, lz + arm.y * 2, b_flora)
			else:
				# Glowing Beach Coral Fan
				set_cell.call(lx, h + 1, lz, "risa_coral")
				set_cell.call(lx, h + 2, lz, "risa_coral")
				set_cell.call(lx + 1, h + 2, lz, "risa_coral")
				set_cell.call(lx - 1, h + 2, lz, "risa_coral")
				set_cell.call(lx + 1, h + 3, lz, "risa_coral")

		"mesa_canyon":
			if variant % 2 == 0:
				# Ribbed Desert Saguaro Cactus with stepped upward side arms!
				var ch := 4 + (variant % 3)
				for ty in range(1, ch + 1):
					set_cell.call(lx, h + ty, lz, b_flora)
				set_cell.call(lx + 1, h + 2, lz, b_flora)
				set_cell.call(lx + 1, h + 3, lz, b_flora)
				set_cell.call(lx + 1, h + 4, lz, b_flora)
				set_cell.call(lx - 1, h + 3, lz, b_flora)
				set_cell.call(lx - 1, h + 4, lz, b_flora)
			else:
				# Eroded Sandstone / Basalt Hoodoo Pillar (narrow waist + flat caprock)
				set_cell.call(lx, h + 1, lz, b_rock)
				set_cell.call(lx + 1, h + 1, lz, b_rock)
				set_cell.call(lx, h + 2, lz, b_rock)
				set_cell.call(lx, h + 3, lz, b_rock)
				for fz in range(-1, 2):
					for fx in range(-1, 2):
						set_cell.call(lx + fx, h + 4, lz + fz, b_arch)

		"glacial_ridges":
			# Tall Jagged Crystal / Glacial Ice Spire leaning slightly with glowing ore core!
			var sh := 5 + (variant % 3)
			var lean := 1 if (variant % 2 == 0) else -1
			for ty in range(1, sh + 1):
				var ox := lean if ty >= 4 else 0
				set_cell.call(lx + ox, h + ty, lz, b_arch)
			set_cell.call(lx + lean, h + sh + 1, lz, b_ore)
			set_cell.call(lx + 1, h + 1, lz, b_arch)
			set_cell.call(lx, h + 1, lz + 1, b_arch)
			set_cell.call(lx, h + 2, lz + 1, b_flora)

		"volcanic_crags":
			if variant % 2 == 0:
				# Jagged Obsidian Volcanic Chimney with glowing magma/ore heart!
				for fz in range(-1, 2):
					for fx in range(-1, 2):
						if absi(fx) + absi(fz) <= 1:
							set_cell.call(lx + fx, h + 1, lz + fz, b_rock)
				set_cell.call(lx, h + 2, lz, b_rock)
				set_cell.call(lx, h + 3, lz, b_rock)
				set_cell.call(lx + 1, h + 2, lz, b_rock)
				set_cell.call(lx, h + 4, lz, b_rock)
				set_cell.call(lx, h + 5, lz, b_ore)
			else:
				# Sprawling Crimson Klingon Thorn-Moss Mound
				for fz in range(-1, 2):
					for fx in range(-1, 2):
						set_cell.call(lx + fx, h + 1, lz + fz, b_flora)
				set_cell.call(lx, h + 2, lz, b_flora)
				set_cell.call(lx + 1, h + 2, lz, b_flora)
				set_cell.call(lx, h + 3, lz, b_ore)

		"crystal_basin":
			if variant % 2 == 0:
				# Giant Curved Bioluminescent Alien Mushroom with wide glowing umbrella cap!
				set_cell.call(lx, h + 1, lz, b_rock)
				set_cell.call(lx, h + 2, lz, b_rock)
				set_cell.call(lx + 1, h + 3, lz, b_rock)
				set_cell.call(lx + 1, h + 4, lz, b_rock)
				var cx := lx + 1
				for fz in range(-2, 3):
					for fx in range(-2, 3):
						var md := absi(fx) + absi(fz)
						if md <= 3:
							set_cell.call(cx + fx, h + 5, lz + fz, b_flora)
						if md <= 1:
							set_cell.call(cx + fx, h + 6, lz + fz, b_flora)
				# Hanging glowing spore tips
				set_cell.call(cx + 2, h + 4, lz, b_ore)
				set_cell.call(cx - 2, h + 4, lz, b_ore)
			else:
				# Singing Crystal Cluster
				for ty in range(1, 5):
					set_cell.call(lx, h + ty, lz, b_flora)
				for ty in range(1, 3):
					set_cell.call(lx + 1, h + ty, lz + 1, b_ore)
					set_cell.call(lx - 1, h + ty, lz, b_flora)

		"cybernetic_grid":
			# Borg / Ancient Geometric Conduit Pylon with glowing energy rings & cross-arms!
			var ph := 5 + (variant % 3)
			for ty in range(1, ph + 1):
				var blk := b_flora if (ty == 3 or ty == ph) else b_arch
				set_cell.call(lx, h + ty, lz, blk)
			# Orthogonal conduit cross-arms
			set_cell.call(lx + 1, h + ph - 1, lz, b_arch)
			set_cell.call(lx - 1, h + ph - 1, lz, b_arch)
			set_cell.call(lx, h + ph - 1, lz + 1, b_arch)
			set_cell.call(lx, h + ph - 1, lz - 1, b_arch)
			set_cell.call(lx + 1, h + ph, lz, b_ore)

		"organic_ocean":
			# Sweeping Curved Bio-Arch Rib curving 5 blocks high!
			set_cell.call(lx - 2, h + 1, lz, b_arch)
			set_cell.call(lx - 2, h + 2, lz, b_arch)
			set_cell.call(lx - 1, h + 3, lz, b_arch)
			set_cell.call(lx, h + 4, lz, b_flora)
			set_cell.call(lx + 1, h + 3, lz, b_arch)
			set_cell.call(lx + 2, h + 2, lz, b_arch)
			set_cell.call(lx + 2, h + 1, lz, b_arch)
			set_cell.call(lx, h + 5, lz, b_ore)


func _commit_chunk_payload(payload: Dictionary, apply_mesh: bool = true) -> void:
	var cc: Vector2i = payload["cc"]
	var ch := VoxelChunk.new()
	ch.chunk_coord = cc
	ch.position = Vector3(cc.x * VoxelChunk.W, 0, cc.y * VoxelChunk.D)
	ch.macro_ids = payload["macro_ids"]
	ch.palette = payload["palette"]
	ch.palette_lookup = payload["palette_lookup"]
	add_child(ch)
	chunks[cc] = ch
	if apply_mesh:
		ch.apply_precomputed_arrays(payload["buckets"])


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
			for clear_y in range(y + 1, y + 7):
				set_macro_block(Vector3i(dx, clear_y, dz), "", false)

	set_carved_pattern(Vector3i(3, y + 1, 3), "transporter_pad_hex", "sf_ds9_alloy", "sf_transporter_pad", 0, false)
	set_carved_pattern(Vector3i(1, y + 1, 1), "lcars_console_angled", "sf_tng_wall", "sf_lcars_amber", 0, false)
	set_carved_pattern(Vector3i(5, y + 1, 1), "lcars_console_angled", "sf_tng_wall", "sf_lcars_cyan", 0, false)
	set_carved_pattern(Vector3i(3, y + 1, 0), "replicator_alcove", "sf_tng_wall", "sf_replicator_back", 0, false)
	for py in [y + 1, y + 2, y + 3]:
		set_carved_pattern(Vector3i(0, py, 3), "bulkhead_pillar_oct", "sf_voy_hull", "sf_lcars_cyan", 0, false)
		set_carved_pattern(Vector3i(6, py, 3), "bulkhead_pillar_oct", "sf_voy_hull", "sf_lcars_cyan", 0, false)
	for ax in range(1, 6):
		set_carved_pattern(Vector3i(ax, y + 3, 3), "ceiling_beam_lit", "sf_voy_corridor", "sf_ceiling_light", 0, false)


func _spawn_peaceful_life() -> void:
	var pid := String(current_planet.get("id", "earth"))
	var pera := String(current_planet.get("era", "TNG"))
	var native_creatures: Array = []
	var seen_ids: Dictionary = {}
	var seen_plans: Dictionary = {}

	# 1. Always include exact canonical habitat matches for this planet first
	for c in AssetCatalog.creatures:
		var habs: Array = c.get("habitat_planets", [])
		if habs.has(pid):
			native_creatures.append(c)
			seen_ids[String(c["id"])] = true
			seen_plans[String(c.get("body_plan", ""))] = true

	# 2. Fill up to 5 genuinely distinct species (preferring varied body_plans!) so every planet feels alive & unique!
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash(pid)) + 42
	var candidates: Array = []
	for c in AssetCatalog.creatures:
		if not seen_ids.has(String(c["id"])):
			candidates.append(c)

	# First pass: matching era + unseen body_plan
	for c in candidates:
		if native_creatures.size() >= 5:
			break
		var bp := String(c.get("body_plan", ""))
		if String(c.get("era", "")) == pera and not seen_plans.has(bp):
			native_creatures.append(c)
			seen_ids[String(c["id"])] = true
			seen_plans[bp] = true

	# Second pass: deterministic offset into catalog with distinct body_plan
	if native_creatures.size() < 5 and candidates.size() > 0:
		var start_i := absi(hash(pid + "_fauna")) % candidates.size()
		for step in range(candidates.size()):
			if native_creatures.size() >= 5:
				break
			var c: Dictionary = candidates[(start_i + step * 7) % candidates.size()]
			var cid := String(c["id"])
			var bp := String(c.get("body_plan", ""))
			if not seen_ids.has(cid) and not seen_plans.has(bp):
				native_creatures.append(c)
				seen_ids[cid] = true
				seen_plans[bp] = true

	# Spawn 8 peaceful roaming / soaring / hopping native creatures across the 5 distinct species!
	for i in range(8):
		var cdef: Dictionary = native_creatures[i % native_creatures.size()]
		var loco := String(cdef.get("locomotion", "walk"))
		var is_aerial := (loco == "fly" or loco == "hover" or loco == "float" or loco == "glide")
		var ang := i * TAU / 8.0 + rng.randf_range(-0.2, 0.2)
		var rad := rng.randf_range(11.0, 27.0)
		var wx := int(round(3.0 + cos(ang) * rad))
		var wz := int(round(3.0 + sin(ang) * rad))
		var gh := float(maxi(_terrain_height(wx, wz), int(_gen_cfg.get("water_level", 8))) + 1)
		var hover_alt := rng.randf_range(3.5, 6.8) if is_aerial else 0.0

		var node := VoxelCreatureBuilder.new()
		_entities_root.add_child(node)
		node.build_creature(cdef)
		node.position = Vector3(float(wx) + 0.5, gh + hover_alt, float(wz) + 0.5)
		_creatures.append({
			"node": node,
			"home": node.position,
			"angle": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.9, 1.9) if is_aerial else rng.randf_range(0.65, 1.45),
			"turn_t": rng.randf_range(1.5, 4.0),
			"loco": loco,
			"is_aerial": is_aerial,
			"hover_alt": hover_alt,
			"anim_t": rng.randf_range(0.0, TAU),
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
	var wl := int(_gen_cfg.get("water_level", 8))
	for entry in _creatures:
		var n: Node3D = entry["node"]
		var is_aerial: bool = bool(entry["is_aerial"])
		var loco: String = String(entry["loco"])
		entry["anim_t"] = float(entry["anim_t"]) + delta * 5.2
		var at: float = float(entry["anim_t"])

		entry["turn_t"] = float(entry["turn_t"]) - delta
		if float(entry["turn_t"]) <= 0.0:
			entry["turn_t"] = randf_range(2.0, 4.8)
			var to_home: Vector3 = (entry["home"] as Vector3) - n.position
			to_home.y = 0.0
			if to_home.length() > 9.5:
				entry["angle"] = atan2(to_home.x, to_home.z)
			else:
				entry["angle"] = float(entry["angle"]) + randf_range(-1.2, 1.2)

		var ang: float = entry["angle"]
		var spd: float = entry["speed"]
		n.position.x += sin(ang) * spd * delta
		n.position.z += cos(ang) * spd * delta
		var gh := float(maxi(_terrain_height(int(floor(n.position.x)), int(floor(n.position.z))), wl) + 1)

		if is_aerial:
			var target_y := gh + float(entry["hover_alt"]) + sin(at * 0.45) * 0.85
			n.position.y = lerpf(n.position.y, target_y, clampf(delta * 2.8, 0.0, 1.0))
			n.rotation.z = sin(at * 0.6) * 0.14
		elif loco == "hop":
			var hop := absf(sin(at * 0.85)) * 0.48
			n.position.y = lerpf(n.position.y, gh + hop, clampf(delta * 9.0, 0.0, 1.0))
			n.rotation.x = cos(at * 0.85) * 0.16
		else:
			var stride_bob := absf(sin(at)) * 0.07
			n.position.y = lerpf(n.position.y, gh + stride_bob, clampf(delta * 6.5, 0.0, 1.0))
			n.rotation.z = sin(at) * 0.09
		n.rotation.y = lerp_angle(n.rotation.y, ang + PI, clampf(delta * 3.5, 0.0, 1.0))

	for npc in _npcs:
		npc["phase"] = float(npc["phase"]) + delta * 0.55
		var ph: float = npc["phase"]
		var rig: VoxelCharacterRig = npc["node"] as VoxelCharacterRig
		var home: Vector3 = npc["home"]
		var target := home + Vector3(sin(ph) * 1.6, 0.0, cos(ph * 0.7) * 1.2)
		var prev_pos := rig.position
		var move := target - prev_pos
		if move.length() > 0.02:
			rig.rotation.y = lerp_angle(rig.rotation.y, atan2(move.x, move.z), clampf(delta * 4.0, 0.0, 1.0))
		rig.position = prev_pos.lerp(target, clampf(delta * 1.6, 0.0, 1.0))
		var step_spd := rig.position.distance_to(prev_pos) / maxf(delta, 0.001)
		rig.set_motion_state(clampf(step_spd / 2.2, 0.0, 1.0), false, false)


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


func get_block_at_world(wpos: Vector3i) -> String:
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return ""
	return ch.get_any_block_id(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D))


func _get_chunk_for_world(wpos: Vector3i) -> VoxelChunk:
	var cc := Vector2i(floori(float(wpos.x) / float(VoxelChunk.W)), floori(float(wpos.z) / float(VoxelChunk.D)))
	return chunks.get(cc, null) as VoxelChunk


func _mark_neighbors_dirty(wpos: Vector3i, urgent: bool = true) -> void:
	var lx := posmod(wpos.x, VoxelChunk.W)
	var lz := posmod(wpos.z, VoxelChunk.D)
	var cc := Vector2i(floori(float(wpos.x) / float(VoxelChunk.W)), floori(float(wpos.z) / float(VoxelChunk.D)))
	for pair in [
		[lx == 0, Vector2i(-1, 0)],
		[lx == VoxelChunk.W - 1, Vector2i(1, 0)],
		[lz == 0, Vector2i(0, -1)],
		[lz == VoxelChunk.D - 1, Vector2i(0, 1)],
	]:
		if bool(pair[0]):
			var ncc: Vector2i = cc + (pair[1] as Vector2i)
			if chunks.has(ncc):
				var nch: VoxelChunk = chunks[ncc]
				nch.is_dirty = true
				if urgent:
					nch.is_urgent_dirty = true


func set_macro_block(wpos: Vector3i, block_id: String, mark_neighbors: bool = true) -> void:
	if wpos.y < 1 or wpos.y >= VoxelChunk.H:
		return
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return
	ch.set_macro(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D), block_id, mark_neighbors)
	if mark_neighbors:
		_mark_neighbors_dirty(wpos, true)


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
	ch.set_micro_cell(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D), primary, accent, orientation, grid, mark_neighbors)
	if mark_neighbors:
		_mark_neighbors_dirty(wpos, true)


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

	var any_solid := false
	for b in grid:
		if b != 0:
			any_solid = true
			break
	if not any_solid:
		ch.set_macro(lx, wpos.y, lz, "", true)
	else:
		ch.is_dirty = true
		ch.is_urgent_dirty = true
	_mark_neighbors_dirty(wpos, true)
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
