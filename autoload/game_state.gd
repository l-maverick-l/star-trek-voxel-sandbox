extends Node
## Persistent session state shared between the Character Creator Studio and Playable Voxel Zones.

var current_planet_id: String = "earth"
var world_seed: int = 1701
var zone_stability: float = 1.0 # Dormant Quantum Anomaly hook (1.0 = completely peaceful/stable)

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
