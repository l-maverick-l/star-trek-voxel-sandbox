extends Node
## Central runtime registry for all Star Trek lore catalogs & baked 256x256 PBR materials.

var races: Array = []
var races_by_id: Dictionary = {}
var uniform_styles: Array = []
var uniforms_by_id: Dictionary = {}
var npc_presets: Array = []
var blocks: Array = []
var blocks_by_id: Dictionary = {}
var planets: Array = []
var planets_by_id: Dictionary = {}
var ships: Array = []
var ships_by_id: Dictionary = {}
var creatures: Array = []
var creatures_by_id: Dictionary = {}

var _material_cache: Dictionary = {}
var _bio_tex_cache: Dictionary = {}


func get_bio_material(style_name: String, tint: Color, metallic: float = 0.0, emission: Color = Color.BLACK, emission_energy: float = 0.0, uv_scale: float = 1.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metallic
	mat.roughness = 1.0
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	var alb_path := "res://assets/textures/bio/%s_albedo.png" % style_name
	var nrm_path := "res://assets/textures/bio/%s_normal.png" % style_name
	var rgh_path := "res://assets/textures/bio/%s_roughness.png" % style_name

	if ResourceLoader.exists(alb_path):
		mat.albedo_texture = _load_bio_tex(alb_path)
	if ResourceLoader.exists(nrm_path):
		mat.normal_enabled = true
		mat.normal_scale = 1.05
		mat.normal_texture = _load_bio_tex(nrm_path)
	if ResourceLoader.exists(rgh_path):
		mat.roughness_texture = _load_bio_tex(rgh_path)
	else:
		mat.roughness = 0.72

	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


func _load_bio_tex(path: String) -> Texture2D:
	if _bio_tex_cache.has(path):
		return _bio_tex_cache[path]
	var t := load(path) as Texture2D
	_bio_tex_cache[path] = t
	return t


func _ready() -> void:
	load_all_catalogs()


func load_all_catalogs() -> void:
	var races_doc := _load_json("res://data/races.json")
	races = races_doc.get("races", [])
	uniform_styles = races_doc.get("uniform_styles", [])
	races_by_id.clear()
	for r in races:
		races_by_id[r["id"]] = r
	uniforms_by_id.clear()
	for u in uniform_styles:
		uniforms_by_id[u["id"]] = u

	npc_presets = _load_json("res://data/npc_presets.json").get("npc_presets", [])

	blocks = _load_json("res://data/blocks.json").get("blocks", [])
	blocks_by_id.clear()
	for b in blocks:
		blocks_by_id[b["id"]] = b

	planets = _load_json("res://data/planets.json").get("planets", [])
	planets_by_id.clear()
	for p in planets:
		planets_by_id[p["id"]] = p

	ships = _load_json("res://data/ships.json").get("ships", [])
	ships_by_id.clear()
	for s in ships:
		ships_by_id[s["id"]] = s

	creatures = _load_json("res://data/creatures.json").get("creatures", [])
	creatures_by_id.clear()
	for c in creatures:
		creatures_by_id[c["id"]] = c


func get_block_material(block_id: String) -> StandardMaterial3D:
	if _material_cache.has(block_id):
		return _material_cache[block_id]
	var path := "res://assets/materials/blocks/%s.tres" % block_id
	if ResourceLoader.exists(path):
		var mat := load(path) as StandardMaterial3D
		if mat != null:
			_material_cache[block_id] = mat
			return mat
	var fallback := StandardMaterial3D.new()
	var b: Dictionary = blocks_by_id.get(block_id, {})
	fallback.albedo_color = Color(b.get("primary_hex", "#8899aa"))
	fallback.roughness = float(b.get("roughness", 0.7))
	fallback.metallic = float(b.get("metallic", 0.0))
	_material_cache[block_id] = fallback
	return fallback


func _load_json(res_path: String) -> Dictionary:
	if not FileAccess.file_exists(res_path):
		push_warning("AssetCatalog missing JSON: " + res_path)
		return {}
	var txt := FileAccess.get_file_as_string(res_path)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("AssetCatalog invalid JSON: " + res_path)
		return {}
	return parsed
