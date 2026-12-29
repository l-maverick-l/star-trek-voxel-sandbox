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
var _contour_shader: Shader = null

const CONTOURED_VOXEL_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_albedo = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform sampler2D roughness_tex : filter_linear_mipmap, repeat_enable;
uniform bool has_roughness = false;

uniform float uv_scale = 2.0;
uniform float metallic_val = 0.0;
uniform float roughness_val = 0.68;
uniform float normal_strength = 1.30;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform bool is_transparent = false;

varying vec3 v_local_pos;
varying vec3 v_local_norm;

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = NORMAL;
}

void fragment() {
	// Per-face UV for crisp subtle bevel-edge ambient occlusion & sculpted contour shading!
	vec2 fuv = fract(UV);
	float edge_x = min(fuv.x, 1.0 - fuv.x);
	float edge_y = min(fuv.y, 1.0 - fuv.y);
	float edge_d = min(edge_x, edge_y);

	// Soft sculpted bevel crease near block seams + gentle rounded face crown in the center
	float bevel_ao = mix(0.78, 1.04, smoothstep(0.0, 0.14, edge_d));
	float corner_ao = mix(0.86, 1.0, smoothstep(0.0, 0.22, length(vec2(edge_x, edge_y))));

	// Directional contour shading: top catches subtle warm studio light, underside deepens softly
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float vertical_contour = mix(0.84, 1.12, wn.y * 0.5 + 0.5);
	// Soft face-center micro-highlight so flat voxel faces look subtly contoured & sculptural
	vec2 centered = (fuv - vec2(0.5)) * 2.0;
	float crown = 1.0 - dot(centered, centered) * 0.07;

	// Triplanar-like detail UV scaled cleanly across the voxel surface
	vec2 det_uv = UV * uv_scale;
	vec3 tex_col = has_albedo ? texture(albedo_tex, det_uv).rgb : vec3(1.0);
	vec3 base_col = tex_col * tint_color.rgb * bevel_ao * corner_ao * vertical_contour * crown;

	// Subtle Fresnel rim sheen along silhouette edges so characters & creatures pop naturally
	float ndv = max(dot(normalize(VIEW), normalize(NORMAL)), 0.0);
	float rim = pow(1.0 - ndv, 3.2) * 0.16;
	base_col += base_col * rim + vec3(0.08, 0.10, 0.13) * rim;

	ALBEDO = base_col;
	METALLIC = metallic_val;
	float r_tex = has_roughness ? texture(roughness_tex, det_uv).r : roughness_val;
	ROUGHNESS = clamp(r_tex * mix(1.08, 0.94, smoothstep(0.0, 0.15, edge_d)), 0.08, 0.98);

	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, det_uv).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}
	if (emission_energy > 0.01) {
		EMISSION = emission_color * emission_energy * mix(0.85, 1.15, crown);
	}
	if (is_transparent) {
		ALPHA = tint_color.a;
	}
}
"""


func _get_contour_shader() -> Shader:
	if _contour_shader == null:
		_contour_shader = Shader.new()
		_contour_shader.code = CONTOURED_VOXEL_SHADER_CODE
	return _contour_shader


func get_contoured_flat_material(col: Color, rough: float = 0.55, metal: float = 0.0, em: Color = Color.BLACK, em_energy: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = _get_contour_shader()
	mat.set_shader_parameter("tint_color", col)
	mat.set_shader_parameter("has_albedo", false)
	mat.set_shader_parameter("has_normal", false)
	mat.set_shader_parameter("has_roughness", false)
	mat.set_shader_parameter("metallic_val", metal)
	mat.set_shader_parameter("roughness_val", rough)
	mat.set_shader_parameter("emission_color", em)
	mat.set_shader_parameter("emission_energy", em_energy)
	mat.set_shader_parameter("is_transparent", col.a < 0.99)
	return mat


func get_bio_material(style_name: String, tint: Color, metallic: float = 0.0, emission: Color = Color.BLACK, emission_energy: float = 0.0, uv_scale: float = 1.6) -> Material:
	var mat := ShaderMaterial.new()
	mat.shader = _get_contour_shader()
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("metallic_val", metallic)
	mat.set_shader_parameter("roughness_val", 0.68)
	mat.set_shader_parameter("normal_strength", 1.35)
	mat.set_shader_parameter("emission_color", emission)
	mat.set_shader_parameter("emission_energy", emission_energy)
	mat.set_shader_parameter("is_transparent", tint.a < 0.99)

	var alb_path := "res://assets/textures/bio/%s_albedo.png" % style_name
	var nrm_path := "res://assets/textures/bio/%s_normal.png" % style_name
	var rgh_path := "res://assets/textures/bio/%s_roughness.png" % style_name

	if ResourceLoader.exists(alb_path):
		mat.set_shader_parameter("albedo_tex", _load_bio_tex(alb_path))
		mat.set_shader_parameter("has_albedo", true)
	if ResourceLoader.exists(nrm_path):
		mat.set_shader_parameter("normal_tex", _load_bio_tex(nrm_path))
		mat.set_shader_parameter("has_normal", true)
	if ResourceLoader.exists(rgh_path):
		mat.set_shader_parameter("roughness_tex", _load_bio_tex(rgh_path))
		mat.set_shader_parameter("has_roughness", true)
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
