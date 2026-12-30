class_name PlayerController
extends CharacterBody3D
## 1st/3rd-Person Starfleet Explorer Controller (v0.6.0) with 7-Slot Toolbelt:
##   1: Bare Hands (character-matched voxel hands, gather soft terrain & place blocks)
##   2: Type-II Starfleet Hand Phaser (continuous phaser beam & classic Trek phaser audio)
##   3: Precision 1/8 Micro-Laser Chisel (surgical micro-phaser carve/add + X symmetry)
##   4: Replicator Pattern Stamper (48+ 1/8 carved patterns + 48-orientation Blue 3D Ghost)
##   5: Mark IX Starfleet Tricorder (holographic scan cone, never re-scans cataloged items)
##   6: 3x3 Plasma Terrain Shaper (3x3 tunnel excavation & 3x3 deck/wall placement with 3x3 Blue Ghost)
##   7: Starfleet Hydro-Siphon Canister (scoop & pour flowing waterfalls, oceans & alien fluids!)

signal tool_state_changed()
signal status_message(msg: String)
signal dig_progress_changed(ratio: float, block_name: String)
signal tricorder_telemetry_changed(info: Dictionary)
signal interact_prompt_changed(prompt: String)
signal interact_requested(kind: String, payload: Dictionary)
signal underwater_state_changed(liquid_id: String)

enum ToolMode {
	HANDS = 1,
	PHASER = 2,
	MICRO_CHISEL = 3,
	CARVED_STAMP = 4,
	TRICORDER = 5,
	PLASMA_SHAPER = 6,
	HYDRO_SIPHON = 7,
}

const WALK_SPEED := 6.2
const SPRINT_SPEED := 10.5
const FLY_SPEED := 11.5
const JUMP_VEL := 6.6
const REACH := 8.0

var world: VoxelWorld
var ui_open: bool = false

var tool_mode: int = ToolMode.HANDS
var selected_block_id: String = "sf_tng_hull"
var selected_accent_id: String = "sf_lcars_amber"
var selected_pattern_id: String = "lcars_console_angled"
var siphon_liquid_id: String = "earth_water"
var stamp_rot_idx: int = 0 # 0..23
var stamp_mirrored: bool = false
var chisel_mirror_x: bool = false
var third_person: bool = false
var jetpack_mode: bool = false
var beacon_on: bool = false

var _yaw: float = 0.0
var _pitch: float = -0.18
var _head: Node3D
var _camera: Camera3D
var _headlamp_spot: SpotLight3D
var _headlamp_fill: OmniLight3D
var _avatar: VoxelCharacterRig

# Target highlights & BLUE ghost previews for ALL placement modes (including 3x3 Shaper!)
var _highlight_macro: MeshInstance3D
var _place_ghost_macro: MeshInstance3D
var _shaper_ghost_nodes: Array[MeshInstance3D] = []
var _highlight_micro: MeshInstance3D
var _highlight_micro_mirror: MeshInstance3D
var _place_ghost_micro: MeshInstance3D
var _place_ghost_micro_mirror: MeshInstance3D
var _stamp_ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _target_mat: StandardMaterial3D

# 1st-person held tool viewmodels (Hands, Phaser/Chisel/Stamper, Tricorder, 3x3 Shaper, Hydro-Siphon)
var _tool_pivot: Node3D
var _hands_group: Node3D
var _hand_left: Node3D
var _hand_right: Node3D
var _hand_punch_side: int = 1
var _multitool_group: Node3D
var _tricorder_group: Node3D
var _tricorder_tip: Node3D
var _shaper_group: Node3D
var _shaper_tip: Node3D
var _siphon_group: Node3D
var _siphon_core_mat: StandardMaterial3D
var _tool_emitter_mesh: MeshInstance3D
var _tool_emitter_mat: StandardMaterial3D
var _tool_tip: Node3D
var _tool_beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
var _scan_cone: MeshInstance3D
var _scan_cone_mat: StandardMaterial3D
var _scan_ring: MeshInstance3D
var _scan_ring_mat: StandardMaterial3D
var _beam_flash_timer: float = 0.0
var _beam_target_pos: Vector3 = Vector3.ZERO
var _tool_recoil: float = 0.0
var _bob_phase: float = 0.0

# Tricorder, interaction, swimming & progressive digging state
var _scan_target_key: String = ""
var _scan_progress: float = 0.0
var _scan_sfx_accum: float = 0.0
var _already_scanned_notified: bool = false
var _last_interact_prompt: String = ""
var _current_interactable: Dictionary = {}
var _last_telemetry_empty: bool = true
var _in_liquid: bool = false
var _last_eye_liquid: String = ""
var _swim_sfx_accum: float = 0.0
var _hard_block_toast_cd: float = 0.0

var _digging_vox: Vector3i = Vector3i(999999, 999999, 999999)
var _dig_progress: float = 0.0
var _dig_duration: float = 0.34
var _dig_tick_accum: float = 0.0
var _chisel_repeat_cd: float = 0.0
var _was_digging_hud: bool = false
var _stuck_timer: float = 0.0

# 3D voxel debris & materialization particle pool
var _particles_root: Node3D
var _particles: Array[Dictionary] = []
var _debris_mesh: BoxMesh

# Procedural Starfleet sci-fi SFX + REAL Studio Foley audio players
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _phaser_loop_player: AudioStreamPlayer
var _underwater_amb_player: AudioStreamPlayer
var _sfx_phaser_start: AudioStreamWAV
var _sfx_phaser_loop: AudioStreamWAV
var _sfx_break: AudioStreamWAV
var _sfx_place: AudioStreamWAV
var _sfx_chisel: AudioStreamWAV
var _sfx_tricorder: AudioStreamWAV
var _sfx_unlock: AudioStreamWAV
var _sfx_splash_a: AudioStream
var _sfx_splash_b: AudioStream
var _sfx_bubbles: AudioStream
var _sfx_punch: AudioStream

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
	_camera.near = 0.06
	_camera.far = 2600.0
	_head.add_child(_camera)
	_camera.make_current()

	_headlamp_spot = SpotLight3D.new()
	_headlamp_spot.name = "StarfleetHeadlamp"
	_headlamp_spot.light_color = Color("#e0f2fe")
	_headlamp_spot.light_energy = 4.5
	_headlamp_spot.spot_range = 36.0
	_headlamp_spot.spot_angle = 48.0
	_headlamp_spot.spot_attenuation = 1.25
	_headlamp_spot.shadow_enabled = true
	_headlamp_spot.visible = false
	_head.add_child(_headlamp_spot)

	_headlamp_fill = OmniLight3D.new()
	_headlamp_fill.name = "StarfleetCaveGlow"
	_headlamp_fill.light_color = Color("#bae6fd")
	_headlamp_fill.light_energy = 1.35
	_headlamp_fill.omni_range = 14.0
	_headlamp_fill.omni_attenuation = 1.3
	_headlamp_fill.visible = false
	_head.add_child(_headlamp_fill)

	_avatar = VoxelCharacterRig.new()
	add_child(_avatar)
	_avatar.build_from_config(GameState.player_character)
	_avatar.rotation.y = PI
	_avatar.visible = false

	_particles_root = Node3D.new()
	_particles_root.name = "ToolParticles"
	_particles_root.top_level = true
	add_child(_particles_root)
	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3.ONE * 0.14

	_setup_previews()
	_setup_viewmodel_and_beam()
	_setup_sfx()
	_update_tool_visuals()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _setup_previews() -> void:
	_target_mat = StandardMaterial3D.new()
	_target_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_target_mat.albedo_color = Color(1.0, 0.62, 0.15, 0.24)
	_target_mat.emission_enabled = true
	_target_mat.emission = Color("#f59e0b")
	_target_mat.emission_energy_multiplier = 1.25
	_target_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(0.16, 0.68, 1.0, 0.42)
	_ghost_mat.emission_enabled = true
	_ghost_mat.emission = Color("#38bdf8")
	_ghost_mat.emission_energy_multiplier = 1.25
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_highlight_macro = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 1.016
	_highlight_macro.mesh = bm
	_highlight_macro.material_override = _target_mat
	_highlight_macro.top_level = true
	_highlight_macro.visible = false
	add_child(_highlight_macro)

	var gbm := BoxMesh.new()
	gbm.size = Vector3.ONE * 0.996
	_place_ghost_macro = MeshInstance3D.new()
	_place_ghost_macro.mesh = gbm
	_place_ghost_macro.material_override = _ghost_mat
	_place_ghost_macro.top_level = true
	_place_ghost_macro.visible = false
	add_child(_place_ghost_macro)

	# 3x3 Plasma Shaper Blue Ghost Grid (9 translucent blue ghost cubes!)
	for _i in range(9):
		var sg := MeshInstance3D.new()
		sg.mesh = gbm
		sg.material_override = _ghost_mat
		sg.top_level = true
		sg.visible = false
		add_child(sg)
		_shaper_ghost_nodes.append(sg)

	var mbm := BoxMesh.new()
	mbm.size = Vector3.ONE * (1.0 / 8.0 + 0.008)
	var gmbm := BoxMesh.new()
	gmbm.size = Vector3.ONE * (1.0 / 8.0 - 0.003)

	_highlight_micro = MeshInstance3D.new()
	_highlight_micro.mesh = mbm
	_highlight_micro.material_override = _target_mat
	_highlight_micro.top_level = true
	_highlight_micro.visible = false
	add_child(_highlight_micro)

	_highlight_micro_mirror = MeshInstance3D.new()
	_highlight_micro_mirror.mesh = mbm
	_highlight_micro_mirror.material_override = _target_mat
	_highlight_micro_mirror.top_level = true
	_highlight_micro_mirror.visible = false
	add_child(_highlight_micro_mirror)

	_place_ghost_micro = MeshInstance3D.new()
	_place_ghost_micro.mesh = gmbm
	_place_ghost_micro.material_override = _ghost_mat
	_place_ghost_micro.top_level = true
	_place_ghost_micro.visible = false
	add_child(_place_ghost_micro)

	_place_ghost_micro_mirror = MeshInstance3D.new()
	_place_ghost_micro_mirror.mesh = gmbm
	_place_ghost_micro_mirror.material_override = _ghost_mat
	_place_ghost_micro_mirror.top_level = true
	_place_ghost_micro_mirror.visible = false
	add_child(_place_ghost_micro_mirror)

	_stamp_ghost = MeshInstance3D.new()
	_stamp_ghost.top_level = true
	_stamp_ghost.visible = false
	add_child(_stamp_ghost)
	_refresh_stamp_ghost_mesh()


func _setup_viewmodel_and_beam() -> void:
	_tool_pivot = Node3D.new()
	_tool_pivot.name = "HeldToolPivot"
	_tool_pivot.position = Vector3(0.32, -0.27, -0.48)
	_camera.add_child(_tool_pivot)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color("#cbd5e1")
	body_mat.metallic = 0.65
	body_mat.roughness = 0.30

	var grip_mat := StandardMaterial3D.new()
	grip_mat.albedo_color = Color("#1e293b")
	grip_mat.roughness = 0.72

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("#f59e0b")
	trim_mat.metallic = 0.45
	trim_mat.roughness = 0.35
	trim_mat.emission_enabled = true
	trim_mat.emission = Color("#f59e0b")
	trim_mat.emission_energy_multiplier = 0.65

	_tool_emitter_mat = StandardMaterial3D.new()
	_tool_emitter_mat.albedo_color = Color("#38bdf8")
	_tool_emitter_mat.emission_enabled = true
	_tool_emitter_mat.emission = Color("#38bdf8")
	_tool_emitter_mat.emission_energy_multiplier = 2.6

	# --- 1. BARE HANDS (Mode 1 — matches your custom character's skin & uniform sleeve!) ---
	_hands_group = Node3D.new()
	_hands_group.name = "BareHandsGroup"
	_tool_pivot.add_child(_hands_group)

	var skin_col := Color(String(GameState.player_character.get("skin_color", "#e6bc98")))
	var sleeve_col := Color(String(GameState.player_character.get("uniform_primary", "#9f2431")))
	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var skin_mat: Material = catalog.get_bio_material("skin_smooth", skin_col, 0.0, Color.BLACK, 0.0, 2.0) if catalog != null else body_mat
	var sleeve_mat: Material = catalog.get_bio_material("uni_starfleet_cloth", sleeve_col, 0.05, Color.BLACK, 0.0, 2.2) if catalog != null else grip_mat

	_hand_right = Node3D.new()
	_hand_right.position = Vector3(0.02, -0.04, 0.02)
	_hands_group.add_child(_hand_right)
	_add_vm_box(_hand_right, Vector3(0.11, 0.11, 0.24), Vector3(0.0, -0.04, 0.12), sleeve_mat, Vector3(8, -12, 0))
	_add_vm_box(_hand_right, Vector3(0.10, 0.095, 0.13), Vector3(-0.015, -0.01, -0.05), skin_mat, Vector3(12, -16, 4))

	_hand_left = Node3D.new()
	_hand_left.position = Vector3(-0.62, -0.06, 0.06)
	_hands_group.add_child(_hand_left)
	_add_vm_box(_hand_left, Vector3(0.11, 0.11, 0.24), Vector3(0.0, -0.04, 0.12), sleeve_mat, Vector3(8, 12, 0))
	_add_vm_box(_hand_left, Vector3(0.10, 0.095, 0.13), Vector3(0.015, -0.01, -0.05), skin_mat, Vector3(12, 16, -4))

	# --- 2. TYPE-II HAND PHASER / CHISEL / STAMPER (Modes 2, 3, 4) ---
	_multitool_group = Node3D.new()
	_multitool_group.name = "MultiToolGroup"
	_tool_pivot.add_child(_multitool_group)
	_add_vm_box(_multitool_group, Vector3(0.055, 0.13, 0.075), Vector3(0.0, -0.06, 0.04), grip_mat, Vector3(18, 0, 0))
	_add_vm_box(_multitool_group, Vector3(0.072, 0.068, 0.24), Vector3(0.0, 0.015, -0.03), body_mat)
	_add_vm_box(_multitool_group, Vector3(0.046, 0.014, 0.12), Vector3(0.0, 0.052, -0.01), trim_mat)
	_tool_emitter_mesh = _add_vm_box(_multitool_group, Vector3(0.048, 0.044, 0.08), Vector3(0.0, 0.016, -0.175), _tool_emitter_mat)
	_tool_tip = Node3D.new()
	_tool_tip.position = Vector3(0.0, 0.016, -0.22)
	_multitool_group.add_child(_tool_tip)

	# --- 3. MARK IX STARFLEET TRICORDER (Mode 5) ---
	_tricorder_group = Node3D.new()
	_tricorder_group.name = "TricorderGroup"
	_tricorder_group.visible = false
	_tool_pivot.add_child(_tricorder_group)

	var tri_body_mat := StandardMaterial3D.new()
	tri_body_mat.albedo_color = Color("#1e293b")
	tri_body_mat.metallic = 0.55
	tri_body_mat.roughness = 0.35

	var tri_screen_mat := StandardMaterial3D.new()
	tri_screen_mat.albedo_color = Color("#0ea5e9")
	tri_screen_mat.emission_enabled = true
	tri_screen_mat.emission = Color("#38bdf8")
	tri_screen_mat.emission_energy_multiplier = 2.0

	_add_vm_box(_tricorder_group, Vector3(0.115, 0.032, 0.165), Vector3(-0.02, -0.02, -0.01), tri_body_mat, Vector3(16, 10, 0))
	_add_vm_box(_tricorder_group, Vector3(0.115, 0.095, 0.024), Vector3(-0.02, 0.042, -0.088), tri_body_mat, Vector3(-22, 10, 0))
	_add_vm_box(_tricorder_group, Vector3(0.088, 0.062, 0.008), Vector3(-0.02, 0.044, -0.075), tri_screen_mat, Vector3(-22, 10, 0))
	_add_vm_box(_tricorder_group, Vector3(0.088, 0.010, 0.055), Vector3(-0.02, 0.002, 0.015), trim_mat, Vector3(16, 10, 0))
	_add_vm_box(_tricorder_group, Vector3(0.096, 0.016, 0.028), Vector3(-0.02, 0.092, -0.105), tri_screen_mat, Vector3(-12, 10, 0))
	_tricorder_tip = Node3D.new()
	_tricorder_tip.position = Vector3(-0.02, 0.092, -0.13)
	_tricorder_group.add_child(_tricorder_tip)

	# --- 4. 3x3 PLASMA TERRAIN SHAPER (Mode 6 — Heavy Dual-Barrel Engineering Rifle!) ---
	_shaper_group = Node3D.new()
	_shaper_group.name = "PlasmaShaperGroup"
	_shaper_group.visible = false
	_tool_pivot.add_child(_shaper_group)
	var shaper_glow := StandardMaterial3D.new()
	shaper_glow.albedo_color = Color("#fbbf24")
	shaper_glow.emission_enabled = true
	shaper_glow.emission = Color("#f59e0b")
	shaper_glow.emission_energy_multiplier = 2.8
	_add_vm_box(_shaper_group, Vector3(0.11, 0.09, 0.34), Vector3(0.0, 0.01, -0.04), grip_mat)
	_add_vm_box(_shaper_group, Vector3(0.13, 0.045, 0.24), Vector3(0.0, 0.065, -0.03), body_mat)
	_add_vm_box(_shaper_group, Vector3(0.038, 0.038, 0.20), Vector3(-0.036, 0.01, -0.24), shaper_glow)
	_add_vm_box(_shaper_group, Vector3(0.038, 0.038, 0.20), Vector3(0.036, 0.01, -0.24), shaper_glow)
	_shaper_tip = Node3D.new()
	_shaper_tip.position = Vector3(0.0, 0.01, -0.35)
	_shaper_group.add_child(_shaper_tip)

	# --- 5. HYDRO-SIPHON CONTAINMENT CANISTER (Mode 7 — Glowing Fluid Cylinder!) ---
	_siphon_group = Node3D.new()
	_siphon_group.name = "HydroSiphonGroup"
	_siphon_group.visible = false
	_tool_pivot.add_child(_siphon_group)
	_siphon_core_mat = StandardMaterial3D.new()
	_siphon_core_mat.albedo_color = Color("#38bdf8")
	_siphon_core_mat.emission_enabled = true
	_siphon_core_mat.emission = Color("#38bdf8")
	_siphon_core_mat.emission_energy_multiplier = 2.2
	_add_vm_box(_siphon_group, Vector3(0.12, 0.03, 0.12), Vector3(0.0, -0.08, -0.02), body_mat)
	_add_vm_box(_siphon_group, Vector3(0.12, 0.03, 0.12), Vector3(0.0, 0.09, -0.02), body_mat)
	_add_vm_box(_siphon_group, Vector3(0.085, 0.15, 0.085), Vector3(0.0, 0.005, -0.02), _siphon_core_mat)
	_add_vm_box(_siphon_group, Vector3(0.04, 0.04, 0.11), Vector3(0.0, 0.075, -0.10), grip_mat)

	# Holographic Scan Cone & Target Ring (Tricorder)
	_scan_cone_mat = StandardMaterial3D.new()
	_scan_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_scan_cone_mat.albedo_color = Color(0.18, 0.86, 1.0, 0.24)
	_scan_cone_mat.emission_enabled = true
	_scan_cone_mat.emission = Color("#38bdf8")
	_scan_cone_mat.emission_energy_multiplier = 2.2
	_scan_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scan_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_scan_cone = MeshInstance3D.new()
	var sc_cyl := CylinderMesh.new()
	sc_cyl.top_radius = 0.42
	sc_cyl.bottom_radius = 0.03
	sc_cyl.height = 1.0
	sc_cyl.radial_segments = 14
	_scan_cone.mesh = sc_cyl
	_scan_cone.material_override = _scan_cone_mat
	_scan_cone.top_level = true
	_scan_cone.visible = false
	add_child(_scan_cone)

	_scan_ring_mat = _scan_cone_mat.duplicate() as StandardMaterial3D
	_scan_ring = MeshInstance3D.new()
	var sr_torus := TorusMesh.new()
	sr_torus.inner_radius = 0.62
	sr_torus.outer_radius = 0.72
	sr_torus.rings = 20
	sr_torus.ring_segments = 8
	_scan_ring.mesh = sr_torus
	_scan_ring.material_override = _scan_ring_mat
	_scan_ring.top_level = true
	_scan_ring.visible = false
	add_child(_scan_ring)

	# Visible glowing Phaser / Replicator beam
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.albedo_color = Color(1.0, 0.72, 0.22, 0.85)
	_beam_mat.emission_enabled = true
	_beam_mat.emission = Color("#f59e0b")
	_beam_mat.emission_energy_multiplier = 3.2
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_tool_beam = MeshInstance3D.new()
	var bm_cyl := CylinderMesh.new()
	bm_cyl.top_radius = 0.018
	bm_cyl.bottom_radius = 0.012
	bm_cyl.height = 1.0
	bm_cyl.radial_segments = 8
	_tool_beam.mesh = bm_cyl
	_tool_beam.material_override = _beam_mat
	_tool_beam.top_level = true
	_tool_beam.visible = false
	add_child(_tool_beam)


func _add_vm_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _setup_sfx() -> void:
	for i in range(4):
		var ap := AudioStreamPlayer.new()
		ap.volume_db = -10.0
		add_child(ap)
		_sfx_players.append(ap)

	_phaser_loop_player = AudioStreamPlayer.new()
	_phaser_loop_player.volume_db = -11.5
	add_child(_phaser_loop_player)

	_underwater_amb_player = AudioStreamPlayer.new()
	_underwater_amb_player.volume_db = -16.0
	add_child(_underwater_amb_player)

	_sfx_phaser_start = _synth_phaser_ignition(0.14)
	_sfx_phaser_loop = _synth_phaser_beam_loop(0.50)
	_phaser_loop_player.stream = _sfx_phaser_loop
	_sfx_break = _synth_phaser_vaporize(0.16)
	_sfx_place = _synth_wav(0.14, 520.0, 780.0, 0.30, false)
	_sfx_chisel = _synth_micro_phaser_pulse(0.09)
	_sfx_tricorder = _synth_tricorder_warble(0.24)
	_sfx_unlock = _synth_unlock_chime(0.38)

	# Load REAL studio-recorded Foley WAVs (99Sounds Space Divers Mini) for water, bubbles, underwater ambience & hand impacts!
	if ResourceLoader.exists("res://assets/audio/water_splash_a.wav"):
		_sfx_splash_a = load("res://assets/audio/water_splash_a.wav")
	if ResourceLoader.exists("res://assets/audio/water_splash_b.wav"):
		_sfx_splash_b = load("res://assets/audio/water_splash_b.wav")
	if ResourceLoader.exists("res://assets/audio/water_bubbles.wav"):
		_sfx_bubbles = load("res://assets/audio/water_bubbles.wav")
	if ResourceLoader.exists("res://assets/audio/hand_gather.wav"):
		_sfx_punch = load("res://assets/audio/hand_gather.wav")
	if ResourceLoader.exists("res://assets/audio/underwater_ambience.wav"):
		var amb: AudioStream = load("res://assets/audio/underwater_ambience.wav")
		if amb is AudioStreamWAV:
			var aw := (amb as AudioStreamWAV).duplicate() as AudioStreamWAV
			aw.loop_mode = AudioStreamWAV.LOOP_FORWARD
			aw.loop_begin = 0
			aw.loop_end = int(aw.data.size() / 2)
			_underwater_amb_player.stream = aw
		else:
			_underwater_amb_player.stream = amb


func _synth_phaser_ignition(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var ph1 := 0.0
	var ph2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1701
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := minf(t / 0.08, 1.0) * (1.0 - t * 0.65)
		var base_f := lerpf(1450.0, 2650.0, t / 0.22) if t < 0.22 else lerpf(2650.0, 1820.0, (t - 0.22) / 0.78)
		var mod := sin(t * TAU * 42.0) * 165.0
		ph1 += TAU * (base_f + mod) / float(rate)
		ph2 += TAU * (base_f * 1.503 - mod * 0.6) / float(rate)
		var ring := 0.65 + 0.35 * sin(t * TAU * 56.0)
		var sizzle := rng.randf_range(-1.0, 1.0) * 0.14 * (1.0 - t)
		var sig := (sin(ph1) * 0.52 + sin(ph2) * 0.32 + sin(ph1 * 0.5) * 0.16) * ring + sizzle
		var s := clampi(int(sig * env * 0.36 * 32767.0), -32767, 32767)
		pcm[i * 2] = s & 0xFF
		pcm[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.stereo = false; wav.data = pcm
	return wav


func _synth_phaser_beam_loop(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var ph1 := 0.0
	var ph2 := 0.0
	var ph_sub := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 74656
	for i in range(count):
		var t := float(i) / float(count)
		var fm := sin(t * TAU * 14.0) * 135.0 + sin(t * TAU * 4.0) * 45.0
		ph1 += TAU * (1760.0 + fm) / float(rate)
		ph2 += TAU * (2640.0 - fm * 0.7) / float(rate)
		ph_sub += TAU * (440.0 + sin(t * TAU * 6.0) * 18.0) / float(rate)
		var ring := 0.70 + 0.30 * sin(t * TAU * 26.0)
		var hiss := rng.randf_range(-1.0, 1.0) * 0.08
		var sig := (sin(ph1) * 0.46 + sin(ph2) * 0.28 + sin(ph1 * 2.0) * 0.12 + sin(ph_sub) * 0.22) * ring + hiss
		var s := clampi(int(sig * 0.30 * 32767.0), -32767, 32767)
		pcm[i * 2] = s & 0xFF
		pcm[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD; wav.loop_begin = 0; wav.loop_end = count; wav.data = pcm
	return wav


func _synth_micro_phaser_pulse(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var ph := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := sin(t * PI) * (1.0 - t * 0.25)
		var f := lerpf(2240.0, 1680.0, t) + sin(t * TAU * 18.0) * 140.0
		ph += TAU * f / float(rate)
		var ring := 0.68 + 0.32 * sin(t * TAU * 24.0)
		var sig := (sin(ph) * 0.62 + sin(ph * 1.5) * 0.28 + sin(ph * 0.5) * 0.15) * ring
		var s := clampi(int(sig * env * 0.28 * 32767.0), -32767, 32767)
		pcm[i * 2] = s & 0xFF
		pcm[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.stereo = false; wav.data = pcm
	return wav


func _synth_phaser_vaporize(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var ph := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4747
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := (1.0 - t) * (1.0 - t * 0.4)
		var f := lerpf(1920.0, 340.0, pow(t, 0.7)) + sin(t * TAU * 22.0) * 110.0
		ph += TAU * f / float(rate)
		var pop := rng.randf_range(-1.0, 1.0) * 0.32 * maxf(0.0, 1.0 - t * 3.0)
		var sig := sin(ph) * 0.52 + sin(ph * 1.5) * 0.22 + pop
		var s := clampi(int(sig * env * 0.36 * 32767.0), -32767, 32767)
		pcm[i * 2] = s & 0xFF
		pcm[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.stereo = false; wav.data = pcm
	return wav


func _synth_tricorder_warble(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := sin(t * PI)
		var freq := 1380.0 + sin(t * TAU * 7.0) * 320.0 + sin(t * TAU * 2.0) * 140.0
		phase += TAU * freq / float(rate)
		var sig := sin(phase) * 0.65 + sin(phase * 1.5) * 0.25
		var s := clampi(int(sig * env * 0.22 * 32767.0), -32767, 32767)
		pcm[i * 2] = s & 0xFF
		pcm[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.stereo = false; wav.data = pcm
	return wav


func _synth_unlock_chime(dur: float) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := sin(t * PI) * (1.0 - t * 0.2)
		var freq := 587.33 if t < 0.33 else (783.99 if t < 0.66 else 1174.66)
		phase += TAU * freq / float(rate)
		var sig := sin(phase) * 0.72 + sin(phase * 2.0) * 0.22
		var s := clampi(int(sig * env * 0.30 * 32767.0), -32767, 32767)
		pcm[i * 2] = s & 0xFF
		pcm[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.stereo = false; wav.data = pcm
	return wav


func _synth_wav(dur: float, f0: float, f1: float, amp: float, add_noise: bool) -> AudioStreamWAV:
	var rate := 22050
	var count := int(dur * float(rate))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 100.0)
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var env := sin(t * PI) * (1.0 - t * 0.35)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(rate)
		var sig := sin(phase) * 0.75 + sin(phase * 2.0) * 0.25
		if add_noise:
			sig = sig * 0.55 + rng.randf_range(-1.0, 1.0) * 0.45
		var s := clampi(int(sig * env * amp * 32767.0), -32767, 32767)
		pcm[i * 2] = s & 0xFF
		pcm[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.stereo = false; wav.data = pcm
	return wav


func _play_sfx(wav: AudioStream, pitch: float = 1.0, vol_db: float = -10.0) -> void:
	if wav == null or _sfx_players.is_empty():
		return
	var ap: AudioStreamPlayer = _sfx_players[_sfx_idx % _sfx_players.size()]
	_sfx_idx += 1
	ap.stream = wav
	ap.pitch_scale = pitch
	ap.volume_db = vol_db
	ap.play()


func _play_water_splash(vol_db: float = -14.5) -> void:
	var clip: AudioStream = _sfx_splash_a if (randi() % 2 == 0) else _sfx_splash_b
	if clip == null:
		clip = _sfx_splash_a
	_play_sfx(clip, randf_range(0.94, 1.06), vol_db)


func _update_tool_visuals() -> void:
	if _hands_group != null: _hands_group.visible = (tool_mode == ToolMode.HANDS)
	if _multitool_group != null: _multitool_group.visible = tool_mode in [ToolMode.PHASER, ToolMode.MICRO_CHISEL, ToolMode.CARVED_STAMP]
	if _tricorder_group != null: _tricorder_group.visible = (tool_mode == ToolMode.TRICORDER)
	if _shaper_group != null: _shaper_group.visible = (tool_mode == ToolMode.PLASMA_SHAPER)
	if _siphon_group != null: _siphon_group.visible = (tool_mode == ToolMode.HYDRO_SIPHON)

	if tool_mode != ToolMode.TRICORDER:
		if _scan_cone != null: _scan_cone.visible = false
		if _scan_ring != null: _scan_ring.visible = false
		_scan_target_key = ""
		_scan_progress = 0.0
		if not _last_telemetry_empty:
			_last_telemetry_empty = true
			tricorder_telemetry_changed.emit({})

	if _siphon_core_mat != null:
		var col := Color("#38bdf8")
		if siphon_liquid_id == "trill_pool": col = Color("#22d3ee")
		elif siphon_liquid_id == "great_link_gold": col = Color("#fde047")
		elif siphon_liquid_id == "demon_silver_blood": col = Color("#e2e8f0")
		elif siphon_liquid_id == "vulcan_lava": col = Color("#f97316")
		_siphon_core_mat.albedo_color = col
		_siphon_core_mat.emission = col

	if _tool_emitter_mat == null:
		return
	match tool_mode:
		ToolMode.PHASER:
			_tool_emitter_mat.albedo_color = Color("#f59e0b")
			_tool_emitter_mat.emission = Color("#fb923c")
		ToolMode.CARVED_STAMP:
			_tool_emitter_mat.albedo_color = Color("#38bdf8")
			_tool_emitter_mat.emission = Color("#38bdf8")
		ToolMode.MICRO_CHISEL:
			_tool_emitter_mat.albedo_color = Color("#c084fc")
			_tool_emitter_mat.emission = Color("#a855f7")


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
	if open:
		_reset_dig_state()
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
	_update_tool_visuals()
	_refresh_stamp_ghost_mesh()
	tool_state_changed.emit()


func _select_tool_mode(new_mode: int, toast: String = "") -> void:
	tool_mode = new_mode
	_reset_dig_state()
	_update_tool_visuals()
	if new_mode == ToolMode.CARVED_STAMP:
		_refresh_stamp_ghost_mesh()
	if toast != "":
		status_message.emit(toast)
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
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_reset_dig_state()
				_already_scanned_notified = false
			return
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if tool_mode == ToolMode.MICRO_CHISEL:
				_handle_chisel_carve()
				_chisel_repeat_cd = 0.16
			elif tool_mode == ToolMode.HYDRO_SIPHON:
				_handle_siphon_scoop()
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
			KEY_1: _select_tool_mode(ToolMode.HANDS, "Equipped: Bare Hands (Gather soft earth/flora & place blocks)")
			KEY_2: _select_tool_mode(ToolMode.PHASER, "Equipped: Type-II Starfleet Hand Phaser (Excavate rock, hulls & ores)")
			KEY_3: _select_tool_mode(ToolMode.MICRO_CHISEL, "Equipped: 1/8 Precision Micro-Laser Chisel")
			KEY_4: _select_tool_mode(ToolMode.CARVED_STAMP, "Equipped: Replicator 1/8 Pattern Stamper (R: Rotate, M: Mirror)")
			KEY_5: _select_tool_mode(ToolMode.TRICORDER, "Equipped: Mark IX Starfleet Tricorder — Aim & Hold LMB to scan!")
			KEY_6: _select_tool_mode(ToolMode.PLASMA_SHAPER, "Equipped: 3x3 Plasma Terrain Shaper (Carve 3x3 tunnels / Build 3x3 decks!)")
			KEY_7: _select_tool_mode(ToolMode.HYDRO_SIPHON, "Equipped: Hydro-Siphon Canister (LMB: Scoop Liquid | RMB: Pour Flowing Liquid!)")
			KEY_E:
				if not _current_interactable.is_empty():
					_play_sfx(_sfx_place, 1.12)
					interact_requested.emit(String(_current_interactable["kind"]), _current_interactable)
			KEY_R:
				if k.shift_pressed:
					stamp_rot_idx = (stamp_rot_idx + 1) % 24
				else:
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
				_tool_pivot.visible = not third_person
				_camera.position = Vector3(0.52, 0.42, 3.25) if third_person else Vector3.ZERO
				status_message.emit("Camera: %s" % ("3rd-Person (Custom Character)" if third_person else "1st-Person"))
			KEY_F:
				jetpack_mode = not jetpack_mode
				velocity.y = 0.0
				status_message.emit("Jetpack Hover: %s (Space=Up, Ctrl=Down)" % ("ON" if jetpack_mode else "OFF"))
			KEY_L:
				beacon_on = not beacon_on
				_headlamp_spot.visible = beacon_on
				_headlamp_fill.visible = beacon_on
				_play_sfx(_sfx_chisel, 1.25 if beacon_on else 0.85)
				status_message.emit("Starfleet Wrist-Beacon Headlamp: %s" % ("ON" if beacon_on else "OFF"))
				tool_state_changed.emit()
			KEY_H:
				if world != null:
					position = world.get_spawn_position()
					velocity = Vector3.ZERO
					_spawn_voxel_burst(position + Vector3(0, 0.8, 0), Color("#38bdf8"), 12, 0.11, true)
					_play_sfx(_sfx_place, 1.15)
					status_message.emit("Site-to-Site Transport complete: Returned to Outpost Pad")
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
		for _step in range(_quick_blocks.size()):
			_quick_idx = posmod(_quick_idx + delta_dir, _quick_blocks.size())
			if GameState.is_block_unlocked(_quick_blocks[_quick_idx]):
				break
		select_block(_quick_blocks[_quick_idx], false)


func _physics_process(delta: float) -> void:
	_tick_particles(delta)
	if _hard_block_toast_cd > 0.0:
		_hard_block_toast_cd = maxf(0.0, _hard_block_toast_cd - delta)

	if ui_open:
		velocity.x = lerpf(velocity.x, 0.0, delta * 10.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 10.0)
		if not jetpack_mode and not is_on_floor():
			velocity.y -= 18.0 * delta
		move_and_slide()
		_avatar.set_motion_state(0.0, not is_on_floor(), jetpack_mode)
		_tool_beam.visible = false
		return

	var input_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): input_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S): input_vec.y += 1.0
	if Input.is_key_pressed(KEY_A): input_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D): input_vec.x += 1.0
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()

	var feet_liq := world.get_liquid_at_world(_world_to_voxel(position + Vector3(0.0, 0.30, 0.0))) if world != null else ""
	var mid_liq := world.get_liquid_at_world(_world_to_voxel(position + Vector3(0.0, 0.92, 0.0))) if world != null else ""
	var eye_liq := world.get_liquid_at_world(_world_to_voxel(_camera.global_position)) if world != null else ""
	var now_in_liq := (feet_liq != "" or mid_liq != "")
	if now_in_liq != _in_liquid:
		_in_liquid = now_in_liq
		if now_in_liq:
			_play_water_splash(-14.5)
		var splash_col := Color("#7dd3fc")
		if feet_liq == "great_link_gold" or mid_liq == "great_link_gold": splash_col = Color("#fde047")
		elif feet_liq == "vulcan_lava" or mid_liq == "vulcan_lava": splash_col = Color("#fb923c")
		elif feet_liq == "trill_pool" or mid_liq == "trill_pool": splash_col = Color("#22d3ee")
		_spawn_voxel_burst(position + Vector3(0.0, 0.7, 0.0), splash_col, 8, 0.09, false)
	if eye_liq != _last_eye_liquid:
		_last_eye_liquid = eye_liq
		underwater_state_changed.emit(eye_liq)
		if _underwater_amb_player != null and _underwater_amb_player.stream != null:
			if eye_liq != "":
				if not _underwater_amb_player.playing:
					_underwater_amb_player.play()
			else:
				_underwater_amb_player.stop()

	var move_dir := (global_basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var spd_mult := 1.28 if GameState.has_buff("earl_grey") else 1.0
	var base_spd := FLY_SPEED if jetpack_mode else (SPRINT_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED)
	if _in_liquid and not jetpack_mode:
		base_spd *= 0.76
	var spd := base_spd * spd_mult
	velocity.x = lerpf(velocity.x, move_dir.x * spd, clampf(delta * (6.5 if _in_liquid else 12.0), 0.0, 1.0))
	velocity.z = lerpf(velocity.z, move_dir.z * spd, clampf(delta * (6.5 if _in_liquid else 12.0), 0.0, 1.0))

	var has_aura := GameState.has_buff("risan_nectar")
	_headlamp_fill.visible = beacon_on or has_aura
	_headlamp_fill.light_energy = 1.65 if (beacon_on and has_aura) else (1.35 if beacon_on else 1.25)
	_headlamp_fill.omni_range = 20.0 if has_aura else 14.0
	_headlamp_fill.light_color = Color("#fde68a") if (has_aura and not beacon_on) else Color("#bae6fd")

	var cur_chunk_loaded := world == null or world.is_chunk_loaded_at(position)
	var next_chunk_loaded := world == null or world.is_chunk_loaded_at(position + Vector3(velocity.x, 0.0, velocity.z) * maxf(delta * 4.0, 0.12))
	if not next_chunk_loaded:
		velocity.x *= 0.15
		velocity.z *= 0.15

	var grav := 18.0 * (world.get_gravity_g() if world != null else 1.0)
	if not cur_chunk_loaded:
		velocity.y = maxf(0.0, velocity.y)
	elif jetpack_mode:
		var vy := 0.0
		if Input.is_key_pressed(KEY_SPACE): vy += 7.5
		if Input.is_key_pressed(KEY_CTRL): vy -= 7.5
		velocity.y = lerpf(velocity.y, vy, clampf(delta * 10.0, 0.0, 1.0))
	elif _in_liquid:
		var target_vy := -1.15
		if Input.is_key_pressed(KEY_SPACE):
			target_vy = 5.4 if mid_liq == "" else 4.2
		elif Input.is_key_pressed(KEY_CTRL):
			target_vy = -4.2
		velocity.y = lerpf(velocity.y, target_vy, clampf(delta * 6.5, 0.0, 1.0))
		if eye_liq != "" and (input_vec.length() > 0.1 or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_CTRL)):
			_swim_sfx_accum += delta
			if _swim_sfx_accum >= 2.6:
				_swim_sfx_accum = 0.0
				_play_sfx(_sfx_bubbles, randf_range(0.92, 1.08), -19.5)
	else:
		if not is_on_floor():
			velocity.y -= grav * delta
		elif Input.is_key_pressed(KEY_SPACE):
			var jump_mult := 1.22 if GameState.has_buff("plomeek_soup") else 1.0
			velocity.y = JUMP_VEL * jump_mult * sqrt(maxf(0.5, world.get_gravity_g() if world != null else 1.0))

	move_and_slide()

	if world != null and cur_chunk_loaded:
		var feet_v := _world_to_voxel(position + Vector3(0.0, 0.28, 0.0))
		var mid_v := _world_to_voxel(position + Vector3(0.0, 0.86, 0.0))
		var head_v := _world_to_voxel(position + Vector3(0.0, 1.42, 0.0))
		var f_s := world.is_macro_opaque(feet_v.x, feet_v.y, feet_v.z)
		var m_s := world.is_macro_opaque(mid_v.x, mid_v.y, mid_v.z)
		var h_s := world.is_macro_opaque(head_v.x, head_v.y, head_v.z)
		if f_s and m_s and h_s:
			_stuck_timer += delta
			if _stuck_timer >= 0.45:
				_stuck_timer = 0.0
				position = world.find_nearest_safe_air(position)
				velocity = Vector3.ZERO
				_spawn_voxel_burst(position + Vector3(0, 0.8, 0), Color("#38bdf8"), 8, 0.10, true)
				status_message.emit("Emergency micro-transport: cleared solid rock (Press [H] to beam to Outpost)")
		else:
			_stuck_timer = 0.0

	if position.y < -6.0 and world != null:
		position = world.get_spawn_position()
		velocity = Vector3.ZERO

	if world != null:
		world.update_player_position(position)

	var horiz_spd := Vector2(velocity.x, velocity.z).length()
	var speed_ratio := horiz_spd / WALK_SPEED
	_avatar.set_motion_state(speed_ratio, (not is_on_floor()) or _in_liquid, jetpack_mode or _in_liquid)

	_update_viewmodel_motion(delta, speed_ratio)

	var hit := _raycast_voxel()
	_update_interactable_prompt(hit)
	_update_aim_preview(hit)
	if tool_mode == ToolMode.TRICORDER:
		_tick_tricorder(delta, hit)
	else:
		_tick_tool_actions(delta, hit)


func _update_viewmodel_motion(delta: float, speed_ratio: float) -> void:
	if _tool_pivot == null:
		return
	if speed_ratio > 0.08 and is_on_floor():
		_bob_phase += delta * (7.5 + speed_ratio * 3.5)
	else:
		_bob_phase += delta * 1.4
	_tool_recoil = lerpf(_tool_recoil, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	var amp := clampf(speed_ratio, 0.0, 1.3)
	var bx := cos(_bob_phase * 0.5) * 0.016 * amp
	var by := absf(sin(_bob_phase * 0.5)) * 0.020 * amp + sin(_bob_phase) * 0.004
	if tool_mode == ToolMode.HANDS and _hand_left != null and _hand_right != null:
		_tool_pivot.position = Vector3(0.32 + bx, -0.27 - by, -0.48)
		_tool_pivot.rotation = Vector3.ZERO
		var r_punch := _tool_recoil * (1.0 if _hand_punch_side >= 0 else 0.0)
		var l_punch := _tool_recoil * (1.0 if _hand_punch_side < 0 else 0.0)
		_hand_right.position = Vector3(0.02 - r_punch * 0.06, -0.04 + r_punch * 0.05, 0.02 - r_punch * 0.22)
		_hand_left.position = Vector3(-0.62 + l_punch * 0.06, -0.06 + l_punch * 0.05, 0.06 - l_punch * 0.22)
	else:
		_tool_pivot.position = Vector3(0.32 + bx, -0.27 - by + _tool_recoil * 0.03, -0.48 + _tool_recoil * 0.07)
		_tool_pivot.rotation = Vector3(_tool_recoil * 0.34, -_tool_recoil * 0.12, -bx * 1.6)


func _get_beam_origin() -> Vector3:
	if not third_person:
		if tool_mode == ToolMode.PLASMA_SHAPER and _shaper_tip != null:
			return _shaper_tip.global_position
		if _tool_tip != null:
			return _tool_tip.global_position
	return global_position + Vector3(0.0, 1.18, 0.0) + global_basis.x * 0.32 - global_basis.z * 0.35


func _show_beam(target_pos: Vector3, col: Color) -> void:
	if _tool_beam == null:
		return
	var origin := _get_beam_origin()
	var diff := target_pos - origin
	var dist := diff.length()
	if dist < 0.08:
		_tool_beam.visible = false
		return
	_beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	_beam_mat.emission = col
	_tool_beam.visible = true
	_tool_beam.global_position = origin + diff * 0.5
	var up_dir := diff / dist
	var ref_ax := Vector3.UP if absf(up_dir.y) < 0.96 else Vector3.RIGHT
	var side := ref_ax.cross(up_dir).normalized()
	var fwd := up_dir.cross(side).normalized()
	_tool_beam.global_basis = Basis(side, up_dir, fwd)
	_tool_beam.scale = Vector3(1.0, dist, 1.0)


func _is_soft_terrain_block(bid: String) -> bool:
	return bid.contains("grass") or bid.contains("soil") or bid.contains("sand") or bid.contains("snow") \
		or bid.contains("leaves") or bid.contains("moss") or bid.contains("mud") or bid.contains("turf") \
		or bid.contains("ash") or bid.contains("dust") or bid.contains("palm") or bid.contains("cactus") \
		or bid.contains("fern") or bid.contains("shroom") or bid.contains("wood") or bid.contains("coral") \
		or bid.contains("leola") or bid.contains("jumja") or bid.contains("thatch") or bid.contains("carpet")


func _get_block_dig_duration(bid: String) -> float:
	if bid == "":
		return 0.25
	var base := 0.34
	if _is_soft_terrain_block(bid):
		base = 0.22
	elif bid.begins_with("ore_") or bid.contains("crystal") or bid.contains("obsidian") \
		or bid.contains("borg_") or bid.contains("glacier") or bid.begins_with("tech_"):
		base = 0.45
	if tool_mode == ToolMode.HANDS:
		return base * 1.65
	if tool_mode == ToolMode.PHASER:
		return base * 0.78
	if tool_mode == ToolMode.PLASMA_SHAPER:
		return base * 1.15 # slightly longer charge to blast all 9 blocks in a 3x3 face!
	return base


func _get_block_tint(bid: String) -> Color:
	var bdef: Dictionary = AssetCatalog.blocks_by_id.get(bid, {})
	if not bdef.is_empty():
		return Color(String(bdef.get("primary_hex", "#94a3b8")))
	return Color("#94a3b8")


func _reset_dig_state() -> void:
	_digging_vox = Vector3i(999999, 999999, 999999)
	_dig_progress = 0.0
	_dig_tick_accum = 0.0
	if _phaser_loop_player != null and _phaser_loop_player.playing:
		_phaser_loop_player.stop()
	if _tool_beam != null and _beam_flash_timer <= 0.0:
		_tool_beam.visible = false
	if _was_digging_hud:
		_was_digging_hud = false
		dig_progress_changed.emit(0.0, "")


func _get_3x3_plane_offsets(normal: Vector3) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var ax := absf(normal.x)
	var ay := absf(normal.y)
	var az := absf(normal.z)
	for a in range(-1, 2):
		for b in range(-1, 2):
			if ax >= ay and ax >= az:
				out.append(Vector3i(0, a, b))
			elif ay >= ax and ay >= az:
				out.append(Vector3i(a, 0, b))
			else:
				out.append(Vector3i(a, b, 0))
	return out


func _tick_tool_actions(delta: float, hit: Dictionary) -> void:
	if _beam_flash_timer > 0.0:
		_beam_flash_timer = maxf(0.0, _beam_flash_timer - delta)
		if _beam_flash_timer > 0.0:
			_show_beam(_beam_target_pos, Color("#38bdf8"))
		else:
			_tool_beam.visible = false
	elif _tool_beam != null:
		_tool_beam.visible = false

	if _chisel_repeat_cd > 0.0:
		_chisel_repeat_cd = maxf(0.0, _chisel_repeat_cd - delta)

	var lmb_held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not lmb_held or hit.is_empty() or world == null:
		_reset_dig_state()
		return

	if tool_mode == ToolMode.TRICORDER or tool_mode == ToolMode.HYDRO_SIPHON:
		_reset_dig_state()
		return

	if tool_mode == ToolMode.MICRO_CHISEL:
		if _chisel_repeat_cd <= 0.0:
			_handle_chisel_carve(hit)
			_chisel_repeat_cd = 0.14
		return

	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]
	var hit_vox := _world_to_voxel(hp - hn * 0.02)
	if hit_vox.y < 1:
		_reset_dig_state()
		return

	var bid := world.get_block_at_world(hit_vox)
	if bid == "":
		_reset_dig_state()
		return

	# Bare Hands can gather soft earth/sand/wood/flora, while hard rock/hull/ores require Phaser [2] or Shaper [6]!
	if tool_mode == ToolMode.HANDS and not _is_soft_terrain_block(bid):
		if _hard_block_toast_cd <= 0.0:
			_hard_block_toast_cd = 1.8
			_hand_punch_side = -_hand_punch_side
			_tool_recoil = 0.55
			_play_sfx(_sfx_punch, 1.35)
			_avatar.trigger_action_anim("dig", 0.22)
			status_message.emit("Too dense for Bare Hands — press [2] for Type-II Phaser or [6] for 3x3 Plasma Shaper!")
		_reset_dig_state()
		return

	if hit_vox != _digging_vox:
		_digging_vox = hit_vox
		_dig_progress = 0.0
		_dig_duration = _get_block_dig_duration(bid)
		_dig_tick_accum = 0.0

	var dig_speed_mult := 1.45 if GameState.has_buff("raktajino") else 1.0
	_dig_progress += (delta * dig_speed_mult) / maxf(_dig_duration, 0.08)
	_dig_tick_accum += delta

	if tool_mode == ToolMode.HANDS:
		# Manual bare-hands gathering (no laser beam — punch swing & tactile dirt thud!)
		if _dig_tick_accum >= 0.17:
			_dig_tick_accum = 0.0
			_hand_punch_side = -_hand_punch_side
			_tool_recoil = 0.78
			_avatar.trigger_action_anim("dig", 0.22)
			_play_sfx(_sfx_punch, randf_range(0.88, 1.12))
			_spawn_voxel_burst(hp + hn * 0.08, _get_block_tint(bid), 3, 0.08, false)
	else:
		# Starfleet Phaser / 3x3 Plasma Shaper / Pattern Dematerializer Beam!
		_tool_recoil = maxf(_tool_recoil, 0.25 + sin(_dig_progress * 18.0) * 0.12)
		var bcol := Color("#fb923c") if tool_mode == ToolMode.PHASER else (Color("#facc15") if tool_mode == ToolMode.PLASMA_SHAPER else Color("#38bdf8"))
		_show_beam(hp, bcol)
		var bw := (1.65 if tool_mode == ToolMode.PLASMA_SHAPER else 1.0) + sin(_dig_progress * 38.0) * 0.28
		_tool_beam.scale = Vector3(bw, _tool_beam.scale.y, bw)

		if _phaser_loop_player != null:
			if not _phaser_loop_player.playing:
				_play_sfx(_sfx_phaser_start, 0.82 if tool_mode == ToolMode.PLASMA_SHAPER else randf_range(0.96, 1.05))
				_phaser_loop_player.play()
			_phaser_loop_player.pitch_scale = (0.80 if tool_mode == ToolMode.PLASMA_SHAPER else 0.95) + clampf(_dig_progress, 0.0, 1.0) * 0.22

		if _dig_tick_accum >= 0.11:
			_dig_tick_accum = 0.0
			_avatar.trigger_action_anim("dig", 0.22)
			_spawn_voxel_burst(hp + hn * 0.08, _get_block_tint(bid), 4, 0.09, false)

	var bname := String(AssetCatalog.blocks_by_id.get(bid, {}).get("name", bid))
	if tool_mode == ToolMode.PLASMA_SHAPER:
		bname = "3x3 TUNNEL (%s)" % bname
	elif tool_mode == ToolMode.HANDS:
		bname = "GATHERING (%s)" % bname
	_was_digging_hud = true
	dig_progress_changed.emit(clampf(_dig_progress, 0.0, 1.0), bname)

	var pulse := 1.016 - clampf(_dig_progress, 0.0, 1.0) * 0.09
	_highlight_macro.scale = Vector3.ONE * pulse

	if _dig_progress >= 1.0:
		if tool_mode == ToolMode.PLASMA_SHAPER:
			# Excavate full 3x3 tunnel face!
			for off in _get_3x3_plane_offsets(hn):
				var tv: Vector3i = hit_vox + off
				if tv.y >= 1:
					var tbid := world.get_block_at_world(tv)
					if tbid != "" and not VoxelChunk.is_liquid_id(tbid):
						world.set_macro_block(tv, "")
						_spawn_voxel_burst(Vector3(tv) + Vector3(0.5, 0.5, 0.5), _get_block_tint(tbid), 3, 0.13, false)
			_play_sfx(_sfx_break, 0.78)
		else:
			world.set_macro_block(hit_vox, "")
			_spawn_voxel_burst(Vector3(hit_vox) + Vector3(0.5, 0.5, 0.5), _get_block_tint(bid), 10, 0.14, false)
			_play_sfx(_sfx_punch if tool_mode == ToolMode.HANDS else _sfx_break, randf_range(0.88, 1.12))
		_avatar.trigger_action_anim("dig", 0.26)
		_tool_recoil = 0.85
		_reset_dig_state()


func _handle_siphon_scoop() -> void:
	## Scans forward along the player's gaze for liquid voxels and scoops them into the Hydro-Siphon Canister!
	if world == null:
		return
	var from := _camera.global_position
	var dir := -_camera.global_basis.z
	for step in range(1, 20):
		var p := from + dir * (float(step) * 0.4)
		var vp := _world_to_voxel(p)
		var lid := world.get_liquid_at_world(vp)
		if lid != "":
			siphon_liquid_id = lid
			world.set_macro_block(vp, "")
			_update_tool_visuals()
			_tool_recoil = 0.55
			_play_water_splash(-15.5)
			_spawn_voxel_burst(Vector3(vp) + Vector3(0.5, 0.5, 0.5), Color("#7dd3fc"), 8, 0.10, true)
			var lname := String(AssetCatalog.blocks_by_id.get(lid, {}).get("name", lid))
			status_message.emit("Hydro-Siphon filled with: %s (Right-Click to pour flowing liquid!)" % lname)
			tool_state_changed.emit()
			return
	status_message.emit("Aim at water, symbiont pool, Great Link, or magma and Left-Click to scoop!")


func _spawn_voxel_burst(origin: Vector3, col: Color, count: int, cube_size: float, materialize: bool) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	if materialize:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 2.4
	for _i in range(count):
		var mi := MeshInstance3D.new()
		mi.mesh = _debris_mesh
		mi.material_override = mat
		mi.scale = Vector3.ONE * (cube_size / 0.14)
		mi.position = origin + Vector3(randf_range(-0.22, 0.22), randf_range(-0.18, 0.22), randf_range(-0.22, 0.22))
		_particles_root.add_child(mi)
		var vel: Vector3
		if materialize:
			vel = Vector3(randf_range(-1.1, 1.1), randf_range(1.2, 2.8), randf_range(-1.1, 1.1))
		else:
			vel = Vector3(randf_range(-2.6, 2.6), randf_range(1.6, 4.2), randf_range(-2.6, 2.6))
		_particles.append({
			"node": mi,
			"vel": vel,
			"spin": Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
			"life": randf_range(0.32, 0.52),
			"max_life": 0.52,
			"grav": -1.5 if materialize else 13.5,
		})


func _tick_particles(delta: float) -> void:
	if _particles.is_empty():
		return
	var i := _particles.size() - 1
	while i >= 0:
		var p: Dictionary = _particles[i]
		p["life"] = float(p["life"]) - delta
		var mi: MeshInstance3D = p["node"]
		if float(p["life"]) <= 0.0:
			mi.queue_free()
			_particles.remove_at(i)
		else:
			var vel: Vector3 = p["vel"]
			vel.y -= float(p["grav"]) * delta
			p["vel"] = vel
			mi.position += vel * delta
			var spin: Vector3 = p["spin"]
			mi.rotation += spin * delta
			var fade := clampf(float(p["life"]) / float(p["max_life"]), 0.05, 1.0)
			mi.scale = Vector3.ONE * fade
		i -= 1


func _raycast_voxel() -> Dictionary:
	var from := _camera.global_position
	var dir := -_camera.global_basis.z
	var reach := REACH + (4.0 if GameState.has_buff("gagh_feast") else 0.0)
	if tool_mode == ToolMode.TRICORDER:
		reach += 5.5
	var to := from + dir * reach
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _update_interactable_prompt(hit: Dictionary) -> void:
	if ui_open or world == null:
		_current_interactable = {}
		if _last_interact_prompt != "":
			_last_interact_prompt = ""
			interact_prompt_changed.emit("")
		return
	var has_hit := not hit.is_empty()
	var hit_vox := Vector3i.ZERO
	var hit_dist := 999.0
	if has_hit:
		var hp: Vector3 = hit["position"]
		var hn: Vector3 = hit["normal"]
		hit_vox = _world_to_voxel(hp - hn * 0.02)
		hit_dist = _camera.global_position.distance_to(hp)
	_current_interactable = world.find_nearby_interactable(position, hit_vox, has_hit, hit_dist)
	var prompt := String(_current_interactable.get("prompt", ""))
	if prompt != _last_interact_prompt:
		_last_interact_prompt = prompt
		interact_prompt_changed.emit(prompt)


func _show_scan_cone(target_pos: Vector3) -> void:
	if _scan_cone == null:
		return
	var origin := _tricorder_tip.global_position if (not third_person and _tricorder_tip != null) else _get_beam_origin()
	var diff := target_pos - origin
	var dist := diff.length()
	if dist < 0.15:
		_scan_cone.visible = false
		return
	_scan_cone.visible = true
	_scan_cone.global_position = origin + diff * 0.5
	var up_dir := diff / dist
	var ref_ax := Vector3.UP if absf(up_dir.y) < 0.96 else Vector3.RIGHT
	var side := ref_ax.cross(up_dir).normalized()
	var fwd := up_dir.cross(side).normalized()
	_scan_cone.global_basis = Basis(side, up_dir, fwd)
	var cone_w := clampf(dist * 0.16, 0.35, 1.4)
	_scan_cone.scale = Vector3(cone_w, dist, cone_w)


func _tick_tricorder(delta: float, hit: Dictionary) -> void:
	_tool_beam.visible = false
	_scan_cone.visible = false
	_scan_ring.visible = false
	if ui_open or world == null:
		_scan_progress = 0.0
		_scan_target_key = ""
		return

	var cam_from := _camera.global_position
	var cam_dir := -_camera.global_basis.z
	var max_scan := 14.0 + (4.0 if GameState.has_buff("gagh_feast") else 0.0)
	var block_dist := cam_from.distance_to(hit["position"] as Vector3) if not hit.is_empty() else max_scan
	var cre_hit := world.find_aimed_creature(cam_from, cam_dir, minf(max_scan, block_dist + 0.8))

	var target_key := ""
	var target_pos := Vector3.ZERO
	var target_ring_scale := 0.85
	var info: Dictionary = {}

	if not cre_hit.is_empty():
		var cdef: Dictionary = cre_hit["cdef"]
		var cid := String(cdef.get("id", ""))
		target_key = "creature:" + cid
		target_pos = cre_hit["center"]
		target_ring_scale = clampf(float(cre_hit.get("radius", 0.9)), 0.75, 1.8)
		var reward_id := String(cdef.get("scan_unlock_block", ""))
		var rdef: Dictionary = AssetCatalog.blocks_by_id.get(reward_id, {})
		var reward_str := ""
		if bool(rdef.get("scannable_unlock", false)):
			reward_str = String(rdef.get("name", reward_id))
		info = {
			"kind": "creature",
			"id": cid,
			"name": String(cdef.get("name", cid)),
			"category": "XENO-BIOLOGY (%s)" % String(cdef.get("temperament", "peaceful")).to_upper(),
			"era": String(cdef.get("era", "TNG")),
			"desc": String(cdef.get("description", "")),
			"scanned": GameState.scanned_creatures.has(cid),
			"unlock_reward": reward_str,
			"progress": 0.0,
		}
	elif not hit.is_empty():
		var hp: Vector3 = hit["position"]
		var hn: Vector3 = hit["normal"]
		var hit_vox := _world_to_voxel(hp - hn * 0.02)
		var bid := world.get_block_at_world(hit_vox)
		if bid != "":
			var bdef: Dictionary = AssetCatalog.blocks_by_id.get(bid, {})
			target_key = "block:" + bid
			target_pos = Vector3(hit_vox) + Vector3(0.5, 0.5, 0.5)
			target_ring_scale = 0.82
			var is_unlockable := bool(bdef.get("scannable_unlock", false))
			info = {
				"kind": "block",
				"id": bid,
				"name": String(bdef.get("name", bid)),
				"category": "GEOLOGY / %s" % String(bdef.get("category", "matter")).to_upper(),
				"era": String(bdef.get("era", "ALL")),
				"desc": String(bdef.get("description", "Standard planetary/structural matter sample.")),
				"scanned": GameState.scanned_blocks.has(bid),
				"unlock_reward": String(bdef.get("name", bid)) if is_unlockable else "",
				"progress": 0.0,
			}

	if target_key == "":
		_scan_target_key = ""
		_scan_progress = 0.0
		if not _last_telemetry_empty:
			_last_telemetry_empty = true
			tricorder_telemetry_changed.emit({})
		return

	var already_scanned := bool(info.get("scanned", false))

	# Show calm emerald ring for already-cataloged items, pulsing cyan ring for unscanned specimens!
	_scan_ring.visible = true
	_scan_ring.global_position = target_pos
	_scan_ring.scale = Vector3.ONE * target_ring_scale
	_scan_ring.rotation.y += delta * (0.8 if already_scanned else 2.2)
	_scan_ring.rotation.x = sin(_bob_phase * 0.7) * 0.14
	if already_scanned:
		_scan_ring_mat.albedo_color = Color(0.22, 0.88, 0.45, 0.22)
		_scan_ring_mat.emission = Color("#4ade80")
	else:
		_scan_ring_mat.albedo_color = Color(0.18, 0.86, 1.0, 0.30)
		_scan_ring_mat.emission = Color("#38bdf8")

	var lmb_held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

	# NEVER allow re-scanning an already-cataloged specimen or block!
	if already_scanned:
		_scan_progress = 0.0
		_scan_target_key = ""
		if lmb_held and not _already_scanned_notified:
			_already_scanned_notified = true
			status_message.emit("Already cataloged in Survey Codex: %s (No further scan needed)" % String(info["name"]))
		info["progress"] = 1.0
		_last_telemetry_empty = false
		tricorder_telemetry_changed.emit(info)
		return

	if lmb_held:
		if target_key != _scan_target_key:
			_scan_target_key = target_key
			_scan_progress = 0.0
			_scan_sfx_accum = 0.0
		_scan_progress = minf(1.0, _scan_progress + delta / 1.05)
		_scan_sfx_accum += delta
		_show_scan_cone(target_pos)
		_tool_recoil = maxf(_tool_recoil, 0.18)
		if _scan_sfx_accum >= 0.24:
			_scan_sfx_accum = 0.0
			_play_sfx(_sfx_tricorder, randf_range(0.96, 1.06))
			_avatar.trigger_action_anim("place", 0.20)
		if _scan_progress >= 1.0:
			var pid := GameState.current_planet_id
			var res: Dictionary
			if String(info["kind"]) == "creature":
				res = GameState.record_creature_scan(String(info["id"]), pid)
			else:
				res = GameState.record_block_scan(String(info["id"]), pid)
			_spawn_voxel_burst(target_pos, Color("#38bdf8"), 10, 0.10, true)
			if String(res.get("unlocked_block_id", "")) != "":
				_play_sfx(_sfx_unlock, 1.0)
				_spawn_voxel_burst(target_pos + Vector3(0, 0.3, 0), Color("#fbbf24"), 10, 0.11, true)
				status_message.emit("TRICORDER UNLOCKED NEW REPLICATOR MATERIAL: %s!" % String(res["unlocked_name"]))
			else:
				_play_sfx(_sfx_unlock, 1.15)
				status_message.emit("Tricorder Codex logged: %s" % String(info["name"]))
			_scan_progress = 0.0
			_scan_target_key = ""
			_already_scanned_notified = true
			info["scanned"] = true
	else:
		_scan_progress = maxf(0.0, _scan_progress - delta * 2.5)

	info["progress"] = _scan_progress
	_last_telemetry_empty = false
	tricorder_telemetry_changed.emit(info)


func _world_to_voxel(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x), floori(p.y), floori(p.z))


func _world_to_subvoxel(p: Vector3, wpos: Vector3i) -> Vector3i:
	var rel := p - Vector3(wpos)
	return Vector3i(
		clampi(floori(rel.x * 8.0), 0, 7),
		clampi(floori(rel.y * 8.0), 0, 7),
		clampi(floori(rel.z * 8.0), 0, 7)
	)


func _overlaps_player(place_vox: Vector3i) -> bool:
	var p_min := position + Vector3(-0.32, 0.05, -0.32)
	var p_max := position + Vector3(0.32, 1.70, 0.32)
	var b_min := Vector3(place_vox)
	var b_max := b_min + Vector3.ONE
	return p_min.x < b_max.x and p_max.x > b_min.x and p_min.y < b_max.y and p_max.y > b_min.y and p_min.z < b_max.z and p_max.z > b_min.z


func _update_aim_preview(hit: Dictionary) -> void:
	_highlight_macro.visible = false
	_highlight_macro.scale = Vector3.ONE
	_place_ghost_macro.visible = false
	for sg in _shaper_ghost_nodes:
		sg.visible = false
	_highlight_micro.visible = false
	_highlight_micro_mirror.visible = false
	_place_ghost_micro.visible = false
	_place_ghost_micro_mirror.visible = false
	_stamp_ghost.visible = false

	if ui_open or world == null or hit.is_empty() or tool_mode == ToolMode.TRICORDER:
		return

	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]
	var hit_vox := _world_to_voxel(hp - hn * 0.02)
	var place_vox := _world_to_voxel(hp + hn * 0.02)
	var can_place := not _overlaps_player(place_vox)

	if tool_mode in [ToolMode.HANDS, ToolMode.PHASER, ToolMode.HYDRO_SIPHON]:
		_highlight_macro.visible = true
		_highlight_macro.global_position = Vector3(hit_vox) + Vector3(0.5, 0.5, 0.5)
		if can_place or tool_mode == ToolMode.HYDRO_SIPHON:
			_place_ghost_macro.visible = true
			_place_ghost_macro.global_position = Vector3(place_vox) + Vector3(0.5, 0.5, 0.5)
	elif tool_mode == ToolMode.PLASMA_SHAPER:
		_highlight_macro.visible = true
		_highlight_macro.global_position = Vector3(hit_vox) + Vector3(0.5, 0.5, 0.5)
		var offs := _get_3x3_plane_offsets(hn)
		for i in range(mini(offs.size(), _shaper_ghost_nodes.size())):
			var pv: Vector3i = place_vox + offs[i]
			if not _overlaps_player(pv):
				var sg := _shaper_ghost_nodes[i]
				sg.visible = true
				sg.global_position = Vector3(pv) + Vector3(0.5, 0.5, 0.5)
	elif tool_mode == ToolMode.CARVED_STAMP:
		_highlight_macro.visible = true
		_highlight_macro.global_position = Vector3(hit_vox) + Vector3(0.5, 0.5, 0.5)
		if can_place:
			_stamp_ghost.visible = true
			_stamp_ghost.global_position = Vector3(place_vox) + Vector3(0.5, 0.5, 0.5)
	elif tool_mode == ToolMode.MICRO_CHISEL:
		var sub := _world_to_subvoxel(hp - hn * 0.015, hit_vox)
		_highlight_micro.visible = true
		_highlight_micro.global_position = Vector3(hit_vox) + (Vector3(sub) + Vector3(0.5, 0.5, 0.5)) * (1.0 / 8.0)

		var add_p := hp + hn * 0.015
		var add_vox := _world_to_voxel(add_p)
		var add_sub := _world_to_subvoxel(add_p, add_vox)
		_place_ghost_micro.visible = true
		_place_ghost_micro.global_position = Vector3(add_vox) + (Vector3(add_sub) + Vector3(0.5, 0.5, 0.5)) * (1.0 / 8.0)

		if chisel_mirror_x:
			var msub := Vector3i(7 - sub.x, sub.y, sub.z)
			_highlight_micro_mirror.visible = true
			_highlight_micro_mirror.global_position = Vector3(hit_vox) + (Vector3(msub) + Vector3(0.5, 0.5, 0.5)) * (1.0 / 8.0)

			var madd_sub := Vector3i(7 - add_sub.x, add_sub.y, add_sub.z)
			_place_ghost_micro_mirror.visible = true
			_place_ghost_micro_mirror.global_position = Vector3(add_vox) + (Vector3(madd_sub) + Vector3(0.5, 0.5, 0.5)) * (1.0 / 8.0)


func _handle_chisel_carve(pre_hit: Dictionary = {}) -> void:
	if world == null:
		return
	var hit := pre_hit if not pre_hit.is_empty() else _raycast_voxel()
	if hit.is_empty():
		return
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]
	var hit_vox := _world_to_voxel(hp - hn * 0.02)
	var sub := _world_to_subvoxel(hp - hn * 0.015, hit_vox)
	var bid := world.get_block_at_world(hit_vox)
	if world.chisel_micro_voxel(hit_vox, sub, 0, chisel_mirror_x, selected_block_id):
		_avatar.trigger_action_anim("chisel", 0.18)
		_tool_recoil = 0.45
		_beam_target_pos = hp
		_beam_flash_timer = 0.09
		_play_sfx(_sfx_chisel, randf_range(0.95, 1.12))
		_spawn_voxel_burst(hp + hn * 0.04, _get_block_tint(bid), 4, 0.07, false)


func _handle_secondary_action() -> void:
	if world == null or tool_mode == ToolMode.TRICORDER:
		return
	var hit := _raycast_voxel()
	if hit.is_empty():
		return
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]

	if tool_mode == ToolMode.HYDRO_SIPHON:
		var pour_vox := _world_to_voxel(hp + hn * 0.02)
		world.set_macro_block(pour_vox, siphon_liquid_id)
		_avatar.trigger_action_anim("place", 0.22)
		_tool_recoil = 0.55
		_play_water_splash(-15.5)
		_spawn_voxel_burst(Vector3(pour_vox) + Vector3(0.5, 0.5, 0.5), Color("#38bdf8"), 8, 0.10, true)
		return

	if tool_mode == ToolMode.MICRO_CHISEL:
		var add_p := hp + hn * 0.015
		var vox := _world_to_voxel(add_p)
		var sub := _world_to_subvoxel(add_p, vox)
		if world.chisel_micro_voxel(vox, sub, 1, chisel_mirror_x, selected_block_id):
			_avatar.trigger_action_anim("chisel", 0.18)
			_tool_recoil = 0.40
			_beam_target_pos = add_p
			_beam_flash_timer = 0.11
			_play_sfx(_sfx_chisel, randf_range(1.15, 1.30))
			_spawn_voxel_burst(add_p, Color("#38bdf8"), 4, 0.07, true)
		return

	if not GameState.is_block_unlocked(selected_block_id):
		status_message.emit("Material locked — Scan it with Tricorder [5] or enable Creative Mode in Replicator [B]!")
		return

	var place_vox := _world_to_voxel(hp + hn * 0.02)
	var center := Vector3(place_vox) + Vector3(0.5, 0.5, 0.5)

	if tool_mode == ToolMode.PLASMA_SHAPER:
		var placed := 0
		for off in _get_3x3_plane_offsets(hn):
			var pv: Vector3i = place_vox + off
			if pv.y >= 1 and not _overlaps_player(pv) and world.get_block_at_world(pv) == "":
				world.set_macro_block(pv, selected_block_id)
				placed += 1
		if placed > 0:
			_avatar.trigger_action_anim("place", 0.24)
			_tool_recoil = 0.65
			_beam_target_pos = center
			_beam_flash_timer = 0.16
			_play_sfx(_sfx_place, 0.88)
			_spawn_voxel_burst(center, Color("#38bdf8"), 12, 0.11, true)
		return

	if _overlaps_player(place_vox):
		return

	if tool_mode in [ToolMode.HANDS, ToolMode.PHASER]:
		world.set_macro_block(place_vox, selected_block_id)
	elif tool_mode == ToolMode.CARVED_STAMP:
		world.set_carved_pattern(place_vox, selected_pattern_id, selected_block_id, selected_accent_id, get_effective_orientation())

	_avatar.trigger_action_anim("place", 0.22)
	_tool_recoil = 0.55
	if tool_mode != ToolMode.HANDS:
		_beam_target_pos = center
		_beam_flash_timer = 0.14
	_play_sfx(_sfx_place, randf_range(0.96, 1.06))
	_spawn_voxel_burst(center, Color("#38bdf8"), 8, 0.10, true)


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
		_play_sfx(_sfx_place, 1.25)
		select_pattern(String(saved["id"]))
