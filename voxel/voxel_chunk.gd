class_name VoxelChunk
extends StaticBody3D
## 16x128x16 Voxel Column Chunk supporting deep underground cave/dungeon strata (y=0..48),
## rich surface biomes (y=48..76), 70+ blocks of open vertical build height (up to y=127),
## 1/8 carved/chiseled micro-voxels, AND separate translucent animated non-colliding liquid meshes
## (earth_water, trill_pool, great_link_gold, demon_silver_blood, vulcan_lava).

const W := 16
const H := 128
const D := 16

const LIQUID_IDS := {
	"earth_water": true,
	"trill_pool": true,
	"great_link_gold": true,
	"demon_silver_blood": true,
	"vulcan_lava": true,
}

static var _liquid_shader: Shader = null
static var _liquid_mat_cache: Dictionary = {}

const LIQUID_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.05, 0.32, 0.56);
uniform vec3 shallow_color : source_color = vec3(0.18, 0.68, 0.86);
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_strength = 0.0;
uniform float alpha_val = 0.60;
uniform float metallic_val = 0.08;
uniform float roughness_val = 0.08;
uniform float wave_speed = 1.0;

varying vec3 v_world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gentle animated surface wave ripple on top water faces
	if (NORMAL.y > 0.5) {
		float w = sin(wp.x * 1.45 + TIME * 1.9 * wave_speed) * cos(wp.z * 1.35 - TIME * 1.5 * wave_speed) * 0.045;
		w += sin((wp.x + wp.z) * 2.6 - TIME * 2.4 * wave_speed) * 0.02;
		VERTEX.y += w;
		wp.y += w;
	}
	v_world_pos = wp;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	float t = TIME * wave_speed;
	float r1 = sin(p.x * 2.2 + t * 2.1) * cos(p.y * 2.0 - t * 1.7);
	float r2 = sin((p.x * 3.8 - p.y * 3.1) + t * 2.9) * 0.5;
	float ripple = (r1 + r2) * 0.5 + 0.5;

	float fres = pow(1.0 - max(dot(normalize(VIEW), normalize(NORMAL)), 0.0), 3.0);
	vec3 col = mix(deep_color, shallow_color, clamp(ripple * 0.55 + fres * 0.65, 0.0, 1.0));
	// Crisp sunlit caustic glints across wave crests
	float glint = smoothstep(0.84, 0.98, ripple);
	col += vec3(0.32, 0.42, 0.48) * glint * (1.0 - metallic_val * 0.3);

	ALBEDO = col;
	METALLIC = metallic_val;
	ROUGHNESS = clamp(roughness_val + (1.0 - ripple) * 0.06, 0.04, 0.45);
	ALPHA = clamp(alpha_val + fres * 0.24, 0.38, 0.96);
	if (emission_strength > 0.01) {
		EMISSION = emission_color * emission_strength * (0.65 + ripple * 0.55);
	}
}
"""

var chunk_coord: Vector2i = Vector2i.ZERO
var macro_ids: PackedInt32Array = PackedInt32Array() # 0=air, >0=palette index+1, -1=micro block
var palette: Array[String] = []
var palette_lookup: Dictionary = {}
var micro_cells: Dictionary = {} # Vector3i(lx,ly,lz) -> {primary, accent, orientation, grid: PackedByteArray}
var max_y: int = 0
var is_dirty: bool = false
var is_urgent_dirty: bool = false

var _mesh_inst: MeshInstance3D
var _liquid_mesh_inst: MeshInstance3D
var _col_shape: CollisionShape3D

const _DIRS: Array[Vector3i] = [
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
	Vector3i(0, 0, 1),
	Vector3i(0, 0, -1),
]

const _NORMALS: Array[Vector3] = [
	Vector3(1, 0, 0),
	Vector3(-1, 0, 0),
	Vector3(0, 1, 0),
	Vector3(0, -1, 0),
	Vector3(0, 0, 1),
	Vector3(0, 0, -1),
]

const _QUADS := [
	[Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)], # +X
	[Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)], # -X
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)], # +Y
	[Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)], # -Y
	[Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)], # +Z
	[Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)], # -Z
]

const _UVS: Array[Vector2] = [
	Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
]


static func is_liquid_id(bid: String) -> bool:
	return LIQUID_IDS.has(bid)


static func get_liquid_material(bid: String) -> ShaderMaterial:
	if _liquid_mat_cache.has(bid):
		return _liquid_mat_cache[bid]
	if _liquid_shader == null:
		_liquid_shader = Shader.new()
		_liquid_shader.code = LIQUID_SHADER_CODE
	var sm := ShaderMaterial.new()
	sm.shader = _liquid_shader
	match bid:
		"trill_pool":
			sm.set_shader_parameter("deep_color", Color("#0e7490"))
			sm.set_shader_parameter("shallow_color", Color("#67e8f9"))
			sm.set_shader_parameter("emission_color", Color("#22d3ee"))
			sm.set_shader_parameter("emission_strength", 0.95)
			sm.set_shader_parameter("alpha_val", 0.62)
			sm.set_shader_parameter("wave_speed", 0.9)
		"great_link_gold":
			sm.set_shader_parameter("deep_color", Color("#b45309"))
			sm.set_shader_parameter("shallow_color", Color("#fde047"))
			sm.set_shader_parameter("emission_color", Color("#f59e0b"))
			sm.set_shader_parameter("emission_strength", 0.80)
			sm.set_shader_parameter("alpha_val", 0.78)
			sm.set_shader_parameter("metallic_val", 0.48)
			sm.set_shader_parameter("wave_speed", 0.75)
		"demon_silver_blood":
			sm.set_shader_parameter("deep_color", Color("#64748b"))
			sm.set_shader_parameter("shallow_color", Color("#f1f5f9"))
			sm.set_shader_parameter("emission_color", Color("#cbd5e1"))
			sm.set_shader_parameter("emission_strength", 0.35)
			sm.set_shader_parameter("alpha_val", 0.82)
			sm.set_shader_parameter("metallic_val", 0.85)
			sm.set_shader_parameter("wave_speed", 0.85)
		"vulcan_lava":
			sm.set_shader_parameter("deep_color", Color("#7c2d12"))
			sm.set_shader_parameter("shallow_color", Color("#fb923c"))
			sm.set_shader_parameter("emission_color", Color("#f97316"))
			sm.set_shader_parameter("emission_strength", 2.2)
			sm.set_shader_parameter("alpha_val", 0.92)
			sm.set_shader_parameter("roughness_val", 0.25)
			sm.set_shader_parameter("wave_speed", 0.45)
		_:
			# Classic translucent Class-M ocean water
			sm.set_shader_parameter("deep_color", Color("#0b4f7c"))
			sm.set_shader_parameter("shallow_color", Color("#38bdf8"))
			sm.set_shader_parameter("emission_color", Color("#0ea5e9"))
			sm.set_shader_parameter("emission_strength", 0.08)
			sm.set_shader_parameter("alpha_val", 0.56)
			sm.set_shader_parameter("metallic_val", 0.06)
			sm.set_shader_parameter("roughness_val", 0.07)
			sm.set_shader_parameter("wave_speed", 1.05)
	_liquid_mat_cache[bid] = sm
	return sm


func _init() -> void:
	macro_ids.resize(W * H * D)


func _ready() -> void:
	_ensure_nodes()


func _ensure_nodes() -> void:
	if _mesh_inst == null:
		_mesh_inst = MeshInstance3D.new()
		_mesh_inst.name = "ChunkMesh"
		add_child(_mesh_inst)
	if _liquid_mesh_inst == null:
		_liquid_mesh_inst = MeshInstance3D.new()
		_liquid_mesh_inst.name = "ChunkLiquidMesh"
		_liquid_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_liquid_mesh_inst)
	if _col_shape == null:
		_col_shape = CollisionShape3D.new()
		_col_shape.name = "ChunkCollision"
		add_child(_col_shape)


static func idx_of(x: int, y: int, z: int) -> int:
	return (y * D + z) * W + x


func _idx(x: int, y: int, z: int) -> int:
	return (y * D + z) * W + x


func _get_or_add_palette(block_id: String) -> int:
	if block_id == "":
		return 0
	if palette_lookup.has(block_id):
		return int(palette_lookup[block_id])
	palette.append(block_id)
	var pid := palette.size() # 1-based
	palette_lookup[block_id] = pid
	return pid


func set_macro(lx: int, ly: int, lz: int, block_id: String, urgent: bool = false) -> void:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return
	var k := Vector3i(lx, ly, lz)
	if micro_cells.has(k):
		micro_cells.erase(k)
	var pid := _get_or_add_palette(block_id)
	macro_ids[_idx(lx, ly, lz)] = pid
	if pid > 0 and ly > max_y:
		max_y = ly
	is_dirty = true
	if urgent:
		is_urgent_dirty = true


func get_macro_id(lx: int, ly: int, lz: int) -> String:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return ""
	var raw := macro_ids[_idx(lx, ly, lz)]
	if raw <= 0:
		return ""
	return palette[raw - 1]


func get_any_block_id(lx: int, ly: int, lz: int) -> String:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return ""
	var raw := macro_ids[_idx(lx, ly, lz)]
	if raw > 0:
		return palette[raw - 1]
	if raw == -1:
		var k := Vector3i(lx, ly, lz)
		if micro_cells.has(k):
			return String(micro_cells[k].get("primary", ""))
	return ""


func get_liquid_local(lx: int, ly: int, lz: int) -> String:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return ""
	var raw := macro_ids[_idx(lx, ly, lz)]
	if raw <= 0:
		return ""
	var bid: String = palette[raw - 1]
	return bid if LIQUID_IDS.has(bid) else ""


func is_opaque_local(lx: int, ly: int, lz: int) -> bool:
	if ly < 0 or ly >= H or lx < 0 or lx >= W or lz < 0 or lz >= D:
		return false
	var raw := macro_ids[_idx(lx, ly, lz)]
	if raw <= 0:
		return false
	var bid: String = palette[raw - 1]
	return bid != "sf_transparent_al" and not LIQUID_IDS.has(bid)


func set_micro_cell(lx: int, ly: int, lz: int, primary: String, accent: String, orientation: int, grid: PackedByteArray, urgent: bool = false) -> void:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return
	macro_ids[_idx(lx, ly, lz)] = -1
	micro_cells[Vector3i(lx, ly, lz)] = {
		"primary": primary,
		"accent": accent,
		"orientation": orientation,
		"grid": grid,
	}
	if ly > max_y:
		max_y = ly
	is_dirty = true
	if urgent:
		is_urgent_dirty = true


func ensure_micro_from_block(lx: int, ly: int, lz: int, fallback_mat: String) -> Dictionary:
	var k := Vector3i(lx, ly, lz)
	if micro_cells.has(k):
		return micro_cells[k]
	var cur := get_macro_id(lx, ly, lz)
	var grid := PackedByteArray()
	grid.resize(512)
	if cur != "" and not LIQUID_IDS.has(cur):
		grid.fill(1)
	else:
		grid.fill(0)
	var pri := cur if (cur != "" and not LIQUID_IDS.has(cur)) else fallback_mat
	set_micro_cell(lx, ly, lz, pri, fallback_mat, 0, grid, true)
	return micro_cells[k]


static func build_macro_arrays_pure(
	p_macro_ids: PackedInt32Array,
	p_palette: Array[String],
	p_max_y: int,
	border_px: PackedByteArray,
	border_nx: PackedByteArray,
	border_pz: PackedByteArray,
	border_nz: PackedByteArray
) -> Dictionary:
	## 100% thread-safe pure-data mesher producing BOTH solid collision buckets AND
	## separate translucent non-colliding liquid buckets!
	## border_* cell codes: 0 = air, 1 = opaque solid, 2 = liquid.
	var cell_kind := PackedByteArray() # 0=transparent/air, 1=opaque solid, 2=liquid
	cell_kind.resize(p_palette.size() + 1)
	cell_kind[0] = 0
	for pi in range(p_palette.size()):
		var bid: String = p_palette[pi]
		if LIQUID_IDS.has(bid):
			cell_kind[pi + 1] = 2
		elif bid == "sf_transparent_al":
			cell_kind[pi + 1] = 0
		else:
			cell_kind[pi + 1] = 1

	var solid_buckets: Dictionary = {}
	var liquid_buckets: Dictionary = {}
	var stride_y := W * D
	var y_limit := mini(p_max_y + 1, H)
	var has_bpx := border_px.size() == H * D
	var has_bnx := border_nx.size() == H * D
	var has_bpz := border_pz.size() == H * W
	var has_bnz := border_nz.size() == H * W

	for y in range(y_limit):
		var row_y := y * stride_y
		var by_off := y * D
		var bwx_off := y * W
		for z in range(D):
			var row_yz := row_y + z * W
			for x in range(W):
				var raw := p_macro_ids[row_yz + x]
				if raw <= 0:
					continue

				var k_self := cell_kind[raw]
				var k_px := 0
				if x + 1 < W:
					var nr := p_macro_ids[row_yz + x + 1]
					k_px = cell_kind[nr] if nr > 0 else 0
				elif has_bpx:
					k_px = border_px[by_off + z]

				var k_nx := 0
				if x - 1 >= 0:
					var nr := p_macro_ids[row_yz + x - 1]
					k_nx = cell_kind[nr] if nr > 0 else 0
				elif has_bnx:
					k_nx = border_nx[by_off + z]

				var k_py := 0
				if y + 1 < H:
					var nr := p_macro_ids[row_yz + stride_y + x]
					k_py = cell_kind[nr] if nr > 0 else 0

				var k_ny := 1
				if y - 1 >= 0:
					var nr := p_macro_ids[row_yz - stride_y + x]
					k_ny = cell_kind[nr] if nr > 0 else 0

				var k_pz := 0
				if z + 1 < D:
					var nr := p_macro_ids[row_yz + W + x]
					k_pz = cell_kind[nr] if nr > 0 else 0
				elif has_bpz:
					k_pz = border_pz[bwx_off + x]

				var k_nz := 0
				if z - 1 >= 0:
					var nr := p_macro_ids[row_yz - W + x]
					k_nz = cell_kind[nr] if nr > 0 else 0
				elif has_bnz:
					k_nz = border_nz[bwx_off + x]

				if k_self == 2:
					# Liquid block: ONLY emit faces touching air (0), culling liquid-to-liquid & liquid-to-solid!
					if k_px != 0 and k_nx != 0 and k_py != 0 and k_ny != 0 and k_pz != 0 and k_nz != 0:
						continue
					var bid: String = p_palette[raw - 1]
					var bucket: Array
					if liquid_buckets.has(bid):
						bucket = liquid_buckets[bid]
					else:
						bucket = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
						liquid_buckets[bid] = bucket
					var verts: PackedVector3Array = bucket[0]
					var norms: PackedVector3Array = bucket[1]
					var uvs: PackedVector2Array = bucket[2]
					var px := float(x)
					var py := float(y)
					var pz := float(z)
					var top_drop := -0.12 if k_py == 0 else 0.0
					if k_px == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 0, top_drop)
					if k_nx == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 1, top_drop)
					if k_py == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 2, top_drop)
					if k_ny == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 3, top_drop)
					if k_pz == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 4, top_drop)
					if k_nz == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 5, top_drop)
				else:
					# Solid / Glass block: cull only against opaque solids (1); render cleanly under water (2)!
					if k_px == 1 and k_nx == 1 and k_py == 1 and k_ny == 1 and k_pz == 1 and k_nz == 1:
						continue
					var bid: String = p_palette[raw - 1]
					var bucket: Array
					if solid_buckets.has(bid):
						bucket = solid_buckets[bid]
					else:
						bucket = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
						solid_buckets[bid] = bucket
					var verts: PackedVector3Array = bucket[0]
					var norms: PackedVector3Array = bucket[1]
					var uvs: PackedVector2Array = bucket[2]
					var px := float(x)
					var py := float(y)
					var pz := float(z)
					if k_px != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 0)
					if k_nx != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 1)
					if k_py != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 2)
					if k_ny != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 3)
					if k_pz != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 4)
					if k_nz != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 5)

	return {"solid": solid_buckets, "liquid": liquid_buckets}


static func _append_quad_fast(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	uvs: PackedVector2Array,
	px: float,
	py: float,
	pz: float,
	fi: int
) -> void:
	var q: Array = _QUADS[fi]
	var n: Vector3 = _NORMALS[fi]
	var p0: Vector3 = q[0]
	var p1: Vector3 = q[1]
	var p2: Vector3 = q[2]
	var p3: Vector3 = q[3]
	var v0 := Vector3(px + p0.x, py + p0.y, pz + p0.z)
	var v1 := Vector3(px + p1.x, py + p1.y, pz + p1.z)
	var v2 := Vector3(px + p2.x, py + p2.y, pz + p2.z)
	var v3 := Vector3(px + p3.x, py + p3.y, pz + p3.z)

	verts.append(v0); verts.append(v2); verts.append(v1)
	verts.append(v0); verts.append(v3); verts.append(v2)
	norms.append(n); norms.append(n); norms.append(n)
	norms.append(n); norms.append(n); norms.append(n)
	uvs.append(_UVS[0]); uvs.append(_UVS[2]); uvs.append(_UVS[1])
	uvs.append(_UVS[0]); uvs.append(_UVS[3]); uvs.append(_UVS[2])


static func _append_quad_liquid(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	uvs: PackedVector2Array,
	px: float,
	py: float,
	pz: float,
	fi: int,
	top_drop: float
) -> void:
	var q: Array = _QUADS[fi]
	var n: Vector3 = _NORMALS[fi]
	var p0: Vector3 = q[0]
	var p1: Vector3 = q[1]
	var p2: Vector3 = q[2]
	var p3: Vector3 = q[3]
	var v0 := Vector3(px + p0.x, py + p0.y + (top_drop if p0.y > 0.5 else 0.0), pz + p0.z)
	var v1 := Vector3(px + p1.x, py + p1.y + (top_drop if p1.y > 0.5 else 0.0), pz + p1.z)
	var v2 := Vector3(px + p2.x, py + p2.y + (top_drop if p2.y > 0.5 else 0.0), pz + p2.z)
	var v3 := Vector3(px + p3.x, py + p3.y + (top_drop if p3.y > 0.5 else 0.0), pz + p3.z)

	verts.append(v0); verts.append(v2); verts.append(v1)
	verts.append(v0); verts.append(v3); verts.append(v2)
	norms.append(n); norms.append(n); norms.append(n)
	norms.append(n); norms.append(n); norms.append(n)
	uvs.append(_UVS[0]); uvs.append(_UVS[2]); uvs.append(_UVS[1])
	uvs.append(_UVS[0]); uvs.append(_UVS[3]); uvs.append(_UVS[2])


func apply_precomputed_arrays(packed_buckets: Dictionary) -> void:
	## Main-thread commit of precomputed solid (with collision) & liquid (swimmable, zero collision) meshes!
	_ensure_nodes()
	is_dirty = false
	is_urgent_dirty = false

	var solid_buckets: Dictionary = packed_buckets.get("solid", {})
	var liquid_buckets: Dictionary = packed_buckets.get("liquid", {})
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null

	var solid_mesh := ArrayMesh.new()
	for bid in solid_buckets.keys():
		var bucket: Array = solid_buckets[bid]
		var verts: PackedVector3Array = bucket[0]
		if verts.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = bucket[1]
		arr[Mesh.ARRAY_TEX_UV] = bucket[2]
		solid_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if catalog != null:
			solid_mesh.surface_set_material(solid_mesh.get_surface_count() - 1, catalog.get_block_material(String(bid)))

	var liq_mesh := ArrayMesh.new()
	for bid in liquid_buckets.keys():
		var bucket: Array = liquid_buckets[bid]
		var verts: PackedVector3Array = bucket[0]
		if verts.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = bucket[1]
		arr[Mesh.ARRAY_TEX_UV] = bucket[2]
		liq_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		liq_mesh.surface_set_material(liq_mesh.get_surface_count() - 1, get_liquid_material(String(bid)))

	_mesh_inst.mesh = solid_mesh
	_liquid_mesh_inst.mesh = liq_mesh if liq_mesh.get_surface_count() > 0 else null
	if solid_mesh.get_surface_count() > 0:
		_col_shape.shape = solid_mesh.create_trimesh_shape()
	else:
		_col_shape.shape = null


func rebuild_mesh(world: Node) -> void:
	## Fast synchronous rebuild (center spawn chunks + instant player edits / 1/8 chiseling).
	_ensure_nodes()
	is_dirty = false
	is_urgent_dirty = false

	var cell_kind := PackedByteArray()
	cell_kind.resize(palette.size() + 1)
	cell_kind[0] = 0
	for pi in range(palette.size()):
		var bid: String = palette[pi]
		if LIQUID_IDS.has(bid):
			cell_kind[pi + 1] = 2
		elif bid == "sf_transparent_al":
			cell_kind[pi + 1] = 0
		else:
			cell_kind[pi + 1] = 1

	var solid_buckets: Dictionary = {}
	var liquid_buckets: Dictionary = {}
	var base_wx := chunk_coord.x * W
	var base_wz := chunk_coord.y * D
	var stride_y := W * D
	var y_limit := mini(max_y + 1, H)

	for y in range(y_limit):
		var row_y := y * stride_y
		for z in range(D):
			var row_yz := row_y + z * W
			for x in range(W):
				var raw := macro_ids[row_yz + x]
				if raw <= 0:
					continue

				var k_self := cell_kind[raw]
				var k_px := 0
				if x + 1 < W:
					var nr := macro_ids[row_yz + x + 1]
					k_px = cell_kind[nr] if nr > 0 else 0
				elif world != null:
					k_px = world.get_cell_kind_world(base_wx + x + 1, y, base_wz + z)

				var k_nx := 0
				if x - 1 >= 0:
					var nr := macro_ids[row_yz + x - 1]
					k_nx = cell_kind[nr] if nr > 0 else 0
				elif world != null:
					k_nx = world.get_cell_kind_world(base_wx + x - 1, y, base_wz + z)

				var k_py := 0
				if y + 1 < H:
					var nr := macro_ids[row_yz + stride_y + x]
					k_py = cell_kind[nr] if nr > 0 else 0

				var k_ny := 1
				if y - 1 >= 0:
					var nr := macro_ids[row_yz - stride_y + x]
					k_ny = cell_kind[nr] if nr > 0 else 0

				var k_pz := 0
				if z + 1 < D:
					var nr := macro_ids[row_yz + W + x]
					k_pz = cell_kind[nr] if nr > 0 else 0
				elif world != null:
					k_pz = world.get_cell_kind_world(base_wx + x, y, base_wz + z + 1)

				var k_nz := 0
				if z - 1 >= 0:
					var nr := macro_ids[row_yz - W + x]
					k_nz = cell_kind[nr] if nr > 0 else 0
				elif world != null:
					k_nz = world.get_cell_kind_world(base_wx + x, y, base_wz + z - 1)

				if k_self == 2:
					if k_px != 0 and k_nx != 0 and k_py != 0 and k_ny != 0 and k_pz != 0 and k_nz != 0:
						continue
					var bid: String = palette[raw - 1]
					var bucket: Array
					if liquid_buckets.has(bid):
						bucket = liquid_buckets[bid]
					else:
						bucket = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
						liquid_buckets[bid] = bucket
					var verts: PackedVector3Array = bucket[0]
					var norms: PackedVector3Array = bucket[1]
					var uvs: PackedVector2Array = bucket[2]
					var px := float(x)
					var py := float(y)
					var pz := float(z)
					var top_drop := -0.12 if k_py == 0 else 0.0
					if k_px == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 0, top_drop)
					if k_nx == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 1, top_drop)
					if k_py == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 2, top_drop)
					if k_ny == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 3, top_drop)
					if k_pz == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 4, top_drop)
					if k_nz == 0: _append_quad_liquid(verts, norms, uvs, px, py, pz, 5, top_drop)
				else:
					if k_px == 1 and k_nx == 1 and k_py == 1 and k_ny == 1 and k_pz == 1 and k_nz == 1:
						continue
					var bid: String = palette[raw - 1]
					var bucket: Array
					if solid_buckets.has(bid):
						bucket = solid_buckets[bid]
					else:
						bucket = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
						solid_buckets[bid] = bucket
					var verts: PackedVector3Array = bucket[0]
					var norms: PackedVector3Array = bucket[1]
					var uvs: PackedVector2Array = bucket[2]
					var px := float(x)
					var py := float(y)
					var pz := float(z)
					if k_px != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 0)
					if k_nx != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 1)
					if k_py != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 2)
					if k_ny != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 3)
					if k_pz != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 4)
					if k_nz != 1: _append_quad_fast(verts, norms, uvs, px, py, pz, 5)

	var solid_mesh := ArrayMesh.new()
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null

	for bid in solid_buckets.keys():
		var bucket: Array = solid_buckets[bid]
		var verts: PackedVector3Array = bucket[0]
		if verts.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = bucket[1]
		arr[Mesh.ARRAY_TEX_UV] = bucket[2]
		solid_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if catalog != null:
			solid_mesh.surface_set_material(solid_mesh.get_surface_count() - 1, catalog.get_block_material(String(bid)))

	if micro_cells.size() > 0:
		var pb: Node = get_node_or_null("/root/PatternBuffer") if is_inside_tree() else null
		if pb != null:
			var micro_surfaces: Dictionary = {}
			for k in micro_cells.keys():
				var cell: Dictionary = micro_cells[k]
				var grid: PackedByteArray = cell["grid"]
				pb.emit_grid_into_surfaces(
					grid,
					Vector3(k.x, k.y, k.z),
					String(cell["primary"]),
					String(cell["accent"]),
					int(cell["orientation"]),
					micro_surfaces
				)
			for bid in micro_surfaces.keys():
				var st: SurfaceTool = micro_surfaces[bid]
				if catalog != null:
					st.set_material(catalog.get_block_material(String(bid)))
				st.commit(solid_mesh)

	var liq_mesh := ArrayMesh.new()
	for bid in liquid_buckets.keys():
		var bucket: Array = liquid_buckets[bid]
		var verts: PackedVector3Array = bucket[0]
		if verts.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = bucket[1]
		arr[Mesh.ARRAY_TEX_UV] = bucket[2]
		liq_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		liq_mesh.surface_set_material(liq_mesh.get_surface_count() - 1, get_liquid_material(String(bid)))

	_mesh_inst.mesh = solid_mesh
	_liquid_mesh_inst.mesh = liq_mesh if liq_mesh.get_surface_count() > 0 else null
	if solid_mesh.get_surface_count() > 0:
		_col_shape.shape = solid_mesh.create_trimesh_shape()
	else:
		_col_shape.shape = null
