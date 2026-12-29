class_name VoxelShipBuilder
extends Node3D
## Builds 81 structurally unique, gap-free 3D modular voxel starships, shuttles, and stations
## from data/ships.json using baked 256x256 PBR materials.
## Every ship ID produces its own distinct canonical silhouette with zero floating gaps
## and zero erroneous center rear rocket thrusters.


static func build_ship(ship_def: Dictionary, catalog: Node) -> Node3D:
	var root := Node3D.new()
	var sid := String(ship_def.get("id", "starship"))
	root.name = sid

	var hull: Material = catalog.get_block_material(String(ship_def.get("hull_block", "sf_tng_hull")))
	var acc: Material = catalog.get_block_material(String(ship_def.get("accent_block", "sf_deflector_blue")))
	var glow: Material = catalog.get_block_material(String(ship_def.get("glow_block", "sf_warp_core")))
	var imp: Material = catalog.get_block_material("sf_impulse_red")
	var bus: Material = catalog.get_block_material("sf_bussard_red")

	match sid:
		# --- TOS & MOVIES I-VI FEDERATION ---
		"uss_enterprise_tos":
			_disc(root, Vector3(0, 0.38, -0.96), 1.04, 0.17, hull)
			_box(root, Vector3(0.30, 0.14, 0.30), Vector3(0, 0.52, -0.96), hull)
			_box(root, Vector3(0.40, 0.10, 0.16), Vector3(0, 0.39, 0.02), imp)
			_connect_strut(root, Vector3(0, 0.36, -0.35), Vector3(0, -0.24, 0.12), 0.24, 0.48, hull)
			_box(root, Vector3(0.44, 0.44, 1.44), Vector3(0, -0.26, 0.44), hull)
			_box(root, Vector3(0.32, 0.32, 0.18), Vector3(0, -0.26, -0.30), acc) # copper dish
			_nacelles_connected(root, Vector3(0.18, -0.20, 0.56), Vector3(0.94, 0.48, 1.06), 1.88, hull, glow, bus)

		"uss_enterprise_refit":
			_disc(root, Vector3(0, 0.38, -0.98), 1.08, 0.18, hull)
			_box(root, Vector3(0.38, 0.12, 0.42), Vector3(0, 0.52, -0.96), hull)
			_box(root, Vector3(0.46, 0.11, 0.16), Vector3(0, 0.38, 0.05), imp)
			# Swept dorsal neck with iconic torpedo launcher collar
			_connect_strut(root, Vector3(0, 0.36, -0.32), Vector3(0, -0.24, 0.06), 0.26, 0.58, hull)
			_box(root, Vector3(0.38, 0.16, 0.32), Vector3(0, 0.08, -0.28), acc) # torpedo pod
			_box(root, Vector3(0.48, 0.46, 1.54), Vector3(0, -0.26, 0.46), hull)
			_box(root, Vector3(0.38, 0.30, 0.14), Vector3(0, -0.26, -0.32), acc) # glowing blue dish
			_nacelles_connected(root, Vector3(0.20, -0.22, 0.46), Vector3(0.98, 0.54, 1.24), 1.98, hull, glow, glow, 0.18, 0.26)

		"uss_reliant":
			_disc(root, Vector3(0, 0.18, -0.24), 1.12, 0.22, hull)
			_box(root, Vector3(0.86, 0.26, 0.82), Vector3(0, 0.14, 0.42), hull)
			_box(root, Vector3(0.54, 0.11, 0.12), Vector3(0, 0.18, 0.84), imp)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.72, 0.16, 0.30), Vector3(s * 0.72, 0.66, 0.30), 0.16, 0.28, hull)
			_box(root, Vector3(1.62, 0.14, 0.28), Vector3(0, 0.66, 0.30), hull)
			_box(root, Vector3(0.48, 0.20, 0.44), Vector3(0, 0.68, 0.28), acc)
			_nacelles_connected(root, Vector3(0.36, 0.10, 0.48), Vector3(0.80, -0.28, 0.68), 1.48, hull, glow, bus)

		"uss_soyuz":
			# Miranda hull WITHOUT rollbar, featuring Bozeman's twin rear dorsal sensor cannons & comms fins
			_disc(root, Vector3(0, 0.18, -0.26), 1.10, 0.22, hull)
			_box(root, Vector3(0.92, 0.28, 0.94), Vector3(0, 0.14, 0.46), hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.14, 0.38, 0.56), Vector3(s * 0.66, 0.32, 0.62), acc) # tall aft sensor fins
				_box(root, Vector3(0.12, 0.12, 0.72), Vector3(s * 0.34, 0.34, 0.84), hull) # aft twin booms
			_nacelles_connected(root, Vector3(0.38, 0.08, 0.52), Vector3(0.86, -0.26, 0.68), 1.52, hull, glow, bus)

		"uss_excelsior":
			_disc(root, Vector3(0, 0.34, -1.04), 1.04, 0.19, hull)
			_box(root, Vector3(0.48, 0.18, 0.56), Vector3(0, 0.46, -0.84), hull) # terraced neck fairing
			_connect_strut(root, Vector3(0, 0.32, -0.35), Vector3(0, -0.24, -0.05), 0.36, 0.64, hull)
			_box(root, Vector3(0.52, 0.44, 1.98), Vector3(0, -0.26, 0.52), hull) # long sleek secondary hull
			_box(root, Vector3(0.40, 0.28, 0.14), Vector3(0, -0.26, -0.48), acc)
			_nacelles_connected(root, Vector3(0.24, -0.20, 0.42), Vector3(0.96, 0.32, 1.25), 2.18, hull, glow, glow, 0.20, 0.22)

		"uss_enterprise_b":
			# Excelsior Refit with iconic flared forward bow cheek sponsons & dorsal impulse blisters!
			_disc(root, Vector3(0, 0.34, -1.04), 1.08, 0.20, hull)
			_box(root, Vector3(0.54, 0.20, 0.62), Vector3(0, 0.48, -0.82), hull)
			_box(root, Vector3(0.68, 0.12, 0.16), Vector3(0, 0.35, -0.02), imp)
			_connect_strut(root, Vector3(0, 0.32, -0.35), Vector3(0, -0.24, -0.05), 0.40, 0.68, hull)
			_box(root, Vector3(0.56, 0.46, 2.04), Vector3(0, -0.26, 0.52), hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.22, 0.34, 0.72), Vector3(s * 0.36, -0.28, -0.18), hull) # Ent-B bow hull cheeks!
			_box(root, Vector3(0.46, 0.28, 0.14), Vector3(0, -0.26, -0.52), acc)
			_nacelles_connected(root, Vector3(0.26, -0.20, 0.42), Vector3(1.02, 0.36, 1.28), 2.22, hull, glow, glow, 0.20, 0.24)

		"uss_grissom":
			_disc(root, Vector3(0, 0.38, -0.28), 0.76, 0.16, hull)
			_box(root, Vector3(0.36, 0.24, 1.28), Vector3(0, -0.34, 0.10), hull)
			_box(root, Vector3(0.26, 0.16, 0.14), Vector3(0, -0.34, -0.56), acc)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.58, 0.36, 0.10), Vector3(s * 0.16, -0.32, 0.10), 0.14, 0.44, hull)
			_nacelles_connected(root, Vector3(0.56, 0.36, 0.20), Vector3(0.90, 0.36, 0.46), 1.18, hull, glow, bus)

		"uss_constellation":
			_disc(root, Vector3(0, 0.12, -0.52), 1.06, 0.26, hull) # chunky round saucer
			_box(root, Vector3(0.54, 0.38, 1.38), Vector3(0, 0.08, 0.46), hull)
			_box(root, Vector3(0.46, 0.14, 0.14), Vector3(0, 0.14, 1.16), imp)
			_nacelles_connected(root, Vector3(0.24, 0.18, 0.62), Vector3(0.92, 0.54, 0.85), 1.56, hull, glow, bus)
			_nacelles_connected(root, Vector3(0.24, -0.02, 0.62), Vector3(0.92, -0.38, 0.85), 1.56, hull, glow, bus)

		"shuttle_galileo":
			_box(root, Vector3(0.72, 0.46, 1.28), Vector3(0, 0.10, 0.02), hull)
			_box(root, Vector3(0.64, 0.32, 0.32), Vector3(0, 0.04, -0.76), hull)
			_box(root, Vector3(0.54, 0.14, 0.08), Vector3(0, 0.18, -0.92), acc)
			_nacelles_connected(root, Vector3(0.34, 0.04, 0.16), Vector3(0.62, 0.02, 0.22), 1.18, hull, glow, bus, 0.16, 0.16)

		"spacedock_one":
			_box(root, Vector3(0.56, 2.75, 0.56), Vector3(0, 0, 0), hull)
			_disc(root, Vector3(0, 0.92, 0), 1.52, 0.54, hull)
			_disc(root, Vector3(0, 1.28, 0), 1.05, 0.24, hull)
			_disc(root, Vector3(0, 0.62, 0), 1.26, 0.18, acc)
			_disc(root, Vector3(0, -0.82, 0), 0.92, 0.28, hull)

		"regula_i":
			# Inverted-mushroom Regula I orbital science station!
			_box(root, Vector3(0.38, 2.55, 0.38), Vector3(0, 0.10, 0), hull)
			_disc(root, Vector3(0, 1.05, 0), 0.54, 0.32, acc)
			_disc(root, Vector3(0, -0.25, 0), 1.42, 0.28, hull)
			_disc(root, Vector3(0, -0.68, 0), 0.92, 0.48, hull)
			_disc(root, Vector3(0, -1.05, 0), 0.46, 0.22, glow)

		"deep_space_k7":
			_disc(root, Vector3(0, 0.18, 0), 0.72, 0.58, hull)
			_box(root, Vector3(0.24, 1.35, 0.24), Vector3(0, 0.18, 0), acc)
			for i in range(3):
				var ang: float = i * TAU / 3.0
				var pod := Vector3(cos(ang) * 1.48, 0.18, sin(ang) * 1.48)
				_connect_strut(root, Vector3(0, 0.18, 0), pod, 0.20, 0.20, hull)
				_disc(root, pod, 0.48, 0.38, hull)
				_disc(root, pod + Vector3(0, 0.24, 0), 0.28, 0.14, acc)

		# --- TNG & MOVIES VII-X FEDERATION ---
		"uss_enterprise_c":
			# Ambassador-Class: stout round saucer + wide short neck + cylindrical hull + mid straight pylons!
			_disc(root, Vector3(0, 0.32, -0.96), 1.16, 0.22, hull)
			_box(root, Vector3(0.42, 0.14, 0.38), Vector3(0, 0.48, -0.96), hull)
			_box(root, Vector3(0.48, 0.10, 0.14), Vector3(0, 0.33, 0.16), imp)
			_connect_strut(root, Vector3(0, 0.30, -0.28), Vector3(0, -0.20, 0.16), 0.42, 0.56, hull)
			_box(root, Vector3(0.60, 0.48, 1.48), Vector3(0, -0.22, 0.48), hull)
			_box(root, Vector3(0.44, 0.32, 0.14), Vector3(0, -0.22, -0.28), acc)
			_nacelles_connected(root, Vector3(0.28, -0.18, 0.62), Vector3(1.04, 0.32, 0.96), 1.66, hull, glow, bus, 0.26, 0.24)

		"uss_enterprise_d":
			_oval(root, Vector3(0, 0.36, -1.06), 1.54, 0.22, 1.10, hull) # iconic ultra-wide saucer
			_box(root, Vector3(0.44, 0.14, 0.42), Vector3(0, 0.52, -1.06), hull)
			_box(root, Vector3(0.62, 0.10, 0.14), Vector3(0, 0.37, -0.10), imp)
			_connect_strut(root, Vector3(0, 0.34, -0.25), Vector3(0, -0.22, 0.25), 0.48, 0.74, hull)
			_box(root, Vector3(0.58, 0.44, 1.68), Vector3(0, -0.24, 0.62), hull)
			_box(root, Vector3(0.44, 0.28, 0.16), Vector3(0, -0.24, -0.22), acc)
			_nacelles_connected(root, Vector3(0.26, -0.20, 0.74), Vector3(1.08, 0.32, 1.15), 1.98, hull, glow, bus)

		"uss_phoenix":
			_oval(root, Vector3(0, 0.28, -0.60), 1.38, 0.22, 1.05, hull)
			_connect_strut(root, Vector3(0, 0.26, -0.15), Vector3(0, -0.18, 0.25), 0.48, 0.68, hull)
			_box(root, Vector3(0.52, 0.38, 1.12), Vector3(0, -0.18, 0.28), hull)
			_box(root, Vector3(0.36, 0.24, 0.14), Vector3(0, -0.18, -0.28), acc)
			_connect_strut(root, Vector3(0, 0.10, 0.45), Vector3(0, 0.80, 0.52), 0.30, 0.40, hull)
			_box(root, Vector3(1.22, 0.18, 0.78), Vector3(0, 0.82, 0.52), hull)
			_box(root, Vector3(0.68, 0.14, 0.44), Vector3(0, 0.84, 0.20), acc)
			_nacelles_connected(root, Vector3(0.22, -0.18, 0.40), Vector3(0.84, -0.36, 0.60), 1.45, hull, glow, bus)

		"uss_enterprise_e":
			# Sovereign-Class: sleek elongated ovoid saucer seamlessly blended into razor hull (no tall neck!)
			_oval(root, Vector3(0, 0.22, -1.08), 1.14, 0.20, 1.56, hull)
			_box(root, Vector3(0.40, 0.14, 0.62), Vector3(0, 0.36, -0.82), hull)
			_box(root, Vector3(0.68, 0.36, 1.88), Vector3(0, 0.04, 0.48), hull)
			_box(root, Vector3(0.42, 0.24, 0.16), Vector3(0, 0.02, -0.46), acc)
			_nacelles_connected(root, Vector3(0.32, 0.06, 0.76), Vector3(1.06, 0.44, 1.24), 2.18, hull, glow, bus, 0.20, 0.24)

		"uss_thunderchild":
			_oval(root, Vector3(0, 0.18, -0.60), 1.15, 0.20, 1.05, hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.26, 0.22, 1.55), Vector3(s * 0.72, 0.10, 0.35), hull)
				_connect_strut(root, Vector3(s * 0.72, 0.16, 0.58), Vector3(s * 0.72, 0.56, 0.62), 0.16, 0.26, hull)
			_box(root, Vector3(1.62, 0.14, 0.32), Vector3(0, 0.56, 0.62), hull)
			_box(root, Vector3(0.52, 0.22, 0.48), Vector3(0, 0.58, 0.58), acc)
			_nacelles_connected(root, Vector3(0.72, 0.08, 0.78), Vector3(0.84, -0.22, 0.96), 1.38, hull, glow, bus)

		"uss_appalachia":
			# Steamrunner-Class: wide triangular saucer + twin booms wrapping an isolated aft deflector pod!
			_oval(root, Vector3(0, 0.18, -0.52), 1.24, 0.22, 0.96, hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.24, 0.22, 1.52), Vector3(s * 0.82, 0.12, 0.48), hull)
				_box(root, Vector3(0.26, 0.10, 1.12), Vector3(s * 0.82, 0.14, 0.54), glow)
				_connect_strut(root, Vector3(s * 0.82, 0.10, 1.14), Vector3(0, -0.18, 1.14), 0.14, 0.22, hull)
			_box(root, Vector3(0.56, 0.28, 0.52), Vector3(0, -0.18, 1.14), acc) # suspended aft deflector pod!

		"uss_yeager":
			# Saber-Class: sharp compact spade-diamond with nacelles fused directly into saucer flanks!
			for i in range(4):
				var w := 0.52 + i * 0.44
				_box(root, Vector3(w, 0.22, 0.42), Vector3(0, 0.10, -0.78 + i * 0.38), hull)
			_box(root, Vector3(0.36, 0.18, 0.18), Vector3(0, 0.10, -1.02), acc)
			_nacelles_connected(root, Vector3(0.78, 0.10, 0.28), Vector3(1.12, 0.10, 0.36), 1.16, hull, glow, bus)

		"uss_budapest":
			# Norway-Class: elongated forward saucer with twin forked rear tail-booms & low ventral nacelles!
			_oval(root, Vector3(0, 0.20, -0.58), 1.02, 0.20, 1.15, hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.30, 0.22, 1.32), Vector3(s * 0.46, 0.12, 0.56), hull) # forked stern
			_nacelles_connected(root, Vector3(0.44, 0.08, 0.65), Vector3(0.72, -0.26, 0.82), 1.24, hull, glow, bus)

		"uss_pasteur":
			_sphere_voxel(root, Vector3(0, 0.20, -0.95), 0.72, hull)
			_connect_strut(root, Vector3(0, 0.14, -0.32), Vector3(0, 0.05, 0.18), 0.36, 0.36, hull)
			_box(root, Vector3(0.48, 0.38, 1.38), Vector3(0, 0.05, 0.52), hull)
			_nacelles_connected(root, Vector3(0.22, 0.08, 0.72), Vector3(0.88, 0.32, 0.88), 1.45, hull, glow, bus)

		"shuttle_type6":
			_box(root, Vector3(0.84, 0.40, 1.20), Vector3(0, 0.08, 0.10), hull)
			_box(root, Vector3(0.66, 0.28, 0.54), Vector3(0, 0.02, -0.66), hull)
			_box(root, Vector3(0.56, 0.12, 0.14), Vector3(0, 0.16, -0.76), acc)
			_nacelles_connected(root, Vector3(0.40, 0.02, 0.18), Vector3(0.64, -0.02, 0.24), 1.05, hull, glow, bus)

		"captains_yacht":
			# Sleek flat manta-oval diplomatic yacht with swept-back blended wings!
			_oval(root, Vector3(0, 0.06, -0.08), 0.92, 0.22, 1.08, hull)
			_box(root, Vector3(0.44, 0.14, 0.44), Vector3(0, 0.18, -0.35), acc)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.65, 0.06, 0.22), Vector3(s * 1.18, 0.06, 0.62), 0.14, 0.56, hull)
				_box(root, Vector3(0.20, 0.12, 0.68), Vector3(s * 1.18, 0.06, 0.68), glow)

		# --- DS9 & VOYAGER FEDERATION ---
		"uss_defiant":
			_oval(root, Vector3(0, 0.05, 0.0), 0.98, 0.30, 1.18, hull)
			_box(root, Vector3(0.44, 0.22, 0.56), Vector3(0, 0.06, -1.02), acc)
			for s: float in [-0.36, 0.36]:
				_box(root, Vector3(0.24, 0.11, 0.10), Vector3(s, 0.06, 1.08), imp)
			_nacelles_connected(root, Vector3(0.58, 0.04, 0.25), Vector3(0.92, 0.02, 0.28), 1.18, hull, glow, bus)

		"danube_runabout":
			_box(root, Vector3(0.74, 0.38, 1.72), Vector3(0, 0.10, 0.0), hull)
			_box(root, Vector3(0.56, 0.24, 0.52), Vector3(0, 0.04, -1.02), hull)
			_box(root, Vector3(0.46, 0.14, 0.65), Vector3(0, 0.34, 0.18), acc)
			_nacelles_connected(root, Vector3(0.35, 0.04, 0.15), Vector3(0.68, -0.16, 0.25), 1.48, hull, glow, bus)

		"deep_space_9":
			_ring_voxel(root, Vector3(0, 0, 0), 1.82, 0.22, hull, acc, true)
			_ring_voxel(root, Vector3(0, 0, 0), 0.92, 0.22, hull, acc, true)
			_box(root, Vector3(0.62, 0.82, 0.62), Vector3(0, 0.16, 0), hull)
			_disc(root, Vector3(0, 0.62, 0), 0.44, 0.16, acc)
			for i in range(6):
				var ang: float = i * TAU / 6.0
				_connect_strut(root, Vector3(0, 0, 0), Vector3(cos(ang) * 1.82, 0, sin(ang) * 1.82), 0.20, 0.22, hull)
			for i in range(3):
				var ang: float = i * TAU / 3.0
				var base := Vector3(cos(ang) * 1.52, 0, sin(ang) * 1.52)
				_connect_strut(root, base + Vector3(0, -1.25, 0), base + Vector3(0, 1.25, 0), 0.28, 0.36, hull)
				_connect_strut(root, base + Vector3(0, 1.15, 0), Vector3(cos(ang) * 1.12, 1.38, sin(ang) * 1.12), 0.22, 0.28, acc)

		"uss_voyager":
			_oval(root, Vector3(0, 0.18, -0.84), 0.90, 0.20, 1.40, hull)
			_box(root, Vector3(0.66, 0.32, 1.38), Vector3(0, 0.06, 0.32), hull)
			_box(root, Vector3(0.40, 0.20, 0.14), Vector3(0, 0.06, -0.38), acc)
			_box(root, Vector3(0.48, 0.10, 0.12), Vector3(0, 0.16, 1.02), imp)
			_nacelles_connected(root, Vector3(0.32, 0.06, 0.68), Vector3(0.92, 0.26, 0.92), 1.32, hull, glow, bus)

		"uss_equinox":
			# Nova-Class: stubby triangular saucer with iconic twin-prong forward bow notch around deflector!
			_oval(root, Vector3(0, 0.16, -0.25), 0.92, 0.22, 0.85, hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.28, 0.18, 0.72), Vector3(s * 0.32, 0.16, -0.96), hull) # split bow prongs!
			_box(root, Vector3(0.28, 0.16, 0.24), Vector3(0, 0.14, -0.82), acc) # recessed bow deflector
			_box(root, Vector3(0.56, 0.28, 0.92), Vector3(0, 0.06, 0.45), hull)
			_nacelles_connected(root, Vector3(0.28, 0.06, 0.56), Vector3(0.80, -0.14, 0.78), 1.12, hull, glow, bus)

		"uss_prometheus":
			# Sharp angular Multi-Vector arrow wedge with 4 swept-back nacelles!
			for i in range(5):
				var w := 0.36 + i * 0.30
				_box(root, Vector3(w, 0.24, 0.46), Vector3(0, 0.08, -1.10 + i * 0.42), hull)
			_box(root, Vector3(0.14, 0.44, 0.82), Vector3(0, 0.28, 0.55), acc) # dorsal tactical spine
			_nacelles_connected(root, Vector3(0.45, 0.14, 0.55), Vector3(0.96, 0.42, 0.92), 1.48, hull, glow, bus)
			_nacelles_connected(root, Vector3(0.45, 0.0, 0.55), Vector3(0.96, -0.28, 0.92), 1.48, hull, glow, bus)

		"uss_dauntless":
			for i in range(6):
				var w := 0.32 + i * 0.28
				_box(root, Vector3(w, 0.22 - i * 0.015, 0.48), Vector3(0, 0.06, -1.25 + i * 0.44), hull)
			_box(root, Vector3(0.38, 0.18, 1.12), Vector3(0, 0.18, 0.15), acc)
			_nacelles_connected(root, Vector3(0.68, 0.04, 0.72), Vector3(1.06, 0.16, 0.82), 1.25, hull, glow, bus)

		"delta_flyer":
			_oval(root, Vector3(0, 0.08, -0.10), 0.72, 0.34, 1.15, hull)
			_box(root, Vector3(0.48, 0.22, 0.58), Vector3(0, 0.04, -1.10), hull)
			_box(root, Vector3(0.42, 0.12, 0.14), Vector3(0, 0.18, -1.02), acc)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.52, 0.04, 0.32), Vector3(s * 0.96, 0.08, 0.58), 0.12, 0.55, hull)
			_nacelles_connected(root, Vector3(0.76, 0.06, 0.48), Vector3(0.96, 0.12, 0.58), 1.12, hull, glow, bus)

		"uss_relativity":
			# 29th-century Wells-Class Timeship: sharp diamond delta with cutaway bow & glowing wing slits!
			for i in range(5):
				var w := 0.30 + i * 0.42
				_box(root, Vector3(w, 0.18, 0.46), Vector3(0, 0.06, -1.15 + i * 0.42), hull)
			_box(root, Vector3(1.55, 0.10, 0.38), Vector3(0, 0.14, 0.62), acc)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.18, 0.12, 1.25), Vector3(s * 0.88, 0.06, 0.48), glow)

		# --- KLINGON EMPIRE (all 5 classes distinct!) ---
		"klingon_d7":
			_box(root, Vector3(0.56, 0.28, 0.62), Vector3(0, 0.08, -1.52), hull)
			_box(root, Vector3(0.24, 0.16, 0.14), Vector3(0, 0.08, -1.86), acc)
			_connect_strut(root, Vector3(0, 0.08, -1.24), Vector3(0, 0.04, 0.25), 0.22, 0.22, hull)
			_oval(root, Vector3(0, 0.04, 0.62), 1.44, 0.26, 0.88, hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.90, 0.04, 0.65), Vector3(s * 1.44, 0.0, 0.78), 0.16, 0.50, hull)
				_box(root, Vector3(0.22, 0.18, 0.96), Vector3(s * 1.44, 0.0, 0.78), hull)
				_box(root, Vector3(0.14, 0.10, 0.68), Vector3(s * 1.44, 0.04, 0.78), acc)

		"klingon_ktinga":
			# Upgraded K't'inga with heavy ribbed bridge crest, ventral dorsal pod & terraced armor!
			_box(root, Vector3(0.64, 0.34, 0.72), Vector3(0, 0.10, -1.55), hull)
			_box(root, Vector3(0.42, 0.14, 0.46), Vector3(0, 0.30, -1.50), acc) # dorsal bridge crown
			_connect_strut(root, Vector3(0, 0.08, -1.22), Vector3(0, 0.04, 0.25), 0.30, 0.28, hull)
			_oval(root, Vector3(0, 0.04, 0.62), 1.54, 0.34, 0.96, hull)
			_box(root, Vector3(0.66, 0.18, 0.72), Vector3(0, 0.26, 0.56), hull) # rear dorsal deck
			_box(root, Vector3(0.64, 0.14, 0.14), Vector3(0, 0.04, 1.54), imp)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.94, 0.04, 0.65), Vector3(s * 1.56, 0.0, 0.80), 0.20, 0.60, hull)
				_box(root, Vector3(0.30, 0.24, 1.15), Vector3(s * 1.56, 0.0, 0.80), hull)
				_box(root, Vector3(0.18, 0.14, 0.82), Vector3(s * 1.56, 0.06, 0.80), acc)

		"klingon_bop":
			_box(root, Vector3(0.44, 0.24, 0.54), Vector3(0, 0.06, -1.05), hull)
			_connect_strut(root, Vector3(0, 0.06, -0.82), Vector3(0, 0.04, 0.12), 0.24, 0.18, hull)
			_box(root, Vector3(0.76, 0.30, 0.88), Vector3(0, 0.04, 0.38), hull)
			_box(root, Vector3(0.50, 0.14, 0.12), Vector3(0, 0.04, 0.82), imp)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.34, 0.04, 0.35), Vector3(s * 1.52, -0.22, 0.12), 0.12, 0.62, hull)
				_box(root, Vector3(0.14, 0.14, 0.62), Vector3(s * 1.52, -0.22, -0.06), acc)

		"klingon_vorcha":
			# Thick muscular TNG attack cruiser with flared trapezoidal head & broad thick neck!
			_box(root, Vector3(0.82, 0.36, 0.88), Vector3(0, 0.10, -1.35), hull)
			_box(root, Vector3(0.48, 0.28, 1.08), Vector3(0, 0.08, -0.45), hull) # thick armored neck
			_box(root, Vector3(0.34, 0.18, 0.18), Vector3(0, 0.08, -1.82), acc)
			_box(root, Vector3(1.18, 0.42, 1.24), Vector3(0, 0.06, 0.55), hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.55, 0.06, 0.55), Vector3(s * 1.62, -0.10, 0.72), 0.26, 0.92, hull)
				_box(root, Vector3(0.30, 0.24, 1.26), Vector3(s * 1.62, -0.10, 0.72), hull)
				_box(root, Vector3(0.20, 0.14, 0.86), Vector3(s * 1.62, -0.04, 0.72), acc)

		"klingon_neghvar":
			# Colossal flagship mounting twin giant underslung forward siege-disruptor pods!
			_box(root, Vector3(0.96, 0.42, 0.98), Vector3(0, 0.14, -1.48), hull)
			_box(root, Vector3(0.62, 0.36, 1.32), Vector3(0, 0.10, -0.42), hull)
			_box(root, Vector3(1.38, 0.48, 1.48), Vector3(0, 0.08, 0.68), hull)
			_box(root, Vector3(0.54, 0.28, 0.92), Vector3(0, 0.42, 0.42), hull) # command citadel
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.65, 0.08, 0.68), Vector3(s * 1.78, -0.14, 0.82), 0.30, 1.05, hull)
				_box(root, Vector3(0.36, 0.28, 1.45), Vector3(s * 1.78, -0.14, 0.82), hull)
				# Massive underslung siege disruptor cannon nacelles!
				_box(root, Vector3(0.28, 0.28, 1.38), Vector3(s * 1.18, -0.34, 0.22), acc)

		# --- ROMULAN STAR EMPIRE ---
		"romulan_bop_tos":
			# Classic TOS circular bird saucer + twin elevated outboard warp nacelles!
			_disc(root, Vector3(0, 0.08, -0.25), 1.08, 0.20, hull)
			_box(root, Vector3(0.42, 0.14, 0.42), Vector3(0, 0.22, -0.25), acc)
			_nacelles_connected(root, Vector3(0.72, 0.08, 0.22), Vector3(1.32, 0.28, 0.56), 1.24, hull, glow, bus)

		"romulan_dderidex":
			_box(root, Vector3(0.62, 0.36, 0.82), Vector3(0, 0.10, -1.55), hull)
			_connect_strut(root, Vector3(0, 0.18, -1.20), Vector3(0, 0.52, -0.45), 0.44, 0.24, hull)
			_connect_strut(root, Vector3(0, 0.02, -1.20), Vector3(0, -0.34, -0.45), 0.44, 0.24, hull)
			_box(root, Vector3(0.52, 0.20, 1.65), Vector3(0, 0.52, 0.25), hull)
			_box(root, Vector3(0.52, 0.20, 1.65), Vector3(0, -0.34, 0.25), hull)
			_connect_strut(root, Vector3(0, 0.52, 0.98), Vector3(0, -0.34, 0.98), 0.54, 0.36, hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.24, 0.50, 0.35), Vector3(s * 1.44, 0.10, 0.48), 0.16, 1.05, hull)
				_connect_strut(root, Vector3(s * 0.24, -0.32, 0.35), Vector3(s * 1.44, 0.10, 0.48), 0.16, 1.05, hull)
				_box(root, Vector3(0.28, 0.24, 1.55), Vector3(s * 1.46, 0.10, 0.48), hull)
				_box(root, Vector3(0.16, 0.14, 1.18), Vector3(s * 1.46, 0.10, 0.48), glow)

		"romulan_valdore":
			# Sleek Nemesis double-gull-wing raptor warbird!
			_box(root, Vector3(0.52, 0.26, 1.92), Vector3(0, 0.10, -0.15), hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.24, 0.10, -0.05), Vector3(s * 1.15, 0.32, 0.18), 0.14, 0.92, hull)
				_connect_strut(root, Vector3(s * 1.15, 0.32, 0.18), Vector3(s * 1.85, -0.12, 0.56), 0.12, 0.72, hull)
				_box(root, Vector3(0.22, 0.16, 0.98), Vector3(s * 1.15, 0.16, 0.26), glow)

		"reman_scimitar":
			_box(root, Vector3(0.68, 0.36, 1.95), Vector3(0, 0.10, -0.15), hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.30, 0.14, 0.0), Vector3(s * 1.75, 0.28, 0.55), 0.14, 0.95, hull)
				_connect_strut(root, Vector3(s * 0.30, 0.02, 0.10), Vector3(s * 1.60, -0.22, 0.65), 0.12, 0.82, hull)
				_box(root, Vector3(0.22, 0.14, 1.15), Vector3(s * 1.75, 0.28, 0.55), glow)

		"romulan_scout":
			# Sharp compact stealth dart triangle with recessed twin emerald slits
			for i in range(4):
				_box(root, Vector3(0.32 + i * 0.36, 0.18, 0.38), Vector3(0, 0.08, -0.62 + i * 0.34), hull)
			for s: float in [-0.42, 0.42]:
				_box(root, Vector3(0.24, 0.10, 0.14), Vector3(s, 0.08, 0.62), glow)

		# --- VULCAN, ANDORIAN, THOLIAN, GORN, ORION ---
		"vulcan_suurok":
			_box(root, Vector3(0.34, 0.32, 2.95), Vector3(0, 0, -0.05), hull)
			_box(root, Vector3(0.20, 0.20, 0.65), Vector3(0, 0, -1.72), acc)
			for i in range(4):
				var ang: float = i * PI * 0.5 + PI * 0.25
				_connect_strut(root, Vector3(0, 0, 0.45), Vector3(cos(ang) * 1.18, sin(ang) * 1.18, 0.45), 0.14, 0.28, hull)
			_ring_voxel(root, Vector3(0, 0, 0.45), 1.18, 0.22, hull, glow, false)

		"vulcan_dkyr":
			# Heavy Vulcan combat cruiser with DUAL coaxial rings + tall dorsal fin + docked ventral shuttle!
			_box(root, Vector3(0.46, 0.42, 3.05), Vector3(0, 0, -0.05), hull)
			_box(root, Vector3(0.14, 0.72, 1.32), Vector3(0, 0.48, -0.35), acc) # tall dorsal fin
			_box(root, Vector3(0.32, 0.24, 0.88), Vector3(0, -0.28, -0.45), acc) # ventral support craft docked flush!
			for rz in [0.15, 0.78]:
				for i in range(4):
					var ang: float = i * PI * 0.5
					_connect_strut(root, Vector3(0, 0, rz), Vector3(cos(ang) * 1.24, sin(ang) * 1.24, rz), 0.12, 0.22, hull)
				_ring_voxel(root, Vector3(0, 0, rz), 1.24, 0.18, hull, glow, false)

		"vulcan_tpol_shuttle":
			_box(root, Vector3(0.48, 0.42, 1.72), Vector3(0, 0.0, 0), hull)
			_box(root, Vector3(0.34, 0.30, 0.45), Vector3(0, 0.0, -1.02), acc)
			for i in range(3):
				var ang: float = i * TAU / 3.0 + PI * 0.5
				var np := Vector3(cos(ang) * 0.78, sin(ang) * 0.78, 0.45)
				_connect_strut(root, Vector3(0, 0, 0.35), np, 0.14, 0.28, hull)
				_box(root, Vector3(0.22, 0.22, 1.22), np, hull)
				_box(root, Vector3(0.14, 0.14, 0.90), np, glow)

		"andorian_kumari":
			_box(root, Vector3(0.68, 0.32, 1.95), Vector3(0, 0.06, 0.10), hull)
			_box(root, Vector3(0.12, 0.55, 0.72), Vector3(0, 0.38, 0.35), acc) # dorsal fin
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.20, 0.18, 1.15), Vector3(s * 0.42, 0.06, -1.12), acc)
				_connect_strut(root, Vector3(s * 0.32, 0.06, 0.20), Vector3(s * 1.48, 0.02, 0.65), 0.16, 0.88, hull)
				_box(root, Vector3(0.24, 0.18, 1.12), Vector3(s * 1.48, 0.02, 0.65), glow)

		"tholian_spinner":
			for i in range(6):
				var w := 0.25 + i * 0.30
				var h := 0.22 + i * 0.10
				_box(root, Vector3(w, h, 0.44), Vector3(0, 0.05, -1.15 + i * 0.40), hull if i % 2 == 0 else glow)
			_box(root, Vector3(0.22, 0.75, 1.65), Vector3(0, 0.30, 0.25), acc)

		"gorn_destroyer":
			# Blocky armored twin-prow reptilian warship with elevated heavy aft engines!
			_box(root, Vector3(1.12, 0.44, 1.56), Vector3(0, 0.08, 0.10), hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.32, 0.32, 0.96), Vector3(s * 0.44, 0.06, -1.04), acc) # twin armored prows
				_connect_strut(root, Vector3(s * 0.52, 0.14, 0.45), Vector3(s * 1.18, 0.38, 0.76), 0.22, 0.48, hull)
				_box(root, Vector3(0.34, 0.30, 1.24), Vector3(s * 1.18, 0.38, 0.76), hull)
				_box(root, Vector3(0.22, 0.16, 0.86), Vector3(s * 1.18, 0.38, 0.76), glow)

		"orion_raider":
			# Swept emerald crescent privateer with twin forward cannon booms & ventral cargo pod!
			_oval(root, Vector3(0, 0.10, 0.0), 1.24, 0.24, 0.86, hull)
			_box(root, Vector3(0.52, 0.28, 0.92), Vector3(0, -0.14, 0.15), acc) # cargo belly
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.18, 0.16, 1.32), Vector3(s * 0.74, 0.08, -0.58), hull)
				_box(root, Vector3(0.14, 0.12, 0.42), Vector3(s * 0.74, 0.08, -1.28), glow)

		# --- BORG COLLECTIVE ---
		"borg_cube":
			_box(root, Vector3(2.1, 2.1, 2.1), Vector3(0, 0, 0), hull)
			_box(root, Vector3(2.18, 0.28, 2.18), Vector3(0, 0.38, 0), acc)
			_box(root, Vector3(0.28, 2.18, 2.18), Vector3(-0.38, 0, 0), acc)
			_box(root, Vector3(2.18, 2.18, 0.28), Vector3(0, 0, 0.38), acc)

		"borg_tactical_cube":
			# Heavily armored Tactical Cube wrapped in beveled exo-armor corner cages & flank plates!
			_box(root, Vector3(2.0, 2.0, 2.0), Vector3(0, 0, 0), acc)
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					for sz: float in [-1.0, 1.0]:
						_box(root, Vector3(0.76, 0.76, 0.76), Vector3(sx * 0.78, sy * 0.78, sz * 0.78), hull)
			_box(root, Vector3(1.25, 2.24, 1.25), Vector3(0, 0, 0), hull)
			_box(root, Vector3(2.24, 1.25, 1.25), Vector3(0, 0, 0), hull)

		"borg_sphere":
			_sphere_voxel(root, Vector3(0, 0, 0), 1.25, hull)
			_box(root, Vector3(2.35, 0.22, 0.22), Vector3(0, 0, 0), acc)
			_box(root, Vector3(0.22, 2.35, 0.22), Vector3(0, 0, 0), acc)

		"borg_diamond":
			for i in range(5):
				var sz := 2.15 - absf(float(i - 2)) * 0.68
				_box(root, Vector3(sz, 0.46, sz), Vector3(0, (i - 2) * 0.42, 0), hull if i != 2 else acc)

		"borg_probe":
			# Asymmetric rectangular Borg reconnaissance slab studded with green conduit ribs (NO nacelles!)
			_box(root, Vector3(0.86, 0.56, 2.15), Vector3(0, 0.05, 0), hull)
			_box(root, Vector3(1.06, 0.32, 0.92), Vector3(-0.14, 0.14, -0.35), hull)
			for i in range(4):
				_box(root, Vector3(0.96, 0.14, 0.16), Vector3(0, 0.08, -0.78 + i * 0.52), acc)

		# --- CARDASSIAN, BAJORAN, FERENGI, DOMINION, BREEN ---
		"cardassian_galor":
			_oval(root, Vector3(0, 0.08, -0.78), 1.38, 0.26, 0.72, hull)
			_box(root, Vector3(0.36, 0.22, 0.28), Vector3(0, 0.12, -1.48), acc)
			_box(root, Vector3(0.64, 0.34, 1.15), Vector3(0, 0.10, 0.05), hull)
			_box(root, Vector3(0.42, 0.24, 1.35), Vector3(0, 0.04, 1.05), hull)
			_box(root, Vector3(0.24, 0.36, 1.65), Vector3(0, 0.22, 0.20), acc)

		"cardassian_keldon":
			# Armored Obsidian Order Keldon with bulky dorsal weapons hump & twin aft wing pods!
			_oval(root, Vector3(0, 0.08, -0.78), 1.44, 0.28, 0.76, hull)
			_box(root, Vector3(0.40, 0.24, 0.30), Vector3(0, 0.12, -1.52), acc)
			_box(root, Vector3(0.76, 0.42, 1.24), Vector3(0, 0.14, 0.08), hull)
			_box(root, Vector3(0.58, 0.34, 0.84), Vector3(0, 0.46, 0.18), acc) # iconic Keldon dorsal hump!
			_box(root, Vector3(0.46, 0.26, 1.38), Vector3(0, 0.06, 1.08), hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.32, 0.10, 0.78), Vector3(s * 0.88, 0.14, 0.96), 0.18, 0.42, hull)
				_box(root, Vector3(0.24, 0.22, 0.76), Vector3(s * 0.88, 0.14, 0.96), acc)

		"cardassian_hideki":
			# Nimble swept-forward crescent-wing Cardassian fighter!
			_box(root, Vector3(0.44, 0.24, 1.38), Vector3(0, 0.06, 0.05), hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.20, 0.06, 0.25), Vector3(s * 1.02, 0.02, -0.35), 0.14, 0.48, hull)
				_box(root, Vector3(0.16, 0.14, 0.56), Vector3(s * 1.02, 0.02, -0.45), acc)

		"bajoran_raider":
			_box(root, Vector3(0.56, 0.32, 1.65), Vector3(0, 0.08, 0), hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.24, 0.08, 0.10), Vector3(s * 1.25, -0.05, 0.45), 0.14, 0.68, acc)
			_box(root, Vector3(0.14, 0.78, 0.68), Vector3(0, 0.46, 0.35), acc)

		"bajoran_lightship":
			_box(root, Vector3(0.42, 0.32, 1.65), Vector3(0, 0.0, 0), acc)
			for i in range(4):
				var ang: float = i * PI * 0.5 + PI * 0.25
				var tip := Vector3(cos(ang) * 1.45, sin(ang) * 1.45, -0.15)
				_connect_strut(root, Vector3(0, 0, -0.15), tip, 0.09, 0.09, hull)
				_box(root, Vector3(0.95, 0.95, 0.06), tip * 0.58 + Vector3(0, 0, -0.08), hull, Vector3(0, 0, ang))

		"ferengi_dkora":
			_oval(root, Vector3(0, 0.08, -0.78), 1.62, 0.28, 0.85, hull)
			_box(root, Vector3(1.18, 0.16, 0.32), Vector3(0, 0.22, -0.68), acc)
			_box(root, Vector3(0.88, 0.32, 1.35), Vector3(0, 0.06, 0.38), hull)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.42, 0.06, 0.52), Vector3(s * 1.18, 0.06, 0.68), 0.22, 0.52, hull)

		"ferengi_shuttle":
			# Plump beetle-curved Ferengi personal courier with twin curled forward mandibles!
			_oval(root, Vector3(0, 0.12, 0.05), 0.72, 0.36, 0.92, hull)
			_box(root, Vector3(0.54, 0.18, 0.56), Vector3(0, 0.28, -0.08), acc)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.18, 0.16, 0.62), Vector3(s * 0.44, 0.06, -0.82), hull)

		"jemhadar_fighter":
			_box(root, Vector3(0.58, 0.30, 1.65), Vector3(0, 0.06, 0), hull)
			_box(root, Vector3(0.34, 0.20, 0.52), Vector3(0, 0.18, -0.58), acc)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.26, 0.04, 0.18), Vector3(s * 1.08, -0.14, 0.42), 0.16, 0.78, hull)
				_box(root, Vector3(0.22, 0.16, 0.68), Vector3(s * 1.08, -0.14, 0.44), glow)

		"jemhadar_battlecruiser":
			_box(root, Vector3(0.72, 0.36, 2.38), Vector3(0, 0.06, 0.0), hull)
			_box(root, Vector3(0.36, 0.24, 1.18), Vector3(0, 0.26, -0.35), acc)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.32, 0.06, 0.22), Vector3(s * 1.48, -0.06, 0.58), 0.20, 1.12, hull)
				_box(root, Vector3(0.26, 0.20, 1.02), Vector3(s * 1.48, -0.06, 0.62), glow)

		"jemhadar_dreadnought":
			# Colossal triple-hull Dominion Battleship with twin towering vertical rear stabilizer fins!
			_box(root, Vector3(1.12, 0.48, 2.75), Vector3(0, 0.08, 0.0), hull)
			_box(root, Vector3(0.52, 0.36, 1.48), Vector3(0, 0.38, -0.25), acc)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.52, 0.08, 0.32), Vector3(s * 1.72, -0.04, 0.68), 0.26, 1.32, hull)
				_box(root, Vector3(0.32, 0.96, 1.18), Vector3(s * 1.72, 0.22, 0.76), hull) # towering vertical fins!
				_box(root, Vector3(0.18, 0.64, 0.88), Vector3(s * 1.72, 0.22, 0.76), glow)

		"breen_warship":
			_box(root, Vector3(0.72, 0.32, 1.85), Vector3(-0.15, 0.05, 0.05), hull)
			_box(root, Vector3(0.42, 0.24, 1.25), Vector3(0.42, 0.08, -0.35), acc)
			_connect_strut(root, Vector3(-0.45, 0.05, 0.25), Vector3(-1.35, 0.12, 0.55), 0.18, 0.65, hull)
			_connect_strut(root, Vector3(0.25, 0.05, 0.40), Vector3(1.10, -0.10, 0.72), 0.16, 0.58, glow)

		# --- DELTA QUADRANT & MOVIE ICONIC VESSELS ---
		"kazon_predator":
			for i in range(5):
				var w := 0.62 + i * 0.38
				var h := 0.26 + i * 0.12
				_box(root, Vector3(w, h, 0.56), Vector3(0, 0.05 + i * 0.04, -1.05 + i * 0.48), hull)
			_box(root, Vector3(0.85, 0.42, 0.62), Vector3(0, 0.52, 0.75), acc)

		"kazon_raider":
			# Small agile tri-fin rusted dart fighter with underslung twin torpedo pods!
			_box(root, Vector3(0.42, 0.24, 1.56), Vector3(0, 0.08, 0), hull)
			_box(root, Vector3(0.14, 0.54, 0.72), Vector3(0, 0.32, 0.25), acc)
			for s: float in [-1.0, 1.0]:
				_connect_strut(root, Vector3(s * 0.20, 0.04, 0.18), Vector3(s * 0.88, -0.18, 0.48), 0.12, 0.46, hull)
				_box(root, Vector3(0.18, 0.18, 0.62), Vector3(s * 0.88, -0.18, 0.42), acc)

		"species8472_bioship":
			_box(root, Vector3(0.54, 0.54, 1.85), Vector3(0, 0, 0), hull)
			_box(root, Vector3(0.38, 0.38, 0.38), Vector3(0, 0, -1.02), glow)
			for i in range(5):
				var ang: float = i * TAU / 5.0
				_connect_strut(root, Vector3(0, 0, -0.15), Vector3(cos(ang) * 1.15, sin(ang) * 1.15, 0.38), 0.22, 0.52, acc)

		"hirogen_hunter":
			_box(root, Vector3(0.75, 0.34, 0.95), Vector3(0, 0.08, 0.35), hull)
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.26, 0.22, 2.25), Vector3(s * 0.58, 0.06, -0.25), hull)
				_connect_strut(root, Vector3(s * 0.32, 0.08, 0.35), Vector3(s * 0.58, 0.06, 0.35), 0.22, 0.55, acc)
				_box(root, Vector3(0.18, 0.14, 0.55), Vector3(s * 0.58, 0.08, -1.42), glow)

		"krenim_timeship":
			_box(root, Vector3(0.46, 0.38, 2.85), Vector3(0, 0.05, 0), hull)
			_box(root, Vector3(1.15, 0.20, 0.95), Vector3(0, 0.05, 0.65), hull)
			_box(root, Vector3(0.68, 0.68, 0.68), Vector3(0, 0.05, -0.25), glow)

		"voth_city_ship_vessel":
			for i in range(6):
				var w := 0.50 + i * 0.42
				_box(root, Vector3(w, 0.36, 0.52), Vector3(0, 0.0, -1.30 + i * 0.48), hull)
			_disc(root, Vector3(0, 0.30, 0.35), 0.72, 0.26, acc)
			_box(root, Vector3(0.45, 0.22, 1.45), Vector3(0, 0.24, -0.35), glow)

		"malon_freighter":
			# Heavy industrial waste tanker with 4 huge glowing green theta-waste flank tanks!
			_box(root, Vector3(0.86, 0.58, 2.55), Vector3(0, 0.10, 0), hull)
			_box(root, Vector3(0.58, 0.38, 0.62), Vector3(0, 0.52, -0.78), hull) # tall industrial bridge
			for s: float in [-1.0, 1.0]:
				for zt: float in [-0.35, 0.65]:
					_connect_strut(root, Vector3(s * 0.42, 0.10, zt), Vector3(s * 0.86, 0.10, zt), 0.18, 0.28, hull)
					_box(root, Vector3(0.46, 0.46, 0.72), Vector3(s * 0.86, 0.10, zt), acc)

		"talaxian_bax":
			# Neelix's wide twin-pontoon utility scavenger barge with central cockpit & cargo scoop!
			_box(root, Vector3(1.18, 0.32, 1.24), Vector3(0, 0.12, 0.15), hull)
			_box(root, Vector3(0.56, 0.26, 0.52), Vector3(0, 0.36, -0.05), acc) # cockpit dome
			for s: float in [-1.0, 1.0]:
				_box(root, Vector3(0.32, 0.28, 1.85), Vector3(s * 0.68, 0.04, 0.0), hull) # twin heavy pontoons
				_box(root, Vector3(0.24, 0.14, 0.22), Vector3(s * 0.68, 0.04, 0.96), glow)

		"caretaker_array_station":
			_box(root, Vector3(0.36, 3.25, 0.36), Vector3(0, 0, 0), hull)
			_disc(root, Vector3(0, 0.55, 0), 1.18, 0.20, acc)
			_disc(root, Vector3(0, -0.45, 0), 0.88, 0.20, acc)
			for i in range(6):
				var ang: float = i * TAU / 6.0
				_connect_strut(root, Vector3(0, 0.55, 0), Vector3(cos(ang) * 1.56, 1.25, sin(ang) * 1.56), 0.14, 0.22, glow)

		"sona_collector_ship":
			# Giant open butterfly-wing metaphasic collector array with 4 huge energy sails!
			_box(root, Vector3(0.52, 0.52, 1.65), Vector3(0, 0, 0), hull)
			for s: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					var tip := Vector3(s * 1.65, sy * 1.15, 0.15)
					_connect_strut(root, Vector3(0, 0, 0), tip, 0.12, 0.20, hull)
					_box(root, Vector3(1.12, 0.82, 0.08), tip * 0.62, acc, Vector3(0, 0, s * sy * 0.52))

		"sona_battleship":
			# Wide flat trident-prow Son'a flagship with glowing collector ribs!
			_box(root, Vector3(1.68, 0.24, 1.15), Vector3(0, 0.08, 0.35), hull)
			for xp: float in [-0.68, 0.0, 0.68]:
				_box(root, Vector3(0.28, 0.20, 1.38), Vector3(xp, 0.08, -0.78), hull if xp == 0.0 else acc)
			_box(root, Vector3(1.38, 0.14, 0.28), Vector3(0, 0.22, 0.45), glow)

		"doomsday_machine":
			for i in range(7):
				var s := 1.26 - i * 0.15
				_box(root, Vector3(s, s, 0.52), Vector3(0, 0, -1.25 + i * 0.42), hull if i % 2 == 0 else acc)
			_box(root, Vector3(0.88, 0.88, 0.22), Vector3(0, 0, -1.48), glow)

		"vger_cloud":
			_box(root, Vector3(0.68, 0.68, 2.25), Vector3(0, 0, 0), hull)
			for i in range(6):
				var ang: float = i * TAU / 6.0
				_connect_strut(root, Vector3(0, 0, 0), Vector3(cos(ang) * 1.45, sin(ang) * 1.45, 0.25), 0.18, 0.85, acc)
			_box(root, Vector3(0.55, 0.55, 0.55), Vector3(0, 0, -1.18), glow)

		"whale_probe":
			_box(root, Vector3(0.82, 0.82, 2.95), Vector3(0, 0.12, 0), hull)
			_connect_strut(root, Vector3(0, -0.25, 0), Vector3(0, -0.68, 0), 0.16, 0.16, acc)
			_sphere_voxel(root, Vector3(0, -0.78, 0), 0.26, glow)

		"ss_botany_bay":
			# Classic DY-100 cylindrical sleeper hull studded with 8 hexagonal side cargo pods!
			_box(root, Vector3(0.52, 0.52, 2.65), Vector3(0, 0.08, 0), hull)
			_box(root, Vector3(0.38, 0.38, 0.48), Vector3(0, 0.08, -1.52), hull) # conical nose
			for s: float in [-1.0, 1.0]:
				for zp: float in [-0.75, -0.25, 0.25, 0.75]:
					_box(root, Vector3(0.26, 0.36, 0.38), Vector3(s * 0.36, 0.08, zp), acc)
			_box(root, Vector3(0.62, 0.42, 0.38), Vector3(0, 0.08, 1.38), imp)

		"phoenix_warp":
			_box(root, Vector3(0.40, 0.40, 2.35), Vector3(0, 0, 0), hull)
			_box(root, Vector3(0.28, 0.28, 0.55), Vector3(0, 0, -1.35), acc)
			_nacelles_connected(root, Vector3(0.18, 0.0, 0.55), Vector3(0.76, 0.0, 0.60), 1.12, hull, glow, bus)

		_:
			# Fallback never expected since every ship_id is handled above
			_disc(root, Vector3(0, 0.2, -0.4), 1.0, 0.2, hull)
			_box(root, Vector3(0.5, 0.3, 1.4), Vector3(0, 0.0, 0.4), acc)

	return root


static func _nacelles_connected(root: Node3D, hull_anchor: Vector3, nac_center: Vector3, length: float, hull: Material, glow: Material, bussard: Material, nw: float = 0.24, nh: float = 0.24) -> void:
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * hull_anchor.x, hull_anchor.y, hull_anchor.z)
		var n := Vector3(s * nac_center.x, nac_center.y, nac_center.z)
		var strut_end := Vector3(n.x, n.y, n.z - length * 0.12)
		_connect_strut(root, a, strut_end, 0.12, 0.32, hull)
		_box(root, Vector3(nw, nh, length), n, hull)
		_box(root, Vector3(nw + 0.02, nh * 0.46, length * 0.78), n + Vector3(0, 0, 0.04), glow)
		_box(root, Vector3(nw + 0.01, nh + 0.01, 0.22), n + Vector3(0, 0, -length * 0.50), bussard)


static func _connect_strut(root: Node3D, a: Vector3, b: Vector3, thickness: float, depth: float, mat: Material) -> void:
	var diff := b - a
	var dist := diff.length()
	if dist < 0.001:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thickness, depth, dist + 0.16)
	mi.mesh = bm
	mi.material_override = mat
	var dir := diff / dist
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	mi.transform = Transform3D(Basis.looking_at(dir, up), (a + b) * 0.5)
	root.add_child(mi)


static func _disc(root: Node3D, pos: Vector3, r: float, h: float, mat: Material) -> void:
	_oval(root, pos, r, h, r, mat)


static func _oval(root: Node3D, pos: Vector3, rx: float, h: float, rz: float, mat: Material) -> void:
	_box(root, Vector3(rx * 1.86, h, rz * 1.16), pos, mat)
	_box(root, Vector3(rx * 1.16, h, rz * 1.86), pos, mat)
	_box(root, Vector3(rx * 1.56, h * 0.98, rz * 1.56), pos, mat)


static func _sphere_voxel(root: Node3D, pos: Vector3, r: float, mat: Material) -> void:
	_box(root, Vector3(r * 1.72, r * 1.22, r * 1.22), pos, mat)
	_box(root, Vector3(r * 1.22, r * 1.72, r * 1.22), pos, mat)
	_box(root, Vector3(r * 1.22, r * 1.22, r * 1.72), pos, mat)


static func _ring_voxel(root: Node3D, pos: Vector3, r: float, thick: float, hull: Material, glow: Material, horizontal: bool = false) -> void:
	var segs := 20
	var seg_len := (TAU * r / float(segs)) * 1.22
	for i in range(segs):
		var ang: float = i * TAU / float(segs)
		var p := Vector3(cos(ang) * r, 0, sin(ang) * r) if horizontal else Vector3(cos(ang) * r, sin(ang) * r, 0)
		var rot := Vector3(0, -ang, 0) if horizontal else Vector3(0, 0, ang)
		var sz := Vector3(thick, thick, seg_len) if horizontal else Vector3(thick, seg_len, thick)
		_box(root, sz, pos + p, hull if i % 2 == 0 else glow, rot)


static func _box(root: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	root.add_child(mi)
