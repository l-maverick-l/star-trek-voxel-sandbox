# Star Trek Voxel Sandbox (Godot 4.7.2)

A peaceful, cozy Star Trek–inspired 3D voxel exploration and building sandbox for PC built in **Godot 4.7.2 (Forward+)**, featuring procedural alien worlds, 1/8 micro-voxel chiseling with 48-orientation rotation & mirroring, an interactive Character & Custom Race Creator, and massive orbital skies spanning **TOS, Movies I–VI, TNG, Movies VII–X, Deep Space Nine, and Voyager**.

---

## What's New

### v0.1.0 — Playable Worlds, 1/8 Chiseling, Orbital Skies & Full Asset Library
* **Explore 57 Star Trek Worlds:** Walk, jump, or jetpack across procedurally generated alien planets—including Earth, Vulcan, Andoria, Risa, Bajor, Qo'noS, Romulus, Borg Unicomplex, Fluidic Space, and more—each with its own terrain, gravity, Volumetric Fog, drifting cloud deck, day/night sky cycle, glowing mineral veins, and peaceful native creatures & strolling outpost NPCs.
* **Dramatic Off-World Skies:** Look up to see huge crescent-shaded ringed gas giants, companion moons, shattered molten Praxis, and colossal orbital starships & stations (*Enterprise-D*, *Deep Space 9*, *Borg Tactical Cube*, *Negh'Var*, *D'deridex Warbird*, *Earth Spacedock*) drifting above the cloud deck.
* **1/8 Micro-Voxel Building & Live Chiseling:** Place full 1-meter blocks, stamp any of **48 pre-carved 1/8 shapes** (angled LCARS consoles, curved TNG bulkheads, replicator alcoves, transporter pads, faction arches, stairs, furniture) with **90° X/Y/Z rotation and mirroring**, or carve custom 1/8 shapes live in the world (with optional mirror symmetry) and save them straight into your Replicator Pattern Buffer.
* **Character & Custom Race Creator + Asset Studio:** Build your own explorer or invent a brand-new species from **73 canonical races**, **27 uniforms**, **24 NPC presets**, **118 seamless 256×256 PBR blocks**, **81 unique starships**, and **52 unique animated creatures**, then beam straight into the playable world as your custom character.

---

## Quick Start (Windows PC)
* **Play the Voxel World:** Double-click `Play_Star_Trek_Voxel.bat` (or open `project.godot` in Godot 4.7.2 and press **F5**).
* **Open the Character Creator & Asset Studio directly:** Double-click `Launch_Asset_Studio.bat` (or press **`C`** anytime in-game).

### In-Game Controls
| Key / Input | Action |
| :--- | :--- |
| `WASD` / `Shift` / `Space` | Move / Sprint / Jump (adapts to each planet's gravity) |
| `F` | Toggle Jetpack Hover (`Space` Up / `Ctrl` Down) |
| `V` | Toggle 1st-Person / 3rd-Person (shows your custom character) |
| `1` / `2` / `3` | Switch Tool Mode: **Full Block** / **1/8 Carved Stamp** / **Live 1/8 Chisel** |
| `Left-Click` / `Right-Click` | Break or Carve / Place or Add 1/8 Micro-Voxel |
| `R` / `Shift+R` / `M` | Rotate 90° Yaw / Cycle all 24 3D Rotations / Toggle Mirror X |
| `X` / `G` | Toggle Live 1/8 Chisel Mirror Symmetry / Capture Chiseled Block to Pattern Buffer |
| `B` / `Mouse Wheel` | Open LCARS Replicator (all 118 PBR blocks & 48+ carved patterns) / Quick-cycle |
| `P` | Open Transporter Coordinates (beam to any of **57 planets**) |
| `C` | Open Character Creator & 3D Asset Studio |
| `T` | Advance local planetary time of day |
| `Esc` | Unlock / lock mouse cursor or close menus |

---

## Project Layout & Roadmap (For Continuing Development)
* `autoload/` — `asset_catalog.gd` (JSON lore + 256×256 PBR material cache), `pattern_buffer.gd` (8×8×8 micro-voxel RLE + 48-orientation LUT), `game_state.gd` (active character, planet, dormant `zone_stability` Quantum Anomaly hook)
* `data/` — Canonical JSON catalogs (`races.json`, `npc_presets.json`, `planets.json`, `blocks.json`, `carved_patterns.json`, `ships.json`, `creatures.json`)
* `assets/textures/` & `assets/materials/` — 410 seamless 256×256 block PBR maps + 96 bio/skin/uniform/creature PBR maps + 118 Godot `.tres` materials
* `assets/rigs/` — Modular 3D voxel builders (`voxel_character_rig.gd`, `voxel_ship_builder.gd`, `voxel_creature_builder.gd`)
* `voxel/` — `voxel_chunk.gd` (16×32×16 macro+micro chunk), `voxel_world.gd` (57-planet streaming generator & starter outpost), `celestial_sky.gd` (opaque crescent planets, depth-occluded shadowed rings, orbital haze ships, 2-layer drifting clouds)
* `player/` — `player_controller.gd` (1st/3rd-person explorer, ghost previews, live 1/8 chisel)
* `scenes/` — `scenes/world/planet_world.tscn` (playable world + LCARS HUD) and `scenes/character_creator/character_creator.tscn` (Character Creator & Asset Studio)
* `tools/` — Python PBR bakers (`build_catalogs.py`, `bake_pbr_textures.py`, `bake_bio_textures.py`, `generate_carved_patterns.py`) and Godot 4.7.2 verification scripts (`verify_assets.gd`, `verify_world.gd`, `capture_tour.tscn`)

### Planned Next Milestones
* **Milestone 2:** Tricorder scanning beam (scan alien flora, minerals & creatures to unlock Replicator recipes) + cozy outpost living loops.
* **Milestone 3:** Separated maps via Transporter/ZoneManager (**Ship Interior** with `VoxelGI`, **Holodeck** with swappable room programs, and **Space Sector** flying your chosen starship between worlds).
* **Milestone 4:** Persistent chunk delta-saving, background-threaded chunk meshing, ambient audio, and optional activation of the dormant Quantum Anomaly system.
