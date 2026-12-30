# Changelog

All notable updates to **Star Trek Voxel Sandbox** are listed here in plain English.

## v0.6.2 — 2026-12-30 (Zero Synthetic Audio — Real Studio Foley Only)
### Changed
- **Eliminated All Procedural Synth Sounds:** Removed all `_synth_*` audio generators from `player_controller.gd`. Every sound played now comes exclusively from real studio-recorded Foley WAV files in `assets/audio/` (water splashes, Coral Sea underwater ambience, bubbles, bare-hand gather, block break, block place), with automatic hot-loading if authentic phaser/tricorder/discovery `.wav` files are dropped into `assets/audio/`.

## v0.6.1 — 2026-12-30 (Real Studio Underwater Foley Audio)
### Improved & Fixed
- **Replaced Harsh Synthetic Swim Audio:** Completely removed the loud synthetic swimming noise and replaced water entry splashes, submerged Coral Sea ambience, gentle underwater bubbles, and bare-hand gathering impacts with real studio-recorded Foley WAVs (`assets/audio/`).

## v0.6.0 — 2026-12-30 (7-Slot Toolbelt with Bare Hands, Flowing Water Physics, No Re-Scanning & Chunk-Seam Fix)
### Added & Fixed
- **7-Slot Starfleet Explorer Toolbelt (`1`–`7` + LCARS Hotbar):** Added **Bare Hands (`1`)** matching your custom character's skin & uniform sleeves (gathers soft earth/flora by hand), **Type-II Phaser (`2`)**, **1/8 Micro-Laser Chisel (`3`)**, **Replicator Pattern Stamper (`4`)**, **Mark IX Tricorder (`5`)**, **3×3 Plasma Terrain Shaper (`6`)** (excavates 3×3 tunnels & places 3×3 decks with a 3×3 Blue Ghost), and **Hydro-Siphon Canister (`7`)** (scoops and pours flowing water/alien liquids).
- **Cellular Water & Liquid Flow Mechanics:** Digging near/under liquids or pouring with the Hydro-Siphon now drives real cascading waterfalls into caves and horizontal spreading pools (with slower, shorter flow for magma).
- **No Duplicate Tricorder Scans:** Already-cataloged flora, minerals, and creatures now display a calm green `ALREADY CATALOGED [✓]` ring and cannot be re-scanned.
- **Fixed Invisible Chunk-Border Solid Blocks:** Padded the off-thread coarse 3D cave grid (`11×cy×11`) and added dungeon-doorway border checks so chunk borders match adjacent chunks identically, eliminating invisible walls that previously popped into view only after shooting a block.

## v0.5.1 — 2026-12-29 (Crisp Voxel Models Restored + Sculpted Contour & Bevel-Shading Shader)
### Changed & Improved
- **Restored Crisp Voxel Geometry:** Replaced the rounded ellipsoid/cylinder shapes on characters and creatures back with crisp `BoxMesh` voxel geometry while keeping all 64 species (including the 6 aquatic creatures) and all live per-part breathing, wing-flapping, leg-striding, tail-wagging, and tentacle-swaying animations.
- **Bevel-Edge AO & Contour Shading Shader:** Added a custom PBR contour shader in `AssetCatalog` (`get_bio_material` & `get_contoured_flat_material`) that adds subtle seam bevel ambient occlusion, top-to-bottom studio contour shading, soft face-center crown highlights, stronger 256×256 normal-map relief, and soft Fresnel silhouette rim lighting to every voxel character, uniform, and creature part.

## v0.5.0 — 2026-12-29 (Real Swimmable Water, 6 Aquatic Creatures & Sculpted Organic Living Models)
### Added & Improved
- **Translucent Animated Swimmable Liquids:** Split liquid blocks (`earth_water`, `trill_pool`, `great_link_gold`, `demon_silver_blood`, `vulcan_lava`) onto a dedicated non-colliding `ChunkLiquidMesh` with an animated dual-wave Fresnel/caustic shader (`cull_disabled` so water looks great from both above and underwater), recessed shorelines, seamless liquid-to-liquid chunk culling, and visible underwater seabeds & coral reefs.
- **Buoyancy, Swimming Physics & Underwater Tint:** Added fluid underwater swimming (`Space` to swim up / crest onto shore, `Ctrl` to dive), synthesized splash & swim stroke SFX, water droplet bursts, and per-liquid underwater camera tint overlays.
- **6 Brand-New Aquatic Species (64 Total Unique Creatures):** Added *Risan Luminous Reef Ray*, *Starfleet Cetacean Bottlenose*, *Mak'ala Bioluminescent Nautilus*, *Bajoran River Ribbon-Fish*, *Andorian Cryo-Medusa*, and *Abyssal Bioluminescent Angler*, spawning and swimming dynamically inside planet lakes, oceans, and reefs (all scannable via Tricorder `[4]`).
- **Less Blocky, More Alive Sculpted Models:** Upgraded biological creatures and all 73 character races from rigid cubes to smooth sculpted ellipsoids & tapered cylinders (preserving crisp faceted geometry for robots, Borg, and crystal entities), and added live per-part animations (breathing torsos, flapping wings & fins, alternating striding legs, wagging tails, swaying tentacles, and glancing heads).

## v0.4.2 — 2026-12-29 (Phaser Beam Visibility Fix)
### Fixed
- **Stuck Phaser Beam:** Ensured `_tool_beam` immediately hides in `_reset_dig_state()` and on every non-firing frame of `_tick_tool_actions()`, so aiming at indestructible bedrock or releasing Left-Click never leaves the laser frozen on screen.

## v0.4.1 — 2026-12-29 (Authentic Starfleet Phaser Tool Audio)
### Improved
- **Starfleet Phaser Excavation & Chisel Audio:** Replaced the generic digging tick with a synthesized classic Starfleet Hand Phaser ignition transient + seamless looping dual-harmonic FM/ring-modulated phaser beam hum (rising smoothly in pitch as blocks excavate), a phase-dissolve vaporization burst on break, a surgical Setting-1 micro-phaser pulse for 1/8 chiseling, and a subtle pulsing beam width while firing.

## v0.4.0 — 2026-12-29 (Milestone 2: Mark IX Tricorder, Scan-to-Unlock Replicator, Survey Codex & Interactive Outpost)
### Added
- **Mark IX Starfleet Tricorder (`4`):** 3D held Tricorder viewmodel, holographic cyan scan cone & spinning target ring, synthesized FM Tricorder trill audio + LCARS discovery chime, live right-hand LCARS Sensor Lock card, and ray-sphere bio-scanning across all 58 surface & subterranean creatures plus all 118 blocks/ores/flora.
- **Scan-to-Unlock Replicator Progression & Persistent Codex (`J`):** Scanning exotic flora, cave/dungeon minerals, and creatures permanently unlocks exclusive Replicator building blocks (saved to `user://survey_codex.json`), with a `Creative Mode (Unlock All 118)` toggle inside the Replicator (`B`) and a full Starfleet Science Survey Codex (`J`).
- **Interactive Outpost & Quarters Living (`E`):** Walk up and interact with any Replicator Alcove (5 iconic Star Trek drinks/meals granting 3-minute exploration buffs: *Earl Grey*, *Raktajino*, *Plomeek Soup*, *Risan Nectar*, *Gagh & Bloodwine*), LCARS Console (set Dawn/Noon/Dusk/Night, freeze time, and drop Personal Transporter Waypoints), Transporter Pad (beam between 57 worlds or Saved Waypoints), and Outpost Officers. Works on both starter outposts and player-built stations!

## v0.3.2 — 2026-12-29 (Deep Cave Wall Collision & Local-Cave Unstuck Fix)
### Fixed
- **Watertight Cave Walls Across Chunk Borders:** Fixed `_border_is_solid_at` in `voxel_world.gd` so caves below surface water level (`y <= 50`) no longer suppress solid wall faces and trimesh collision along chunk boundaries.
- **No More Unwanted Surface Teleports While Spelunking:** Changed the anti-stuck terrain guard to require all 3 body check points to be buried in solid rock for `0.45s` continuously, and updated `find_nearest_safe_air` to search local open cave air (`1–6m` radius) first instead of shooting straight up to the surface.

## v0.3.1 — 2026-12-29 (Anti-Stuck Terrain Rescue, Unloaded-Chunk Guard & Beam Home Hotkey)
### Fixed & Added
- **Unloaded-Chunk Fall Guard:** Prevents falling into unloaded chunks when sprinting or flying fast ahead of background chunk streaming, and prioritizes up to 2 commits/frame for immediately adjacent chunks.
- **Automatic Terrain Unstuck Rescue:** Automatically detects if the player ever becomes embedded inside solid terrain and transports them cleanly to the nearest open air pocket above.
- **Site-to-Site Beam Home (`H`):** Press **`H`** anytime to beam right back to your planet's Starter Outpost Transporter Pad with cyan transporter particles and chime.

## v0.3.0 — 2026-12-29 (128-Block Height & Depth, 3D Caves, Star Trek Underground Dungeons & Cave Fauna)
### World Height, Caves & Dungeons
- **128-Block Vertical World Height (`16×128×16` Chunks):** Expanded world height 4× (54m deep underground to bedrock + 73m vertical build sky above the starter outpost), with active-height bounds (`max_y`) and fast 2×2×2 coarse trilinear cave sampling on worker threads so streaming stays smooth and cave walls stitch seamlessly across chunk borders. Raised the celestial cloud deck to `y = 148–198` above the new build ceiling.
- **3D Winding Cave Networks & Subterranean Flora:** Generated interconnected spaghetti tunnels, grand vaulted caverns, deep subterranean glowing pools/magma lakes, depth-tiered ore veins (tritanium/duranium → pergium/latinum → dilithium/chroniton/benamite), hanging stalactites, rising stalagmites, giant glowing bioluminescent cave mushrooms, and draping glowing spore vines. Added a scenic beacon-marked cave entrance just East of every planet's starter outpost leading down into a nearby underground vault.
- **Procedural Star Trek Underground Dungeons:** Added 4 themed multi-entrance subterranean vault designs (*Iconian Gateway Vault*, *Borg Sub-Surface Regeneration Node*, *Ancient Precursor Temple Crypt*, and *Abandoned Deep-Crust Mining Vault*) featuring pillared halls, glowing floor conduits, recessed ceiling luminaires, and central rare-artifact pedestals.

### Subterranean Wildlife & Cave Exploration Tools
- **6 New Unique Subterranean Cave & Dungeon Creatures (58 Total Unique Species):** Added bespoke, 100%-connected voxel models for *Mak'ala Cave Mycelite*, *Dilithium Crystal Mite*, *Subterranean Echo-Ray*, *Deep-Crust Magma Wyrm*, *Ancient Iconian Vault Sentinel*, and *Cavern Spore Lantern*, spawning dynamically inside real underground caves & vaults alongside canonical cave species (*Janus VI Horta*, *Ceti Eel*, *Borg Maintenance Spider*, *Ocampa Glowmoth*).
- **Starfleet Wrist-Beacon Headlamp (`L`) & Stratum Depth HUD:** Added a toggleable shadow-casting Forward+ headlamp + soft cave fill light (`L`) and live LCARS stratum altitude telemetry (`HIGH SKY` / `SURFACE` / `CAVERNS` / `DEEP ABYSS`).

## v0.2.0 — 2026-12-29 (Playtest Polish: Threaded Chunks, Biome Flora/Fauna, Animations, Blue Ghosts & Digging Tools)
### Performance & Engine
- **Background-Threaded Chunk Streaming:** Moved procedural terrain generation and chunk face-culling into Godot's `WorkerThreadPool` using fast direct `PackedVector3Array` / `PackedVector2Array` buffers (replacing slow main-thread `SurfaceTool` loops and removing expensive underground 3D noise calls). Commits at most one streamed chunk per frame so sprinting across worlds stays smooth while player edits stay instant.

### World Variety
- **8 Distinct Planetary Terrain Profiles:** Replaced uniform hills with biome-driven terrain shapes across all 57 worlds—flat-top mesas & canyons (Vulcan, Cestus III, Cardassia), sharp volcanic crags (Qo'noS, Badlands), sculpted glacial ridges (Andoria, Rura Penthe), tropical coral atolls (Risa, Orion), geometric Borg/ancient stepped platforms & trenches (Borg Unicomplex, Voth), luminous organic seas (Fluidic Space, Founders' Homeworld), terraced crystal basins (Trill, Tholia, Talos IV), and Class-M rolling valleys.
- **8 Unique Alien Flora & Landform Suites:** Replaced the single tree silhouette with planet-specific voxel models including conical pines, wide broadleaf oaks, curved leaning palms & coral fans, ribbed saguaro cacti & hoodoo pillars, jagged crystal spires, obsidian volcanic chimneys, giant glowing curved alien mushrooms, Borg cybernetic conduit pylons, and sweeping organic bio-arches.
- **Multi-Species Native Fauna:** Each planet now spawns **8 peaceful creatures drawn from 5 distinct species & body plans**, honoring aerial soaring/hovering locomotion, playful hopping, and lively ground-wander sway.

### Characters, Ghost Previews & Tactile Tools
- **Fixed 3rd-Person Facing & Articulated Animations:** Rotated the player rig to face forward in `"V"` 3rd-person view and added full articulated leg/arm/triped walking, sprinting, jumping, jetpack hovering, and right-arm tool-swing animations for both the player and strolling outpost NPCs.
- **Translucent Blue Ghost Previews for All Placement Actions:** Added blue holographic placement previews to Mode 1 (Full Block), Mode 2 (1/8 Carved Stamp with live 48-orientation rotation & mirror), and Mode 3 (Live 1/8 Micro-Chisel including mirrored ghost cubes when Symmetry `X` is active).
- **Held Starfleet Multi-Tool, Progressive Digging & Effects:** Added a 1st-person held multi-tool viewmodel with mode-colored emitter tips, live excavation/materialization energy beam, hold-to-dig excavation timing with an LCARS progress bar under the crosshair, 3D tumbling voxel debris & Starfleet cyan materialization sparkles, and synthesized sci-fi tool SFX.

### Bug Fixes
- Repaired a corrupted `ore_metaphasic.tres` material file so all 118/118 PBR block materials verify cleanly.

## v0.1.0 — 2026-12-28 (Milestone 1: Playable Worlds, 1/8 Chiseling & Complete Asset Library)
### Added
- **Full Canonical Star Trek Asset Library (TOS, Movies I–VI, TNG, Movies VII–X, DS9, Voyager):**
  - **73 races** with modular anatomy genomes, **27 uniform & faction attire styles**, and **24 ready-to-spawn NPC presets**.
  - **57 themed planets & realms** with custom sky gradients, Volumetric Fog, gravity, native flora/minerals, and peaceful roaming wildlife.
  - **118 seamless 256×256 PBR block materials** (`albedo`, `normal`, `roughness`, `emission`) plus **32 bio/skin/uniform/creature PBR texture sets** (including true overlapping reptile scales).
  - **48 pre-carved 1/8 (`8×8×8`) micro-voxel patterns** with a **48-orientation rotation & mirroring engine**.
  - **81 structurally unique, gap-free voxel starships, shuttles, and stations** (honoring canonical impulse vents & warp nacelles without center rear thrusters).
  - **52 species-unique animated voxel creatures & spaceborne entities** verified for zero floating parts.
- **Interactive LCARS Character Creator & 3D Asset Studio:** Build custom characters or invent new races with dynamic layout-filtered dropdowns (hiding/graying out incompatible parts), save custom JSON presets, browse every asset in 3D, and beam directly into the playable world as your character.
- **Playable Procedural Planet Engine:** Streaming `16×32×16` voxel chunks with exact 1/8 collision, starter Starfleet Transporter Outpost arch, 1st/3rd-person player controller with Jetpack hover, Full Block / 1/8 Pattern Stamp / Live 1/8 Mirror-Symmetry Chisel modes, in-world pattern capture (`G`), and an instant 57-planet Transporter Beamer (`P`).
- **Off-World Celestial Skies & Atmosphere:** Opaque crescent-shaded orbital planets & moons, depth-occluded planetary rings with real planetary shadow casting, gigantic atmospheric-hazed orbital starships & stations (*Enterprise-D*, *Deep Space 9*, *Borg Tactical Cube*, *Negh'Var*, etc.), two-layer drifting sky clouds, and aerial-perspective distance haze + Volumetric Fog.
