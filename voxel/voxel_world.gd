class_name VoxelWorld
extends Node3D
## Streaming Procedural Star Trek Planet Manager (supports all 57 canonical planets).
## Features 128-block vertical world height (54m deep underground + 73m open build sky),
## Godot WorkerThreadPool off-thread chunk generation & meshing, 8 distinct surface biomes,
## 3D interconnected cave networks with cave flora/formations, procedural Star Trek underground
## dungeons & vaults, and distinct surface + subterranean fauna & animated NPCs.

signal planet_changed(planet_def: Dictionary)
signal status_message(msg: String)

const LOAD_RADIUS := 3 # 7x7 chunks = 112m x 112m live area around player
const MAX_INFLIGHT_TASKS := 4
const SURFACE_BASE_Y := 54
const MAX_CAVE_CREATURES := 16
const MAX_AQUATIC_CREATURES := 14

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
var _cave_creatures: Array[Dictionary] = []
var _aquatic_creatures: Array[Dictionary] = []
var _npcs: Array[Dictionary] = []

# Real-time cellular liquid flow simulation (waterfalls + horizontal spreading pools!)
var _liquid_flow_queue: Array[Vector3i] = []
var _liquid_flow_set: Dictionary = {}
var _liquid_spread: Dictionary = {} # Vector3i -> int (0=source, 1..6=flow distance)
var _flow_accum: float = 0.0

var time_of_day: float = 0.34 # 0..1 (0.25=dawn, 0.5=noon, 0.75=dusk, 0.0=midnight)
var day_speed: float = 0.0025
var time_frozen: bool = false
var _last_player_chunk: Vector2i = Vector2i(99999, 99999)
var _spawn_y: float = float(SURFACE_BASE_Y + 1)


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
	if not time_frozen:
		time_of_day = fposmod(time_of_day + delta * day_speed, 1.0)
	_update_day_night()

	# 1. Dispatch up to MAX_INFLIGHT_TASKS background chunk-generation workers
	while _pending_coords.size() > 0 and _inflight_coords.size() < MAX_INFLIGHT_TASKS:
		var cc: Vector2i = _pending_coords.pop_front()
		if chunks.has(cc) or _inflight_coords.has(cc):
			continue
		_inflight_coords[cc] = true
		WorkerThreadPool.add_task(_worker_generate_chunk.bind(cc, _planet_gen_epoch, _gen_cfg))

	# 2. Commit finished background chunks smoothly (up to 2/frame if right next to player, else 1/frame)
	var commits_left := 1
	for _attempt in range(2):
		var ready_payload: Dictionary = {}
		_ready_mutex.lock()
		while _ready_queue.size() > 0:
			var item: Dictionary = _ready_queue.pop_front()
			if int(item.get("epoch", -1)) == _planet_gen_epoch:
				ready_payload = item
				break
		_ready_mutex.unlock()

		if ready_payload.is_empty():
			break
		var cc: Vector2i = ready_payload["cc"]
		_inflight_coords.erase(cc)
		if not chunks.has(cc):
			var d_cheb := 0 if _last_player_chunk.x == 99999 else maxi(absi(cc.x - _last_player_chunk.x), absi(cc.y - _last_player_chunk.y))
			if d_cheb <= LOAD_RADIUS + 2:
				_commit_chunk_payload(ready_payload, true)
				if d_cheb > 1:
					commits_left -= 1
					if commits_left <= 0:
						break
		else:
			break

	# 3. Rebuild player-edited chunks immediately (urgent), budget non-urgent dirty rebuilds to 1/frame
	var non_urgent_done := 0
	for cc in chunks.keys():
		var ch: VoxelChunk = chunks[cc]
		if ch.is_urgent_dirty:
			ch.rebuild_mesh(self)
		elif ch.is_dirty and non_urgent_done == 0:
			ch.rebuild_mesh(self)
			non_urgent_done += 1

	_tick_liquid_flow(delta)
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
	env.glow_intensity = 0.85
	env.glow_bloom = 0.28
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.010
	env.fog_aerial_perspective = 0.65
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.016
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
		"volcanic_crags": nh.frequency = 0.022
		"glacial_ridges": nh.frequency = 0.016
		"tropical_islands": nh.frequency = 0.020
		"cybernetic_grid": nh.frequency = 0.018
		"organic_ocean": nh.frequency = 0.022
		"crystal_basin": nh.frequency = 0.019
		_: nh.frequency = 0.016

	var nd := FastNoiseLite.new()
	nd.seed = pseed + 137
	nd.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nd.frequency = 0.085
	return [nh, nd]


static func _make_cave_noises(pseed: int) -> Array:
	var nw1 := FastNoiseLite.new()
	nw1.seed = pseed + 3101
	nw1.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nw1.frequency = 0.038
	nw1.fractal_octaves = 2

	var nw2 := FastNoiseLite.new()
	nw2.seed = pseed + 6217
	nw2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nw2.frequency = 0.038
	nw2.fractal_octaves = 2

	var nch := FastNoiseLite.new()
	nch.seed = pseed + 9341
	nch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nch.frequency = 0.028
	nch.fractal_octaves = 2

	return [nw1, nw2, nch]


static func _sample_terrain_height(wx: int, wz: int, nh: FastNoiseLite, nd: FastNoiseLite, profile: String) -> int:
	var fx := float(wx)
	var fz := float(wz)
	var n: float = nh.get_noise_2d(fx, fz)
	var d: float = nd.get_noise_2d(fx, fz)
	var raw_h := float(SURFACE_BASE_Y)

	match profile:
		"mesa_canyon":
			var base := float(SURFACE_BASE_Y) + 1.0 + n * 13.0
			var terraced := floorf(base / 3.5) * 3.5
			var frac := fposmod(base, 3.5) / 3.5
			var smooth_step := clampf((frac - 0.72) / 0.28, 0.0, 1.0)
			raw_h = terraced + smooth_step * 3.5 + d * 0.75
		"volcanic_crags":
			var ridge := 1.0 - absf(n)
			var sharp := pow(clampf(ridge, 0.0, 1.0), 1.8) * 18.0
			raw_h = float(SURFACE_BASE_Y - 6) + sharp + d * 2.4
		"glacial_ridges":
			var wave := sin(fx * 0.07 + n * 3.0) * 4.2
			raw_h = float(SURFACE_BASE_Y) + n * 8.5 + wave + d * 1.3
		"tropical_islands":
			var island := n * 9.0 + 0.4
			raw_h = float(SURFACE_BASE_Y - 2) + (island * 1.2 if island > 0.0 else island * 0.8) + d * 1.0
		"cybernetic_grid":
			var gx := floorf(fx / 10.0) * 10.0
			var gz := floorf(fz / 10.0) * 10.0
			var cell_n := nh.get_noise_2d(gx, gz)
			var tier := roundf((cell_n + 0.6) * 4.0) * 2.5
			var trench_x := absi(posmod(wx, 10))
			var trench_z := absi(posmod(wz, 10))
			var trench_dip := -3.0 if (trench_x == 0 or trench_z == 0) else 0.0
			raw_h = float(SURFACE_BASE_Y - 2) + tier + trench_dip
		"organic_ocean":
			var swell := sin(fx * 0.06) * cos(fz * 0.06) * 2.6
			raw_h = float(SURFACE_BASE_Y - 2) + n * 7.8 + swell + d * 1.5
		"crystal_basin":
			var bowl := absf(n) * 15.0
			var step := floorf(bowl / 2.8) * 2.8
			raw_h = float(SURFACE_BASE_Y - 4) + step + d * 1.4
		_:
			raw_h = float(SURFACE_BASE_Y) + n * 10.5 + d * 2.0

	# Flatten smoothly around the starter outpost pad at (0..7, 0..7)
	var dx := fx - 3.0
	var dz := fz - 3.0
	var dist_sq := dx * dx + dz * dz
	if dist_sq < 144.0:
		var dist := sqrt(dist_sq)
		var t := clampf((dist - 5.2) / 6.8, 0.0, 1.0)
		raw_h = lerpf(float(SURFACE_BASE_Y), raw_h, t)

	return clampi(int(round(raw_h)), 36, 78)


static func _is_starter_cave_tunnel(wx: int, wy: int, wz: int) -> bool:
	## Scenic winding cave entrance ~12m east of the starter outpost pad descending smoothly
	## right into the nearby Ancient Subterranean Vault at chunk (1, 0)!
	if wx < 10 or wx > 26 or wz < -4 or wz > 14 or wy < 25 or wy > 64:
		return false
	var t := clampf(float(wx - 11) / 13.0, 0.0, 1.0)
	var center_y := lerpf(float(SURFACE_BASE_Y + 1), 28.0, t)
	var center_z := 5.0 + sin(t * PI * 1.35) * 3.0
	var dy := float(wy) - center_y
	var dz := float(wz) - center_z
	var rad := 2.45 if t > 0.15 else 2.8
	return (dy * dy * 0.85 + dz * dz) <= rad * rad


static func _dungeon_info_for_chunk(cc: Vector2i, pseed: int) -> Dictionary:
	## Returns dungeon center/bounds if this chunk hosts an Ancient Subterranean Vault!
	## Guaranteed discoverable vault in chunk (1, 0) linked to starter cave entrance,
	## plus procedural vaults scattered across every 3x3 chunk region!
	if cc == Vector2i(1, 0):
		return {"has": true, "floor_y": 26, "height": 7, "style_seed": absi(pseed) % 4}
	if absi(cc.x) <= 1 and absi(cc.y) <= 1:
		return {"has": false}
	if posmod(cc.x, 3) == 1 and posmod(cc.y, 3) == 1:
		var h := _fast_hash3(cc.x, 19, cc.y, pseed + 777)
		if (h % 2) == 0:
			var fy := 14 + (h % 16)
			return {"has": true, "floor_y": fy, "height": 7, "style_seed": (h >> 4) % 4}
	return {"has": false}


static func _is_cave_carved_at(wx: int, wy: int, wz: int, surface_h: int, nw1: FastNoiseLite, nw2: FastNoiseLite, nch: FastNoiseLite) -> bool:
	if wy <= 2 or wy > surface_h + 2:
		return false
	# Keep starter outpost pad solid right underneath it so player never falls out of spawn
	if wx >= -2 and wx <= 9 and wz >= -2 and wz <= 9 and wy >= SURFACE_BASE_Y - 8:
		return false
	if _is_starter_cave_tunnel(wx, wy, wz):
		return true
	var fx := float(wx)
	var fy := float(wy)
	var fz := float(wz)
	# 1. Winding spaghetti tunnels (Minecraft-style dual-ridge worm intersection)
	var w1 := absf(nw1.get_noise_3d(fx, fy * 1.35, fz))
	var w2 := absf(nw2.get_noise_3d(fx, fy * 1.35, fz))
	var tunnel_thresh := 0.145 if wy < surface_h - 4 else 0.115
	if w1 < tunnel_thresh and w2 < tunnel_thresh:
		return true
	# 2. Vast vaulted deep underground caverns / grottoes (y = 7..36)
	if wy >= 7 and wy <= 36 and wy < surface_h - 6:
		var ch := nch.get_noise_3d(fx, fy * 1.6, fz)
		if ch > 0.43:
			return true
	return false


func beam_to_planet(planet_id: String) -> void:
	var pdef: Dictionary = AssetCatalog.planets_by_id.get(planet_id, {})
	if pdef.is_empty() and AssetCatalog.planets.size() > 0:
		pdef = AssetCatalog.planets[0]
	current_planet = pdef
	GameState.current_planet_id = String(pdef.get("id", "earth"))
	GameState.mark_planet_visited(GameState.current_planet_id)
	current_biome_profile = classify_biome_profile(String(pdef.get("biome_type", "temperate_class_m")))

	_planet_gen_epoch += 1
	_ready_mutex.lock()
	_ready_queue.clear()
	_ready_mutex.unlock()
	_inflight_coords.clear()
	_pending_coords.clear()

	for cc in chunks.keys():
		(chunks[cc] as Node).queue_free()
	chunks.clear()
	for child in _entities_root.get_children():
		child.queue_free()
	_creatures.clear()
	_cave_creatures.clear()
	_aquatic_creatures.clear()
	_npcs.clear()
	_liquid_flow_queue.clear()
	_liquid_flow_set.clear()
	_liquid_spread.clear()
	_last_player_chunk = Vector2i(99999, 99999)

	var pseed: int = absi(hash(GameState.current_planet_id)) + GameState.world_seed
	var np := _make_noise_pair(pseed, current_biome_profile)
	_noise_h = np[0]
	_noise_detail = np[1]

	var pal: Dictionary = current_planet.get("block_palette", {})
	var water_lvl := SURFACE_BASE_Y - 4
	if current_biome_profile == "organic_ocean":
		water_lvl = SURFACE_BASE_Y - 1
	elif current_biome_profile == "tropical_islands":
		water_lvl = SURFACE_BASE_Y - 2
	elif current_biome_profile == "mesa_canyon":
		water_lvl = SURFACE_BASE_Y - 8
	elif current_biome_profile == "cybernetic_grid":
		water_lvl = SURFACE_BASE_Y - 6

	var cave_liq := "trill_pool"
	if current_biome_profile == "volcanic_crags" or current_biome_profile == "mesa_canyon":
		cave_liq = "vulcan_lava"
	elif current_biome_profile == "organic_ocean":
		cave_liq = String(pal.get("liquid", "great_link_gold"))
	elif current_biome_profile == "glacial_ridges":
		cave_liq = "andoria_glacier"

	var cave_flora := "flora_biolum_shroom"
	if current_biome_profile == "glacial_ridges" or current_biome_profile == "crystal_basin":
		cave_flora = "talos_singing_plant"
	elif current_biome_profile == "volcanic_crags":
		cave_flora = "flora_klingon_moss"
	elif current_biome_profile == "cybernetic_grid":
		cave_flora = "borg_alcove_glow"

	_gen_cfg = {
		"planet_id": GameState.current_planet_id,
		"pseed": pseed,
		"biome_profile": current_biome_profile,
		"faction": String(pdef.get("faction", "Federation")),
		"water_level": water_lvl,
		"b_surf": String(pal.get("surface", "earth_grass")),
		"b_sub": String(pal.get("subsurface", "earth_soil")),
		"b_rock": String(pal.get("rock", "earth_stone")),
		"b_deep": "remus_basalt" if current_biome_profile != "crystal_basin" else "trill_cave_stone",
		"b_liq": String(pal.get("liquid", "earth_water")),
		"b_cave_liq": cave_liq,
		"b_flora": String(pal.get("flora", "earth_leaves")),
		"b_cave_flora": cave_flora,
		"b_ore": String(pal.get("scannable_mineral", "ore_dilithium")),
		"b_arch": String(pal.get("architecture", "sf_tng_hull")),
	}

	var env_cfg: Dictionary = pdef.get("environment", {})
	_sky_mat.sky_top_color = Color(String(env_cfg.get("sky_top", "#2563eb")))
	_sky_mat.sky_horizon_color = Color(String(env_cfg.get("sky_bot", "#e0f2fe")))
	_sky_mat.ground_horizon_color = Color(String(env_cfg.get("sky_mid", "#7dd3fc")))
	_sky_mat.ground_bottom_color = Color(String(env_cfg.get("sky_top", "#1e3a5f"))).darkened(0.6)
	var fog_col := Color(String(env_cfg.get("fog_hex", "#b6d8f2")))
	_env.environment.fog_light_color = fog_col
	_env.environment.fog_density = clampf(float(env_cfg.get("fog_density", 0.0014)) * 6.5, 0.005, 0.016)
	_env.environment.volumetric_fog_albedo = fog_col
	_env.environment.volumetric_fog_density = clampf(float(env_cfg.get("fog_density", 0.0014)) * 10.0, 0.009, 0.028)
	_sun.light_color = Color(String(env_cfg.get("sun_color", "#fff4db")))

	# Build center 3x3 chunks synchronously so player spawns immediately onto solid ground
	var center_spawns: Array = []
	var center_water_spawns: Array = []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cc := Vector2i(dx, dz)
			var payload := _generate_chunk_data(cc, _planet_gen_epoch, _gen_cfg, false)
			_commit_chunk_payload(payload, false)
			for sp in payload.get("cave_spawns", []):
				center_spawns.append(sp)
			for wsp in payload.get("water_spawns", []):
				center_water_spawns.append(wsp)

	_build_starter_outpost()

	for cc in chunks.keys():
		(chunks[cc] as VoxelChunk).rebuild_mesh(self)

	_spawn_peaceful_life()
	_spawn_cave_creatures_list(center_spawns)
	_spawn_aquatic_creatures_list(center_water_spawns)

	if _celestial_sky != null:
		_celestial_sky.build_for_planet(current_planet)
	planet_changed.emit(current_planet)
	status_message.emit("Transporter lock: %s (%s | 128m Depth+Sky | Cave Entrance East!)" % [
		String(pdef.get("name", "")), current_biome_profile.replace("_", " ").capitalize()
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

	# Unload distant chunks & distant cave creatures
	var to_unload: Array[Vector2i] = []
	for cc in chunks.keys():
		if maxi(absi(cc.x - pc.x), absi(cc.y - pc.y)) > LOAD_RADIUS + 2:
			to_unload.append(cc)
	for cc in to_unload:
		(chunks[cc] as Node).queue_free()
		chunks.erase(cc)

	var ci := _cave_creatures.size() - 1
	while ci >= 0:
		var entry: Dictionary = _cave_creatures[ci]
		var n: Node3D = entry["node"]
		if n.position.distance_to(world_pos) > 76.0:
			n.queue_free()
			_cave_creatures.remove_at(ci)
		ci -= 1

	var ai := _aquatic_creatures.size() - 1
	while ai >= 0:
		var entry: Dictionary = _aquatic_creatures[ai]
		var n: Node3D = entry["node"]
		if n.position.distance_to(world_pos) > 76.0:
			n.queue_free()
			_aquatic_creatures.remove_at(ai)
		ai -= 1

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
	## 100% thread-safe 128-height terrain + 3D cave network + underground dungeons +
	## surface & cave flora + cave creature spawn scanner + precomputed mesh builder!
	var pseed: int = int(cfg["pseed"])
	var profile: String = String(cfg["biome_profile"])
	var water_level: int = int(cfg["water_level"])
	var b_surf: String = String(cfg["b_surf"])
	var b_sub: String = String(cfg["b_sub"])
	var b_rock: String = String(cfg["b_rock"])
	var b_deep: String = String(cfg["b_deep"])
	var b_liq: String = String(cfg["b_liq"])
	var b_cave_liq: String = String(cfg["b_cave_liq"])
	var b_flora: String = String(cfg["b_flora"])
	var b_cave_flora: String = String(cfg["b_cave_flora"])
	var b_ore: String = String(cfg["b_ore"])
	var b_arch: String = String(cfg["b_arch"])

	var np := _make_noise_pair(pseed, profile)
	var nh: FastNoiseLite = np[0]
	var nd: FastNoiseLite = np[1]
	var cnoises := _make_cave_noises(pseed)
	var nw1: FastNoiseLite = cnoises[0]
	var nw2: FastNoiseLite = cnoises[1]
	var nch: FastNoiseLite = cnoises[2]

	var macro_ids := PackedInt32Array()
	macro_ids.resize(VoxelChunk.W * VoxelChunk.H * VoxelChunk.D)
	var palette: Array[String] = []
	var palette_lookup: Dictionary = {}
	var max_y_arr := [0]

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
		if lx < 0 or lx >= VoxelChunk.W or ly < 0 or ly >= VoxelChunk.H or lz < 0 or lz >= VoxelChunk.D:
			return
		var pid: int = get_pid.call(bid)
		macro_ids[(ly * VoxelChunk.D + lz) * VoxelChunk.W + lx] = pid
		if pid > 0 and ly > int(max_y_arr[0]):
			max_y_arr[0] = ly

	var pid_surf: int = get_pid.call(b_surf)
	var pid_sub: int = get_pid.call(b_sub)
	var pid_rock: int = get_pid.call(b_rock)
	var pid_deep: int = get_pid.call(b_deep)
	var pid_liq: int = get_pid.call(b_liq)
	var pid_cave_liq: int = get_pid.call(b_cave_liq)
	var pid_cave_flora: int = get_pid.call(b_cave_flora)
	var pid_ore_surface: int = get_pid.call(b_ore)
	var pid_ore_mid: int = get_pid.call("ore_pergium" if (pseed % 2 == 0) else "ore_latinum_raw")
	var pid_ore_deep: int = get_pid.call("ore_dilithium")
	var pid_ore_rare: int = get_pid.call("ore_chroniton" if (pseed % 2 == 0) else "ore_benamite")
	var pid_arch: int = get_pid.call(b_arch)
	var pid_bedrock: int = get_pid.call("remus_basalt")

	var base_x := cc.x * VoxelChunk.W
	var base_z := cc.y * VoxelChunk.D
	var stride_y := VoxelChunk.W * VoxelChunk.D

	var heights := PackedInt32Array()
	heights.resize(VoxelChunk.W * VoxelChunk.D)
	var max_surf_h := 0
	for lz in range(VoxelChunk.D):
		for lx in range(VoxelChunk.W):
			var h := _sample_terrain_height(base_x + lx, base_z + lz, nh, nd, profile)
			heights[lz * VoxelChunk.W + lx] = h
			if h > max_surf_h:
				max_surf_h = h

	# Precompute fast 2x2x2 PADDED coarse cave grid (11 x cy x 11 covering x=-2..18, z=-2..18)
	# so BOTH interior cells AND all 4 chunk-border neighbor slices evaluate IDENTICAL trilinear caves
	# (eliminating any possibility of invisible solid border blocks)!
	var max_cave_y := mini(max_surf_h + 6, VoxelChunk.H - 2)
	var c_ny := (max_cave_y >> 1) + 2
	var c_plane := 121 # 11 * 11
	var coarse_w1 := PackedFloat32Array(); coarse_w1.resize(c_plane * c_ny)
	var coarse_w2 := PackedFloat32Array(); coarse_w2.resize(c_plane * c_ny)
	var coarse_ch := PackedFloat32Array(); coarse_ch.resize(c_plane * c_ny)
	for cy in range(c_ny):
		var fy := float(cy * 2)
		var y_off := cy * c_plane
		for cz in range(11):
			var fz := float(base_z + (cz - 1) * 2)
			var yz_off := y_off + cz * 11
			for cx in range(11):
				var fx := float(base_x + (cx - 1) * 2)
				var idx := yz_off + cx
				coarse_w1[idx] = nw1.get_noise_3d(fx, fy * 1.35, fz)
				coarse_w2[idx] = nw2.get_noise_3d(fx, fy * 1.35, fz)
				coarse_ch[idx] = nch.get_noise_3d(fx, fy * 1.6, fz)

	# 1. Generate 128-tall terrain columns + carve 3D caves + deep stratified ores
	for lz in range(VoxelChunk.D):
		for lx in range(VoxelChunk.W):
			var wx := base_x + lx
			var wz := base_z + lz
			var h := heights[lz * VoxelChunk.W + lx]
			var col_off := lz * VoxelChunk.W + lx
			var top_y := maxi(h, water_level)
			if top_y > int(max_y_arr[0]):
				max_y_arr[0] = top_y

			var pad_protected := (wx >= -2 and wx <= 9 and wz >= -2 and wz <= 9)

			for ly in range(h + 1):
				if ly == 0:
					macro_ids[col_off] = pid_bedrock
					continue

				var carved := _sample_padded_cave_carved(lx, ly, lz, wx, wz, h, pad_protected, coarse_w1, coarse_w2, coarse_ch, c_ny)
				if carved:
					# Deep subterranean glowing pools / magma lakes at bottom of lowest caves!
					if ly <= 7:
						macro_ids[ly * stride_y + col_off] = pid_cave_liq
					elif h < water_level and ly <= water_level:
						# Underwater seabed cave openings fill naturally with ocean liquid instead of air pockets
						macro_ids[ly * stride_y + col_off] = pid_liq
					continue

				# Solid block stratum + depth-tiered scannable Star Trek mineral veins
				var chosen := pid_rock
				if ly == h:
					if profile == "cybernetic_grid" and (posmod(wx, 10) == 1 or posmod(wz, 10) == 1):
						chosen = pid_arch
					elif h >= water_level:
						chosen = pid_surf
					else:
						chosen = pid_sub
				elif ly >= h - 3:
					chosen = pid_sub
				elif ly <= 18:
					chosen = pid_deep
					var oh := _fast_hash3(wx, ly, wz, pseed) % 100
					if oh == 0 or oh == 1:
						chosen = pid_ore_rare
					elif oh >= 2 and oh <= 6:
						chosen = pid_ore_deep
				elif ly <= 38:
					var oh := _fast_hash3(wx, ly, wz, pseed) % 100
					if oh >= 0 and oh <= 3:
						chosen = pid_ore_mid
					elif oh == 4:
						chosen = pid_ore_surface
				else:
					if (_fast_hash3(wx, ly, wz, pseed) % 45) == 0:
						chosen = pid_ore_surface

				macro_ids[ly * stride_y + col_off] = chosen

			if h < water_level:
				for ly in range(h + 1, water_level + 1):
					macro_ids[ly * stride_y + col_off] = pid_liq

	# 2. Carve & Furnish Procedural Underground Star Trek Dungeons / Ancient Vaults!
	var cave_spawns: Array = []
	var d_info := _dungeon_info_for_chunk(cc, pseed)
	if bool(d_info.get("has", false)):
		var fy := int(d_info["floor_y"])
		var dh := int(d_info["height"])
		var style := int(d_info["style_seed"])
		_build_underground_dungeon_raw(set_cell, fy, dh, style, profile, b_arch, b_cave_liq, b_ore)
		# Record guaranteed dungeon guardian + cave creature spawn inside the vault!
		cave_spawns.append({
			"pos": Vector3(float(base_x) + 8.5, float(fy + 1), float(base_z) + 5.5),
			"is_dungeon": true,
			"headroom": dh - 2,
		})
		cave_spawns.append({
			"pos": Vector3(float(base_x) + 5.5, float(fy + 1), float(base_z) + 10.5),
			"is_dungeon": false,
			"headroom": dh - 2,
		})

	# 3. Decorate Carved Caves with Unique Underground Flora, Stalactites, Stalagmites & Glow Vines!
	var dungeon_floor := int(d_info.get("floor_y", -99))
	var dungeon_ceil := dungeon_floor + int(d_info.get("height", 0))
	for lz in range(1, VoxelChunk.D - 1):
		for lx in range(1, VoxelChunk.W - 1):
			var wx := base_x + lx
			var wz := base_z + lz
			var h := heights[lz * VoxelChunk.W + lx]
			var col_off := lz * VoxelChunk.W + lx
			var max_scan := mini(h - 3, 48)
			var ly := 8
			while ly < max_scan:
				var cur := macro_ids[ly * stride_y + col_off]
				if cur == 0:
					# Skip decorating directly inside dungeon room interior
					if bool(d_info.get("has", false)) and lx >= 2 and lx <= 13 and lz >= 2 and lz <= 13 and ly >= dungeon_floor and ly <= dungeon_ceil:
						ly += 1
						continue
					var below := macro_ids[(ly - 1) * stride_y + col_off]
					var above := macro_ids[(ly + 1) * stride_y + col_off]

					# Measure local cavern headroom above floor
					if below > 0 and below != pid_cave_liq and below != pid_liq:
						var headroom := 0
						while ly + headroom < max_scan and macro_ids[(ly + headroom) * stride_y + col_off] == 0 and headroom < 10:
							headroom += 1

						var chsh := _fast_hash3(wx, ly, wz, pseed + 409) % 100
						if headroom >= 4 and chsh < 7:
							# Rising Stalagmite spire
							var sh := 1 + (chsh % mini(3, headroom - 2))
							var sp_blk := pid_deep if ly <= 20 else pid_rock
							for sy in range(sh):
								macro_ids[(ly + sy) * stride_y + col_off] = sp_blk
						elif headroom >= 3 and chsh >= 10 and chsh <= 19:
							# Glowing Bioluminescent Cave Mushroom / Flora illuminating the cavern!
							macro_ids[ly * stride_y + col_off] = pid_cave_flora
							if headroom >= 5 and chsh == 15 and lx >= 2 and lx <= 13 and lz >= 2 and lz <= 13:
								# Giant underground glowing mushroom cap!
								macro_ids[(ly + 1) * stride_y + col_off] = pid_rock
								macro_ids[(ly + 2) * stride_y + col_off] = pid_cave_flora
								macro_ids[(ly + 2) * stride_y + col_off + 1] = pid_cave_flora
								macro_ids[(ly + 2) * stride_y + col_off - 1] = pid_cave_flora
								macro_ids[(ly + 2) * stride_y + col_off + VoxelChunk.W] = pid_cave_flora
								macro_ids[(ly + 2) * stride_y + col_off - VoxelChunk.W] = pid_cave_flora
						elif headroom >= 2 and (chsh == 44 or chsh == 45):
							# Protruding glowing deep crystal shard cluster
							macro_ids[ly * stride_y + col_off] = pid_ore_deep if ly <= 24 else pid_ore_surface
						elif headroom >= 3 and cave_spawns.size() < 2 and chsh == 77:
							# Record verified cave creature spawn pocket!
							cave_spawns.append({
								"pos": Vector3(float(wx) + 0.5, float(ly), float(wz) + 0.5),
								"is_dungeon": false,
								"headroom": headroom,
							})

					# Ceiling stalactites & hanging bioluminescent spore vines!
					if above > 0 and above != pid_cave_liq and above != pid_liq:
						var drop := 0
						while ly - drop > 8 and macro_ids[(ly - drop) * stride_y + col_off] == 0 and drop < 7:
							drop += 1
						var vhsh := _fast_hash3(wx, ly, wz, pseed + 823) % 100
						if drop >= 4 and vhsh < 8:
							# Hanging tapered stone/crystal stalactite
							var slen := 1 + (vhsh % mini(3, drop - 2))
							var st_blk := pid_deep if ly <= 22 else pid_rock
							for sy in range(slen):
								macro_ids[(ly - sy) * stride_y + col_off] = st_blk
						elif drop >= 4 and vhsh >= 20 and vhsh <= 27:
							# Glowing hanging cave vine / spore tendril!
							var vlen := 1 + (vhsh % mini(3, drop - 2))
							for sy in range(vlen):
								macro_ids[(ly - sy) * stride_y + col_off] = pid_cave_flora
				ly += 1

	# 4. Place Surface Biome Flora, Landforms, Mineral Outcrops & Underwater Aquatic Spawn Scanner
	var water_spawns: Array = []
	for lz in range(2, VoxelChunk.D - 2):
		for lx in range(2, VoxelChunk.W - 2):
			var wx := base_x + lx
			var wz := base_z + lz
			var dx := float(wx) - 3.0
			var dz := float(wz) - 3.0
			if dx * dx + dz * dz < 100.0:
				continue

			var h := heights[lz * VoxelChunk.W + lx]
			if h <= water_level - 2 and water_spawns.size() < 2:
				var wsh := _fast_hash3(wx, water_level, wz, pseed + 613) % 64
				if wsh == 11:
					var swim_y := lerpf(float(h + 1), float(water_level) - 0.5, 0.55)
					water_spawns.append({
						"pos": Vector3(float(wx) + 0.5, swim_y, float(wz) + 0.5),
						"min_y": float(h + 1),
						"max_y": float(water_level) - 0.45,
					})
			# Don't place surface tree floating over a carved surface cave mouth!
			if macro_ids[h * stride_y + lz * VoxelChunk.W + lx] <= 0:
				continue

			var hsh := _fast_hash3(wx, h, wz, pseed + 53) % 1000
			if h >= water_level:
				if hsh < 14:
					_place_biome_flora_raw(set_cell, profile, lx, h, lz, hsh, b_surf, b_rock, b_flora, b_arch, b_ore)
				elif hsh >= 420 and hsh <= 425:
					set_cell.call(lx, h + 1, lz, b_ore)
					if hsh % 2 == 0:
						set_cell.call(lx, h + 2, lz, b_ore)
				elif hsh >= 700 and hsh <= 708:
					var detail_blk := b_flora if (hsh % 2 == 0) else b_rock
					set_cell.call(lx, h + 1, lz, detail_blk)
			elif profile == "tropical_islands" and h >= water_level - 3 and hsh < 18:
				set_cell.call(lx, h + 1, lz, "risa_coral")
				set_cell.call(lx, h + 2, lz, "risa_coral")
				if hsh % 2 == 0:
					set_cell.call(lx + 1, h + 2, lz, "risa_coral")

	# 5. Precompute exact cave-aware border solidity slices & build mesh arrays off-thread!
	var buckets: Dictionary = {}
	if build_arrays:
		var border_px := PackedByteArray(); border_px.resize(VoxelChunk.H * VoxelChunk.D)
		var border_nx := PackedByteArray(); border_nx.resize(VoxelChunk.H * VoxelChunk.D)
		var border_pz := PackedByteArray(); border_pz.resize(VoxelChunk.H * VoxelChunk.W)
		var border_nz := PackedByteArray(); border_nz.resize(VoxelChunk.H * VoxelChunk.W)

		var b_liq_is_liquid := VoxelChunk.is_liquid_id(b_liq)
		var b_cave_liq_is_liquid := VoxelChunk.is_liquid_id(b_cave_liq)
		var d_px := _dungeon_info_for_chunk(cc + Vector2i(1, 0), pseed)
		var d_nx := _dungeon_info_for_chunk(cc + Vector2i(-1, 0), pseed)
		var d_pz := _dungeon_info_for_chunk(cc + Vector2i(0, 1), pseed)
		var d_nz := _dungeon_info_for_chunk(cc + Vector2i(0, -1), pseed)

		for i in range(VoxelChunk.D):
			var wz_i := base_z + i
			var h_px := _sample_terrain_height(base_x + VoxelChunk.W, wz_i, nh, nd, profile)
			var h_nx := _sample_terrain_height(base_x - 1, wz_i, nh, nd, profile)
			var top_px := maxi(h_px, water_level)
			var top_nx := maxi(h_nx, water_level)
			for y in range(top_px + 1):
				border_px[y * VoxelChunk.D + i] = _border_cell_kind_padded(VoxelChunk.W, y, i, base_x + VoxelChunk.W, wz_i, h_px, water_level, b_liq_is_liquid, b_cave_liq_is_liquid, coarse_w1, coarse_w2, coarse_ch, c_ny, d_px, i)
			for y in range(top_nx + 1):
				border_nx[y * VoxelChunk.D + i] = _border_cell_kind_padded(-1, y, i, base_x - 1, wz_i, h_nx, water_level, b_liq_is_liquid, b_cave_liq_is_liquid, coarse_w1, coarse_w2, coarse_ch, c_ny, d_nx, i)

		for i in range(VoxelChunk.W):
			var wx_i := base_x + i
			var h_pz := _sample_terrain_height(wx_i, base_z + VoxelChunk.D, nh, nd, profile)
			var h_nz := _sample_terrain_height(wx_i, base_z - 1, nh, nd, profile)
			var top_pz := maxi(h_pz, water_level)
			var top_nz := maxi(h_nz, water_level)
			for y in range(top_pz + 1):
				border_pz[y * VoxelChunk.W + i] = _border_cell_kind_padded(i, y, VoxelChunk.D, wx_i, base_z + VoxelChunk.D, h_pz, water_level, b_liq_is_liquid, b_cave_liq_is_liquid, coarse_w1, coarse_w2, coarse_ch, c_ny, d_pz, i)
			for y in range(top_nz + 1):
				border_nz[y * VoxelChunk.W + i] = _border_cell_kind_padded(i, y, -1, wx_i, base_z - 1, h_nz, water_level, b_liq_is_liquid, b_cave_liq_is_liquid, coarse_w1, coarse_w2, coarse_ch, c_ny, d_nz, i)

		buckets = VoxelChunk.build_macro_arrays_pure(
			macro_ids, palette, int(max_y_arr[0]),
			border_px, border_nx, border_pz, border_nz
		)

	return {
		"cc": cc,
		"epoch": epoch,
		"macro_ids": macro_ids,
		"palette": palette,
		"palette_lookup": palette_lookup,
		"max_y": int(max_y_arr[0]),
		"buckets": buckets,
		"cave_spawns": cave_spawns,
		"water_spawns": water_spawns,
	}


static func _sample_padded_cave_carved(
	lx: int, ly: int, lz: int, wx: int, wz: int, h: int, pad_protected: bool,
	coarse_w1: PackedFloat32Array, coarse_w2: PackedFloat32Array, coarse_ch: PackedFloat32Array, c_ny: int
) -> bool:
	## Exact padded-grid trilinear cave test shared identically by interior voxels AND all 4 chunk borders!
	if ly < 3 or (pad_protected and ly >= SURFACE_BASE_Y - 8):
		return false
	if _is_starter_cave_tunnel(wx, ly, wz):
		return true
	var cy0 := ly >> 1
	if cy0 + 1 >= c_ny:
		return false
	var px := lx + 2 # shift [-2..17] -> [0..19] so >>1 maps cleanly to [0..9]!
	var pz := lz + 2
	var cx0 := px >> 1
	var cz0 := pz >> 1
	var fx_t := float(px & 1) * 0.5
	var fz_t := float(pz & 1) * 0.5
	var fy_t := float(ly & 1) * 0.5
	var i000 := cy0 * 121 + cz0 * 11 + cx0
	var i100 := i000 + 1
	var i010 := i000 + 11
	var i110 := i010 + 1
	var i001 := i000 + 121
	var i101 := i001 + 1
	var i011 := i001 + 11
	var i111 := i011 + 1

	var w1 := _trilerp(coarse_w1, i000, i100, i010, i110, i001, i101, i011, i111, fx_t, fy_t, fz_t)
	var w2 := _trilerp(coarse_w2, i000, i100, i010, i110, i001, i101, i011, i111, fx_t, fy_t, fz_t)
	var t_thresh := 0.145 if ly < h - 4 else 0.115
	if absf(w1) < t_thresh and absf(w2) < t_thresh:
		return true
	if ly >= 7 and ly <= 36 and ly < h - 6:
		var chv := _trilerp(coarse_ch, i000, i100, i010, i110, i001, i101, i011, i111, fx_t, fy_t, fz_t)
		if chv > 0.43:
			return true
	return false


static func _border_cell_kind_padded(
	lx: int, y: int, lz: int, wx: int, wz: int, h: int, water_level: int,
	surf_is_liq: bool, cave_is_liq: bool,
	coarse_w1: PackedFloat32Array, coarse_w2: PackedFloat32Array, coarse_ch: PackedFloat32Array,
	c_ny: int, nb_dungeon: Dictionary, edge_i: int
) -> int:
	## Exact 3-state chunk-border kind: 0 = air, 1 = opaque solid, 2 = liquid.
	if y <= 0:
		return 1
	if bool(nb_dungeon.get("has", false)):
		var fy := int(nb_dungeon["floor_y"])
		if (edge_i == 7 or edge_i == 8) and y >= fy + 1 and y <= fy + 4:
			return 0
	if y > h:
		if y <= water_level:
			return 2 if surf_is_liq else 1
		return 0
	var pad_protected := (wx >= -2 and wx <= 9 and wz >= -2 and wz <= 9)
	if _sample_padded_cave_carved(lx, y, lz, wx, wz, h, pad_protected, coarse_w1, coarse_w2, coarse_ch, c_ny):
		if y <= 7:
			return 2 if cave_is_liq else 1
		if h < water_level and y <= water_level:
			return 2 if surf_is_liq else 1
		return 0
	return 1


static func _trilerp(arr: PackedFloat32Array, i000: int, i100: int, i010: int, i110: int, i001: int, i101: int, i011: int, i111: int, fx: float, fy: float, fz: float) -> float:
	var c00 := lerpf(arr[i000], arr[i100], fx)
	var c10 := lerpf(arr[i010], arr[i110], fx)
	var c01 := lerpf(arr[i001], arr[i101], fx)
	var c11 := lerpf(arr[i011], arr[i111], fx)
	var c0 := lerpf(c00, c10, fz)
	var c1 := lerpf(c01, c11, fz)
	return lerpf(c0, c1, fy)


static func _build_underground_dungeon_raw(
	set_cell: Callable,
	fy: int,
	dh: int,
	style: int,
	profile: String,
	b_arch: String,
	b_cave_liq: String,
	b_ore: String
) -> void:
	## Builds a dramatic Star Trek Underground Vault / Ancient Dungeon Chamber (12x7x12)
	## with pillared colonnades, illuminated floor conduits, recessed archways, central
	## scannable Artifact Pedestal, and 4 outward connector tunnels into adjacent caves!
	var wall_blk := "tech_iconian_stone"
	var floor_blk := "cardassia_stone"
	var trim_blk := "bajoran_gold_filigree"
	var light_blk := "ore_chroniton"
	var core_blk := "tech_omega_node"

	if style == 1 or profile == "cybernetic_grid":
		# Borg Sub-Surface Regeneration Alcove Node
		wall_blk = "borg_hull"
		floor_blk = "sf_jefferies_grate"
		trim_blk = "borg_hull"
		light_blk = "borg_alcove_glow"
		core_blk = "ore_benamite"
	elif style == 2:
		# Ancient Precursor / Vulcan / Bajoran Subterranean Temple Crypt
		wall_blk = "bajoran_sandstone" if profile != "mesa_canyon" else "vulcan_stone"
		floor_blk = "betazed_marble" if profile != "volcanic_crags" else "qonos_crag"
		trim_blk = "bajoran_gold_filigree"
		light_blk = b_cave_liq
		core_blk = "ore_dilithium"
	elif style == 3:
		# Abandoned Deep-Crust Dilithium Mining Vault
		wall_blk = b_arch
		floor_blk = "sf_ds9_alloy"
		trim_blk = "klingon_bulkhead"
		light_blk = "sf_ceiling_light"
		core_blk = "ore_pergium"

	# 1. Construct outer shell (x=2..13, z=2..13, y=fy..fy+dh) and carve interior air
	for ly in range(fy, fy + dh + 1):
		for lz in range(2, 14):
			for lx in range(2, 14):
				var is_shell := (lx == 2 or lx == 13 or lz == 2 or lz == 13 or ly == fy or ly == fy + dh)
				if not is_shell:
					set_cell.call(lx, ly, lz, "")
					continue
				if ly == fy:
					# Floor with glowing geometric energy conduit cross!
					if (lx == 7 or lx == 8 or lz == 7 or lz == 8) and lx >= 4 and lx <= 11 and lz >= 4 and lz <= 11:
						set_cell.call(lx, ly, lz, light_blk)
					else:
						set_cell.call(lx, ly, lz, floor_blk)
				elif ly == fy + dh:
					# Vaulted ceiling with recessed center skylight luminaire!
					if lx >= 6 and lx <= 9 and lz >= 6 and lz <= 9:
						set_cell.call(lx, ly, lz, light_blk)
					else:
						set_cell.call(lx, ly, lz, wall_blk)
				else:
					var is_band := (ly == fy + 3)
					set_cell.call(lx, ly, lz, trim_blk if is_band else wall_blk)

	# 2. Four monumental illuminated interior pillars
	for px: int in [5, 10]:
		for pz: int in [5, 10]:
			for ly in range(fy + 1, fy + dh):
				set_cell.call(px, ly, pz, light_blk if (ly == fy + 3) else trim_blk)

	# 3. Central Raised Artifact Shrine & Rare Crystal Treasure Pedestal!
	for sx in range(7, 9):
		for sz in range(7, 9):
			set_cell.call(sx, fy + 1, sz, trim_blk)
	set_cell.call(7, fy + 2, 7, core_blk)
	set_cell.call(8, fy + 2, 8, b_ore)

	# 4. Carve 4 arched dungeon entryways extending to the chunk edges so caves break right into the vault!
	for ly in range(fy + 1, fy + 5):
		for w_off in [7, 8]:
			for ex in [0, 1, 2, 13, 14, 15]:
				set_cell.call(ex, ly, w_off, "")
			for ez in [0, 1, 2, 13, 14, 15]:
				set_cell.call(w_off, ly, ez, "")
	# Solid floor strips under the 4 entryways
	for w_off in [7, 8]:
		for ex in [0, 1, 14, 15]:
			set_cell.call(ex, fy, w_off, floor_blk)
		for ez in [0, 1, 14, 15]:
			set_cell.call(w_off, fy, ez, floor_blk)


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
				set_cell.call(lx, h + 1, lz, b_rock)
				set_cell.call(lx + 1, h + 1, lz, b_flora)
				set_cell.call(lx - 1, h + 1, lz, b_flora)
				set_cell.call(lx, h + 2, lz, b_flora)

		"tropical_islands":
			if variant % 2 == 0:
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
				set_cell.call(lx, h + 1, lz, "risa_coral")
				set_cell.call(lx, h + 2, lz, "risa_coral")
				set_cell.call(lx + 1, h + 2, lz, "risa_coral")
				set_cell.call(lx - 1, h + 2, lz, "risa_coral")
				set_cell.call(lx + 1, h + 3, lz, "risa_coral")

		"mesa_canyon":
			if variant % 2 == 0:
				var ch := 4 + (variant % 3)
				for ty in range(1, ch + 1):
					set_cell.call(lx, h + ty, lz, b_flora)
				set_cell.call(lx + 1, h + 2, lz, b_flora)
				set_cell.call(lx + 1, h + 3, lz, b_flora)
				set_cell.call(lx + 1, h + 4, lz, b_flora)
				set_cell.call(lx - 1, h + 3, lz, b_flora)
				set_cell.call(lx - 1, h + 4, lz, b_flora)
			else:
				set_cell.call(lx, h + 1, lz, b_rock)
				set_cell.call(lx + 1, h + 1, lz, b_rock)
				set_cell.call(lx, h + 2, lz, b_rock)
				set_cell.call(lx, h + 3, lz, b_rock)
				for fz in range(-1, 2):
					for fx in range(-1, 2):
						set_cell.call(lx + fx, h + 4, lz + fz, b_arch)

		"glacial_ridges":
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
				for fz in range(-1, 2):
					for fx in range(-1, 2):
						set_cell.call(lx + fx, h + 1, lz + fz, b_flora)
				set_cell.call(lx, h + 2, lz, b_flora)
				set_cell.call(lx + 1, h + 2, lz, b_flora)
				set_cell.call(lx, h + 3, lz, b_ore)

		"crystal_basin":
			if variant % 2 == 0:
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
				set_cell.call(cx + 2, h + 4, lz, b_ore)
				set_cell.call(cx - 2, h + 4, lz, b_ore)
			else:
				for ty in range(1, 5):
					set_cell.call(lx, h + ty, lz, b_flora)
				for ty in range(1, 3):
					set_cell.call(lx + 1, h + ty, lz + 1, b_ore)
					set_cell.call(lx - 1, h + ty, lz, b_flora)

		"cybernetic_grid":
			var ph := 5 + (variant % 3)
			for ty in range(1, ph + 1):
				var blk := b_flora if (ty == 3 or ty == ph) else b_arch
				set_cell.call(lx, h + ty, lz, blk)
			set_cell.call(lx + 1, h + ph - 1, lz, b_arch)
			set_cell.call(lx - 1, h + ph - 1, lz, b_arch)
			set_cell.call(lx, h + ph - 1, lz + 1, b_arch)
			set_cell.call(lx, h + ph - 1, lz - 1, b_arch)
			set_cell.call(lx + 1, h + ph, lz, b_ore)

		"organic_ocean":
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
	ch.max_y = int(payload.get("max_y", SURFACE_BASE_Y + 10))
	add_child(ch)
	chunks[cc] = ch
	if apply_mesh:
		ch.apply_precomputed_arrays(payload["buckets"])
		_spawn_cave_creatures_list(payload.get("cave_spawns", []))
		_spawn_aquatic_creatures_list(payload.get("water_spawns", []))


func _build_starter_outpost() -> void:
	## Places a cozy Starfleet Transporter Pad & Outpost Arch at SURFACE_BASE_Y (y = 54)
	## plus a glowing Starfleet Survey Beacon marking the nearby natural cave descent to the East!
	var y := SURFACE_BASE_Y
	_spawn_y = float(y + 1)
	var pal: Dictionary = current_planet.get("block_palette", {})
	var trim_blk := String(pal.get("architecture", "sf_tng_hull"))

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

	# Glowing Starfleet Survey Beacon Pillar at the lip of the nearby natural cave entrance!
	var cave_lip_y := _terrain_height(10, 5)
	set_macro_block(Vector3i(10, cave_lip_y + 1, 5), "sf_voy_hull", false)
	set_macro_block(Vector3i(10, cave_lip_y + 2, 5), "sf_lcars_amber", false)
	set_macro_block(Vector3i(10, cave_lip_y + 3, 5), "sf_ceiling_light", false)


func _spawn_cave_creatures_list(spawn_list: Array) -> void:
	if spawn_list.is_empty() or _cave_creatures.size() >= MAX_CAVE_CREATURES:
		return

	var cave_pool_ids: Array[String] = [
		"glow_mycelite", "crystal_crawler", "cavern_glider", "obsidian_wyrm",
		"spore_jelly", "horta_mother", "ceti_eel", "regulan_bloodworm",
		"denebian_slime_devil", "pah_wraith_spark", "borg_spider_drone", "ocampa_glowmoth"
	]
	var dungeon_pool_ids: Array[String] = ["iconian_sentinel", "borg_spider_drone", "crystal_crawler", "pah_wraith_spark"]

	for sp in spawn_list:
		if _cave_creatures.size() >= MAX_CAVE_CREATURES:
			break
		var pos: Vector3 = sp["pos"]
		var is_dungeon: bool = bool(sp.get("is_dungeon", false))
		var headroom: int = int(sp.get("headroom", 3))
		var pick_hash := absi(hash(Vector3i(int(pos.x), int(pos.y), int(pos.z))))

		var chosen_id := ""
		if is_dungeon:
			chosen_id = dungeon_pool_ids[pick_hash % dungeon_pool_ids.size()]
		elif headroom >= 5 and (pick_hash % 3 == 0):
			chosen_id = "cavern_glider" if (pick_hash % 2 == 0) else "spore_jelly"
		else:
			chosen_id = cave_pool_ids[pick_hash % cave_pool_ids.size()]

		var cdef: Dictionary = AssetCatalog.creatures_by_id.get(chosen_id, AssetCatalog.creatures[0])
		var loco := String(cdef.get("locomotion", "walk"))
		var is_aerial := (loco == "fly" or loco == "hover" or loco == "float" or loco == "glide")
		var hover_alt := clampf(float(headroom) * 0.45, 1.2, 2.8) if is_aerial else 0.0

		var node := VoxelCreatureBuilder.new()
		_entities_root.add_child(node)
		node.build_creature(cdef)
		node.position = Vector3(pos.x, pos.y + hover_alt, pos.z)
		_cave_creatures.append({
			"node": node,
			"cdef": cdef,
			"home": pos,
			"base_y": pos.y,
			"angle": float(pick_hash % 628) * 0.01,
			"speed": 0.75 if is_aerial else 0.55,
			"turn_t": 2.2,
			"loco": loco,
			"is_aerial": is_aerial,
			"hover_alt": hover_alt,
			"anim_t": float(pick_hash % 100) * 0.06,
		})


func _spawn_aquatic_creatures_list(spawn_list: Array) -> void:
	if spawn_list.is_empty() or _aquatic_creatures.size() >= MAX_AQUATIC_CREATURES:
		return
	var b_liq := String(_gen_cfg.get("b_liq", "earth_water"))
	if not VoxelChunk.is_liquid_id(b_liq) or b_liq == "vulcan_lava":
		return

	var aquatic_ids: Array[String] = [
		"risa_reef_manta", "cetacean_dolphin", "trill_pool_nautilus",
		"bajor_koi_leviathan", "andorian_ice_jelly", "deep_angler_leviathan",
		"trill_symbiont", "humpback_whale"
	]
	if current_biome_profile == "glacial_ridges":
		aquatic_ids = ["andorian_ice_jelly", "trill_pool_nautilus", "deep_angler_leviathan", "humpback_whale"]
	elif current_biome_profile == "tropical_islands":
		aquatic_ids = ["risa_reef_manta", "cetacean_dolphin", "bajor_koi_leviathan", "trill_pool_nautilus"]
	elif current_biome_profile == "organic_ocean":
		aquatic_ids = ["deep_angler_leviathan", "trill_pool_nautilus", "trill_symbiont", "risa_reef_manta"]

	for sp in spawn_list:
		if _aquatic_creatures.size() >= MAX_AQUATIC_CREATURES:
			break
		var pos: Vector3 = sp["pos"]
		var pick_hash := absi(hash(Vector3i(int(pos.x), int(pos.y), int(pos.z))))
		var cid := aquatic_ids[pick_hash % aquatic_ids.size()]
		var cdef: Dictionary = AssetCatalog.creatures_by_id.get(cid, AssetCatalog.creatures[0])

		var node := VoxelCreatureBuilder.new()
		_entities_root.add_child(node)
		node.build_creature(cdef)
		node.position = pos
		_aquatic_creatures.append({
			"node": node,
			"cdef": cdef,
			"home": pos,
			"min_y": float(sp.get("min_y", pos.y - 1.0)),
			"max_y": float(sp.get("max_y", pos.y + 0.5)),
			"angle": float(pick_hash % 628) * 0.01,
			"speed": 1.35 if cid in ["cetacean_dolphin", "risa_reef_manta", "bajor_koi_leviathan"] else 0.75,
			"turn_t": 2.4,
			"anim_t": float(pick_hash % 100) * 0.06,
		})


func _spawn_peaceful_life() -> void:
	var pid := String(current_planet.get("id", "earth"))
	var pera := String(current_planet.get("era", "TNG"))
	var native_creatures: Array = []
	var seen_ids: Dictionary = {}
	var seen_plans: Dictionary = {}
	var special_only := {
		"glow_mycelite": true, "crystal_crawler": true, "cavern_glider": true,
		"obsidian_wyrm": true, "iconian_sentinel": true, "spore_jelly": true,
		"risa_reef_manta": true, "cetacean_dolphin": true, "trill_pool_nautilus": true,
		"bajor_koi_leviathan": true, "andorian_ice_jelly": true, "deep_angler_leviathan": true,
		"humpback_whale": true, "trill_symbiont": true,
	}

	for c in AssetCatalog.creatures:
		var cid := String(c["id"])
		if special_only.has(cid):
			continue
		var habs: Array = c.get("habitat_planets", [])
		if habs.has(pid):
			native_creatures.append(c)
			seen_ids[cid] = true
			seen_plans[String(c.get("body_plan", ""))] = true

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash(pid)) + 42
	var candidates: Array = []
	for c in AssetCatalog.creatures:
		var cid := String(c["id"])
		if not seen_ids.has(cid) and not special_only.has(cid):
			candidates.append(c)

	for c in candidates:
		if native_creatures.size() >= 5:
			break
		var bp := String(c.get("body_plan", ""))
		if String(c.get("era", "")) == pera and not seen_plans.has(bp):
			native_creatures.append(c)
			seen_ids[String(c["id"])] = true
			seen_plans[bp] = true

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

	var wl := int(_gen_cfg.get("water_level", SURFACE_BASE_Y - 4))
	for i in range(8):
		var cdef: Dictionary = native_creatures[i % native_creatures.size()]
		var loco := String(cdef.get("locomotion", "walk"))
		var is_aerial := (loco == "fly" or loco == "hover" or loco == "float" or loco == "glide")
		var ang := i * TAU / 8.0 + rng.randf_range(-0.2, 0.2)
		var rad := rng.randf_range(11.0, 27.0)
		var wx := int(round(3.0 + cos(ang) * rad))
		var wz := int(round(3.0 + sin(ang) * rad))
		var gh := float(maxi(_terrain_height(wx, wz), wl) + 1)
		var hover_alt := rng.randf_range(3.5, 6.8) if is_aerial else 0.0

		var node := VoxelCreatureBuilder.new()
		_entities_root.add_child(node)
		node.build_creature(cdef)
		node.position = Vector3(float(wx) + 0.5, gh + hover_alt, float(wz) + 0.5)
		_creatures.append({
			"node": node,
			"cdef": cdef,
			"home": node.position,
			"angle": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(0.9, 1.9) if is_aerial else rng.randf_range(0.65, 1.45),
			"turn_t": rng.randf_range(1.5, 4.0),
			"loco": loco,
			"is_aerial": is_aerial,
			"hover_alt": hover_alt,
			"anim_t": rng.randf_range(0.0, TAU),
		})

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
		_npcs.append({"node": rig, "preset": preset, "home": start_p, "phase": float(i) * 2.4})


func _tick_peaceful_life(delta: float) -> void:
	var wl := int(_gen_cfg.get("water_level", SURFACE_BASE_Y - 4))
	# Surface wildlife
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

	# Underground cave & dungeon wildlife (stays safely inside open cave/vault pockets!)
	for entry in _cave_creatures:
		var n: Node3D = entry["node"]
		var is_aerial: bool = bool(entry["is_aerial"])
		entry["anim_t"] = float(entry["anim_t"]) + delta * 4.5
		var at: float = float(entry["anim_t"])
		entry["turn_t"] = float(entry["turn_t"]) - delta
		if float(entry["turn_t"]) <= 0.0:
			entry["turn_t"] = randf_range(1.6, 3.6)
			var to_home: Vector3 = (entry["home"] as Vector3) - n.position
			to_home.y = 0.0
			if to_home.length() > 3.2:
				entry["angle"] = atan2(to_home.x, to_home.z)
			else:
				entry["angle"] = float(entry["angle"]) + randf_range(-1.4, 1.4)

		var ang: float = entry["angle"]
		var spd: float = entry["speed"]
		var nx := n.position.x + sin(ang) * spd * delta
		var nz := n.position.z + cos(ang) * spd * delta
		var by := int(round(float(entry["base_y"])))
		# Only step into open air cells so subterranean fauna never clips into cave walls!
		if not is_macro_opaque(int(floor(nx)), by + (1 if is_aerial else 0), int(floor(nz))):
			n.position.x = nx
			n.position.z = nz
		else:
			entry["angle"] = ang + PI * 0.75

		if is_aerial:
			n.position.y = float(entry["base_y"]) + float(entry["hover_alt"]) + sin(at * 0.65) * 0.35
			n.rotation.z = sin(at * 0.7) * 0.12
		else:
			n.position.y = float(entry["base_y"]) + absf(sin(at)) * 0.05
			n.rotation.z = sin(at) * 0.08
		n.rotation.y = lerp_angle(n.rotation.y, ang + PI, clampf(delta * 4.0, 0.0, 1.0))

	# Underwater Aquatic Wildlife (swims gracefully strictly inside water/oceans/pools!)
	for entry in _aquatic_creatures:
		var n: Node3D = entry["node"]
		entry["anim_t"] = float(entry["anim_t"]) + delta * 4.2
		var at: float = float(entry["anim_t"])
		entry["turn_t"] = float(entry["turn_t"]) - delta
		if float(entry["turn_t"]) <= 0.0:
			entry["turn_t"] = randf_range(2.2, 4.8)
			var to_home: Vector3 = (entry["home"] as Vector3) - n.position
			to_home.y = 0.0
			if to_home.length() > 11.0:
				entry["angle"] = atan2(to_home.x, to_home.z)
			else:
				entry["angle"] = float(entry["angle"]) + randf_range(-1.1, 1.1)

		var ang: float = entry["angle"]
		var spd: float = entry["speed"]
		var nx := n.position.x + sin(ang) * spd * delta
		var nz := n.position.z + cos(ang) * spd * delta
		var ty := clampf(lerpf(float(entry["min_y"]), float(entry["max_y"]), sin(at * 0.35) * 0.5 + 0.5), float(entry["min_y"]), float(entry["max_y"]))
		if get_liquid_at_world(Vector3i(floori(nx), floori(ty), floori(nz))) != "":
			n.position.x = nx
			n.position.z = nz
			n.position.y = lerpf(n.position.y, ty, clampf(delta * 2.5, 0.0, 1.0))
		else:
			entry["angle"] = ang + PI * 0.72
		n.rotation.y = lerp_angle(n.rotation.y, ang + PI, clampf(delta * 3.2, 0.0, 1.0))
		n.rotation.z = sin(at * 0.8) * 0.14

	# Outpost NPCs with real walk animations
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


func is_chunk_loaded_at(world_pos: Vector3) -> bool:
	var cc := Vector2i(floori(world_pos.x / float(VoxelChunk.W)), floori(world_pos.z / float(VoxelChunk.D)))
	return chunks.has(cc)


func find_nearest_safe_air(world_pos: Vector3) -> Vector3:
	## Searches locally FIRST (within 6m inside the same cave!) so cave explorers stay in their cave,
	## and only scans upward to the surface if completely entombed with no nearby open air!
	var wx := floori(world_pos.x)
	var wy := clampi(floori(world_pos.y), 2, VoxelChunk.H - 3)
	var wz := floori(world_pos.z)

	for rad in range(1, 7):
		for dy in [0, 1, -1, 2, -2]:
			var cy := clampi(wy + dy, 2, VoxelChunk.H - 3)
			for dz in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if maxi(absi(dx), absi(dz)) != rad:
						continue
					var tx := wx + dx
					var tz := wz + dz
					if not is_macro_opaque(tx, cy, tz) and not is_macro_opaque(tx, cy + 1, tz):
						return Vector3(float(tx) + 0.5, float(cy) + 0.15, float(tz) + 0.5)

	for y in range(wy, VoxelChunk.H - 2):
		if not is_macro_opaque(wx, y, wz) and not is_macro_opaque(wx, y + 1, wz):
			return Vector3(float(wx) + 0.5, float(y) + 0.15, float(wz) + 0.5)
	var surf := _terrain_height(wx, wz)
	return Vector3(float(wx) + 0.5, float(surf + 2), float(wz) + 0.5)


func is_macro_opaque(wx: int, wy: int, wz: int) -> bool:
	var cc := Vector2i(floori(float(wx) / float(VoxelChunk.W)), floori(float(wz) / float(VoxelChunk.D)))
	if not chunks.has(cc):
		return false
	var ch: VoxelChunk = chunks[cc]
	return ch.is_opaque_local(posmod(wx, VoxelChunk.W), wy, posmod(wz, VoxelChunk.D))


func get_cell_kind_world(wx: int, wy: int, wz: int) -> int:
	## 0 = air/glass, 1 = opaque solid, 2 = liquid
	var cc := Vector2i(floori(float(wx) / float(VoxelChunk.W)), floori(float(wz) / float(VoxelChunk.D)))
	if not chunks.has(cc):
		return 0
	var ch: VoxelChunk = chunks[cc]
	var lx := posmod(wx, VoxelChunk.W)
	var lz := posmod(wz, VoxelChunk.D)
	if ch.get_liquid_local(lx, wy, lz) != "":
		return 2
	return 1 if ch.is_opaque_local(lx, wy, lz) else 0


func get_liquid_at_world(wpos: Vector3i) -> String:
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return ""
	return ch.get_liquid_local(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D))


func get_block_at_world(wpos: Vector3i) -> String:
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return ""
	return ch.get_any_block_id(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D))


func get_micro_cell_at_world(wpos: Vector3i) -> Dictionary:
	var ch := _get_chunk_for_world(wpos)
	if ch == null:
		return {}
	var k := Vector3i(posmod(wpos.x, VoxelChunk.W), wpos.y, posmod(wpos.z, VoxelChunk.D))
	return ch.micro_cells.get(k, {})


func find_aimed_creature(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 14.0) -> Dictionary:
	## Fast ray-sphere targeting across all active surface AND cave/dungeon creatures for Tricorder scanning!
	var dir := ray_dir.normalized()
	var best: Dictionary = {}
	var best_t := max_dist

	for pool in [_creatures, _cave_creatures, _aquatic_creatures]:
		for entry in pool:
			var n: Node3D = entry.get("node", null)
			if not is_instance_valid(n):
				continue
			var cdef: Dictionary = entry.get("cdef", {})
			var sc := clampf(float(cdef.get("size_scale", 1.0)), 0.5, 2.2)
			var center := n.global_position + Vector3(0.0, 0.55 * clampf(sc, 0.7, 1.5), 0.0)
			var to_c := center - ray_origin
			var proj := to_c.dot(dir)
			if proj < 0.4 or proj > best_t:
				continue
			var perp_sq := to_c.length_squared() - proj * proj
			var rad := clampf(sc * 0.85, 0.72, 1.75)
			if perp_sq <= rad * rad:
				best_t = proj
				best = {
					"node": n,
					"cdef": cdef,
					"center": center,
					"radius": rad,
					"dist": proj,
				}
	return best


func find_nearby_interactable(player_pos: Vector3, hit_vox: Vector3i, has_hit: bool, hit_dist: float) -> Dictionary:
	## Detects interactive Starfleet equipment (works on BOTH starter outpost AND player-built stations!) + NPCs.
	if has_hit and hit_dist <= 4.8:
		var bid := get_block_at_world(hit_vox)
		var mc := get_micro_cell_at_world(hit_vox)
		var acc := String(mc.get("accent", ""))
		if bid == "sf_replicator_back" or acc == "sf_replicator_back":
			return {"kind": "replicator", "prompt": "[E] Use Replicator Alcove (Food, Tea & Comfort Buffs)", "pos": Vector3(hit_vox)}
		if bid in ["sf_lcars_amber", "sf_lcars_cyan", "sf_tos_console"] or acc in ["sf_lcars_amber", "sf_lcars_cyan", "sf_tos_console"]:
			return {"kind": "console", "prompt": "[E] Access LCARS Planetary Terminal (Time & Waypoints)", "pos": Vector3(hit_vox)}
		if bid == "sf_transporter_pad" or acc == "sf_transporter_pad":
			return {"kind": "transporter", "prompt": "[E] Activate Transporter Pad (57 Worlds & Waypoints)", "pos": Vector3(hit_vox)}

	for npc in _npcs:
		var rig: Node3D = npc.get("node", null)
		if is_instance_valid(rig) and rig.global_position.distance_to(player_pos) <= 3.4:
			var preset: Dictionary = npc.get("preset", {})
			var nm := String(preset.get("name", "Starfleet Officer"))
			return {"kind": "npc", "prompt": "[E] Greet %s" % nm, "preset": preset}
	return {}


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
		if VoxelChunk.is_liquid_id(block_id):
			_liquid_spread[wpos] = 0
			_enqueue_liquid_cell(wpos)
		elif block_id == "":
			_liquid_spread.erase(wpos)
			_notify_liquid_neighbors(wpos)


func _enqueue_liquid_cell(wpos: Vector3i) -> void:
	if wpos.y < 1 or wpos.y >= VoxelChunk.H:
		return
	if not _liquid_flow_set.has(wpos):
		_liquid_flow_set[wpos] = true
		_liquid_flow_queue.append(wpos)


func _notify_liquid_neighbors(wpos: Vector3i) -> void:
	## Whenever a block is broken/carved, wake up any adjacent or overhead liquid so it flows into the opening!
	for d: Vector3i in [
		Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]:
		var np := wpos + d
		if get_liquid_at_world(np) != "":
			if not _liquid_spread.has(np):
				_liquid_spread[np] = 0
			_enqueue_liquid_cell(np)


func _tick_liquid_flow(delta: float) -> void:
	if _liquid_flow_queue.is_empty():
		return
	_flow_accum += delta
	if _flow_accum < 0.13:
		return
	_flow_accum = 0.0

	var steps := mini(36, _liquid_flow_queue.size())
	for _i in range(steps):
		var p: Vector3i = _liquid_flow_queue.pop_front()
		_liquid_flow_set.erase(p)
		var liq_id := get_liquid_at_world(p)
		if liq_id == "":
			continue

		var spread: int = int(_liquid_spread.get(p, 0))
		var max_spread := 3 if liq_id == "vulcan_lava" else 6

		# 1. Gravity first: cascade straight down into air below (creates real waterfalls into caves!)
		var below := p + Vector3i(0, -1, 0)
		if below.y >= 1:
			var below_ch := _get_chunk_for_world(below)
			if below_ch != null:
				var below_blk := get_block_at_world(below)
				if below_blk == "":
					below_ch.set_macro(posmod(below.x, VoxelChunk.W), below.y, posmod(below.z, VoxelChunk.D), liq_id, true)
					_mark_neighbors_dirty(below, true)
					_liquid_spread[below] = 1
					_enqueue_liquid_cell(below)
					continue # Waterfall plunges downward before spreading outward!
				elif VoxelChunk.is_liquid_id(below_blk):
					# Already flowing into liquid below; only spread horizontally if this is a source block (0)
					if spread > 0:
						continue

		# 2. Horizontal spread across solid floor (or ocean surface) up to max_spread blocks!
		if spread < max_spread:
			for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
				var np := p + d
				var nch := _get_chunk_for_world(np)
				if nch == null:
					continue
				if get_block_at_world(np) == "":
					nch.set_macro(posmod(np.x, VoxelChunk.W), np.y, posmod(np.z, VoxelChunk.D), liq_id, true)
					_mark_neighbors_dirty(np, true)
					_liquid_spread[np] = spread + 1
					_enqueue_liquid_cell(np)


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
