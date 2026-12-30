extends Node3D
## Root controller for the Playable Procedural Planet Scene (v0.4.0):
## Wires VoxelWorld + PlayerController + LCARS HUD + Unlock-Gated Replicator +
## Live Tricorder Telemetry Card + Planetary Survey Codex [J] + Interactive Outpost Terminals [E]
## (Galley Refreshments, Planetary Time/Waypoint Console, and 57-Planet + Waypoint Transporter).

var world: VoxelWorld
var player: PlayerController

var _hud_top: Label
var _hud_mode: Label
var _hud_buffs: Label
var _hud_toast: Label
var _hud_interact: Label
var _toolbelt_btns: Array[Button] = []
var _underwater_tint: ColorRect
var _underwater_lbl: Label
var _toast_timer: float = 0.0
var _dig_bar_box: VBoxContainer
var _dig_bar: ProgressBar
var _dig_label: Label

# Live LCARS Tricorder Readout Card (visible in Mode 4)
var _tri_panel: PanelContainer
var _tri_title: Label
var _tri_meta: Label
var _tri_status: Label
var _tri_desc: Label
var _tri_reward: Label
var _tri_bar: ProgressBar

# Interactive Modal Panels
var _replicator_panel: PanelContainer
var _planet_panel: PanelContainer
var _codex_panel: PanelContainer
var _galley_panel: PanelContainer
var _console_panel: PanelContainer

var _rep_blocks_list: ItemList
var _rep_patterns_list: ItemList
var _rep_as_accent: CheckBox
var _rep_creative_chk: CheckBox
var _rep_unlock_lbl: Label

var _planet_list: ItemList
var _waypoint_list: ItemList

var _codex_summary: Label
var _codex_creatures_list: ItemList
var _codex_materials_list: ItemList
var _codex_lore_lbl: Label
var _codex_mat_refs: Array = []

var _console_wp_name: LineEdit
var _console_freeze_chk: CheckBox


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
	player.tricorder_telemetry_changed.connect(_on_tricorder_telemetry)
	player.interact_prompt_changed.connect(_on_interact_prompt)
	player.interact_requested.connect(_on_interact_requested)
	player.underwater_state_changed.connect(_on_underwater_state_changed)

	GameState.unlocks_changed.connect(_refresh_replicator_blocks)
	GameState.buffs_changed.connect(_refresh_buffs_label)
	GameState.waypoints_changed.connect(_refresh_waypoints_list)

	_build_hud()
	_refresh_hud()
	_refresh_buffs_label()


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
		_hud_top.text = "LCARS // %s (%s | %.2fg)  |  %s  |  Time %02d:%02d%s  |  XYZ (%.0f, %.0f, %.0f)  |  %d FPS" % [
			String(world.current_planet.get("name", "Unknown")),
			String(world.current_planet.get("quadrant", "Alpha")),
			world.get_gravity_g(),
			stratum,
			hrs, mins,
			" [HOLD]" if world.time_frozen else "",
			p.x, p.y, p.z,
			Engine.get_frames_per_second()
		]
	if not GameState.active_buffs.is_empty():
		_refresh_buffs_label()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	# Don't trigger hotkeys while typing a waypoint name in the console LineEdit
	if _console_wp_name != null and _console_wp_name.has_focus():
		if k.keycode == KEY_ESCAPE:
			_close_all_panels()
		return
	match k.keycode:
		KEY_B:
			_toggle_panel(_replicator_panel)
		KEY_P:
			_toggle_panel(_planet_panel)
		KEY_J:
			_toggle_panel(_codex_panel)
		KEY_C:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().change_scene_to_file("res://scenes/character_creator/character_creator.tscn")
		KEY_ESCAPE:
			if _any_panel_open():
				_close_all_panels()
			else:
				var want_vis := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
				player.set_ui_open(want_vis)
				_show_toast("Cursor unlocked — click viewport to resume" if want_vis else "Resumed exploration")


func _any_panel_open() -> bool:
	for p in [_replicator_panel, _planet_panel, _codex_panel, _galley_panel, _console_panel]:
		if p != null and p.visible:
			return true
	return false


func _on_planet_changed(_pdef: Dictionary) -> void:
	if player != null and world != null:
		player.position = world.get_spawn_position()
		player.velocity = Vector3.ZERO
	_refresh_planet_list()


func _toggle_panel(target: PanelContainer) -> void:
	var opening := not target.visible
	_close_all_panels()
	if opening:
		target.visible = true
		player.set_ui_open(true)
		if target == _replicator_panel:
			_refresh_replicator_blocks()
			_refresh_pattern_list()
		elif target == _planet_panel:
			_refresh_planet_list()
			_refresh_waypoints_list()
		elif target == _codex_panel:
			_refresh_codex_panel()
		elif target == _console_panel and _console_freeze_chk != null:
			_console_freeze_chk.set_pressed_no_signal(world.time_frozen)


func _close_all_panels() -> void:
	for p in [_replicator_panel, _planet_panel, _codex_panel, _galley_panel, _console_panel]:
		if p != null:
			p.visible = false
	if player != null:
		player.set_ui_open(false)


func _show_toast(msg: String) -> void:
	if _hud_toast != null:
		_hud_toast.text = msg
		_toast_timer = 4.2


func _on_dig_progress_changed(ratio: float, block_name: String) -> void:
	if _dig_bar_box == null:
		return
	if ratio <= 0.001:
		_dig_bar_box.visible = false
	else:
		_dig_bar_box.visible = true
		_dig_bar.value = ratio * 100.0
		_dig_label.text = "EXCAVATING: %s" % block_name


func _on_interact_prompt(prompt: String) -> void:
	if _hud_interact != null:
		_hud_interact.text = prompt
		_hud_interact.visible = (prompt != "")


func _on_underwater_state_changed(liquid_id: String) -> void:
	if _underwater_tint == null:
		return
	if liquid_id == "":
		_underwater_tint.visible = false
		_underwater_lbl.visible = false
		return
	_underwater_tint.visible = true
	_underwater_lbl.visible = true
	match liquid_id:
		"trill_pool":
			_underwater_tint.color = Color(0.05, 0.58, 0.68, 0.30)
			_underwater_lbl.text = "SUBMERGED IN SYMBIONT POOL — [Space] Swim Up / [Ctrl] Dive"
		"great_link_gold":
			_underwater_tint.color = Color(0.75, 0.50, 0.08, 0.34)
			_underwater_lbl.text = "SUBMERGED IN THE GREAT LINK — [Space] Surface / [Ctrl] Dive"
		"demon_silver_blood":
			_underwater_tint.color = Color(0.62, 0.68, 0.74, 0.34)
			_underwater_lbl.text = "SUBMERGED IN SILVER-BLOOD — [Space] Surface / [Ctrl] Dive"
		"vulcan_lava":
			_underwater_tint.color = Color(0.88, 0.28, 0.04, 0.38)
			_underwater_lbl.text = "THERMAL SHIELDING ACTIVE (MAGMA) — [Space] Rise!"
		_:
			_underwater_tint.color = Color(0.04, 0.32, 0.55, 0.30)
			_underwater_lbl.text = "UNDERWATER — [Space] Swim Up / [Ctrl] Dive"


func _on_interact_requested(kind: String, payload: Dictionary) -> void:
	match kind:
		"replicator":
			_toggle_panel(_galley_panel)
		"console":
			_toggle_panel(_console_panel)
		"transporter":
			_toggle_panel(_planet_panel)
		"npc":
			var preset: Dictionary = payload.get("preset", {})
			var nm := String(preset.get("name", "Starfleet Officer"))
			var pname := String(world.current_planet.get("name", "this world"))
			var tips := [
				"%s: \"Sensors detect rich mineral veins in the cave system just East of our outpost. Switch to your Tricorder [4] to catalog them!\"",
				"%s: \"Welcome to %s! Scan alien flora and wildlife with your Tricorder [4] to unlock rare building materials in the Replicator.\"",
				"%s: \"Watch your step down in the deep caverns — our survey team picked up ancient vault architecture below y=30!\"",
				"%s: \"Stop by the Replicator Alcove [E] for a hot Earl Grey or Klingon Raktajino before heading underground!\"",
			]
			var idx := absi(hash(nm + pname) + Time.get_ticks_msec() / 4000) % tips.size()
			var txt := String(tips[idx])
			if txt.count("%s") == 2:
				_show_toast(txt % [nm, pname])
			else:
				_show_toast(txt % nm)


func _on_tricorder_telemetry(info: Dictionary) -> void:
	if _tri_panel == null:
		return
	if info.is_empty():
		_tri_panel.visible = false
		return
	_tri_panel.visible = true
	_tri_title.text = String(info.get("name", "Unknown"))
	_tri_meta.text = "%s  |  ERA: %s" % [String(info.get("category", "")), String(info.get("era", "ALL"))]
	var scanned := bool(info.get("scanned", false))
	var prog := float(info.get("progress", 0.0))
	if scanned:
		_tri_status.text = "ALREADY CATALOGED IN CODEX [LOCKED ✓]"
		_tri_status.add_theme_color_override("font_color", Color("#4ade80"))
	elif prog > 0.01:
		_tri_status.text = "SCANNING... %d%%" % int(round(prog * 100.0))
		_tri_status.add_theme_color_override("font_color", Color("#38bdf8"))
	else:
		_tri_status.text = "UNSCANNED SPECIMEN — HOLD [LMB] TO SCAN"
		_tri_status.add_theme_color_override("font_color", Color("#fbbf24"))
	_tri_desc.text = String(info.get("desc", ""))
	var rew := String(info.get("unlock_reward", ""))
	if rew != "":
		_tri_reward.visible = true
		_tri_reward.text = "REPLICATOR UNLOCK: %s%s" % [rew, " (Unlocked)" if scanned else ""]
	else:
		_tri_reward.visible = false
	_tri_bar.value = prog * 100.0


func _refresh_buffs_label() -> void:
	if _hud_buffs == null:
		return
	if GameState.active_buffs.is_empty():
		_hud_buffs.visible = false
		return
	var parts: Array[String] = []
	for bid in GameState.active_buffs.keys():
		var b: Dictionary = GameState.active_buffs[bid]
		var sec := int(ceil(float(b["remaining"])))
		parts.append("%s (%s %d:%02d)" % [String(b["name"]), String(b["tag"]), sec / 60, sec % 60])
	_hud_buffs.visible = true
	_hud_buffs.text = "ACTIVE REPLICATOR BUFFS:  " + "   |   ".join(parts)


func _refresh_hud() -> void:
	if _hud_mode == null or player == null:
		return
	var mode_names := {
		PlayerController.ToolMode.HANDS: "1: BARE HANDS",
		PlayerController.ToolMode.PHASER: "2: TYPE-II PHASER",
		PlayerController.ToolMode.MICRO_CHISEL: "3: 1/8 MICRO-CHISEL",
		PlayerController.ToolMode.CARVED_STAMP: "4: 1/8 PATTERN STAMP",
		PlayerController.ToolMode.TRICORDER: "5: MARK IX TRICORDER",
		PlayerController.ToolMode.PLASMA_SHAPER: "6: 3x3 PLASMA SHAPER",
		PlayerController.ToolMode.HYDRO_SIPHON: "7: HYDRO-SIPHON",
	}
	var mode_str := String(mode_names.get(player.tool_mode, "1: BARE HANDS"))
	var blk_name := String(AssetCatalog.blocks_by_id.get(player.selected_block_id, {}).get("name", player.selected_block_id))
	var pat_name := String(PatternBuffer.patterns_by_id.get(player.selected_pattern_id, {}).get("name", player.selected_pattern_id))
	var extra := ""
	if player.tool_mode == PlayerController.ToolMode.HYDRO_SIPHON:
		var lname := String(AssetCatalog.blocks_by_id.get(player.siphon_liquid_id, {}).get("name", player.siphon_liquid_id))
		extra = "  |  Tank: %s" % lname
	_hud_mode.text = "TOOL: %s%s  |  Mat: %s  |  Pattern: %s (Ori %d/48%s)  |  Beacon [L]: %s" % [
		mode_str, extra, blk_name, pat_name, player.get_effective_orientation(),
		" MIR" if player.stamp_mirrored else "",
		"ON" if player.beacon_on else "OFF"
	]
	for i in range(_toolbelt_btns.size()):
		var slot_id := i + 1
		var b := _toolbelt_btns[i]
		if slot_id == player.tool_mode:
			b.add_theme_color_override("font_color", Color("#fde047"))
			b.modulate = Color(1.18, 1.15, 1.0, 1.0)
		else:
			b.add_theme_color_override("font_color", Color("#cbd5e1"))
			b.modulate = Color(0.82, 0.86, 0.92, 0.92)


func _make_lcars_box(border_hex: String = "#f59e0b") -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.13, 0.88)
	sb.border_color = Color(border_hex)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	return sb


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	# Full-screen translucent underwater tint overlay (hidden unless camera is submerged!)
	_underwater_tint = ColorRect.new()
	_underwater_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_underwater_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_underwater_tint.color = Color(0.04, 0.32, 0.55, 0.30)
	_underwater_tint.visible = false
	canvas.add_child(_underwater_tint)

	_underwater_lbl = Label.new()
	_underwater_lbl.position = Vector2(440, 146)
	_underwater_lbl.size = Vector2(720, 28)
	_underwater_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_underwater_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	_underwater_lbl.add_theme_font_size_override("font_size", 14)
	_underwater_lbl.visible = false
	canvas.add_child(_underwater_lbl)

	var lcars_box := _make_lcars_box("#f59e0b")
	var cyan_box := _make_lcars_box("#38bdf8")

	# Top Bar
	var top_p := PanelContainer.new()
	top_p.position = Vector2(14, 12)
	top_p.size = Vector2(1170, 64)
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

	# Quick Top-Right Buttons (Planets / Replicator / Survey Codex / Character Creator)
	var btn_bar := HBoxContainer.new()
	btn_bar.position = Vector2(1196, 16)
	btn_bar.size = Vector2(390, 44)
	canvas.add_child(btn_bar)
	for pair in [["[P] Planets", "planet"], ["[B] Replicator", "rep"], ["[J] Codex", "codex"], ["[C] Creator", "char"]]:
		var b := Button.new()
		b.text = String(pair[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var action := String(pair[1])
		b.pressed.connect(func() -> void:
			if action == "planet": _toggle_panel(_planet_panel)
			elif action == "rep": _toggle_panel(_replicator_panel)
			elif action == "codex": _toggle_panel(_codex_panel)
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				get_tree().change_scene_to_file("res://scenes/character_creator/character_creator.tscn")
		)
		btn_bar.add_child(b)

	# Active Cozy Buffs Bar (directly under Top LCARS bar)
	_hud_buffs = Label.new()
	_hud_buffs.position = Vector2(20, 80)
	_hud_buffs.size = Vector2(1200, 24)
	_hud_buffs.add_theme_color_override("font_color", Color("#4ade80"))
	_hud_buffs.add_theme_font_size_override("font_size", 13)
	_hud_buffs.visible = false
	canvas.add_child(_hud_buffs)

	# Center Reticle
	var ret := Label.new()
	ret.text = "+"
	ret.add_theme_color_override("font_color", Color(0.45, 0.92, 1.0, 0.90))
	ret.add_theme_font_size_override("font_size", 26)
	ret.set_anchors_preset(Control.PRESET_CENTER)
	ret.offset_left = -10; ret.offset_top = -18; ret.offset_right = 10; ret.offset_bottom = 18
	canvas.add_child(ret)

	# LCARS Excavation Progress Bar
	_dig_bar_box = VBoxContainer.new()
	_dig_bar_box.set_anchors_preset(Control.PRESET_CENTER)
	_dig_bar_box.offset_left = -110; _dig_bar_box.offset_top = 24
	_dig_bar_box.offset_right = 110; _dig_bar_box.offset_bottom = 64
	_dig_bar_box.visible = false
	canvas.add_child(_dig_bar_box)

	_dig_label = Label.new()
	_dig_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dig_label.add_theme_color_override("font_color", Color("#fbbf24"))
	_dig_label.add_theme_font_size_override("font_size", 11)
	_dig_bar_box.add_child(_dig_label)

	_dig_bar = ProgressBar.new()
	_dig_bar.min_value = 0.0; _dig_bar.max_value = 100.0; _dig_bar.show_percentage = false
	_dig_bar.custom_minimum_size = Vector2(220, 10)
	var fill_sb := StyleBoxFlat.new(); fill_sb.bg_color = Color("#f59e0b"); fill_sb.set_corner_radius_all(4)
	var bg_sb := StyleBoxFlat.new(); bg_sb.bg_color = Color(0.05, 0.08, 0.13, 0.85); bg_sb.border_color = Color("#38bdf8"); bg_sb.set_border_width_all(1); bg_sb.set_corner_radius_all(4)
	_dig_bar.add_theme_stylebox_override("fill", fill_sb)
	_dig_bar.add_theme_stylebox_override("background", bg_sb)
	_dig_bar_box.add_child(_dig_bar)

	# Live LCARS Tricorder Readout Card (right side of screen in Mode 4!)
	_tri_panel = PanelContainer.new()
	_tri_panel.position = Vector2(1170, 220)
	_tri_panel.size = Vector2(410, 230)
	_tri_panel.add_theme_stylebox_override("panel", cyan_box)
	_tri_panel.visible = false
	canvas.add_child(_tri_panel)

	var tri_vb := VBoxContainer.new()
	_tri_panel.add_child(tri_vb)
	var tri_hdr := Label.new()
	tri_hdr.text = "MARK IX TRICORDER // SENSOR LOCK"
	tri_hdr.add_theme_color_override("font_color", Color("#38bdf8"))
	tri_hdr.add_theme_font_size_override("font_size", 12)
	tri_vb.add_child(tri_hdr)

	_tri_title = Label.new()
	_tri_title.add_theme_color_override("font_color", Color("#f8fafc"))
	_tri_title.add_theme_font_size_override("font_size", 18)
	tri_vb.add_child(_tri_title)

	_tri_meta = Label.new()
	_tri_meta.add_theme_color_override("font_color", Color("#94a3b8"))
	_tri_meta.add_theme_font_size_override("font_size", 12)
	tri_vb.add_child(_tri_meta)

	_tri_status = Label.new()
	_tri_status.add_theme_font_size_override("font_size", 13)
	tri_vb.add_child(_tri_status)

	_tri_bar = ProgressBar.new()
	_tri_bar.min_value = 0.0; _tri_bar.max_value = 100.0; _tri_bar.show_percentage = false
	_tri_bar.custom_minimum_size = Vector2(360, 12)
	var tri_fill := StyleBoxFlat.new(); tri_fill.bg_color = Color("#38bdf8"); tri_fill.set_corner_radius_all(4)
	_tri_bar.add_theme_stylebox_override("fill", tri_fill)
	_tri_bar.add_theme_stylebox_override("background", bg_sb)
	tri_vb.add_child(_tri_bar)

	_tri_reward = Label.new()
	_tri_reward.add_theme_color_override("font_color", Color("#fde047"))
	_tri_reward.add_theme_font_size_override("font_size", 13)
	tri_vb.add_child(_tri_reward)

	_tri_desc = Label.new()
	_tri_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tri_desc.add_theme_color_override("font_color", Color("#cbd5e1"))
	_tri_desc.add_theme_font_size_override("font_size", 12)
	tri_vb.add_child(_tri_desc)

	# Toast Notification
	_hud_toast = Label.new()
	_hud_toast.position = Vector2(280, 108)
	_hud_toast.size = Vector2(1040, 34)
	_hud_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_toast.add_theme_color_override("font_color", Color("#fde047"))
	_hud_toast.add_theme_font_size_override("font_size", 16)
	canvas.add_child(_hud_toast)

	# Floating [E] Interaction Prompt
	_hud_interact = Label.new()
	_hud_interact.position = Vector2(440, 752)
	_hud_interact.size = Vector2(720, 32)
	_hud_interact.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_interact.add_theme_color_override("font_color", Color("#38bdf8"))
	_hud_interact.add_theme_font_size_override("font_size", 17)
	_hud_interact.visible = false
	canvas.add_child(_hud_interact)

	# 7-Slot Starfleet Explorer Toolbelt Hotbar ([1]-[7])
	var belt_p := PanelContainer.new()
	belt_p.position = Vector2(210, 790)
	belt_p.size = Vector2(1180, 48)
	belt_p.add_theme_stylebox_override("panel", cyan_box)
	canvas.add_child(belt_p)
	var belt_hb := HBoxContainer.new()
	belt_p.add_child(belt_hb)
	_toolbelt_btns.clear()
	var belt_defs := [
		["[1] Hands", PlayerController.ToolMode.HANDS],
		["[2] Phaser", PlayerController.ToolMode.PHASER],
		["[3] 1/8 Chisel", PlayerController.ToolMode.MICRO_CHISEL],
		["[4] Stamper", PlayerController.ToolMode.CARVED_STAMP],
		["[5] Tricorder", PlayerController.ToolMode.TRICORDER],
		["[6] 3x3 Shaper", PlayerController.ToolMode.PLASMA_SHAPER],
		["[7] Hydro-Siphon", PlayerController.ToolMode.HYDRO_SIPHON],
	]
	for bd in belt_defs:
		var tb := Button.new()
		tb.text = String(bd[0])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.focus_mode = Control.FOCUS_NONE
		var mode_val := int(bd[1])
		tb.pressed.connect(func() -> void:
			player._select_tool_mode(mode_val)
		)
		belt_hb.add_child(tb)
		_toolbelt_btns.append(tb)

	# Bottom Hotkey Legend
	var bot_p := PanelContainer.new()
	bot_p.position = Vector2(14, 846)
	bot_p.size = Vector2(1572, 42)
	bot_p.add_theme_stylebox_override("panel", lcars_box)
	canvas.add_child(bot_p)
	var bl := Label.new()
	bl.text = "WASD/Shift/Space/Ctrl: Move/Swim | F: Jetpack | L: Beacon | H: Beam Home | V: 1st/3rd | 1-7: Toolbelt (Hands/Phaser/Chisel/Stamp/Tricorder/3x3/Siphon) | E: Interact | J: Codex | B: Replicator | P: Planets"
	bl.add_theme_color_override("font_color", Color("#e2e8f0"))
	bl.add_theme_font_size_override("font_size", 12)
	bot_p.add_child(bl)

	# =========================================================================
	# 1. LCARS REPLICATOR PANEL (118 Blocks with Scan-Unlocks + 48+ Patterns)
	# =========================================================================
	_replicator_panel = PanelContainer.new()
	_replicator_panel.position = Vector2(180, 106)
	_replicator_panel.size = Vector2(1240, 690)
	_replicator_panel.add_theme_stylebox_override("panel", lcars_box)
	_replicator_panel.visible = false
	canvas.add_child(_replicator_panel)

	var rvb := VBoxContainer.new()
	_replicator_panel.add_child(rvb)
	var rhb := HBoxContainer.new()
	rvb.add_child(rhb)
	var rtitle := Label.new()
	rtitle.text = "LCARS REPLICATOR // 118 PBR BLOCKS & 1/8 PATTERN BUFFER"
	rtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtitle.add_theme_color_override("font_color", Color("#fbbf24"))
	rtitle.add_theme_font_size_override("font_size", 17)
	rhb.add_child(rtitle)

	_rep_creative_chk = CheckBox.new()
	_rep_creative_chk.text = "Creative Mode (Unlock All 118)"
	_rep_creative_chk.button_pressed = GameState.creative_unlock_all
	_rep_creative_chk.toggled.connect(func(on: bool) -> void:
		GameState.set_creative_unlock_all(on)
		_show_toast("Creative Replicator Mode: %s" % ("ALL 118 MATERIALS UNLOCKED" if on else "Tricorder Scan-Unlock Progression Active"))
	)
	rhb.add_child(_rep_creative_chk)

	_rep_as_accent = CheckBox.new()
	_rep_as_accent.text = "Assign as Accent"
	rhb.add_child(_rep_as_accent)

	var rclose := Button.new()
	rclose.text = "Close [B]"
	rclose.pressed.connect(_close_all_panels)
	rhb.add_child(rclose)

	_rep_unlock_lbl = Label.new()
	_rep_unlock_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	_rep_unlock_lbl.add_theme_font_size_override("font_size", 13)
	rvb.add_child(_rep_unlock_lbl)

	var rcols := HBoxContainer.new()
	rcols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvb.add_child(rcols)

	_rep_blocks_list = ItemList.new()
	_rep_blocks_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rep_blocks_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rep_blocks_list.item_selected.connect(func(idx: int) -> void:
		var b: Dictionary = AssetCatalog.blocks[idx]
		var bid := String(b["id"])
		if not GameState.is_block_unlocked(bid):
			_show_toast("LOCKED: Scan '%s' (or native wildlife) with your Tricorder [5] to unlock — or toggle Creative Mode!" % String(b["name"]))
			return
		player.select_block(bid, _rep_as_accent.button_pressed)
		_show_toast("Replicator selected: " + String(b["name"]))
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
	_refresh_replicator_blocks()
	_refresh_pattern_list()

	# =========================================================================
	# 2. TRANSPORTER COORDINATES PANEL (Saved Waypoints + 57 Planets)
	# =========================================================================
	_planet_panel = PanelContainer.new()
	_planet_panel.position = Vector2(200, 106)
	_planet_panel.size = Vector2(1200, 690)
	_planet_panel.add_theme_stylebox_override("panel", cyan_box)
	_planet_panel.visible = false
	canvas.add_child(_planet_panel)

	var pvb := VBoxContainer.new()
	_planet_panel.add_child(pvb)
	var phb := HBoxContainer.new()
	pvb.add_child(phb)
	var ptitle := Label.new()
	ptitle.text = "TRANSPORTER COORDINATES // 57 STAR TREK WORLDS & PERSONAL WAYPOINTS"
	ptitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ptitle.add_theme_color_override("font_color", Color("#38bdf8"))
	ptitle.add_theme_font_size_override("font_size", 17)
	phb.add_child(ptitle)
	var pclose := Button.new()
	pclose.text = "Close [P]"
	pclose.pressed.connect(_close_all_panels)
	phb.add_child(pclose)

	var pcols := HBoxContainer.new()
	pcols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pvb.add_child(pcols)

	# Left Column: Personal Saved Transporter Beacons / Waypoints
	var wp_box := VBoxContainer.new()
	wp_box.custom_minimum_size = Vector2(390, 0)
	pcols.add_child(wp_box)
	var wp_lbl := Label.new()
	wp_lbl.text = "SAVED TRANSPORTER WAYPOINTS (Click to Beam)"
	wp_lbl.add_theme_color_override("font_color", Color("#fbbf24"))
	wp_lbl.add_theme_font_size_override("font_size", 13)
	wp_box.add_child(wp_lbl)

	_waypoint_list = ItemList.new()
	_waypoint_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_waypoint_list.item_selected.connect(func(idx: int) -> void:
		if idx < 0 or idx >= GameState.waypoints.size():
			return
		var wp: Dictionary = GameState.waypoints[idx]
		var pid := String(wp["planet_id"])
		var arr: Array = wp["pos"]
		var dest := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		_close_all_panels()
		if GameState.current_planet_id != pid:
			world.beam_to_planet(pid)
		player.position = dest
		player.velocity = Vector3.ZERO
		_show_toast("Site-to-Site Transport complete: '%s'" % String(wp["name"]))
	)
	wp_box.add_child(_waypoint_list)

	var wp_btns := HBoxContainer.new()
	wp_box.add_child(wp_btns)
	var wp_quick := Button.new()
	wp_quick.text = "+ Bookmark Here"
	wp_quick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wp_quick.pressed.connect(func() -> void:
		var pname := String(world.current_planet.get("name", "World")).split(" ")[0]
		var label := "%s (%.0f, %.0f, %.0f)" % [pname, player.position.x, player.position.y, player.position.z]
		GameState.add_waypoint(label, GameState.current_planet_id, player.position)
		_show_toast("Saved Transporter Waypoint: " + label)
	)
	wp_btns.add_child(wp_quick)

	var wp_del := Button.new()
	wp_del.text = "Remove Selected"
	wp_del.pressed.connect(func() -> void:
		var sel := _waypoint_list.get_selected_items()
		if sel.size() > 0:
			GameState.remove_waypoint(sel[0])
	)
	wp_btns.add_child(wp_del)

	# Right Column: All 57 Star Trek Planets
	var pl_box := VBoxContainer.new()
	pl_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pcols.add_child(pl_box)
	var pl_lbl := Label.new()
	pl_lbl.text = "GALACTIC PLANETARY ARCHIVE (57 WORLDS — [✓] Explored)"
	pl_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	pl_lbl.add_theme_font_size_override("font_size", 13)
	pl_box.add_child(pl_lbl)

	_planet_list = ItemList.new()
	_planet_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_planet_list.item_selected.connect(func(idx: int) -> void:
		var pid := String(AssetCatalog.planets[idx]["id"])
		_close_all_panels()
		world.beam_to_planet(pid)
	)
	pl_box.add_child(_planet_list)
	_refresh_planet_list()
	_refresh_waypoints_list()

	# =========================================================================
	# 3. LCARS PLANETARY SURVEY CODEX PANEL ([J])
	# =========================================================================
	_codex_panel = PanelContainer.new()
	_codex_panel.position = Vector2(180, 106)
	_codex_panel.size = Vector2(1240, 690)
	_codex_panel.add_theme_stylebox_override("panel", cyan_box)
	_codex_panel.visible = false
	canvas.add_child(_codex_panel)

	var cvb := VBoxContainer.new()
	_codex_panel.add_child(cvb)
	var chb := HBoxContainer.new()
	cvb.add_child(chb)
	var ctitle := Label.new()
	ctitle.text = "STARFLEET SCIENCE DATABASE // PLANETARY SURVEY CODEX"
	ctitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctitle.add_theme_color_override("font_color", Color("#38bdf8"))
	ctitle.add_theme_font_size_override("font_size", 17)
	chb.add_child(ctitle)
	var cclose := Button.new()
	cclose.text = "Close [J]"
	cclose.pressed.connect(_close_all_panels)
	chb.add_child(cclose)

	_codex_summary = Label.new()
	_codex_summary.add_theme_color_override("font_color", Color("#fbbf24"))
	_codex_summary.add_theme_font_size_override("font_size", 14)
	cvb.add_child(_codex_summary)

	var ccols := HBoxContainer.new()
	ccols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cvb.add_child(ccols)

	_codex_creatures_list = ItemList.new()
	_codex_creatures_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codex_creatures_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_codex_creatures_list.item_selected.connect(func(idx: int) -> void:
		var c: Dictionary = AssetCatalog.creatures[idx]
		var cid := String(c["id"])
		var habs := ", ".join(c.get("habitat_planets", []))
		var rew := String(c.get("scan_unlock_block", ""))
		var rname := String(AssetCatalog.blocks_by_id.get(rew, {}).get("name", rew))
		var status := "CATALOGED" if GameState.scanned_creatures.has(cid) else "UNSCANNED — Use Tricorder [4]"
		_codex_lore_lbl.text = "%s (%s) — %s\nHabitats: %s  |  Replicator Unlock: %s\n%s" % [
			String(c["name"]), String(c["era"]), status, habs, rname, String(c.get("description", ""))
		]
	)
	ccols.add_child(_codex_creatures_list)

	_codex_materials_list = ItemList.new()
	_codex_materials_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_codex_materials_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_codex_materials_list.item_selected.connect(func(idx: int) -> void:
		if idx < 0 or idx >= _codex_mat_refs.size():
			return
		var b: Dictionary = _codex_mat_refs[idx]
		var bid := String(b["id"])
		var st := "UNLOCKED IN REPLICATOR" if GameState.unlocked_blocks.has(bid) else "LOCKED — Scan in the world or caves with Tricorder [4]"
		_codex_lore_lbl.text = "%s [%s | %s] — %s\n%s" % [
			String(b["name"]), String(b["category"]).to_upper(), String(b["era"]), st, String(b.get("description", "Exotic Star Trek material."))
		]
	)
	ccols.add_child(_codex_materials_list)

	_codex_lore_lbl = Label.new()
	_codex_lore_lbl.custom_minimum_size = Vector2(0, 74)
	_codex_lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_codex_lore_lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
	_codex_lore_lbl.add_theme_font_size_override("font_size", 14)
	cvb.add_child(_codex_lore_lbl)

	# =========================================================================
	# 4. INTERACTIVE REPLICATOR ALCOVE / GALLEY PANEL ([E] on Replicator!)
	# =========================================================================
	_galley_panel = PanelContainer.new()
	_galley_panel.position = Vector2(420, 170)
	_galley_panel.size = Vector2(760, 500)
	_galley_panel.add_theme_stylebox_override("panel", lcars_box)
	_galley_panel.visible = false
	canvas.add_child(_galley_panel)

	var gvb := VBoxContainer.new()
	_galley_panel.add_child(gvb)
	var ghb := HBoxContainer.new()
	gvb.add_child(ghb)
	var gtitle := Label.new()
	gtitle.text = "STARFLEET FOOD & BEVERAGE REPLICATOR // COZY EXPLORATION BUFFS"
	gtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gtitle.add_theme_color_override("font_color", Color("#fbbf24"))
	gtitle.add_theme_font_size_override("font_size", 16)
	ghb.add_child(gtitle)
	var gclose := Button.new()
	gclose.text = "Close"
	gclose.pressed.connect(_close_all_panels)
	ghb.add_child(gclose)

	var gsub := Label.new()
	gsub.text = "Order a Star Trek classic from your outpost Replicator Alcove for a 3-minute exploration boost:"
	gsub.add_theme_color_override("font_color", Color("#cbd5e1"))
	gvb.add_child(gsub)

	for item in GameState.REPLICATOR_MENU:
		var bid := String(item["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 62)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "  %s  [%s]\n  %s" % [String(item["name"]), String(item["tag"]), String(item["desc"])]
		btn.pressed.connect(func() -> void:
			GameState.activate_replicator_buff(bid)
			_show_toast("Replicator materialized: %s (%s for 3:00!)" % [String(item["name"]), String(item["tag"])])
			_close_all_panels()
		)
		gvb.add_child(btn)

	# =========================================================================
	# 5. INTERACTIVE LCARS PLANETARY CONSOLE PANEL ([E] on LCARS Console!)
	# =========================================================================
	_console_panel = PanelContainer.new()
	_console_panel.position = Vector2(440, 210)
	_console_panel.size = Vector2(720, 410)
	_console_panel.add_theme_stylebox_override("panel", cyan_box)
	_console_panel.visible = false
	canvas.add_child(_console_panel)

	var lvb := VBoxContainer.new()
	_console_panel.add_child(lvb)
	var lhb := HBoxContainer.new()
	lvb.add_child(lhb)
	var ltitle := Label.new()
	ltitle.text = "LCARS PLANETARY OPERATIONS CONSOLE"
	ltitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ltitle.add_theme_color_override("font_color", Color("#38bdf8"))
	ltitle.add_theme_font_size_override("font_size", 16)
	lhb.add_child(ltitle)
	var lclose := Button.new()
	lclose.text = "Close"
	lclose.pressed.connect(_close_all_panels)
	lhb.add_child(lclose)

	var time_lbl := Label.new()
	time_lbl.text = "LOCAL SOLAR ILLUMINATION CONTROL:"
	time_lbl.add_theme_color_override("font_color", Color("#fbbf24"))
	lvb.add_child(time_lbl)

	var time_row := HBoxContainer.new()
	lvb.add_child(time_row)
	for preset_t in [["Dawn (06:30)", 0.27], ["High Noon (12:00)", 0.50], ["Golden Dusk (18:15)", 0.76], ["Starlit Night (00:00)", 0.02]]:
		var tb := Button.new()
		tb.text = String(preset_t[0])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tv := float(preset_t[1])
		tb.pressed.connect(func() -> void:
			world.time_of_day = tv
			_show_toast("Adjusted planetary solar phase: " + String(preset_t[0]))
		)
		time_row.add_child(tb)

	_console_freeze_chk = CheckBox.new()
	_console_freeze_chk.text = "Freeze Day/Night Sky Cycle at Current Lighting"
	_console_freeze_chk.toggled.connect(func(on: bool) -> void:
		world.time_frozen = on
		_show_toast("Planetary time cycle: %s" % ("PAUSED" if on else "RUNNING"))
	)
	lvb.add_child(_console_freeze_chk)

	var sep := HSeparator.new()
	lvb.add_child(sep)

	var wp_hdr := Label.new()
	wp_hdr.text = "SAVE PERSONAL TRANSPORTER WAYPOINT AT CURRENT POSITION:"
	wp_hdr.add_theme_color_override("font_color", Color("#fbbf24"))
	lvb.add_child(wp_hdr)

	var wp_row := HBoxContainer.new()
	lvb.add_child(wp_row)
	_console_wp_name = LineEdit.new()
	_console_wp_name.placeholder_text = "e.g., Deep Dilithium Cavern, Iconian Vault, Mountain Quarters..."
	_console_wp_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wp_row.add_child(_console_wp_name)

	var wp_save := Button.new()
	wp_save.text = "Save Beacon"
	wp_save.pressed.connect(func() -> void:
		var wp := GameState.add_waypoint(_console_wp_name.text, GameState.current_planet_id, player.position)
		_console_wp_name.text = ""
		_show_toast("Transporter Waypoint saved: '%s' (Access via [P] or any Transporter Pad!)" % String(wp["name"]))
		_close_all_panels()
	)
	wp_row.add_child(wp_save)


func _refresh_replicator_blocks() -> void:
	if _rep_blocks_list == null:
		return
	_rep_blocks_list.clear()
	var counts := GameState.get_scannable_block_counts()
	if _rep_unlock_lbl != null:
		_rep_unlock_lbl.text = "Exotic Tricorder Unlocks: %d / %d   |   Switch to Tricorder [5] to scan alien flora, deep cave ores & wildlife!" % [
			int(counts["unlocked"]), int(counts["total"])
		]
	if _rep_creative_chk != null:
		_rep_creative_chk.set_pressed_no_signal(GameState.creative_unlock_all)

	for b in AssetCatalog.blocks:
		var bid := String(b["id"])
		var unlocked := GameState.is_block_unlocked(bid)
		var tag := String(b["category"]).to_upper()
		if unlocked:
			var star := " [EXOTIC]" if bool(b.get("scannable_unlock", false)) else ""
			_rep_blocks_list.add_item("[%s] %s%s" % [tag, String(b["name"]), star])
		else:
			var idx := _rep_blocks_list.add_item("[LOCKED - SCAN WITH 4] %s" % String(b["name"]))
			_rep_blocks_list.set_item_custom_fg_color(idx, Color("#64748b"))


func _refresh_pattern_list() -> void:
	if _rep_patterns_list == null:
		return
	_rep_patterns_list.clear()
	for p in PatternBuffer.patterns:
		_rep_patterns_list.add_item("[%s] %s" % [String(p.get("category", "carved")).to_upper(), String(p["name"])])


func _refresh_planet_list() -> void:
	if _planet_list == null:
		return
	_planet_list.clear()
	for pl in AssetCatalog.planets:
		var pid := String(pl["id"])
		var env_c: Dictionary = pl["environment"]
		var mark := "[OK] " if GameState.visited_planets.has(pid) else ""
		_planet_list.add_item("%s[%s | %s] %s (%.2fg) — %s" % [
			mark, String(pl["era"]), String(pl["quadrant"]), String(pl["name"]), float(env_c["gravity_g"]), String(pl["biome_type"])
		])


func _refresh_waypoints_list() -> void:
	if _waypoint_list == null:
		return
	_waypoint_list.clear()
	for wp in GameState.waypoints:
		var pid := String(wp["planet_id"])
		var pname := String(AssetCatalog.planets_by_id.get(pid, {}).get("name", pid)).split(" ")[0]
		var arr: Array = wp["pos"]
		_waypoint_list.add_item("%s — %s (%.0f, %.0f, %.0f)" % [
			String(wp["name"]), pname, float(arr[0]), float(arr[1]), float(arr[2])
		])


func _refresh_codex_panel() -> void:
	if _codex_creatures_list == null:
		return
	var counts := GameState.get_scannable_block_counts()
	_codex_summary.text = "Wildlife Scanned: %d / %d   |   Exotic Materials Unlocked: %d / %d   |   Worlds Explored: %d / %d" % [
		GameState.scanned_creatures.size(), AssetCatalog.creatures.size(),
		int(counts["unlocked"]), int(counts["total"]),
		GameState.visited_planets.size(), AssetCatalog.planets.size()
	]

	_codex_creatures_list.clear()
	for c in AssetCatalog.creatures:
		var cid := String(c["id"])
		if GameState.scanned_creatures.has(cid):
			var idx := _codex_creatures_list.add_item("[SCANNED] %s (%s)" % [String(c["name"]), String(c["era"])])
			_codex_creatures_list.set_item_custom_fg_color(idx, Color("#4ade80"))
		else:
			var idx := _codex_creatures_list.add_item("[???] %s — Habitat: %s" % [String(c["name"]), ", ".join(c.get("habitat_planets", []))])
			_codex_creatures_list.set_item_custom_fg_color(idx, Color("#94a3b8"))

	_codex_materials_list.clear()
	_codex_mat_refs.clear()
	for b in AssetCatalog.blocks:
		if not bool(b.get("scannable_unlock", false)):
			continue
		_codex_mat_refs.append(b)
		var bid := String(b["id"])
		if GameState.unlocked_blocks.has(bid):
			var idx := _codex_materials_list.add_item("[UNLOCKED] %s" % String(b["name"]))
			_codex_materials_list.set_item_custom_fg_color(idx, Color("#fbbf24"))
		else:
			var idx := _codex_materials_list.add_item("[LOCKED] %s (%s)" % [String(b["name"]), String(b["category"]).to_upper()])
			_codex_materials_list.set_item_custom_fg_color(idx, Color("#64748b"))

	_codex_lore_lbl.text = "Select any creature or exotic material above to inspect canonical Star Trek survey data and unlock locations."
