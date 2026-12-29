"""Seamless 256x256 Procedural PBR Texture & Godot Material (.tres) Baker.
Generates tileable _albedo.png, _normal.png, _roughness.png, and optional _emission.png
for every block in data/blocks.json, plus ready-to-load Godot StandardMaterial3D .tres files.
"""
import hashlib
import json
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
BLOCKS_JSON = ROOT / "data" / "blocks.json"
TEX_DIR = ROOT / "assets" / "textures" / "blocks"
MAT_DIR = ROOT / "assets" / "materials" / "blocks"
TEX_DIR.mkdir(parents=True, exist_ok=True)
MAT_DIR.mkdir(parents=True, exist_ok=True)

SIZE = 256


def hex_to_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)], dtype=np.float32) / 255.0


def tileable_value_noise(size: int, grid: int, rng: np.random.Generator) -> np.ndarray:
    """Smooth periodic 2D value noise that tiles seamlessly on [0, size)."""
    base = rng.random((grid, grid), dtype=np.float32)
    coords = np.linspace(0.0, grid, size, endpoint=False, dtype=np.float32)
    x0 = np.floor(coords).astype(np.int32) % grid
    x1 = (x0 + 1) % grid
    fx = coords - np.floor(coords)
    u = fx * fx * (3.0 - 2.0 * fx)

    c00 = base[x0[:, None], x0[None, :]]
    c10 = base[x0[:, None], x1[None, :]]
    c01 = base[x1[:, None], x0[None, :]]
    c11 = base[x1[:, None], x1[None, :]]

    nx0 = c00 * (1.0 - u[None, :]) + c10 * u[None, :]
    nx1 = c01 * (1.0 - u[None, :]) + c11 * u[None, :]
    return nx0 * (1.0 - u[:, None]) + nx1 * u[:, None]


def tileable_fbm(size: int, octaves: tuple, rng: np.random.Generator) -> np.ndarray:
    acc = np.zeros((size, size), dtype=np.float32)
    weight = 1.0
    total_w = 0.0
    for g in octaves:
        acc += tileable_value_noise(size, g, rng) * weight
        total_w += weight
        weight *= 0.5
    return acc / max(total_w, 1e-6)


def tileable_voronoi(size: int, points: int, rng: np.random.Generator):
    """Seamless periodic Voronoi F1 distance & F2-F1 edge distance."""
    pts = rng.random((points, 2), dtype=np.float32)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    d1 = np.full((size, size), 10.0, dtype=np.float32)
    d2 = np.full((size, size), 10.0, dtype=np.float32)
    cid = np.zeros((size, size), dtype=np.int32)

    for idx, (px, py) in enumerate(pts):
        dx = np.abs(xx - px)
        dx = np.minimum(dx, 1.0 - dx)
        dy = np.abs(yy - py)
        dy = np.minimum(dy, 1.0 - dy)
        dist = np.sqrt(dx * dx + dy * dy)
        m1 = dist < d1
        d2 = np.where(m1, d1, np.minimum(d2, dist))
        d1 = np.where(m1, dist, d1)
        cid = np.where(m1, idx, cid)

    edge = np.clip((d2 - d1) * np.sqrt(points) * 2.2, 0.0, 1.0)
    f1 = np.clip(d1 * np.sqrt(points) * 1.4, 0.0, 1.0)
    return f1, edge, cid


def height_to_normal(height: np.ndarray, strength: float = 2.6) -> np.ndarray:
    """Computes a seamless tangent-space normal map from a tileable heightfield."""
    h_l = np.roll(height, 1, axis=1)
    h_r = np.roll(height, -1, axis=1)
    h_u = np.roll(height, 1, axis=0)
    h_d = np.roll(height, -1, axis=0)

    dx = (h_r - h_l) * strength
    dy = (h_d - h_u) * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    n = np.stack([nx * inv_len * 0.5 + 0.5, ny * inv_len * 0.5 + 0.5, nz * inv_len * 0.5 + 0.5], axis=-1)
    return np.clip(n, 0.0, 1.0)


def synthesize_block(blk: dict):
    seed_int = int(hashlib.sha256(blk["id"].encode("utf-8")).hexdigest()[:7], 16)
    rng = np.random.default_rng(seed_int)

    c1 = hex_to_rgb(blk["primary_hex"])
    c2 = hex_to_rgb(blk["secondary_hex"])
    c3 = hex_to_rgb(blk["accent_hex"])
    em_c = hex_to_rgb(blk["emission_hex"])
    em_energy = float(blk.get("emission_energy", 0.0))
    base_rough = float(blk.get("roughness", 0.7))
    style = blk["pattern_style"]

    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = xx.astype(np.float32) / SIZE
    v = yy.astype(np.float32) / SIZE

    fbm_fine = tileable_fbm(SIZE, (8, 16, 32, 64), rng)
    fbm_coarse = tileable_fbm(SIZE, (4, 8, 16), rng)

    albedo = np.broadcast_to(c1, (SIZE, SIZE, 3)).copy()
    height = 0.5 + (fbm_fine - 0.5) * 0.12
    rough = np.full((SIZE, SIZE), base_rough, dtype=np.float32)
    em_mask = np.zeros((SIZE, SIZE), dtype=np.float32)
    em_tint = np.broadcast_to(em_c, (SIZE, SIZE, 3)).copy()
    normal_strength = 2.6

    if style == "panel_aztec":
        # Iconic Starfleet interlocking Aztec hull plates
        gx = (xx // 64)
        gy = (yy // 32)
        shift = (gy % 2) * 32
        sx = (xx + shift) % SIZE
        tile_id = (sx // 64) + gy * 7
        plate_tone = ((tile_id * 37 + seed_int) % 11) / 10.0
        seam = ((sx % 64) < 2) | ((yy % 32) < 2)
        sub_seam = (((sx + 16) % 64) < 1) & ((yy % 32) > 6) & ((yy % 32) < 26)
        albedo = c1 * (0.88 + 0.16 * plate_tone[:, :, None]) * 0.75 + c2 * 0.25
        albedo += (fbm_fine[:, :, None] - 0.5) * 0.05
        albedo[seam] = c3 * 0.55
        albedo[sub_seam] = c2 * 0.85
        height = 0.65 + plate_tone * 0.08 + (fbm_fine - 0.5) * 0.04
        height[seam] = 0.15
        height[sub_seam] = 0.45
        rough = np.clip(base_rough + (plate_tone - 0.5) * 0.14 + (seam * 0.25), 0.08, 0.95)
        normal_strength = 3.2

    elif style == "corridor_rib":
        rib = np.sin(v * np.pi * 16.0) * 0.5 + 0.5
        vert_seam = (xx % 128) < 3
        accent_band = (yy >= 116) & (yy <= 138)
        albedo = c1 * (0.85 + 0.15 * rib[:, :, None]) * 0.7 + c2 * 0.3
        albedo[accent_band] = c3
        albedo[vert_seam] = c2 * 0.5
        height = 0.45 + rib * 0.35
        height[accent_band] = 0.82
        height[vert_seam] = 0.12
        rough = np.clip(base_rough - rib * 0.10 + vert_seam * 0.2, 0.1, 0.95)
        if em_energy > 0:
            em_mask[accent_band & ((yy >= 122) & (yy <= 132))] = 1.0
        normal_strength = 3.4

    elif style == "smooth_panel":
        seam = ((xx % 128) < 2) | ((yy % 128) < 2)
        bevel = ((xx % 128) < 6) | ((xx % 128) > 122) | ((yy % 128) < 6) | ((yy % 128) > 122)
        albedo = c1 * 0.85 + c2 * (0.15 * fbm_coarse[:, :, None])
        albedo[bevel] *= 0.96
        albedo[seam] = c3 * 0.6
        height = 0.70 + (fbm_fine - 0.5) * 0.04
        height[bevel] = 0.58
        height[seam] = 0.15
        rough = np.clip(base_rough + (fbm_fine - 0.5) * 0.12, 0.1, 0.95)

    elif style == "panel_rivet":
        seam = ((xx % 64) < 3) | ((yy % 64) < 3)
        rx = xx % 64
        ry = yy % 64
        rivet = (
            ((rx - 9) ** 2 + (ry - 9) ** 2 < 10)
            | ((rx - 55) ** 2 + (ry - 9) ** 2 < 10)
            | ((rx - 9) ** 2 + (ry - 55) ** 2 < 10)
            | ((rx - 55) ** 2 + (ry - 55) ** 2 < 10)
        )
        albedo = c1 * (0.82 + 0.22 * fbm_coarse[:, :, None]) + (c2 - c1) * (fbm_fine[:, :, None] * 0.35)
        albedo[seam] = c3 * 0.45
        albedo[rivet] = c3 * 1.1
        height = 0.60 + (fbm_fine - 0.5) * 0.12
        height[seam] = 0.12
        height[rivet] = 0.92
        rough = np.clip(base_rough + (fbm_coarse - 0.5) * 0.22 - rivet * 0.18, 0.12, 0.95)
        if em_energy > 0:
            em_mask[(rx > 26) & (rx < 38) & (ry > 28) & (ry < 36)] = 0.9
        normal_strength = 3.8

    elif style == "panel_ribbed":
        diag = np.sin((u * 8.0 + v * 8.0) * np.pi) * 0.5 + 0.5
        strut = (yy % 64) < 8
        albedo = c1 * (0.75 + 0.25 * diag[:, :, None])
        albedo[strut] = c2
        height = 0.4 + diag * 0.35
        height[strut] = 0.85
        rough = np.clip(base_rough + (1.0 - diag) * 0.16, 0.15, 0.95)
        if em_energy > 0:
            em_mask[(yy % 64) == 4] = 1.0
        normal_strength = 3.5

    elif style == "metal_grate":
        gx = (xx % 32)
        gy = (yy % 32)
        bar = (gx < 5) | (gy < 5) | (np.abs(gx - gy) < 3) | (np.abs(gx + gy - 32) < 3)
        albedo = np.where(bar[:, :, None], c1 * (0.9 + 0.2 * fbm_fine[:, :, None]), c2 * 0.45)
        height = np.where(bar, 0.88, 0.12).astype(np.float32)
        rough = np.where(bar, base_rough * 0.8, 0.88).astype(np.float32)
        normal_strength = 4.5

    elif style == "lcars_ui":
        # Authentic LCARS dark glass with rounded luminous elbow + pill readouts
        albedo[:] = c1
        height[:] = 0.55
        rough[:] = 0.16
        # Left elbow spine & top bar
        elbow = ((xx >= 14) & (xx <= 54) & (yy >= 16) & (yy <= 240)) | ((yy >= 16) & (yy <= 46) & (xx >= 14) & (xx <= 240))
        # Stacked pill buttons on left
        p1 = (xx >= 14) & (xx <= 54) & (yy >= 60) & (yy <= 104)
        p2 = (xx >= 14) & (xx <= 54) & (yy >= 114) & (yy <= 164)
        p3 = (xx >= 14) & (xx <= 54) & (yy >= 174) & (yy <= 236)
        # Right data bars
        bars = ((xx >= 70) & (xx <= 232)) & (
            ((yy >= 68) & (yy <= 86))
            | ((yy >= 98) & (yy <= 116) & (xx <= 198))
            | ((yy >= 128) & (yy <= 146) & (xx <= 222))
            | ((yy >= 158) & (yy <= 176) & (xx <= 174))
            | ((yy >= 188) & (yy <= 220) & ((xx % 40) < 28))
        )
        albedo[elbow] = c2
        albedo[p1] = c3
        albedo[p2] = c2
        albedo[p3] = c3 * 0.85 + c2 * 0.15
        albedo[bars] = c2 * 0.65 + c3 * 0.35
        em_mask[elbow | p1 | p2 | p3 | bars] = 1.0
        em_tint = albedo.copy()
        height[elbow | p1 | p2 | p3 | bars] = 0.62
        normal_strength = 1.8

    elif style == "tos_console":
        albedo[:] = c1 * (0.9 + 0.15 * fbm_fine[:, :, None])
        height[:] = 0.5
        frame = ((xx % 64) < 3) | ((yy % 64) < 3)
        albedo[frame] = c2
        height[frame] = 0.3
        # Classic glowing TOS backlit jellybean buttons
        colors = [c3, np.array([0.96, 0.62, 0.04], np.float32), np.array([0.22, 0.74, 0.97], np.float32), np.array([0.92, 0.94, 0.96], np.float32)]
        for row in range(4):
            for col in range(4):
                bx0, by0 = col * 64 + 14, row * 64 + 16
                bx1, by1 = bx0 + 36, by0 + 32
                m = (xx >= bx0) & (xx < bx1) & (yy >= by0) & (yy < by1)
                pick = colors[(row * 5 + col * 3 + seed_int) % len(colors)]
                albedo[m] = pick
                em_tint[m] = pick
                em_mask[m] = 1.0 if ((row + col) % 2 == 0) else 0.45
                height[m] = 0.82
        rough = np.where(em_mask > 0.1, 0.18, base_rough).astype(np.float32)

    elif style == "holodeck_grid":
        albedo[:] = c1 * (0.92 + 0.1 * fbm_fine[:, :, None])
        grid = (xx < 4) | (xx >= SIZE - 4) | (yy < 4) | (yy >= SIZE - 4) | (np.abs(xx - 128) < 2) | (np.abs(yy - 128) < 2)
        sub = ((xx % 64) < 1) | ((yy % 64) < 1)
        albedo[sub] = c2 * 1.4
        albedo[grid] = c3
        em_mask[grid] = 1.0
        em_tint[grid] = c3
        height = np.where(grid, 0.72, 0.48).astype(np.float32)
        rough = np.where(grid, 0.15, 0.38).astype(np.float32)

    elif style == "energy_core":
        pulse = np.sin(v * np.pi * 6.0) * 0.5 + 0.5
        rib = (yy % 42) < 7
        albedo = c1 * (1.0 - pulse[:, :, None]) + c2 * pulse[:, :, None]
        albedo += c3 * (pulse[:, :, None] ** 3) * 0.6
        albedo[rib] = c1 * 0.45
        em_mask = np.where(rib, 0.1, 0.45 + 0.55 * pulse).astype(np.float32)
        em_tint = albedo.copy()
        height = np.where(rib, 0.88, 0.35 + pulse * 0.25).astype(np.float32)
        rough = np.where(rib, 0.42, 0.12).astype(np.float32)

    elif style == "deflector_dish":
        r = np.sqrt((u - 0.5) ** 2 + (v - 0.5) ** 2) * 2.0
        rings = np.sin(r * np.pi * 10.0) * 0.5 + 0.5
        spokes = np.sin(np.arctan2(v - 0.5, u - 0.5) * 16.0) * 0.5 + 0.5
        core = np.clip(1.0 - r * 1.4, 0.0, 1.0)
        albedo = c1 * 0.5 + c2 * (rings[:, :, None] * 0.5 + core[:, :, None] * 0.5)
        albedo += c3 * (spokes[:, :, None] * (1.0 - core[:, :, None]) * 0.25)
        em_mask = np.clip(core * 1.2 + rings * 0.45, 0.0, 1.0)
        em_tint = albedo.copy()
        height = 0.4 + rings * 0.35 + spokes * 0.15
        normal_strength = 3.5

    elif style == "energy_vent":
        slats = (yy % 24) < 10
        albedo = np.where(slats[:, :, None], c1 * 0.8, c2 * 0.7 + c3 * 0.3)
        em_mask = np.where(slats, 0.0, 1.0).astype(np.float32)
        em_tint = np.broadcast_to(c2 * 0.6 + c3 * 0.4, (SIZE, SIZE, 3)).copy()
        height = np.where(slats, 0.85, 0.20).astype(np.float32)
        rough = np.where(slats, 0.45, 0.15).astype(np.float32)

    elif style == "transporter_pad":
        r = np.sqrt((u - 0.5) ** 2 + (v - 0.5) ** 2) * 2.0
        ring = (np.abs(r - 0.75) < 0.06) | (np.abs(r - 0.45) < 0.05) | (r < 0.18)
        albedo = c1 * 0.75 + c2 * (0.25 * fbm_fine[:, :, None])
        albedo[ring] = c3
        em_mask[ring] = 1.0
        em_tint[ring] = c3
        height = np.where(ring, 0.78, 0.50).astype(np.float32)
        rough = np.where(ring, 0.14, base_rough).astype(np.float32)

    elif style == "circuit_grid":
        trace = (((xx % 32) < 2) & ((yy // 32) % 2 == 0)) | (((yy % 32) < 2) & ((xx // 32) % 2 == 1))
        node = (((xx % 32) - 16) ** 2 + ((yy % 32) - 16) ** 2) < 20
        albedo = c1 * (0.85 + 0.15 * fbm_fine[:, :, None])
        albedo[trace] = c2
        albedo[node] = c3
        em_mask[trace] = 0.55
        em_mask[node] = 1.0
        em_tint = np.where(node[:, :, None], c3, c2)
        height = 0.45 + trace * 0.25 + node * 0.35
        rough = np.where(node | trace, 0.20, base_rough).astype(np.float32)

    elif style == "glass_frame":
        frame = (xx < 14) | (xx >= SIZE - 14) | (yy < 14) | (yy >= SIZE - 14)
        sheen = np.clip(1.0 - np.abs((u + v) - 1.0) * 3.5, 0.0, 1.0)
        albedo = c1 * 0.7 + c2 * (0.3 * sheen[:, :, None])
        albedo[frame] = c3
        height = np.where(frame, 0.85, 0.35).astype(np.float32)
        rough = np.where(frame, 0.45, 0.06).astype(np.float32)
        em_mask = np.where(frame, 0.0, 0.25 * sheen).astype(np.float32)

    elif style == "light_panel":
        frame = (xx < 18) | (xx >= SIZE - 18) | (yy < 18) | (yy >= SIZE - 18)
        albedo = np.where(frame[:, :, None], c2 * 0.65, c1)
        em_mask = np.where(frame, 0.0, 1.0).astype(np.float32)
        em_tint[:] = c3
        height = np.where(frame, 0.85, 0.45).astype(np.float32)

    elif style == "borg_lattice":
        pipe_h = (yy % 32) < 6
        pipe_v = (xx % 48) < 5
        greeble = (fbm_coarse > 0.58)
        glow_node = ((xx % 64) > 26) & ((xx % 64) < 36) & ((yy % 64) > 26) & ((yy % 64) < 36)
        albedo = c1 * (0.7 + 0.4 * fbm_fine[:, :, None])
        albedo[pipe_h | pipe_v] = c2 * 1.35
        albedo[greeble] *= 0.75
        albedo[glow_node] = c3
        em_mask[glow_node] = 1.0
        em_mask[pipe_h & ((yy % 32) == 3) & (fbm_coarse > 0.62)] = 0.65
        em_tint[:] = c3
        height = 0.30 + greeble * 0.25 + (pipe_h | pipe_v) * 0.35
        rough = np.clip(base_rough + (1.0 - height) * 0.25, 0.18, 0.92)
        normal_strength = 4.6

    elif style == "carved_stone":
        row = yy // 64
        sx = (xx + (row % 2) * 64) % SIZE
        mortar = ((sx % 128) < 4) | ((yy % 64) < 4)
        tone = (((sx // 128) * 19 + row * 7 + seed_int) % 9) / 8.0
        albedo = c1 * (0.82 + 0.22 * tone[:, :, None]) * 0.75 + c2 * (0.25 * fbm_fine[:, :, None])
        albedo[mortar] = c2 * 0.55
        height = 0.65 + (fbm_fine - 0.5) * 0.22
        height[mortar] = 0.12
        rough = np.clip(base_rough + (fbm_coarse - 0.5) * 0.16, 0.3, 0.96)
        normal_strength = 4.0

    elif style == "metal_trim":
        brush = tileable_value_noise(SIZE, 32, rng) * 0.2 + np.sin(v * np.pi * 6.0) * 0.08
        border = (xx < 12) | (xx >= SIZE - 12) | (yy < 12) | (yy >= SIZE - 12)
        albedo = c1 * (0.85 + brush[:, :, None]) + c3 * (border[:, :, None] * 0.25)
        height = 0.55 + border * 0.30 + brush * 0.15
        rough = np.clip(base_rough + (fbm_fine - 0.5) * 0.14, 0.1, 0.8)
        if em_energy > 0:
            em_mask[border] = 0.5

    elif style in ("ice_crystal", "crystal_facet"):
        f1, edge, cid = tileable_voronoi(SIZE, 22, rng)
        facet_tone = ((cid * 29 + seed_int) % 13) / 12.0
        albedo = c1 * (0.65 + 0.35 * facet_tone[:, :, None]) + c2 * (0.35 * f1[:, :, None])
        albedo += c3 * ((1.0 - edge)[:, :, None] * 0.45)
        height = 0.4 + f1 * 0.45 + (1.0 - edge) * 0.15
        rough = np.clip(base_rough + (1.0 - edge) * 0.15, 0.06, 0.6)
        if em_energy > 0:
            em_mask = np.clip((1.0 - edge) * 0.9 + facet_tone * 0.3, 0.0, 1.0)
            em_tint = c3 * (1.0 - edge)[:, :, None] + c2 * edge[:, :, None]
        normal_strength = 4.2

    elif style == "organic_vein":
        f1, edge, _ = tileable_voronoi(SIZE, 18, rng)
        vein = np.clip(1.0 - edge * 2.2, 0.0, 1.0)
        albedo = c1 * (0.75 + 0.25 * fbm_coarse[:, :, None]) + c2 * (0.25 * f1[:, :, None])
        albedo = albedo * (1.0 - vein[:, :, None]) + c3 * vein[:, :, None]
        height = 0.45 + f1 * 0.25 + vein * 0.35
        rough = np.clip(base_rough - vein * 0.25, 0.15, 0.92)
        if em_energy > 0:
            em_mask = vein
            em_tint[:] = c3
        normal_strength = 3.8

    elif style == "wood_grain":
        warp = fbm_coarse * 0.25
        rings = np.sin((u * 14.0 + warp * 8.0) * np.pi) * 0.5 + 0.5
        plank = (xx % 64) < 2
        albedo = c1 * rings[:, :, None] + c2 * (1.0 - rings[:, :, None])
        albedo += (fbm_fine[:, :, None] - 0.5) * 0.08
        albedo[plank] = c2 * 0.55
        height = 0.5 + rings * 0.22 - plank * 0.35
        rough = np.clip(base_rough + (1.0 - rings) * 0.14, 0.25, 0.95)
        normal_strength = 3.0

    elif style == "fabric_weave":
        weave = ((xx // 4 + yy // 4) % 2).astype(np.float32)
        albedo = c1 * (0.90 + 0.10 * weave[:, :, None]) + (c2 - c1) * (fbm_fine[:, :, None] * 0.35)
        height = 0.5 + weave * 0.16 + (fbm_fine - 0.5) * 0.08
        rough[:] = np.clip(base_rough, 0.75, 0.98)
        normal_strength = 2.0

    elif style == "organic_turf":
        blade = tileable_fbm(SIZE, (16, 32, 64), rng)
        albedo = c1 * (0.65 + 0.35 * blade[:, :, None]) + c2 * (0.35 * (1.0 - fbm_coarse[:, :, None]))
        albedo += c3 * (np.clip(blade - 0.68, 0.0, 1.0)[:, :, None] * 1.4)
        height = blade * 0.6 + fbm_coarse * 0.4
        rough = np.clip(base_rough + (fbm_fine - 0.5) * 0.15, 0.55, 0.98)
        if em_energy > 0:
            em_mask = np.clip((blade - 0.72) * 3.5, 0.0, 1.0)
        normal_strength = 3.5

    elif style == "granular_soil":
        pebble = tileable_fbm(SIZE, (16, 32, 64), rng)
        albedo = c1 * (0.65 + 0.35 * fbm_coarse[:, :, None]) + c2 * (0.35 * (1.0 - pebble[:, :, None]))
        albedo[pebble > 0.76] = c3
        height = pebble * 0.55 + fbm_coarse * 0.45
        rough = np.clip(base_rough + (fbm_fine - 0.5) * 0.16, 0.45, 0.98)
        normal_strength = 4.0

    elif style == "rock_strata":
        strata = np.sin((v * 10.0 + fbm_coarse * 2.2) * np.pi) * 0.5 + 0.5
        f1, edge, _ = tileable_voronoi(SIZE, 14, rng)
        crack = np.clip(1.0 - edge * 3.0, 0.0, 1.0)
        albedo = c1 * strata[:, :, None] + c2 * (1.0 - strata[:, :, None])
        albedo = albedo * (1.0 - crack[:, :, None] * 0.45) + c3 * (fbm_fine[:, :, None] * 0.18)
        height = 0.55 + strata * 0.25 + (fbm_fine - 0.5) * 0.15 - crack * 0.4
        rough = np.clip(base_rough + crack * 0.15, 0.4, 0.98)
        normal_strength = 4.5

    elif style == "sand_dunes":
        ripple = np.sin((v * 18.0 + fbm_coarse * 1.8) * np.pi) * 0.5 + 0.5
        albedo = c1 * (0.75 + 0.25 * ripple[:, :, None]) + c2 * (0.25 * (1.0 - ripple[:, :, None]))
        albedo += (fbm_fine[:, :, None] - 0.5) * 0.08
        height = ripple * 0.65 + fbm_fine * 0.25
        rough = np.clip(base_rough + (fbm_fine - 0.5) * 0.10, 0.55, 0.96)
        normal_strength = 3.0

    elif style == "water_ripple":
        w1 = np.sin((u * 10.0 + v * 6.0 + fbm_coarse * 2.5) * np.pi) * 0.5 + 0.5
        w2 = np.cos((u * 8.0 - v * 12.0 + fbm_fine * 1.5) * np.pi) * 0.5 + 0.5
        caustic = np.clip((w1 * w2 - 0.45) * 2.8, 0.0, 1.0)
        albedo = c1 * 0.7 + c2 * 0.3 + c3 * (caustic[:, :, None] * 0.55)
        height = (w1 + w2) * 0.5
        rough = np.clip(base_rough + (1.0 - caustic) * 0.08, 0.04, 0.30)
        if em_energy > 0:
            em_mask = np.clip(0.35 + caustic * 0.65, 0.0, 1.0)
            em_tint = c1 * 0.4 + c3 * 0.6
        normal_strength = 2.2

    elif style == "foliage":
        f1, edge, cid = tileable_voronoi(SIZE, 48, rng)
        leaf = ((cid * 17 + seed_int) % 7) / 6.0
        albedo = c1 * (0.55 + 0.45 * leaf[:, :, None]) + c2 * (0.35 * f1[:, :, None])
        albedo += c3 * (np.clip(leaf - 0.75, 0.0, 1.0)[:, :, None] * 1.2)
        height = 0.35 + (1.0 - f1) * 0.65
        rough = np.clip(base_rough + (fbm_fine - 0.5) * 0.15, 0.55, 0.95)
        if em_energy > 0:
            em_mask = np.clip((leaf - 0.7) * 3.0, 0.0, 1.0)
        normal_strength = 4.0

    elif style == "magma_crust":
        f1, edge, _ = tileable_voronoi(SIZE, 16, rng)
        crack = np.clip(1.0 - edge * 2.4, 0.0, 1.0)
        albedo = c1 * (0.75 + 0.25 * fbm_fine[:, :, None])
        albedo = albedo * (1.0 - crack[:, :, None]) + (c2 * 0.65 + c3 * 0.35) * crack[:, :, None]
        height = 0.75 - crack * 0.6 + (fbm_fine - 0.5) * 0.12
        rough = np.clip(0.85 - crack * 0.65, 0.15, 0.95)
        em_mask = crack
        em_tint = c2 * (1.0 - crack[:, :, None] * 0.4) + c3 * (crack[:, :, None] * 0.6)
        normal_strength = 4.4

    elif style in ("ore_crystal", "ore_vein"):
        f1, edge, cid = tileable_voronoi(SIZE, 20, rng)
        is_ore = (fbm_coarse > 0.56) & (f1 < 0.48) if style == "ore_crystal" else (np.abs(fbm_coarse - 0.5) < 0.065)
        albedo = c1 * (0.75 + 0.3 * fbm_fine[:, :, None])
        albedo[is_ore] = c2 * 0.7 + c3 * 0.3
        height = 0.45 + (fbm_fine - 0.5) * 0.25
        height[is_ore] = 0.88 if style == "ore_crystal" else 0.72
        rough = np.where(is_ore, base_rough, 0.84).astype(np.float32)
        if em_energy > 0:
            em_mask = is_ore.astype(np.float32)
            em_tint = np.where(is_ore[:, :, None], c2 * 0.55 + c3 * 0.45, 0.0)
        normal_strength = 4.2

    albedo = np.clip(albedo, 0.0, 1.0)
    normal = height_to_normal(height, normal_strength)
    rough = np.clip(rough, 0.04, 0.98)
    emission = np.clip(em_tint * em_mask[:, :, None], 0.0, 1.0)

    return albedo, normal, rough, emission, em_energy


def save_png(arr: np.ndarray, path: Path, mode: str = "RGB") -> None:
    u8 = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(u8, mode=mode).save(path, optimize=True)


def write_godot_material(blk: dict, has_emission: bool) -> None:
    bid = blk["id"]
    lines = ['[gd_resource type="StandardMaterial3D" load_steps=' + ("5" if has_emission else "4") + ' format=3]', ""]
    lines.append(f'[ext_resource type="Texture2D" path="res://assets/textures/blocks/{bid}_albedo.png" id="1"]')
    lines.append(f'[ext_resource type="Texture2D" path="res://assets/textures/blocks/{bid}_normal.png" id="2"]')
    lines.append(f'[ext_resource type="Texture2D" path="res://assets/textures/blocks/{bid}_roughness.png" id="3"]')
    if has_emission:
        lines.append(f'[ext_resource type="Texture2D" path="res://assets/textures/blocks/{bid}_emission.png" id="4"]')
    lines.append("")
    lines.append("[resource]")
    lines.append('albedo_texture = ExtResource("1")')
    lines.append(f'metallic = {float(blk.get("metallic", 0.0)):.3f}')
    lines.append("roughness = 1.0")
    lines.append('roughness_texture = ExtResource("3")')
    lines.append("normal_enabled = true")
    lines.append("normal_scale = 1.0")
    lines.append('normal_texture = ExtResource("2")')
    if has_emission:
        lines.append("emission_enabled = true")
        lines.append("emission = Color(1, 1, 1, 1)")
        lines.append(f'emission_energy_multiplier = {float(blk.get("emission_energy", 1.0)):.2f}')
        lines.append("emission_operator = 1")
        lines.append('emission_texture = ExtResource("4")')
    if blk["id"] == "sf_transparent_al":
        lines.append("transparency = 1")
        lines.append("albedo_color = Color(0.85, 0.95, 1, 0.45)")
    lines.append("texture_filter = 3")
    (MAT_DIR / f"{bid}.tres").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    data = json.loads(BLOCKS_JSON.read_text(encoding="utf-8"))
    blocks = data["blocks"]
    tex_count = 0
    for blk in blocks:
        bid = blk["id"]
        albedo, normal, rough, emission, em_energy = synthesize_block(blk)
        save_png(albedo, TEX_DIR / f"{bid}_albedo.png", "RGB")
        save_png(normal, TEX_DIR / f"{bid}_normal.png", "RGB")
        save_png(rough, TEX_DIR / f"{bid}_roughness.png", "L")
        tex_count += 3
        has_em = em_energy > 0.0 and float(emission.max()) > 0.02
        if has_em:
            save_png(emission, TEX_DIR / f"{bid}_emission.png", "RGB")
            tex_count += 1
        write_godot_material(blk, has_em)

    print(f"BAKED {len(blocks)} Godot PBR materials (.tres) and {tex_count} seamless 256x256 PNG maps.")


if __name__ == "__main__":
    main()
