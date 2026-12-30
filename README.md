# Star Trek Voxel Sandbox (Godot 4.7.2)

A peaceful, cozy Star Trek–inspired 3D voxel exploration and building sandbox for PC built in **Godot 4.7.2 (Forward+)**, featuring procedural alien worlds, 1/8 micro-voxel chiseling with 48-orientation rotation & mirroring, an interactive Character & Custom Race Creator, and massive orbital skies spanning **TOS, Movies I–VI, TNG, Movies VII–X, Deep Space Nine, and Voyager**.

---

## What's New

### v0.6.2 — 100% Real Studio Audio Only (Zero Synthetic Beeps)
* **Removed All Synthetic Audio Generators:** Stripped every procedural sine-wave/beep sound generator from the game. All active audio now comes exclusively from real studio-recorded Foley WAVs in `assets/audio/` (`water_splash_a/b.wav`, `water_bubbles.wav`, `underwater_ambience.wav`, `hand_gather.wav`, `block_break.wav`, `block_place.wav`), with automatic drop-in loading if you add authentic `phaser_start.wav`, `phaser_loop.wav`, `chisel.wav`, `tricorder.wav`, or `discovery.wav` files to `assets/audio/`.

### v0.6.1 — Real Studio Underwater Foley Audio
* **Replaced Synthetic Swim Audio with Real Studio Foley:** Removed the harsh synthetic swim sound and wired real studio-recorded underwater splashes, gentle Coral Sea underwater ambience, subtle submerged bubbles, and natural hand-gathering impacts (`assets/audio/`).

### v0.6.0 — 7-Slot Starfleet Toolbelt (Bare Hands, Phaser, 3×3 Shaper, Hydro-Siphon), Flowing Waterfalls & Chunk-Seam Fix
* **7-Slot Starfleet Explorer Toolbelt (`1`–`7` Keys + Live LCARS Hotbar):**
  * **`[1]` Bare Hands:** Uses your own custom character's skin-toned & uniform-sleeved hands to punch/gather soft earth, sand, wood & flora and place blocks with a blue ghost preview.
  * **`[2]` Type-II Starfleet Hand Phaser:** Continuous shimmering phaser beam & classic Trek phaser audio that cuts rapidly through rock, hulls, and deep ores.
  * **`[3]` 1/8 Micro-Laser Chisel:** Surgical Setting-1 micro-phaser for live `1/8` voxel carving/adding (with `X` symmetry).
  * **`[4]` Replicator 1/8 Pattern Stamper:** Materialize any of 48+ carved shapes with 48-orientation rotation (`R`/`Shift+R`), mirroring (`M`), and translucent Blue 3D Ghost preview.
  * **`[5]` Mark IX Starfleet Tricorder:** Holographic cyan scan cone — **now prevents re-scanning already-cataloged items** (showing a calm green `[LOCKED ✓]` ring instead of re-triggering scans).
  * **`[6]` 3×3 Plasma Terrain Shaper:** Heavy dual-barrel engineering tool that carves **3×3 tunnels** (9 blocks at once) and lays **3×3 flat decks/walls** with a full **3×3 Blue Ghost preview**!
  * **`[7]` Starfleet Hydro-Siphon Canister:** Scoop water, Trill symbiont fluid, Great Link gold, silver-blood, or magma (`LMB`) and pour flowing liquid anywhere (`RMB`)!
* **Real Water & Liquid Flow Physics:** Breaking blocks next to or beneath water — or pouring fluid with the Hydro-Siphon `[7]` — now triggers live cellular **cascading waterfalls** straight down into caves and **spreading pools** (up to 6 blocks outward; magma spreads slower & shorter).
* **Fixed Invisible Chunk-Border Blocks:** Padded the off-thread 3D cave grid so chunk borders and interior cells evaluate identical trilinear caves (plus dungeon doorways), eliminating invisible solid walls along chunk seams that only appeared after breaking a block.

### v0.5.1 — Crisp Voxel Silhouette Restored + Sculpted Contour & Bevel-Shading Shader
* **Crisp Voxel Block Geometry + Rich Contour Shading:** Reverted the rounded/blobby sphere shapes back to the sharp, authentic **Star Trek voxel-block style** across all **73 races** and **64 creatures**, and upgraded every character, uniform, and creature material with a custom **Bevel-AO & Contour Shading PBR Shader** (subtle darkened seam bevels, warm top-to-bottom directional shading, center-face crown shading, stronger 256×256 normal relief, and soft Fresnel rim lighting) while keeping all **live per-part creature animations** and **real swimmable water**!

### v0.5.0 — Real Swimmable Rippling Water, 6 New Aquatic Creatures & Sculpted Living Character/Creature Models
* **Real Translucent, Rippling, Swimmable Water & Alien Oceans:** All 5 planetary liquids (**Class-M Ocean Water**, **Trill Glowing Symbiont Pools**, **Great Link Golden Ocean**, **Demon Silver-Blood**, and **Vulcan Magma**) now render on a separate translucent, animated wave-rippling shader mesh with zero solid-floor barrier — splash right in, see clearly down to sandy seabeds and glowing coral reefs, swim up with **`Space`**, dive with **`Ctrl`**, hear synthesized water splash & swim audio, and experience a custom underwater screen tint when submerged.
* **6 Brand-New Aquatic Species Swimming Underwater (64 Unique Creatures Total):** Oceans, lagoons, coral reefs, and symbiont pools are now inhabited by **Risan Luminous Reef Rays**, **Starfleet Cetacean Ops Bottlenose Dolphins**, **Mak'ala Bioluminescent Nautiluses**, **Bajoran River Ribbon-Fish**, **Andorian Cryo-Medusas**, and **Abyssal Bioluminescent Anglers** (all scannable with your Mark IX Tricorder!).
* **Sculpted, Organic, More-Alive Characters & Creatures:** Upgraded biological characters, outpost NPCs, and wildlife from sharp cube blocks to smooth sculpted ellipsoids, tapered cylindrical limbs, rounded shoulders/boots, and contoured torsos (while preserving crisp faceted tech/crystal geometry for Borg, robotic, and mineral entities). Added **live per-part procedural animations** across creatures (breathing chests, flapping wings & swimming fins, striding legs, wagging/undulating tails, swaying jellyfish tentacles, and glancing heads) plus chest breathing on characters!

### v0.4.2 — Phaser Beam Cleanup Fix
* **Fixed Stuck Phaser Beam:** Fixed a bug where the phaser beam could stay frozen on screen after releasing Left-Click or aiming at indestructible bedrock (`y = 0`).

### v0.4.1 — Authentic Starfleet Phaser Tool Audio
* **Classic Starfleet Phaser Beam Sound:** Replaced the excavation tick with a continuous, seamless **TNG/DS9/Voyager-style Starfleet Hand Phaser beam** — complete with an energetic phaser ignition snap, dual-harmonic oscillating beam hum that rises in pitch as a block heats up, a phase-dissolve vaporization pop on break, and a surgical Setting-1 micro-phaser zap for 1/8 chiseling.

### v0.4.0 — Milestone 2: Starfleet Mark IX Tricorder, Scan-to-Unlock Replicator, Survey Codex & Interactive Outpost Living
* **Handheld Mark IX Starfleet Tricorder (`4` Key):** Switch to a 3D held Starfleet Tricorder that projects a holographic cyan **Scan Cone**, spinning **Target Lock Ring**, and authentic synthesized **Tricorder trill warble** when holding Left-Click on alien flora, rare cave/dungeon ores, or any of the **58 surface & subterranean creatures**.
* **Scan-to-Unlock Replicator & Persistent Survey Codex (`J` Key):** Exotic Star Trek materials (*Dilithium*, *Chroniton*, *Benamite*, *Metaphasic*, *Gold-Pressed Latinum*, *Borg Conduit Lattice*, *Iconian Stone*, *Bioluminescent Flora*, etc.) unlock permanently in your LCARS Replicator when you scan them or native wildlife with your Tricorder — plus a one-click **`Creative Mode (Unlock All 118)`** toggle in the Replicator whenever you want instant free-build access. Track all scanned wildlife, unlocked materials, and explored worlds in the **Survey Codex (`J`)**.
* **Interactive Outpost Equipment (`E` Key — Works on Player-Built Stations Too!):**
  * **Replicator Alcove (`E`):** Replicate Star Trek classics for 3-minute cozy exploration buffs — *Tea, Earl Grey, Hot* (`+28% Speed`), *Klingon Raktajino* (`+45% Dig Speed`), *Vulcan Plomeek Soup* (`+22% Jump`), *Risan Bioluminescent Nectar* (`Warm Cave Aura`), and *Warrior's Gagh & Bloodwine* (`+4m Reach`).
  * **LCARS Planetary Console (`E`):** Set planetary lighting (**Dawn / Noon / Golden Dusk / Starlit Night**), pause/resume the day-night sky cycle, and bookmark **Personal Transporter Waypoints** anywhere on any world (even deep inside caves or towers!).
  * **Transporter Pad (`E` or `P`):** Beam across all **57 Star Trek worlds** (with `[OK]` badges on explored worlds) OR beam directly to any of your **Saved Personal Waypoints**.
  * **Friendly Outpost Officers (`E`):** Walk up and greet strolling Starfleet officers for planetary exploration hints.

### v0.3.2 — Seamless Deep Cave Walls & Local-Cave Unstuck Fix
* **Fixed Deep-Cave Surface Teleport:** Fixed a cave chunk-border bug where underground cave walls below water level (`y <= 50`) were losing their collision faces at chunk edges, and updated terrain rescue to require full burial (`0.45s`) and nudge you into the **nearest local cave air pocket** instead of teleporting you back up to the surface.

### v0.3.1 — Anti-Stuck Terrain Rescue, Unloaded-Chunk Fall Guard & Emergency Beam-Home (`H`)
* **Never Get Trapped in Terrain While Exploring:** Suspended gravity and damped forward speed when reaching an unloaded chunk edge so sprinting or jetpacking can never drop you inside newly streaming rock.
* **Automatic Site-to-Site Terrain Rescue:** If you ever become embedded inside solid blocks, the game automatically transports you up to the nearest open air pocket.
* **Instant Beam-Home Hotkey (`H`):** Press **`H`** anytime (including deep inside caves) to beam straight back to your planet's Starfleet Outpost Transporter Pad.

### v0.3.0 — 128-Block Build Height & Depth, 3D Cave Networks, Star Trek Underground Dungeons & Cave Wildlife
* **4× Deeper & Taller Worlds (128 Blocks Vertical):** Expanded chunks from 32 to **128 blocks tall**—giving you **54 blocks of deep underground strata** down to bedrock (`y = 0`) and **73+ blocks of open vertical build sky** above ground (with the drifting cloud deck raised cleanly above the 128m ceiling so tall starbases and towers never clip into clouds).
* **Interconnected 3D Cave Networks & Cave Flora:** Explorable Minecraft-style winding spaghetti tunnels and soaring vaulted grottoes cut seamlessly across chunk boundaries, complete with **natural surface cave entrances** (including a Starfleet survey-beacon-marked cave entrance just East of your starter outpost!), **hanging stalactites**, **rising stalagmites**, **glowing bioluminescent cave mushrooms & hanging spore vines**, **subterranean magma/symbiont pools**, and **depth-tiered Star Trek mineral seams** (tritanium/duranium upper crust → pergium/latinum mid-caverns → rare dilithium, chroniton & benamite deep strata).
* **Procedural Star Trek Underground Dungeons & Ancient Vaults:** Discover illuminated subterranean chambers with pillared colonnades, geometric energy floor conduits, central artifact pedestals, and 4 cave-linked entryways across **4 Star Trek vault themes**: *Iconian Subspace Ruin Vaults*, *Borg Sub-Surface Regeneration Nodes*, *Ancient Precursor Temple Crypts*, and *Abandoned Deep-Crust Dilithium Mining Outposts*.
* **6 Brand-New Unique Subterranean Creatures (58 Total Species):** Caves and underground vaults are now inhabited by dedicated glowing cave & dungeon wildlife—**Mak'ala Cave Mycelite**, **Dilithium Crystal Mite**, **Subterranean Echo-Ray**, **Deep-Crust Magma Wyrm**, **Ancient Iconian Vault Sentinel**, and **Cavern Spore Lantern**—alongside canonical underground species like the *Janus VI Horta*, *Ceti Eel*, and *Borg Maintenance Spider*.
* **Starfleet Wrist-Beacon Headlamp (`L`) & Depth HUD:** Press **`L`** anytime to toggle your personal Forward+ shadow-casting Starfleet Headlamp & cave fill glow, and track your live elevation zone (`HIGH SKY` / `SURFACE` / `CAVERNS` / `DEEP ABYSS`) in the LCARS top bar.

### v0.2.0 — Stutter-Free Threaded Chunks, Biome Variety, Animated Characters, Blue Ghost Previews & Tactile Digging Tools
* **Zero-Stutter Background Chunk Streaming:** Terrain generation and fast direct-array voxel meshing now run off the main thread via Godot's `WorkerThreadPool` (committing at most one chunk per frame while keeping player edits instant), eliminating chunk-load lag even while sprinting.
* **Distinct Planetary Terrains, Alien Flora & Multi-Species Wildlife:** Every planet now generates one of **8 distinct terrain shapes** (rolling hills, flat-top mesas & canyons, sharp volcanic crags, sculpted glacial ridges, tropical coral atolls, geometric Borg/ancient tech grids, undulating organic oceans, and terraced crystal basins), **8 unique alien flora & landform suites** (conical pines, broadleaf oaks, curved leaning palms, coral fans, saguaro cacti, eroded hoodoos, jagged crystal spires, volcanic chimneys, giant glowing mushrooms, Borg conduit pylons, and sweeping bio-arches), and **5 distinct native creature species** per world (including soaring aerial creatures, hoppers, and animated ground wanderers).
* **Forward-Facing 3rd-Person Camera & Real Character Animations:** Fixed `"V"` 3rd-person camera facing so your character faces forward with the camera, and added articulated limb animations (swinging legs/arms, triped gait, jump/jetpack poses, and right-arm tool swings) for both your player avatar and strolling outpost NPCs.
* **Translucent Blue Ghost Previews Everywhere:** All 3 building modes (**Full Block**, **1/8 Carved Stamp**, and **1/8 Micro-Chisel** with mirror symmetry) now display a translucent blue holographic ghost block showing exact placement, shape, and orientation before you click.
* **Held Starfleet Multi-Tool, Progressive Digging, Debris & Sci-Fi SFX:** Added a 1st-person held Starfleet Phase-Excavator/Multi-Tool viewmodel that changes emitter color per mode, a visible excavation/materialization beam, progressive hold-to-dig excavation with an LCARS crosshair progress bar, tumbling 3D voxel debris & cyan materialization particle bursts, and synthesized sci-fi tool audio.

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
| `WASD` / `Shift` / `Space` / `Ctrl` | Move / Sprint / Jump or **Swim Up** / **Dive Underwater** (adapts to gravity) |
| `F` | Toggle Jetpack Hover (`Space` Up / `Ctrl` Down) |
| `L` | Toggle Starfleet Wrist-Beacon Headlamp (for caves & dungeons) |
| `H` | Site-to-Site Transport back to the Starter Outpost Pad |
| `V` | Toggle 1st-Person / 3rd-Person (shows your custom character) |
| `1`–`7` | 7-Slot Toolbelt: **Hands** / **Phaser** / **1/8 Chisel** / **Stamper** / **Tricorder** / **3×3 Shaper** / **Hydro-Siphon** |
| `Hold Left-Click` / `Right-Click` | Excavate, Carve, or **Tricorder Scan** / Place Block or Pattern (Blue Ghost) |
| `E` | Interact with Replicator Alcoves, LCARS Consoles, Transporter Pads & Outpost Officers |
| `J` | Open **Starfleet Planetary Survey Codex** (Scanned Wildlife, Exotic Unlocks & Worlds) |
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
