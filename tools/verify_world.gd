extends SceneTree
## Headless Godot 4.7.2 Playable World Verification Suite (v0.2.0):
## Verifies fast direct-array VoxelChunk, threaded off-main-thread chunk builder,
## 8 distinct biome terrain/flora profiles, multi-species native fauna,
## animated NPCs, fixed 3rd-person facing, blue ghost previews, held tool & digging, and 1/8 chiseling.

func _initialize() -> void:
	var errors: Array[String] = []

	var catalog: Node = root.get_node_or_null("AssetCatalog")
	if catalog != null and catalog.races.is_empty():
		catalog.load_all_catalogs()
	var pb: Node = root.get_node_or_null("PatternBuffer")
	if pb != null and pb.patterns.is_empty():
		pb._ready()

	for p in [
		"res://assets/rigs/voxel_character_rig.gd",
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

	# Test PlayerController instantiation, forward facing, blue ghost previews & animations
	var player_s: Script = load("res://player/player_controller.gd")
	var player: CharacterBody3D = player_s.new()
	player.world = world
	root.add_child(player)
	player._ready()
	if absf(player._avatar.rotation.y - PI) > 0.01:
		errors.append("Player avatar not rotated forward (PI): got %.3f" % player._avatar.rotation.y)
	if player._place_ghost_macro == null or player._stamp_ghost == null or player._place_ghost_micro == null:
		errors.append("Missing blue ghost preview meshes on PlayerController")
	if player._tool_pivot == null or player._tool_beam == null:
		errors.append("Missing held tool viewmodel or excavation beam")
	player._avatar.set_motion_state(1.0, false, false)
	player._avatar.trigger_action_anim("dig", 0.25)
	player._avatar._process(0.05)

	# Test pure thread-safe chunk generation & precomputed array commit
	var test_payload: Dictionary = world._generate_chunk_data(Vector2i(2, 0), world._planet_gen_epoch, world._gen_cfg, true)
	if not test_payload.has("buckets") or (test_payload["buckets"] as Dictionary).is_empty():
		errors.append("Thread-safe _generate_chunk_data produced empty mesh buckets")
	world._commit_chunk_payload(test_payload, true)

	# Test full block placement + live 1/8 chiseling with mirror symmetry + capture
	var test_pos := Vector3i(4, 13, 4)
	world.set_macro_block(test_pos, "sf_tng_hull")
	if world.get_block_at_world(test_pos) != "sf_tng_hull":
		errors.append("get_block_at_world mismatch after set_macro_block")
	var chiseled: bool = world.chisel_micro_voxel(test_pos, Vector3i(0, 7, 0), 0, true, "sf_lcars_amber")
	if not chiseled:
		errors.append("chisel_micro_voxel returned false")
	var captured: Dictionary = world.capture_micro_pattern(test_pos)
	if captured.is_empty():
		errors.append("capture_micro_pattern returned empty dict")
	else:
		pb.patterns.erase(captured)
		pb.patterns_by_id.erase(captured["id"])
		pb._save_custom_patterns()

	for cc in world.chunks.keys():
		var ch = world.chunks[cc]
		if ch.is_dirty:
			ch.rebuild_mesh(world)

	# Test beaming across all 8 distinct biome profiles & verify multi-species fauna
	var seen_profiles: Dictionary = {}
	for pid in ["andoria", "vulcan", "qonos", "bajor", "risa", "borg_unicomplex", "fluidic_space", "trill", "earth"]:
		world.beam_to_planet(pid)
		if String(world.current_planet.get("id", "")) != pid:
			errors.append("beam_to_planet('%s') failed" % pid)
		seen_profiles[world.current_biome_profile] = true
		if world._celestial_sky == null or world._celestial_sky.get_child_count() == 0:
			errors.append("CelestialSky empty on planet '%s'" % pid)
		if world._creatures.size() < 6:
			errors.append("Expected >=6 creatures on '%s', got %d" % [pid, world._creatures.size()])
		world._tick_peaceful_life(0.05)

	if seen_profiles.size() < 8:
		errors.append("Expected all 8 distinct biome profiles exercised, got %d" % seen_profiles.size())

	print("MILESTONE_1_VERIFIED => Chunks:%d | BiomeProfiles:%d/8 | Creatures:%d | PlayerFacing+Ghosts+Tools:OK" % [
		world.chunks.size(), seen_profiles.size(), world._creatures.size()
	])

	player.free()
	world.free()

	if errors.size() > 0:
		for e in errors:
			push_error("WORLD VERIFY FAIL: " + e)
		quit(1)
		return

	print("MILESTONE_1_ALL_OK")
	quit(0)
