class_name VoxelCreatureBuilder
extends Node3D
## Builds 64 individually sculpted, species-unique Star Trek creatures (surface, subterranean & aquatic)
## using smooth organic sculpted ellipsoids/capsules (or faceted tech/crystals for robotic/mineral species),
## dedicated 256x256 seamless PBR textures, guaranteed-attached anatomy, and live per-part animations
## (breathing torsos, flapping wings/fins, striding legs, wagging tails, swaying tentacles & glancing heads!).

static var _unit_sphere: SphereMesh = null

var _anim_root: Node3D
var _locomotion: String = "walk"
var _time: float = 0.0
var _use_organic: bool = true
var _anim_parts: Array[Dictionary] = []


static func _get_unit_sphere() -> SphereMesh:
	if _unit_sphere == null:
		_unit_sphere = SphereMesh.new()
		_unit_sphere.radius = 0.5
		_unit_sphere.height = 1.0
		_unit_sphere.radial_segments = 14
		_unit_sphere.rings = 8
	return _unit_sphere


func _process(delta: float) -> void:
	_time += delta
	if _anim_root == null:
		return

	# Root locomotion bounce / swim / hover
	match _locomotion:
		"space_float", "hover", "fly":
			_anim_root.position.y = 0.56 + sin(_time * 2.4) * 0.14
			_anim_root.rotation.y = sin(_time * 0.9) * 0.16
		"hop":
			_anim_root.position.y = absf(sin(_time * 4.0)) * 0.20
		"swim":
			_anim_root.position.y = 0.40 + sin(_time * 2.0) * 0.09
			_anim_root.rotation.z = sin(_time * 2.6) * 0.08
		_:
			_anim_root.position.y = absf(sin(_time * 3.2)) * 0.028

	# Per-part living procedural animations (breathing, wings, fins, legs, tails, heads, tentacles!)
	for entry in _anim_parts:
		var mi: Node3D = entry["node"]
		if not is_instance_valid(mi):
			continue
		var role: String = entry["role"]
		var base_rot: Vector3 = entry["base_rot"]
		var base_scale: Vector3 = entry["base_scale"]
		var ph: float = float(entry["phase"])
		match role:
			"body":
				var breath := 1.0 + sin(_time * 2.4 + ph) * 0.032
				mi.scale = Vector3(base_scale.x * breath, base_scale.y * breath, base_scale.z)
			"head":
				mi.rotation = base_rot + Vector3(sin(_time * 1.9 + ph) * 0.06, sin(_time * 1.1 + ph) * 0.14, 0.0)
			"wing_l":
				var flap := sin(_time * (5.2 if _locomotion == "fly" else 3.2)) * (0.42 if _locomotion == "fly" else 0.24)
				mi.rotation = base_rot + Vector3(0.0, 0.0, flap)
			"wing_r":
				var flap := -sin(_time * (5.2 if _locomotion == "fly" else 3.2)) * (0.42 if _locomotion == "fly" else 0.24)
				mi.rotation = base_rot + Vector3(0.0, 0.0, flap)
			"leg_a":
				mi.rotation = base_rot + Vector3(sin(_time * 5.8 + ph) * 0.34, 0.0, 0.0)
			"leg_b":
				mi.rotation = base_rot + Vector3(-sin(_time * 5.8 + ph) * 0.34, 0.0, 0.0)
			"tail":
				var wag := sin(_time * (5.5 if _locomotion == "swim" else 3.6) + ph) * (0.34 if _locomotion == "swim" else 0.22)
				mi.rotation = base_rot + Vector3(0.0, wag, 0.0)
			"tentacle":
				mi.rotation = base_rot + Vector3(sin(_time * 2.8 + ph) * 0.22, 0.0, cos(_time * 2.3 + ph) * 0.18)


func build_creature(cdef: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	_anim_parts.clear()
	_anim_root = Node3D.new()
	add_child(_anim_root)

	var catalog: Node = get_node_or_null("/root/AssetCatalog") if is_inside_tree() else null
	var cid := String(cdef.get("id", ""))
	_locomotion = String(cdef.get("locomotion", "walk"))
	var plan := String(cdef.get("body_plan", "quadruped_sleek"))
	var sc := clampf(float(cdef.get("size_scale", 1.0)), 0.35, 2.2)

	# Keep genuinely robotic / geometric crystal constructs crisp-faceted; sculpt ALL biological creatures smoothly!
	_use_organic = cid not in [
		"chaotica_bot", "exocomp", "borg_spider_drone", "iconian_sentinel",
		"crystal_crawler", "crystalline_entity", "nanite_swarm", "quantum_anomaly_wisp",
	]

	var c1 := Color(String(cdef.get("primary_hex", "#a88b63")))
	var c2 := Color(String(cdef.get("secondary_hex", "#6e5638")))
	var glow_hex := String(cdef.get("glow_hex", "#000000"))
	var has_glow := glow_hex != "#000000"
	var cg := Color(glow_hex) if has_glow else Color("#fef08a")

	var tex_style := _pick_texture(cid, plan)
	var metal := 0.85 if cid in ["silver_blood_mimic", "chaotica_bot", "exocomp", "borg_spider_drone"] else (0.58 if cid == "baby_changeling" else 0.0)
	var m1 := _bio_mat(catalog, tex_style, c1, metal, cg if plan == "energy_wisp" else Color.BLACK, 1.5 if plan == "energy_wisp" else 0.0)
	var m2 := _bio_mat(catalog, tex_style, c2, metal * 0.7, Color.BLACK, 0.0)
	var m_glow := _bio_mat(catalog, "cre_energy_plasma", cg, 0.1, cg, 2.4 if has_glow else 0.0)
	var m_eye := _flat(Color("#111318") if not has_glow else cg, 0.1, 0.0, cg, 1.6 if has_glow else 0.0)
	var m_bone := _flat(Color("#efe6cf"), 0.45, 0.05)

	match cid:
		# --- TOS & MOVIES ---
		"tribble":
			_box(Vector3(0.56, 0.38, 0.62), Vector3(0, 0.19, 0), m1)
			_box(Vector3(0.46, 0.46, 0.46), Vector3(0, 0.24, 0), m2)
			_box(Vector3(0.64, 0.26, 0.42), Vector3(0, 0.16, 0), m1)
			_box(Vector3(0.32, 0.50, 0.36), Vector3(0, 0.26, 0.04), m1)

		"horta_mother":
			_box(Vector3(1.12, 0.34, 1.24), Vector3(0, 0.17, 0), m1)
			_box(Vector3(0.88, 0.32, 0.96), Vector3(0, 0.44, 0), m2)
			_box(Vector3(0.56, 0.24, 0.62), Vector3(0, 0.66, 0), m1)
			for i in range(6):
				var ang: float = i * TAU / 6.0
				_box(Vector3(0.16, 0.16, 0.16), Vector3(cos(ang) * 0.40, 0.46, sin(ang) * 0.42), m_glow)

		"sehlat":
			# Shaggy Vulcan guardian bear with thick mane, ears, and firmly-rooted saber fangs!
			var q := _quadruped_base(0.62, 0.44, 0.98, 0.40, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var hf: float = q["head_front"]
			var ht: float = q["head_top"]
			_box(Vector3(0.66, 0.50, 0.38), Vector3(0, hc.y - 0.02, -0.44), m2) # thick shaggy mane bridging torso & head
			_box(Vector3(0.30, 0.18, 0.22), Vector3(0, hc.y - 0.06, hf - 0.04), m1) # bear muzzle
			for sx: float in [-0.11, 0.11]:
				# Saber fangs rooted firmly inside the upper jaw muzzle!
				_box(Vector3(0.055, 0.20, 0.065), Vector3(sx, hc.y - 0.15, hf - 0.08), m_bone)
				_box(Vector3(0.13, 0.13, 0.10), Vector3(sx * 1.7, ht + 0.03, hc.z + 0.04), m2) # bear ears rooted in skull

		"mugato":
			_box(Vector3(0.58, 0.68, 0.42), Vector3(0, 0.80, 0), m1)
			_box(Vector3(0.28, 0.18, 0.28), Vector3(0, 1.15, -0.02), m1) # solid neck
			_box(Vector3(0.38, 0.36, 0.38), Vector3(0, 1.32, -0.05), m1)
			_box(Vector3(0.09, 0.26, 0.09), Vector3(0, 1.54, -0.14), m_bone, Vector3(0.26, 0, 0)) # forehead horn rooted in skull
			for i in range(4):
				_box(Vector3(0.10, 0.14, 0.18), Vector3(0, 1.24 - i * 0.18, 0.18), m_glow) # dorsal spikes embedded in back
			for sx: float in [-1.0, 1.0]:
				_box(Vector3(0.20, 0.60, 0.20), Vector3(sx * 0.34, 0.72, -0.04), m2) # arms solidly joined to shoulders
				_box(Vector3(0.22, 0.54, 0.22), Vector3(sx * 0.18, 0.27, 0), m2) # legs solidly joined to torso
				_box(Vector3(0.07, 0.05, 0.06), Vector3(sx * 0.10, 1.36, -0.23), m_eye)

		"salt_vampire":
			_box(Vector3(0.38, 0.68, 0.28), Vector3(0, 0.82, 0.04), m1, Vector3(0.16, 0, 0))
			_box(Vector3(0.20, 0.18, 0.20), Vector3(0, 1.16, -0.02), m1) # neck
			_box(Vector3(0.32, 0.34, 0.32), Vector3(0, 1.30, -0.06), m1)
			_box(Vector3(0.42, 0.24, 0.36), Vector3(0, 1.42, 0.02), m2)
			_box(Vector3(0.14, 0.10, 0.14), Vector3(0, 1.22, -0.22), m2)
			for sx: float in [-1.0, 1.0]:
				_box(Vector3(0.13, 0.56, 0.14), Vector3(sx * 0.13, 0.28, 0.04), m2)
				# Shoulders + outstretched arms firmly attached to torso!
				_box(Vector3(0.14, 0.14, 0.58), Vector3(sx * 0.22, 1.02, -0.22), m1)
				_box(Vector3(0.16, 0.16, 0.08), Vector3(sx * 0.22, 1.02, -0.50), m_bone)
				_box(Vector3(0.07, 0.07, 0.05), Vector3(sx * 0.08, 1.32, -0.21), m_eye)

		"denebian_slime_devil":
			_box(Vector3(1.12, 0.16, 1.04), Vector3(0, 0.08, 0), m1)
			_box(Vector3(0.84, 0.24, 0.78), Vector3(0.04, 0.22, -0.04), m1)
			_box(Vector3(0.54, 0.24, 0.52), Vector3(-0.04, 0.38, 0.02), m2)
			for x_e: float in [-0.20, 0.0, 0.20]:
				_box(Vector3(0.07, 0.30, 0.07), Vector3(x_e, 0.50, -0.18), m1)
				_box(Vector3(0.10, 0.10, 0.10), Vector3(x_e, 0.66, -0.18), m_glow)

		"regulan_bloodworm":
			for i in range(8):
				var z: float = -0.84 + i * 0.24
				var s: float = 0.28 - absf(float(i - 3.5)) * 0.022
				_box(Vector3(s, s, 0.30), Vector3(sin(i * 0.75) * 0.16, s * 0.5, z), m1 if i % 2 == 0 else m2)
			_box(Vector3(0.24, 0.24, 0.16), Vector3(0, 0.12, -0.96), m_bone)

		"space_amoeba":
			_box(Vector3(1.18, 0.52, 1.24), Vector3(0, 0.68, 0), m1)
			_box(Vector3(0.52, 0.52, 0.52), Vector3(0, 0.72, 0), m_glow)
			for i in range(5):
				var ang: float = i * TAU / 5.0
				_box(Vector3(0.34, 0.28, 0.68), Vector3(cos(ang) * 0.62, 0.64 + (i % 2) * 0.08, sin(ang) * 0.62), m2, Vector3(0, -ang, 0))

		"ceti_eel":
			_box(Vector3(0.58, 0.18, 0.52), Vector3(0, 0.14, -0.30), m1)
			for i in range(5):
				var z: float = -0.02 + i * 0.19
				var y: float = 0.14 + maxf(0.0, float(i - 2)) * 0.10
				_box(Vector3(0.34 - i * 0.04, 0.18, 0.26), Vector3(0, y, z), m2 if i % 2 == 0 else m1)
			for sx: float in [-0.16, 0.16]:
				_box(Vector3(0.09, 0.08, 0.30), Vector3(sx, 0.13, -0.60), m_bone, Vector3(0, sx * -0.32, 0))

		"humpback_whale":
			_box(Vector3(0.72, 0.54, 1.75), Vector3(0, 0.42, 0), m1)
			_box(Vector3(0.58, 0.20, 1.55), Vector3(0, 0.22, 0), m2)
			_box(Vector3(1.38, 0.10, 0.44), Vector3(0, 0.44, 0.96), m1)
			for sx: float in [-1.0, 1.0]:
				_box(Vector3(0.72, 0.09, 0.30), Vector3(sx * 0.58, 0.28, -0.22), m2, Vector3(0, sx * 0.22, sx * -0.25))

		"genesis_worm":
			for i in range(6):
				var z: float = -0.65 + i * 0.25
				var h: float = 0.26 + sin(i * 0.7) * 0.05
				_box(Vector3(0.32, h, 0.30), Vector3(0, h * 0.5, z), m1)
				_box(Vector3(0.09, 0.24, 0.09), Vector3(0, h + 0.06, z), m_glow)

		"tarkalean_hawk":
			_box(Vector3(0.28, 0.24, 0.58), Vector3(0, 0.34, 0), m1)
			_box(Vector3(0.20, 0.18, 0.26), Vector3(0, 0.40, -0.34), m1)
			_box(Vector3(0.09, 0.10, 0.18), Vector3(0, 0.37, -0.48), m_bone, Vector3(0.32, 0, 0))
			_box(Vector3(0.36, 0.06, 0.36), Vector3(0, 0.32, 0.38), m2)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.10, 0.36, 0.0), Vector3(sx * 0.78, 0.46, 0.04), 0.32, 0.065, m1)
				_connect_limb(Vector3(sx * 0.74, 0.46, 0.04), Vector3(sx * 1.16, 0.42, 0.10), 0.22, 0.055, m2)
				_box(Vector3(0.08, 0.24, 0.09), Vector3(sx * 0.10, 0.16, 0.02), m_bone)

		"le_matya":
			# Lean muscular Vulcan desert cougar — uses quadruped base head cleanly (NO double head!)
			var q := _quadruped_base(0.36, 0.28, 0.92, 0.40, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var hf: float = q["head_front"]
			var ht: float = q["head_top"]
			_box(Vector3(0.20, 0.14, 0.22), Vector3(0, hc.y - 0.04, hf - 0.03), m1) # sleek feline snout
			for sx: float in [-0.10, 0.10]:
				_box(Vector3(0.065, 0.13, 0.07), Vector3(sx, ht + 0.03, hc.z + 0.04), m2) # tufted ears rooted in head
			_connect_limb(Vector3(0, q["body_top"] - 0.08, q["body_back"] - 0.04), Vector3(0, q["body_top"] - 0.16, q["body_back"] + 0.56), 0.09, 0.09, m1)

		"tiberian_bat":
			_box(Vector3(0.26, 0.32, 0.26), Vector3(0, 0.36, 0), m1)
			for sx: float in [-1.0, 1.0]:
				_box(Vector3(0.07, 0.18, 0.06), Vector3(sx * 0.09, 0.54, -0.04), m2, Vector3(0, 0, sx * -0.20))
				_connect_limb(Vector3(sx * 0.10, 0.40, 0.02), Vector3(sx * 0.72, 0.50, 0.06), 0.40, 0.05, m2)
				_connect_limb(Vector3(sx * 0.68, 0.50, 0.06), Vector3(sx * 1.12, 0.28, 0.12), 0.28, 0.045, m1)
				_box(Vector3(0.05, 0.05, 0.05), Vector3(sx * 0.06, 0.42, -0.12), m_glow)

		# --- TNG & MOVIES ---
		"klingon_targ":
			# Spiny Klingon war-boar with dorsal spikes & upward tusks firmly rooted in jaw!
			var q := _quadruped_base(0.54, 0.38, 0.88, 0.34, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var hf: float = q["head_front"]
			var bt: float = q["body_top"]
			_box(Vector3(0.28, 0.18, 0.20), Vector3(0, hc.y - 0.05, hf - 0.04), m2) # boar snout
			for i in range(5):
				_box(Vector3(0.09, 0.20 + (i % 2) * 0.05, 0.12), Vector3(0, bt + 0.04, -0.32 + i * 0.17), m_bone, Vector3(-0.22, 0, 0))
			for sx: float in [-0.14, 0.14]:
				# Curved boar tusks rooted directly inside the boar snout!
				_box(Vector3(0.06, 0.18, 0.08), Vector3(sx, hc.y - 0.04, hf - 0.06), m_bone, Vector3(0.45, 0, sx * -0.28))

		"crystalline_entity":
			_box(Vector3(0.32, 0.32, 0.32), Vector3(0, 0.74, 0), m_glow)
			for i in range(6):
				var ang: float = i * TAU / 6.0
				_box(Vector3(0.10, 1.62, 0.10), Vector3(0, 0.74, 0), m1, Vector3(0, 0, ang))
				_box(Vector3(0.08, 1.18, 0.08), Vector3(0, 0.74, 0), m2, Vector3(ang, 0.4, ang * 0.5))
				_box(Vector3(0.16, 0.16, 0.16), Vector3(-sin(ang) * 0.74, 0.74 + cos(ang) * 0.74, 0), m_glow)

		"farpoint_jellyfish":
			_box(Vector3(1.06, 0.28, 1.06), Vector3(0, 0.86, 0), m1)
			_box(Vector3(0.76, 0.32, 0.76), Vector3(0, 1.06, 0), m_glow)
			_box(Vector3(1.22, 0.14, 1.22), Vector3(0, 0.70, 0), m2)
			for i in range(8):
				var ang: float = i * TAU / 8.0
				_box(Vector3(0.08, 0.76, 0.08), Vector3(cos(ang) * 0.40, 0.36, sin(ang) * 0.40), m_glow if i % 2 == 0 else m2)

		"gomtuu":
			_box(Vector3(0.78, 0.56, 1.48), Vector3(0, 0.54, 0), m1)
			for i in range(5):
				_box(Vector3(0.90, 0.16, 0.18), Vector3(0, 0.60, -0.52 + i * 0.26), m2)
			_box(Vector3(0.46, 0.32, 0.28), Vector3(0, 0.54, -0.78), m_glow)
			for sx: float in [-1.0, 1.0]:
				_box(Vector3(0.56, 0.12, 0.66), Vector3(sx * 0.54, 0.52, 0.44), m2, Vector3(0, sx * 0.30, 0))

		"exocomp":
			_box(Vector3(0.46, 0.36, 0.52), Vector3(0, 0.50, 0), m1)
			_box(Vector3(0.54, 0.24, 0.38), Vector3(0, 0.50, 0), m1)
			_box(Vector3(0.26, 0.14, 0.10), Vector3(0, 0.54, -0.26), m_glow)
			_box(Vector3(0.16, 0.20, 0.20), Vector3(0, 0.30, -0.18), m2)

		"spot_cat":
			# Tabby cat with rooted pointed ears & upright tail attached directly to rear!
			var q := _quadruped_base(0.28, 0.24, 0.62, 0.28, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var ht: float = q["head_top"]
			for sx: float in [-0.08, 0.08]:
				_box(Vector3(0.075, 0.12, 0.06), Vector3(sx, ht + 0.03, hc.z + 0.02), m1)
			_connect_limb(Vector3(0, q["body_top"] - 0.06, q["body_back"] - 0.03), Vector3(0, q["body_top"] + 0.26, q["body_back"] + 0.14), 0.075, 0.075, m2)

		"microbrain":
			_box(Vector3(0.86, 0.16, 0.86), Vector3(0, 0.08, 0), m2)
			for i in range(7):
				var ang: float = i * TAU / 7.0
				_box(Vector3(0.16, 0.48 + (i % 3) * 0.18, 0.16), Vector3(cos(ang) * 0.24, 0.34, sin(ang) * 0.24), m1 if i % 2 == 0 else m_glow, Vector3(0.20, ang, 0.16))

		"calamarain":
			for i in range(6):
				var r := 0.22 + i * 0.14
				_box(Vector3(r * 1.4, 0.18, r * 1.4), Vector3(sin(i * 1.1) * 0.10, 0.20 + i * 0.18, cos(i * 1.1) * 0.10), m_glow if i % 2 == 0 else m1, Vector3(0, i * 0.55, 0))

		"armus_tar":
			_box(Vector3(1.24, 0.12, 1.24), Vector3(0, 0.06, 0), m1)
			_box(Vector3(0.56, 0.60, 0.46), Vector3(0, 0.38, 0), m1)
			_box(Vector3(0.48, 0.58, 0.38), Vector3(0, 0.90, -0.04), m2)
			_box(Vector3(0.32, 0.34, 0.30), Vector3(0, 1.32, -0.06), m1)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.20, 1.08, -0.04), Vector3(sx * 0.36, 0.72, -0.22), 0.16, 0.16, m1)

		"spaceborn_junior":
			_box(Vector3(0.52, 0.28, 1.08), Vector3(0, 0.54, 0), m1)
			_box(Vector3(0.14, 0.34, 0.46), Vector3(0, 0.74, 0.08), m2)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.20, 0.54, 0.0), Vector3(sx * 1.02, 0.60, 0.14), 0.74, 0.10, m1)
			_box(Vector3(0.14, 0.10, 0.94), Vector3(0, 0.50, 0.92), m_glow)

		"nanite_swarm":
			_box(Vector3(0.22, 0.22, 0.22), Vector3(0, 0.62, 0), m_glow)
			for i in range(14):
				var a: float = i * TAU / 14.0
				var r: float = 0.34 + (i % 3) * 0.14
				var y: float = 0.34 + ((i * 5) % 7) * 0.11
				_box(Vector3(0.08, 0.08, 0.08), Vector3(cos(a) * r, y, sin(a) * r), m1 if i % 2 == 0 else m_glow)

		"baku_rhinoceroid":
			var q := _quadruped_base(0.66, 0.50, 1.02, 0.40, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var ht: float = q["head_top"]
			for sx: float in [-0.16, 0.16]:
				# Sweeping horns rooted deeply inside the brow of the skull!
				_connect_limb(Vector3(sx, ht - 0.04, hc.z - 0.06), Vector3(sx * 1.85, ht + 0.28, hc.z - 0.26), 0.08, 0.08, m_bone)

		"dikironium_cloud":
			var puffs: Array[Vector3] = [
				Vector3(0, 0.64, 0), Vector3(0.36, 0.72, 0.12), Vector3(-0.34, 0.60, -0.14),
				Vector3(0.16, 0.90, -0.10), Vector3(-0.18, 0.82, 0.20), Vector3(0.0, 0.44, 0.24),
			]
			for i in range(puffs.size()):
				var sz := 0.50 if i == 0 else (0.36 + (i % 2) * 0.08)
				_box(Vector3(sz * 1.2, sz * 0.85, sz), puffs[i], m_glow if i % 2 == 0 else m1)

		# --- DS9 ---
		"cardassian_vole":
			_box(Vector3(0.30, 0.22, 0.56), Vector3(0, 0.24, 0), m1)
			_box(Vector3(0.20, 0.16, 0.26), Vector3(0, 0.22, -0.34), m2)
			for sx: float in [-1.0, 1.0]:
				for i in range(3):
					_box(Vector3(0.10, 0.20, 0.09), Vector3(sx * 0.14, 0.10, -0.18 + i * 0.18), m2)
			_box(Vector3(0.06, 0.06, 0.48), Vector3(0, 0.18, 0.46), m2)

		"bajoran_palukoo":
			# Six-legged coastal spider-crab with solidly anchored leg segments & pincers!
			_box(Vector3(0.56, 0.24, 0.54), Vector3(0, 0.28, 0), m1)
			for sx: float in [-1.0, 1.0]:
				for i in range(3):
					var z: float = -0.18 + i * 0.18
					_connect_limb(Vector3(sx * 0.22, 0.24, z), Vector3(sx * 0.52, 0.06, z), 0.08, 0.08, m2)
				_connect_limb(Vector3(sx * 0.20, 0.24, -0.22), Vector3(sx * 0.28, 0.22, -0.48), 0.13, 0.11, m2)
				_box(Vector3(0.06, 0.14, 0.06), Vector3(sx * 0.12, 0.42, -0.18), m_eye)

		"trill_symbiont":
			_box(Vector3(0.38, 0.26, 0.44), Vector3(0, 0.24, -0.54), m1)
			for i in range(5):
				var z: float = -0.24 + i * 0.23
				var w: float = 0.32 - i * 0.042
				_box(Vector3(w, 0.22 - i * 0.02, 0.28), Vector3(sin(i * 0.75) * 0.07, 0.22, z), m1 if i % 2 == 0 else m2)
				_box(Vector3(0.06, 0.18, 0.24), Vector3(sin(i * 0.75) * 0.07, 0.34, z), m_glow)

		"wormhole_prophet":
			_box(Vector3(0.28, 1.38, 0.28), Vector3(0, 0.78, 0), m_glow)
			for r_i in range(3):
				var y: float = 0.42 + r_i * 0.36
				for k in range(8):
					var a: float = k * TAU / 8.0
					_box(Vector3(0.14, 0.08, 0.14), Vector3(cos(a) * 0.56, y, sin(a) * 0.56), m2 if r_i == 1 else m1)

		"pah_wraith_spark":
			_box(Vector3(0.46, 0.38, 0.46), Vector3(0, 0.36, 0), m1)
			for i in range(5):
				var a: float = i * TAU / 5.0
				_box(Vector3(0.16, 0.72 + (i % 2) * 0.24, 0.16), Vector3(cos(a) * 0.18, 0.66, sin(a) * 0.18), m_glow, Vector3(0.20, a, 0.16))

		"baby_changeling":
			_box(Vector3(0.68, 0.12, 0.68), Vector3(0, 0.06, 0), m1)
			_box(Vector3(0.24, 0.36, 0.24), Vector3(0, 0.28, 0), m1)
			_box(Vector3(0.52, 0.28, 0.52), Vector3(0, 0.54, 0), m1)
			_box(Vector3(0.36, 0.18, 0.36), Vector3(0, 0.72, 0), m_glow)

		"ferengi_tube_grub":
			for i in range(6):
				var a: float = -0.85 + i * 0.34
				_box(Vector3(0.28, 0.24, 0.28), Vector3(sin(a) * 0.24, 0.14, cos(a) * 0.42 - 0.16), m1 if i % 2 == 0 else m2, Vector3(0, a, 0))

		"andorian_snow_beetle":
			# Domed faceted crystal scarab shell + rhino horn firmly rooted in carapace + 6 anchored legs!
			_box(Vector3(0.62, 0.32, 0.78), Vector3(0, 0.28, 0), m1)
			_box(Vector3(0.46, 0.18, 0.58), Vector3(0, 0.46, 0.04), m_glow)
			_connect_limb(Vector3(0, 0.30, -0.32), Vector3(0, 0.54, -0.58), 0.10, 0.10, m_glow) # rhino horn solidly rooted!
			for sx: float in [-1.0, 1.0]:
				for i in range(3):
					var z: float = -0.22 + i * 0.22
					_connect_limb(Vector3(sx * 0.26, 0.22, z), Vector3(sx * 0.52, 0.06, z), 0.09, 0.09, m2)

		"risa_sunbird":
			_box(Vector3(0.24, 0.22, 0.46), Vector3(0, 0.34, 0), m1)
			_box(Vector3(0.18, 0.18, 0.22), Vector3(0, 0.40, -0.26), m1)
			_box(Vector3(0.06, 0.06, 0.28), Vector3(0, 0.39, -0.44), m_bone)
			_box(Vector3(0.07, 0.18, 0.14), Vector3(0, 0.52, -0.25), m_glow)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.08, 0.36, 0.0), Vector3(sx * 0.64, 0.46, 0.04), 0.26, 0.055, m2)
				_box(Vector3(0.07, 0.05, 0.76), Vector3(sx * 0.08, 0.32, 0.52), m_glow)

		"romulan_flitter":
			_box(Vector3(0.24, 0.16, 0.64), Vector3(0, 0.36, 0), m1)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.08, 0.36, 0.02), Vector3(sx * 0.78, 0.40, 0.10), 0.62, 0.05, m2)
				_connect_limb(Vector3(sx * 0.72, 0.40, 0.10), Vector3(sx * 1.12, 0.42, 0.22), 0.38, 0.045, m_glow)
			_box(Vector3(0.07, 0.07, 0.66), Vector3(0, 0.35, 0.58), m1)

		# --- VOYAGER ---
		"macrovirus":
			_box(Vector3(0.56, 0.56, 0.56), Vector3(0, 0.62, 0), m1)
			_box(Vector3(0.66, 0.36, 0.36), Vector3(0, 0.62, 0), m2)
			for i in range(6):
				var a: float = i * TAU / 6.0
				_connect_limb(Vector3(0, 0.62, 0), Vector3(cos(a) * 0.62, 0.62, sin(a) * 0.62), 0.08, 0.08, m_glow)
				_connect_limb(Vector3(0, 0.62, 0), Vector3(cos(a) * 0.32, 0.62 + (0.48 if i % 2 == 0 else -0.48), sin(a) * 0.32), 0.08, 0.08, m_glow)

		"species8472_stalker":
			# Tripedal predatory bio-leaper with solid 3-way pelvis connecting torso to all 3 legs!
			_box(Vector3(0.48, 0.68, 0.38), Vector3(0, 0.96, 0), m1)
			_box(Vector3(0.48, 0.26, 0.52), Vector3(0, 0.64, -0.05), m1) # solid triped pelvis!
			_box(Vector3(0.24, 0.18, 0.24), Vector3(0, 1.32, -0.04), m1) # neck
			_box(Vector3(0.32, 0.40, 0.42), Vector3(0, 1.48, -0.06), m1)
			_box(Vector3(0.12, 0.24, 0.52), Vector3(0, 1.68, -0.08), m2)
			for lp: Vector3 in [Vector3(-0.18, 0.32, 0.10), Vector3(0.18, 0.32, 0.10), Vector3(0, 0.32, -0.22)]:
				_connect_limb(Vector3(lp.x * 0.8, 0.64, lp.z * 0.8), Vector3(lp.x, 0.04, lp.z), 0.14, 0.14, m2)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.22, 1.14, -0.04), Vector3(sx * 0.34, 0.72, -0.34), 0.12, 0.14, m1)
				_box(Vector3(0.12, 0.16, 0.22), Vector3(sx * 0.34, 0.72, -0.38), m_glow)

		"pitcher_plant_entity":
			for i in range(5):
				var s := 0.38 + i * 0.22
				_box(Vector3(s, 0.26, s), Vector3(0, 0.30 + i * 0.22, 0), m1 if i % 2 == 0 else m2)
			_box(Vector3(0.68, 0.20, 0.68), Vector3(0, 1.24, 0), m_glow)
			for i in range(4):
				var a: float = i * PI * 0.5
				_connect_limb(Vector3(cos(a) * 0.44, 1.18, sin(a) * 0.44), Vector3(cos(a) * 0.64, 1.66, sin(a) * 0.64), 0.10, 0.10, m2)

		"nucleogenic_entity":
			for i in range(10):
				var a: float = i * 0.72
				_box(Vector3(0.18, 0.18, 0.18), Vector3(cos(a) * 0.36, 0.22 + i * 0.12, sin(a) * 0.36), m_glow if i % 2 == 0 else m1, Vector3(a, a, 0))

		"talaxian_furfly":
			_box(Vector3(0.36, 0.34, 0.52), Vector3(0, 0.42, 0), m1)
			_box(Vector3(0.38, 0.36, 0.12), Vector3(0, 0.42, 0.04), m2)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.14, 0.54, -0.06), Vector3(sx * 0.50, 0.68, -0.08), 0.20, 0.045, m_glow)
				_connect_limb(Vector3(sx * 0.14, 0.52, 0.12), Vector3(sx * 0.40, 0.62, 0.16), 0.16, 0.045, m_glow)
				_connect_limb(Vector3(sx * 0.08, 0.52, -0.22), Vector3(sx * 0.14, 0.68, -0.34), 0.045, 0.045, m2)

		"voth_saurian_mount":
			var q := _quadruped_base(0.62, 0.48, 1.08, 0.48, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var ht: float = q["head_top"]
			_box(Vector3(0.16, 0.30, 0.48), Vector3(0, ht + 0.04, hc.z + 0.04), m2, Vector3(-0.32, 0, 0))
			_connect_limb(Vector3(0, q["body_top"] - 0.16, q["body_back"] - 0.08), Vector3(0, q["body_top"] - 0.24, q["body_back"] + 0.82), 0.24, 0.24, m1)

		"silver_blood_mimic":
			_box(Vector3(0.96, 0.16, 0.96), Vector3(0, 0.08, 0), m1)
			for i in range(5):
				var a: float = i * TAU / 5.0
				_connect_limb(Vector3(cos(a) * 0.24, 0.10, sin(a) * 0.24), Vector3(cos(a) * 0.32, 0.48 + (i % 3) * 0.20, sin(a) * 0.32), 0.18, 0.18, m1)
			_box(Vector3(0.36, 0.72, 0.36), Vector3(0, 0.44, 0), m_glow)

		"chaotica_bot":
			_box(Vector3(0.54, 0.64, 0.44), Vector3(0, 0.82, 0), m1)
			_box(Vector3(0.28, 0.20, 0.08), Vector3(0, 0.88, -0.22), m_glow)
			_box(Vector3(0.20, 0.14, 0.20), Vector3(0, 1.16, 0), m2) # neck collar solidly bridging head & torso!
			_box(Vector3(0.36, 0.34, 0.34), Vector3(0, 1.34, 0), m1)
			_box(Vector3(0.28, 0.08, 0.08), Vector3(0, 1.38, -0.17), m_glow)
			_box(Vector3(0.06, 0.26, 0.06), Vector3(0, 1.58, 0), m2)
			for sx: float in [-1.0, 1.0]:
				_box(Vector3(0.20, 0.14, 0.18), Vector3(sx * 0.30, 1.02, 0), m2) # shoulder joint
				_box(Vector3(0.16, 0.56, 0.16), Vector3(sx * 0.36, 0.80, 0), m2)
				_box(Vector3(0.20, 0.56, 0.22), Vector3(sx * 0.16, 0.28, 0), m2)

		"kazon_desert_hound":
			var q := _quadruped_base(0.30, 0.30, 0.84, 0.46, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var hf: float = q["head_front"]
			var ht: float = q["head_top"]
			_box(Vector3(0.17, 0.16, 0.28), Vector3(0, hc.y - 0.02, hf - 0.06), m1) # long jackal snout rooted in head
			for sx: float in [-0.08, 0.08]:
				_box(Vector3(0.065, 0.24, 0.07), Vector3(sx, ht + 0.07, hc.z + 0.02), m2) # huge upright jackal ears rooted in skull!
			for i in range(4):
				_box(Vector3(0.07, 0.12, 0.14), Vector3(0, q["body_top"] + 0.03, -0.26 + i * 0.19), m_bone)

		"borg_spider_drone":
			# 8 articulated dark cyber-legs bridged cleanly through thigh + shin joints!
			_box(Vector3(0.42, 0.24, 0.48), Vector3(0, 0.30, 0), m1)
			_box(Vector3(0.16, 0.14, 0.12), Vector3(0, 0.32, -0.24), m_glow)
			for sx: float in [-1.0, 1.0]:
				for i in range(4):
					var z: float = -0.20 + i * 0.135
					var hip := Vector3(sx * 0.18, 0.28, z)
					var knee := Vector3(sx * 0.46, 0.38, z)
					var foot := Vector3(sx * 0.56, 0.02, z)
					_connect_limb(hip, knee, 0.06, 0.06, m2)
					_connect_limb(knee, foot, 0.055, 0.055, m2)

		"ocampa_glowmoth":
			_box(Vector3(0.18, 0.18, 0.46), Vector3(0, 0.44, 0), m2)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.06, 0.46, -0.06), Vector3(sx * 0.64, 0.56, -0.08), 0.38, 0.045, m_glow)
				_connect_limb(Vector3(sx * 0.06, 0.44, 0.18), Vector3(sx * 0.48, 0.48, 0.26), 0.30, 0.045, m1)
				_connect_limb(Vector3(sx * 0.05, 0.50, -0.20), Vector3(sx * 0.14, 0.64, -0.34), 0.05, 0.05, m_glow)

		"krenim_chrono_jelly":
			_box(Vector3(0.40, 0.18, 0.92), Vector3(0, 0.54, 0), m1)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.14, 0.56, -0.06), Vector3(sx * 1.02, 0.64, 0.06), 0.52, 0.06, m1)
				_connect_limb(Vector3(sx * 0.14, 0.50, 0.36), Vector3(sx * 0.78, 0.44, 0.52), 0.36, 0.05, m_glow)
			for echo in range(3):
				_box(Vector3(0.32 - echo * 0.08, 0.08, 0.18), Vector3(0, 0.52, 0.72 + echo * 0.28), m_glow)

		"sikarian_song_lizard":
			_box(Vector3(0.32, 0.18, 0.68), Vector3(0, 0.18, 0), m1)
			_box(Vector3(0.24, 0.18, 0.28), Vector3(0, 0.22, -0.40), m1)
			_box(Vector3(0.52, 0.34, 0.08), Vector3(0, 0.26, -0.30), m_glow) # neck frill rooted on neck
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-0.22, 0.22]:
					_connect_limb(Vector3(sx * 0.14, 0.16, sz), Vector3(sx * 0.34, 0.04, sz), 0.09, 0.09, m2)
			_connect_limb(Vector3(0, 0.16, 0.30), Vector3(0.14, 0.14, 0.76), 0.10, 0.10, m2)

		"fair_haven_setter":
			var q := _quadruped_base(0.32, 0.28, 0.74, 0.36, m1, m2, m_eye)
			var hc: Vector3 = q["head_center"]
			var hf: float = q["head_front"]
			_box(Vector3(0.18, 0.15, 0.24), Vector3(0, hc.y - 0.03, hf - 0.05), m1) # setter muzzle
			for sx: float in [-0.13, 0.13]:
				_box(Vector3(0.07, 0.22, 0.12), Vector3(sx, hc.y - 0.02, hc.z + 0.02), m2, Vector3(0, 0, sx * 0.16)) # floppy ears rooted on head
			_connect_limb(Vector3(0, q["body_top"] - 0.08, q["body_back"] - 0.04), Vector3(0, q["body_top"] + 0.06, q["body_back"] + 0.38), 0.09, 0.10, m2)

		"quantum_anomaly_wisp":
			_box(Vector3(0.36, 0.36, 0.36), Vector3(0, 0.74, 0), m_glow, Vector3(0.78, 0.78, 0.78))
			for ring in range(2):
				for i in range(12):
					var a: float = i * TAU / 12.0
					var p := Vector3(cos(a) * 0.66, 0.74 + sin(a) * 0.66, 0) if ring == 0 else Vector3(cos(a) * 0.54, 0.74, sin(a) * 0.54)
					_box(Vector3(0.10, 0.10, 0.10), p, m1 if ring == 0 else m2)

		# --- SUBTERRANEAN CAVE & ANCIENT DUNGEON FAUNA ---
		"glow_mycelite":
			# Bioluminescent domed mushroom walker with 4 root-legs & under-cap spore lamps!
			_box(Vector3(0.32, 0.44, 0.32), Vector3(0, 0.38, 0), m1)
			_box(Vector3(0.92, 0.22, 0.92), Vector3(0, 0.66, 0), m2)
			_box(Vector3(0.66, 0.18, 0.66), Vector3(0, 0.84, 0), m_glow)
			_box(Vector3(0.34, 0.12, 0.34), Vector3(0, 0.96, 0), m2)
			for i in range(4):
				var a: float = i * PI * 0.5 + 0.4
				_connect_limb(Vector3(cos(a) * 0.12, 0.24, sin(a) * 0.12), Vector3(cos(a) * 0.38, 0.04, sin(a) * 0.38), 0.11, 0.11, m1)
				_box(Vector3(0.10, 0.16, 0.10), Vector3(cos(a) * 0.34, 0.52, sin(a) * 0.34), m_glow)
			for sx: float in [-0.08, 0.08]:
				_box(Vector3(0.06, 0.06, 0.06), Vector3(sx, 0.42, -0.17), m_eye)

		"crystal_crawler":
			# Faceted 6-legged dilithium crystal cluster mite with mandibles!
			_box(Vector3(0.46, 0.26, 0.58), Vector3(0, 0.26, 0), m1)
			for i in range(5):
				var a: float = i * TAU / 5.0
				_connect_limb(Vector3(cos(a) * 0.10, 0.32, sin(a) * 0.12), Vector3(cos(a) * 0.28, 0.72 + (i % 2) * 0.16, sin(a) * 0.28), 0.12, 0.12, m_glow)
			for sx: float in [-1.0, 1.0]:
				for i in range(3):
					var z: float = -0.20 + i * 0.20
					_connect_limb(Vector3(sx * 0.20, 0.22, z), Vector3(sx * 0.50, 0.04, z), 0.08, 0.08, m2)
				_connect_limb(Vector3(sx * 0.12, 0.24, -0.26), Vector3(sx * 0.16, 0.22, -0.48), 0.07, 0.07, m_glow)

		"cavern_glider":
			# Wide bioluminescent cavern echo-ray with ribbed wings & whip tail!
			_box(Vector3(0.42, 0.18, 0.76), Vector3(0, 0.52, 0), m1)
			_box(Vector3(0.18, 0.14, 0.54), Vector3(0, 0.62, 0.04), m_glow)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.18, 0.52, -0.08), Vector3(sx * 0.88, 0.58, 0.08), 0.54, 0.07, m1)
				_connect_limb(Vector3(sx * 0.82, 0.58, 0.08), Vector3(sx * 1.24, 0.54, 0.26), 0.28, 0.05, m_glow)
				_box(Vector3(0.07, 0.07, 0.07), Vector3(sx * 0.14, 0.56, -0.38), m_eye)
			_connect_limb(Vector3(0, 0.50, 0.34), Vector3(0, 0.44, 1.08), 0.07, 0.07, m2)

		"obsidian_wyrm":
			# Armored basalt & glowing magma-ring subterranean wyrm with horned drill head!
			_box(Vector3(0.42, 0.36, 0.44), Vector3(0, 0.26, -0.78), m1)
			for sx: float in [-1.0, 1.0]:
				_connect_limb(Vector3(sx * 0.16, 0.34, -0.82), Vector3(sx * 0.30, 0.50, -0.62), 0.09, 0.09, m_glow)
				_box(Vector3(0.08, 0.10, 0.18), Vector3(sx * 0.14, 0.20, -1.04), m_glow)
			for i in range(7):
				var z: float = -0.50 + i * 0.26
				var sx_off: float = sin(i * 0.85) * 0.16
				var w: float = 0.38 - i * 0.032
				_box(Vector3(w, 0.30 - i * 0.02, 0.32), Vector3(sx_off, 0.20, z), m1 if i % 2 == 0 else m_glow)
				_box(Vector3(0.10, 0.14, 0.14), Vector3(sx_off, 0.36 - i * 0.015, z), m2)

		"iconian_sentinel":
			# Geometric ancient Iconian vault guardian: obsidian-and-amber octa-core with 4 strutted fins!
			_box(Vector3(0.46, 0.58, 0.46), Vector3(0, 0.68, 0), m1)
			_box(Vector3(0.32, 0.32, 0.52), Vector3(0, 0.68, 0), m_glow)
			_box(Vector3(0.52, 0.32, 0.32), Vector3(0, 0.68, 0), m2)
			for i in range(4):
				var a: float = i * PI * 0.5 + 0.785
				var root_p := Vector3(cos(a) * 0.22, 0.68, sin(a) * 0.22)
				var mid_p := Vector3(cos(a) * 0.56, 0.68, sin(a) * 0.56)
				_connect_limb(root_p, mid_p, 0.08, 0.08, m2)
				_box(Vector3(0.12, 0.54, 0.12), mid_p, m1)
				_box(Vector3(0.14, 0.12, 0.14), mid_p + Vector3(0, 0.28, 0), m_glow)

		"spore_jelly":
			# Translucent domed cavern lantern medusa with 6 thick glowing tentacles!
			_box(Vector3(0.68, 0.34, 0.68), Vector3(0, 0.88, 0), m1, Vector3.ZERO, "body")
			_box(Vector3(0.48, 0.22, 0.48), Vector3(0, 1.08, 0), m2, Vector3.ZERO, "body")
			_box(Vector3(0.34, 0.28, 0.34), Vector3(0, 0.82, 0), m_glow)
			for i in range(6):
				var a: float = i * TAU / 6.0
				var top_p := Vector3(cos(a) * 0.26, 0.76, sin(a) * 0.26)
				var bot_p := Vector3(cos(a) * 0.32, 0.16 + (i % 2) * 0.12, sin(a) * 0.32)
				_connect_limb(top_p, bot_p, 0.08, 0.08, m_glow if i % 2 == 0 else m2, "tentacle", float(i) * 0.9)

		# --- AQUATIC OCEAN, REEF & SYMBIONT-POOL WILDLIFE ---
		"risa_reef_manta":
			# Sculpted graceful diamond-wing coral reef ray with sweeping gliding wings & long whip tail!
			_box(Vector3(0.48, 0.20, 0.86), Vector3(0, 0.48, 0), m1, Vector3.ZERO, "body")
			_box(Vector3(0.28, 0.14, 0.42), Vector3(0, 0.56, -0.14), m2)
			for sx: float in [-1.0, 1.0]:
				var wrole := "wing_l" if sx < 0.0 else "wing_r"
				_connect_limb(Vector3(sx * 0.16, 0.48, -0.14), Vector3(sx * 0.92, 0.52, 0.06), 0.58, 0.08, m1, wrole)
				_connect_limb(Vector3(sx * 0.82, 0.52, 0.06), Vector3(sx * 1.28, 0.48, 0.24), 0.30, 0.055, m2, wrole)
				_connect_limb(Vector3(sx * 0.12, 0.46, -0.36), Vector3(sx * 0.20, 0.44, -0.62), 0.09, 0.07, m_glow)
				_box(Vector3(0.07, 0.07, 0.07), Vector3(sx * 0.16, 0.54, -0.34), m_eye)
			_connect_limb(Vector3(0, 0.46, 0.38), Vector3(0, 0.42, 1.32), 0.07, 0.07, m_glow, "tail")

		"cetacean_dolphin":
			# Streamlined Starfleet Cetacean Ops Bottlenose with swept dorsal fin, pectoral flippers & fluke tail!
			_box(Vector3(0.44, 0.42, 1.18), Vector3(0, 0.50, 0), m1, Vector3.ZERO, "body")
			_box(Vector3(0.36, 0.24, 0.98), Vector3(0, 0.38, -0.04), m2)
			_box(Vector3(0.32, 0.30, 0.44), Vector3(0, 0.54, -0.62), m1, Vector3.ZERO, "head")
			_box(Vector3(0.16, 0.13, 0.38), Vector3(0, 0.46, -0.92), m1, Vector3.ZERO, "head") # bottlenose rostrum
			_connect_limb(Vector3(0, 0.66, 0.0), Vector3(0, 0.94, 0.24), 0.10, 0.22, m1) # swept dorsal fin
			for sx: float in [-1.0, 1.0]:
				var wrole := "wing_l" if sx < 0.0 else "wing_r"
				_connect_limb(Vector3(sx * 0.18, 0.40, -0.18), Vector3(sx * 0.54, 0.24, 0.06), 0.22, 0.07, m1, wrole)
				_box(Vector3(0.06, 0.06, 0.06), Vector3(sx * 0.16, 0.56, -0.72), m_eye)
			_connect_limb(Vector3(0, 0.48, 0.52), Vector3(0, 0.48, 1.10), 0.24, 0.22, m1, "tail")
			_box(Vector3(0.74, 0.09, 0.28), Vector3(0, 0.48, 1.16), m2, Vector3.ZERO, "tail") # horizontal tail fluke

		"trill_pool_nautilus":
			# Spiral-shelled glowing chambered cephalopod drifting in symbiont pools & lagoons!
			_box(Vector3(0.46, 0.58, 0.62), Vector3(0, 0.58, 0.08), m1, Vector3.ZERO, "body")
			_box(Vector3(0.52, 0.36, 0.38), Vector3(0, 0.64, 0.22), m2, Vector3.ZERO, "body")
			_box(Vector3(0.32, 0.28, 0.34), Vector3(0, 0.46, -0.26), m_glow, Vector3.ZERO, "head")
			for sx: float in [-0.14, 0.14]:
				_box(Vector3(0.08, 0.08, 0.08), Vector3(sx, 0.52, -0.34), m_eye)
			for i in range(6):
				var a: float = -0.8 + i * 0.32
				_connect_limb(Vector3(sin(a) * 0.12, 0.42, -0.36), Vector3(sin(a) * 0.26, 0.24 + (i % 2) * 0.14, -0.78), 0.065, 0.065, m_glow if i % 2 == 0 else m2, "tentacle", float(i) * 0.7)

		"bajor_koi_leviathan":
			# Flowing golden-orange & crimson finned ribbon-fish!
			_box(Vector3(0.30, 0.30, 0.44), Vector3(0, 0.46, -0.64), m1, Vector3.ZERO, "head")
			for sx: float in [-1.0, 1.0]:
				_box(Vector3(0.06, 0.06, 0.06), Vector3(sx * 0.14, 0.50, -0.76), m_eye)
				_connect_limb(Vector3(sx * 0.10, 0.40, -0.78), Vector3(sx * 0.28, 0.32, -0.96), 0.045, 0.045, m2, "tentacle") # koi barbels!
				var wrole := "wing_l" if sx < 0.0 else "wing_r"
				_connect_limb(Vector3(sx * 0.14, 0.40, -0.32), Vector3(sx * 0.48, 0.34, -0.06), 0.26, 0.06, m2, wrole)
			for i in range(6):
				var z: float = -0.36 + i * 0.26
				var sx_o: float = sin(i * 0.75) * 0.10
				var w: float = 0.28 - i * 0.032
				_box(Vector3(w, 0.30 - i * 0.025, 0.34), Vector3(sx_o, 0.46, z), m1 if i % 2 == 0 else m2, Vector3.ZERO, "tail", float(i) * 0.65)
				_box(Vector3(0.06, 0.26, 0.28), Vector3(sx_o, 0.66 - i * 0.02, z), m_glow, Vector3.ZERO, "tail", float(i) * 0.65)
			_box(Vector3(0.08, 0.48, 0.36), Vector3(0, 0.46, 1.24), m_glow, Vector3.ZERO, "tail", 4.0)

		"andorian_ice_jelly":
			# Translucent arctic crystal-blue dome medusa with trailing luminous frost ribbons!
			_box(Vector3(0.76, 0.38, 0.76), Vector3(0, 0.92, 0), m1, Vector3.ZERO, "body")
			_box(Vector3(0.56, 0.24, 0.56), Vector3(0, 1.12, 0), m_glow, Vector3.ZERO, "body")
			_box(Vector3(0.84, 0.12, 0.84), Vector3(0, 0.76, 0), m2, Vector3.ZERO, "body")
			for i in range(8):
				var a: float = i * TAU / 8.0
				_connect_limb(Vector3(cos(a) * 0.30, 0.76, sin(a) * 0.30), Vector3(cos(a) * 0.22, 0.08 + (i % 2) * 0.14, sin(a) * 0.22), 0.065, 0.065, m_glow if i % 2 == 0 else m2, "tentacle", float(i) * 0.8)

		"deep_angler_leviathan":
			# Sculpted deep-water fish with wide jaws, spiny pectoral fins & arched glowing forehead lure!
			_box(Vector3(0.54, 0.52, 0.78), Vector3(0, 0.50, 0), m1, Vector3.ZERO, "body")
			_box(Vector3(0.46, 0.22, 0.42), Vector3(0, 0.34, -0.34), m2, Vector3.ZERO, "head") # protruding lower jaw
			for sx: float in [-1.0, 1.0]:
				var wrole := "wing_l" if sx < 0.0 else "wing_r"
				_connect_limb(Vector3(sx * 0.24, 0.44, -0.02), Vector3(sx * 0.60, 0.38, 0.22), 0.26, 0.08, m2, wrole)
				_box(Vector3(0.08, 0.08, 0.08), Vector3(sx * 0.20, 0.58, -0.32), m_eye)
				_box(Vector3(0.05, 0.12, 0.05), Vector3(sx * 0.14, 0.42, -0.48), m_bone)
			# Arched bioluminescent angler lure stalk & glowing lantern orb!
			_connect_limb(Vector3(0, 0.72, -0.18), Vector3(0, 0.96, -0.56), 0.05, 0.05, m2)
			_connect_limb(Vector3(0, 0.96, -0.56), Vector3(0, 0.78, -0.78), 0.05, 0.05, m2)
			_box(Vector3(0.18, 0.18, 0.18), Vector3(0, 0.74, -0.80), m_glow, Vector3.ZERO, "head")
			_connect_limb(Vector3(0, 0.50, 0.34), Vector3(0, 0.50, 0.84), 0.18, 0.28, m1, "tail")
			_box(Vector3(0.09, 0.52, 0.32), Vector3(0, 0.50, 0.92), m2, Vector3.ZERO, "tail")

		_:
			_quadruped_base(0.42, 0.34, 0.80, 0.34, m1, m2, m_eye)

	_anim_root.scale = Vector3.ONE * clampf(sc, 0.55, 1.48)


func _quadruped_base(bw: float, bh: float, bl: float, lh: float, m1: Material, m2: Material, m_eye: Material) -> Dictionary:
	var body_y := lh + bh * 0.5
	var body_top := lh + bh
	var body_front := -bl * 0.5
	var body_back := bl * 0.5
	_box(Vector3(bw, bh, bl), Vector3(0, body_y, 0), m1, Vector3.ZERO, "body")

	var hw := bw * 0.76
	var hh := bh * 0.78
	var hd := 0.36
	var hc := Vector3(0, lh + bh * 0.72, body_front - hd * 0.28)
	# Solid sculpted neck bridging body front into head
	_box(Vector3(hw * 0.82, hh * 0.82, 0.28), Vector3(0, body_y + bh * 0.14, body_front + 0.02), m1)
	_box(Vector3(hw, hh, hd), hc, m1, Vector3.ZERO, "head")

	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var lrole := "leg_a" if (sx * sz > 0.0) else "leg_b"
			_box(Vector3(0.15, lh + 0.08, 0.15), Vector3(sx * bw * 0.36, (lh + 0.08) * 0.5, sz * bl * 0.35), m2, Vector3.ZERO, lrole)
		_box(Vector3(0.068, 0.068, 0.068), Vector3(sx * bw * 0.24, hc.y + hh * 0.14, hc.z - hd * 0.44), m_eye)

	return {
		"head_center": hc,
		"head_front": hc.z - hd * 0.5,
		"head_top": hc.y + hh * 0.5,
		"body_top": body_top,
		"body_front": body_front,
		"body_back": body_back,
	}


func _connect_limb(a: Vector3, b: Vector3, width: float, height: float, mat: Material, role: String = "", phase: float = 0.0) -> void:
	var diff := b - a
	var dist := diff.length()
	if dist < 0.001:
		return
	var mi := MeshInstance3D.new()
	var dir := diff / dist
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var bas := Basis.looking_at(dir, up)
	if _use_organic:
		mi.mesh = _get_unit_sphere()
		var sc := Vector3(width * 1.12, height * 1.12, dist + 0.14)
		mi.transform = Transform3D(bas.scaled_local(sc), (a + b) * 0.5)
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(width, height, dist + 0.08)
		mi.mesh = bm
		mi.transform = Transform3D(bas, (a + b) * 0.5)
	mi.material_override = mat
	_anim_root.add_child(mi)
	if role != "":
		_anim_parts.append({"node": mi, "role": role, "base_rot": mi.rotation, "base_scale": mi.scale, "phase": phase})


func _pick_texture(cid: String, plan: String) -> String:
	if cid in ["tribble", "sehlat", "mugato", "fair_haven_setter", "talaxian_furfly"]:
		return "cre_fur_shaggy"
	if cid == "spot_cat":
		return "cre_fur_tabby"
	if cid in ["klingon_targ", "baku_rhinoceroid", "kazon_desert_hound", "cardassian_vole", "le_matya"]:
		return "cre_fur_bristle"
	if cid == "horta_mother":
		return "skin_mineral_crust"
	if cid in ["humpback_whale", "cetacean_dolphin", "deep_angler_leviathan"]:
		return "cre_whale_mottled"
	if cid in ["risa_reef_manta", "andorian_ice_jelly", "trill_pool_nautilus", "bajor_koi_leviathan"]:
		return "skin_bio_veins"
	if cid in ["bajoran_palukoo", "ceti_eel", "andorian_snow_beetle"]:
		return "cre_carapace_shell"
	if cid in ["chaotica_bot", "exocomp", "borg_spider_drone", "nanite_swarm", "iconian_sentinel"]:
		return "cre_metal_bot"
	if cid == "obsidian_wyrm":
		return "skin_mineral_crust"
	if cid == "glow_mycelite":
		return "skin_bio_veins"
	if cid == "baby_changeling":
		return "skin_liquid_gold"
	if plan == "avian":
		return "cre_feathers"
	if plan in ["serpent", "insect_larva"]:
		return "cre_worm_rings"
	if plan == "ooze_crawler":
		return "cre_slime_ooze"
	if plan in ["crystal_snowflake", "crystal_cluster"]:
		return "cre_crystal_fractal"
	if plan == "energy_wisp":
		return "cre_energy_plasma"
	if plan in ["jelly_orb", "manta_space", "bio_shell", "triped_alien"]:
		return "skin_bio_veins"
	return "cre_scales_reptile"


func _bio_mat(catalog: Node, style: String, tint: Color, metal: float, em: Color, em_e: float) -> StandardMaterial3D:
	if catalog != null and catalog.has_method("get_bio_material"):
		var uv_s := 3.2 if style == "cre_scales_reptile" else 2.2
		return catalog.get_bio_material(style, tint, metal, em, em_e, uv_s)
	return _flat(tint, 0.72, metal, em, em_e)


func _box(sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, role: String = "", phase: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	if _use_organic:
		mi.mesh = _get_unit_sphere()
		mi.scale = sz * 1.08
	else:
		var bm := BoxMesh.new()
		bm.size = sz
		mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	_anim_root.add_child(mi)
	var eff_role := role
	if eff_role == "" and sz.x >= 0.42 and sz.y >= 0.24 and sz.z >= 0.42 and absf(pos.x) < 0.12:
		eff_role = "body"
	if eff_role != "":
		_anim_parts.append({"node": mi, "role": eff_role, "base_rot": rot, "base_scale": mi.scale, "phase": phase})


func _flat(col: Color, rough: float, metal: float, em: Color = Color.BLACK, em_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if em_energy > 0.0:
		m.emission_enabled = true
		m.emission = em
		m.emission_energy_multiplier = em_energy
	return m
