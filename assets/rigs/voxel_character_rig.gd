class_name VoxelCharacterRig
extends Node3D
## Modular Sculpted Star Trek Character & NPC Rig with 256x256 PBR Skin & Uniform Textures,
## smooth rounded organic anatomy (shoulders, tapered limbs, sculpted heads, contoured torsos),
## and full articulated Walk, Sprint, Jump, Swim, Jetpack Hover, Breathing & Tool-Use animations.

static var _unit_sphere: SphereMesh = null
static var _unit_cyl: CylinderMesh = null

var current_config: Dictionary = {}
var _body_root: Node3D
var _head_pivot: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _rear_leg: Node3D
var _torso_mesh: Node3D
var _torso_base_scale: Vector3 = Vector3.ONE
var _sculpt_organic: bool = true


static func _get_unit_sphere() -> SphereMesh:
	if _unit_sphere == null:
		_unit_sphere = SphereMesh.new()
		_unit_sphere.radius = 0.5
		_unit_sphere.height = 1.0
		_unit_sphere.radial_segments = 14
		_unit_sphere.rings = 8
	return _unit_sphere


static func _get_unit_cyl() -> CylinderMesh:
	if _unit_cyl == null:
		_unit_cyl = CylinderMesh.new()
		_unit_cyl.top_radius = 0.50
		_unit_cyl.bottom_radius = 0.44
		_unit_cyl.height = 1.0
		_unit_cyl.radial_segments = 14
	return _unit_cyl

var _time: float = 0.0
var _walk_phase: float = 0.0
var _move_ratio: float = 0.0
var _is_airborne: bool = false
var _is_hovering: bool = false
var _is_floating: bool = false
var _action_timer: float = 0.0
var _action_dur: float = 0.25
var _action_type: String = ""


func _ready() -> void:
	_body_root = Node3D.new()
	_body_root.name = "BodyRoot"
	add_child(_body_root)


func set_motion_state(speed_ratio: float, airborne: bool = false, hovering: bool = false) -> void:
	_move_ratio = clampf(speed_ratio, 0.0, 1.8)
	_is_airborne = airborne
	_is_hovering = hovering


func trigger_action_anim(action_name: String = "dig", duration: float = 0.24) -> void:
	_action_type = action_name
	_action_dur = maxf(0.12, duration)
	_action_timer = _action_dur


func _process(delta: float) -> void:
	_time += delta
	if _action_timer > 0.0:
		_action_timer = maxf(0.0, _action_timer - delta)
	if _body_root == null:
		return

	if _is_floating:
		_body_root.position.y = 0.32 + sin(_time * 2.2) * 0.10
		_body_root.rotation.y = sin(_time * 0.7) * 0.09
		return

	# Advance stride cycle proportional to ground speed
	var stride_rate := 8.5 + _move_ratio * 4.5
	if _move_ratio > 0.04 and not _is_airborne:
		_walk_phase += delta * stride_rate
	else:
		_walk_phase = lerp(_walk_phase, round(_walk_phase / PI) * PI, clampf(delta * 8.0, 0.0, 1.0))

	var swing_amp := minf(_move_ratio, 1.35) * 0.68
	var leg_swing := sin(_walk_phase) * swing_amp
	var arm_swing := sin(_walk_phase) * swing_amp * 0.85

	# Subtle body bounce, breathing & forward lean when running/hovering/swimming
	var bob := absf(sin(_walk_phase)) * 0.055 * minf(_move_ratio, 1.2) if not _is_airborne else sin(_time * 3.5) * 0.03
	var target_lean := 0.14 * minf(_move_ratio, 1.2) if _is_hovering else (0.08 * clampf(_move_ratio - 0.7, 0.0, 1.0))
	_body_root.position.y = lerpf(_body_root.position.y, bob, clampf(delta * 14.0, 0.0, 1.0))
	_body_root.rotation.x = lerpf(_body_root.rotation.x, target_lean, clampf(delta * 10.0, 0.0, 1.0))
	if _torso_mesh != null:
		var br := 1.0 + sin(_time * 2.1) * 0.022
		_torso_mesh.scale = Vector3(_torso_base_scale.x * br, _torso_base_scale.y, _torso_base_scale.z * br)

	# Articulated Leg Animation
	if _left_leg != null and _right_leg != null:
		if _is_airborne:
			var air_pose := -0.22 if _is_hovering else 0.34
			_left_leg.rotation.x = lerpf(_left_leg.rotation.x, air_pose, clampf(delta * 10.0, 0.0, 1.0))
			_right_leg.rotation.x = lerpf(_right_leg.rotation.x, -air_pose * 0.65, clampf(delta * 10.0, 0.0, 1.0))
		else:
			_left_leg.rotation.x = lerpf(_left_leg.rotation.x, leg_swing, clampf(delta * 16.0, 0.0, 1.0))
			_right_leg.rotation.x = lerpf(_right_leg.rotation.x, -leg_swing, clampf(delta * 16.0, 0.0, 1.0))
	if _rear_leg != null:
		var rear_sw := -cos(_walk_phase) * swing_amp * 0.65 if not _is_airborne else -0.25
		_rear_leg.rotation.x = lerpf(_rear_leg.rotation.x, rear_sw, clampf(delta * 14.0, 0.0, 1.0))

	# Articulated Arm Animation (with active dig / build / chisel tool swing on right arm!)
	if _left_arm != null and _right_arm != null:
		var idle_sway := sin(_time * 1.8) * 0.04
		var l_target := -arm_swing + idle_sway
		var r_target := arm_swing - idle_sway
		if _action_timer > 0.0:
			var p := 1.0 - (_action_timer / _action_dur)
			var punch := sin(p * PI)
			if _action_type == "dig" or _action_type == "chisel":
				r_target = 1.25 * punch + 0.35
			else:
				r_target = 0.85 * punch + 0.25
		_left_arm.rotation.x = lerpf(_left_arm.rotation.x, l_target, clampf(delta * 18.0, 0.0, 1.0))
		_right_arm.rotation.x = lerpf(_right_arm.rotation.x, r_target, clampf(delta * 22.0, 0.0, 1.0))

	if _head_pivot != null:
		var idle_look := sin(_time * 0.9) * 0.08 if _move_ratio < 0.1 else 0.0
		_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, idle_look, clampf(delta * 6.0, 0.0, 1.0))


func build_from_config(cfg: Dictionary) -> void:
	current_config = cfg.duplicate(true)
	if _body_root == null:
		_body_root = Node3D.new()
		add_child(_body_root)
	for child in _body_root.get_children():
		child.queue_free()
	_head_pivot = null
	_left_arm = null
	_right_arm = null
	_left_leg = null
	_right_leg = null
	_rear_leg = null
	_torso_mesh = null

	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var uniform_id := String(cfg.get("uniform_id", "starfleet_tng_cmd"))
	var udef: Dictionary = catalog.uniforms_by_id.get(uniform_id, {}) if catalog != null else {}

	var skin_col := Color(String(cfg.get("skin_color", "#e6bc98")))
	var hair_col := Color(String(cfg.get("hair_color", "#241c18")))
	var eye_col := Color(String(cfg.get("eye_color", "#3a5f8a")))
	var uni_pri := Color(String(cfg.get("uniform_primary", udef.get("primary", "#9f2431"))))
	var uni_sec := Color(String(cfg.get("uniform_secondary", udef.get("secondary", "#16191f"))))
	var uni_trim := Color(String(cfg.get("uniform_trim", udef.get("trim", "#e2b857"))))

	var height_s := clampf(float(cfg.get("height_scale", 1.0)), 0.68, 1.42)
	var build_s := clampf(float(cfg.get("build_scale", 1.0)), 0.78, 1.42)
	var layout := String(cfg.get("body_layout", "biped"))
	var pattern := String(cfg.get("skin_pattern", "none"))
	_is_floating = (layout == "floating")
	_sculpt_organic = (layout != "crystalline")

	var mat_skin := _make_skin_mat(catalog, pattern, skin_col)
	var mat_hair := _make_bio_or_flat(catalog, "cre_fur_shaggy", hair_col, 0.0, Color.BLACK, 0.0, 2.4)
	var mat_eye := _make_flat(eye_col, 0.10, 0.0, eye_col, 0.55)

	var uni_tex := _pick_uniform_texture(uniform_id)
	var uni_metal := 0.55 if (uniform_id.contains("armor") or uniform_id.contains("borg") or uniform_id.contains("breen")) else 0.05
	var mat_pri := _make_bio_or_flat(catalog, uni_tex, uni_pri, uni_metal, Color.BLACK, 0.0, 2.2)
	var mat_sec := _make_bio_or_flat(catalog, uni_tex, uni_sec, minf(0.75, uni_metal + 0.15), Color.BLACK, 0.0, 2.4)
	var trim_glow := 1.8 if uniform_id == "borg_exoplating" else 0.0
	var mat_trim := _make_flat(uni_trim, 0.25, 0.78, uni_trim if trim_glow > 0.0 else Color.BLACK, trim_glow)
	var mat_boot := _make_flat(Color("#15171c"), 0.38, 0.28)

	if layout == "amorphous":
		_build_amorphous_body(mat_skin, mat_eye, height_s, build_s, String(cfg.get("head_shape", "dome_mineral")))
		return
	elif layout == "floating":
		_build_floating_body(mat_skin, mat_trim, mat_eye, height_s, build_s, String(cfg.get("head_shape", "containment_cube")))
		return

	var leg_h := 0.78 * height_s
	var torso_h := 0.64 * height_s
	var torso_w := 0.48 * build_s
	var torso_d := 0.28 * build_s

	# Articulated Hip Pivots for Biped and Triped!
	if layout == "triped":
		_add_box(_body_root, Vector3(torso_w * 0.96, 0.24, torso_d * 1.38), Vector3(0, leg_h + 0.02, -0.04), mat_skin)
		_add_box(_body_root, Vector3(0.24 * build_s, 0.24, 0.30 * build_s), Vector3(0, leg_h + 0.04, -0.14), mat_skin)
		for sx: float in [-1.0, 1.0]:
			var lp := Node3D.new()
			lp.position = Vector3(sx * 0.17 * build_s, leg_h, 0.08)
			_body_root.add_child(lp)
			_add_box(lp, Vector3(0.15 * build_s, leg_h * 0.56, 0.16 * build_s), Vector3(0, -leg_h * 0.28, 0), mat_skin, Vector3(0.12, 0, 0))
			_add_box(lp, Vector3(0.13 * build_s, leg_h * 0.52, 0.14 * build_s), Vector3(sx * 0.015, -leg_h * 0.72, 0.04), mat_skin, Vector3(-0.08, 0, 0))
			_add_box(lp, Vector3(0.17 * build_s, 0.10, 0.22 * build_s), Vector3(sx * 0.02, -leg_h + 0.05, 0.07), mat_sec)
			if sx < 0.0:
				_left_leg = lp
			else:
				_right_leg = lp
		_rear_leg = Node3D.new()
		_rear_leg.position = Vector3(0.0, leg_h, -0.17)
		_body_root.add_child(_rear_leg)
		_add_box(_rear_leg, Vector3(0.17 * build_s, leg_h * 0.56, 0.18 * build_s), Vector3(0, -leg_h * 0.28, 0), mat_skin, Vector3(-0.22, 0, 0))
		_add_box(_rear_leg, Vector3(0.14 * build_s, leg_h * 0.52, 0.15 * build_s), Vector3(0, -leg_h * 0.72, -0.06), mat_skin, Vector3(0.10, 0, 0))
		_add_box(_rear_leg, Vector3(0.19 * build_s, 0.10, 0.24 * build_s), Vector3(0, -leg_h + 0.05, -0.09), mat_sec)
	else:
		for sx: float in [-1.0, 1.0]:
			var lp := Node3D.new()
			lp.position = Vector3(sx * 0.13 * build_s, leg_h, 0.0)
			_body_root.add_child(lp)
			_add_cyl(lp, Vector3(0.19 * build_s, leg_h * 0.78, 0.21 * build_s), Vector3(0, -leg_h * 0.39, 0.0), mat_sec)
			_add_sphere(lp, Vector3(0.20 * build_s, leg_h * 0.28, 0.26 * build_s), Vector3(0, -leg_h * 0.86, 0.025), mat_boot)
			if sx < 0.0:
				_left_leg = lp
			else:
				_right_leg = lp

	# Contoured Sculpted Torso & Bespoke Uniform Sculpting
	var torso_y := leg_h + torso_h * 0.5
	var collar_type := String(udef.get("collar", "mandarin_pip"))
	var main_torso_mat := mat_skin if uniform_id == "organic_bio" else mat_pri
	_torso_mesh = _add_cyl(_body_root, Vector3(torso_w * 1.04, torso_h, torso_d * 1.08), Vector3(0, torso_y, 0), main_torso_mat)
	_torso_base_scale = _torso_mesh.scale
	# Smooth rounded hip pelvis & shoulder cap bridging arms & legs seamlessly!
	_add_sphere(_body_root, Vector3(torso_w * 0.96, 0.22, torso_d * 1.04), Vector3(0, leg_h + 0.05, 0), mat_sec)
	_add_sphere(_body_root, Vector3(torso_w * 1.06, 0.20, torso_d * 1.08), Vector3(0, leg_h + torso_h - 0.05, 0), main_torso_mat)

	match collar_type:
		"high_drape", "ceremonial":
			_add_box(_body_root, Vector3(torso_w * 1.12, leg_h * 0.68, torso_d * 1.24), Vector3(0, leg_h * 0.66, 0), mat_pri)
			_add_box(_body_root, Vector3(torso_w * 0.48, torso_h * 1.02, torso_d * 1.12), Vector3(0, torso_y, 0.02), mat_sec)
			_add_box(_body_root, Vector3(torso_w * 0.58, 0.12, torso_d * 1.05), Vector3(0, leg_h + torso_h + 0.02, -0.02), mat_trim)
		"turtleneck_white":
			_add_box(_body_root, Vector3(torso_w * 0.46, 0.11, torso_d * 0.85), Vector3(0, leg_h + torso_h + 0.02, 0), mat_trim)
			_add_box(_body_root, Vector3(torso_w * 0.44, torso_h * 0.72, 0.04), Vector3(-torso_w * 0.18, torso_y + 0.04, torso_d * 0.50), mat_pri)
			_add_box(_body_root, Vector3(0.05, torso_h * 0.76, 0.045), Vector3(0.02, torso_y + 0.04, torso_d * 0.51), mat_trim, Vector3(0, 0, -0.18))
			_add_box(_body_root, Vector3(0.14, 0.06, torso_d * 1.06), Vector3(-torso_w * 0.34, leg_h + torso_h - 0.02, 0), mat_trim)
		"vneck_black":
			_add_box(_body_root, Vector3(torso_w * 0.46, 0.09, torso_d * 0.90), Vector3(0, leg_h + torso_h + 0.01, 0.01), mat_sec)
			_add_box(_body_root, Vector3(0.11, 0.14, 0.04), Vector3(0, leg_h + torso_h - 0.06, torso_d * 0.50), mat_sec, Vector3(0, 0, 0.78))
		"mandarin_pip":
			_add_box(_body_root, Vector3(torso_w * 1.04, torso_h * 0.24, torso_d * 1.05), Vector3(0, leg_h + torso_h - torso_h * 0.12, 0), mat_sec)
			_add_box(_body_root, Vector3(torso_w * 0.40, 0.09, torso_d * 0.78), Vector3(0, leg_h + torso_h + 0.03, 0), mat_sec)
			for p_i in range(3):
				_add_box(_body_root, Vector3(0.025, 0.025, 0.025), Vector3(0.05 + p_i * 0.032, leg_h + torso_h + 0.03, torso_d * 0.40), mat_trim)
		"shoulder_yoke", "quilted_grey":
			_add_box(_body_root, Vector3(torso_w * 1.06, torso_h * 0.32, torso_d * 1.08), Vector3(0, torso_y + torso_h * 0.33, 0), mat_sec)
			_add_box(_body_root, Vector3(torso_w * 0.44, 0.10, torso_d * 0.82), Vector3(0, leg_h + torso_h + 0.02, 0), mat_trim)
		"broad_shoulders":
			_add_box(_body_root, Vector3(torso_w * 1.48, torso_h * 0.26, torso_d * 1.18), Vector3(0, torso_y + torso_h * 0.36, 0), mat_pri)
			_add_box(_body_root, Vector3(torso_w * 1.04, 0.12, torso_d * 1.08), Vector3(0, torso_y - 0.04, 0), mat_sec)
		"ribbed_plate":
			for r_i in range(4):
				var rw: float = torso_w * (1.06 + r_i * 0.06)
				_add_box(_body_root, Vector3(rw, 0.08, torso_d * 1.12), Vector3(0, leg_h + 0.14 + r_i * 0.13, 0.01), mat_sec if r_i % 2 == 0 else mat_pri)
			_add_box(_body_root, Vector3(0.12, 0.18, 0.06), Vector3(0, torso_y + 0.10, torso_d * 0.58), mat_trim)
		"layered_vest":
			_add_box(_body_root, Vector3(torso_w * 1.08, torso_h * 0.92, torso_d * 1.08), Vector3(0, torso_y, -0.01), mat_sec)
			_add_box(_body_root, Vector3(torso_w * 0.38, torso_h * 0.88, 0.05), Vector3(0, torso_y, torso_d * 0.52), mat_trim)
			for sx: float in [-1.0, 1.0]:
				_add_box(_body_root, Vector3(0.14, torso_h * 0.52, 0.06), Vector3(sx * torso_w * 0.34, torso_y + 0.12, torso_d * 0.54), mat_pri, Vector3(0, 0, sx * -0.22))
		"sash_metal", "bajoran_sash":
			_add_box(_body_root, Vector3(torso_w * 1.12, 0.12, torso_d * 1.12), Vector3(0, torso_y, 0), mat_trim, Vector3(0, 0, -0.52))
			for sx: float in [-1.0, 1.0]:
				_add_box(_body_root, Vector3(0.18, 0.10, torso_d * 1.18), Vector3(sx * torso_w * 0.48, leg_h + torso_h - 0.03, 0), mat_sec)
		"cyber_tubing":
			_add_box(_body_root, Vector3(torso_w * 1.10, torso_h * 0.68, torso_d * 1.16), Vector3(0, torso_y + 0.04, 0), mat_sec)
			_add_box(_body_root, Vector3(0.10, 0.10, 0.07), Vector3(torso_w * 0.22, torso_y + 0.12, torso_d * 0.58), mat_trim)
			_add_box(_body_root, Vector3(0.06, torso_h * 0.85, 0.06), Vector3(-torso_w * 0.36, torso_y + 0.06, torso_d * 0.54), mat_sec)
		"heavy_pauldron", "ketracel_tube":
			for sx: float in [-1.0, 1.0]:
				_add_box(_body_root, Vector3(0.24 * build_s, 0.22, torso_d * 1.28), Vector3(sx * (torso_w * 0.52), torso_y + torso_h * 0.36, 0), mat_sec)
				_add_box(_body_root, Vector3(0.26 * build_s, 0.05, torso_d * 1.32), Vector3(sx * (torso_w * 0.52), torso_y + torso_h * 0.47, 0), mat_trim)
			if collar_type == "ketracel_tube":
				_add_box(_body_root, Vector3(0.05, 0.24, 0.05), Vector3(torso_w * 0.24, torso_y + 0.28, torso_d * 0.54), mat_trim, Vector3(0, 0, 0.35))
		"high_collar":
			_add_box(_body_root, Vector3(torso_w * 0.58, 0.16, torso_d * 0.96), Vector3(0, leg_h + torso_h + 0.04, -0.02), mat_sec)
			_add_box(_body_root, Vector3(torso_w * 0.36, torso_h * 0.86, 0.04), Vector3(0, torso_y, torso_d * 0.50), mat_trim)

	if uniform_id != "organic_bio" and collar_type not in ["high_drape", "ceremonial"]:
		_add_box(_body_root, Vector3(torso_w * 1.06, 0.07, torso_d * 1.08), Vector3(0, leg_h + 0.04, 0), mat_sec)
		_add_box(_body_root, Vector3(0.10, 0.065, 0.05), Vector3(0, leg_h + 0.04, torso_d * 0.54), mat_trim)

	if layout == "crystalline":
		for sx: float in [-1.0, 1.0]:
			_add_box(_body_root, Vector3(0.14, 0.30, 0.14), Vector3(sx * (torso_w * 0.54), torso_y + torso_h * 0.46, 0), mat_skin, Vector3(0, 0, sx * -0.48))
			_add_box(_body_root, Vector3(0.10, 0.22, 0.10), Vector3(sx * (torso_w * 0.36), torso_y + torso_h * 0.54, -0.08), mat_skin, Vector3(-0.3, 0, sx * -0.25))

	# Sculpted Arms with Rounded Shoulder Caps, Tapered Sleeves & Rounded Hands!
	var arm_h := 0.62 * height_s
	var arm_w := 0.155 * build_s
	var arm_mat := mat_skin if uniform_id == "organic_bio" else mat_pri
	for sx: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(sx * (torso_w * 0.50 + arm_w * 0.42), leg_h + torso_h - 0.08, 0)
		_body_root.add_child(pivot)
		_add_sphere(pivot, Vector3(arm_w * 1.18, arm_w * 1.18, arm_w * 1.18), Vector3(0, -0.02, 0), arm_mat)
		_add_cyl(pivot, Vector3(arm_w, arm_h * 0.76, arm_w), Vector3(0, -arm_h * 0.39, 0), arm_mat)
		if collar_type == "vneck_black":
			_add_cyl(pivot, Vector3(arm_w * 1.08, 0.045, arm_w * 1.08), Vector3(0, -arm_h * 0.68, 0), mat_trim)
		_add_sphere(pivot, Vector3(arm_w * 0.94, arm_h * 0.24, arm_w * 0.94), Vector3(0, -arm_h * 0.86, 0), mat_skin)
		if sx < 0.0:
			_left_arm = pivot
		else:
			_right_arm = pivot

	# Smooth Cylindrical Neck & Head Pivot
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0, leg_h + torso_h + 0.06, 0)
	_body_root.add_child(_head_pivot)
	if pattern == "neck_ridges":
		var mat_neck := _make_bio_or_flat(catalog, "skin_neck_ridges", skin_col.darkened(0.05), 0.0, Color.BLACK, 0.0, 2.8)
		_add_cyl(_head_pivot, Vector3(0.18 * build_s, 0.14, 0.18 * build_s), Vector3(0, 0.02, 0), mat_neck)
		for sx: float in [-1.0, 1.0]:
			_add_sphere(_head_pivot, Vector3(0.075, 0.16, 0.12), Vector3(sx * 0.115 * build_s, 0.03, -0.02), mat_neck, Vector3(0, 0, sx * 0.18))
			_add_sphere(_body_root, Vector3(0.12 * build_s, 0.085, 0.16), Vector3(sx * 0.16 * build_s, leg_h + torso_h + 0.01, 0.03), mat_neck, Vector3(0, 0, sx * -0.26))
	else:
		_add_cyl(_head_pivot, Vector3(0.165 * build_s, 0.12, 0.165 * build_s), Vector3(0, 0.02, 0), mat_skin)

	_build_head(cfg, catalog, mat_skin, mat_hair, mat_eye, mat_trim, mat_sec)
	_build_accessories(cfg, torso_w, torso_h, torso_d, leg_h, torso_y, mat_trim, mat_sec)


func _build_head(cfg: Dictionary, _catalog: Node, mat_skin: StandardMaterial3D, mat_hair: StandardMaterial3D, mat_eye: StandardMaterial3D, mat_trim: StandardMaterial3D, mat_sec: StandardMaterial3D) -> void:
	var head_shape := String(cfg.get("head_shape", "standard"))
	var ear_style := String(cfg.get("ear_style", "human"))
	var forehead := String(cfg.get("forehead_feature", "none"))
	var nose := String(cfg.get("nose_feature", "human"))
	var antennae := String(cfg.get("antennae_style", "none"))
	var pattern := String(cfg.get("skin_pattern", "none"))
	var hair_style := String(cfg.get("hair_style", "short_neat"))
	var ridge_mat := _make_flat(mat_skin.albedo_color.darkened(0.20), 0.72, 0.0)
	var bone_mat := _make_flat(Color("#e8dfc8"), 0.50, 0.05)

	var hw := 0.34
	var hh := 0.36
	var hd := 0.34
	var hy := 0.23

	match head_shape:
		"helmet_breen":
			_add_box(_head_pivot, Vector3(0.38, 0.38, 0.44), Vector3(0, hy, 0.02), mat_sec)
			_add_box(_head_pivot, Vector3(0.30, 0.07, 0.06), Vector3(0, hy + 0.04, 0.24), mat_eye)
			_add_box(_head_pivot, Vector3(0.16, 0.16, 0.22), Vector3(0, hy - 0.08, 0.24), mat_trim)
			_add_box(_head_pivot, Vector3(0.10, 0.12, 0.32), Vector3(0, hy + 0.20, 0.0), mat_trim)
			return
		"containment_cube":
			_add_box(_head_pivot, Vector3(0.38, 0.38, 0.38), Vector3(0, hy + 0.02, 0), mat_sec)
			_add_box(_head_pivot, Vector3(0.26, 0.26, 0.40), Vector3(0, hy + 0.02, 0), mat_eye)
			return
		"broad", "broad_heavy":
			hw = 0.42; hh = 0.36; hd = 0.37
			_add_box(_head_pivot, Vector3(hw, hh, hd), Vector3(0, hy, 0), mat_skin)
			_add_box(_head_pivot, Vector3(hw * 1.08, 0.14, hd * 0.92), Vector3(0, hy - 0.10, 0.02), mat_skin)
		"bulbous_cranium":
			hw = 0.34; hh = 0.38; hd = 0.36
			_add_box(_head_pivot, Vector3(hw, hh * 0.72, hd), Vector3(0, hy - 0.04, 0), mat_skin)
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.24, 0.26, 0.44), Vector3(sx * 0.10, hy + 0.16, -0.02), mat_skin)
		"lobed_wide":
			hw = 0.44; hh = 0.36; hd = 0.36
			_add_box(_head_pivot, Vector3(hw, hh * 0.78, hd), Vector3(0, hy - 0.02, 0), mat_skin)
			_add_box(_head_pivot, Vector3(hw * 1.12, 0.18, hd * 1.10), Vector3(0, hy + 0.14, -0.03), mat_skin)
			_add_box(_head_pivot, Vector3(0.24, 0.12, 0.32), Vector3(0, hy + 0.24, -0.06), mat_skin)
		"reptilian":
			hw = 0.32; hh = 0.34; hd = 0.44
			_add_box(_head_pivot, Vector3(hw, hh, hd), Vector3(0, hy, 0.03), mat_skin)
			_add_box(_head_pivot, Vector3(hw * 0.78, 0.14, 0.22), Vector3(0, hy - 0.05, 0.26), mat_skin)
			_add_box(_head_pivot, Vector3(hw * 1.08, 0.08, 0.20), Vector3(0, hy + 0.12, 0.06), ridge_mat)
		"feline":
			hw = 0.33; hh = 0.34; hd = 0.35
			_add_box(_head_pivot, Vector3(hw, hh, hd), Vector3(0, hy, 0), mat_skin)
			_add_box(_head_pivot, Vector3(0.18, 0.12, 0.14), Vector3(0, hy - 0.05, 0.20), mat_skin)
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.09, 0.12, 0.16), Vector3(sx * 0.19, hy - 0.06, 0.04), mat_hair)
		"crystalline":
			hw = 0.34; hh = 0.42; hd = 0.34
			_add_box(_head_pivot, Vector3(0.32, 0.32, 0.32), Vector3(0, hy + 0.02, 0), mat_skin, Vector3(0.45, 0.78, 0.25))
			_add_box(_head_pivot, Vector3(0.22, 0.44, 0.22), Vector3(0, hy + 0.06, 0), mat_skin, Vector3(0, 0.78, 0))
		"tri_ridged_alien":
			hw = 0.30; hh = 0.44; hd = 0.40
			_add_box(_head_pivot, Vector3(hw, hh, hd), Vector3(0, hy + 0.04, 0.02), mat_skin)
			_add_box(_head_pivot, Vector3(0.10, 0.16, 0.48), Vector3(0, hy + 0.24, -0.04), ridge_mat)
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.08, 0.24, 0.14), Vector3(sx * 0.18, hy + 0.06, 0.06), ridge_mat)
		"saurian_crest":
			hw = 0.31; hh = 0.35; hd = 0.44
			_add_box(_head_pivot, Vector3(hw, hh, hd), Vector3(0, hy, 0.02), mat_skin)
			_add_box(_head_pivot, Vector3(0.12, 0.16, 0.44), Vector3(0, hy + 0.20, -0.10), ridge_mat, Vector3(-0.35, 0, 0))
			_add_box(_head_pivot, Vector3(0.20, 0.13, 0.20), Vector3(0, hy - 0.06, 0.25), mat_skin)
		"angular":
			hw = 0.30; hh = 0.40; hd = 0.35
			_add_box(_head_pivot, Vector3(hw, hh, hd), Vector3(0, hy + 0.02, 0), mat_skin)
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.08, 0.10, 0.14), Vector3(sx * 0.15, hy - 0.02, 0.10), ridge_mat)
		_:
			_add_box(_head_pivot, Vector3(hw, hh * 0.82, hd), Vector3(0, hy + 0.03, 0), mat_skin)
			_add_box(_head_pivot, Vector3(hw * 0.82, hh * 0.28, hd * 0.88), Vector3(0, hy - 0.12, 0.02), mat_skin)

	for sx: float in [-1.0, 1.0]:
		_add_box(_head_pivot, Vector3(0.068, 0.046, 0.03), Vector3(sx * 0.086, hy + 0.03, hd * 0.5 + 0.008), mat_eye)
	if head_shape == "tri_ridged_alien":
		_add_box(_head_pivot, Vector3(0.06, 0.04, 0.03), Vector3(0, hy + 0.12, hd * 0.5 + 0.015), mat_eye)

	match nose:
		"bajoran_ridges":
			for i in range(4):
				_add_box(_head_pivot, Vector3(0.085, 0.016, 0.045), Vector3(0, hy - 0.03 + i * 0.024, hd * 0.5 + 0.016), ridge_mat)
		"snout_tellarite":
			_add_box(_head_pivot, Vector3(0.15, 0.10, 0.10), Vector3(0, hy - 0.03, hd * 0.5 + 0.045), mat_skin)
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.028, 0.032, 0.02), Vector3(sx * 0.035, hy - 0.03, hd * 0.5 + 0.095), ridge_mat)
				_add_box(_head_pivot, Vector3(0.03, 0.06, 0.04), Vector3(sx * 0.08, hy - 0.09, hd * 0.5 + 0.05), bone_mat)
		"reptilian_snout":
			_add_box(_head_pivot, Vector3(0.16, 0.10, 0.16), Vector3(0, hy - 0.04, hd * 0.5 + 0.07), mat_skin)
			_add_box(_head_pivot, Vector3(0.14, 0.03, 0.14), Vector3(0, hy + 0.015, hd * 0.5 + 0.06), ridge_mat)
		"feline":
			_add_box(_head_pivot, Vector3(0.10, 0.06, 0.07), Vector3(0, hy - 0.03, hd * 0.5 + 0.035), mat_skin)
			_add_box(_head_pivot, Vector3(0.045, 0.032, 0.025), Vector3(0, hy - 0.015, hd * 0.5 + 0.07), _make_flat(Color("#c97373"), 0.5, 0.0))
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.14, 0.01, 0.01), Vector3(sx * 0.11, hy - 0.04, hd * 0.5 + 0.05), bone_mat)
		"tusked_jaw":
			_add_box(_head_pivot, Vector3(0.18, 0.08, 0.08), Vector3(0, hy - 0.10, hd * 0.5 + 0.03), ridge_mat)
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.034, 0.10, 0.045), Vector3(sx * 0.09, hy - 0.10, hd * 0.5 + 0.055), bone_mat, Vector3(0.25, 0, sx * -0.18))
		"ridged_broad":
			_add_box(_head_pivot, Vector3(0.12, 0.11, 0.055), Vector3(0, hy - 0.02, hd * 0.5 + 0.02), ridge_mat)
			_add_box(_head_pivot, Vector3(0.16, 0.03, 0.04), Vector3(0, hy - 0.06, hd * 0.5 + 0.018), mat_skin)
		"none":
			pass
		_:
			_add_box(_head_pivot, Vector3(0.045, 0.07, 0.04), Vector3(0, hy - 0.02, hd * 0.5 + 0.016), mat_skin)

	match forehead:
		"klingon_cranial_ridges":
			for i in range(4):
				var w: float = 0.25 - i * 0.038
				_add_box(_head_pivot, Vector3(w, 0.030, 0.065), Vector3(0, hy + 0.075 + i * 0.030, hd * 0.5 + 0.018), ridge_mat)
			_add_box(_head_pivot, Vector3(0.06, 0.10, 0.28), Vector3(0, hy + hh * 0.48, 0.0), ridge_mat)
		"cardassian_spoon":
			_add_box(_head_pivot, Vector3(0.06, 0.09, 0.045), Vector3(0, hy + 0.11, hd * 0.5 + 0.018), ridge_mat)
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.12, 0.034, 0.045), Vector3(sx * 0.10, hy + 0.075, hd * 0.5 + 0.014), ridge_mat, Vector3(0, 0, sx * 0.30))
		"v_ridge":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.14, 0.034, 0.045), Vector3(sx * 0.07, hy + 0.095, hd * 0.5 + 0.016), ridge_mat, Vector3(0, 0, sx * -0.40))
		"arched_brow":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.105, 0.024, 0.030), Vector3(sx * 0.088, hy + 0.075, hd * 0.5 + 0.016), mat_hair, Vector3(0, 0, sx * 0.36))
		"heavy_brow":
			_add_box(_head_pivot, Vector3(hw * 0.92, 0.065, 0.075), Vector3(0, hy + 0.085, hd * 0.5 + 0.025), ridge_mat)
		"vertical_seam":
			_add_box(_head_pivot, Vector3(0.026, 0.32, 0.038), Vector3(0, hy + 0.02, hd * 0.5 + 0.016), ridge_mat)
		"bone_horns":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.045, 0.13, 0.055), Vector3(sx * 0.09, hy + 0.16, hd * 0.45), bone_mat, Vector3(0.28, 0, sx * -0.22))
				_add_box(_head_pivot, Vector3(0.035, 0.09, 0.045), Vector3(sx * 0.13, hy + 0.11, hd * 0.46), bone_mat, Vector3(0.20, 0, sx * -0.45))
		"cyber_implants":
			_add_box(_head_pivot, Vector3(0.18, 0.10, 0.07), Vector3(0.08, hy + 0.11, hd * 0.5 + 0.02), mat_sec)
			_add_box(_head_pivot, Vector3(0.045, 0.045, 0.045), Vector3(0.13, hy + 0.11, hd * 0.5 + 0.04), _make_flat(Color("#22ff66"), 0.1, 0.2, Color("#22ff66"), 2.4))
			_add_box(_head_pivot, Vector3(0.05, 0.22, 0.24), Vector3(hw * 0.50, hy + 0.06, -0.02), mat_sec)
		"kazon_ridge":
			for i in range(3):
				_add_box(_head_pivot, Vector3(0.055, 0.10, 0.18), Vector3((i - 1) * 0.09, hy + 0.15, hd * 0.38), ridge_mat, Vector3(0.25, 0, 0))
		"hirogen_brow":
			_add_box(_head_pivot, Vector3(hw * 0.96, 0.09, 0.09), Vector3(0, hy + 0.10, hd * 0.5 + 0.03), ridge_mat)
			_add_box(_head_pivot, Vector3(0.12, 0.14, 0.08), Vector3(0, hy + 0.14, hd * 0.5 + 0.02), mat_sec)
		"spotted_crest":
			for i in range(5):
				var sx: float = (i - 2) * 0.055
				_add_box(_head_pivot, Vector3(0.032, 0.032, 0.032), Vector3(sx, hy + 0.12 - absf(sx) * 0.2, hd * 0.5 + 0.012), ridge_mat)
		"fin_crest":
			_add_box(_head_pivot, Vector3(0.055, 0.18, 0.36), Vector3(0, hy + hh * 0.55, -0.02), ridge_mat)
			_add_box(_head_pivot, Vector3(0.035, 0.14, 0.22), Vector3(0, hy + hh * 0.68, -0.06), mat_trim)
		"temporal_crest":
			_add_box(_head_pivot, Vector3(hw * 0.88, 0.04, 0.05), Vector3(0, hy + 0.12, hd * 0.5 + 0.015), mat_trim)
			_add_box(_head_pivot, Vector3(0.07, 0.07, 0.05), Vector3(0, hy + 0.12, hd * 0.5 + 0.028), _make_flat(Color("#60a5fa"), 0.15, 0.3, Color("#60a5fa"), 2.2))

	match ear_style:
		"pointed_tall":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.055, 0.17, 0.065), Vector3(sx * (hw * 0.5 + 0.03), hy + 0.05, -0.01), mat_skin, Vector3(0, 0, sx * -0.40))
		"pointed_short":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.045, 0.10, 0.055), Vector3(sx * (hw * 0.5 + 0.02), hy + 0.02, 0.0), mat_skin, Vector3(0, 0, sx * -0.28))
		"pointed_bat":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.11, 0.22, 0.045), Vector3(sx * (hw * 0.5 + 0.05), hy + 0.05, -0.04), mat_skin, Vector3(-0.20, sx * -0.35, sx * -0.52))
		"ferengi_lobes":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.15, 0.26, 0.06), Vector3(sx * (hw * 0.5 + 0.065), hy - 0.01, -0.02), mat_skin)
				_add_box(_head_pivot, Vector3(0.10, 0.16, 0.045), Vector3(sx * (hw * 0.5 + 0.075), hy - 0.01, 0.015), ridge_mat)
		"feline_top":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.09, 0.13, 0.07), Vector3(sx * 0.13, hy + hh * 0.5 + 0.05, 0.02), mat_skin, Vector3(0, 0, sx * -0.18))
				_add_box(_head_pivot, Vector3(0.05, 0.08, 0.03), Vector3(sx * 0.13, hy + hh * 0.5 + 0.05, 0.05), _make_flat(Color("#d99a9a"), 0.7, 0.0), Vector3(0, 0, sx * -0.18))
		"vorta_ridged":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.06, 0.16, 0.09), Vector3(sx * (hw * 0.5 + 0.025), hy - 0.01, -0.02), mat_skin)
				_add_box(_head_pivot, Vector3(0.04, 0.12, 0.04), Vector3(sx * (hw * 0.5 + 0.045), hy - 0.01, 0.01), ridge_mat)
		"ocampa_ridged":
			for sx: float in [-1.0, 1.0]:
				for tier in range(3):
					_add_box(_head_pivot, Vector3(0.05 + tier * 0.012, 0.045, 0.07), Vector3(sx * (hw * 0.5 + 0.025), hy - 0.04 + tier * 0.045, -0.01), mat_skin if tier != 1 else ridge_mat)
		"minimal":
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.025, 0.06, 0.04), Vector3(sx * (hw * 0.5 + 0.008), hy, 0.0), mat_skin)
		"none":
			pass
		_:
			for sx: float in [-1.0, 1.0]:
				_add_box(_head_pivot, Vector3(0.042, 0.095, 0.05), Vector3(sx * (hw * 0.5 + 0.015), hy, 0.0), mat_skin)

	if antennae == "andorian_dual":
		for sx: float in [-1.0, 1.0]:
			_add_box(_head_pivot, Vector3(0.038, 0.22, 0.038), Vector3(sx * 0.10, hy + hh * 0.5 + 0.10, 0.06), mat_skin, Vector3(0.32, 0, sx * -0.34))
			_add_box(_head_pivot, Vector3(0.062, 0.062, 0.062), Vector3(sx * 0.15, hy + hh * 0.5 + 0.20, 0.11), mat_skin)

	if pattern in ["trill_spots", "shoulder_spots"]:
		var spot_mat := _make_flat(mat_skin.albedo_color.darkened(0.42), 0.78, 0.0)
		for sx: float in [-1.0, 1.0]:
			for i in range(4):
				_add_box(_head_pivot, Vector3(0.028, 0.028, 0.028), Vector3(sx * (hw * 0.49), hy + 0.10 - i * 0.055, 0.09 - (i % 2) * 0.045), spot_mat)

	if hair_style != "bald" and head_shape not in ["reptilian", "crystalline", "tri_ridged_alien", "saurian_crest", "helmet_breen", "containment_cube"]:
		match hair_style:
			"vulcan_bowl":
				_add_box(_head_pivot, Vector3(hw * 1.08, 0.12, hd * 1.10), Vector3(0, hy + hh * 0.44, 0.01), mat_hair)
				_add_box(_head_pivot, Vector3(hw * 1.06, 0.06, 0.06), Vector3(0, hy + hh * 0.34, hd * 0.50), mat_hair)
				_add_box(_head_pivot, Vector3(hw * 1.06, 0.22, 0.09), Vector3(0, hy + 0.04, -hd * 0.46), mat_hair)
				for sx: float in [-1.0, 1.0]:
					_add_box(_head_pivot, Vector3(0.045, 0.15, 0.08), Vector3(sx * hw * 0.50, hy + 0.02, 0.06), mat_hair)
			"long_flowing":
				_add_box(_head_pivot, Vector3(hw * 1.10, 0.12, hd * 1.10), Vector3(0, hy + hh * 0.44, -0.01), mat_hair)
				_add_box(_head_pivot, Vector3(hw * 1.16, 0.48, 0.14), Vector3(0, hy - 0.12, -hd * 0.46), mat_hair)
				for sx: float in [-1.0, 1.0]:
					_add_box(_head_pivot, Vector3(0.08, 0.38, 0.16), Vector3(sx * hw * 0.54, hy - 0.06, -0.04), mat_hair)
			"kazon_crest":
				for f_i in range(4):
					_add_box(_head_pivot, Vector3(hw * (1.18 - f_i * 0.14), 0.14, 0.16), Vector3(0, hy + hh * 0.46 + f_i * 0.05, 0.04 - f_i * 0.12), mat_hair, Vector3(-0.28, 0, 0))
			"klingon_mane":
				_add_box(_head_pivot, Vector3(hw * 1.24, 0.16, hd * 0.85), Vector3(0, hy + hh * 0.42, -0.10), mat_hair)
				_add_box(_head_pivot, Vector3(hw * 1.32, 0.56, 0.18), Vector3(0, hy - 0.12, -hd * 0.48), mat_hair)
			"top_bun":
				_add_box(_head_pivot, Vector3(hw * 1.06, 0.10, hd * 1.06), Vector3(0, hy + hh * 0.44, -0.01), mat_hair)
				_add_box(_head_pivot, Vector3(0.16, 0.15, 0.16), Vector3(0, hy + hh * 0.58, -0.09), mat_hair)
			"pompadour_retro":
				_add_box(_head_pivot, Vector3(hw * 1.04, 0.11, hd * 1.05), Vector3(0, hy + hh * 0.43, -0.02), mat_hair)
				_add_box(_head_pivot, Vector3(hw * 0.82, 0.14, 0.22), Vector3(0, hy + hh * 0.54, 0.11), mat_hair, Vector3(0.18, 0, 0))
			_:
				_add_box(_head_pivot, Vector3(hw * 1.05, 0.10, hd * 1.04), Vector3(0, hy + hh * 0.44, -0.01), mat_hair)
				_add_box(_head_pivot, Vector3(hw * 1.04, 0.18, 0.08), Vector3(0, hy + 0.06, -hd * 0.45), mat_hair)


func _build_accessories(cfg: Dictionary, tw: float, th: float, td: float, leg_h: float, torso_y: float, _mat_trim: StandardMaterial3D, mat_sec: StandardMaterial3D) -> void:
	var accs: Array = cfg.get("accessories", [])
	for acc in accs:
		var a := String(acc)
		if a == "combage":
			_add_box(_body_root, Vector3(0.06, 0.07, 0.03), Vector3(tw * 0.22, torso_y + th * 0.22, td * 0.54), _make_flat(Color("#e5b84b"), 0.2, 0.9))
		elif a == "tricorder_strap":
			_add_box(_body_root, Vector3(0.11, 0.14, 0.06), Vector3(-tw * 0.48, leg_h + 0.06, td * 0.26), mat_sec)
			_add_box(_body_root, Vector3(0.065, 0.045, 0.025), Vector3(-tw * 0.48, leg_h + 0.08, td * 0.30), _make_flat(Color("#38bdf8"), 0.15, 0.2, Color("#38bdf8"), 2.2))
		elif a == "borg_ocular" and _head_pivot != null:
			_add_box(_head_pivot, Vector3(0.10, 0.09, 0.07), Vector3(-0.086, 0.26, 0.19), mat_sec)
			_add_box(_head_pivot, Vector3(0.045, 0.045, 0.045), Vector3(-0.086, 0.26, 0.22), _make_flat(Color("#22ff66"), 0.1, 0.2, Color("#22ff66"), 2.8))
		elif a == "visor_geordi" and _head_pivot != null:
			_add_box(_head_pivot, Vector3(0.38, 0.07, 0.11), Vector3(0, 0.26, 0.16), _make_flat(Color("#d4a64a"), 0.22, 0.90))
		elif a == "wide_hat" and _head_pivot != null:
			_add_box(_head_pivot, Vector3(0.66, 0.055, 0.60), Vector3(0, 0.44, 0), _make_flat(Color("#5b2870"), 0.72, 0.05))
			_add_box(_head_pivot, Vector3(0.38, 0.13, 0.38), Vector3(0, 0.51, 0), _make_flat(Color("#5b2870"), 0.72, 0.05))
		elif a == "klingon_baldric":
			_add_box(_body_root, Vector3(tw * 1.12, 0.13, td * 1.16), Vector3(0, torso_y + 0.02, 0), _make_flat(Color("#9ca3af"), 0.28, 0.88), Vector3(0, 0, -0.58))
		elif a == "mobile_emitter" and _right_arm != null:
			_add_box(_right_arm, Vector3(0.085, 0.065, 0.085), Vector3(0.06, -0.14, 0), _make_flat(Color("#cbd5e1"), 0.2, 0.85, Color("#38bdf8"), 1.2))
		elif a == "rebreather_chest":
			_add_box(_body_root, Vector3(0.15, 0.13, 0.08), Vector3(0, torso_y + th * 0.26, td * 0.56), _make_flat(Color("#64748b"), 0.35, 0.7))
		elif a == "bajoran_earring" and _head_pivot != null:
			_add_box(_head_pivot, Vector3(0.028, 0.08, 0.028), Vector3(-0.21, 0.18, 0.0), _make_flat(Color("#e5b84b"), 0.2, 0.92))
		elif a == "datapadd" and _left_arm != null:
			_add_box(_left_arm, Vector3(0.15, 0.032, 0.19), Vector3(0, -0.56, 0.10), _make_flat(Color("#334155"), 0.3, 0.5, Color("#f59e0b"), 0.9))


func _build_amorphous_body(mat_skin: StandardMaterial3D, mat_eye: StandardMaterial3D, h: float, b: float, form: String = "dome_mineral") -> void:
	if form == "amorphous_dark":
		_add_box(_body_root, Vector3(0.84 * b, 0.30 * h, 0.84 * b), Vector3(0, 0.15 * h, 0), mat_skin)
		_add_box(_body_root, Vector3(0.66 * b, 0.56 * h, 0.62 * b), Vector3(0, 0.54 * h, 0), mat_skin)
		_add_box(_body_root, Vector3(0.50 * b, 0.42 * h, 0.48 * b), Vector3(0, 0.96 * h, 0.02), mat_skin)
		for sx: float in [-1.0, 1.0]:
			_add_box(_body_root, Vector3(0.24 * b, 0.46 * h, 0.28 * b), Vector3(sx * 0.36 * b, 0.52 * h, 0.06), mat_skin, Vector3(0, 0, sx * -0.18))
		_add_box(_body_root, Vector3(0.28 * b, 0.10, 0.10), Vector3(0, 0.98 * h, 0.24 * b), mat_eye)
	else:
		_add_box(_body_root, Vector3(0.96 * b, 0.34 * h, 1.00 * b), Vector3(0, 0.17 * h, 0), mat_skin)
		_add_box(_body_root, Vector3(0.74 * b, 0.28 * h, 0.78 * b), Vector3(0, 0.44 * h, 0), mat_skin)
		_add_box(_body_root, Vector3(0.46 * b, 0.22 * h, 0.48 * b), Vector3(0, 0.65 * h, 0.04), mat_skin)
		for sx: float in [-0.16, 0.16]:
			_add_box(_body_root, Vector3(0.08, 0.08, 0.08), Vector3(sx, 0.48 * h, 0.38 * b), mat_eye)


func _build_floating_body(mat_skin: StandardMaterial3D, mat_trim: StandardMaterial3D, mat_eye: StandardMaterial3D, h: float, b: float, shape: String) -> void:
	if shape == "containment_cube":
		_add_box(_body_root, Vector3(0.54 * b, 0.54 * h, 0.54 * b), Vector3(0, 0.74, 0), mat_trim)
		_add_box(_body_root, Vector3(0.36 * b, 0.36 * h, 0.58 * b), Vector3(0, 0.74, 0), mat_skin)
		_add_box(_body_root, Vector3(0.58 * b, 0.36 * h, 0.36 * b), Vector3(0, 0.74, 0), mat_skin)
		_add_box(_body_root, Vector3(0.18 * b, 0.18 * h, 0.62 * b), Vector3(0, 0.74, 0), mat_eye)
	elif shape == "energy_orb":
		_add_box(_body_root, Vector3(0.48 * b, 0.48 * h, 0.48 * b), Vector3(0, 0.78, 0), mat_skin, Vector3(0.78, 0.78, 0))
		_add_box(_body_root, Vector3(0.66 * b, 0.12 * h, 0.66 * b), Vector3(0, 0.78, 0), mat_trim)
		_add_box(_body_root, Vector3(0.24 * b, 0.24 * h, 0.54 * b), Vector3(0, 0.78, 0), mat_eye)
	else:
		_add_box(_body_root, Vector3(0.40 * b, 0.68 * h, 0.40 * b), Vector3(0, 0.80, 0), mat_skin)
		for i in range(6):
			var ang: float = i * TAU / 6.0
			_add_box(_body_root, Vector3(0.09, 0.52 * h, 0.09), Vector3(cos(ang) * 0.28, 0.40, sin(ang) * 0.28), mat_skin)
		_add_box(_body_root, Vector3(0.20, 0.20, 0.20), Vector3(0, 0.90, 0.18), mat_eye)


func _make_skin_mat(catalog: Node, pattern: String, skin_col: Color) -> StandardMaterial3D:
	var tex_name := "skin_smooth"
	var metal := 0.0
	var em := Color.BLACK
	var em_e := 0.0
	match pattern:
		"trill_spots", "shoulder_spots": tex_name = "skin_trill_spots"
		"scales": tex_name = "skin_scales"
		"cybernetic":
			tex_name = "skin_cybernetic"
			metal = 0.35
		"mineral_crust": tex_name = "skin_mineral_crust"
		"bio_veins":
			tex_name = "skin_bio_veins"
			em = skin_col.lightened(0.2)
			em_e = 0.65
		"liquid_gold":
			tex_name = "skin_liquid_gold"
			metal = 0.68
		"metallic_sheen":
			tex_name = "skin_smooth"
			metal = 0.45
		"glow_veins":
			tex_name = "skin_crystalline"
			em = skin_col.lightened(0.25)
			em_e = 1.45
		"glow_aura":
			tex_name = "cre_energy_plasma"
			em = skin_col
			em_e = 1.25
		"holo_shimmer":
			tex_name = "skin_holo_scanlines"
			em = Color("#38bdf8")
			em_e = 0.70
		"fur_stripes": tex_name = "skin_fur_stripes"
		"patched_skin": tex_name = "skin_patched"
		"neck_ridges": tex_name = "skin_smooth"

	var uv_s := 3.4 if tex_name == "skin_scales" else 2.2
	var m := _make_bio_or_flat(catalog, tex_name, skin_col, metal, em, em_e, uv_s)
	if pattern == "holo_shimmer":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.82
	return m


func _pick_uniform_texture(uniform_id: String) -> String:
	if uniform_id.contains("klingon"): return "uni_klingon_chainmail"
	if uniform_id.contains("romulan"): return "uni_romulan_quilted"
	if uniform_id.contains("cardassian"): return "uni_cardassian_ribbed"
	if uniform_id.contains("borg"): return "uni_borg_exoplating"
	if uniform_id.contains("ferengi"): return "uni_ferengi_brocade"
	if uniform_id.contains("vulcan") or uniform_id.contains("vedek"): return "uni_vulcan_weave"
	if uniform_id.contains("hirogen") or uniform_id.contains("jemhadar") or uniform_id.contains("breen"): return "uni_hirogen_carapace"
	return "uni_starfleet_cloth"


func _make_bio_or_flat(catalog: Node, style_name: String, tint: Color, metal: float, em: Color, em_e: float, uv_s: float) -> StandardMaterial3D:
	if catalog != null and catalog.has_method("get_bio_material"):
		return catalog.get_bio_material(style_name, tint, metal, em, em_e, uv_s)
	return _make_flat(tint, 0.72, metal, em, em_e)


func _add_sphere(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_unit_sphere()
	mi.scale = sz
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if _sculpt_organic:
		mi.mesh = _get_unit_cyl()
		mi.scale = sz
	else:
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if _sculpt_organic and sz.x >= 0.055 and sz.y >= 0.055 and sz.z >= 0.055:
		mi.mesh = _get_unit_sphere()
		mi.scale = sz * 1.06
	else:
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _make_flat(col: Color, rough: float, metal: float, em: Color = Color.BLACK, em_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if em_energy > 0.0:
		m.emission_enabled = true
		m.emission = em
		m.emission_energy_multiplier = em_energy
	return m
