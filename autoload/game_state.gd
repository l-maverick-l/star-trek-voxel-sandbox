extends Node
## Persistent session & progression state shared between the Character Creator Studio
## and Playable Voxel Zones:
## - Custom player character preset
## - Tricorder Survey Codex (scanned creatures, flora, minerals, visited planets)
## - Scan-to-Unlock Replicator recipe progression (plus optional Creative Unlock-All toggle)
## - Personal Transporter Waypoints per planet
## - Cozy Replicator refreshment exploration buffs
## - Dormant Quantum Anomaly hook (zone_stability = 1.0)

signal discovery_logged(entry_type: String, item_id: String, title: String, unlocked_block_id: String)
signal unlocks_changed()
signal buffs_changed()
signal waypoints_changed()

const CODEX_SAVE_PATH := "user://survey_codex.json"

var current_planet_id: String = "earth"
var world_seed: int = 1701
var zone_stability: float = 1.0 # Dormant Quantum Anomaly hook (1.0 = completely peaceful/stable)

var creative_unlock_all: bool = false
var scanned_blocks: Dictionary = {}    # block_id -> {planet, ts}
var scanned_creatures: Dictionary = {} # creature_id -> {planet, ts}
var unlocked_blocks: Dictionary = {}   # block_id -> true (for scannable_unlock blocks)
var visited_planets: Dictionary = {}   # planet_id -> true
var waypoints: Array = []              # [{name, planet_id, pos: [x,y,z]}]

# Active cozy Replicator buffs: buff_id -> {name, remaining_sec, icon}
var active_buffs: Dictionary = {}

const REPLICATOR_MENU := [
	{
		"id": "earl_grey",
		"name": "Tea, Earl Grey, Hot",
		"desc": "Captain's favorite. Boosts movement & sprint speed by +28% for 3 minutes.",
		"duration": 180.0,
		"tag": "+28% Speed",
	},
	{
		"id": "raktajino",
		"name": "Klingon Raktajino (Double Strong)",
		"desc": "Promenade's finest espresso. Boosts excavation & digging speed by +45% for 3 minutes.",
		"duration": 180.0,
		"tag": "+45% Dig Speed",
	},
	{
		"id": "plomeek_soup",
		"name": "Vulcan Plomeek Soup",
		"desc": "Spiced logical comfort. Increases jump height by +22% for 3 minutes.",
		"duration": 180.0,
		"tag": "+22% Jump",
	},
	{
		"id": "risan_nectar",
		"name": "Risan Bioluminescent Nectar",
		"desc": "Radiant tropical infusion. Projects a warm ambient cave-vision aura for 3 minutes.",
		"duration": 180.0,
		"tag": "Cave Aura",
	},
	{
		"id": "gagh_feast",
		"name": "Warrior's Gagh & Bloodwine",
		"desc": "Hearty Qo'noS fare. Extends building, digging & Tricorder reach by +4m for 3 minutes.",
		"duration": 180.0,
		"tag": "+4m Reach",
	},
]

var player_character: Dictionary = {
	"name": "Commander Explorer",
	"body_layout": "biped",
	"head_shape": "standard",
	"ear_style": "human",
	"forehead_feature": "none",
	"nose_feature": "human",
	"antennae_style": "none",
	"skin_pattern": "none",
	"hair_style": "short_neat",
	"uniform_id": "starfleet_tng_cmd",
	"skin_color": "#e6bc98",
	"hair_color": "#241c18",
	"eye_color": "#3a5f8a",
	"uniform_primary": "#9f2431",
	"uniform_secondary": "#16191f",
	"uniform_trim": "#e2b857",
	"height_scale": 1.0,
	"build_scale": 1.0,
	"accessories": ["combage", "tricorder_strap"],
}


func _ready() -> void:
	_load_last_saved_character()
	_load_codex()


func _process(delta: float) -> void:
	if active_buffs.is_empty():
		return
	var expired: Array[String] = []
	for bid in active_buffs.keys():
		var b: Dictionary = active_buffs[bid]
		b["remaining"] = float(b["remaining"]) - delta
		if float(b["remaining"]) <= 0.0:
			expired.append(String(bid))
	if not expired.is_empty():
		for bid in expired:
			active_buffs.erase(bid)
		buffs_changed.emit()


func mark_planet_visited(planet_id: String) -> void:
	if planet_id == "":
		return
	if not visited_planets.has(planet_id):
		visited_planets[planet_id] = true
		_save_codex()


func is_block_unlocked(block_id: String) -> bool:
	if creative_unlock_all:
		return true
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	if catalog == null:
		return true
	var bdef: Dictionary = catalog.blocks_by_id.get(block_id, {})
	if bdef.is_empty():
		return true
	if not bool(bdef.get("scannable_unlock", false)):
		return true
	return unlocked_blocks.has(block_id)


func set_creative_unlock_all(enabled: bool) -> void:
	creative_unlock_all = enabled
	_save_codex()
	unlocks_changed.emit()


func record_block_scan(block_id: String, planet_id: String) -> Dictionary:
	## Logs a Tricorder scan of a block/mineral/flora. Returns {newly_scanned, unlocked_block_id, unlocked_name}.
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var bdef: Dictionary = catalog.blocks_by_id.get(block_id, {}) if catalog != null else {}
	var bname := String(bdef.get("name", block_id))
	var newly_scanned := not scanned_blocks.has(block_id)
	scanned_blocks[block_id] = {"planet": planet_id, "ts": Time.get_unix_time_from_system()}

	var unlocked_id := ""
	var unlocked_name := ""
	if bool(bdef.get("scannable_unlock", false)) and not unlocked_blocks.has(block_id):
		unlocked_blocks[block_id] = true
		unlocked_id = block_id
		unlocked_name = bname
		unlocks_changed.emit()

	_save_codex()
	if newly_scanned or unlocked_id != "":
		discovery_logged.emit("block", block_id, bname, unlocked_id)
	return {"newly_scanned": newly_scanned, "unlocked_block_id": unlocked_id, "unlocked_name": unlocked_name}


func record_creature_scan(creature_id: String, planet_id: String) -> Dictionary:
	## Logs a Tricorder bio-scan of a surface or subterranean creature and unlocks its associated Replicator material!
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var cdef: Dictionary = catalog.creatures_by_id.get(creature_id, {}) if catalog != null else {}
	var cname := String(cdef.get("name", creature_id))
	var newly_scanned := not scanned_creatures.has(creature_id)
	scanned_creatures[creature_id] = {"planet": planet_id, "ts": Time.get_unix_time_from_system()}

	var unlocked_id := ""
	var unlocked_name := ""
	var reward_blk := String(cdef.get("scan_unlock_block", ""))
	if reward_blk != "" and catalog != null:
		var rdef: Dictionary = catalog.blocks_by_id.get(reward_blk, {})
		if bool(rdef.get("scannable_unlock", false)) and not unlocked_blocks.has(reward_blk):
			unlocked_blocks[reward_blk] = true
			unlocked_id = reward_blk
			unlocked_name = String(rdef.get("name", reward_blk))
			unlocks_changed.emit()

	_save_codex()
	if newly_scanned or unlocked_id != "":
		discovery_logged.emit("creature", creature_id, cname, unlocked_id)
	return {"newly_scanned": newly_scanned, "unlocked_block_id": unlocked_id, "unlocked_name": unlocked_name}


func get_scannable_block_counts() -> Dictionary:
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var total := 0
	var unlocked := 0
	if catalog != null:
		for b in catalog.blocks:
			if bool(b.get("scannable_unlock", false)):
				total += 1
				if unlocked_blocks.has(String(b["id"])):
					unlocked += 1
	return {"unlocked": unlocked, "total": total}


func activate_replicator_buff(buff_id: String) -> Dictionary:
	for item in REPLICATOR_MENU:
		if String(item["id"]) == buff_id:
			active_buffs[buff_id] = {
				"id": buff_id,
				"name": String(item["name"]),
				"tag": String(item["tag"]),
				"remaining": float(item["duration"]),
			}
			buffs_changed.emit()
			return item
	return {}


func has_buff(buff_id: String) -> bool:
	return active_buffs.has(buff_id)


func add_waypoint(wp_name: String, planet_id: String, pos: Vector3) -> Dictionary:
	var clean_name := wp_name.strip_edges()
	if clean_name == "":
		clean_name = "Beacon #%d" % (waypoints.size() + 1)
	var wp := {
		"name": clean_name,
		"planet_id": planet_id,
		"pos": [snappedf(pos.x, 0.1), snappedf(pos.y, 0.1), snappedf(pos.z, 0.1)],
	}
	waypoints.append(wp)
	_save_codex()
	waypoints_changed.emit()
	return wp


func remove_waypoint(idx: int) -> void:
	if idx >= 0 and idx < waypoints.size():
		waypoints.remove_at(idx)
		_save_codex()
		waypoints_changed.emit()


func _save_codex() -> void:
	var payload := {
		"creative_unlock_all": creative_unlock_all,
		"scanned_blocks": scanned_blocks,
		"scanned_creatures": scanned_creatures,
		"unlocked_blocks": unlocked_blocks,
		"visited_planets": visited_planets,
		"waypoints": waypoints,
	}
	var f := FileAccess.open(CODEX_SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()


func _load_codex() -> void:
	if not FileAccess.file_exists(CODEX_SAVE_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CODEX_SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	creative_unlock_all = bool(parsed.get("creative_unlock_all", false))
	var sb: Variant = parsed.get("scanned_blocks", {})
	if typeof(sb) == TYPE_DICTIONARY: scanned_blocks = sb
	var sc: Variant = parsed.get("scanned_creatures", {})
	if typeof(sc) == TYPE_DICTIONARY: scanned_creatures = sc
	var ub: Variant = parsed.get("unlocked_blocks", {})
	if typeof(ub) == TYPE_DICTIONARY: unlocked_blocks = ub
	var vp: Variant = parsed.get("visited_planets", {})
	if typeof(vp) == TYPE_DICTIONARY: visited_planets = vp
	var wp: Variant = parsed.get("waypoints", [])
	if typeof(wp) == TYPE_ARRAY: waypoints = wp


func _load_last_saved_character() -> void:
	var dir_path := "user://custom_characters"
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	var latest_file := ""
	var latest_time := 0
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if fn.ends_with(".json"):
			var full := dir_path + "/" + fn
			var t := FileAccess.get_modified_time(full)
			if t >= latest_time:
				latest_time = t
				latest_file = full
		fn = da.get_next()
	da.list_dir_end()
	if latest_file != "":
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(latest_file))
		if typeof(parsed) == TYPE_DICTIONARY:
			player_character = parsed
