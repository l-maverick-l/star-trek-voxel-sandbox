extends Node
## 1/8 Micro-Voxel (8x8x8) Pattern Buffer + 48-Orientation (24 Rotations x Mirror) Mesh Builder.

const GRID := 8
const CELL := 1.0 / float(GRID)

var patterns: Array = []
var patterns_by_id: Dictionary = {}
var orientation_bases: Array[Basis] = []

var _mesh_cache: Dictionary = {}


func _ready() -> void:
	_build_48_orientations()
	load_patterns()


func _build_48_orientations() -> void:
	orientation_bases.clear()
	var axes := [
		Vector3(1, 0, 0), Vector3(-1, 0, 0),
		Vector3(0, 1, 0), Vector3(0, -1, 0),
		Vector3(0, 0, 1), Vector3(0, 0, -1),
	]
	# First 24: proper right-handed 90-degree 3D rotations (det = +1)
	for x_ax in axes:
		for y_ax in axes:
			if absf(x_ax.dot(y_ax)) > 0.5:
				continue
			var z_ax: Vector3 = x_ax.cross(y_ax)
			orientation_bases.append(Basis(x_ax, y_ax, z_ax))
	# Next 24: X-mirrored variants (det = -1)
	var mirror_x := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	for i in range(24):
		orientation_bases.append(mirror_x * orientation_bases[i])


func load_patterns() -> void:
	patterns.clear()
	patterns_by_id.clear()
	var path := "res://data/carved_patterns.json"
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			patterns = parsed.get("patterns", [])
			for p in patterns:
				patterns_by_id[p["id"]] = p
	# Also load any custom player-chiseled patterns saved in user://custom_patterns.json
	var custom_path := "user://custom_patterns.json"
	if FileAccess.file_exists(custom_path):
		var cp: Variant = JSON.parse_string(FileAccess.get_file_as_string(custom_path))
		if typeof(cp) == TYPE_ARRAY:
			for p in cp:
				if typeof(p) == TYPE_DICTIONARY and p.has("id") and not patterns_by_id.has(p["id"]):
					patterns.append(p)
					patterns_by_id[p["id"]] = p


func encode_grid_rle(grid: PackedByteArray) -> Array:
	var out: Array = []
	if grid.size() == 0:
		return out
	var cur := int(grid[0])
	var cnt := 1
	for i in range(1, grid.size()):
		var v := int(grid[i])
		if v == cur:
			cnt += 1
		else:
			out.append([cur, cnt])
			cur = v
			cnt = 1
	out.append([cur, cnt])
	return out


func register_custom_pattern(pat_name: String, primary_id: String, accent_id: String, grid: PackedByteArray) -> Dictionary:
	var pid := "custom_%d" % Time.get_ticks_msec()
	var p := {
		"id": pid,
		"name": pat_name,
		"category": "custom",
		"era": "CUSTOM",
		"default_primary": primary_id,
		"default_accent": accent_id,
		"symmetry": "rotatable",
		"voxels_rle": encode_grid_rle(grid),
		"description": "Custom 1/8 carved Replicator Pattern captured in-world.",
	}
	patterns.append(p)
	patterns_by_id[pid] = p
	_save_custom_patterns()
	return p


func _save_custom_patterns() -> void:
	var customs: Array = []
	for p in patterns:
		if String(p.get("category", "")) == "custom":
			customs.append(p)
	var f := FileAccess.open("user://custom_patterns.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(customs, "  "))
		f.close()


func build_mesh_from_grid(grid: PackedByteArray, primary_block: String, accent_block: String, orientation_idx: int = 0) -> ArrayMesh:
	var ori := posmod(orientation_idx, orientation_bases.size())
	var b: Basis = orientation_bases[ori]
	var flipped := b.determinant() < 0.0
	var mesh := ArrayMesh.new()
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var mat_ids := {1: primary_block, 2: accent_block}
	for mat_slot in [1, 2]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_faces := false
		for y in range(GRID):
			for z in range(GRID):
				for x in range(GRID):
					if grid[y * 64 + z * 8 + x] != mat_slot:
						continue
					var base_pos := Vector3(x * CELL - 0.5, y * CELL - 0.5, z * CELL - 0.5)
					for face_idx in range(6):
						var n: Vector3i = _FACE_NORMALS[face_idx]
						var nx := x + n.x
						var ny := y + n.y
						var nz := z + n.z
						var occluded := false
						if nx >= 0 and nx < GRID and ny >= 0 and ny < GRID and nz >= 0 and nz < GRID:
							occluded = grid[ny * 64 + nz * 8 + nx] != 0
						if occluded:
							continue
						has_faces = true
						_emit_quad(st, base_pos, face_idx, b, flipped)
		if has_faces:
			if catalog != null:
				st.set_material(catalog.get_block_material(mat_ids[mat_slot]))
			st.commit(mesh)
	return mesh


func emit_grid_into_surfaces(grid: PackedByteArray, world_offset: Vector3, primary_block: String, accent_block: String, orientation_idx: int, surfaces: Dictionary) -> void:
	## Appends culled 1/8 micro-voxel faces directly into a chunk's per-material SurfaceTool dictionary!
	var ori := posmod(orientation_idx, orientation_bases.size())
	var b: Basis = orientation_bases[ori]
	var flipped := b.determinant() < 0.0
	var mat_ids := {1: primary_block, 2: accent_block}
	for y in range(GRID):
		for z in range(GRID):
			for x in range(GRID):
				var slot := int(grid[y * 64 + z * 8 + x])
				if slot == 0:
					continue
				var bid: String = mat_ids.get(slot, primary_block)
				if not surfaces.has(bid):
					var st_new := SurfaceTool.new()
					st_new.begin(Mesh.PRIMITIVE_TRIANGLES)
					surfaces[bid] = st_new
				var st: SurfaceTool = surfaces[bid]
				var base_pos := Vector3(x * CELL - 0.5, y * CELL - 0.5, z * CELL - 0.5)
				for face_idx in range(6):
					var n: Vector3i = _FACE_NORMALS[face_idx]
					var nx := x + n.x
					var ny := y + n.y
					var nz := z + n.z
					var occluded := false
					if nx >= 0 and nx < GRID and ny >= 0 and ny < GRID and nz >= 0 and nz < GRID:
						occluded = grid[ny * 64 + nz * 8 + nx] != 0
					if occluded:
						continue
					_emit_quad_offset(st, base_pos, world_offset, face_idx, b, flipped)


func decode_grid(pattern_dict: Dictionary) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(GRID * GRID * GRID)
	var idx := 0
	for run in pattern_dict.get("voxels_rle", []):
		var val := int(run[0])
		var cnt := int(run[1])
		for _i in range(cnt):
			if idx < buf.size():
				buf[idx] = val
				idx += 1
	return buf


func build_pattern_mesh(pattern_id: String, primary_block: String = "", accent_block: String = "", orientation_idx: int = 0) -> ArrayMesh:
	var p: Dictionary = patterns_by_id.get(pattern_id, {})
	if p.is_empty():
		return ArrayMesh.new()
	var prim_id := primary_block if primary_block != "" else String(p.get("default_primary", "sf_tng_wall"))
	var acc_id := accent_block if accent_block != "" else String(p.get("default_accent", "sf_lcars_amber"))
	var ori := posmod(orientation_idx, orientation_bases.size())
	var key := "%s|%s|%s|%d" % [pattern_id, prim_id, acc_id, ori]
	if _mesh_cache.has(key):
		return _mesh_cache[key]

	var grid := decode_grid(p)
	var b: Basis = orientation_bases[ori]
	var flipped := b.determinant() < 0.0
	var mesh := ArrayMesh.new()

	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var mat_ids := {1: prim_id, 2: acc_id}

	for mat_slot in [1, 2]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_faces := false
		for y in range(GRID):
			for z in range(GRID):
				for x in range(GRID):
					if grid[y * 64 + z * 8 + x] != mat_slot:
						continue
					var base_pos := Vector3(x * CELL - 0.5, y * CELL - 0.5, z * CELL - 0.5)
					for face_idx in range(6):
						var n: Vector3i = _FACE_NORMALS[face_idx]
						var nx := x + n.x
						var ny := y + n.y
						var nz := z + n.z
						var occluded := false
						if nx >= 0 and nx < GRID and ny >= 0 and ny < GRID and nz >= 0 and nz < GRID:
							occluded = grid[ny * 64 + nz * 8 + nx] != 0
						if occluded:
							continue
						has_faces = true
						_emit_quad(st, base_pos, face_idx, b, flipped)
		if has_faces:
			if catalog != null:
				st.set_material(catalog.get_block_material(mat_ids[mat_slot]))
			st.commit(mesh)

	_mesh_cache[key] = mesh
	return mesh


const _FACE_NORMALS := [
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
	Vector3i(0, 0, 1),
	Vector3i(0, 0, -1),
]

const _FACE_VERTS := [
	# +X
	[Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)],
	# -X
	[Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)],
	# +Y
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)],
	# -Y
	[Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)],
	# +Z
	[Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)],
	# -Z
	[Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)],
]


func _emit_quad_offset(st: SurfaceTool, base_pos: Vector3, world_offset: Vector3, face_idx: int, b: Basis, flipped: bool) -> void:
	var n_local := Vector3(_FACE_NORMALS[face_idx])
	var n_rot := (b * n_local).normalized()
	var verts: Array = _FACE_VERTS[face_idx]
	var pts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for v_off in verts:
		var p_local: Vector3 = base_pos + v_off * CELL
		pts.append(world_offset + Vector3(0.5, 0.5, 0.5) + (b * p_local))
		var uv := Vector2(p_local.x + 0.5, 1.0 - (p_local.y + 0.5))
		if absf(n_local.x) > 0.5:
			uv = Vector2(p_local.z + 0.5, 1.0 - (p_local.y + 0.5))
		elif absf(n_local.y) > 0.5:
			uv = Vector2(p_local.x + 0.5, p_local.z + 0.5)
		uvs.append(uv)

	var order := [0, 2, 1, 0, 3, 2] if not flipped else [0, 1, 2, 0, 2, 3]
	for idx in order:
		st.set_normal(n_rot)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])


func _emit_quad(st: SurfaceTool, base_pos: Vector3, face_idx: int, b: Basis, flipped: bool) -> void:
	var n_local := Vector3(_FACE_NORMALS[face_idx])
	var n_rot := (b * n_local).normalized()
	var verts: Array = _FACE_VERTS[face_idx]
	var pts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for v_off in verts:
		var p_local: Vector3 = base_pos + v_off * CELL
		pts.append(b * p_local)
		# World-aligned block UVs so textures stay crisp across 1/8 subdivisions
		var uv := Vector2(p_local.x + 0.5, 1.0 - (p_local.y + 0.5))
		if absf(n_local.x) > 0.5:
			uv = Vector2(p_local.z + 0.5, 1.0 - (p_local.y + 0.5))
		elif absf(n_local.y) > 0.5:
			uv = Vector2(p_local.x + 0.5, p_local.z + 0.5)
		uvs.append(uv)

	var order := [0, 2, 1, 0, 3, 2] if not flipped else [0, 1, 2, 0, 2, 3]
	for idx in order:
		st.set_normal(n_rot)
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])
