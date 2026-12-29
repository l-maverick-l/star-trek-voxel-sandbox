class_name VoxelChunk
extends StaticBody3D
## 16x32x16 Voxel Column Chunk supporting both 1m PBR macro blocks
## and 1/8 (8x8x8) carved/chiseled micro-voxel blocks with exact trimesh collision.

const W := 16
const H := 32
const D := 16

var chunk_coord: Vector2i = Vector2i.ZERO
var macro_ids: PackedInt32Array = PackedInt32Array() # 0=air, >0=palette index+1, -1=micro block
var palette: Array[String] = []
var palette_lookup: Dictionary = {}
var micro_cells: Dictionary = {} # Vector3i(lx,ly,lz) -> {primary, accent, orientation, grid: PackedByteArray}
var is_dirty: bool = true

var _mesh_inst: MeshInstance3D
var _col_shape: CollisionShape3D

const _DIRS := [
	Vector3i(1, 0, 0),
	Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0),
	Vector3i(0, -1, 0),
	Vector3i(0, 0, 1),
	Vector3i(0, 0, -1),
]

const _QUADS := [
	[Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)], # +X
	[Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)], # -X
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)], # +Y
	[Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)], # -Y
	[Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)], # +Z
	[Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)], # -Z
]

const _UVS := [
	Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
]


func _init() -> void:
	macro_ids.resize(W * H * D)


func _ready() -> void:
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "ChunkMesh"
	add_child(_mesh_inst)
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "ChunkCollision"
	add_child(_col_shape)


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


func set_macro(lx: int, ly: int, lz: int, block_id: String) -> void:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return
	var k := Vector3i(lx, ly, lz)
	if micro_cells.has(k):
		micro_cells.erase(k)
	macro_ids[_idx(lx, ly, lz)] = _get_or_add_palette(block_id)
	is_dirty = true


func get_macro_id(lx: int, ly: int, lz: int) -> String:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return ""
	var raw := macro_ids[_idx(lx, ly, lz)]
	if raw <= 0:
		return ""
	return palette[raw - 1]


func is_opaque_local(lx: int, ly: int, lz: int) -> bool:
	if ly < 0 or ly >= H or lx < 0 or lx >= W or lz < 0 or lz >= D:
		return false
	var raw := macro_ids[_idx(lx, ly, lz)]
	if raw <= 0:
		return false
	return palette[raw - 1] != "sf_transparent_al"


func set_micro_cell(lx: int, ly: int, lz: int, primary: String, accent: String, orientation: int, grid: PackedByteArray) -> void:
	if lx < 0 or lx >= W or ly < 0 or ly >= H or lz < 0 or lz >= D:
		return
	macro_ids[_idx(lx, ly, lz)] = -1
	micro_cells[Vector3i(lx, ly, lz)] = {
		"primary": primary,
		"accent": accent,
		"orientation": orientation,
		"grid": grid,
	}
	is_dirty = true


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
	set_micro_cell(lx, ly, lz, pri, fallback_mat, 0, grid)
	return micro_cells[k]


func rebuild_mesh(world: Node) -> void:
	is_dirty = false
	if _mesh_inst == null:
		return

	var surfaces: Dictionary = {} # block_id -> SurfaceTool
	var base_wx := chunk_coord.x * W
	var base_wz := chunk_coord.y * D

	# 1. Emit face-culled 1m macro voxels
	for y in range(H):
		for z in range(D):
			for x in range(W):
				var raw := macro_ids[_idx(x, y, z)]
				if raw <= 0:
					continue
				var bid: String = palette[raw - 1]
				var st: SurfaceTool
				if surfaces.has(bid):
					st = surfaces[bid]
				else:
					st = SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					surfaces[bid] = st

				var pos := Vector3(x, y, z)
				for fi in range(6):
					var d: Vector3i = _DIRS[fi]
					var nx := x + d.x
					var ny := y + d.y
					var nz := z + d.z
					var occ := false
					if nx >= 0 and nx < W and ny >= 0 and ny < H and nz >= 0 and nz < D:
						occ = is_opaque_local(nx, ny, nz)
					elif ny >= 0 and ny < H:
						occ = world.is_macro_opaque(base_wx + nx, ny, base_wz + nz)
					if occ:
						continue
					var q: Array = _QUADS[fi]
					var n := Vector3(d)
					for vi in [0, 2, 1, 0, 3, 2]:
						st.set_normal(n)
						st.set_uv(_UVS[vi])
						st.add_vertex(pos + q[vi])

	# 2. Emit all 1/8 carved & live-chiseled micro-voxel blocks in this chunk
	if micro_cells.size() > 0:
		var pb: Node = get_node_or_null("/root/PatternBuffer")
		if pb != null:
			for k in micro_cells.keys():
				var cell: Dictionary = micro_cells[k]
				var grid: PackedByteArray = cell["grid"]
				pb.emit_grid_into_surfaces(
					grid,
					Vector3(k.x, k.y, k.z),
					String(cell["primary"]),
					String(cell["accent"]),
					int(cell["orientation"]),
					surfaces
				)

	var mesh := ArrayMesh.new()
	var catalog: Node = get_node_or_null("/root/AssetCatalog")
	for bid in surfaces.keys():
		var st: SurfaceTool = surfaces[bid]
		if catalog != null:
			st.set_material(catalog.get_block_material(bid))
		st.commit(mesh)

	_mesh_inst.mesh = mesh
	if mesh.get_surface_count() > 0:
		_col_shape.shape = mesh.create_trimesh_shape()
	else:
		_col_shape.shape = null
