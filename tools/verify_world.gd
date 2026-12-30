extends SceneTree
## Headless Godot 4.7.2 Playable World Verification Suite (v0.3.0):
## Verifies 128-height VoxelChunk, 3D cave networks, underground Star Trek dungeons,
## subterranean cave/dungeon creatures, 8 distinct surface biome profiles,
## Starfleet headlamp beacon, blue ghost previews, and 1/8 chiseling.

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
		"res://assets/rigs/voxel_creature_builder.gd",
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
	var chunk_h: int = world.chunks[Vector2i.ZERO].H
	if chunk_h != 128:
		errors.append("Expected VoxelChunk.H == 128, got %d" % chunk_h)
	if world._cave_creatures.size() < 2:
		errors.append("Expected subterranean cave/dungeon creatures to spawn, got %d" % world._cave_creatures.size())

	# Verify starter underground dungeon vault exists in chunk (1, 0) at y=27..31 (open chamber interior!)
	var vault_air_count := 0
	for vx in range(20, 28):
		for vz in range(4, 12):
			if world.get_block_at_world(Vector3i(vx, 28, vz)) == "":
				vault_air_count += 1
	if vault_air_count < 30:
		errors.append("Expected open starter underground dungeon vault interior, got only %d air cells" % vault_air_count)

	# Verify high-altitude sky building works all the way up to y=124!
	var sky_pos := Vector3i(3, 124, 3)
	world.set_macro_block(sky_pos, "sf_tng_hull")
	if world.get_block_at_world(sky_pos) != "sf_tng_hull":
		errors.append("High-altitude building at y=124 failed")

	# Test PlayerController forward facing, blue ghost previews, headlamp beacon & animations
	var player_s: Script = load("res://player/player_controller.gd")
	var player: CharacterBody3D = player_s.new()
	player.world = world
	root.add_child(player)
	player._ready()
	if absf(player._avatar.rotation.y - PI) > 0.01:
		errors.append("Player avatar not rotated forward (PI): got %.3f" % player._avatar.rotation.y)
	if player._place_ghost_macro == null or player._stamp_ghost == null or player._place_ghost_micro == null:
		errors.append("Missing blue ghost preview meshes on PlayerController")
	if player._headlamp_spot == null or player._headlamp_fill == null:
		errors.append("Missing Starfleet headlamp beacon on PlayerController")
	if player._tricorder_group == null or player._scan_cone == null or player._scan_ring == null:
		errors.append("Missing Mark IX Tricorder viewmodel / scan cone / scan ring on PlayerController")
	if player._hands_group == null or player._shaper_group == null or player._siphon_group == null or player._shaper_ghost_nodes.size() != 9:
		errors.append("Missing 7-slot toolbelt viewmodels (Hands / 3x3 Shaper / Hydro-Siphon)")
	player._avatar.set_motion_state(1.0, false, false)
	player._avatar.trigger_action_anim("dig", 0.25)
	player._avatar._process(0.05)

	# Verify cellular water flow physics (water cascades down into air below!)
	var wf_top := Vector3i(4, world.SURFACE_BASE_Y + 4, 4)
	var wf_below := Vector3i(4, world.SURFACE_BASE_Y + 3, 4)
	world.set_macro_block(wf_below, "")
	world.set_macro_block(wf_top, "earth_water")
	world._tick_liquid_flow(0.20)
	if world.get_liquid_at_world(wf_below) != "earth_water":
		errors.append("Water flow failed to cascade downward into open air below!")
	world.set_macro_block(wf_top, "")
	world.set_macro_block(wf_below, "")

	# Verify Milestone 2: Interactive starter outpost detection (Replicator, LCARS Console, Transporter Pad)
	var sy: int = world.SURFACE_BASE_Y + 1
	var rep_int: Dictionary = world.find_nearby_interactable(Vector3(3, sy, 1), Vector3i(3, sy, 0), true, 1.5)
	var con_int: Dictionary = world.find_nearby_interactable(Vector3(1, sy, 2), Vector3i(1, sy, 1), true, 1.5)
	var trn_int: Dictionary = world.find_nearby_interactable(Vector3(3, sy, 4), Vector3i(3, sy, 3), true, 1.5)
	if String(rep_int.get("kind", "")) != "replicator":
		errors.append("Starter Replicator Alcove not detected as interactable")
	if String(con_int.get("kind", "")) != "console":
		errors.append("Starter LCARS Console not detected as interactable")
	if String(trn_int.get("kind", "")) != "transporter":
		errors.append("Starter Transporter Pad not detected as interactable")

	# Verify Milestone 2: Tricorder scan-to-unlock + Replicator Buffs (restoring user codex state cleanly!)
	var gs: Node = root.get_node_or_null("GameState")
	if gs != null:
		var had_dil: bool = gs.unlocked_blocks.has("ore_dilithium")
		var had_scan: bool = gs.scanned_blocks.has("ore_dilithium")
		var scan_res: Dictionary = gs.record_block_scan("ore_dilithium", "earth")
		if not gs.is_block_unlocked("ore_dilithium"):
			errors.append("Scanning ore_dilithium did not unlock it in GameState")
		var buff_res: Dictionary = gs.activate_replicator_buff("earl_grey")
		if buff_res.is_empty() or not gs.has_buff("earl_grey"):
			errors.append("Replicator buff 'earl_grey' failed to activate")
		gs.active_buffs.erase("earl_grey")
		if not had_dil: gs.unlocked_blocks.erase("ore_dilithium")
		if not had_scan: gs.scanned_blocks.erase("ore_dilithium")
		gs._save_codex()

	# Test pure thread-safe 128-height chunk generation with caves & precomputed array commit
	var test_payload: Dictionary = world._generate_chunk_data(Vector2i(2, 0), world._planet_gen_epoch, world._gen_cfg, true)
	if not test_payload.has("buckets") or (test_payload["buckets"] as Dictionary).is_empty():
		errors.append("Thread-safe _generate_chunk_data produced empty mesh buckets")
	world._commit_chunk_payload(test_payload, true)

	# Test full block placement + live 1/8 chiseling with mirror symmetry + capture
	var test_pos := Vector3i(4, world.SURFACE_BASE_Y + 2, 4)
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

	# Test beaming across all 8 distinct biome profiles & verify surface + subterranean + aquatic life
	var seen_profiles: Dictionary = {}
	var risa_aquatic := 0
	for pid in ["andoria", "vulcan", "qonos", "bajor", "risa", "borg_unicomplex", "fluidic_space", "trill", "earth"]:
		world.beam_to_planet(pid)
		if String(world.current_planet.get("id", "")) != pid:
			errors.append("beam_to_planet('%s') failed" % pid)
		seen_profiles[world.current_biome_profile] = true
		if world._celestial_sky == null or world._celestial_sky.get_child_count() == 0:
			errors.append("CelestialSky empty on planet '%s'" % pid)
		if world._creatures.size() < 6 or world._cave_creatures.size() < 2:
			errors.append("Insufficient fauna on '%s': surface=%d cave=%d" % [pid, world._creatures.size(), world._cave_creatures.size()])
		if pid == "risa":
			risa_aquatic = world._aquatic_creatures.size()
			# Verify water is non-opaque & detectable via get_liquid_at_world
			world.set_macro_block(Vector3i(4, world.SURFACE_BASE_Y + 3, 4), "earth_water")
			if world.is_macro_opaque(4, world.SURFACE_BASE_Y + 3, 4):
				errors.append("earth_water should NOT be opaque/solid!")
			if world.get_liquid_at_world(Vector3i(4, world.SURFACE_BASE_Y + 3, 4)) != "earth_water":
				errors.append("get_liquid_at_world failed to detect earth_water")
		world._tick_peaceful_life(0.05)

	if seen_profiles.size() < 8:
		errors.append("Expected all 8 distinct biome profiles exercised, got %d" % seen_profiles.size())

	print("MILESTONE_1_VERIFIED => Height:%d | Chunks:%d | BiomeProfiles:%d/8 | SurfaceFauna:%d | CaveFauna:%d | RisaAquatic:%d | DungeonVaultAir:%d" % [
		chunk_h, world.chunks.size(), seen_profiles.size(), world._creatures.size(), world._cave_creatures.size(), risa_aquatic, vault_air_count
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
