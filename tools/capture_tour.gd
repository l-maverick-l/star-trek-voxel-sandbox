extends Node
## Automated live-renderer Forward+ Screenshot Tour for Star Trek Voxel Sandbox.
## Captures 6 diverse views across multiple planets, times of day, and perspectives.

const OUT_DIR := "C:/Users/lmave/.gemini/antigravity/brain/ed40f2dc-9278-4773-b0b6-dbbc80204073"

var _root_scene: Node3D
var _world: VoxelWorld
var _player: PlayerController


func _ready() -> void:
	# Wait 1 frame for autoloads
	await get_tree().process_frame
	var packed: PackedScene = load("res://scenes/world/planet_world.tscn")
	_root_scene = packed.instantiate() as Node3D
	get_tree().root.add_child(_root_scene)
	await get_tree().process_frame
	await get_tree().process_frame

	_world = _root_scene.get_node("VoxelWorld") as VoxelWorld
	_player = _root_scene.get_node("Player") as PlayerController
	_player.set_ui_open(true) # freeze physics drift while posing camera shots
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Build a few extra 1/8 carved showcase pieces near the outpost for great framing
	await _take_shot(
		"earth", 0.36, false,
		Vector3(3.5, 13.8, 9.2), Vector3(-0.8, 18.5, -14.0),
		"shot_01_earth_outpost_fp.png"
	)

	await _take_shot(
		"andoria", 0.40, true,
		Vector3(4.5, 13.2, 6.2), Vector3(-18.0, 26.0, -24.0),
		"shot_02_andoria_ringed_giant.png"
	)

	await _take_shot(
		"bajor", 0.69, false,
		Vector3(5.8, 14.0, 8.6), Vector3(-12.0, 24.0, -20.0),
		"shot_03_bajor_ds9_golden_hour.png"
	)

	await _take_shot(
		"borg_unicomplex", 0.90, false,
		Vector3(4.2, 13.8, 8.8), Vector3(-14.0, 25.0, -22.0),
		"shot_04_borg_unicomplex_night.png"
	)

	# On Qo'noS, also chisel a live 1/8 block right in front of the camera so the detail pops!
	_world.beam_to_planet("qonos")
	_world.set_macro_block(Vector3i(3, 12, 6), "klingon_bulkhead")
	for sx in range(2, 6):
		for sy in range(2, 6):
			_world.chisel_micro_voxel(Vector3i(3, 12, 6), Vector3i(sx, sy, 0), 0, true, "sf_lcars_amber")
			_world.chisel_micro_voxel(Vector3i(3, 12, 6), Vector3i(sx, sy, 7), 0, true, "sf_lcars_amber")
	_world.set_carved_pattern(Vector3i(5, 12, 5), "klingon_rib_spiked", "klingon_bulkhead", "sf_impulse_red", 0)
	await _take_shot(
		"", 0.64, false,
		Vector3(2.2, 13.3, 8.6), Vector3(1.5, 19.5, -14.0),
		"shot_05_qonos_praxis_chisel.png"
	)

	await _take_shot(
		"risa", 0.44, false,
		Vector3(12.0, 24.5, 18.0), Vector3(-14.0, 15.0, -18.0),
		"shot_06_risa_aerial_jetpack.png"
	)

	print("SCREENSHOT_TOUR_COMPLETE")
	get_tree().quit(0)


func _take_shot(planet_id: String, tod: float, show_3rd_person: bool, pos: Vector3, look_target: Vector3, filename: String) -> void:
	if planet_id != "":
		_world.beam_to_planet(planet_id)
	_world.time_of_day = tod
	_world.day_speed = 0.0 # hold exact lighting time for crisp capture
	_world.update_player_position(pos)

	# Stream all nearby chunks immediately so terrain extends cleanly to the horizon
	for _step in range(30):
		await get_tree().process_frame

	_player.position = pos
	_player.third_person = show_3rd_person
	_player._avatar.visible = show_3rd_person

	if show_3rd_person:
		# Place avatar standing cleanly on outpost deck & frame 3rd-person over the shoulder toward the giant sky!
		_player.position = Vector3(3.2, 12.02, 4.6)
		_player.rotation.y = 0.45
		_player._camera.global_position = Vector3(5.6, 13.7, 7.6)
		_player._camera.look_at(Vector3(-12.0, 22.0, -18.0), Vector3.UP)
	else:
		_player._camera.global_position = pos
		_player._camera.look_at(look_target, Vector3.UP)

	# Let Volumetric Fog, SSAO, and shadow cascades converge cleanly
	for _f in range(10):
		await get_tree().process_frame

	var img := get_viewport().get_texture().get_image()
	var full_path := OUT_DIR + "/" + filename
	img.save_png(full_path)
	print("SAVED_SHOT: " + full_path)
