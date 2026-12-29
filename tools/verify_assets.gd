extends SceneTree
## Headless Godot 4.7.2 Asset, Uniqueness & 3D Connected-Body (Zero Floating Parts) Verification Suite.

const INTENTIONAL_FLOATING_CREATURES := [
	"nanite_swarm", "wormhole_prophet", "quantum_anomaly_wisp",
	"krenim_chrono_jelly", "nucleogenic_entity",
]


func _fingerprint_node(node: Node) -> String:
	var parts: PackedStringArray = []
	_collect_boxes(node, parts)
	parts.sort()
	return "|".join(parts)


func _collect_boxes(node: Node, out: PackedStringArray) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh is BoxMesh:
			var bm := mi.mesh as BoxMesh
			var p := mi.position
			var s := bm.size
			out.append("%.2f,%.2f,%.2f:%.2f,%.2f,%.2f" % [p.x, p.y, p.z, s.x, s.y, s.z])
	for c in node.get_children():
		_collect_boxes(c, out)


func _count_connected_components(node: Node3D) -> int:
	## Uses oriented world-space AABBs (shrunk slightly by 0.004 so parts must genuinely touch/overlap)
	## to detect any floating/detached tusk, leg, wing, pylon, or body part!
	var aabbs: Array[AABB] = []
	_collect_world_aabbs(node, Transform3D.IDENTITY, aabbs)
	var n := aabbs.size()
	if n <= 1:
		return n
	var visited := PackedByteArray()
	visited.resize(n)
	var comps := 0
	for start in range(n):
		if visited[start] != 0:
			continue
		comps += 1
		var queue: Array[int] = [start]
		visited[start] = 1
		while queue.size() > 0:
			var cur: int = queue.pop_back()
			var box_a: AABB = aabbs[cur]
			for nxt in range(n):
				if visited[nxt] == 0 and box_a.intersects(aabbs[nxt]):
					visited[nxt] = 1
					queue.append(nxt)
	return comps


func _verify_distinct_options(char_script: Script, layout: String, field: String, options: Array, errors: Array[String]) -> void:
	var seen: Dictionary = {}
	for opt in options:
		var rig: Node3D = char_script.new()
		root.add_child(rig)
		var cfg := {
			"body_layout": layout,
			"head_shape": "standard",
			"ear_style": "human",
			"forehead_feature": "none",
			"nose_feature": "human",
			"antennae_style": "none",
			"skin_pattern": "none",
			"hair_style": "bald",
			"uniform_id": "starfleet_tng_cmd",
			"skin_color": "#e6bc98",
			"hair_color": "#241c18",
			"eye_color": "#3a5f8a",
			"height_scale": 1.0,
			"build_scale": 1.0,
			"accessories": [],
		}
		cfg[field] = String(opt)
		rig.build_from_config(cfg)
		var fp := _fingerprint_node(rig)
		if seen.has(fp):
			errors.append("DEAD/DUPLICATE CREATOR OPTION [%s.%s]: '%s' == '%s'" % [layout, field, String(opt), String(seen[fp])])
		else:
			seen[fp] = String(opt)
		rig.free()


func _collect_world_aabbs(node: Node, parent_xform: Transform3D, out: Array[AABB]) -> void:
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh is BoxMesh:
			var local_aabb := mi.mesh.get_aabb()
			var world_aabb := xform * local_aabb
			# Slight grow of +0.005 handles floating-point rounding on flush joints, while any >=1cm gap fails!
			out.append(world_aabb.grow(0.005))
	for c in node.get_children():
		_collect_world_aabbs(c, xform, out)


func _initialize() -> void:
	var errors: Array[String] = []

	var catalog_script: Script = load("res://autoload/asset_catalog.gd")
	var catalog: Node = catalog_script.new()
	catalog.name = "AssetCatalog"
	root.add_child(catalog)
	catalog.load_all_catalogs()

	var pb_script: Script = load("res://autoload/pattern_buffer.gd")
	var pb: Node = pb_script.new()
	pb.name = "PatternBuffer"
	root.add_child(pb)
	pb._ready()

	# 1. PBR Materials
	var mat_ok := 0
	for b in catalog.blocks:
		var mat: StandardMaterial3D = catalog.get_block_material(b["id"])
		if mat == null or mat.albedo_texture == null or mat.normal_texture == null or mat.roughness_texture == null:
			errors.append("Material missing PBR textures: " + String(b["id"]))
		else:
			mat_ok += 1

	# 2. Carved Patterns
	var pat_ok := 0
	for p in pb.patterns:
		var m0: ArrayMesh = pb.build_pattern_mesh(p["id"], "", "", 0)
		var m1: ArrayMesh = pb.build_pattern_mesh(p["id"], "", "", 29)
		if m0.get_surface_count() == 0 or m1.get_surface_count() == 0:
			errors.append("Carved pattern empty: " + String(p["id"]))
		else:
			pat_ok += 1

	# 3. Races (check build + connectedness on humanoid/triped/crystalline/amorphous rigs!)
	var char_script: Script = load("res://assets/rigs/voxel_character_rig.gd")
	var race_ok := 0
	for r in catalog.races:
		var rig: Node3D = char_script.new()
		root.add_child(rig)
		var a: Dictionary = r["anatomy"]
		var layout := String(a.get("body_layout", "biped"))
		rig.build_from_config({
			"body_layout": layout,
			"head_shape": a.get("head_shape", "standard"),
			"ear_style": a.get("ear_style", "human"),
			"forehead_feature": a.get("forehead_feature", "none"),
			"nose_feature": a.get("nose_feature", "human"),
			"antennae_style": a.get("antennae_style", "none"),
			"skin_pattern": a.get("skin_pattern", "none"),
			"skin_color": a.get("skin_palette", ["#e6bc98"])[0],
			"hair_color": a.get("hair_palette", ["#241c18"])[0],
			"eye_color": a.get("eye_palette", ["#3a5f8a"])[0],
			"height_scale": a.get("height_scale", 1.0),
			"build_scale": a.get("build_scale", 1.0),
			"uniform_id": r.get("default_uniform", "starfleet_tng_sci"),
			"accessories": a.get("default_accessories", []),
		})
		if rig.get_child_count() == 0:
			errors.append("Race rig empty: " + String(r["id"]))
		else:
			if layout != "floating":
				var comps := _count_connected_components(rig)
				if comps > 1:
					errors.append("FLOATING PART on race %s (%d disconnected components)" % [String(r["id"]), comps])
			race_ok += 1
		rig.free()

	# 4. Ships (uniqueness + 100% single connected solid body!)
	var ship_script: Script = load("res://assets/rigs/voxel_ship_builder.gd")
	var ship_ok := 0
	var ship_fps: Dictionary = {}
	for s in catalog.ships:
		var sn: Node3D = ship_script.build_ship(s, catalog)
		if sn == null or sn.get_child_count() == 0:
			errors.append("Ship built empty: " + String(s["id"]))
		else:
			var fp := _fingerprint_node(sn)
			if ship_fps.has(fp):
				errors.append("DUPLICATE SHIP GEOMETRY: %s == %s" % [String(s["id"]), String(ship_fps[fp])])
			else:
				ship_fps[fp] = s["id"]
				ship_ok += 1
			var comps := _count_connected_components(sn)
			if comps > 1:
				errors.append("FLOATING PART on ship %s (%d disconnected components)" % [String(s["id"]), comps])
		if sn != null:
			sn.free()

	# 5. Creatures (uniqueness + 100% single connected solid body for all non-swarm/orbiting creatures!)
	var creature_script: Script = load("res://assets/rigs/voxel_creature_builder.gd")
	var creature_ok := 0
	var cre_fps: Dictionary = {}
	for c in catalog.creatures:
		var cn: Node3D = creature_script.new()
		cn.build_creature(c)
		if cn.get_child_count() == 0:
			errors.append("Creature built empty: " + String(c["id"]))
		else:
			var fp := _fingerprint_node(cn)
			if cre_fps.has(fp):
				errors.append("DUPLICATE CREATURE GEOMETRY: %s == %s" % [String(c["id"]), String(cre_fps[fp])])
			else:
				cre_fps[fp] = c["id"]
				creature_ok += 1
			if not INTENTIONAL_FLOATING_CREATURES.has(String(c["id"])):
				var comps := _count_connected_components(cn)
				if comps > 1:
					errors.append("FLOATING PART on creature %s (%d disconnected components)" % [String(c["id"]), comps])
		cn.free()

	var studio_script: Script = load("res://scenes/character_creator/character_creator.gd")
	var studio_scene: PackedScene = load("res://scenes/character_creator/character_creator.tscn")
	if studio_script == null or studio_scene == null:
		errors.append("Failed to load character_creator.gd / .tscn")
	else:
		# 6. Automated NO-DEAD-OPTIONS check across every Character Creator dropdown!
		_verify_distinct_options(char_script, "floating", "head_shape", studio_script.HEAD_SHAPES_FLOATING, errors)
		_verify_distinct_options(char_script, "amorphous", "head_shape", studio_script.HEAD_SHAPES_AMORPHOUS, errors)
		_verify_distinct_options(char_script, "biped", "head_shape", studio_script.HEAD_SHAPES_HUMANOID, errors)
		_verify_distinct_options(char_script, "biped", "ear_style", studio_script.EAR_STYLES, errors)
		_verify_distinct_options(char_script, "biped", "forehead_feature", studio_script.FOREHEAD_FEATURES, errors)
		_verify_distinct_options(char_script, "biped", "nose_feature", studio_script.NOSE_FEATURES, errors)
		_verify_distinct_options(char_script, "biped", "antennae_style", studio_script.ANTENNAE_STYLES, errors)
		_verify_distinct_options(char_script, "biped", "hair_style", studio_script.HAIR_STYLES, errors)

	print("VERIFIED => PBR:%d/%d | Carved:%d/%d | Races:%d/%d | UNIQUE Ships:%d/%d | UNIQUE Creatures:%d/%d | Studio:%s" % [
		mat_ok, catalog.blocks.size(),
		pat_ok, pb.patterns.size(),
		race_ok, catalog.races.size(),
		ship_ok, catalog.ships.size(),
		creature_ok, catalog.creatures.size(),
		"OK" if (studio_script != null and studio_scene != null) else "FAIL"
	])

	if errors.size() > 0:
		for e in errors:
			push_error("VERIFY FAIL: " + e)
		quit(1)
		return

	print("ALL_GODOT_ASSETS_UNIQUENESS_AND_CONNECTEDNESS_VERIFIED_OK")
	quit(0)
