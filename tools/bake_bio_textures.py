"""Bakes seamless 256x256 PBR texture sets (albedo, normal, roughness, optional emission)
for Character Skins, Uniform Fabrics/Armor, and Creature Hides/Fur/Scales/Feathers/Shells.
Textures are authored in neutral-bright grayscale/detail albedo so Godot's StandardMaterial3D
albedo_color can tint them cleanly to ANY custom color picked in the Character Creator or Creature catalog!
"""
import hashlib
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
TEX_DIR = ROOT / "assets" / "textures" / "bio"
TEX_DIR.mkdir(parents=True, exist_ok=True)
SIZE = 256


def tileable_noise(size: int, grid: int, rng: np.random.Generator) -> np.ndarray:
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
    return (c00 * (1.0 - u[None, :]) + c10 * u[None, :]) * (1.0 - u[:, None]) + (c01 * (1.0 - u[None, :]) + c11 * u[None, :]) * u[:, None]


def fbm(size: int, octaves: tuple, rng: np.random.Generator) -> np.ndarray:
    acc = np.zeros((size, size), dtype=np.float32)
    w = 1.0
    tw = 0.0
    for g in octaves:
        acc += tileable_noise(size, g, rng) * w
        tw += w
        w *= 0.5
    return acc / tw


def voronoi(size: int, points: int, rng: np.random.Generator):
    pts = rng.random((points, 2), dtype=np.float32)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    d1 = np.full((size, size), 10.0, dtype=np.float32)
    d2 = np.full((size, size), 10.0, dtype=np.float32)
    cid = np.zeros((size, size), dtype=np.int32)
    for idx, (px, py) in enumerate(pts):
        dx = np.abs(xx - px); dx = np.minimum(dx, 1.0 - dx)
        dy = np.abs(yy - py); dy = np.minimum(dy, 1.0 - dy)
        dist = np.sqrt(dx * dx + dy * dy)
        m1 = dist < d1
        d2 = np.where(m1, d1, np.minimum(d2, dist))
        d1 = np.where(m1, dist, d1)
        cid = np.where(m1, idx, cid)
    edge = np.clip((d2 - d1) * np.sqrt(points) * 2.2, 0.0, 1.0)
    f1 = np.clip(d1 * np.sqrt(points) * 1.4, 0.0, 1.0)
    return f1, edge, cid


def height_to_normal(height: np.ndarray, strength: float = 3.0) -> np.ndarray:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    nx, ny, nz = -dx, -dy, np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    return np.clip(np.stack([nx * inv * 0.5 + 0.5, ny * inv * 0.5 + 0.5, nz * inv * 0.5 + 0.5], axis=-1), 0.0, 1.0)


def save_png(arr: np.ndarray, path: Path, mode: str = "RGB") -> None:
    u8 = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(u8, mode=mode).save(path, optimize=True)


BIO_STYLES = [
    # Character Skin Patterns (tintable by skin_color!)
    "skin_smooth",
    "skin_trill_spots",
    "skin_scales",
    "skin_cybernetic",
    "skin_mineral_crust",
    "skin_bio_veins",
    "skin_liquid_gold",
    "skin_crystalline",
    "skin_fur_stripes",
    "skin_patched",
    "skin_holo_scanlines",
    "skin_neck_ridges",
    # Uniform Fabrics & Armor (tintable by uniform_primary / secondary!)
    "uni_starfleet_cloth",
    "uni_klingon_chainmail",
    "uni_romulan_quilted",
    "uni_cardassian_ribbed",
    "uni_borg_exoplating",
    "uni_ferengi_brocade",
    "uni_vulcan_weave",
    "uni_hirogen_carapace",
    # Creature Surfaces (tintable by primary_hex!)
    "cre_fur_shaggy",
    "cre_fur_tabby",
    "cre_fur_bristle",
    "cre_scales_reptile",
    "cre_carapace_shell",
    "cre_feathers",
    "cre_whale_mottled",
    "cre_slime_ooze",
    "cre_worm_rings",
    "cre_crystal_fractal",
    "cre_metal_bot",
    "cre_energy_plasma",
]


def bake_style(name: str):
    seed = int(hashlib.sha256(name.encode("utf-8")).hexdigest()[:7], 16)
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    u = xx.astype(np.float32) / SIZE
    v = yy.astype(np.float32) / SIZE
    n_fine = fbm(SIZE, (16, 32, 64), rng)
    n_med = fbm(SIZE, (8, 16, 32), rng)
    n_coarse = fbm(SIZE, (4, 8, 16), rng)

    alb = np.full((SIZE, SIZE), 0.92, dtype=np.float32)
    h = 0.5 + (n_fine - 0.5) * 0.15
    rough = np.full((SIZE, SIZE), 0.72, dtype=np.float32)
    strength = 2.8

    if name == "skin_smooth":
        alb = 0.92 + (n_fine - 0.5) * 0.08
        h = 0.5 + (n_fine - 0.5) * 0.08
        rough = 0.68 + (n_fine - 0.5) * 0.10
        strength = 1.4

    elif name == "skin_trill_spots":
        f1, _, cid = voronoi(SIZE, 42, rng)
        spot = (f1 < 0.34) & ((cid % 3) != 0)
        alb = np.where(spot, 0.42 + n_fine * 0.12, 0.94 + (n_fine - 0.5) * 0.06)
        h = 0.5 + (n_fine - 0.5) * 0.08
        rough = 0.68 + (n_fine - 0.5) * 0.10

    elif name in ("skin_scales", "cre_scales_reptile"):
        # True seamless overlapping arched/shingle reptile scales (32x16 tiles divide 256 cleanly!)
        W = 32.0
        H = 16.0
        cols = int(SIZE // int(W))
        rows = int(SIZE // int(H))
        scale_h = np.zeros((SIZE, SIZE), dtype=np.float32)
        scale_alb = np.full((SIZE, SIZE), 0.78, dtype=np.float32)
        scale_rgh = np.full((SIZE, SIZE), 0.42, dtype=np.float32)

        # Paint overlapping rows from top to bottom so each upper scale's curved lower tip overlaps the row beneath
        # Wait: on real reptiles/armor, upper rows overlap lower rows (shingles pointing downward +Y)
        # Iterate from bottom row up to top row so upper scales overwrite lower ones cleanly!
        # Use periodic wrapping across top/bottom and left/right for seamless 256x256 tiling.
        xf = xx.astype(np.float32)
        yf = yy.astype(np.float32)

        # Evaluate 3 staggered row layers around each pixel's row index (r_cur, r_cur - 1, r_cur - 2)
        # Order: paint lower rows first, then higher rows on top so each upper arch overlaps the two below it!
        base_r = np.floor(yf / H).astype(np.int32)
        for dr in (1, 0, -1):
            r = base_r + dr
            row_mod = np.mod(r, rows)
            x_shift = (row_mod % 2).astype(np.float32) * (W * 0.5)
            # Local coords inside this row's scale cell
            local_x = np.mod(xf - x_shift, W) - (W * 0.5)  # [-W/2, +W/2]
            c = np.mod(np.floor((xf - x_shift) / W).astype(np.int32), cols)
            # Vertical distance from the center of this scale's rounded bottom arch
            cy = (r.astype(np.float32) + 0.35) * H
            local_y = yf - cy  # scale extends roughly from -0.8*H to +1.15*H

            # Pointed-arch / shield reptile scale silhouette (tapered rounded tip pointing down +Y)
            nx = local_x / (W * 0.52)
            ny = local_y / (H * 1.18)
            # Slight narrowing toward the bottom tip for realistic overlapping reptile/dragon scales
            taper = 1.0 + np.clip(ny, 0.0, 1.2) * 0.28
            rad = np.sqrt((nx * taper) ** 2 + np.maximum(ny, 0.0) ** 2)
            inside = (ny >= -0.95) & (rad <= 1.0)

            # Domed 3D scale height + central dorsal keel ridge + crisp dark overlap lip shadow
            dome = np.clip(1.0 - rad * rad, 0.0, 1.0)
            keel = np.clip(1.0 - np.abs(nx) * 2.4, 0.0, 1.0) * 0.14
            lip_rim = np.clip((rad - 0.80) / 0.20, 0.0, 1.0)
            tone = (((c * 29 + row_mod * 47 + seed) % 13) / 12.0 - 0.5) * 0.14

            this_h = np.clip(0.32 + dome * 0.56 + keel - lip_rim * 0.28, 0.05, 1.0)
            this_alb = np.clip(0.84 + tone + dome * 0.16 + keel * 0.3 - lip_rim * 0.36 + (n_fine - 0.5) * 0.07, 0.22, 1.0)
            this_rgh = np.clip(0.34 + lip_rim * 0.42 - dome * 0.10, 0.16, 0.88)

            # Cast subtle ambient occlusion shadow onto the scale underneath right outside this scale's rim
            cast_shadow = (ny > 0.0) & (rad > 1.0) & (rad < 1.18)
            scale_alb = np.where(cast_shadow, scale_alb * 0.72, scale_alb)
            scale_h = np.where(cast_shadow, scale_h * 0.82, scale_h)

            scale_h = np.where(inside, this_h, scale_h)
            scale_alb = np.where(inside, this_alb, scale_alb)
            scale_rgh = np.where(inside, this_rgh, scale_rgh)

        alb = scale_alb
        h = scale_h
        rough = scale_rgh
        strength = 4.6

    elif name in ("skin_cybernetic", "uni_borg_exoplating"):
        grid = ((xx % 32) < 3) | ((yy % 32) < 3)
        pipe = ((xx % 64) > 22) & ((xx % 64) < 30)
        node = (((xx % 64) - 48) ** 2 + ((yy % 64) - 32) ** 2) < 38
        alb = 0.85 - grid * 0.38 - pipe * 0.22 + node * 0.20 + (n_fine - 0.5) * 0.12
        h = 0.50 - grid * 0.35 + pipe * 0.32 + node * 0.38
        rough = np.where(pipe | node, 0.26, 0.58)
        strength = 4.5

    elif name == "skin_mineral_crust":
        f1, edge, cid = voronoi(SIZE, 20, rng)
        crack = np.clip(1.0 - edge * 2.5, 0.0, 1.0)
        alb = 0.68 + ((cid % 5) / 4.0) * 0.28 - crack * 0.45 + (n_fine - 0.5) * 0.15
        h = 0.72 - crack * 0.62 + (n_fine - 0.5) * 0.2
        rough = np.clip(0.88 - crack * 0.35, 0.3, 0.98)
        strength = 4.8

    elif name == "skin_bio_veins":
        f1, edge, _ = voronoi(SIZE, 24, rng)
        vein = np.clip(1.0 - edge * 2.6, 0.0, 1.0)
        alb = 0.78 + n_med * 0.16 + vein * 0.22
        h = 0.42 + f1 * 0.22 + vein * 0.44
        rough = np.clip(0.45 - vein * 0.20, 0.15, 0.8)
        strength = 3.8

    elif name == "skin_liquid_gold":
        swirl = np.sin((u * 6.0 + n_coarse * 3.0) * np.pi) * np.cos((v * 6.0 - n_med * 2.5) * np.pi) * 0.5 + 0.5
        alb = 0.80 + swirl * 0.24
        h = swirl * 0.7 + n_fine * 0.15
        rough = np.clip(0.14 + (1.0 - swirl) * 0.14, 0.06, 0.35)
        strength = 2.6

    elif name in ("skin_crystalline", "cre_crystal_fractal"):
        f1, edge, cid = voronoi(SIZE, 28, rng)
        facet = ((cid * 19 + seed) % 11) / 10.0
        alb = 0.65 + facet * 0.35 + (1.0 - edge) * 0.25
        h = 0.35 + f1 * 0.5 + (1.0 - edge) * 0.15
        rough = np.clip(0.12 + (1.0 - edge) * 0.12, 0.05, 0.35)
        strength = 4.6

    elif name in ("skin_fur_stripes", "cre_fur_tabby"):
        stripe = np.sin((u * 10.0 + n_coarse * 2.2) * np.pi) * 0.5 + 0.5
        strand = tileable_noise(SIZE, 64, rng) * 0.35 + np.sin(v * np.pi * 48.0 + n_fine * 4.0) * 0.15 + 0.5
        alb = np.where(stripe > 0.66, 0.45 + strand * 0.20, 0.84 + strand * 0.18)
        h = strand * 0.75 + n_fine * 0.25
        rough = np.full((SIZE, SIZE), 0.86, dtype=np.float32)
        strength = 3.6

    elif name == "skin_patched":
        f1, edge, cid = voronoi(SIZE, 14, rng)
        seam = edge < 0.12
        alb = 0.75 + ((cid % 4) / 3.0) * 0.24 - seam * 0.35
        h = 0.58 - seam * 0.42 + (n_fine - 0.5) * 0.12
        rough = np.clip(0.76 + seam * 0.18, 0.4, 0.96)
        strength = 3.5

    elif name == "skin_holo_scanlines":
        scan = (np.sin(v * np.pi * 64.0) * 0.5 + 0.5)
        alb = 0.80 + scan * 0.22
        h = 0.45 + scan * 0.25
        rough = np.full((SIZE, SIZE), 0.24, dtype=np.float32)
        strength = 1.8

    elif name == "skin_neck_ridges":
        rib = np.sin(v * np.pi * 16.0) * 0.5 + 0.5
        alb = 0.78 + rib * 0.22
        h = 0.30 + rib * 0.60
        rough = np.clip(0.70 - rib * 0.12, 0.35, 0.9)
        strength = 4.0

    elif name == "uni_starfleet_cloth":
        twill = (((xx + yy) % 6) < 2).astype(np.float32)
        panel = ((xx % 128) < 2) | ((yy % 128) < 2)
        alb = 0.92 + twill * 0.06 - panel * 0.18 + (n_fine - 0.5) * 0.05
        h = 0.50 + twill * 0.12 - panel * 0.30
        rough = np.full((SIZE, SIZE), 0.78, dtype=np.float32)
        strength = 2.0

    elif name == "uni_klingon_chainmail":
        gx = (xx % 16) - 8
        gy = (yy % 16) - 8
        r = np.sqrt(gx * gx + gy * gy)
        ring = (r > 3.5) & (r < 7.2)
        alb = np.where(ring, 0.95, 0.42) + (n_fine - 0.5) * 0.10
        h = np.where(ring, 0.82, 0.18).astype(np.float32)
        rough = np.where(ring, 0.34, 0.78).astype(np.float32)
        strength = 4.4

    elif name == "uni_romulan_quilted":
        d = (np.abs((xx % 32) - 16) + np.abs((yy % 32) - 16)) / 32.0
        stitch = (d < 0.08) | (d > 0.92)
        alb = 0.84 + (1.0 - d) * 0.16 - stitch * 0.28
        h = np.clip(1.0 - d * 1.1, 0.0, 1.0)
        rough = np.clip(0.62 + stitch * 0.25, 0.3, 0.95)
        strength = 3.6

    elif name == "uni_cardassian_ribbed":
        rib = np.sin((v * 12.0 + np.abs(u - 0.5) * 4.0) * np.pi) * 0.5 + 0.5
        alb = 0.72 + rib * 0.28
        h = 0.25 + rib * 0.70
        rough = np.clip(0.45 + (1.0 - rib) * 0.25, 0.2, 0.85)
        strength = 4.2

    elif name == "uni_ferengi_brocade":
        motif = np.sin(u * np.pi * 12.0) * np.sin(v * np.pi * 12.0) * 0.5 + 0.5
        alb = 0.72 + motif * 0.30 + (n_med - 0.5) * 0.12
        h = 0.4 + motif * 0.45
        rough = np.clip(0.55 - motif * 0.22, 0.2, 0.85)
        strength = 3.2

    elif name == "uni_vulcan_weave":
        weave = ((xx // 6 + yy // 3) % 2).astype(np.float32)
        alb = 0.86 + weave * 0.10 + (n_med - 0.5) * 0.08
        h = 0.48 + weave * 0.20
        rough = np.full((SIZE, SIZE), 0.76, dtype=np.float32)
        strength = 2.4

    elif name == "uni_hirogen_carapace":
        f1, edge, cid = voronoi(SIZE, 16, rng)
        seam = edge < 0.15
        alb = 0.70 + ((cid % 4) / 3.0) * 0.26 - seam * 0.38
        h = 0.74 - seam * 0.55 + n_fine * 0.12
        rough = np.where(seam, 0.80, 0.36).astype(np.float32)
        strength = 4.6

    elif name in ("cre_fur_shaggy", "cre_fur_bristle"):
        freq = 36.0 if name == "cre_fur_shaggy" else 56.0
        tuft = np.sin((u * freq + n_med * 3.5) * np.pi) * 0.5 + 0.5
        streak = tileable_noise(SIZE, 48, rng)
        alb = 0.66 + tuft * 0.24 + streak * 0.16
        h = tuft * 0.65 + streak * 0.35
        rough = np.full((SIZE, SIZE), 0.90, dtype=np.float32)
        strength = 4.2

    elif name == "cre_carapace_shell":
        band = np.sin(v * np.pi * 8.0) * 0.5 + 0.5
        f1, edge, _ = voronoi(SIZE, 18, rng)
        alb = 0.74 + band * 0.24 - (1.0 - edge) * 0.18
        h = 0.40 + band * 0.45 + f1 * 0.15
        rough = np.clip(0.24 + (1.0 - band) * 0.18, 0.10, 0.55)
        strength = 4.0

    elif name == "cre_feathers":
        row = yy // 24
        sx = (xx + (row % 2) * 16) % 32
        sy = yy % 24
        barb = np.sin((sx - 16.0) * 1.4) * 0.12
        quill = np.abs(sx - 16) < 2
        overlap = (sy / 24.0)
        alb = 0.72 + (1.0 - overlap) * 0.28 + barb + quill * 0.12
        h = (1.0 - overlap) * 0.75 + quill * 0.22
        rough = np.full((SIZE, SIZE), 0.66, dtype=np.float32)
        strength = 3.6

    elif name == "cre_whale_mottled":
        mottle = np.clip((n_coarse - 0.45) * 2.5, 0.0, 1.0)
        alb = 0.68 + mottle * 0.30 + (n_fine - 0.5) * 0.08
        h = 0.5 + (n_med - 0.5) * 0.22
        rough = np.clip(0.22 + n_fine * 0.15, 0.10, 0.45)
        strength = 2.2

    elif name == "cre_slime_ooze":
        f1, edge, _ = voronoi(SIZE, 22, rng)
        glob = np.clip(1.0 - f1 * 1.2, 0.0, 1.0)
        alb = 0.76 + glob * 0.26
        h = 0.35 + glob * 0.60
        rough = np.clip(0.08 + (1.0 - glob) * 0.12, 0.04, 0.25)
        strength = 3.2

    elif name == "cre_worm_rings":
        rings = np.sin(v * np.pi * 24.0) * 0.5 + 0.5
        alb = 0.70 + rings * 0.30 + (n_fine - 0.5) * 0.08
        h = 0.25 + rings * 0.70
        rough = np.clip(0.32 + (1.0 - rings) * 0.18, 0.15, 0.60)
        strength = 4.2

    elif name == "cre_metal_bot":
        seam = ((xx % 64) < 3) | ((yy % 64) < 3)
        vent = ((yy % 16) < 4) & ((xx % 64) > 16) & ((xx % 64) < 48)
        alb = 0.90 - seam * 0.40 - vent * 0.35 + (n_fine - 0.5) * 0.08
        h = 0.65 - seam * 0.45 - vent * 0.38
        rough = np.where(seam | vent, 0.70, 0.22).astype(np.float32)
        strength = 4.0

    elif name == "cre_energy_plasma":
        w = np.sin((u * 8.0 + n_coarse * 3.5) * np.pi) * np.sin((v * 8.0 - n_med * 3.5) * np.pi) * 0.5 + 0.5
        alb = 0.72 + w * 0.30
        h = w
        rough = np.full((SIZE, SIZE), 0.15, dtype=np.float32)
        strength = 2.0

    alb_rgb = np.repeat(np.clip(alb, 0.0, 1.0)[:, :, None], 3, axis=2)
    norm = height_to_normal(np.clip(h, 0.0, 1.0), strength)
    rough = np.clip(rough, 0.04, 0.98)

    save_png(alb_rgb, TEX_DIR / f"{name}_albedo.png", "RGB")
    save_png(norm, TEX_DIR / f"{name}_normal.png", "RGB")
    save_png(rough, TEX_DIR / f"{name}_roughness.png", "L")


def main():
    for s in BIO_STYLES:
        bake_style(s)
    print(f"BAKED {len(BIO_STYLES)} bio/character/creature PBR texture sets ({len(BIO_STYLES) * 3} 256x256 PNGs).")


if __name__ == "__main__":
    main()
