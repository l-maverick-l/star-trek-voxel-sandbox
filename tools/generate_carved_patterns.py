"""Generates 48 iconic 1/8 micro-voxel (8x8x8) carved block patterns in data/carved_patterns.json.
Each pattern stores a primary & accent block ID and an RLE-encoded 8x8x8 grid (values: 0=air, 1=primary, 2=accent).
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
OUT_JSON = DATA_DIR / "carved_patterns.json"


def empty_grid():
    return [[[0 for _ in range(8)] for _ in range(8)] for _ in range(8)]


def fill(g, x0, y0, z0, x1, y1, z1, v=1):
    for x in range(max(0, x0), min(8, x1)):
        for y in range(max(0, y0), min(8, y1)):
            for z in range(max(0, z0), min(8, z1)):
                g[x][y][z] = v


def rle_encode(g):
    flat = []
    for y in range(8):
        for z in range(8):
            for x in range(8):
                flat.append(g[x][y][z])
    out = []
    cur = flat[0]
    cnt = 1
    for v in flat[1:]:
        if v == cur:
            cnt += 1
        else:
            out.append([cur, cnt])
            cur = v
            cnt = 1
    out.append([cur, cnt])
    return out


def make_patterns():
    pats = []

    def add(pid, name, category, era, primary, accent, grid, sym="rotatable", desc=""):
        pats.append({
            "id": pid,
            "name": name,
            "category": category,
            "era": era,
            "default_primary": primary,
            "default_accent": accent,
            "symmetry": sym,
            "voxels_rle": rle_encode(grid),
            "description": desc,
        })

    # 1-3: Slabs
    g = empty_grid(); fill(g, 0, 0, 0, 8, 4, 8, 1); fill(g, 0, 3, 0, 8, 4, 1, 2)
    add("slab_bottom_half", "Half-Height Deck Slab (4/8)", "architectural", "ALL", "sf_tng_hull", "sf_lcars_amber", g, desc="4/8 deck plate with front accent edge.")

    g = empty_grid(); fill(g, 0, 0, 0, 8, 2, 8, 1)
    add("slab_thin_quarter", "Quarter Deck Plate (2/8)", "architectural", "ALL", "sf_ds9_alloy", "sf_jefferies_grate", g, desc="Slim 2/8 structural catwalk plate.")

    g = empty_grid(); fill(g, 0, 0, 0, 8, 1, 8, 1)
    add("slab_micro_eighth", "Micro Veneer Panel (1/8)", "architectural", "ALL", "sf_tng_wall", "sf_lcars_cyan", g, desc="Ultra-thin 1/8 cladding layer for custom interiors.")

    # 4-8: Stairs & Slopes
    g = empty_grid()
    for s in range(4):
        fill(g, 0, 0, s * 2, 8, (s + 1) * 2, 8, 1)
        fill(g, 0, (s + 1) * 2 - 1, s * 2, 8, (s + 1) * 2, s * 2 + 1, 2)
    add("stairs_4step", "Starfleet 4-Step Stairs", "architectural", "ALL", "sf_voy_corridor", "sf_lcars_cyan", g, desc="Lit 4-step starship deck staircase.")

    g = empty_grid()
    for s in range(8):
        fill(g, 0, 0, s, 8, s + 1, 8, 1)
    add("stairs_8step_fine", "Fine 1/8 Micro-Stairs", "architectural", "ALL", "betazed_marble", "bajoran_gold_filigree", g, desc="Smooth 8-riser micro-voxel staircase.")

    g = empty_grid()
    for s in range(8):
        fill(g, 0, 0, s, 8, s + 1, s + 1, 1)
        if s < 7:
            fill(g, 0, 0, s + 1, 8, s + 1, 8, 1)
    add("slope_45_smooth", "45-Degree Hull Bevel Slope", "architectural", "ALL", "sf_refit_hull", "sf_tng_hull", g, desc="1/8-stepped sloped hull armor for sleek starship contours.")

    g = empty_grid()
    for x in range(8):
        for z in range(8):
            h = min(x, z) + 1
            fill(g, x, 0, z, x + 1, h, z + 1, 1)
    add("slope_corner_outer", "Outer Bevel Corner", "architectural", "ALL", "sf_refit_hull", "sf_tng_hull", g, desc="Outer mitered 45-degree corner bevel.")

    g = empty_grid()
    for x in range(8):
        for z in range(8):
            h = max(x, z) + 1
            fill(g, x, 0, z, x + 1, h, z + 1, 1)
    add("slope_corner_inner", "Inner Bevel Corner", "architectural", "ALL", "sf_refit_hull", "sf_tng_hull", g, desc="Inner mitered 45-degree corner bevel.")

    # 9-18: Bulkheads, Windows, Railings
    g = empty_grid()
    fill(g, 0, 0, 5, 8, 8, 8, 1)
    fill(g, 0, 0, 3, 2, 2, 5, 1); fill(g, 6, 0, 3, 8, 2, 5, 1)
    fill(g, 0, 6, 3, 2, 8, 5, 1); fill(g, 6, 6, 3, 8, 8, 5, 1)
    fill(g, 0, 2, 4, 2, 6, 5, 1); fill(g, 6, 2, 4, 8, 6, 5, 1)
    fill(g, 2, 7, 4, 6, 8, 5, 2)
    add("bulkhead_curve_tng", "TNG Curved Corridor Rib", "architectural", "TNG", "sf_tng_wall", "sf_ceiling_light", g, desc="Signature curved Enterprise-D corridor rib with top light strip.")

    g = empty_grid()
    fill(g, 0, 6, 0, 8, 8, 8, 1)
    fill(g, 0, 4, 0, 2, 6, 8, 1); fill(g, 6, 4, 0, 8, 6, 8, 1)
    fill(g, 0, 0, 0, 1, 4, 8, 1); fill(g, 7, 0, 0, 8, 4, 8, 1)
    fill(g, 1, 5, 0, 2, 6, 8, 2); fill(g, 6, 5, 0, 7, 6, 8, 2)
    add("bulkhead_arch_top", "Starfleet Doorway Arch", "architectural", "ALL", "sf_tng_wall", "sf_lcars_amber", g, desc="Beveled Starfleet doorway arch frame.")

    g = empty_grid()
    fill(g, 2, 0, 1, 6, 8, 7, 1); fill(g, 1, 0, 2, 7, 8, 6, 1)
    fill(g, 1, 0, 1, 7, 1, 7, 2); fill(g, 1, 7, 1, 7, 8, 7, 2)
    add("bulkhead_pillar_oct", "Octagonal Structural Pillar", "architectural", "ALL", "sf_voy_hull", "sf_lcars_cyan", g, desc="Octagonal column with top and base accent caps.")

    g = empty_grid()
    fill(g, 0, 0, 6, 8, 8, 8, 1)
    fill(g, 0, 0, 5, 8, 1, 6, 2); fill(g, 0, 7, 5, 8, 8, 6, 2)
    add("bulkhead_wall_trim", "Trimmed Interior Wall", "architectural", "TNG", "sf_tng_wall", "sf_tng_wood_rail", g, desc="Quarter-thick interior wall with baseboard and crown molding.")

    g = empty_grid()
    fill(g, 0, 0, 3, 8, 8, 5, 1)
    fill(g, 2, 2, 3, 6, 6, 5, 2)
    fill(g, 1, 3, 3, 7, 5, 5, 2)
    add("window_frame_oval", "Starfleet Oval Viewport", "architectural", "ALL", "sf_tng_hull", "sf_transparent_al", g, desc="Hull wall with beveled oval transparent aluminum window.")

    g = empty_grid()
    fill(g, 0, 0, 3, 8, 8, 5, 1)
    fill(g, 1, 1, 3, 7, 7, 5, 2)
    fill(g, 0, 6, 3, 2, 8, 5, 1); fill(g, 6, 6, 3, 8, 8, 5, 1)
    add("window_frame_trapezoid", "Ten Forward Angled Viewport", "architectural", "TNG", "sf_tng_wall", "sf_transparent_al", g, desc="Classic angled Enterprise-D lounge window frame.")

    g = empty_grid()
    fill(g, 0, 0, 2, 8, 8, 6, 1)
    fill(g, 2, 1, 2, 6, 7, 6, 0); fill(g, 1, 2, 2, 7, 6, 6, 0)
    fill(g, 2, 1, 3, 6, 2, 5, 2); fill(g, 2, 6, 3, 6, 7, 5, 2)
    add("jefferies_hatch_frame", "Jefferies Tube Access Ring", "architectural", "ALL", "sf_jefferies_grate", "sf_lcars_amber", g, desc="Octagonal maintenance crawlway portal.")

    g = empty_grid()
    fill(g, 0, 6, 0, 8, 8, 8, 1)
    fill(g, 2, 5, 0, 6, 6, 8, 2)
    add("ceiling_beam_lit", "Lit Ceiling Beam", "architectural", "ALL", "sf_voy_corridor", "sf_ceiling_light", g, desc="Ceiling beam with central recessed light bar.")

    g = empty_grid()
    fill(g, 0, 0, 3, 2, 6, 5, 1); fill(g, 6, 0, 3, 8, 6, 5, 1)
    fill(g, 0, 5, 2, 8, 7, 6, 2)
    add("railing_bridge_wood", "Enterprise-D Bridge Wood Railing", "architectural", "TNG", "sf_tng_wall", "sf_tng_wood_rail", g, desc="Iconic curved wooden horseshoe bridge railing section.")

    g = empty_grid()
    fill(g, 0, 0, 3, 1, 7, 5, 1); fill(g, 7, 0, 3, 8, 7, 5, 1)
    fill(g, 0, 6, 3, 8, 7, 5, 2); fill(g, 0, 3, 3, 8, 4, 5, 1)
    add("railing_industrial", "Engineering Safety Railing", "architectural", "ALL", "sf_jefferies_grate", "sf_lcars_amber", g, desc="Industrial catwalk guard railing.")

    # 19-36: Consoles, Tech & Furniture
    g = empty_grid()
    fill(g, 0, 0, 2, 8, 5, 8, 1)
    fill(g, 0, 5, 4, 8, 6, 8, 1)
    fill(g, 0, 6, 6, 8, 7, 8, 1)
    fill(g, 0, 5, 2, 8, 6, 4, 2)
    fill(g, 0, 6, 4, 8, 7, 6, 2)
    fill(g, 0, 7, 6, 8, 8, 8, 2)
    add("lcars_console_angled", "Angled LCARS Bridge Console", "furniture", "TNG", "sf_tng_wall", "sf_lcars_amber", g, desc="Sloped Starfleet tactical/helm console with luminous LCARS surface.")

    g = empty_grid()
    fill(g, 0, 0, 0, 8, 5, 8, 1)
    fill(g, 0, 0, 0, 2, 5, 2, 0)
    fill(g, 2, 5, 0, 8, 6, 8, 2)
    fill(g, 0, 5, 2, 2, 6, 8, 2)
    fill(g, 4, 6, 4, 8, 7, 8, 2)
    add("lcars_console_corner", "Corner LCARS Console", "furniture", "TNG", "sf_tng_wall", "sf_lcars_cyan", g, desc="90-degree wrap-around LCARS science station corner.")

    g = empty_grid()
    fill(g, 0, 0, 6, 8, 8, 8, 1)
    fill(g, 1, 2, 5, 7, 7, 6, 2)
    add("lcars_wall_terminal", "Wall-Mounted LCARS Panel", "furniture", "TNG", "sf_tng_wall", "sf_lcars_amber", g, desc="Recessed corridor or quarters LCARS interface terminal.")

    g = empty_grid()
    fill(g, 0, 0, 2, 8, 4, 8, 1)
    fill(g, 0, 4, 3, 8, 6, 8, 2)
    fill(g, 0, 6, 6, 8, 7, 8, 1)
    add("tos_console_angled", "TOS Helm Blinking Console", "furniture", "TOS", "sf_tos_bulkhead", "sf_tos_console", g, desc="Retro 23rd-century bridge station with colorful illuminated buttons.")

    g = empty_grid()
    fill(g, 2, 0, 2, 6, 2, 6, 1)  # pedestal
    fill(g, 1, 2, 1, 7, 4, 7, 1)  # seat
    fill(g, 1, 4, 5, 7, 8, 7, 1)  # backrest
    fill(g, 1, 4, 1, 2, 5, 6, 2); fill(g, 6, 4, 1, 7, 5, 6, 2)  # control armrests
    add("captain_chair", "Captain's Command Chair", "furniture", "ALL", "sf_tng_carpet", "sf_lcars_amber", g, desc="Bridge command chair with mini LCARS armrest controls.")

    g = empty_grid()
    fill(g, 3, 0, 3, 5, 3, 5, 1)
    fill(g, 2, 3, 2, 6, 4, 6, 1)
    fill(g, 2, 4, 5, 6, 7, 6, 2)
    add("crew_chair", "Starfleet Crew Chair", "furniture", "ALL", "sf_voy_corridor", "sf_tng_carpet", g, desc="Sleek pedestal chair for quarters, mess halls, and ready rooms.")

    g = empty_grid()
    fill(g, 0, 5, 1, 8, 6, 7, 1)
    fill(g, 0, 0, 1, 2, 5, 7, 1); fill(g, 6, 0, 1, 8, 5, 7, 1)
    fill(g, 2, 6, 4, 6, 7, 6, 2)
    add("quarters_desk", "Ready Room / Quarters Desk", "furniture", "TNG", "sf_tng_wood_rail", "sf_lcars_cyan", g, desc="Executive desk with integrated desktop LCARS viewer.")

    g = empty_grid()
    fill(g, 0, 0, 0, 8, 3, 8, 1)
    fill(g, 0, 3, 6, 8, 7, 8, 1)
    fill(g, 1, 5, 5, 7, 6, 6, 2)
    add("quarters_bed_head", "Crew Quarters Berth", "furniture", "ALL", "sf_tng_carpet", "sf_ceiling_light", g, desc="Cozy crew bunk with soft headboard ambient strip.")

    g = empty_grid()
    fill(g, 0, 0, 2, 8, 8, 8, 1)
    fill(g, 1, 2, 2, 7, 6, 6, 0)
    fill(g, 1, 2, 6, 7, 6, 7, 2)
    fill(g, 1, 1, 2, 7, 2, 6, 2)
    add("replicator_alcove", "Starfleet Replicator Alcove", "tech", "TNG", "sf_tng_wall", "sf_replicator_back", g, desc="Recessed matter-synthesis alcove with glowing emitter plate.")

    g = empty_grid()
    fill(g, 1, 0, 0, 7, 2, 8, 1); fill(g, 0, 0, 1, 8, 2, 7, 1)
    fill(g, 2, 2, 2, 6, 3, 6, 2)
    add("transporter_pad_hex", "Transporter Pad Emitter", "tech", "ALL", "sf_ds9_alloy", "sf_transporter_pad", g, desc="Raised octagonal transporter platform pad.")

    g = empty_grid()
    fill(g, 2, 0, 1, 6, 8, 7, 2); fill(g, 1, 0, 2, 7, 8, 6, 2)
    fill(g, 1, 0, 1, 7, 1, 7, 1); fill(g, 1, 3, 1, 7, 4, 7, 1); fill(g, 1, 7, 1, 7, 8, 7, 1)
    add("warp_core_segment", "Warp Core Containment Column", "tech", "ALL", "sf_ds9_alloy", "sf_warp_core", g, desc="Stackable magnetic-constriction warp core chamber segment.")

    g = empty_grid()
    fill(g, 0, 0, 4, 8, 8, 8, 1)
    fill(g, 0, 0, 2, 8, 2, 4, 1); fill(g, 0, 6, 2, 8, 8, 4, 1)
    fill(g, 0, 2, 3, 8, 6, 4, 2)
    add("viewscreen_frame_edge", "Bridge Viewscreen Bezel", "tech", "ALL", "sf_voy_corridor", "sf_lcars_cyan", g, desc="Angled border framing a bridge main viewer.")

    g = empty_grid()
    fill(g, 2, 0, 1, 6, 3, 7, 1)
    fill(g, 1, 3, 0, 7, 5, 8, 1)
    fill(g, 1, 4, 6, 7, 7, 8, 2)
    add("biobed_medical", "Sickbay Diagnostic Biobed", "tech", "ALL", "sf_tng_wall", "sf_lcars_cyan", g, desc="Sculpted Starfleet medical biobed with head-end vital readout.")

    g = empty_grid()
    fill(g, 0, 0, 1, 3, 8, 7, 1)
    fill(g, 0, 0, 0, 2, 8, 1, 2); fill(g, 0, 0, 7, 2, 8, 8, 2)
    add("holodeck_arch_pillar", "Holodeck Arch Pillar", "holodeck", "TNG", "sf_tng_hull", "sf_holodeck_grid", g, desc="Iconic beveled Holodeck control arch upright.")

    g = empty_grid()
    fill(g, 1, 0, 1, 7, 6, 7, 1)
    fill(g, 0, 1, 2, 8, 5, 6, 1); fill(g, 2, 1, 0, 6, 5, 8, 1)
    fill(g, 2, 5, 2, 6, 6, 6, 2)
    add("cargo_crate_starfleet", "Starfleet Cargo Container", "furniture", "ALL", "sf_tos_hull", "sf_lcars_amber", g, desc="Beveled Federation outpost supply crate.")

    g = empty_grid()
    fill(g, 1, 0, 1, 7, 4, 7, 1)
    fill(g, 2, 3, 2, 6, 5, 6, 2)
    add("planter_hydroponic", "Hydroponic Flora Planter", "furniture", "VOY", "sf_tng_wall", "flora_biolum_shroom", g, desc="Quarters planter box for alien botanical specimens.")

    g = empty_grid()
    fill(g, 2, 0, 2, 6, 5, 6, 1)
    fill(g, 0, 5, 0, 8, 6, 8, 1)
    fill(g, 1, 5, 1, 7, 6, 7, 2)
    add("table_conference", "Observation Lounge Table", "furniture", "TNG", "sf_tng_wood_rail", "sf_transparent_al", g, desc="Modular conference table section with glass inset.")

    g = empty_grid()
    fill(g, 2, 0, 2, 6, 2, 6, 1)
    fill(g, 3, 2, 3, 5, 8, 5, 1)
    fill(g, 2, 6, 2, 6, 7, 6, 2)
    add("comm_pillar_beacon", "Subspace Transceiver Spire", "tech", "ALL", "sf_refit_hull", "sf_warp_core", g, desc="Planetary colony communications beacon mast.")

    # 37-48: Faction Carved Variants
    g = empty_grid()
    fill(g, 0, 0, 0, 2, 6, 8, 1); fill(g, 6, 0, 0, 8, 6, 8, 1)
    fill(g, 1, 5, 0, 3, 7, 8, 1); fill(g, 5, 5, 0, 7, 7, 8, 1)
    fill(g, 2, 6, 0, 6, 8, 8, 1); fill(g, 3, 7, 0, 5, 8, 8, 2)
    add("vulcan_arch_rib", "Vulcan Temple Pointed Arch", "faction", "TOS", "vulcan_stone", "vulcan_bronze_trim", g, desc="Pointed basalt archway inspired by ShiKahr temples.")

    g = empty_grid()
    fill(g, 2, 0, 2, 6, 4, 6, 1)
    fill(g, 1, 4, 1, 7, 6, 7, 1)
    fill(g, 2, 6, 2, 6, 7, 6, 2)
    add("vulcan_brazier_pedestal", "Vulcan Ceremonial Brazier", "faction", "TOS", "vulcan_bronze_trim", "vulcan_lava", g, desc="Glowing ceremonial flame pedestal.")

    g = empty_grid()
    fill(g, 0, 0, 5, 8, 8, 8, 1)
    fill(g, 2, 0, 2, 6, 8, 5, 1)
    fill(g, 3, 1, 1, 5, 7, 2, 2)
    add("klingon_rib_spiked", "Klingon Spiked Hull Rib", "faction", "TNG", "klingon_bulkhead", "sf_impulse_red", g, desc="Heavy angular Klingon bulkhead rib with crimson lighting.")

    g = empty_grid()
    fill(g, 1, 0, 1, 7, 8, 7, 1)
    fill(g, 0, 2, 3, 8, 6, 5, 2); fill(g, 3, 2, 0, 5, 6, 8, 2)
    add("klingon_banner_pillar", "Klingon Fortress Pillar", "faction", "TNG", "klingon_hull", "klingon_bulkhead", g, desc="Armored imperial column for Great Halls and outposts.")

    g = empty_grid()
    fill(g, 0, 0, 6, 8, 8, 8, 1)
    fill(g, 0, 6, 2, 8, 8, 6, 1)
    fill(g, 1, 5, 4, 7, 6, 6, 2)
    add("romulan_curve_arch", "Romulan Emerald Swept Arch", "faction", "TNG", "romulan_hull", "romulan_singularity", g, desc="Sweeping Romulan bulkhead crown with green glow channel.")

    g = empty_grid()
    fill(g, 0, 0, 4, 8, 8, 8, 1)
    fill(g, 1, 0, 4, 7, 7, 7, 0)
    fill(g, 0, 0, 2, 2, 8, 4, 1); fill(g, 6, 0, 2, 8, 8, 4, 1)
    fill(g, 2, 1, 7, 6, 7, 8, 2)
    add("borg_alcove_frame", "Borg Regeneration Alcove", "faction", "VOY", "borg_hull", "borg_alcove_glow", g, desc="Iconic emerald-lit Borg regeneration niche.")

    g = empty_grid()
    fill(g, 3, 0, 3, 5, 8, 5, 1)
    fill(g, 0, 3, 3, 8, 5, 5, 1)
    fill(g, 3, 3, 0, 5, 5, 8, 2)
    add("borg_conduit_pipe", "Borg Intersecting Conduits", "faction", "TNG", "borg_hull", "borg_alcove_glow", g, desc="3-axis Borg cybernetic power pipe junction.")

    g = empty_grid()
    fill(g, 0, 0, 5, 8, 8, 8, 1)
    fill(g, 0, 0, 2, 2, 8, 5, 1); fill(g, 6, 0, 2, 8, 8, 5, 1)
    fill(g, 0, 5, 3, 8, 8, 5, 1)
    fill(g, 2, 6, 2, 6, 7, 3, 2)
    add("cardassian_rib_arch", "Cardassian Terok Nor Arch", "faction", "DS9", "cardassian_promenade", "sf_lcars_amber", g, desc="Iconic DS9 Promenade ribbed bulkhead arch.")

    g = empty_grid()
    fill(g, 0, 0, 0, 2, 8, 8, 1); fill(g, 6, 0, 0, 8, 8, 8, 1)
    fill(g, 2, 6, 0, 6, 8, 8, 1)
    fill(g, 2, 5, 1, 6, 6, 7, 2)
    add("bajoran_temple_arch", "Bajoran Sanctuary Arch", "faction", "DS9", "bajoran_sandstone", "bajoran_gold_filigree", g, desc="Carved sandstone archway inlaid with Bajoran temple gold.")

    g = empty_grid()
    fill(g, 0, 0, 1, 8, 5, 7, 1)
    fill(g, 0, 5, 0, 8, 6, 8, 2)
    add("ferengi_latinum_vault", "Ferengi Commerce Counter", "faction", "DS9", "ferengi_hull", "ferengi_latinum", g, desc="Ornate gold-pressed latinum trimmed trading bar counter.")

    g = empty_grid()
    fill(g, 1, 0, 1, 7, 3, 7, 1)
    fill(g, 2, 3, 2, 6, 6, 6, 1)
    fill(g, 3, 6, 3, 5, 8, 5, 2)
    add("dominion_polaron_spire", "Dominion Polaron Obelisk", "faction", "DS9", "dominion_hull", "dominion_polaron", g, desc="Tapered violet Dominion architectural spire.")

    g = empty_grid()
    fill(g, 0, 0, 2, 2, 6, 6, 1); fill(g, 6, 0, 2, 8, 6, 6, 1)
    fill(g, 1, 5, 2, 7, 7, 6, 1); fill(g, 2, 7, 2, 6, 8, 6, 2)
    add("andorian_ice_arch", "Andorian Glacial Ice Arch", "faction", "TOS", "andorian_ice_brick", "andoria_glacier", g, desc="Faceted translucent ice archway from Andoria's cavern cities.")

    return pats


def main():
    patterns = make_patterns()
    OUT_JSON.write_text(json.dumps({"version": 1, "grid_size": 8, "patterns": patterns}, indent=2), encoding="utf-8")
    print(f"Wrote {len(patterns)} carved 8x8x8 micro-voxel patterns to {OUT_JSON.name}")


if __name__ == "__main__":
    main()
