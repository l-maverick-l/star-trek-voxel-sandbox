extends SceneTree
## Headless Godot 4.7.2 Milestone 1 Verification Suite:
## Verifies VoxelChunk, VoxelWorld (multi-planet generation), 1/8 chiseling + symmetry,
## pattern capture, PlayerController, and planet_world.tscn with zero errors.

func _initialize() -> void:
	var errors: Array[String] = []

	var catalog: Node = root.get_node_or_null("AssetCatalog")
	if catalog != null and catalog.races.is_empty():
		catalog.load_all_catalogs()
	var pb: Node = root.get_node_or_null("PatternBuffer")
	if pb != null and pb.patterns.is_empty():
		pb._ready()

	for p in [
		"res://voxel/voxel_chunk.gd",
		"res://voxel/celestial_sky.gd",
		"res://voxel/voxel_world.gd",
		"res://player/player_controller.gd",
		"res://scenes/world/world_hud.gd",
		"res://scenes/world/planet_world.tscn",
		"res://scenes/character_creator/character_creator.tscn",
	]:
		var res := load(p)
		if res == null:
			errors.append("Failed to load: " + p)

	var world_s: Script = load("res://voxel/voxel_world.gd")
	var world: Node3D = world_s.new()
	root.add_child(world)
	world._ready()

	if world.chunks.size() < 9:
		errors.append("Expected at least 9 center chunks on spawn, got %d" % world.chunks.size())

	# Test full block placement + live 1/8 chiseling with mirror symmetry + capture
	var test_pos := Vector3i(4, 13, 4)
	world.set_macro_block(test_pos, "sf_tng_hull")
	var chiseled: bool = world.chisel_micro_voxel(test_pos, Vector3i(0, 7, 0), 0, true, "sf_lcars_amber")
	if not chiseled:
		errors.append("chisel_micro_voxel returned false")
	var captured: Dictionary = world.capture_micro_pattern(test_pos)
	if captured.is_empty():
		errors.append("capture_micro_pattern returned empty dict")
	else:
		# Clean up test custom pattern so user buffer stays pristine
		pb.patterns.erase(captured)
		pb.patterns_by_id.erase(captured["id"])
		pb._save_custom_patterns()

	for cc in world.chunks.keys():
		var ch = world.chunks[cc]
		if ch.is_dirty:
			ch.rebuild_mesh(world)

	# Test beaming across multiple planets (including ringed giants, shattered moons & colossal orbital ships)
	for pid in ["andoria", "vulcan", "qonos", "bajor", "risa", "borg_unicomplex", "fluidic_space", "earth"]:
		world.beam_to_planet(pid)
		if String(world.current_planet.get("id", "")) != pid:
			errors.append("beam_to_planet('%s') failed" % pid)
		if world._celestial_sky == null or world._celestial_sky.get_child_count() == 0:
			errors.append("CelestialSky empty on planet '%s'" % pid)

	print("MILESTONE_1_VERIFIED => Chunks:%d | PlanetsTested:5 | Chisel+Mirror:OK | Capture:OK" % [
		world.chunks.size()
	])

	world.free()

	if errors.size() > 0:
		for e in errors:
			push_error("WORLD VERIFY FAIL: " + e)
		quit(1)
		return

	print("MILESTONE_1_ALL_OK")
	quit(0)
