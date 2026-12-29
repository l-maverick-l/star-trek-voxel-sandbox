class_name VoxelChunk
extends StaticBody3D
## 16x128x16 Voxel Column Chunk supporting deep underground cave/dungeon strata (y=0..48),
## rich surface biomes (y=48..76), and 70+ blocks of open vertical build height (up to y=127).
## Supports both 1m PBR macro blocks and 1/8 (8x8x8) carved/chiseled micro-voxel blocks
## using fast thread-safe direct PackedVector3Array meshing with active-height bounds.

const W := 16
const H := 128
const D := 16

var chunk_coord: Vector2i = Vector2i.ZERO
var macro_ids: PackedInt32Array = PackedInt32Array() # 0=air, >0=palette index+1, -1=micro block
var palette: Array[String] = []
var palette_lookup: Dictionary = {}
var micro_cells: Dictionary = {} # Vector3i(lx,ly,lz) -> {primary, accent, orientation, grid: PackedByteArray}
var max_y: int = 0
var is_dirty: bool = false
var is_urgent_dirty: bool = false

var _mesh_inst: MeshInstance3D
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


func _init() -> void:
	macro_ids.resize(W * H * D)


func _ready() -> void:
	_ensure_nodes()


func _ensure_nodes() -> void:
	if _mesh_inst == null:
		_mesh_inst = MeshInstance3D.new()
		_mesh_inst.name = "ChunkMesh"
		add_child(_mesh_inst)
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


func is_opaque_local(lx: int, ly: int, lz: int) -> bool:
	if ly < 0 or ly >= H or lx < 0 or lx >= W or lz < 0 or lz >= D:
		return false
	var raw := macro_ids[_idx(lx, ly, lz)]
	if raw <= 0:
		return false
	return palette[raw - 1] != "sf_transparent_al"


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
	if cur != "":
		grid.fill(1)
	else:
		grid.fill(0)
	var pri := cur if cur != "" else fallback_mat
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
	## 100% thread-safe pure-data mesher for 1m macro blocks using PackedVector3Array.
	## border_* arrays (size H*16) store exact cave-aware solidity of the adjacent column so
	## underground caves crossing chunk boundaries render completely seamlessly with zero gaps!
	var opaque_flags := PackedByteArray()
	opaque_flags.resize(p_palette.size() + 1)
	opaque_flags[0] = 0
	for pi in range(p_palette.size()):
		opaque_flags[pi + 1] = 0 if p_palette[pi] == "sf_transparent_al" else 1

	var buckets: Dictionary = {} # block_id -> [verts, norms, uvs]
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

				# Fast interior-occlusion short-circuit (skips 6-direction allocation for completely buried rock!)
				var occ_px := false
				if x + 1 < W:
					var nr := p_macro_ids[row_yz + x + 1]
					occ_px = nr > 0 and opaque_flags[nr] == 1
				elif has_bpx:
					occ_px = border_px[by_off + z] == 1

				var occ_nx := false
				if x - 1 >= 0:
					var nr := p_macro_ids[row_yz + x - 1]
					occ_nx = nr > 0 and opaque_flags[nr] == 1
				elif has_bnx:
					occ_nx = border_nx[by_off + z] == 1

				var occ_py := false
				if y + 1 < H:
					var nr := p_macro_ids[row_yz + stride_y + x]
					occ_py = nr > 0 and opaque_flags[nr] == 1

				var occ_ny := true
				if y - 1 >= 0:
					var nr := p_macro_ids[row_yz - stride_y + x]
					occ_ny = nr > 0 and opaque_flags[nr] == 1

				var occ_pz := false
				if z + 1 < D:
					var nr := p_macro_ids[row_yz + W + x]
					occ_pz = nr > 0 and opaque_flags[nr] == 1
				elif has_bpz:
					occ_pz = border_pz[bwx_off + x] == 1

				var occ_nz := false
				if z - 1 >= 0:
					var nr := p_macro_ids[row_yz - W + x]
					occ_nz = nr > 0 and opaque_flags[nr] == 1
				elif has_bnz:
					occ_nz = border_nz[bwx_off + x] == 1

				if occ_px and occ_nx and occ_py and occ_ny and occ_pz and occ_nz:
					continue

				var bid: String = p_palette[raw - 1]
				var bucket: Array
				if buckets.has(bid):
					bucket = buckets[bid]
				else:
					bucket = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
					buckets[bid] = bucket

				var verts: PackedVector3Array = bucket[0]
				var norms: PackedVector3Array = bucket[1]
				var uvs: PackedVector2Array = bucket[2]
				var px := float(x)
				var py := float(y)
				var pz := float(z)

				if not occ_px: _append_quad_fast(verts, norms, uvs, px, py, pz, 0)
				if not occ_nx: _append_quad_fast(verts, norms, uvs, px, py, pz, 1)
				if not occ_py: _append_quad_fast(verts, norms, uvs, px, py, pz, 2)
				if not occ_ny: _append_quad_fast(verts, norms, uvs, px, py, pz, 3)
				if not occ_pz: _append_quad_fast(verts, norms, uvs, px, py, pz, 4)
				if not occ_nz: _append_quad_fast(verts, norms, uvs, px, py, pz, 5)

	return buckets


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


func apply_precomputed_arrays(buckets: Dictionary) -> void:
	## Main-thread commit of precomputed thread arrays into ArrayMesh + Trimesh collision.
	_ensure_nodes()
	is_dirty = false
	is_urgent_dirty = false

	var mesh := ArrayMesh.new()
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null

	for bid in buckets.keys():
		var bucket: Array = buckets[bid]
		var verts: PackedVector3Array = bucket[0]
		if verts.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = bucket[1]
		arr[Mesh.ARRAY_TEX_UV] = bucket[2]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if catalog != null:
			mesh.surface_set_material(mesh.get_surface_count() - 1, catalog.get_block_material(String(bid)))

	_mesh_inst.mesh = mesh
	if mesh.get_surface_count() > 0:
		_col_shape.shape = mesh.create_trimesh_shape()
	else:
		_col_shape.shape = null


func rebuild_mesh(world: Node) -> void:
	## Fast synchronous rebuild (used for center spawn chunks and instant player edits / 1/8 chiseling).
	_ensure_nodes()
	is_dirty = false
	is_urgent_dirty = false

	var opaque_flags := PackedByteArray()
	opaque_flags.resize(palette.size() + 1)
	opaque_flags[0] = 0
	for pi in range(palette.size()):
		opaque_flags[pi + 1] = 0 if palette[pi] == "sf_transparent_al" else 1

	var buckets: Dictionary = {} # block_id -> [verts, norms, uvs]
	var base_wx := chunk_coord.x * W
	var base_wz := chunk_coord.y * D
	var stride_y := W * D
	var y_limit := mini(max_y + 1, H)

	# 1. Fast direct-array face-culled 1m macro voxels
	for y in range(y_limit):
		var row_y := y * stride_y
		for z in range(D):
			var row_yz := row_y + z * W
			for x in range(W):
				var raw := macro_ids[row_yz + x]
				if raw <= 0:
					continue

				var occ_px := false
				if x + 1 < W:
					var nr := macro_ids[row_yz + x + 1]
					occ_px = nr > 0 and opaque_flags[nr] == 1
				elif world != null:
					occ_px = world.is_macro_opaque(base_wx + x + 1, y, base_wz + z)

				var occ_nx := false
				if x - 1 >= 0:
					var nr := macro_ids[row_yz + x - 1]
					occ_nx = nr > 0 and opaque_flags[nr] == 1
				elif world != null:
					occ_nx = world.is_macro_opaque(base_wx + x - 1, y, base_wz + z)

				var occ_py := false
				if y + 1 < H:
					var nr := macro_ids[row_yz + stride_y + x]
					occ_py = nr > 0 and opaque_flags[nr] == 1

				var occ_ny := true
				if y - 1 >= 0:
					var nr := macro_ids[row_yz - stride_y + x]
					occ_ny = nr > 0 and opaque_flags[nr] == 1

				var occ_pz := false
				if z + 1 < D:
					var nr := macro_ids[row_yz + W + x]
					occ_pz = nr > 0 and opaque_flags[nr] == 1
				elif world != null:
					occ_pz = world.is_macro_opaque(base_wx + x, y, base_wz + z + 1)

				var occ_nz := false
				if z - 1 >= 0:
					var nr := macro_ids[row_yz - W + x]
					occ_nz = nr > 0 and opaque_flags[nr] == 1
				elif world != null:
					occ_nz = world.is_macro_opaque(base_wx + x, y, base_wz + z - 1)

				if occ_px and occ_nx and occ_py and occ_ny and occ_pz and occ_nz:
					continue

				var bid: String = palette[raw - 1]
				var bucket: Array
				if buckets.has(bid):
					bucket = buckets[bid]
				else:
					bucket = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
					buckets[bid] = bucket

				var verts: PackedVector3Array = bucket[0]
				var norms: PackedVector3Array = bucket[1]
				var uvs: PackedVector2Array = bucket[2]
				var px := float(x)
				var py := float(y)
				var pz := float(z)

				if not occ_px: _append_quad_fast(verts, norms, uvs, px, py, pz, 0)
				if not occ_nx: _append_quad_fast(verts, norms, uvs, px, py, pz, 1)
				if not occ_py: _append_quad_fast(verts, norms, uvs, px, py, pz, 2)
				if not occ_ny: _append_quad_fast(verts, norms, uvs, px, py, pz, 3)
				if not occ_pz: _append_quad_fast(verts, norms, uvs, px, py, pz, 4)
				if not occ_nz: _append_quad_fast(verts, norms, uvs, px, py, pz, 5)

	var mesh := ArrayMesh.new()
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null

	for bid in buckets.keys():
		var bucket: Array = buckets[bid]
		var verts: PackedVector3Array = bucket[0]
		if verts.size() == 0:
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = bucket[1]
		arr[Mesh.ARRAY_TEX_UV] = bucket[2]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if catalog != null:
			mesh.surface_set_material(mesh.get_surface_count() - 1, catalog.get_block_material(String(bid)))

	# 2. Emit all 1/8 carved & live-chiseled micro-voxel blocks in this chunk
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
				st.commit(mesh)

	_mesh_inst.mesh = mesh
	if mesh.get_surface_count() > 0:
		_col_shape.shape = mesh.create_trimesh_shape()
	else:
		_col_shape.shape = null
