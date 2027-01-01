"""Stage Living Realms v11.0.0 assets:
- assets/tiles/roads/v11_road_atlas.png (64x160 RGBA8, 5 seamless horizontal rows x 64x32)
- assets/tiles/biomes/v11_farm_soil.png   (32x32 RGBA8 seamless tilled loam)
- assets/tiles/biomes/v11_farm_wheat.png  (32x32 RGBA8 seamless golden wheat crop)
- assets/tiles/biomes/v11_farm_greens.png (32x32 RGBA8 seamless leafy vegetable crop)
- assets/props/v11_farm_fence.png         (32x16 RGBA8 wooden rail fence)
- assets/props/v11_farm_hay.png           (20x16 RGBA8 tied golden hay bale)
- assets/props/v11_farm_scarecrow.png     (20x28 RGBA8 scarecrow with crow)
- audit_v11_world_roads_farms.png         (offline visual proof sheet)
"""

import math
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

BASE = r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire"
DL = r"c:\Users\Neian\Downloads"
ROAD_DIR = os.path.join(
    DL, "craftpix-net-574220-free-path-and-road-top-down-pixel-tileset", "PNG_Tiled"
)
VILLAGE_DIR = os.path.join(
    DL, "Tiny-Top-Down-Village-58-Buildings-v1.0", "Tiny Top-Down Village"
)
DIRT_SRC = os.path.join(DL, "assets1", "32px", "dirt", "dirt_01.png")
AUDIT_OUT = r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\audit_v11_world_roads_farms.png"


def hx(s: str, a: int = 255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def lerp_c(c0, c1, t: float):
    t = max(0.0, min(1.0, t))
    return tuple(int(round(c0[i] + (c1[i] - c0[i]) * t)) for i in range(3))


def hash2d(x: int, y: int, seed: int = 0) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return n / 4294967295.0


def periodic_val_noise(w: int, h: int, px: int, py: int, seed: int) -> np.ndarray:
    """Tileable smooth value noise of shape (h, w) in [0, 1]."""
    ys = np.arange(h)[:, None] * (py / h)
    xs = np.arange(w)[None, :] * (px / w)
    x0 = np.floor(xs).astype(int) % px
    y0 = np.floor(ys).astype(int) % py
    x1 = (x0 + 1) % px
    y1 = (y0 + 1) % py
    fx = xs - np.floor(xs)
    fy = ys - np.floor(ys)
    sx = fx * fx * (3 - 2 * fx)
    sy = fy * fy * (3 - 2 * fy)
    g = np.array([[hash2d(i, j, seed) for i in range(px)] for j in range(py)])
    v00 = g[y0, x0]
    v10 = g[y0, x1]
    v01 = g[y1, x0]
    v11 = g[y1, x1]
    vx0 = v00 + (v10 - v00) * sx
    vx1 = v01 + (v11 - v01) * sx
    return vx0 + (vx1 - vx0) * sy


def add_pixel_outline(rgba: np.ndarray, ink=(26, 20, 16, 255)) -> np.ndarray:
    """Add 4-neighbor crisp dark outline around opaque pixels without expanding bounds."""
    out = rgba.copy()
    h, w, _ = out.shape
    a = rgba[:, :, 3] > 100
    for y in range(h):
        for x in range(w):
            if rgba[y, x, 3] <= 20:
                nbr = False
                for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and a[ny, nx]:
                        nbr = True
                        break
                if nbr:
                    out[y, x] = ink
    return out


# ---------------------------------------------------------------------------
# 1. Road Ribbon Atlas (64x160 RGBA8: 5 seamless horizontal rows x 64x32)
# ---------------------------------------------------------------------------
def build_road_row(
    src_name: str,
    palette_stops: list,
    mortar_tint,
    shoulder_color,
    accent_flecks: list,
    seed: int,
    row_shift_x: int = 0,
    stone_contrast: float = 1.0,
) -> np.ndarray:
    """Build a 64x32 seamlessly tiling horizontal road strip from CraftPix Road*.png."""
    src = np.array(Image.open(os.path.join(ROAD_DIR, src_name)).convert("RGBA"))
    # Extract CraftPix's exact seamless 16x16 interior stone pattern at (32:48, 32:48)
    core = src[32:48, 32:48, :3].astype(np.float32)

    # Tile 4x2 -> 64x32; optionally shift bottom half for organic running-bond variety
    tile = np.zeros((32, 64, 3), dtype=np.float32)
    for ry in range(2):
        for rx in range(4):
            sx = row_shift_x if ry == 1 else 0
            block = np.roll(core, sx, axis=1)
            tile[ry * 16 : (ry + 1) * 16, rx * 16 : (rx + 1) * 16] = block

    # Extract normalized luminance from real CraftPix stone shading
    lum = 0.299 * tile[:, :, 0] + 0.587 * tile[:, :, 1] + 0.114 * tile[:, :, 2]
    lo, hi = np.percentile(lum, 3), np.percentile(lum, 97)
    n_lum = np.clip((lum - lo) / max(1.0, hi - lo), 0.0, 1.0)
    # Apply subtle contrast shaping so mortar crevices stay rich & crisp
    n_lum = np.clip((n_lum - 0.5) * stone_contrast + 0.5, 0.0, 1.0)

    # Subtle periodic macro variation so the 4 repeats don't look cloned!
    macro_n = periodic_val_noise(64, 32, 8, 4, seed)
    fine_n = periodic_val_noise(64, 32, 16, 8, seed + 17)
    n_lum = np.clip(n_lum + (macro_n - 0.5) * 0.16 + (fine_n - 0.5) * 0.08, 0.0, 1.0)

    # Optional dirt-wear smoothing for rustic beaten dirt/bone track (Row 3)
    if seed == 404:
        wear = periodic_val_noise(64, 32, 6, 4, seed + 41)
        dirt_m = np.clip((wear - 0.35) * 1.45, 0.0, 0.72)
        n_lum = n_lum * (1.0 - dirt_m) + (0.48 + (fine_n - 0.5) * 0.28) * dirt_m

    # Map luminance through multi-stop race palette
    rgb = np.zeros((32, 64, 3), dtype=np.float32)
    stops = [(p[0], np.array(hx(p[1])[:3], dtype=np.float32)) for p in palette_stops]
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        m = (n_lum >= t0) & (n_lum <= t1) if i < len(stops) - 2 else (n_lum >= t0)
        frac = np.clip((n_lum - t0) / max(1e-5, t1 - t0), 0.0, 1.0)
        for ch in range(3):
            rgb[:, :, ch] = np.where(m, c0[ch] + (c1[ch] - c0[ch]) * frac, rgb[:, :, ch])

    # Deepen dark mortar lines with race-authentic mortar tint (moss/iron/mud/obsidian)
    mortar_mask = np.clip((0.28 - n_lum) / 0.28, 0.0, 1.0)
    mt_arr = np.array(mortar_tint, dtype=np.float32)
    rgb = rgb * (1.0 - mortar_mask[:, :, None] * 0.65) + mt_arr * (mortar_mask[:, :, None] * 0.65)

    # Optional scattered accent flecks (bone pebbles, moss tufts, bronze rivets/glints)
    for y in range(6, 26):
        for x in range(64):
            r = hash2d(x, y, seed + 91)
            if r < 0.045 and n_lum[y, x] < 0.34 and accent_flecks:
                fc = accent_flecks[int(hash2d(x, y, seed + 131) * len(accent_flecks))]
                rgb[y, x] = np.array(fc, dtype=np.float32)
            elif r > 0.975 and n_lum[y, x] > 0.68 and accent_flecks:
                fc = accent_flecks[0]
                rgb[y, x] = rgb[y, x] * 0.55 + np.array(fc, dtype=np.float32) * 0.45

    # Convex crowned road lighting (brighter center crown, slightly recessed side curbs)
    ys = np.arange(32, dtype=np.float32)[:, None]
    dist_c = np.abs(ys - 15.5)
    crown = np.clip(1.09 - (dist_c / 13.0) ** 2 * 0.22, 0.80, 1.09)
    rgb = rgb * crown[:, :, None]

    # Periodic wavy feathered shoulders so edges hug terrain organically (ZERO straight tape!)
    xs = np.arange(64, dtype=np.float32)[None, :]
    ang = xs * (2.0 * math.pi / 64.0)
    wave_top = 4.6 + 1.05 * np.sin(ang * 2.0 + seed * 0.7) + 0.65 * np.cos(ang * 5.0 - seed)
    wave_bot = 26.4 + 1.05 * np.sin(ang * 2.0 + seed * 1.9 + 1.2) + 0.65 * np.cos(ang * 5.0 + seed * 0.5)
    # Stone-aware nudge: protruding stones reach slightly further out into the shoulder
    stone_push = (n_lum - 0.45) * 1.8
    edge_n = periodic_val_noise(64, 32, 32, 16, seed + 53)

    d_top = ys - (wave_top - stone_push * 0.65 + (edge_n - 0.5) * 1.4)
    d_bot = (wave_bot + stone_push * 0.65 + (edge_n - 0.5) * 1.4) - ys
    d_in = np.minimum(d_top, d_bot)

    # Hard-ish dark curb right at d_in in [1.2, 2.8], soft feathered dirt/moss outside [0..1.4]
    alpha = np.zeros((32, 64), dtype=np.float32)
    alpha = np.where(d_in >= 2.2, 255.0, np.clip((d_in + 0.4) / 2.6, 0.0, 1.0) ** 0.85 * 255.0)

    # Blend shoulder dirt/moss tint gently along outer 3.5px fringe
    sh_arr = np.array(shoulder_color, dtype=np.float32)
    fringe = np.clip((3.4 - d_in) / 3.4, 0.0, 1.0)
    rgb = rgb * (1.0 - fringe[:, :, None] * 0.72) + sh_arr * (fringe[:, :, None] * 0.72)

    # Crisp dark stone rim just inside the feather for pixel-art grounding
    rim = (d_in >= 1.3) & (d_in < 2.2) & (n_lum > 0.25)
    rgb = np.where(rim[:, :, None], rgb * 0.68, rgb)

    # Subtle stray grit pebbles along outer shoulder (periodic hash check on x mod 64)
    for y in (3, 4, 27, 28):
        for x in range(64):
            xm = x % 64
            if alpha[y, x] < 95 and hash2d(xm, y, seed + 211) < 0.18:
                rgb[y, x] = sh_arr * (0.78 + 0.34 * hash2d(xm, y, seed + 229))
                alpha[y, x] = 148.0

    # Strictly transparent outer 2-3 px rows for clean UV clamp margin
    alpha[0:2, :] = 0.0
    alpha[30:32, :] = 0.0
    alpha[2, :] = np.minimum(alpha[2, :], 75.0)
    alpha[29, :] = np.minimum(alpha[29, :], 75.0)

    out = np.zeros((32, 64, 4), dtype=np.uint8)
    out[:, :, :3] = np.clip(np.round(rgb), 0, 255).astype(np.uint8)
    out[:, :, 3] = np.clip(np.round(alpha), 0, 255).astype(np.uint8)
    return out


def stage_road_atlas() -> Image.Image:
    rows = [
        # Row 0: Ashveil — obsidian / slate-violet cut flagstones (Road3 geometry)
        build_road_row(
            "Road3.png",
            [(0.0, "#1D1928"), (0.28, "#332E47"), (0.60, "#4F496B"), (0.85, "#6E678E"), (1.0, "#9089B0")],
            mortar_tint=(26, 20, 38),
            shoulder_color=(52, 46, 68),
            accent_flecks=[(112, 92, 152), (72, 66, 98)],
            seed=101,
            row_shift_x=8,
            stone_contrast=1.18,
        ),
        # Row 1: Sylvan — mossy olive-limestone stepping stones (Road1 geometry)
        build_road_row(
            "Road1.png",
            [(0.0, "#2C3B22"), (0.26, "#4D6136"), (0.52, "#7C8263"), (0.80, "#A9A582"), (1.0, "#C7BF9B")],
            mortar_tint=(48, 76, 36),
            shoulder_color=(72, 86, 48),
            accent_flecks=[(74, 118, 48), (112, 86, 52), (96, 140, 62)],
            seed=202,
            row_shift_x=6,
            stone_contrast=1.15,
        ),
        # Row 2: Ironkin — cut granite & warm bronze masonry (Road2 geometry)
        build_road_row(
            "Road2.png",
            [(0.0, "#262328"), (0.24, "#464952"), (0.56, "#6D737F"), (0.84, "#9A9FA8"), (1.0, "#C9BA96")],
            mortar_tint=(54, 40, 28),
            shoulder_color=(96, 80, 62),
            accent_flecks=[(198, 142, 68), (168, 118, 52), (124, 92, 54)],
            seed=303,
            row_shift_x=4,
            stone_contrast=1.22,
        ),
        # Row 3: Blight / Orcs / Ruins — beaten dark dirt & bone track (Road4 geometry)
        build_road_row(
            "Road4.png",
            [(0.0, "#2A1E18"), (0.28, "#4D372B"), (0.60, "#705340"), (0.86, "#917058"), (1.0, "#B4957A")],
            mortar_tint=(42, 28, 22),
            shoulder_color=(68, 50, 38),
            accent_flecks=[(206, 196, 174), (156, 140, 120), (118, 66, 50)],
            seed=404,
            row_shift_x=8,
            stone_contrast=1.10,
        ),
        # Row 4: Humans — warm sunlit cream cobblestone (Road5 geometry)
        build_road_row(
            "Road5.png",
            [(0.0, "#403124"), (0.26, "#7A624B"), (0.55, "#AD9274"), (0.82, "#D2B896"), (1.0, "#EAD7B7")],
            mortar_tint=(74, 58, 42),
            shoulder_color=(122, 98, 70),
            accent_flecks=[(102, 116, 62), (220, 200, 168)],
            seed=505,
            row_shift_x=5,
            stone_contrast=1.14,
        ),
    ]
    atlas = np.concatenate(rows, axis=0)
    assert atlas.shape == (160, 64, 4)
    # Report horizontal wrap seam MAE per row
    for i, row in enumerate(rows):
        op = (row[:, :, 3] > 60)
        diffs = np.abs(row[:, 0, :3].astype(float) - row[:, -1, :3].astype(float))
        seam_mae = float(diffs[op[:, 0] | op[:, -1]].mean()) if (op[:, 0] | op[:, -1]).any() else 0.0
        print(f"  road row {i}: seam_mae_x={seam_mae:.2f} top_max_a={row[0:2,:,3].max()} bot_max_a={row[30:32,:,3].max()}")
    im = Image.fromarray(atlas, "RGBA")
    out_p = os.path.join(BASE, "assets", "tiles", "roads", "v11_road_atlas.png")
    os.makedirs(os.path.dirname(out_p), exist_ok=True)
    im.save(out_p)
    print("saved", out_p, im.size)
    return im


# ---------------------------------------------------------------------------
# 2. Seamless 32x32 Farm Textures (soil, wheat, greens)
# ---------------------------------------------------------------------------
def make_seamless_dirt() -> np.ndarray:
    """Turn real assets1/32px/dirt/dirt_01.png into a seamless 32x32 soil base."""
    d_im = Image.open(DIRT_SRC).convert("RGB")
    arr = np.array(d_im, dtype=np.float32)
    # Periodic half-shift crossfade so outer edges blend seamlessly
    shifted = np.roll(np.roll(arr, 16, axis=0), 16, axis=1)
    ys = np.arange(32, dtype=np.float32)[:, None]
    xs = np.arange(32, dtype=np.float32)[None, :]
    wy = np.abs(np.sin(ys * math.pi / 32.0)) ** 1.5
    wx = np.abs(np.sin(xs * math.pi / 32.0)) ** 1.5
    w = (wx * wy)[:, :, None]
    # Rich dark tilled loam grading
    seam = arr * w + shifted * (1.0 - w)
    # Slightly deepen & warm toward rich fertile farmland soil
    seam = seam * np.array([0.82, 0.72, 0.62], dtype=np.float32)
    return np.clip(seam, 0, 255)


def stage_farm_textures():
    base_dirt = make_seamless_dirt()
    n_micro = periodic_val_noise(32, 32, 16, 16, 701)

    # A) v11_farm_soil.png — carved plowed furrows w/ ridge highlights, damp troughs, clods
    soil = base_dirt.copy()
    for y in range(32):
        # 4 repeating horizontal furrows (period 8px)
        phase = (y % 8) / 8.0
        for x in range(32):
            wob = 0.08 * math.sin(x * 2.0 * math.pi / 16.0 + (y // 8) * 1.4)
            p = (phase + wob) % 1.0
            if p < 0.22:
                # Sunlit upper ridge crest
                mult = 1.24 + (n_micro[y, x] - 0.5) * 0.14
                soil[y, x] = soil[y, x] * mult + np.array([12, 7, 2])
            elif p < 0.45:
                # Mid warm slope
                soil[y, x] = soil[y, x] * (1.05 + (n_micro[y, x] - 0.5) * 0.12)
            elif p < 0.72:
                # Deep damp plowed trough
                soil[y, x] = soil[y, x] * (0.64 + (n_micro[y, x] - 0.5) * 0.10)
            else:
                # Shadow climb to next ridge
                soil[y, x] = soil[y, x] * (0.80 + (n_micro[y, x] - 0.5) * 0.10)
            # Scattered soil clods & tiny tan pebbles
            h = hash2d(x, y, 719)
            if h < 0.04:
                soil[y, x] = np.array(hx("#432E20")[:3])
            elif h > 0.965:
                soil[y, x] = np.array(hx("#9B7A58")[:3])

    soil_rgba = np.dstack([np.clip(np.round(soil), 0, 255).astype(np.uint8), np.full((32, 32), 255, dtype=np.uint8)])

    # Soften soil undertone under wheat so dense swaying golden ears blend warmly without harsh zebra gaps
    wheat = soil * 0.62 + np.array([124, 92, 40], dtype=np.float32) * 0.38
    # Sample authentic golden straw tones matching Farmers House thatch roof
    w_dark = np.array(hx("#8C6426")[:3], dtype=np.float32)
    w_mid = np.array(hx("#C89B3C")[:3], dtype=np.float32)
    w_bright = np.array(hx("#E8C85E")[:3], dtype=np.float32)
    w_tip = np.array(hx("#F8E592")[:3], dtype=np.float32)

    # 4 staggered crop rows (period 8px), taller lush wheat sheaves gently bridging soil furrows
    for row_idx in range(4):
        base_y = row_idx * 8 + 6
        for col in range(0, 32, 4):
            jitter_x = int(round((hash2d(col, row_idx, 801) - 0.5) * 1.4))
            jitter_y = int(round((hash2d(col, row_idx, 811) - 0.5) * 0.8))
            cx = (col + (row_idx % 2) * 2 + jitter_x) % 32
            cy = (base_y + jitter_y) % 32
            # Paint a rich multi-stalk wheat sheaf leaning slightly right
            stalks = [(-1, 0, 0), (0, 0, 1), (1, 0, 0)]
            for ox, oy, tall in stalks:
                h_len = 6 + tall + int(hash2d(cx + ox, row_idx, 823) > 0.38)
                for s in range(h_len):
                    lean = 1 if s >= 3 else 0
                    if s >= 5:
                        lean = 2
                    px = (cx + ox + lean) % 32
                    py = (cy - s) % 32
                    if s == 0:
                        c = w_dark
                    elif s < h_len - 2:
                        c = w_mid if (ox + s) % 2 == 0 else (w_mid * 0.88 + w_dark * 0.12)
                    elif s == h_len - 2:
                        c = w_bright
                    else:
                        c = w_tip
                    # Slight natural variation
                    tint = 0.91 + 0.16 * hash2d(px, py, 839)
                    wheat[py, px] = np.clip(c * tint, 0, 255)
                    # Plump wheat grain ear pixel to side near top
                    if s in (h_len - 2, h_len - 3) and ox == 0:
                        sx2 = (px - 1) % 32
                        wheat[py, sx2] = np.clip(w_bright * (0.94 if s == h_len - 3 else 1.04), 0, 255)
            # Subtle warm contact furrow shadow pixel just beneath sheaf
            sh_y = (cy + 1) % 32
            wheat[sh_y, cx] = wheat[sh_y, cx] * 0.78
            wheat[sh_y, (cx + 1) % 32] = wheat[sh_y, (cx + 1) % 32] * 0.84

    wheat_rgba = np.dstack([np.clip(np.round(wheat), 0, 255).astype(np.uint8), np.full((32, 32), 255, dtype=np.uint8)])

    # C) v11_farm_greens.png — rich dark loam + lush leafy sprouts & root tops (Farmers House garden palette)
    greens = soil * 0.78
    g_shd = np.array(hx("#1E3E1D")[:3], dtype=np.float32)
    g_dark = np.array(hx("#2F6226")[:3], dtype=np.float32)
    g_mid = np.array(hx("#4F9233")[:3], dtype=np.float32)
    g_hi = np.array(hx("#84BE4B")[:3], dtype=np.float32)
    g_tip = np.array(hx("#B2DC6E")[:3], dtype=np.float32)
    carrot = np.array(hx("#DE7C2E")[:3], dtype=np.float32)
    carrot_hi = np.array(hx("#F2A649")[:3], dtype=np.float32)

    for row_idx in range(4):
        base_y = row_idx * 8 + 4
        for col in range(0, 32, 8):
            cx = (col + (row_idx % 2) * 4) % 32
            cy = base_y % 32
            # Ground AO beneath bush cluster
            for dx in range(-2, 3):
                for dy in (-1, 0, 1, 2):
                    if abs(dx) + abs(dy) <= 3:
                        greens[(cy + dy) % 32, (cx + dx) % 32] *= 0.70
            # Leafy rosette cluster (cabbage / turnip / herb mound)
            offsets = [
                (-2, 0, g_dark), (-2, -1, g_mid),
                (-1, 1, g_shd), (-1, 0, g_mid), (-1, -1, g_hi), (-1, -2, g_mid),
                (0, 1, g_dark), (0, 0, g_hi), (0, -1, g_tip), (0, -2, g_hi),
                (1, 1, g_shd), (1, 0, g_mid), (1, -1, g_hi), (1, -2, g_mid),
                (2, 0, g_dark), (2, -1, g_mid),
            ]
            # Add gentle per-plant size/shade variation
            var = 0.88 + 0.24 * hash2d(cx, cy, 907)
            for dx, dy, col_rgb in offsets:
                px = (cx + dx) % 32
                py = (cy + dy) % 32
                greens[py, px] = np.clip(col_rgb * var, 0, 255)
            # Every 3rd plant shows a tiny orange carrot/root crown peeking under leaves
            if hash2d(cx, row_idx, 941) < 0.38:
                greens[(cy + 1) % 32, cx] = carrot
                greens[(cy + 1) % 32, (cx + 1) % 32] = carrot_hi

    greens_rgba = np.dstack([np.clip(np.round(greens), 0, 255).astype(np.uint8), np.full((32, 32), 255, dtype=np.uint8)])

    out_dir = os.path.join(BASE, "assets", "tiles", "biomes")
    os.makedirs(out_dir, exist_ok=True)
    for name, arr in (
        ("v11_farm_soil.png", soil_rgba),
        ("v11_farm_wheat.png", wheat_rgba),
        ("v11_farm_greens.png", greens_rgba),
    ):
        p = os.path.join(out_dir, name)
        Image.fromarray(arr, "RGBA").save(p)
        print("saved", p, arr.shape[:2])
    return soil_rgba, wheat_rgba, greens_rgba


# ---------------------------------------------------------------------------
# 3. Farm Micro-Props matching Tiny Top-Down Village palette & #1A1410 ink
# ---------------------------------------------------------------------------
def stage_farm_props():
    out_dir = os.path.join(BASE, "assets", "props")
    os.makedirs(out_dir, exist_ok=True)
    ink = (26, 20, 16, 255)

    # Sample authentic wood tones from Stable.png
    stable = np.array(Image.open(os.path.join(VILLAGE_DIR, "Stable.png")).convert("RGBA"))
    w_dk = hx("#3E281B")
    w_md = hx("#69462C")
    w_lt = hx("#8F6440")
    w_hi = hx("#B38559")
    nail = hx("#2D2A2E")

    # A) v11_farm_fence.png (32x16 RGBA8) — kitbashed directly from Stable.png fence posts/rails + clean finish
    fence = np.zeros((16, 32, 4), dtype=np.uint8)
    # Two horizontal wooden rails (y=5..7 and y=10..11) running edge-to-edge so fences tile cleanly!
    for x in range(32):
        # Upper rail
        fence[5, x] = w_hi if (x % 9 != 4) else w_lt
        fence[6, x] = w_lt if (x % 7 != 2) else w_md
        fence[7, x] = w_md
        # Lower rail
        fence[10, x] = w_lt if (x % 6 != 1) else w_md
        fence[11, x] = w_md
        fence[12, x] = w_dk
    # Three sturdy vertical fence posts at x=2..5, x=14..17, x=26..29
    for px0 in (2, 14, 26):
        # Top cap chamfer
        fence[2, px0 + 1] = w_hi
        fence[2, px0 + 2] = w_hi
        for y in range(3, 14):
            fence[y, px0] = w_lt if y < 11 else w_md
            fence[y, px0 + 1] = w_hi if y in (3, 4) else w_lt
            fence[y, px0 + 2] = w_md
            fence[y, px0 + 3] = w_dk
        # Iron nail studs where rails cross posts
        fence[6, px0 + 1] = nail
        fence[11, px0 + 2] = nail
    # Add grounded dark contact shadow sliver underneath posts
    fence = add_pixel_outline(fence, ink)
    for px0 in (2, 14, 26):
        for sx in range(px0 - 1, px0 + 5):
            if 0 <= sx < 32 and fence[14, sx, 3] == 0:
                fence[14, sx] = (20, 14, 10, 85)
    for sx in range(32):
        if fence[13, sx, 3] == 0:
            fence[13, sx] = (20, 14, 10, 45)
    fence_im = Image.fromarray(fence, "RGBA")
    fence_im.save(os.path.join(out_dir, "v11_farm_fence.png"))
    print("saved v11_farm_fence.png", fence_im.size)

    # B) v11_farm_hay.png (20x16 RGBA8) — plump tied golden hay bale matching Farmers House/Stable straw
    hay = np.zeros((16, 20, 4), dtype=np.uint8)
    s_dk = hx("#7A531E")
    s_md = hx("#B8872F")
    s_lt = hx("#DFB54B")
    s_hi = hx("#F6DE84")
    twine_d = hx("#4A2F18")
    twine_l = hx("#744D28")
    for y in range(4, 14):
        for x in range(3, 17):
            # Round off corners like a plump rolled hay bale
            if (x in (3, 16) and y in (4, 13)) or (x in (3, 16) and y == 4):
                continue
            if y < 6:
                c = s_hi if (x + y) % 3 != 0 else s_lt
            elif y < 9:
                c = s_lt if (x * 3 + y) % 4 != 0 else s_hi
            elif y < 12:
                c = s_md if (x + y * 2) % 3 != 0 else s_lt
            else:
                c = s_dk if (x + y) % 2 == 0 else s_md
            # Circular cut-straw face on left end (x=3..6)
            if x <= 6:
                d = math.hypot((x - 4.8) * 1.15, (y - 8.5) * 0.9)
                if d < 1.2:
                    c = s_dk
                elif d < 2.3:
                    c = s_md if (x + y) % 2 == 0 else s_lt
                elif d < 3.6:
                    c = s_lt if (y < 9) else s_md
                else:
                    c = s_dk
            # Horizontal straw strands on right side
            elif y in (6, 9, 11) and x % 2 == 0:
                c = s_dk if y == 11 else s_md
            hay[y, x] = c
    # Two vertical hemp twine bands tying the bale
    for tx in (9, 14):
        for y in range(4, 14):
            hay[y, tx] = twine_l if y < 8 else twine_d
            if y in (6, 10) and tx - 1 > 6:
                hay[y, tx - 1] = s_dk  # slight cinch pinch shadow
    # Stray straw wisps sticking off ends
    for wx, wy, wc in ((2, 7, s_lt), (2, 10, s_md), (17, 6, s_hi), (17, 9, s_lt), (17, 11, s_md)):
        hay[wy, wx] = wc
    hay = add_pixel_outline(hay, ink)
    for sx in range(3, 17):
        if hay[14, sx, 3] == 0:
            hay[14, sx] = (20, 14, 10, 88)
    hay_im = Image.fromarray(hay, "RGBA")
    hay_im.save(os.path.join(out_dir, "v11_farm_hay.png"))
    print("saved v11_farm_hay.png", hay_im.size)

    # C) v11_farm_scarecrow.png (20x28 RGBA8) — classic medieval scarecrow w/ straw hat & tiny crow
    sc = np.zeros((28, 20, 4), dtype=np.uint8)
    t_dk = hx("#2B3D54")
    t_md = hx("#435F7D")
    t_lt = hx("#6184A4")
    r_dk = hx("#7A2822")
    r_md = hx("#B83E2E")
    burl_d = hx("#9C7C55")
    burl_l = hx("#C9A878")
    crow = hx("#22202B")
    crow_hi = hx("#48465C")
    beak = hx("#D69E3B")

    # Central timber post & horizontal crossbar
    for y in range(10, 26):
        sc[y, 9] = w_lt if y < 22 else w_md
        sc[y, 10] = w_dk
    for x in range(2, 18):
        sc[12, x] = w_lt if x < 14 else w_md
        sc[13, x] = w_dk
    # Patched tunic body + hanging sleeves
    for y in range(11, 20):
        hw = 3 if y < 18 else 4
        for x in range(10 - hw, 10 + hw):
            if y == 19 and (x + y) % 2 == 0:
                continue  # ragged hem
            c = t_lt if (x < 10 and y < 15) else (t_md if x < 11 else t_dk)
            # Ochre cloth patch on lower tunic
            if 15 <= y <= 17 and 10 <= x <= 12:
                c = burl_l if y == 15 else burl_d
            sc[y, x] = c
    # Sleeves wrapping crossbar
    for x in range(4, 8):
        sc[11, x] = t_lt if x > 4 else t_md
        sc[12, x] = t_md
        sc[13, x] = t_dk
    for x in range(12, 16):
        sc[11, x] = t_md
        sc[12, x] = t_dk
        sc[13, x] = t_dk
    # Straw bursts out of both sleeves & bottom hem
    for sx, sy, cc in (
        (3, 11, s_hi), (3, 13, s_lt), (2, 14, s_md),
        (16, 11, s_lt), (16, 13, s_md), (17, 14, s_dk),
        (7, 20, s_lt), (8, 21, s_md), (11, 20, s_hi), (12, 21, s_lt), (13, 20, s_md),
    ):
        sc[sy, sx] = cc
    # Red bandana collar
    for x in range(8, 12):
        sc[11, x] = r_md if x < 11 else r_dk
    sc[12, 10] = r_md
    sc[13, 11] = r_dk
    # Burlap head w/ stitched eyes
    for y in range(6, 11):
        for x in range(8, 12):
            if y == 6 and x in (8, 11):
                continue
            sc[y, x] = burl_l if x < 10 else burl_d
    sc[8, 8] = ink
    sc[8, 11] = ink
    sc[9, 9] = r_dk
    sc[9, 10] = r_dk
    # Wide battered straw hat
    for x in range(5, 15):
        sc[6, x] = s_lt if x < 11 else s_md
        if 6 <= x <= 13:
            sc[5, x] = s_hi if x < 10 else s_lt
    for y in (3, 4):
        for x in range(7, 13):
            if y == 3 and x in (7, 12):
                continue
            sc[y, x] = s_hi if (y == 3 and x < 10) else (s_lt if x < 11 else s_md)
    # Red hatband
    for x in range(7, 13):
        sc[5, x] = r_md if x < 10 else r_dk
    # Tiny crow perched on right crossbar!
    sc[8, 15] = crow_hi
    sc[8, 16] = crow
    sc[9, 14] = crow_hi
    sc[9, 15] = crow
    sc[9, 16] = crow
    sc[9, 17] = crow
    sc[10, 15] = crow
    sc[10, 16] = crow
    sc[8, 14] = beak
    sc = add_pixel_outline(sc, ink)
    for sx in range(7, 13):
        if sc[26, sx, 3] == 0:
            sc[26, sx] = (20, 14, 10, 92)
    sc_im = Image.fromarray(sc, "RGBA")
    sc_im.save(os.path.join(out_dir, "v11_farm_scarecrow.png"))
    print("saved v11_farm_scarecrow.png", sc_im.size)

    return fence_im, hay_im, sc_im


# ---------------------------------------------------------------------------
# 4. World-Shape Archetype Reference Preview (two-stage domain warping math)
# ---------------------------------------------------------------------------
def render_archetype_preview(w: int = 128, h: int = 128, arch: int = 0) -> Image.Image:
    """Quick mathematical preview of 2-stage domain-warped continent shaping."""
    def pnoise(freq, seed):
        return periodic_val_noise(w, h, freq, freq, seed)

    # Two-stage domain warping
    w1x = (pnoise(4, arch * 31 + 3) - 0.5) * 0.28 + (pnoise(8, arch * 31 + 5) - 0.5) * 0.12
    w1y = (pnoise(4, arch * 31 + 7) - 0.5) * 0.28 + (pnoise(8, arch * 31 + 9) - 0.5) * 0.12
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx / w - 0.5) * 2.0 + w1x * 1.4
    ny = (yy / h - 0.5) * 2.0 + w1y * 1.4
    # Secondary fjord/bay warp
    w2 = (pnoise(12, arch * 31 + 11) - 0.5) * 0.20 + (pnoise(24, arch * 31 + 13) - 0.5) * 0.09
    r = np.hypot(nx, ny)
    n_base = pnoise(6, arch * 31 + 17) * 0.55 + pnoise(12, arch * 31 + 19) * 0.30 + pnoise(24, arch * 31 + 23) * 0.15

    if arch == 0:  # Pangaea + Inland Sea
        elev = 0.72 - r * 0.58 - 0.42 * np.exp(-((nx - 0.08) ** 2 + (ny + 0.05) ** 2) / 0.12)
    elif arch == 1:  # Twin Continents + Strait
        d1 = np.hypot(nx + 0.48, ny * 0.92)
        d2 = np.hypot(nx - 0.48, ny * 1.04)
        elev = 0.76 - np.minimum(d1, d2) * 0.72
    elif arch == 2:  # Shattered Archipelago
        elev = 0.46 - r * 0.28 + (pnoise(6, 99) - 0.45) * 0.65
    elif arch == 3:  # Ring Atoll / Donut Sea
        ring = np.abs(r - 0.54)
        elev = 0.68 - ring * 1.22
    elif arch == 4:  # Multi-Continent Fractured Plate
        elev = 0.64 - r * 0.42 - 0.35 * np.abs(np.sin(nx * 2.4 + ny * 1.5)) * 0.55
    else:  # Giant Heartland + Coastal Isles
        elev = 0.75 - r * 0.55 + 0.28 * np.maximum(0.0, np.sin(r * 7.5 + w2 * 8.0)) * (r > 0.52)

    elev = elev + (n_base - 0.48) * 0.52 + w2 - 0.14 * np.clip(np.hypot(xx/w-0.5, yy/h-0.5) * 2.0 - 0.78, 0.0, 1.0) * 3.0
    rgb = np.zeros((h, w, 3), dtype=np.uint8)
    for (cond, col) in [
        (elev < 0.18, (22, 54, 92)),
        ((elev >= 0.18) & (elev < 0.28), (38, 92, 134)),
        ((elev >= 0.28) & (elev < 0.33), (62, 132, 158)),
        ((elev >= 0.33) & (elev < 0.37), (210, 190, 138)),
        ((elev >= 0.37) & (elev < 0.58), (82, 146, 70)),
        ((elev >= 0.58) & (elev < 0.72), (56, 112, 52)),
        ((elev >= 0.72) & (elev < 0.84), (118, 108, 98)),
        (elev >= 0.84, (228, 232, 238)),
    ]:
        rgb[cond] = col
    return Image.fromarray(rgb, "RGB")


# ---------------------------------------------------------------------------
# 5. Build Comprehensive Offline Visual Audit Sheet
# ---------------------------------------------------------------------------
def build_audit_sheet(road_atlas: Image.Image, farms, props):
    soil_arr, wheat_arr, greens_arr = farms
    fence_im, hay_im, scarecrow_im = props

    W, H = 1280, 900
    canvas = Image.new("RGBA", (W, H), (22, 24, 28, 255))
    draw = ImageDraw.Draw(canvas)
    try:
        f_title = ImageFont.truetype(r"C:\Windows\Fonts\segoeuib.ttf", 18)
        f_sub = ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", 13)
        f_sm = ImageFont.truetype(r"C:\Windows\Fonts\consola.ttf", 11)
    except Exception:
        f_title = f_sub = f_sm = ImageFont.load_default()

    draw.text((16, 10), "Living Realms v11.0.0 - Road Ribbon Atlas, Seamless Farms & World Archetype Audit", fill=(246, 226, 168, 255), font=f_title)

    # --- Section 1: 5-Row Road Ribbon Atlas tiled 3x across Grass / Sand / Snow ---
    draw.text((16, 40), "1. v11_road_atlas.png (64x160 = 5 rows x 64x32, tiled 3x horizontally across Grass | Sand | Snow)", fill=(195, 220, 245, 255), font=f_sub)
    row_names = [
        "0: Ashveil (Road3 obsidian)",
        "1: Sylvan (Road1 mossy stone)",
        "2: Ironkin (Road2 granite/bronze)",
        "3: Blight/Orc (Road4 dirt/bone)",
        "4: Humans (Road5 cream cobble)",
    ]
    grass_bg = Image.open(os.path.join(BASE, "assets", "tiles", "biomes", "grass_a.png")).convert("RGBA")
    sand_bg = Image.open(os.path.join(BASE, "assets", "tiles", "biomes", "sand_fine.png")).convert("RGBA")
    snow_bg = Image.open(os.path.join(BASE, "assets", "tiles", "biomes", "v9_tundra.png")).convert("RGBA")

    def tile_bg(tex: Image.Image, tw: int, th: int) -> Image.Image:
        bg = Image.new("RGBA", (tw, th))
        for yy in range(0, th, tex.height):
            for xx in range(0, tw, tex.width):
                bg.paste(tex, (xx, yy))
        return bg

    strip_w, strip_h = 384, 64  # 3x repeat @ 2x zoom!
    for r in range(5):
        oy = 66 + r * 70
        draw.text((16, oy + 22), row_names[r], fill=(224, 228, 232, 255), font=f_sm)
        ox = 236
        # Terrain strip under road: Grass (0..128) | Sand (128..256) | Snow (256..384)
        bg = Image.new("RGBA", (strip_w, strip_h))
        bg.paste(tile_bg(grass_bg, 128, strip_h), (0, 0))
        bg.paste(tile_bg(sand_bg, 128, strip_h), (128, 0))
        bg.paste(tile_bg(snow_bg, 128, strip_h), (256, 0))
        row_crop = road_atlas.crop((0, r * 32, 64, (r + 1) * 32)).resize((128, 64), Image.NEAREST)
        for rep in range(3):
            bg.alpha_composite(row_crop, (rep * 128, 0))
        # Subtle vertical seam tick marks at rep joins x=128, 256
        bd = ImageDraw.Draw(bg)
        bd.line([(128, 0), (128, 4)], fill=(255, 255, 0, 200))
        bd.line([(256, 0), (256, 4)], fill=(255, 255, 0, 200))
        canvas.alpha_composite(bg, (ox, oy))
        draw.rectangle([ox, oy, ox + strip_w, oy + strip_h], outline=(70, 76, 84, 255))

    # Show raw atlas sheet magnified 2x on top-right
    draw.text((646, 40), "Raw Atlas (2x = 128x320)", fill=(195, 220, 245, 255), font=f_sub)
    # Checkerboard backdrop to reveal alpha feathers
    chk = Image.new("RGBA", (128, 320), (48, 48, 56, 255))
    cd = ImageDraw.Draw(chk)
    for cy in range(0, 320, 8):
        for cx in range(0, 128, 8):
            if ((cx // 8) + (cy // 8)) % 2 == 0:
                cd.rectangle([cx, cy, cx + 7, cy + 7], fill=(72, 72, 82, 255))
    chk.alpha_composite(road_atlas.resize((128, 320), Image.NEAREST), (0, 0))
    canvas.alpha_composite(chk, (646, 66))
    draw.rectangle([646, 66, 774, 386], outline=(100, 110, 120, 255))

    # Road bend + feathered alpha zoom proof on far right
    draw.text((796, 40), "Humans Row 4 (4x edge feather zoom)", fill=(195, 220, 245, 255), font=f_sub)
    z_bg = tile_bg(grass_bg, 464, 128)
    z_row = road_atlas.crop((0, 128, 64, 160)).resize((256, 128), Image.NEAREST)
    z_bg.alpha_composite(z_row, (0, 0))
    z_bg.alpha_composite(z_row, (256, 0))
    canvas.alpha_composite(z_bg, (796, 66))
    draw.rectangle([796, 66, 1260, 194], outline=(100, 110, 120, 255))

    draw.text((796, 206), "Sylvan Row 1 + Ashveil Row 0 (3x zoom)", fill=(195, 220, 245, 255), font=f_sub)
    z2 = tile_bg(grass_bg, 464, 96)
    z2.alpha_composite(road_atlas.crop((0, 32, 64, 64)).resize((192, 96), Image.NEAREST), (0, 0))
    z2.alpha_composite(road_atlas.crop((0, 32, 64, 64)).resize((192, 96), Image.NEAREST), (192, 0))
    z2.alpha_composite(road_atlas.crop((0, 32, 64, 64)).resize((192, 96), Image.NEAREST), (384, 0))
    canvas.alpha_composite(z2, (796, 228))
    z3 = tile_bg(snow_bg, 464, 64)
    z3.alpha_composite(road_atlas.crop((0, 0, 64, 32)).resize((128, 64), Image.NEAREST), (0, 0))
    z3.alpha_composite(road_atlas.crop((0, 0, 64, 32)).resize((128, 64), Image.NEAREST), (128, 0))
    z3.alpha_composite(road_atlas.crop((0, 0, 64, 32)).resize((128, 64), Image.NEAREST), (256, 0))
    z3.alpha_composite(road_atlas.crop((0, 0, 64, 32)).resize((128, 64), Image.NEAREST), (384, 0))
    canvas.alpha_composite(z3, (796, 330))

    # --- Section 2: Old vs New Seamless Farm Textures + Props + Fenced Vignette ---
    draw.text((16, 424), "2. Farm Comparison (Old 2-color stripe vs New 32x32 3x3 tiled) + Tiny-Village Farm Props & Vignette", fill=(195, 220, 245, 255), font=f_sub)

    # Old flat 2-color stripe farm simulation
    old_f = Image.new("RGBA", (96, 96))
    od = ImageDraw.Draw(old_f)
    for y in range(96):
        c = (138, 108, 62, 255) if (y // 4) % 2 == 0 else (92, 66, 34, 255)
        od.line([(0, y), (95, y)], fill=c)
    canvas.alpha_composite(old_f, (16, 452))
    draw.text((16, 552), "OLD flat 2-color", fill=(255, 160, 140, 255), font=f_sm)

    for idx, (label, arr) in enumerate([
        ("v11_farm_soil", soil_arr),
        ("v11_farm_wheat", wheat_arr),
        ("v11_farm_greens", greens_arr),
    ]):
        t = Image.fromarray(arr, "RGBA")
        grid3 = Image.new("RGBA", (96, 96))
        for gy in range(3):
            for gx in range(3):
                grid3.paste(t, (gx * 32, gy * 32))
        ox = 128 + idx * 112
        canvas.alpha_composite(grid3, (ox, 452))
        draw.rectangle([ox, 452, ox + 96, 548], outline=(90, 96, 106, 255))
        draw.text((ox, 552), f"{label} 3x3", fill=(210, 238, 180, 255), font=f_sm)

    # Farm props at 3x zoom
    px_cur = 480
    for label, pim in [
        ("fence 32x16", fence_im),
        ("hay 20x16", hay_im),
        ("scarecrow 20x28", scarecrow_im),
    ]:
        up = pim.resize((pim.width * 3, pim.height * 3), Image.NEAREST)
        canvas.alpha_composite(up, (px_cur, 540 - up.height))
        draw.text((px_cur, 552), label, fill=(246, 226, 168, 255), font=f_sm)
        px_cur += up.width + 24

    # Live Fenced Farm Vignette (2x zoom = 480x160? Compact 384x160 -> actually 360x132 on grass!)
    vig = tile_bg(grass_bg, 360, 128)
    wheat_t = Image.fromarray(wheat_arr, "RGBA")
    greens_t = Image.fromarray(greens_arr, "RGBA")
    soil_t = Image.fromarray(soil_arr, "RGBA")
    # Patch of soil, wheat, greens inside a wooden fence + hay + scarecrow + Farmers House!
    for gx in range(3):
        for gy in range(2):
            vig.paste(wheat_t, (24 + gx * 32, 34 + gy * 32))
    for gx in range(2):
        for gy in range(2):
            vig.paste(greens_t, (128 + gx * 32, 34 + gy * 32))
    vig.paste(soil_t, (200, 50))
    vig.paste(soil_t, (232, 50))
    # Top & bottom fence rails
    for fx in range(20, 212, 32):
        vig.alpha_composite(fence_im, (fx, 22))
        vig.alpha_composite(fence_im, (fx, 88))
    vig.alpha_composite(hay_im, (216, 42))
    vig.alpha_composite(hay_im, (236, 48))
    vig.alpha_composite(scarecrow_im, (62, 42))
    # Real Farmers House beside it for style cohesion proof!
    fh = Image.open(os.path.join(VILLAGE_DIR, "Farmers House.png")).convert("RGBA")
    vig.alpha_composite(fh, (268, 22))
    canvas.alpha_composite(vig, (804, 444))
    draw.rectangle([804, 444, 1164, 572], outline=(100, 110, 120, 255))
    draw.text((804, 578), "Style cohesion: v11 farms + props beside Tiny Village Farmers House.png", fill=(210, 238, 180, 255), font=f_sm)

    # --- Section 3: 6-Archetype Two-Stage Domain-Warped World Shape Reference Preview ---
    draw.text((16, 610), "3. Two-Stage Domain-Warped Continent Archetypes (Math Reference Preview — @v4-world owns WorldGen.gd)", fill=(195, 220, 245, 255), font=f_sub)
    arch_names = [
        "0: Pangaea + Inland Sea",
        "1: Twin Continents",
        "2: Archipelago",
        "3: Ring Atoll",
        "4: Fractured Plate",
        "5: Heartland + Isles",
    ]
    for a in range(6):
        pim = render_archetype_preview(180, 180, a)
        ox = 16 + a * 210
        oy = 638
        canvas.alpha_composite(pim.convert("RGBA"), (ox, oy))
        draw.rectangle([ox, oy, ox + 180, oy + 180], outline=(90, 96, 108, 255))
        draw.text((ox, oy + 186), arch_names[a], fill=(224, 228, 232, 255), font=f_sm)

    draw.text((16, 868), "Generated by tools/stage_v11_assets.py | Source: CraftPix Road1..5.png + assets1/dirt_01.png + Tiny Village palette/ink (#1A1410)", fill=(150, 158, 168, 255), font=f_sm)
    os.makedirs(os.path.dirname(AUDIT_OUT), exist_ok=True)
    canvas.save(AUDIT_OUT)
    print("saved audit", AUDIT_OUT, canvas.size)


def main():
    print("=== Staging Living Realms v11.0.0 assets ===")
    road_atlas = stage_road_atlas()
    farms = stage_farm_textures()
    props = stage_farm_props()
    build_audit_sheet(road_atlas, farms, props)
    print("=== Done ===")


if __name__ == "__main__":
    main()
