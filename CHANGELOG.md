# Changelog

All notable updates to **Star Trek Voxel Sandbox** are listed here in plain English.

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
