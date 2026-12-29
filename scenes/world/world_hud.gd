extends Node3D
## Root controller for the Playable Procedural Planet Scene:
## Wires VoxelWorld + PlayerController + LCARS HUD + Replicator Catalog + 57-Planet Transporter Beamer.

var world: VoxelWorld
var player: PlayerController

var _hud_top: Label
var _hud_mode: Label
var _hud_toast: Label
var _toast_timer: float = 0.0
var _dig_bar_box: VBoxContainer
var _dig_bar: ProgressBar
var _dig_label: Label

var _replicator_panel: PanelContainer
var _planet_panel: PanelContainer
var _rep_blocks_list: ItemList
var _rep_patterns_list: ItemList
var _planet_list: ItemList
var _rep_as_accent: CheckBox


func _ready() -> void:
	world = VoxelWorld.new()
	world.name = "VoxelWorld"
	add_child(world)

	player = PlayerController.new()
	player.name = "Player"
	player.world = world
	add_child(player)
	player.position = world.get_spawn_position()

	world.planet_changed.connect(_on_planet_changed)
	world.status_message.connect(_show_toast)
	player.status_message.connect(_show_toast)
	player.tool_state_changed.connect(_refresh_hud)
	player.dig_progress_changed.connect(_on_dig_progress_changed)

	_build_hud()
	_refresh_hud()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _hud_toast != null:
			_hud_toast.text = ""
	if _hud_top != null and world != null and player != null:
		var hrs := int(floor(world.time_of_day * 24.0))
		var mins := int(floor(fmod(world.time_of_day * 24.0, 1.0) * 60.0))
		var p := player.position
		var rel_y := int(round(p.y)) - VoxelWorld.SURFACE_BASE_Y
		var stratum := "SURFACE"
		if rel_y >= 18:
			stratum = "HIGH SKY (+%dm)" % rel_y
		elif rel_y <= -32:
			stratum = "DEEP ABYSS (%dm)" % rel_y
		elif rel_y <= -6:
			stratum = "CAVERNS (%dm)" % rel_y
		_hud_top.text = "LCARS // %s (%s | %.2fg)  |  %s  |  Time %02d:%02d  |  XYZ (%.0f, %.0f, %.0f)  |  %d FPS" % [
			String(world.current_planet.get("name", "Unknown")),
			String(world.current_planet.get("quadrant", "Alpha")),
			world.get_gravity_g(),
			stratum,
			hrs, mins, p.x, p.y, p.z,
			Engine.get_frames_per_second()
		]


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_B:
			_toggle_panel(_replicator_panel)
		KEY_P:
			_toggle_panel(_planet_panel)
		KEY_C:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().change_scene_to_file("res://scenes/character_creator/character_creator.tscn")
		KEY_ESCAPE:
			if _replicator_panel.visible or _planet_panel.visible:
				_close_all_panels()
			else:
				var want_vis := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
				player.set_ui_open(want_vis)
				_show_toast("Cursor unlocked — click viewport to resume" if want_vis else "Resumed exploration")


func _on_planet_changed(_pdef: Dictionary) -> void:
	if player != null and world != null:
		player.position = world.get_spawn_position()
		player.velocity = Vector3.ZERO


func _toggle_panel(target: PanelContainer) -> void:
	var opening := not target.visible
	_replicator_panel.visible = false
	_planet_panel.visible = false
	target.visible = opening
	player.set_ui_open(opening)
	if opening and target == _replicator_panel:
		_refresh_pattern_list()


func _close_all_panels() -> void:
	_replicator_panel.visible = false
	_planet_panel.visible = false
	player.set_ui_open(false)


func _show_toast(msg: String) -> void:
	if _hud_toast != null:
		_hud_toast.text = msg
		_toast_timer = 4.0


func _on_dig_progress_changed(ratio: float, block_name: String) -> void:
	if _dig_bar_box == null:
		return
	if ratio <= 0.001:
		_dig_bar_box.visible = false
	else:
		_dig_bar_box.visible = true
		_dig_bar.value = ratio * 100.0
		_dig_label.text = "EXCAVATING: %s" % block_name


func _refresh_hud() -> void:
	if _hud_mode == null or player == null:
		return
	var mode_str := "1: FULL BLOCK"
	if player.tool_mode == PlayerController.ToolMode.CARVED_STAMP:
		mode_str = "2: 1/8 CARVED STAMP"
	elif player.tool_mode == PlayerController.ToolMode.MICRO_CHISEL:
		mode_str = "3: LIVE 1/8 CHISEL"
	var blk_name := String(AssetCatalog.blocks_by_id.get(player.selected_block_id, {}).get("name", player.selected_block_id))
	var pat_name := String(PatternBuffer.patterns_by_id.get(player.selected_pattern_id, {}).get("name", player.selected_pattern_id))
	_hud_mode.text = "MODE: %s  |  Mat: %s  |  Pattern: %s (Ori %d/48%s)  |  Chisel Sym: %s  |  Beacon [L]: %s" % [
		mode_str, blk_name, pat_name, player.get_effective_orientation(),
		" MIR" if player.stamp_mirrored else "",
		"ON" if player.chisel_mirror_x else "OFF",
		"ON" if player.beacon_on else "OFF"
	]


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	var lcars_box := StyleBoxFlat.new()
	lcars_box.bg_color = Color(0.05, 0.08, 0.13, 0.84)
	lcars_box.border_color = Color("#f59e0b")
	lcars_box.set_border_width_all(2)
	lcars_box.set_corner_radius_all(10)
	lcars_box.set_content_margin_all(8)

	# Top Bar
	var top_p := PanelContainer.new()
	top_p.position = Vector2(14, 12)
	top_p.size = Vector2(1260, 64)
	top_p.add_theme_stylebox_override("panel", lcars_box)
	canvas.add_child(top_p)

	var tvb := VBoxContainer.new()
	top_p.add_child(tvb)
	_hud_top = Label.new()
	_hud_top.add_theme_color_override("font_color", Color("#fbbf24"))
	_hud_top.add_theme_font_size_override("font_size", 15)
	tvb.add_child(_hud_top)

	_hud_mode = Label.new()
	_hud_mode.add_theme_color_override("font_color", Color("#7dd3fc"))
	_hud_mode.add_theme_font_size_override("font_size", 13)
	tvb.add_child(_hud_mode)

	# Quick Top-Right Buttons (Planets / Replicator / Character Creator)
	var btn_bar := HBoxContainer.new()
	btn_bar.position = Vector2(1286, 16)
	btn_bar.size = Vector2(300, 44)
	canvas.add_child(btn_bar)
	for pair in [["[P] Planets", "planet"], ["[B] Replicator", "rep"], ["[C] Creator", "char"]]:
		var b := Button.new()
		b.text = String(pair[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action := String(pair[1])
		b.pressed.connect(func() -> void:
			if action == "planet": _toggle_panel(_planet_panel)
			elif action == "rep": _toggle_panel(_replicator_panel)
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				get_tree().change_scene_to_file("res://scenes/character_creator/character_creator.tscn")
		)
		btn_bar.add_child(b)

	# Center Reticle
	var ret := Label.new()
	ret.text = "+"
	ret.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 0.90))
	ret.add_theme_font_size_override("font_size", 26)
	ret.set_anchors_preset(Control.PRESET_CENTER)
	ret.offset_left = -10; ret.offset_top = -18; ret.offset_right = 10; ret.offset_bottom = 18
	canvas.add_child(ret)

	# LCARS Excavation Progress Bar (shown beneath crosshair while holding LMB to dig)
	_dig_bar_box = VBoxContainer.new()
	_dig_bar_box.set_anchors_preset(Control.PRESET_CENTER)
	_dig_bar_box.offset_left = -110
	_dig_bar_box.offset_top = 24
	_dig_bar_box.offset_right = 110
	_dig_bar_box.offset_bottom = 64
	_dig_bar_box.visible = false
	canvas.add_child(_dig_bar_box)

	_dig_label = Label.new()
	_dig_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dig_label.add_theme_color_override("font_color", Color("#fbbf24"))
	_dig_label.add_theme_font_size_override("font_size", 11)
	_dig_bar_box.add_child(_dig_label)

	_dig_bar = ProgressBar.new()
	_dig_bar.min_value = 0.0
	_dig_bar.max_value = 100.0
	_dig_bar.show_percentage = false
	_dig_bar.custom_minimum_size = Vector2(220, 10)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#f59e0b")
	fill_sb.set_corner_radius_all(4)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.05, 0.08, 0.13, 0.85)
	bg_sb.border_color = Color("#38bdf8")
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(4)
	_dig_bar.add_theme_stylebox_override("fill", fill_sb)
	_dig_bar.add_theme_stylebox_override("background", bg_sb)
	_dig_bar_box.add_child(_dig_bar)

	# Toast Notification
	_hud_toast = Label.new()
	_hud_toast.position = Vector2(400, 92)
	_hud_toast.size = Vector2(800, 32)
	_hud_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_toast.add_theme_color_override("font_color", Color("#fde047"))
	_hud_toast.add_theme_font_size_override("font_size", 16)
	canvas.add_child(_hud_toast)

	# Bottom Hotkey Legend
	var bot_p := PanelContainer.new()
	bot_p.position = Vector2(14, 846)
	bot_p.size = Vector2(1572, 42)
	bot_p.add_theme_stylebox_override("panel", lcars_box)
	canvas.add_child(bot_p)
	var bl := Label.new()
	bl.text = "WASD: Move | Shift: Sprint | Space: Jump | F: Jetpack | L: Cave Beacon | V: 1st/3rd | 1/2/3: Block/Stamp/1-8 Chisel | Hold LMB: Dig | RMB: Place | R/M: Rotate/Mirror | X/G: Sym/Capture | B: Replicator | P: 57 Planets | C: Creator"
	bl.add_theme_color_override("font_color", Color("#e2e8f0"))
	bl.add_theme_font_size_override("font_size", 12)
	bot_p.add_child(bl)

	# --- REPLICATOR PANEL (118 Blocks + 48+ Carved Patterns) ---
	_replicator_panel = PanelContainer.new()
	_replicator_panel.position = Vector2(200, 110)
	_replicator_panel.size = Vector2(1200, 680)
	_replicator_panel.add_theme_stylebox_override("panel", lcars_box)
	_replicator_panel.visible = false
	canvas.add_child(_replicator_panel)

	var rvb := VBoxContainer.new()
	_replicator_panel.add_child(rvb)
	var rhb := HBoxContainer.new()
	rvb.add_child(rhb)
	var rtitle := Label.new()
	rtitle.text = "LCARS REPLICATOR // 118 PBR BLOCKS & 1/8 CARVED PATTERN BUFFER"
	rtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtitle.add_theme_color_override("font_color", Color("#fbbf24"))
	rtitle.add_theme_font_size_override("font_size", 17)
	rhb.add_child(rtitle)

	_rep_as_accent = CheckBox.new()
	_rep_as_accent.text = "Assign clicked block as Accent Material"
	rhb.add_child(_rep_as_accent)

	var rclose := Button.new()
	rclose.text = "Close [B]"
	rclose.pressed.connect(_close_all_panels)
	rhb.add_child(rclose)

	var rcols := HBoxContainer.new()
	rcols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvb.add_child(rcols)

	_rep_blocks_list = ItemList.new()
	_rep_blocks_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rep_blocks_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for b in AssetCatalog.blocks:
		_rep_blocks_list.add_item("[%s] %s" % [String(b["category"]).to_upper(), String(b["name"])])
	_rep_blocks_list.item_selected.connect(func(idx: int) -> void:
		player.select_block(String(AssetCatalog.blocks[idx]["id"]), _rep_as_accent.button_pressed)
		_show_toast("Replicator selected: " + String(AssetCatalog.blocks[idx]["name"]))
	)
	rcols.add_child(_rep_blocks_list)

	_rep_patterns_list = ItemList.new()
	_rep_patterns_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rep_patterns_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rep_patterns_list.item_selected.connect(func(idx: int) -> void:
		player.select_pattern(String(PatternBuffer.patterns[idx]["id"]))
		_show_toast("Carved Pattern loaded (Mode 2): " + String(PatternBuffer.patterns[idx]["name"]))
		_close_all_panels()
	)
	rcols.add_child(_rep_patterns_list)
	_refresh_pattern_list()

	# --- 57-PLANET TRANSPORTER BEAMER PANEL ---
	_planet_panel = PanelContainer.new()
	_planet_panel.position = Vector2(360, 110)
	_planet_panel.size = Vector2(880, 680)
	_planet_panel.add_theme_stylebox_override("panel", lcars_box)
	_planet_panel.visible = false
	canvas.add_child(_planet_panel)

	var pvb := VBoxContainer.new()
	_planet_panel.add_child(pvb)
	var phb := HBoxContainer.new()
	pvb.add_child(phb)
	var ptitle := Label.new()
	ptitle.text = "TRANSPORTER COORDINATES // BEAM TO ANY OF 57 STAR TREK WORLDS"
	ptitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ptitle.add_theme_color_override("font_color", Color("#38bdf8"))
	ptitle.add_theme_font_size_override("font_size", 17)
	phb.add_child(ptitle)
	var pclose := Button.new()
	pclose.text = "Close [P]"
	pclose.pressed.connect(_close_all_panels)
	phb.add_child(pclose)

	_planet_list = ItemList.new()
	_planet_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for pl in AssetCatalog.planets:
		var env_c: Dictionary = pl["environment"]
		_planet_list.add_item("[%s | %s] %s (%.2fg) — %s" % [
			String(pl["era"]), String(pl["quadrant"]), String(pl["name"]), float(env_c["gravity_g"]), String(pl["biome_type"])
		])
	_planet_list.item_selected.connect(func(idx: int) -> void:
		var pid := String(AssetCatalog.planets[idx]["id"])
		_close_all_panels()
		world.beam_to_planet(pid)
	)
	pvb.add_child(_planet_list)


func _refresh_pattern_list() -> void:
	if _rep_patterns_list == null:
		return
	_rep_patterns_list.clear()
	for p in PatternBuffer.patterns:
		_rep_patterns_list.add_item("[%s] %s" % [String(p.get("category", "carved")).to_upper(), String(p["name"])])
