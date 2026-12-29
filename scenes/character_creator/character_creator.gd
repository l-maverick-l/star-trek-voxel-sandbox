extends Node3D
## Interactive LCARS Character Creation Tool & Complete Star Trek Asset Studio.
## Allows building custom races/characters (from all 73 races + custom anatomy/layouts/uniforms)
## and inspecting all 118 PBR blocks, 48 carved 1/8 patterns (with 48-orientation rotation/mirror),
## 81 starships, 57 themed planets (live sky/fog preview), 52 creatures, and 24 NPC presets.

const HEAD_SHAPES_HUMANOID := ["standard", "broad", "bulbous_cranium", "lobed_wide", "reptilian", "feline", "crystalline", "tri_ridged_alien", "saurian_crest", "angular", "helmet_breen", "containment_cube"]
const HEAD_SHAPES_FLOATING := ["containment_cube", "luminous_tendril", "energy_orb"]
const HEAD_SHAPES_AMORPHOUS := ["dome_mineral", "amorphous_dark"]
const EAR_STYLES := ["human", "pointed_tall", "pointed_short", "pointed_bat", "ferengi_lobes", "feline_top", "vorta_ridged", "ocampa_ridged", "minimal", "none"]
const FOREHEAD_FEATURES := ["none", "klingon_cranial_ridges", "cardassian_spoon", "v_ridge", "arched_brow", "heavy_brow", "vertical_seam", "bone_horns", "cyber_implants", "kazon_ridge", "hirogen_brow", "spotted_crest", "fin_crest", "temporal_crest"]
const NOSE_FEATURES := ["human", "bajoran_ridges", "snout_tellarite", "reptilian_snout", "feline", "tusked_jaw", "ridged_broad", "none"]
const ANTENNAE_STYLES := ["none", "andorian_dual"]
const SKIN_PATTERNS_ALL := ["none", "trill_spots", "neck_ridges", "scales", "fur_stripes", "mineral_crust", "bio_veins", "metallic_sheen", "liquid_gold", "glow_aura", "holo_shimmer", "glow_veins", "cybernetic", "patched_skin"]
const SKIN_PATTERNS_NON_NECK := ["none", "trill_spots", "scales", "fur_stripes", "mineral_crust", "bio_veins", "metallic_sheen", "liquid_gold", "glow_aura", "holo_shimmer", "glow_veins", "cybernetic", "patched_skin"]
const HAIR_STYLES := ["short_neat", "vulcan_bowl", "long_flowing", "kazon_crest", "klingon_mane", "top_bun", "pompadour_retro", "bald"]
const BODY_LAYOUTS := ["biped", "triped", "crystalline", "floating", "amorphous"]
const ACCESSORY_LIST := ["combage", "tricorder_strap", "borg_ocular", "visor_geordi", "klingon_baldric", "bajoran_earring", "mobile_emitter", "wide_hat", "datapadd", "rebreather_chest"]

var _active_head_shapes: Array = HEAD_SHAPES_HUMANOID
var _active_skin_patterns: Array = SKIN_PATTERNS_ALL

var _turntable: Node3D
var _camera: Camera3D
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _pedestal: MeshInstance3D

var _orbit_yaw: float = 0.45
var _orbit_pitch: float = -0.18
var _orbit_dist: float = 3.8
var _auto_spin: bool = true
var _dragging: bool = false

var _active_tab: int = 0
var _char_rig: VoxelCharacterRig
var _char_cfg: Dictionary = {}
var _carved_orientation: int = 0
var _carved_mirrored: bool = false
var _selected_pattern_id: String = "lcars_console_angled"
var _selected_primary_blk: String = "sf_tng_wall"
var _selected_accent_blk: String = "sf_lcars_amber"

# UI Refs
var _info_label: Label
var _status_label: Label
var _tab_container: TabContainer

# Character Creator Controls
var _name_edit: LineEdit
var _race_opt: OptionButton
var _npc_opt: OptionButton
var _layout_opt: OptionButton
var _head_opt: OptionButton
var _ear_opt: OptionButton
var _forehead_opt: OptionButton
var _nose_opt: OptionButton
var _ant_opt: OptionButton
var _pattern_opt: OptionButton
var _hair_opt: OptionButton
var _uniform_opt: OptionButton
var _skin_pick: ColorPickerButton
var _hair_pick: ColorPickerButton
var _eye_pick: ColorPickerButton
var _uni_pri_pick: ColorPickerButton
var _uni_sec_pick: ColorPickerButton
var _uni_trim_pick: ColorPickerButton
var _height_slider: HSlider
var _build_slider: HSlider
var _acc_checks: Dictionary = {}
var _row_labels: Dictionary = {}
var _color_labels: Dictionary = {}
var _compat_hint: Label

# Browser Lists
var _block_list: ItemList
var _carved_list: ItemList
var _ship_list: ItemList
var _planet_list: ItemList
var _creature_list: ItemList
var _carved_pri_opt: OptionButton
var _carved_acc_opt: OptionButton
var _ori_label: Label


func _ready() -> void:
	_setup_3d_stage()
	_build_lcars_ui()
	_populate_all_lists()
	_load_race_preset(0)


func _process(delta: float) -> void:
	if _auto_spin and not _dragging:
		_orbit_yaw += delta * 0.35
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit_dist = clampf(_orbit_dist - 0.35, 1.8, 9.5)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit_dist = clampf(_orbit_dist + 0.35, 1.8, 9.5)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.008
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.008, -1.1, 0.45)


func _update_camera() -> void:
	if _camera == null:
		return
	var target := Vector3(0.0, 0.95 if _active_tab == 0 else 0.45, 0.0)
	var offset := Vector3(
		sin(_orbit_yaw) * cos(_orbit_pitch),
		-sin(_orbit_pitch),
		cos(_orbit_yaw) * cos(_orbit_pitch)
	) * _orbit_dist
	_camera.position = target + offset
	_camera.look_at(target, Vector3.UP)


func _setup_3d_stage() -> void:
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#0b182e")
	sky_mat.sky_horizon_color = Color("#1e3a5f")
	sky_mat.ground_bottom_color = Color("#090d14")
	sky_mat.ground_horizon_color = Color("#162336")
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_bloom = 0.25
	env.ssao_enabled = true
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.015
	env.volumetric_fog_albedo = Color("#38bdf8")
	_env.environment = env
	add_child(_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-42, 35, 0)
	_sun.light_energy = 1.45
	_sun.shadow_enabled = true
	add_child(_sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, -140, 0)
	fill.light_color = Color("#7dd3fc")
	fill.light_energy = 0.55
	add_child(fill)

	_pedestal = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.65
	cyl.bottom_radius = 1.85
	cyl.height = 0.18
	_pedestal.mesh = cyl
	_pedestal.position = Vector3(0, -0.09, 0)
	_pedestal.material_override = AssetCatalog.get_block_material("sf_transporter_pad")
	add_child(_pedestal)

	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	add_child(_turntable)

	_camera = Camera3D.new()
	_camera.fov = 48.0
	add_child(_camera)
	_camera.make_current()


func _build_lcars_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	# Left LCARS Control Panel
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	panel.size = Vector2(450, 872)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.12, 0.90)
	style.border_color = Color("#f59e0b")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(panel)

	var root_vb := VBoxContainer.new()
	panel.add_child(root_vb)

	var hdr := Label.new()
	hdr.text = "LCARS // STAR TREK VOXEL ASSET STUDIO"
	hdr.add_theme_color_override("font_color", Color("#f59e0b"))
	hdr.add_theme_font_size_override("font_size", 18)
	root_vb.add_child(hdr)

	var sub := Label.new()
	sub.text = "73 Races | 118 PBR Blocks (256px) | 48 Carved 1/8 | 81 Ships | 57 Planets | 52 Creatures"
	sub.add_theme_color_override("font_color", Color("#7dd3fc"))
	sub.add_theme_font_size_override("font_size", 11)
	root_vb.add_child(sub)

	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tab_container.tab_changed.connect(_on_tab_changed)
	root_vb.add_child(_tab_container)

	_build_char_creator_tab()
	_build_blocks_tab()
	_build_ships_tab()
	_build_planets_tab()
	_build_creatures_tab()

	# Bottom-Right Info & Turntable Controls
	var info_panel := PanelContainer.new()
	info_panel.position = Vector2(480, 760)
	info_panel.size = Vector2(1100, 126)
	info_panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(info_panel)

	var ivb := VBoxContainer.new()
	info_panel.add_child(ivb)

	var top_bar := HBoxContainer.new()
	ivb.add_child(top_bar)
	_status_label = Label.new()
	_status_label.text = "Drag mouse to orbit | Scroll to zoom"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_color_override("font_color", Color("#fbbf24"))
	top_bar.add_child(_status_label)

	var spin_btn := CheckButton.new()
	spin_btn.text = "Auto-Spin"
	spin_btn.button_pressed = true
	spin_btn.toggled.connect(func(v: bool) -> void: _auto_spin = v)
	top_bar.add_child(spin_btn)

	_info_label = Label.new()
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.add_theme_color_override("font_color", Color("#e2e8f0"))
	ivb.add_child(_info_label)


func _build_char_creator_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "Character Creator"
	_tab_container.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vb)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Character / Custom Race Name..."
	_name_edit.text = "Custom Explorer"
	vb.add_child(_labeled_row("Name", _name_edit))

	_race_opt = OptionButton.new()
	_race_opt.item_selected.connect(_load_race_preset)
	vb.add_child(_labeled_row("Base Race (73)", _race_opt))

	_npc_opt = OptionButton.new()
	_npc_opt.item_selected.connect(_load_npc_preset)
	vb.add_child(_labeled_row("NPC Preset (24)", _npc_opt))

	var btn_row := HBoxContainer.new()
	var rand_btn := Button.new()
	rand_btn.text = "Random Custom Race"
	rand_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rand_btn.pressed.connect(_randomize_custom_race)
	btn_row.add_child(rand_btn)
	var save_btn := Button.new()
	save_btn.text = "Save Custom JSON"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_save_custom_character)
	btn_row.add_child(save_btn)
	vb.add_child(btn_row)

	var play_btn := Button.new()
	play_btn.text = ">>> BEAM DOWN TO PLAYABLE WORLD AS THIS CHARACTER <<<"
	play_btn.add_theme_color_override("font_color", Color("#4ade80"))
	play_btn.pressed.connect(func() -> void:
		GameState.player_character = _char_cfg.duplicate(true)
		_save_custom_character()
		get_tree().change_scene_to_file("res://scenes/world/planet_world.tscn")
	)
	vb.add_child(play_btn)

	_compat_hint = Label.new()
	_compat_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_compat_hint.add_theme_color_override("font_color", Color("#94a3b8"))
	_compat_hint.add_theme_font_size_override("font_size", 11)
	vb.add_child(_compat_hint)

	_layout_opt = _make_option(BODY_LAYOUTS, func(_i: int) -> void:
		_sync_layout_dropdowns()
		_apply_char_ui()
	)
	vb.add_child(_labeled_row("Body Layout", _layout_opt, "layout"))

	_head_opt = _make_option(HEAD_SHAPES_HUMANOID, func(_i: int) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Head / Form", _head_opt, "head"))

	_ear_opt = _make_option(EAR_STYLES, func(_i: int) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Ears", _ear_opt, "ears"))

	_forehead_opt = _make_option(FOREHEAD_FEATURES, func(_i: int) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Forehead", _forehead_opt, "forehead"))

	_nose_opt = _make_option(NOSE_FEATURES, func(_i: int) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Nose / Jaw", _nose_opt, "nose"))

	_ant_opt = _make_option(ANTENNAE_STYLES, func(_i: int) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Antennae", _ant_opt, "antennae"))

	_pattern_opt = _make_option(SKIN_PATTERNS_ALL, func(_i: int) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Skin Pattern", _pattern_opt, "pattern"))

	_hair_opt = _make_option(HAIR_STYLES, func(_i: int) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Hair Style", _hair_opt, "hair"))

	_uniform_opt = OptionButton.new()
	_uniform_opt.item_selected.connect(_on_uniform_selected)
	vb.add_child(_labeled_row("Uniform (27)", _uniform_opt, "uniform"))

	# Colors Grid
	var cgrid := GridContainer.new()
	cgrid.columns = 3
	vb.add_child(cgrid)
	_skin_pick = _make_color("Skin", cgrid, "skin_col")
	_hair_pick = _make_color("Hair", cgrid, "hair_col")
	_eye_pick = _make_color("Eyes", cgrid, "eye_col")
	_uni_pri_pick = _make_color("Uni Pri", cgrid, "uni_pri")
	_uni_sec_pick = _make_color("Uni Sec", cgrid, "uni_sec")
	_uni_trim_pick = _make_color("Trim", cgrid, "uni_trim")

	_height_slider = HSlider.new()
	_height_slider.min_value = 0.70; _height_slider.max_value = 1.38; _height_slider.step = 0.02; _height_slider.value = 1.0
	_height_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_height_slider.value_changed.connect(func(_v: float) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Height", _height_slider))

	_build_slider = HSlider.new()
	_build_slider.min_value = 0.80; _build_slider.max_value = 1.38; _build_slider.step = 0.02; _build_slider.value = 1.0
	_build_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_slider.value_changed.connect(func(_v: float) -> void: _apply_char_ui())
	vb.add_child(_labeled_row("Build", _build_slider))

	var acc_hdr := Label.new()
	acc_hdr.text = "Accessories & Gear:"
	acc_hdr.add_theme_color_override("font_color", Color("#fbbf24"))
	vb.add_child(acc_hdr)
	var agrid := GridContainer.new()
	agrid.columns = 2
	vb.add_child(agrid)
	for acc in ACCESSORY_LIST:
		var cb := CheckBox.new()
		cb.text = acc
		cb.toggled.connect(func(_b: bool) -> void: _apply_char_ui())
		agrid.add_child(cb)
		_acc_checks[acc] = cb


func _build_blocks_tab() -> void:
	var vb := VBoxContainer.new()
	vb.name = "Blocks & 1/8"
	_tab_container.add_child(vb)

	var l1 := Label.new()
	l1.text = "Carved 1/8 Micro-Voxel Patterns (48) — Rotate & Mirror:"
	l1.add_theme_color_override("font_color", Color("#fbbf24"))
	vb.add_child(l1)

	var rot_row := HBoxContainer.new()
	vb.add_child(rot_row)
	var rot_btn := Button.new()
	rot_btn.text = "Rotate 90 deg"
	rot_btn.pressed.connect(func() -> void:
		_carved_orientation = (_carved_orientation + 1) % 24
		_show_carved_pattern()
	)
	rot_row.add_child(rot_btn)
	var mir_btn := Button.new()
	mir_btn.text = "Mirror X"
	mir_btn.pressed.connect(func() -> void:
		_carved_mirrored = not _carved_mirrored
		_show_carved_pattern()
	)
	rot_row.add_child(mir_btn)
	_ori_label = Label.new()
	_ori_label.text = "Ori: 0/48"
	rot_row.add_child(_ori_label)

	_carved_pri_opt = OptionButton.new()
	_carved_pri_opt.item_selected.connect(func(idx: int) -> void:
		_selected_primary_blk = AssetCatalog.blocks[idx]["id"]
		_show_carved_pattern()
	)
	vb.add_child(_labeled_row("Primary Mat", _carved_pri_opt))

	_carved_acc_opt = OptionButton.new()
	_carved_acc_opt.item_selected.connect(func(idx: int) -> void:
		_selected_accent_blk = AssetCatalog.blocks[idx]["id"]
		_show_carved_pattern()
	)
	vb.add_child(_labeled_row("Accent Mat", _carved_acc_opt))

	_carved_list = ItemList.new()
	_carved_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_carved_list.item_selected.connect(func(idx: int) -> void:
		var p: Dictionary = PatternBuffer.patterns[idx]
		_selected_pattern_id = p["id"]
		_selected_primary_blk = p["default_primary"]
		_selected_accent_blk = p["default_accent"]
		_show_carved_pattern()
	)
	vb.add_child(_carved_list)

	var l2 := Label.new()
	l2.text = "Full 256x256 PBR Block Library (118):"
	l2.add_theme_color_override("font_color", Color("#7dd3fc"))
	vb.add_child(l2)

	_block_list = ItemList.new()
	_block_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_block_list.item_selected.connect(_show_full_block)
	vb.add_child(_block_list)


func _build_ships_tab() -> void:
	var vb := VBoxContainer.new()
	vb.name = "Ships (81)"
	_tab_container.add_child(vb)
	_ship_list = ItemList.new()
	_ship_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ship_list.item_selected.connect(_show_ship)
	vb.add_child(_ship_list)


func _build_planets_tab() -> void:
	var vb := VBoxContainer.new()
	vb.name = "Planets (57)"
	_tab_container.add_child(vb)
	_planet_list = ItemList.new()
	_planet_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_planet_list.item_selected.connect(_show_planet)
	vb.add_child(_planet_list)


func _build_creatures_tab() -> void:
	var vb := VBoxContainer.new()
	vb.name = "Creatures (52)"
	_tab_container.add_child(vb)
	_creature_list = ItemList.new()
	_creature_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_creature_list.item_selected.connect(_show_creature)
	vb.add_child(_creature_list)


func _populate_all_lists() -> void:
	for r in AssetCatalog.races:
		_race_opt.add_item("[%s] %s" % [r["era"], r["name"]])
	for n in AssetCatalog.npc_presets:
		_npc_opt.add_item("[%s] %s" % [n["era"], n["name"]])
	for u in AssetCatalog.uniform_styles:
		_uniform_opt.add_item("[%s] %s" % [u["era"], u["name"]])
	for b in AssetCatalog.blocks:
		_block_list.add_item("[%s] %s" % [b["category"].to_upper(), b["name"]])
		_carved_pri_opt.add_item(b["name"])
		_carved_acc_opt.add_item(b["name"])
	for p in PatternBuffer.patterns:
		_carved_list.add_item("[%s] %s" % [p["category"].to_upper(), p["name"]])
	for s in AssetCatalog.ships:
		_ship_list.add_item("[%s] %s (%s)" % [s["era"], s["name"], s["ship_class"]])
	for pl in AssetCatalog.planets:
		_planet_list.add_item("[%s] %s" % [pl["era"], pl["name"]])
	for c in AssetCatalog.creatures:
		_creature_list.add_item("[%s] %s" % [c["era"], c["name"]])


func _on_tab_changed(tab: int) -> void:
	_active_tab = tab
	if tab == 0:
		_rebuild_character_stage()
	elif tab == 1:
		_show_carved_pattern()
	elif tab == 2 and AssetCatalog.ships.size() > 0:
		_show_ship(0)
	elif tab == 3 and AssetCatalog.planets.size() > 0:
		_show_planet(0)
	elif tab == 4 and AssetCatalog.creatures.size() > 0:
		_show_creature(0)


func _clear_turntable() -> void:
	for c in _turntable.get_children():
		c.queue_free()
	_char_rig = null


func _load_race_preset(idx: int) -> void:
	if idx < 0 or idx >= AssetCatalog.races.size():
		return
	var r: Dictionary = AssetCatalog.races[idx]
	var a: Dictionary = r["anatomy"]
	_name_edit.text = r["name"]
	_select_text(_layout_opt, String(a.get("body_layout", "biped")))
	_sync_layout_dropdowns(String(a.get("head_shape", "standard")), String(a.get("skin_pattern", "none")))
	_select_text(_ear_opt, String(a.get("ear_style", "human")))
	_select_text(_forehead_opt, String(a.get("forehead_feature", "none")))
	_select_text(_nose_opt, String(a.get("nose_feature", "human")))
	_select_text(_ant_opt, String(a.get("antennae_style", "none")))
	var default_hair := "short_neat"
	if r["id"] in ["vulcan", "romulan"]:
		default_hair = "vulcan_bowl"
	elif r["id"] == "kazon":
		default_hair = "kazon_crest"
	elif r["id"] in ["klingon_tng", "klingon_tos"]:
		default_hair = "klingon_mane"
	elif r["id"] in ["ferengi", "bolian", "deltan", "borg_drone", "talosian", "bynar", "cardassian"]:
		default_hair = "bald"
	_select_text(_hair_opt, default_hair)

	var skins: Array = a.get("skin_palette", ["#e6bc98"])
	var hairs: Array = a.get("hair_palette", ["#241c18"])
	var eyes: Array = a.get("eye_palette", ["#3a5f8a"])
	_skin_pick.color = Color(String(skins[0]))
	_hair_pick.color = Color(String(hairs[0]))
	_eye_pick.color = Color(String(eyes[0]))
	_height_slider.value = float(a.get("height_scale", 1.0))
	_build_slider.value = float(a.get("build_scale", 1.0))

	var u_id := String(r.get("default_uniform", "starfleet_tng_sci"))
	for i in range(AssetCatalog.uniform_styles.size()):
		if AssetCatalog.uniform_styles[i]["id"] == u_id:
			_uniform_opt.selected = i
			_apply_uniform_colors(AssetCatalog.uniform_styles[i])
			break

	var def_acc: Array = a.get("default_accessories", [])
	for k in _acc_checks.keys():
		(_acc_checks[k] as CheckBox).button_pressed = def_acc.has(k)

	_apply_char_ui()
	_info_label.text = "%s (%s — %s) | Homeworld: %s\n%s" % [r["name"], r["era"], r["faction"], r["homeworld_id"], r["description"]]


func _load_npc_preset(idx: int) -> void:
	if idx < 0 or idx >= AssetCatalog.npc_presets.size():
		return
	var n: Dictionary = AssetCatalog.npc_presets[idx]
	for i in range(AssetCatalog.races.size()):
		if AssetCatalog.races[i]["id"] == n["race_id"]:
			_race_opt.selected = i
			_load_race_preset(i)
			break
	_name_edit.text = n["name"]
	for i in range(AssetCatalog.uniform_styles.size()):
		if AssetCatalog.uniform_styles[i]["id"] == n["uniform"]:
			_uniform_opt.selected = i
			_apply_uniform_colors(AssetCatalog.uniform_styles[i])
			break
	var accs: Array = n.get("accessories", [])
	for k in _acc_checks.keys():
		(_acc_checks[k] as CheckBox).button_pressed = accs.has(k)
	_apply_char_ui()
	_info_label.text = "NPC Preset: %s | Role: %s | Era: %s" % [n["name"], n["role"], n["era"]]


func _on_uniform_selected(idx: int) -> void:
	if idx >= 0 and idx < AssetCatalog.uniform_styles.size():
		_apply_uniform_colors(AssetCatalog.uniform_styles[idx])
		_apply_char_ui()


func _apply_uniform_colors(udef: Dictionary) -> void:
	_uni_pri_pick.color = Color(String(udef.get("primary", "#9f2431")))
	_uni_sec_pick.color = Color(String(udef.get("secondary", "#16191f")))
	_uni_trim_pick.color = Color(String(udef.get("trim", "#e2b857")))


func _randomize_custom_race() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_name_edit.text = "Custom Species-%d" % rng.randi_range(100, 999)
	_layout_opt.selected = rng.randi_range(0, BODY_LAYOUTS.size() - 1)
	_sync_layout_dropdowns()
	_head_opt.selected = rng.randi_range(0, _active_head_shapes.size() - 1)
	_ear_opt.selected = rng.randi_range(0, EAR_STYLES.size() - 1)
	_forehead_opt.selected = rng.randi_range(0, FOREHEAD_FEATURES.size() - 1)
	_nose_opt.selected = rng.randi_range(0, NOSE_FEATURES.size() - 1)
	_ant_opt.selected = rng.randi_range(0, ANTENNAE_STYLES.size() - 1)
	_pattern_opt.selected = rng.randi_range(0, _active_skin_patterns.size() - 1)
	_hair_opt.selected = rng.randi_range(0, HAIR_STYLES.size() - 1)
	_uniform_opt.selected = rng.randi_range(0, AssetCatalog.uniform_styles.size() - 1)
	_apply_uniform_colors(AssetCatalog.uniform_styles[_uniform_opt.selected])
	_skin_pick.color = Color.from_hsv(rng.randf(), rng.randf_range(0.15, 0.70), rng.randf_range(0.45, 0.92))
	_hair_pick.color = Color.from_hsv(rng.randf(), rng.randf_range(0.10, 0.65), rng.randf_range(0.15, 0.95))
	_eye_pick.color = Color.from_hsv(rng.randf(), 0.75, 0.90)
	_height_slider.value = rng.randf_range(0.82, 1.28)
	_build_slider.value = rng.randf_range(0.86, 1.24)
	_apply_char_ui()
	_info_label.text = "Generated custom species '%s' — customize any feature or save JSON!" % _name_edit.text


func _sync_layout_dropdowns(preferred_head: String = "", preferred_pattern: String = "") -> void:
	## Dynamically populates Head/Form and Skin Pattern dropdowns with ONLY options valid for the active Body Layout.
	var layout: String = BODY_LAYOUTS[maxi(0, _layout_opt.selected)]
	var cur_head := preferred_head if preferred_head != "" else (_head_opt.get_item_text(_head_opt.selected) if _head_opt.selected >= 0 and _head_opt.item_count > 0 else "")
	var cur_pat := preferred_pattern if preferred_pattern != "" else (_pattern_opt.get_item_text(_pattern_opt.selected) if _pattern_opt.selected >= 0 and _pattern_opt.item_count > 0 else "")

	if layout == "floating":
		_active_head_shapes = HEAD_SHAPES_FLOATING
		_active_skin_patterns = SKIN_PATTERNS_NON_NECK
		if _row_labels.has("head"):
			(_row_labels["head"] as Label).text = "Floating Form"
	elif layout == "amorphous":
		_active_head_shapes = HEAD_SHAPES_AMORPHOUS
		_active_skin_patterns = SKIN_PATTERNS_NON_NECK
		if _row_labels.has("head"):
			(_row_labels["head"] as Label).text = "Body Form"
	else:
		_active_head_shapes = HEAD_SHAPES_HUMANOID
		_active_skin_patterns = SKIN_PATTERNS_ALL
		if _row_labels.has("head"):
			(_row_labels["head"] as Label).text = "Head Shape"

	_head_opt.clear()
	for h in _active_head_shapes:
		_head_opt.add_item(String(h))
	_select_text(_head_opt, cur_head)

	_pattern_opt.clear()
	for p in _active_skin_patterns:
		_pattern_opt.add_item(String(p))
	_select_text(_pattern_opt, cur_pat)


func _apply_char_ui() -> void:
	var accs: Array = []
	for k in _acc_checks.keys():
		if (_acc_checks[k] as CheckBox).button_pressed:
			accs.append(k)
	var u_id := "starfleet_tng_cmd"
	if _uniform_opt.selected >= 0 and _uniform_opt.selected < AssetCatalog.uniform_styles.size():
		u_id = AssetCatalog.uniform_styles[_uniform_opt.selected]["id"]
	_char_cfg = {
		"name": _name_edit.text,
		"body_layout": BODY_LAYOUTS[maxi(0, _layout_opt.selected)],
		"head_shape": _active_head_shapes[clampi(_head_opt.selected, 0, _active_head_shapes.size() - 1)],
		"ear_style": EAR_STYLES[maxi(0, _ear_opt.selected)],
		"forehead_feature": FOREHEAD_FEATURES[maxi(0, _forehead_opt.selected)],
		"nose_feature": NOSE_FEATURES[maxi(0, _nose_opt.selected)],
		"antennae_style": ANTENNAE_STYLES[maxi(0, _ant_opt.selected)],
		"skin_pattern": _active_skin_patterns[clampi(_pattern_opt.selected, 0, _active_skin_patterns.size() - 1)],
		"hair_style": HAIR_STYLES[maxi(0, _hair_opt.selected)],
		"uniform_id": u_id,
		"skin_color": "#" + _skin_pick.color.to_html(false),
		"hair_color": "#" + _hair_pick.color.to_html(false),
		"eye_color": "#" + _eye_pick.color.to_html(false),
		"uniform_primary": "#" + _uni_pri_pick.color.to_html(false),
		"uniform_secondary": "#" + _uni_sec_pick.color.to_html(false),
		"uniform_trim": "#" + _uni_trim_pick.color.to_html(false),
		"height_scale": _height_slider.value,
		"build_scale": _build_slider.value,
		"accessories": accs,
	}
	_update_control_compatibility()
	if _active_tab == 0:
		_rebuild_character_stage()


func _update_control_compatibility() -> void:
	var layout := String(_char_cfg.get("body_layout", "biped"))
	var head := String(_char_cfg.get("head_shape", "standard"))
	var forehead := String(_char_cfg.get("forehead_feature", "none"))
	var hair_style := String(_char_cfg.get("hair_style", "short_neat"))
	var uniform_id := String(_char_cfg.get("uniform_id", "starfleet_tng_cmd"))

	var has_humanoid_body := layout in ["biped", "triped", "crystalline"]
	var is_floating := (layout == "floating")
	var is_amorphous := (layout == "amorphous")
	var enclosed_head := has_humanoid_body and (head in ["helmet_breen", "containment_cube"])
	var no_hair_head := enclosed_head or (head in ["reptilian", "crystalline", "tri_ridged_alien", "saurian_crest"])
	var has_face_parts := has_humanoid_body and not enclosed_head
	var has_hair_dropdown := has_humanoid_body and not no_hair_head
	var uses_hair_color := (has_hair_dropdown and hair_style != "bald") or (has_face_parts and (forehead == "arched_brow" or head == "feline"))
	var has_uniform_cloth := has_humanoid_body and (uniform_id != "organic_bio")
	var uses_trim_color := (has_humanoid_body and (uniform_id != "organic_bio" or forehead in ["fin_crest", "temporal_crest"])) or (is_floating and head in ["containment_cube", "energy_orb"])

	# Head / Form dropdown is always enabled, because its item list is strictly filtered to valid forms for each layout!
	_set_ctrl_enabled(_head_opt, "head", true)
	_set_ctrl_enabled(_ear_opt, "ears", has_face_parts)
	_set_ctrl_enabled(_forehead_opt, "forehead", has_face_parts)
	_set_ctrl_enabled(_nose_opt, "nose", has_face_parts)
	_set_ctrl_enabled(_ant_opt, "antennae", has_face_parts)
	_set_ctrl_enabled(_hair_opt, "hair", has_hair_dropdown)
	_set_ctrl_enabled(_uniform_opt, "uniform", has_humanoid_body)

	_set_color_enabled(_hair_pick, "hair_col", uses_hair_color)
	_set_color_enabled(_uni_pri_pick, "uni_pri", has_uniform_cloth)
	_set_color_enabled(_uni_sec_pick, "uni_sec", has_humanoid_body)
	_set_color_enabled(_uni_trim_pick, "uni_trim", uses_trim_color)

	var head_accs := ["borg_ocular", "visor_geordi", "wide_hat", "bajoran_earring"]
	for k in _acc_checks.keys():
		var cb := _acc_checks[k] as CheckBox
		var allow := has_humanoid_body and (not enclosed_head or not head_accs.has(k))
		cb.disabled = not allow
		cb.modulate = Color(1, 1, 1, 1) if allow else Color(0.55, 0.58, 0.65, 0.55)

	if is_amorphous:
		_compat_hint.text = "Amorphous layout: Body Form filtered to valid amorphous shapes; humanoid features, uniform & gear disabled."
	elif is_floating:
		_compat_hint.text = "Floating layout: Floating Form filtered to valid energy/cube forms; humanoid features & gear disabled."
	elif enclosed_head:
		_compat_hint.text = "Enclosed helmet/cube head: ears, forehead, nose, antennae, hair & head gear disabled."
	elif no_hair_head:
		_compat_hint.text = "Non-hair cranium: Hair Style disabled for this head shape."
	elif uniform_id == "organic_bio":
		_compat_hint.text = "Natural Carapace: torso uses skin color (unused cloth color pickers disabled)."
	elif hair_style == "bald" and not uses_hair_color:
		_compat_hint.text = "Bald selected: Hair Color disabled."
	else:
		_compat_hint.text = "All active anatomy, hair, uniform & gear options affect the live model."


func _set_ctrl_enabled(ctrl: Control, key: String, enabled: bool) -> void:
	if ctrl is BaseButton:
		(ctrl as BaseButton).disabled = not enabled
	ctrl.modulate = Color(1, 1, 1, 1) if enabled else Color(0.55, 0.58, 0.65, 0.50)
	if _row_labels.has(key):
		(_row_labels[key] as Label).add_theme_color_override("font_color", Color("#cbd5e1") if enabled else Color("#475569"))


func _set_color_enabled(pick: ColorPickerButton, key: String, enabled: bool) -> void:
	pick.disabled = not enabled
	pick.modulate = Color(1, 1, 1, 1) if enabled else Color(0.50, 0.52, 0.58, 0.45)
	if _color_labels.has(key):
		(_color_labels[key] as Label).add_theme_color_override("font_color", Color("#cbd5e1") if enabled else Color("#475569"))


func _rebuild_character_stage() -> void:
	_clear_turntable()
	_char_rig = VoxelCharacterRig.new()
	_turntable.add_child(_char_rig)
	_char_rig.build_from_config(_char_cfg)


func _save_custom_character() -> void:
	var safe := _name_edit.text.strip_edges().to_lower().replace(" ", "_")
	if safe == "":
		safe = "custom_species"
	DirAccess.make_dir_recursive_absolute("user://custom_characters")
	var out_path := "user://custom_characters/%s.json" % safe
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_char_cfg, "  "))
		f.close()
		_status_label.text = "Saved custom race/character to: " + ProjectSettings.globalize_path(out_path)


func _show_carved_pattern() -> void:
	_clear_turntable()
	var ori := _carved_orientation + (24 if _carved_mirrored else 0)
	_ori_label.text = "Ori: %d/48%s" % [ori, " (Mirrored)" if _carved_mirrored else ""]
	var mi := MeshInstance3D.new()
	mi.mesh = PatternBuffer.build_pattern_mesh(_selected_pattern_id, _selected_primary_blk, _selected_accent_blk, ori)
	mi.position = Vector3(0, 0.72, 0)
	mi.scale = Vector3.ONE * 1.4
	_turntable.add_child(mi)
	var p: Dictionary = PatternBuffer.patterns_by_id.get(_selected_pattern_id, {})
	_info_label.text = "1/8 Carved Pattern: %s (%s) | Primary: %s | Accent: %s\n%s" % [
		p.get("name", _selected_pattern_id), p.get("era", "ALL"), _selected_primary_blk, _selected_accent_blk, p.get("description", "")
	]


func _show_full_block(idx: int) -> void:
	if idx < 0 or idx >= AssetCatalog.blocks.size():
		return
	_clear_turntable()
	var b: Dictionary = AssetCatalog.blocks[idx]
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 1.35
	mi.mesh = bm
	mi.position = Vector3(0, 0.75, 0)
	mi.material_override = AssetCatalog.get_block_material(b["id"])
	_turntable.add_child(mi)
	_info_label.text = "PBR Block (256x256): %s [%s] | Metallic: %.2f | Roughness: %.2f | Tricorder Scan Unlock: %s" % [
		b["name"], b["era"], float(b["metallic"]), float(b["roughness"]), "YES" if b["scannable_unlock"] else "Base"
	]


func _show_ship(idx: int) -> void:
	if idx < 0 or idx >= AssetCatalog.ships.size():
		return
	_clear_turntable()
	var s: Dictionary = AssetCatalog.ships[idx]
	var ship_node := VoxelShipBuilder.build_ship(s, AssetCatalog)
	ship_node.position = Vector3(0, 0.75, 0)
	_turntable.add_child(ship_node)
	_info_label.text = "%s — %s (%s | %s) | Propulsion: %s | Center Rear Thruster: NONE\n%s" % [
		s["name"], s["ship_class"], s["era"], s["faction"], s["propulsion_type"], s["description"]
	]


func _show_planet(idx: int) -> void:
	if idx < 0 or idx >= AssetCatalog.planets.size():
		return
	_clear_turntable()
	var pl: Dictionary = AssetCatalog.planets[idx]
	var env_cfg: Dictionary = pl["environment"]
	var pal: Dictionary = pl["block_palette"]

	# Live-update Skybox, Sun, and Volumetric Fog!
	var sky_mat := _env.environment.sky.sky_material as ProceduralSkyMaterial
	if sky_mat != null:
		sky_mat.sky_top_color = Color(String(env_cfg["sky_top"]))
		sky_mat.sky_horizon_color = Color(String(env_cfg["sky_bot"]))
		sky_mat.ground_horizon_color = Color(String(env_cfg["sky_mid"]))
	_env.environment.volumetric_fog_albedo = Color(String(env_cfg["fog_hex"]))
	_env.environment.volumetric_fog_density = clampf(float(env_cfg["fog_density"]) * 12.0, 0.008, 0.04)
	_sun.light_color = Color(String(env_cfg["sun_color"]))

	# Display 7-block themed planet diorama ring
	var roles := ["surface", "subsurface", "rock", "liquid", "flora", "architecture", "scannable_mineral"]
	for i in range(roles.size()):
		var ang := i * TAU / float(roles.size())
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * 0.52
		mi.mesh = bm
		mi.position = Vector3(cos(ang) * 1.05, 0.35 + (0.25 if i == 6 else 0.0), sin(ang) * 1.05)
		mi.material_override = AssetCatalog.get_block_material(String(pal[roles[i]]))
		_turntable.add_child(mi)

	# Central planet terrain sample column
	var center := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(0.85, 0.65, 0.85)
	center.mesh = cbm
	center.position = Vector3(0, 0.35, 0)
	center.material_override = AssetCatalog.get_block_material(String(pal["surface"]))
	_turntable.add_child(center)

	_info_label.text = "%s (%s Quadrant | %s | %.2fg) — Tricorder Mineral: %s\n%s" % [
		pl["name"], pl["quadrant"], pl["faction"], float(env_cfg["gravity_g"]), pal["scannable_mineral"], pl["description"]
	]


func _show_creature(idx: int) -> void:
	if idx < 0 or idx >= AssetCatalog.creatures.size():
		return
	_clear_turntable()
	var c: Dictionary = AssetCatalog.creatures[idx]
	var cb := VoxelCreatureBuilder.new()
	_turntable.add_child(cb)
	cb.build_creature(c)
	_info_label.text = "%s (%s | %s | %s) — Scan Unlocks: %s\n%s" % [
		c["name"], c["era"], c["locomotion"], c["temperament"], c["scan_unlock_block"], c["description"]
	]


func _labeled_row(lbl_text: String, ctrl: Control, key: String = "") -> HBoxContainer:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = lbl_text
	l.custom_minimum_size = Vector2(120, 0)
	l.add_theme_color_override("font_color", Color("#cbd5e1"))
	hb.add_child(l)
	if key != "":
		_row_labels[key] = l
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctrl)
	return hb


func _make_option(items: Array, cb: Callable) -> OptionButton:
	var opt := OptionButton.new()
	for it in items:
		opt.add_item(String(it))
	opt.item_selected.connect(cb)
	return opt


func _make_color(lbl_text: String, parent: Control, key: String = "") -> ColorPickerButton:
	var vb := VBoxContainer.new()
	var l := Label.new()
	l.text = lbl_text
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#cbd5e1"))
	vb.add_child(l)
	if key != "":
		_color_labels[key] = l
	var cp := ColorPickerButton.new()
	cp.custom_minimum_size = Vector2(0, 26)
	cp.color_changed.connect(func(_c: Color) -> void: _apply_char_ui())
	vb.add_child(cp)
	parent.add_child(vb)
	return cp


func _select_text(opt: OptionButton, val: String) -> void:
	for i in range(opt.item_count):
		if opt.get_item_text(i) == val:
			opt.selected = i
			return
	opt.selected = 0
