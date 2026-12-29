class_name PlayerController
extends CharacterBody3D
## 1st/3rd-Person Starfleet Explorer Controller with Full-Block Building,
## 1/8 Carved Pattern Stamping (48 orientations + live ghost preview), and Live 1/8 Micro-Chiseling.

signal tool_state_changed()
signal status_message(msg: String)

enum ToolMode { FULL_BLOCK = 1, CARVED_STAMP = 2, MICRO_CHISEL = 3 }

const WALK_SPEED := 6.2
const SPRINT_SPEED := 10.5
const FLY_SPEED := 11.5
const JUMP_VEL := 6.6
const REACH := 8.0

var world: VoxelWorld
var ui_open: bool = false

var tool_mode: int = ToolMode.FULL_BLOCK
var selected_block_id: String = "sf_tng_hull"
var selected_accent_id: String = "sf_lcars_amber"
var selected_pattern_id: String = "lcars_console_angled"
var stamp_rot_idx: int = 0 # 0..23
var stamp_mirrored: bool = false
var chisel_mirror_x: bool = false
var third_person: bool = false
var jetpack_mode: bool = false

var _yaw: float = 0.0
var _pitch: float = -0.18
var _head: Node3D
var _camera: Camera3D
var _avatar: VoxelCharacterRig

var _highlight_macro: MeshInstance3D
var _highlight_micro: MeshInstance3D
var _highlight_micro_mirror: MeshInstance3D
var _stamp_ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D

var _quick_blocks: Array[String] = [
	"sf_tng_hull", "sf_tng_wall", "sf_lcars_amber", "sf_lcars_cyan",
	"sf_holodeck_grid", "sf_warp_core", "sf_transparent_al", "sf_tng_wood_rail",
	"vulcan_stone", "klingon_bulkhead", "romulan_hull", "borg_hull",
	"cardassian_promenade", "bajoran_sandstone", "ferengi_latinum", "andorian_ice_brick",
]
var _quick_idx: int = 0


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.68
	col.shape = cap
	col.position = Vector3(0, 0.86, 0)
	add_child(col)

	_head = Node3D.new()
	_head.position = Vector3(0, 1.54, 0)
	add_child(_head)

	_camera = Camera3D.new()
	_camera.fov = 72.0
	_camera.near = 0.08
	_camera.far = 2600.0
	_head.add_child(_camera)
	_camera.make_current()

	_avatar = VoxelCharacterRig.new()
	add_child(_avatar)
	_avatar.build_from_config(GameState.player_character)
	_avatar.visible = false

	_setup_previews()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _setup_previews() -> void:
	var hl_mat := StandardMaterial3D.new()
	hl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hl_mat.albedo_color = Color(0.22, 0.82, 1.0, 0.28)
	hl_mat.emission_enabled = true
	hl_mat.emission = Color("#38bdf8")
	hl_mat.emission_energy_multiplier = 1.4
	hl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_highlight_macro = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 1.015
	_highlight_macro.mesh = bm
	_highlight_macro.material_override = hl_mat
	_highlight_macro.top_level = true
	_highlight_macro.visible = false
	add_child(_highlight_macro)

	var micro_mat := hl_mat.duplicate() as StandardMaterial3D
	micro_mat.albedo_color = Color(0.98, 0.72, 0.15, 0.42)
	micro_mat.emission = Color("#f59e0b")

	_highlight_micro = MeshInstance3D.new()
	var mbm := BoxMesh.new()
	mbm.size = Vector3.ONE * (1.0 / 8.0 + 0.008)
	_highlight_micro.mesh = mbm
	_highlight_micro.material_override = micro_mat
	_highlight_micro.top_level = true
	_highlight_micro.visible = false
	add_child(_highlight_micro)

	_highlight_micro_mirror = MeshInstance3D.new()
	_highlight_micro_mirror.mesh = mbm
	_highlight_micro_mirror.material_override = hl_mat
	_highlight_micro_mirror.top_level = true
	_highlight_micro_mirror.visible = false
	add_child(_highlight_micro_mirror)

	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(0.25, 0.90, 1.0, 0.45)
	_ghost_mat.emission_enabled = true
	_ghost_mat.emission = Color("#38bdf8")
	_ghost_mat.emission_energy_multiplier = 1.1

	_stamp_ghost = MeshInstance3D.new()
	_stamp_ghost.top_level = true
	_stamp_ghost.visible = false
	add_child(_stamp_ghost)
	_refresh_stamp_ghost_mesh()


func _refresh_stamp_ghost_mesh() -> void:
	if _stamp_ghost == null:
		return
	var ori := get_effective_orientation()
	var m: ArrayMesh = PatternBuffer.build_pattern_mesh(selected_pattern_id, selected_block_id, selected_accent_id, ori)
	_stamp_ghost.mesh = m
	_stamp_ghost.material_override = _ghost_mat


func get_effective_orientation() -> int:
	return stamp_rot_idx + (24 if stamp_mirrored else 0)


func set_ui_open(open: bool) -> void:
	ui_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func select_block(bid: String, as_accent: bool = false) -> void:
	if as_accent:
		selected_accent_id = bid
	else:
		selected_block_id = bid
	_refresh_stamp_ghost_mesh()
	tool_state_changed.emit()


func select_pattern(pid: String) -> void:
	selected_pattern_id = pid
	var pdef: Dictionary = PatternBuffer.patterns_by_id.get(pid, {})
	if not pdef.is_empty():
		selected_block_id = String(pdef.get("default_primary", selected_block_id))
		selected_accent_id = String(pdef.get("default_accent", selected_accent_id))
	tool_mode = ToolMode.CARVED_STAMP
	_refresh_stamp_ghost_mesh()
	tool_state_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if ui_open:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.0028
		_pitch = clampf(_pitch - mm.relative.y * 0.0028, -1.45, 1.45)
		rotation.y = _yaw
		_head.rotation.x = _pitch
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_primary_action()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_handle_secondary_action()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle_quick_selection(1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle_quick_selection(-1)
		return

	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match k.keycode:
			KEY_1:
				tool_mode = ToolMode.FULL_BLOCK
				tool_state_changed.emit()
			KEY_2:
				tool_mode = ToolMode.CARVED_STAMP
				_refresh_stamp_ghost_mesh()
				tool_state_changed.emit()
			KEY_3:
				tool_mode = ToolMode.MICRO_CHISEL
				tool_state_changed.emit()
			KEY_R:
				if k.shift_pressed:
					stamp_rot_idx = (stamp_rot_idx + 1) % 24
				else:
					# Quick 90-degree yaw rotation cycle
					var yaw_cycle := [0, 4, 8, 12]
					var idx := yaw_cycle.find(stamp_rot_idx)
					stamp_rot_idx = yaw_cycle[(idx + 1) % 4] if idx >= 0 else 0
				_refresh_stamp_ghost_mesh()
				tool_state_changed.emit()
			KEY_M:
				stamp_mirrored = not stamp_mirrored
				_refresh_stamp_ghost_mesh()
				tool_state_changed.emit()
			KEY_X:
				chisel_mirror_x = not chisel_mirror_x
				status_message.emit("Live 1/8 Chisel Mirror Symmetry: %s" % ("ON" if chisel_mirror_x else "OFF"))
				tool_state_changed.emit()
			KEY_G:
				_capture_aimed_chiseled_block()
			KEY_V:
				third_person = not third_person
				_avatar.visible = third_person
				_camera.position = Vector3(0.45, 0.35, 3.2) if third_person else Vector3.ZERO
				status_message.emit("Camera: %s" % ("3rd-Person (Custom Character)" if third_person else "1st-Person"))
			KEY_F:
				jetpack_mode = not jetpack_mode
				velocity.y = 0.0
				status_message.emit("Jetpack Hover: %s (Space=Up, Ctrl=Down)" % ("ON" if jetpack_mode else "OFF"))
			KEY_T:
				if world != null:
					world.time_of_day = fposmod(world.time_of_day + 0.125, 1.0)
					status_message.emit("Advanced local planetary time")


func _cycle_quick_selection(delta_dir: int) -> void:
	if tool_mode == ToolMode.CARVED_STAMP and PatternBuffer.patterns.size() > 0:
		var cur_i := 0
		for i in range(PatternBuffer.patterns.size()):
			if PatternBuffer.patterns[i]["id"] == selected_pattern_id:
				cur_i = i
				break
		var nxt := posmod(cur_i + delta_dir, PatternBuffer.patterns.size())
		select_pattern(String(PatternBuffer.patterns[nxt]["id"]))
	else:
		_quick_idx = posmod(_quick_idx + delta_dir, _quick_blocks.size())
		select_block(_quick_blocks[_quick_idx], false)


func _physics_process(delta: float) -> void:
	if ui_open:
		velocity.x = lerpf(velocity.x, 0.0, delta * 10.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 10.0)
		if not jetpack_mode and not is_on_floor():
			velocity.y -= 18.0 * delta
		move_and_slide()
		return

	var input_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S): input_vec.y += 1.0
	if Input.is_key_pressed(KEY_A): input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D): input_vec.x += 1.0
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()

	var move_dir := (global_basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var spd := FLY_SPEED if jetpack_mode else (SPRINT_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED)
	velocity.x = lerpf(velocity.x, move_dir.x * spd, clampf(delta * 12.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, move_dir.z * spd, clampf(delta * 12.0, 0.0, 1.0))

	var grav := 18.0 * (world.get_gravity_g() if world != null else 1.0)
	if jetpack_mode:
		var vy := 0.0
		if Input.is_key_pressed(KEY_SPACE): vy += 7.5
		if Input.is_key_pressed(KEY_CTRL): vy -= 7.5
		velocity.y = lerpf(velocity.y, vy, clampf(delta * 10.0, 0.0, 1.0))
	else:
		if not is_on_floor():
			velocity.y -= grav * delta
		elif Input.is_key_pressed(KEY_SPACE):
			velocity.y = JUMP_VEL * sqrt(maxf(0.5, world.get_gravity_g() if world != null else 1.0))

	move_and_slide()

	if position.y < -6.0 and world != null:
		position = world.get_spawn_position()
		velocity = Vector3.ZERO

	if world != null:
		world.update_player_position(position)

	_update_aim_preview()


func _raycast_voxel() -> Dictionary:
	var from := _camera.global_position
	var dir := -_camera.global_basis.z
	var to := from + dir * REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _world_to_voxel(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x), floori(p.y), floori(p.z))


func _world_to_subvoxel(p: Vector3, wpos: Vector3i) -> Vector3i:
	var rel := p - Vector3(wpos)
	return Vector3i(
		clampi(floori(rel.x * 8.0), 0, 7),
		clampi(floori(rel.y * 8.0), 0, 7),
		clampi(floori(rel.z * 8.0), 0, 7)
	)


func _update_aim_preview() -> void:
	_highlight_macro.visible = false
	_highlight_micro.visible = false
	_highlight_micro_mirror.visible = false
	_stamp_ghost.visible = false

	if ui_open or world == null:
		return
	var hit := _raycast_voxel()
	if hit.is_empty():
		return

	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]
	var hit_vox := _world_to_voxel(hp - hn * 0.02)
	var place_vox := _world_to_voxel(hp + hn * 0.02)

	if tool_mode == ToolMode.FULL_BLOCK:
		_highlight_macro.visible = true
		_highlight_macro.global_position = Vector3(hit_vox) + Vector3(0.5, 0.5, 0.5)
	elif tool_mode == ToolMode.CARVED_STAMP:
		_stamp_ghost.visible = true
		_stamp_ghost.global_position = Vector3(place_vox) + Vector3(0.5, 0.5, 0.5)
	elif tool_mode == ToolMode.MICRO_CHISEL:
		var sub := _world_to_subvoxel(hp - hn * 0.015, hit_vox)
		_highlight_micro.visible = true
		_highlight_micro.global_position = Vector3(hit_vox) + (Vector3(sub) + Vector3(0.5, 0.5, 0.5)) * (1.0 / 8.0)
		if chisel_mirror_x:
			var msub := Vector3i(7 - sub.x, sub.y, sub.z)
			_highlight_micro_mirror.visible = true
			_highlight_micro_mirror.global_position = Vector3(hit_vox) + (Vector3(msub) + Vector3(0.5, 0.5, 0.5)) * (1.0 / 8.0)


func _handle_primary_action() -> void:
	if world == null:
		return
	var hit := _raycast_voxel()
	if hit.is_empty():
		return
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]
	var hit_vox := _world_to_voxel(hp - hn * 0.02)

	if tool_mode == ToolMode.MICRO_CHISEL:
		var sub := _world_to_subvoxel(hp - hn * 0.015, hit_vox)
		world.chisel_micro_voxel(hit_vox, sub, 0, chisel_mirror_x, selected_block_id)
	else:
		world.set_macro_block(hit_vox, "")


func _handle_secondary_action() -> void:
	if world == null:
		return
	var hit := _raycast_voxel()
	if hit.is_empty():
		return
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]

	if tool_mode == ToolMode.MICRO_CHISEL:
		var add_p := hp + hn * 0.015
		var vox := _world_to_voxel(add_p)
		var sub := _world_to_subvoxel(add_p, vox)
		world.chisel_micro_voxel(vox, sub, 1, chisel_mirror_x, selected_block_id)
		return

	var place_vox := _world_to_voxel(hp + hn * 0.02)
	# Don't place a solid block directly inside the player's body
	var p_min := position + Vector3(-0.32, 0.05, -0.32)
	var p_max := position + Vector3(0.32, 1.70, 0.32)
	var b_min := Vector3(place_vox)
	var b_max := b_min + Vector3.ONE
	if p_min.x < b_max.x and p_max.x > b_min.x and p_min.y < b_max.y and p_max.y > b_min.y and p_min.z < b_max.z and p_max.z > b_min.z:
		return

	if tool_mode == ToolMode.FULL_BLOCK:
		world.set_macro_block(place_vox, selected_block_id)
	elif tool_mode == ToolMode.CARVED_STAMP:
		world.set_carved_pattern(place_vox, selected_pattern_id, selected_block_id, selected_accent_id, get_effective_orientation())


func _capture_aimed_chiseled_block() -> void:
	if world == null:
		return
	var hit := _raycast_voxel()
	if hit.is_empty():
		status_message.emit("Aim at a chiseled/carved 1/8 block to capture it!")
		return
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]
	var hit_vox := _world_to_voxel(hp - hn * 0.02)
	var saved := world.capture_micro_pattern(hit_vox)
	if saved.is_empty():
		status_message.emit("Target block is not chiseled yet — carve it in Mode 3 first!")
	else:
		select_pattern(String(saved["id"]))
