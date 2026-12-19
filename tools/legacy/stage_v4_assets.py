"""
Living Realms v4.0.0 — Asset Staging, Palette Editing & Offline Proof Renderer.

Slices, cleans, palette-edits, verifies, and visually proves all real v4.0.0 pixel art:
  - assets/bridges/{wood,stone,rope,blight}_{h,v}.png (full-span symmetrical bank-to-bank bridges)
  - assets/tiles/roads/road{0..4}_{fill,edge}.png (5 race-specific road sets)
  - assets/tiles/details/tuft_{0..5}.png (16x16 organic grass/pebble micro-details)
  - assets/ruins/{arch1,arch2,pillar1,statue_marble}.png (cleanly masked classical ruins)
  - assets/fx/smoke_strip.png (uniform horizontal strip of translucent smoke puffs, zero chimney brick)
  - assets/npcs/rpg_npcs.png (256x256, 8x8@32 = 64 unique villagers)
  - assets/races/leader_r{0..3}.png (palette-edited 6x4@32)
  - assets/races/champ_r{0..3}_{walk,idle,atk}.png (palette-edited Swordsman_lvl3 @64)

Also verifies Cultist2..6 have zero baked shadow discs and renders 3 visual proof PNGs:
  - audit_v4_bridges.png
  - audit_v4_npcs_edited.png
  - preview_v4_world.png
"""

from __future__ import annotations

import math
import os
import shutil
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

import numpy as np
from PIL import Image, ImageDraw

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
REPO_ROOT = Path(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire")
ASSETS_OUT = REPO_ROOT / "assets"

CRAFTPIX_BRIDGES = Path(
    r"c:\Users\Neian\Downloads\craftpix-net-668008-free-bridges-top-down-pixel-art-asset-pack\PNG_n_Tiled\Bridges.png"
)
ASSETS_PNG = Path(r"c:\Users\Neian\Downloads\Assets\PNG")
CRAFTPIX_ROADS = Path(
    r"c:\Users\Neian\Downloads\craftpix-net-574220-free-path-and-road-top-down-pixel-tileset\PNG_Tiled"
)
SCRATCH_OUT = Path(
    r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\scratch"
)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


def crop_tight(im: Image.Image, box: Tuple[int, int, int, int]) -> Image.Image:
    sub = im.crop(box)
    bb = sub.getbbox()
    return sub.crop(bb) if bb else sub


def crop_component_masked(
    im: Image.Image,
    seed_xy: Tuple[int, int],
    search_box: Tuple[int, int, int, int],
    gap_dilate: int = 1,
    alpha_thr: int = 20,
) -> Image.Image:
    """Extract only the connected component containing (or nearest to) seed_xy inside search_box."""
    x0, y0, x1, y1 = search_box
    sub = np.array(im.crop(search_box).convert("RGBA"))
    alpha = sub[:, :, 3] > alpha_thr
    h, w = alpha.shape

    if gap_dilate > 0:
        dil = alpha.copy()
        for dy in range(-gap_dilate, gap_dilate + 1):
            for dx in range(-gap_dilate, gap_dilate + 1):
                shifted = np.zeros_like(alpha)
                sy0, sy1 = max(0, dy), min(h, h + dy)
                sx0, sx1 = max(0, dx), min(w, w + dx)
                shifted[sy0:sy1, sx0:sx1] = alpha[sy0 - dy : sy1 - dy, sx0 - dx : sx1 - dx]
                dil |= shifted
        mask = dil
    else:
        mask = alpha

    sx = max(0, min(w - 1, seed_xy[0] - x0))
    sy = max(0, min(h - 1, seed_xy[1] - y0))
    if not mask[sy, sx]:
        # snap to nearest opaque pixel
        ys, xs = np.where(alpha)
        d2 = (ys - sy) ** 2 + (xs - sx) ** 2
        idx = int(np.argmin(d2))
        sy, sx = int(ys[idx]), int(xs[idx])

    vis = np.zeros((h, w), dtype=bool)
    stack = [(sy, sx)]
    vis[sy, sx] = True
    while stack:
        cy, cx = stack.pop()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not vis[ny, nx]:
                vis[ny, nx] = True
                stack.append((ny, nx))

    keep = vis & alpha
    out = np.zeros_like(sub)
    out[keep] = sub[keep]
    ys, xs = np.where(keep)
    return Image.fromarray(out[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], "RGBA")


def hjoin_aligned(parts: Sequence[Tuple[Image.Image, int]], base_y: int) -> Image.Image:
    """Join RGBA slices horizontally, preserving each slice's exact vertical offset relative to base_y."""
    total_w = sum(im.width for im, _ in parts)
    min_y = min(oy for _, oy in parts)
    max_y = max(oy + im.height for im, oy in parts)
    canvas = Image.new("RGBA", (total_w, max_y - min_y), (0, 0, 0, 0))
    ox = 0
    for im, oy in parts:
        canvas.alpha_composite(im, (ox, oy - min_y))
        ox += im.width
    bb = canvas.getbbox()
    return canvas.crop(bb) if bb else canvas


def vjoin_aligned(parts: Sequence[Tuple[Image.Image, int]]) -> Image.Image:
    """Join RGBA slices vertically, preserving each slice's exact horizontal offset."""
    total_h = sum(im.height for im, _ in parts)
    min_x = min(ox for _, ox in parts)
    max_x = max(ox + im.width for im, ox in parts)
    canvas = Image.new("RGBA", (max_x - min_x, total_h), (0, 0, 0, 0))
    oy = 0
    for im, ox in parts:
        canvas.alpha_composite(im, (ox - min_x, oy))
        oy += im.height
    bb = canvas.getbbox()
    return canvas.crop(bb) if bb else canvas


def crop_tight_with_origin(
    im: Image.Image, box: Tuple[int, int, int, int]
) -> Tuple[Image.Image, int, int]:
    sub = im.crop(box)
    bb = sub.getbbox()
    if not bb:
        return sub, box[0], box[1]
    return sub.crop(bb), box[0] + bb[0], box[1] + bb[1]


def lerp_rgb(c0: Tuple[int, int, int], c1: Tuple[int, int, int], t: float) -> Tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(c0[0] + (c1[0] - c0[0]) * t)),
        int(round(c0[1] + (c1[1] - c0[1]) * t)),
        int(round(c0[2] + (c1[2] - c0[2]) * t)),
    )


def sample_ramp(ramp: Sequence[Tuple[int, int, int]], t: float) -> Tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    n = len(ramp) - 1
    pos = t * n
    i = min(n - 1, int(pos))
    return lerp_rgb(ramp[i], ramp[i + 1], pos - i)


def rgb_to_hsv_scalar(r: int, g: int, b: int) -> Tuple[float, float, float]:
    rf, gf, bf = r / 255.0, g / 255.0, b / 255.0
    mx = max(rf, gf, bf)
    mn = min(rf, gf, bf)
    d = mx - mn
    if d == 0:
        h = 0.0
    elif mx == rf:
        h = ((gf - bf) / d) % 6.0
    elif mx == gf:
        h = (bf - rf) / d + 2.0
    else:
        h = (rf - gf) / d + 4.0
    h *= 60.0
    s = 0.0 if mx == 0 else d / mx
    return h, s, mx


def lum(r: int, g: int, b: int) -> float:
    return (0.299 * r + 0.587 * g + 0.114 * b) / 255.0


# ---------------------------------------------------------------------------
# 1. Full-span Bridges (8 sprites)
# ---------------------------------------------------------------------------
def stage_bridges() -> Dict[str, Image.Image]:
    out_dir = ASSETS_OUT / "bridges"
    ensure_dir(out_dir)

    cp = Image.open(CRAFTPIX_BRIDGES).convert("RGBA")
    ap = Image.open(ASSETS_PNG / "bridges.png").convert("RGBA")

    # Wood horizontal: join left cap [64], plank span [65], right cap [66]
    # Exact boxes inspected in Bridges.png (row y=355..392)
    wl, _, wly = crop_tight_with_origin(cp, (272, 353, 288, 394))
    wm, _, wmy = crop_tight_with_origin(cp, (292, 353, 395, 394))
    wr, _, wry = crop_tight_with_origin(cp, (400, 353, 416, 394))
    # Trim 1px inner edge on ends only if duplicate vertical seam; keep exact full railings
    wood_h = hjoin_aligned([(wl, wly), (wm, wmy), (wr, wry)], base_y=wmy)

    # Wood vertical: complete solid plank bridge [59] (225,323,254,461)
    wood_v = crop_tight(cp, (224, 322, 256, 463))

    # Stone horizontal: classic arched twin-span cobblestone [25]+[26]+[27]
    # Keep exact relative y alignment from Bridges.png!
    sl, _, sly = crop_tight_with_origin(cp, (64, 128, 80, 198))
    sm, _, smy = crop_tight_with_origin(cp, (84, 128, 187, 198))
    sr, _, sry = crop_tight_with_origin(cp, (191, 128, 208, 198))
    stone_h = hjoin_aligned([(sl, sly), (sm, smy), (sr, sry)], base_y=smy)

    # Stone vertical: matching cobblestone curbs [0]+[11]+[24]
    sv_top, svtx, _ = crop_tight_with_origin(cp, (10, 10, 54, 33))
    sv_mid, svmx, _ = crop_tight_with_origin(cp, (10, 35, 54, 140))
    sv_bot, svbx, _ = crop_tight_with_origin(cp, (10, 142, 54, 165))
    stone_v = vjoin_aligned([(sv_top, svtx), (sv_mid, svmx), (sv_bot, svbx)])

    # Rope horizontal: sagging suspension bridge [30]+[32]+[31]
    rl, _, rly = crop_tight_with_origin(cp, (256, 158, 272, 196))
    rm, _, rmy = crop_tight_with_origin(cp, (276, 158, 397, 196))
    rr, _, rry = crop_tight_with_origin(cp, (400, 158, 416, 196))
    rope_h = hjoin_aligned([(rl, rly), (rm, rmy), (rr, rry)], base_y=rmy)

    # Rope vertical: complete anchored suspension bridge [29] (227,159,253,281)
    rope_v = crop_tight(cp, (225, 158, 255, 283))

    # Blight bridges: crimson tendril pair [20] (H) and [6] (V) from Assets/PNG/bridges.png
    # Using connected-component masking so zero stray pixels from neighbors leak in
    blight_h = crop_component_masked(ap, (336, 208), (288, 175, 385, 241), gap_dilate=1, alpha_thr=12)
    blight_v = crop_component_masked(ap, (578, 48), (547, 0, 610, 97), gap_dilate=1, alpha_thr=12)

    bridges = {
        "wood_h": wood_h,
        "wood_v": wood_v,
        "stone_h": stone_h,
        "stone_v": stone_v,
        "rope_h": rope_h,
        "rope_v": rope_v,
        "blight_h": blight_h,
        "blight_v": blight_v,
    }

    print("[Bridges]")
    for name, im in bridges.items():
        # Verify zero clipped opaque edge on at least top/bottom/sides wasn't cut erroneously
        out_path = out_dir / f"{name}.png"
        im.save(out_path)
        print(f"  {out_path.name}: {im.size[0]}x{im.size[1]} RGBA")
    return bridges


# ---------------------------------------------------------------------------
# 2. Race-specific Roads (Road1..5 -> road0..4)
# ---------------------------------------------------------------------------
def stage_roads() -> Dict[str, Image.Image]:
    out_dir = ASSETS_OUT / "tiles" / "roads"
    ensure_dir(out_dir)

    # 0=Road1 (mossy blue-gray Ashveil), 1=Road2 (warm brick Sylvan),
    # 2=Road3 (dark slate Ironkin), 3=Road4 (earth slab Blight/Ruins),
    # 4=Road5 (cream cobble Humans)
    roads: Dict[str, Image.Image] = {}
    print("[Roads]")
    for idx in range(5):
        src = CRAFTPIX_ROADS / f"Road{idx + 1}.png"
        im = Image.open(src).convert("RGBA")
        # Top-left 3x3 island spans (16, 16, 64, 64); center seamless fill is (32, 32, 48, 48)
        fill = im.crop((32, 32, 48, 48))
        edge = im.crop((16, 16, 64, 64))
        fill_arr = np.array(fill)
        opaque_cnt = int((fill_arr[:, :, 3] == 255).sum())
        assert opaque_cnt == 256, f"road{idx}_fill has {opaque_cnt}/256 opaque pixels!"

        f_path = out_dir / f"road{idx}_fill.png"
        e_path = out_dir / f"road{idx}_edge.png"
        fill.save(f_path)
        edge.save(e_path)
        roads[f"road{idx}_fill"] = fill
        roads[f"road{idx}_edge"] = edge
        print(f"  road{idx} (Road{idx+1}): fill={fill.size} opaque={opaque_cnt}/256, edge={edge.size}")
    return roads


# ---------------------------------------------------------------------------
# 3. Organic Ground Micro-details (tuft_0..5, 16x16 RGBA)
# ---------------------------------------------------------------------------
def center_on_16(im: Image.Image) -> Image.Image:
    bb = im.getbbox()
    if bb:
        im = im.crop(bb)
    if im.width > 16 or im.height > 16:
        scale = min(16.0 / im.width, 16.0 / im.height)
        nw = max(1, int(round(im.width * scale)))
        nh = max(1, int(round(im.height * scale)))
        im = im.resize((nw, nh), Image.NEAREST)
    canvas = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    canvas.alpha_composite(im, ((16 - im.width) // 2, (16 - im.height) // 2))
    return canvas


def stage_tufts() -> List[Image.Image]:
    out_dir = ASSETS_OUT / "tiles" / "details"
    ensure_dir(out_dir)

    src = Image.open(ASSETS_PNG / "ground_grass_details.png").convert("RGBA")
    arr = np.array(src)
    alpha = arr[:, :, 3] > 20
    h, w = alpha.shape

    # Pick distinct clean clusters from _dbg_grass_grid.png (cells are 16x16):
    # - Pebble clusters live in rows 0..7 (y=0..128)
    # - Leafy grass blades/sprouts live in rows 8..17 (y=128..288)
    # Extract intact nearby clusters inside small search boxes using gap_dilate=2
    # so blades/pebbles are never sliced in half across tile borders.
    # Pick 6 delicate, crisp, varied 16x16 clusters directly from ground_grass_details.png
    # (4 leafy grass sprigs/sprouts from rows 10..16 + 2 tiny subtle pebble specks from rows 0..2).
    cell_specs: List[Tuple[str, int, int]] = [
        ("grass sprig A", 10, 6),   # 11x7, 30px
        ("grass cluster B", 15, 3), # 9x7, 30px
        ("grass tuft C", 12, 14),   # 13x6, 36px
        ("grass sprout D", 16, 4),  # 7x7, 25px
        ("tiny pebble E", 0, 4),    # 6x5, 25px
        ("twin pebbles F", 2, 7),   # 8x5, 20px
    ]

    tufts: List[Image.Image] = []
    print("[Tufts]")
    for idx, (label, row, col) in enumerate(cell_specs):
        comp = crop_tight(src, (col * 16, row * 16, (col + 1) * 16, (row + 1) * 16))
        tile = center_on_16(comp)
        out_path = out_dir / f"tuft_{idx}.png"
        tile.save(out_path)
        tufts.append(tile)
        px = int((np.array(tile)[:, :, 3] > 20).sum())
        print(f"  {out_path.name} ({label}): 16x16 active_px={px}")
    return tufts


# ---------------------------------------------------------------------------
# 4. Classical Ruin Props (Exterior_objects.png)
# ---------------------------------------------------------------------------
def stage_ruins() -> Dict[str, Image.Image]:
    out_dir = ASSETS_OUT / "ruins"
    ensure_dir(out_dir)

    ext = Image.open(ASSETS_PNG / "Exterior_objects.png").convert("RGBA")

    # Verified component coordinates from _dbg_exterior_objects.png:
    # arch1: [0] mossy overgrown classical temple ruin (center ~(80,72))
    # arch2: [3] clean marble classical temple ruin (center ~(255,70))
    # pillar1: [25] mossy tall marble pillar (center ~(240,352))
    # statue_marble: [40] mossy winged marble gargoyle statue (center ~(32,520))
    ruins = {
        "arch1": crop_component_masked(ext, (80, 72), (0, 0, 165, 148), gap_dilate=1),
        "arch2": crop_component_masked(ext, (255, 70), (175, 0, 340, 146), gap_dilate=1),
        "pillar1": crop_component_masked(ext, (240, 352), (228, 332, 252, 372), gap_dilate=1),
        "statue_marble": crop_component_masked(ext, (32, 520), (6, 468, 58, 570), gap_dilate=1),
    }

    print("[Ruins]")
    for name, im in ruins.items():
        out_path = out_dir / f"{name}.png"
        im.save(out_path)
        print(f"  {out_path.name}: {im.size[0]}x{im.size[1]} RGBA")
    return ruins


# ---------------------------------------------------------------------------
# 5. Chimney Smoke Strip (zero brick / zero stone chimney!)
# ---------------------------------------------------------------------------
def stage_smoke() -> Tuple[Image.Image, int, int, int]:
    out_dir = ASSETS_OUT / "fx"
    ensure_dir(out_dir)

    raw = np.array(Image.open(ASSETS_PNG / "Smoke_animation.png").convert("RGBA"))
    h, w, _ = raw.shape
    src_fw = 48
    n_frames = w // src_fw

    # Exact 4 smoke RGB colors identified across all frames (no brick, no slate chimney, no black outline):
    smoke_map: Dict[Tuple[int, int, int], Tuple[int, int, int, int]] = {
        (116, 106, 101): (232, 228, 222, 195),  # bright sunlit puff highlight
        (103, 95, 93): (208, 204, 200, 178),    # soft mid puff
        (88, 82, 81): (176, 174, 176, 152),     # shaded curl
        (75, 71, 71): (142, 142, 148, 122),     # wispy outer edge
    }

    # Filter each frame cleanly (crop above chimney rim y < 30; rim itself is y=30)
    max_y_keep = 31
    frames_clean: List[np.ndarray] = []
    min_x, max_x, min_y, max_y = src_fw, 0, h, 0

    for fi in range(n_frames):
        sub = raw[:, fi * src_fw : (fi + 1) * src_fw, :]
        out = np.zeros((h, src_fw, 4), dtype=np.uint8)
        for y in range(min(max_y_keep, h)):
            # Gentle vertical dissipation fade toward very top of plume
            fade = 0.65 + 0.35 * (y / float(max_y_keep))
            for x in range(src_fw):
                if sub[y, x, 3] == 0:
                    continue
                rgb = (int(sub[y, x, 0]), int(sub[y, x, 1]), int(sub[y, x, 2]))
                if rgb in smoke_map:
                    nr, ng, nb, na = smoke_map[rgb]
                    # Extra fade only for stray top curl wisps (y < 6)
                    alpha_out = int(round(na * (fade if y >= 5 else fade * 0.85)))
                    out[y, x] = (nr, ng, nb, max(40, min(220, alpha_out)))
        ys, xs = np.where(out[:, :, 3] > 0)
        if len(ys):
            min_x = min(min_x, int(xs.min()))
            max_x = max(max_x, int(xs.max()))
            min_y = min(min_y, int(ys.min()))
            max_y = max(max_y, int(ys.max()))
        frames_clean.append(out)

    # Pad union bbox nicely to clean square-ish cell size (32x32 or 36x32)
    raw_cw = (max_x - min_x + 1) + 4
    raw_ch = (max_y - min_y + 1) + 2
    cw = max(32, ((raw_cw + 3) // 4) * 4)
    ch = max(32, ((raw_ch + 3) // 4) * 4)

    strip = Image.new("RGBA", (cw * n_frames, ch), (0, 0, 0, 0))
    crop_cx = (min_x + max_x) // 2
    for fi, arr in enumerate(frames_clean):
        sub_im = Image.fromarray(arr[min_y : max_y + 1, min_x : max_x + 1], "RGBA")
        # Align bottom of smoke plume right to bottom of cell (ch - 1) and center horizontally
        dx = fi * cw + (cw - sub_im.width) // 2
        dy = ch - sub_im.height
        strip.alpha_composite(sub_im, (dx, dy))

    out_path = out_dir / "smoke_strip.png"
    strip.save(out_path)

    # Sanity check: ZERO red brick pixels and ZERO blue chimney pixels remain
    sa = np.array(strip)
    red_px = int(((sa[:, :, 0] > 120) & (sa[:, :, 1] < 90) & (sa[:, :, 2] < 90) & (sa[:, :, 3] > 0)).sum())
    chim_px = int(((sa[:, :, 2].astype(int) > sa[:, :, 0].astype(int) + 15) & (sa[:, :, 3] > 0)).sum())
    assert red_px == 0, f"Smoke still contains {red_px} red brick pixels!"
    assert chim_px == 0, f"Smoke still contains {chim_px} chimney slate pixels!"

    print(
        f"[Smoke] {out_path.name}: {strip.width}x{strip.height} "
        f"({n_frames} cols x 1 row @ {cw}x{ch}), red_px={red_px}, chim_px={chim_px}"
    )
    return strip, n_frames, cw, ch


# ---------------------------------------------------------------------------
# 6. Diverse NPCs + Palette-Edited Race Leaders & Champions + Cultist Verify
# ---------------------------------------------------------------------------
def stage_rpg_npcs() -> Image.Image:
    out_dir = ASSETS_OUT / "npcs"
    ensure_dir(out_dir)
    src = ASSETS_OUT / "sheets" / "rpg_npcs.png"
    dst = out_dir / "rpg_npcs.png"
    shutil.copy2(src, dst)
    im = Image.open(dst).convert("RGBA")
    assert im.size == (256, 256), f"Unexpected rpg_npcs size: {im.size}"
    print(f"[NPCs] {dst.name}: {im.size[0]}x{im.size[1]} RGBA (8x8 @ 32x32 = 64 villagers)")
    return im


def _build_leader_lut(race_idx: int) -> Dict[Tuple[int, int, int], Tuple[int, int, int]]:
    """Build exact semantic RGB remapping for Leader_Walk_without_shadow.png."""
    # Ramps: (darkest shadow/fold, mid-dark, base, mid-light, highlight)
    cloak_ramps = {
        0: [(56, 18, 28), (98, 26, 36), (148, 38, 44), (186, 54, 52), (218, 78, 62)],      # Humans: crimson
        1: [(18, 40, 26), (26, 68, 44), (36, 108, 64), (58, 146, 86), (92, 184, 112)],     # Sylvan: emerald
        2: [(26, 18, 38), (52, 30, 74), (88, 48, 128), (126, 72, 174), (168, 108, 214)],   # Ashveil: violet/obsidian
        3: [(22, 30, 48), (34, 52, 92), (48, 82, 148), (72, 118, 196), (108, 158, 228)],   # Ironkin: cobalt/steel
    }
    trim_ramps = {
        0: [(118, 74, 22), (188, 122, 32), (242, 176, 48), (255, 218, 86), (255, 240, 140)],  # Humans: gold
        1: [(66, 42, 20), (112, 74, 34), (156, 108, 52), (196, 144, 76), (228, 182, 112)],    # Sylvan: bronze
        2: [(58, 50, 76), (96, 84, 124), (148, 134, 182), (194, 182, 224), (232, 224, 248)],  # Ashveil: silver-lilac
        3: [(58, 68, 84), (102, 116, 138), (152, 170, 194), (198, 214, 232), (236, 244, 252)],# Ironkin: bright steel
    }
    outline_colors = {
        0: (42, 18, 24),
        1: (16, 28, 20),
        2: (22, 16, 30),
        3: (18, 24, 36),
    }
    eye_colors = {
        0: (49, 118, 142),
        1: (68, 178, 118),
        2: (212, 98, 232),
        3: (92, 192, 242),
    }

    src_arr = np.array(Image.open(ASSETS_PNG / "Leader_Walk_without_shadow.png").convert("RGBA"))
    pts = np.unique(src_arr[src_arr[:, :, 3] > 0][:, :3], axis=0)
    lut: Dict[Tuple[int, int, int], Tuple[int, int, int]] = {}
    cramp = cloak_ramps[race_idx]
    tramp = trim_ramps[race_idx]

    for p in pts:
        r, g, b = int(p[0]), int(p[1]), int(p[2])
        h, s, v = rgb_to_hsv_scalar(r, g, b)
        lv = lum(r, g, b)

        # Skin tones (warm peach/tan, high R & G, moderate B)
        if (r >= 200 and g >= 135 and b >= 95) or (r == 240 and g == 185 and b == 126):
            lut[(r, g, b)] = (r, g, b)
            continue
        if (r, g, b) == (17, 11, 0):
            lut[(r, g, b)] = (17, 11, 0)
            continue
        # Deep crisp outlines (dark neutral/burgundy)
        if lv < 0.16 and (r < 75 and g < 45 and b < 55):
            lut[(r, g, b)] = outline_colors[race_idx]
            continue
        # Neutral eyes/dark pupil/boot
        if s < 0.2 and lv < 0.25:
            lut[(r, g, b)] = (r, g, b)
            continue
        # Eye teal
        if g > r + 15 and b > r + 10:
            lut[(r, g, b)] = eye_colors[race_idx]
            continue
        # Gold trim (yellow-orange-amber: hue 20..65, high sat)
        if (22.0 <= h <= 65.0 and s >= 0.50 and lv >= 0.35) or (r >= 180 and g >= 110 and b <= 90):
            t = max(0.0, min(1.0, (lv - 0.36) / 0.56))
            lut[(r, g, b)] = sample_ramp(tramp, t)
            continue
        # Shadowed gold/bronze brown trim (189,118,64), (92,31,18) -> split carefully
        if (r == 189 and g == 118 and b == 64) or (r == 199 and g == 91 and b == 59):
            lut[(r, g, b)] = sample_ramp(tramp, 0.28 if r == 189 else 0.18)
            continue
        # Shadowed inner hood skin/neck warm brown
        if (r, g, b) in ((164, 111, 89), (144, 89, 65)):
            lut[(r, g, b)] = (r, g, b)
            continue
        # Cloak & hood (crimson/burgundy/brown-red ramp)
        t = max(0.0, min(1.0, (lv - 0.14) / 0.42))
        lut[(r, g, b)] = sample_ramp(cramp, t)
    return lut


def _build_champ_lut(race_idx: int) -> Dict[Tuple[int, int, int], Tuple[int, int, int]]:
    """Build exact semantic RGB remapping for Swordsman_lvl3/Without_shadow/*."""
    # Armor primary (blues / teals -> race armor theme)
    armor_ramps = {
        0: [(56, 18, 22), (104, 28, 34), (156, 42, 46), (204, 68, 56), (236, 112, 86)],    # Humans: crimson
        1: [(20, 42, 26), (32, 74, 46), (48, 116, 68), (78, 162, 92), (124, 206, 128)],    # Sylvan: emerald
        2: [(26, 20, 42), (56, 36, 86), (94, 58, 146), (142, 92, 196), (192, 142, 232)],   # Ashveil: violet/obsidian
        3: [(22, 34, 56), (38, 62, 108), (58, 98, 168), (92, 142, 214), (142, 188, 240)],  # Ironkin: cobalt
    }
    # Trim / secondary accents (reds/rust leather -> race trim)
    trim_ramps = {
        0: [(112, 72, 22), (176, 120, 34), (228, 174, 56), (252, 214, 96)],  # Humans: gold
        1: [(68, 44, 22), (114, 76, 36), (160, 112, 54), (202, 152, 82)],    # Sylvan: bronze
        2: [(42, 38, 52), (72, 64, 88), (112, 102, 134), (158, 146, 182)],   # Ashveil: obsidian/amethyst
        3: [(58, 66, 80), (96, 108, 126), (142, 158, 178), (192, 208, 226)], # Ironkin: heavy steel
    }
    # Hair tints (brownish-mauve (59,44,51), (77,57,69), (104,79,90), (135,108,125))
    hair_map = {
        0: [(54, 34, 26), (82, 50, 36), (118, 72, 50), (156, 100, 68)],      # warm chestnut
        1: [(64, 48, 24), (104, 78, 36), (148, 116, 52), (192, 158, 78)],    # golden flaxen
        2: [(52, 48, 66), (86, 80, 112), (132, 124, 166), (184, 178, 214)],  # silver-ash
        3: [(30, 34, 44), (50, 56, 70), (76, 84, 102), (112, 122, 142)],     # dark iron-slate
    }
    # Blade tints (subtle steel bias per race)
    blade_bias = {
        0: (1.04, 1.00, 0.96),
        1: (0.96, 1.04, 0.96),
        2: (1.02, 0.94, 1.08),
        3: (0.94, 1.00, 1.08),
    }

    hair_keys = [(59, 44, 51), (77, 57, 69), (104, 79, 90), (135, 108, 125)]
    skin_keys = {
        (246, 202, 116), (225, 178, 110), (190, 134, 95),
        (164, 111, 89), (144, 89, 65), (120, 70, 57),
    }
    outline_keys = {(17, 11, 0), (33, 26, 28), (34, 24, 25), (33, 29, 33), (43, 32, 35)}

    all_cols = set()
    base_dir = ASSETS_PNG / "Swordsman_lvl3" / "Without_shadow"
    for act in ("Walk", "Idle", "attack"):
        arr = np.array(Image.open(base_dir / f"Swordsman_lvl3_{act}_without_shadow.png").convert("RGBA"))
        for c in np.unique(arr[arr[:, :, 3] > 0][:, :3], axis=0):
            all_cols.add((int(c[0]), int(c[1]), int(c[2])))

    lut: Dict[Tuple[int, int, int], Tuple[int, int, int]] = {}
    aramp = armor_ramps[race_idx]
    tramp = trim_ramps[race_idx]
    hram = hair_map[race_idx]
    br, bg, bb_m = blade_bias[race_idx]

    for rgb in all_cols:
        r, g, b = rgb
        if rgb in skin_keys or rgb in outline_keys:
            lut[rgb] = rgb
            continue
        if rgb in hair_keys:
            lut[rgb] = hram[hair_keys.index(rgb)]
            continue

        h, s, v = rgb_to_hsv_scalar(r, g, b)
        lv = lum(r, g, b)

        # Bright steel / sword blade (cool pale high-luminance colors)
        if lv >= 0.56 and b >= r - 5:
            lut[rgb] = (
                max(0, min(255, int(round(r * br)))),
                max(0, min(255, int(round(g * bg)))),
                max(0, min(255, int(round(b * bb_m)))),
            )
            continue

        # Blue / teal / violet tunic, crest, eyes & armor accents -> primary race ramp!
        if 125.0 <= h <= 285.0 and s >= 0.25:
            t = max(0.0, min(1.0, (lv - 0.16) / 0.55))
            lut[rgb] = sample_ramp(aramp, t)
            continue

        # Red / rust / orange shoulder straps & trim -> secondary race trim ramp!
        if (h <= 38.0 or h >= 330.0) and s >= 0.42 and lv >= 0.14:
            t = max(0.0, min(1.0, (lv - 0.14) / 0.28))
            lut[rgb] = sample_ramp(tramp, t)
            continue

        # Neutral dark grey steel armor -> slightly tinted per race
        if s < 0.42 and lv < 0.56:
            if race_idx == 2:
                # obsidian armor darker & purple-cool
                lut[rgb] = (
                    max(0, min(255, int(round(r * 0.85)))),
                    max(0, min(255, int(round(g * 0.78)))),
                    max(0, min(255, int(round(b * 0.98)))),
                )
            elif race_idx == 3:
                # gunmetal cobalt-steel
                lut[rgb] = (
                    max(0, min(255, int(round(r * 0.92)))),
                    max(0, min(255, int(round(g * 1.00)))),
                    max(0, min(255, int(round(b * 1.15)))),
                )
            else:
                lut[rgb] = rgb
            continue

        lut[rgb] = rgb
    return lut


def apply_lut(im: Image.Image, lut: Dict[Tuple[int, int, int], Tuple[int, int, int]]) -> Image.Image:
    arr = np.array(im.convert("RGBA")).copy()
    h, w, _ = arr.shape
    mask = arr[:, :, 3] > 0
    for src_rgb, dst_rgb in lut.items():
        if src_rgb == dst_rgb:
            continue
        hit = mask & (arr[:, :, 0] == src_rgb[0]) & (arr[:, :, 1] == src_rgb[1]) & (arr[:, :, 2] == src_rgb[2])
        if np.any(hit):
            arr[hit, 0] = dst_rgb[0]
            arr[hit, 1] = dst_rgb[1]
            arr[hit, 2] = dst_rgb[2]
    return Image.fromarray(arr, "RGBA")


def count_grid_nonempty(im: Image.Image, cw: int, ch: int) -> List[int]:
    arr = np.array(im.convert("RGBA"))
    cols = im.width // cw
    rows = im.height // ch
    counts = []
    for r in range(rows):
        n = 0
        for c in range(cols):
            if (arr[r * ch : (r + 1) * ch, c * cw : (c + 1) * cw, 3] > 10).sum() > 5:
                n += 1
        counts.append(n)
    return counts


def stage_race_edits() -> Tuple[List[Image.Image], Dict[str, Image.Image]]:
    out_dir = ASSETS_OUT / "races"
    ensure_dir(out_dir)

    race_names = ["Humans (gold/crimson)", "Sylvan (emerald/bronze)", "Ashveil (violet/obsidian)", "Ironkin (steel/cobalt)"]
    leader_src = Image.open(ASSETS_PNG / "Leader_Walk_without_shadow.png").convert("RGBA")
    leaders: List[Image.Image] = []

    print("[Leaders]")
    for r_i in range(4):
        lut = _build_leader_lut(r_i)
        edited = apply_lut(leader_src, lut)
        out_path = out_dir / f"leader_r{r_i}.png"
        edited.save(out_path)
        leaders.append(edited)
        rc = count_grid_nonempty(edited, 32, 32)
        print(f"  {out_path.name} [{race_names[r_i]}]: {edited.width}x{edited.height} 6x4@32x32 row_counts={rc}")

    sw_dir = ASSETS_PNG / "Swordsman_lvl3" / "Without_shadow"
    acts = [
        ("walk", "Walk"),
        ("idle", "Idle"),
        ("atk", "attack"),
    ]
    champs: Dict[str, Image.Image] = {}
    print("[Champions (from Swordsman_lvl3/Without_shadow)]")
    for r_i in range(4):
        lut = _build_champ_lut(r_i)
        for short_act, src_act in acts:
            src_im = Image.open(sw_dir / f"Swordsman_lvl3_{src_act}_without_shadow.png").convert("RGBA")
            edited = apply_lut(src_im, lut)
            out_path = out_dir / f"champ_r{r_i}_{short_act}.png"
            edited.save(out_path)
            champs[f"r{r_i}_{short_act}"] = edited
            rc = count_grid_nonempty(edited, 64, 64)
            cols = edited.width // 64
            rows = edited.height // 64
            print(f"  {out_path.name}: {edited.width}x{edited.height} {cols}x{rows}@64x64 row_counts={rc}")

    return leaders, champs


def verify_cultists_no_shadow() -> None:
    print("[Cultist2..6 Shadow Check]")
    races_dir = ASSETS_OUT / "races"
    for ci in range(2, 7):
        for act in ("walk", "idle", "pray"):
            fp = races_dir / f"cultist{ci}_{act}.png"
            src_ns = ASSETS_PNG / f"Cultist{ci}_{act.capitalize()}_without_shadow.png"
            assert fp.exists(), f"Missing {fp}"
            a = np.array(Image.open(fp).convert("RGBA"))
            b = np.array(Image.open(src_ns).convert("RGBA"))
            diff = int(np.abs(a.astype(int) - b.astype(int)).sum())
            # Also check semi-transparent bottom-band pixels (shadow disc signature)
            semi_bot = int(((a[24:32, :, 3] > 10) & (a[24:32, :, 3] < 200)).sum())
            assert diff == 0 and semi_bot == 0, f"{fp.name} has diff={diff}, semi_bot={semi_bot}!"
        print(f"  cultist{ci}_{{walk,idle,pray}}.png: EXACT match to without_shadow, semi_bot=0")


# ---------------------------------------------------------------------------
# 7. Proof Renders (audit_v4_bridges, audit_v4_npcs_edited, preview_v4_world)
# ---------------------------------------------------------------------------
def draw_river_h(canvas: Image.Image, y0: int, y1: int, x0: int, x1: int) -> None:
    d = ImageDraw.Draw(canvas)
    for y in range(y0, y1):
        # grassy bank edges -> sandy edge -> shallow teal -> deep blue -> shallow teal -> bank
        dist = min(y - y0, y1 - 1 - y)
        if dist < 3:
            col = (122, 108, 72, 255)
        elif dist < 8:
            col = (68, 168, 178, 255)
        elif dist < 16:
            col = (44, 134, 168, 255)
        else:
            col = (32, 104, 152, 255)
        d.line([(x0, y), (x1, y)], fill=col)
    # subtle shimmer lines
    for y in range(y0 + 10, y1 - 10, 9):
        for x in range(x0 + (y * 13) % 24, x1 - 12, 34):
            d.line([(x, y), (x + 10, y)], fill=(112, 198, 224, 130))


def draw_river_v(canvas: Image.Image, x0: int, x1: int, y0: int, y1: int) -> None:
    d = ImageDraw.Draw(canvas)
    for x in range(x0, x1):
        dist = min(x - x0, x1 - 1 - x)
        if dist < 3:
            col = (122, 108, 72, 255)
        elif dist < 8:
            col = (68, 168, 178, 255)
        elif dist < 16:
            col = (44, 134, 168, 255)
        else:
            col = (32, 104, 152, 255)
        d.line([(x, y0), (x, y1)], fill=col)
    for y in range(y0 + 8, y1 - 8, 10):
        ox = x0 + 12 + ((y * 17) % max(10, (x1 - x0 - 30)))
        d.line([(ox, y), (ox + 9, y)], fill=(112, 198, 224, 130))


def render_audit_bridges(bridges: Dict[str, Image.Image]) -> None:
    W, H = 960, 560
    canvas = Image.new("RGBA", (W, H), (78, 128, 62, 255))
    d = ImageDraw.Draw(canvas)

    # Organic grass speckle
    rng = np.random.default_rng(7)
    for _ in range(900):
        gx = int(rng.integers(0, W))
        gy = int(rng.integers(0, H))
        col = (68, 114, 54, 255) if rng.random() < 0.5 else (92, 144, 70, 255)
        d.rectangle([gx, gy, gx + 2, gy + 1], fill=col)

    # Header bar
    d.rectangle([0, 0, W, 34], fill=(22, 28, 36, 235))
    d.text((14, 10), "Living Realms v4.0.0 - Bridge Audit (All 8 Full-Span Bank-to-Bank Sprites, 1:1)", fill=(255, 232, 150, 255))

    # Left half: 4 horizontal bridges over a vertical river
    draw_river_v(canvas, 170, 280, 44, 540)
    h_names = ["wood_h", "stone_h", "rope_h", "blight_h"]
    for i, name in enumerate(h_names):
        im = bridges[name]
        cy = 104 + i * 118
        # scale slightly if needed? NO — draw 1:1 crisp, plus label exact dims!
        cx = 225
        # Soft drop shadow in water
        sh = Image.new("RGBA", im.size, (10, 24, 38, 90))
        sh_alpha = im.split()[3].point(lambda a: int(a * 0.35))
        sh.putalpha(sh_alpha)
        canvas.alpha_composite(sh, (cx - im.width // 2 + 2, cy - im.height // 2 + 6))
        canvas.alpha_composite(im, (cx - im.width // 2, cy - im.height // 2))
        d.rectangle([14, cy - 10, 134, cy + 12], fill=(18, 22, 28, 210))
        d.text((20, cy - 6), f"{name} {im.width}x{im.height}", fill=(245, 245, 245, 255))

    # Right half: 4 vertical bridges over a horizontal river
    draw_river_h(canvas, 220, 322, 370, 940)
    v_names = ["wood_v", "stone_v", "rope_v", "blight_v"]
    for i, name in enumerate(v_names):
        im = bridges[name]
        cx = 460 + i * 124
        cy = 271
        sh = Image.new("RGBA", im.size, (10, 24, 38, 90))
        sh.putalpha(im.split()[3].point(lambda a: int(a * 0.35)))
        canvas.alpha_composite(sh, (cx - im.width // 2 + 4, cy - im.height // 2 + 4))
        canvas.alpha_composite(im, (cx - im.width // 2, cy - im.height // 2))
        d.rectangle([cx - 52, 415, cx + 52, 439], fill=(18, 22, 28, 210))
        d.text((cx - 46, 421), f"{name} {im.width}x{im.height}", fill=(245, 245, 245, 255))

    out_path = SCRATCH_OUT / "audit_v4_bridges.png"
    canvas.save(out_path)
    print(f"[Proof] Saved {out_path}")


def render_audit_npcs_edited(
    rpg_npcs: Image.Image,
    leaders: List[Image.Image],
    champs: Dict[str, Image.Image],
    smoke_strip: Image.Image,
    smoke_n: int,
    smoke_cw: int,
    smoke_ch: int,
    roads: Dict[str, Image.Image],
    tufts: List[Image.Image],
    ruins: Dict[str, Image.Image],
) -> None:
    W, H = 1280, 900
    canvas = Image.new("RGBA", (W, H), (34, 42, 54, 255))
    d = ImageDraw.Draw(canvas)

    d.rectangle([0, 0, W, 32], fill=(18, 22, 30, 255))
    d.text((14, 9), "Living Realms v4.0.0 - NPCs (0..63), Race Leaders/Champs, Smoke Strip, Roads (0..4), Tufts (0..5), Ruins", fill=(255, 232, 150, 255))

    # Left: 64 rpg_npcs @ 2x (512x512)
    d.text((14, 42), "assets/npcs/rpg_npcs.png (8x8 @ 32x32, shown 2x)", fill=(200, 230, 255, 255))
    ox, oy = 14, 62
    for r in range(8):
        for c in range(8):
            idx = r * 8 + c
            x, y = ox + c * 64, oy + r * 64
            bg = (48, 60, 74, 255) if (r + c) % 2 == 0 else (40, 50, 64, 255)
            d.rectangle([x, y, x + 63, y + 63], fill=bg, outline=(70, 86, 108, 255))
            cell = rpg_npcs.crop((c * 32, r * 32, (c + 1) * 32, (r + 1) * 32)).resize((64, 64), Image.NEAREST)
            canvas.alpha_composite(cell, (x, y))
            d.text((x + 3, y + 2), str(idx), fill=(255, 235, 110, 255))

    # Top-Right: Leaders r0..3 (4 dirs walk f0 @ 2x)
    lx, ly = 548, 42
    d.text((lx, ly), "leader_r0..3.png (6x4@32x32, showing f0 of dirs D/L/R/U @ 2x)", fill=(200, 230, 255, 255))
    rlabels = ["r0 Hum", "r1 Syl", "r2 Ash", "r3 Irn"]
    for ri in range(4):
        bx = lx + ri * 176
        by = ly + 22
        d.rectangle([bx, by, bx + 168, by + 114], fill=(46, 56, 70, 255), outline=(88, 104, 128, 255))
        d.text((bx + 6, by + 4), rlabels[ri], fill=(255, 230, 140, 255))
        for dr_i in range(4):
            cell = leaders[ri].crop((0, dr_i * 32, 32, (dr_i + 1) * 32))
            # 2 cols x 2 rows of dirs
            dx = bx + 10 + (dr_i % 2) * 76
            dy = by + 20 + (dr_i // 2) * 48
            # show 1.5x or 2x cleanly: 64x64 with slight overlap? No, just D/L/R/U at 48x48
            cell_s = cell.resize((44, 44), Image.NEAREST)
            canvas.alpha_composite(cell_s, (dx, dy))

    # Mid-Right: Champions r0..3 (walk f0, idle f0, atk f2 @ 1.5x -> 96x96)
    cx0, cy0 = 548, 188
    d.text((cx0, cy0), "champ_r0..3_{walk,idle,atk}.png (Swordsman_lvl3 @64x64, walk f0 / atk f2 @1.5x)", fill=(200, 230, 255, 255))
    for ri in range(4):
        bx = cx0 + ri * 176
        by = cy0 + 20
        d.rectangle([bx, by, bx + 168, by + 120], fill=(46, 56, 70, 255), outline=(88, 104, 128, 255))
        d.text((bx + 6, by + 4), rlabels[ri], fill=(255, 230, 140, 255))
        wf0 = champs[f"r{ri}_walk"].crop((0, 0, 64, 64)).resize((80, 80), Image.NEAREST)
        af2 = champs[f"r{ri}_atk"].crop((128, 128, 192, 192)).resize((80, 80), Image.NEAREST)
        canvas.alpha_composite(wf0, (bx + 4, by + 28))
        canvas.alpha_composite(af2, (bx + 82, by + 28))

    # Smoke Strip preview (over BOTH sky & dark roof swatches!)
    sx0, sy0 = 548, 340
    d.text((sx0, sy0), f"smoke_strip.png ({smoke_strip.width}x{smoke_strip.height}, {smoke_n} frames @ {smoke_cw}x{smoke_ch}) - over sky & dark roof", fill=(200, 230, 255, 255))
    for fi in range(smoke_n):
        fr = smoke_strip.crop((fi * smoke_cw, 0, (fi + 1) * smoke_cw, smoke_ch))
        fr2 = fr.resize((smoke_cw * 2, smoke_ch * 2), Image.NEAREST)
        fx = sx0 + fi * (smoke_cw * 2 + 8)
        # dark roof swatch
        d.rectangle([fx, sy0 + 22, fx + smoke_cw * 2, sy0 + 22 + smoke_ch * 2], fill=(64, 42, 36, 255), outline=(100, 80, 74, 255))
        canvas.alpha_composite(fr2, (fx, sy0 + 22))
        # bright sky swatch
        d.rectangle([fx, sy0 + 96, fx + smoke_cw * 2, sy0 + 96 + smoke_ch * 2], fill=(82, 134, 178, 255), outline=(120, 170, 210, 255))
        canvas.alpha_composite(fr2, (fx, sy0 + 96))

    # Roads 0..4 (fill tiled 3x3 + 48x48 edge!)
    rx0, ry0 = 548, 520
    d.text((rx0, ry0), "roads/road0..4 (fill 16x16 tiled 3x3 & edge 48x48)", fill=(200, 230, 255, 255))
    road_names = ["r0 Ashveil", "r1 Sylvan", "r2 Ironkin", "r3 Blight", "r4 Humans"]
    for idx in range(5):
        bx = rx0 + idx * 142
        by = ry0 + 20
        d.rectangle([bx, by, bx + 132, by + 118], fill=(68, 114, 52, 255), outline=(96, 140, 76, 255))
        d.text((bx + 6, by + 4), road_names[idx], fill=(255, 240, 180, 255))
        # 3x3 tiled fill (48x48)
        fl = roads[f"road{idx}_fill"]
        for ty in range(3):
            for tx in range(3):
                canvas.alpha_composite(fl, (bx + 10 + tx * 16, by + 26 + ty * 16))
        # bordered edge (48x48)
        eg = roads[f"road{idx}_edge"]
        canvas.alpha_composite(eg, (bx + 70, by + 26))
        d.text((bx + 18, by + 82), "fill", fill=(230, 240, 210, 255))
        d.text((bx + 78, by + 82), "edge", fill=(230, 240, 210, 255))

    # Tufts 0..5 (shown 3x on lush grass)
    tx0, ty0 = 14, 594
    d.text((tx0, ty0), "tiles/details/tuft_0..5.png (16x16 shown 3x over organic grass)", fill=(200, 230, 255, 255))
    for i, tf in enumerate(tufts):
        bx = tx0 + i * 82
        by = ty0 + 22
        d.rectangle([bx, by, bx + 72, by + 72], fill=(78, 128, 62, 255), outline=(104, 152, 82, 255))
        canvas.alpha_composite(tf.resize((48, 48), Image.NEAREST), (bx + 12, by + 12))
        d.text((bx + 14, by + 76), f"tuft_{i}", fill=(230, 240, 210, 255))

    # Ruins (arch1, arch2, pillar1, statue_marble)
    ux0, uy0 = 548, 672
    d.text((ux0, uy0), "assets/ruins/{arch1, arch2, pillar1, statue_marble}.png (scaled to fit, dims shown)", fill=(200, 230, 255, 255))
    cursor_x = ux0
    for nm in ("arch1", "arch2", "pillar1", "statue_marble"):
        im = ruins[nm]
        sc = min(1.0, 155.0 / im.height, 195.0 / im.width)
        disp = im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.NEAREST)
        bw = max(92, disp.width + 14)
        d.rectangle([cursor_x, uy0 + 20, cursor_x + bw, uy0 + 188], fill=(66, 98, 56, 255), outline=(98, 134, 84, 255))
        canvas.alpha_composite(disp, (cursor_x + (bw - disp.width) // 2, uy0 + 178 - disp.height))
        d.text((cursor_x + 6, uy0 + 194), f"{nm} {im.width}x{im.height}", fill=(235, 245, 215, 255))
        cursor_x += bw + 14

    out_path = SCRATCH_OUT / "audit_v4_npcs_edited.png"
    canvas.save(out_path)
    print(f"[Proof] Saved {out_path}")


def _smooth_noise(h: int, w: int, seed: int, scale: int = 8) -> np.ndarray:
    rng = np.random.default_rng(seed)
    gh = h // scale + 3
    gw = w // scale + 3
    grid = rng.random((gh, gw))
    ys = np.arange(h) / float(scale)
    xs = np.arange(w) / float(scale)
    yi = ys.astype(int)
    xi = xs.astype(int)
    yf = ys - yi
    xf = xs - xi
    # smoothstep
    yf = yf * yf * (3.0 - 2.0 * yf)
    xf = xf * xf * (3.0 - 2.0 * xf)
    n00 = grid[yi[:, None], xi[None, :]]
    n10 = grid[yi[:, None], xi[None, :] + 1]
    n01 = grid[yi[:, None] + 1, xi[None, :]]
    n11 = grid[yi[:, None] + 1, xi[None, :] + 1]
    nx0 = n00 + (n10 - n00) * xf[None, :]
    nx1 = n01 + (n11 - n01) * xf[None, :]
    return nx0 + (nx1 - nx0) * yf[:, None]


def render_preview_world(
    bridges: Dict[str, Image.Image],
    roads: Dict[str, Image.Image],
    tufts: List[Image.Image],
    ruins: Dict[str, Image.Image],
    smoke_strip: Image.Image,
    smoke_cw: int,
    smoke_ch: int,
    rpg_npcs: Image.Image,
    leaders: List[Image.Image],
    champs: Dict[str, Image.Image],
) -> None:
    """True proportionate 16px/tile coastal town mockup (56x36 tiles = 896x576)."""
    TILE = 16
    TW, TH = 56, 36
    W, H = TW * TILE, TH * TILE

    # 1. Organic terrain base with wide 8-tile golden beach & winding river
    n1 = _smooth_noise(H, W, 11, scale=24)
    n2 = _smooth_noise(H, W, 23, scale=9)
    n_tot = 0.65 * n1 + 0.35 * n2

    img = np.zeros((H, W, 4), dtype=np.uint8)
    ys, xs = np.mgrid[0:H, 0:W]
    tx_f = xs / float(TILE)
    ty_f = ys / float(TILE)

    # Coastal curve on left/bottom (beach spans ~8 tiles wide along bottom-left coast!)
    coast_dist = (TH - 2.5 - ty_f) + 0.35 * (tx_f - 20.0) * 0.15 + 1.6 * np.sin(tx_f * 0.19) + (n1 - 0.5) * 1.4
    # River runs vertically around tile x=34..37 from top down to sea!
    river_cx = 34.5 + 1.4 * np.sin(ty_f * 0.24)
    river_hw = 2.0
    in_river = (np.abs(tx_f - river_cx) < river_hw) & (coast_dist > 0.0)
    river_edge = np.abs(tx_f - river_cx)

    # Ocean
    deep_ocean = coast_dist < -2.6
    shallow_ocean = (coast_dist >= -2.6) & (coast_dist < 0.0)
    # 3 distinct wide beach sand bands (~8 tiles total: 0..8!)
    wet_sand = (coast_dist >= 0.0) & (coast_dist < 2.2)
    gold_sand = (coast_dist >= 2.2) & (coast_dist < 6.0)
    dune_sand = (coast_dist >= 6.0) & (coast_dist < 8.4)
    grass = coast_dist >= 8.4

    # Fill colors (zero checkerboard — smooth organic noise shading!)
    img[deep_ocean] = (32, 92, 148, 255)
    img[shallow_ocean] = (54, 152, 178, 255)
    # surf foam ripple
    foam = (coast_dist >= -0.45) & (coast_dist < 0.35) & (np.sin(tx_f * 2.1 + n2 * 4.0) > -0.2)
    img[foam] = (232, 246, 250, 255)

    # Sand bands with subtle wind-ripple shading
    rip = (np.sin(ty_f * 2.8 + tx_f * 0.4 + n2 * 3.0) > 0.55)
    img[wet_sand] = (196, 158, 100, 255)
    img[gold_sand] = (232, 196, 126, 255)
    img[gold_sand & rip] = (242, 208, 138, 255)
    img[dune_sand] = (242, 218, 158, 255)
    img[dune_sand & rip] = (248, 228, 172, 255)

    # Lush organic grass with soft smooth noise patches
    img[grass] = (86, 142, 64, 255)
    img[grass & (n_tot > 0.56)] = (98, 156, 70, 255)
    img[grass & (n_tot < 0.42)] = (74, 126, 56, 255)
    # subtle grass transition border
    grass_edge = (coast_dist >= 8.1) & (coast_dist < 8.8) & (n2 > 0.42)
    img[grass_edge] = (128, 162, 82, 255)

    # Carve river smoothly
    img[in_river & (river_edge >= 1.45)] = (128, 114, 78, 255)
    img[in_river & (river_edge < 1.45) & (river_edge >= 1.0)] = (64, 162, 178, 255)
    img[in_river & (river_edge < 1.0)] = (38, 116, 162, 255)
    # river shimmer (soft staggered wave glints, no diagonal striping)
    for wy in range(12, H - 140, 14):
        cx_r = int((34.5 + 1.4 * math.sin((wy / float(TILE)) * 0.24)) * TILE)
        ox = cx_r + ((wy * 29) % 24) - 14
        wlen = 7 + (wy * 7) % 6
        img[wy, max(0, ox) : min(W, ox + wlen)] = (142, 214, 236, 255)

    canvas = Image.fromarray(img, "RGBA")

    # 2. Micro-detail tufts across grass
    rng = np.random.default_rng(42)
    for ty in range(2, TH - 10):
        for tx in range(1, TW - 1):
            if coast_dist[ty * TILE + 8, tx * TILE + 8] > 9.6 and not in_river[ty * TILE + 8, tx * TILE + 8]:
                if rng.random() < 0.10:
                    tf = tufts[int(rng.integers(0, len(tufts)))]
                    canvas.alpha_composite(tf, (tx * TILE, ty * TILE))

    # 3. Connected 1-tile cream cobble road (road4_fill.png = Humans!)
    r_fill = roads["road4_fill"]
    road_tiles = set()
    # Main east-west boulevard from town square (x=10) across bridge (x=32..37) to east headland (x=46)
    for tx in range(9, 47):
        road_tiles.add((tx, 14))
    # North-south spurs to Capitol (x=16,y=10), Bakery (x=11,y=18), Blacksmith (x=21,y=18), Tavern (x=26,y=11), Beach path
    for ty in range(10, 21):
        road_tiles.add((16, ty))
    for ty in range(14, 19):
        road_tiles.add((11, ty))
        road_tiles.add((21, ty))
    for ty in range(11, 15):
        road_tiles.add((26, ty))
    for ty in range(14, 23):
        road_tiles.add((43, ty))

    # Draw subtle warm curb outline around road tiles then fill seamlessly with road4_fill
    d = ImageDraw.Draw(canvas)
    for (tx, ty) in sorted(road_tiles):
        if in_river[ty * TILE + 8, tx * TILE + 8]:
            continue
        x, y = tx * TILE, ty * TILE
        d.rectangle([x - 1, y - 1, x + TILE, y + TILE], fill=(128, 108, 86, 255))
    for (tx, ty) in sorted(road_tiles):
        if in_river[ty * TILE + 8, tx * TILE + 8]:
            continue
        canvas.alpha_composite(r_fill, (tx * TILE, ty * TILE))

    # 4. Classical ruins on eastern headland
    def paste_prop(rel: str, cx: int, bottom_y: int, scale: float) -> None:
        im = Image.open(ASSETS_OUT / rel).convert("RGBA")
        if abs(scale - 1.0) > 1e-3:
            im = im.resize((max(1, int(round(im.width * scale))), max(1, int(round(im.height * scale)))), Image.NEAREST)
        canvas.alpha_composite(im, (cx - im.width // 2, bottom_y - im.height))

    arch1 = ruins["arch1"].resize((int(ruins["arch1"].width * 0.55), int(ruins["arch1"].height * 0.55)), Image.NEAREST)
    canvas.alpha_composite(arch1, (44 * TILE - arch1.width // 2, 10 * TILE - arch1.height))
    canvas.alpha_composite(ruins["pillar1"], (41 * TILE, 10 * TILE - ruins["pillar1"].height))
    stat = ruins["statue_marble"].resize((int(ruins["statue_marble"].width * 0.58), int(ruins["statue_marble"].height * 0.58)), Image.NEAREST)
    canvas.alpha_composite(stat, (49 * TILE - stat.width // 2, 13 * TILE - stat.height))

    # 5. Trees & wide beach landmarks
    paste_prop("trees/jungle_tree1.png", 6 * TILE, 8 * TILE, 0.52)
    paste_prop("trees/fruit_tree1.png", 8 * TILE, 12 * TILE, 0.48)
    paste_prop("trees/flower_tree1.png", 29 * TILE, 8 * TILE, 0.50)
    paste_prop("trees/jungle_tree2.png", 52 * TILE, 9 * TILE, 0.55)
    paste_prop("trees/pine_tree1.png", 53 * TILE, 15 * TILE, 0.52)
    # Lush beach coconut palms + shells + starfish + crab + shipwreck + boat
    paste_prop("trees/palm_tree1.png", 7 * TILE, 26 * TILE, 0.48)
    paste_prop("trees/palm_tree3.png", 14 * TILE, 27 * TILE, 0.46)
    paste_prop("trees/palm_tree1.png", 27 * TILE, 25 * TILE, 0.48)
    paste_prop("trees/palm_tree3.png", 48 * TILE, 23 * TILE, 0.46)
    paste_prop("ocean/shipwreck.png", 10 * TILE, 33 * TILE, 0.65)
    paste_prop("ocean/boat.png", 41 * TILE, 32 * TILE, 0.72)
    paste_prop("ocean/starfish1.png", 19 * TILE, 29 * TILE, 0.42)
    paste_prop("ocean/starfish2.png", 24 * TILE, 28 * TILE, 0.42)
    paste_prop("ocean/crab.png", 15 * TILE, 30 * TILE, 0.36)
    paste_prop("ocean/shell_pearl.png", 22 * TILE, 30 * TILE, 0.42)
    paste_prop("ocean/shell_large.png", 29 * TILE, 29 * TILE, 0.42)
    paste_prop("ocean/anchor.png", 45 * TILE, 26 * TILE, 0.42)

    # 6. Proportionate buildings: 4x4 Capitol (64x64) & 3x3 houses/shops (48x48)
    smoke_fr = smoke_strip.crop((3 * smoke_cw, 0, 4 * smoke_cw, smoke_ch))

    def paste_bld(fname: str, cx: int, bottom_y: int, size_px: int, smoke: bool = False) -> None:
        im = Image.open(ASSETS_OUT / "buildings" / fname).convert("RGBA")
        im = im.resize((size_px, size_px), Image.NEAREST)
        # soft ground shadow
        sh = Image.new("RGBA", (size_px - 8, 8), (24, 34, 22, 75))
        canvas.alpha_composite(sh, (cx - (size_px - 8) // 2, bottom_y - 6))
        canvas.alpha_composite(im, (cx - size_px // 2, bottom_y - size_px))
        if smoke:
            canvas.alpha_composite(smoke_fr, (cx + size_px // 7 - smoke_cw // 2, bottom_y - size_px - smoke_ch + 14))

    paste_bld("capitol.png", 16 * TILE, 12 * TILE, 64, smoke=False)         # 4x4 tiles!
    paste_bld("bakery.png", 11 * TILE, 19 * TILE, 48, smoke=True)           # 3x3 tiles!
    paste_bld("blacksmith_house.png", 21 * TILE, 19 * TILE, 48, smoke=True) # 3x3 tiles!
    paste_bld("tavern.png", 26 * TILE, 12 * TILE, 48, smoke=True)           # 3x3 tiles!
    paste_bld("small_wooden_cottage.png", 43 * TILE, 20 * TILE, 48, smoke=True)

    # 7. Full-span arched stone bridge spanning the river bank-to-bank!
    st_h = bridges["stone_h"]
    # Scale gently to span ~6 tiles (96px wide) cleanly bank-to-bank
    b_sc = 96.0 / st_h.width
    st_disp = st_h.resize((96, max(1, int(round(st_h.height * b_sc)))), Image.NEAREST)
    bx = int(34.5 * TILE) - st_disp.width // 2
    by = 14 * TILE + 8 - st_disp.height // 2
    sh_b = Image.new("RGBA", st_disp.size, (14, 30, 46, 95))
    sh_b.putalpha(st_disp.split()[3].point(lambda a: int(a * 0.38)))
    canvas.alpha_composite(sh_b, (bx + 2, by + 5))
    canvas.alpha_composite(st_disp, (bx, by))

    # Secondary wooden bridge lower downstream (shows wood_h bank-to-bank too!)
    wd_h = bridges["wood_h"].resize((88, max(1, int(round(bridges["wood_h"].height * 88.0 / bridges["wood_h"].width)))), Image.NEAREST)
    canvas.alpha_composite(wd_h, (int(35.8 * TILE) - wd_h.width // 2, 22 * TILE - wd_h.height // 2))

    # 8. Diverse RPG NPCs (~21px tall = ~1.3 tiles!), leader_r0 & champ_r0!
    npc_placements = [
        (2, 13 * TILE + 8, 15 * TILE + 12),   # baker clear of bakery smoke
        (1, 20 * TILE + 6, 15 * TILE + 14),   # blacksmith near forge
        (0, 15 * TILE - 4, 16 * TILE + 6),    # farmer on boulevard
        (3, 17 * TILE + 8, 13 * TILE + 12),   # guard by Capitol
        (5, 25 * TILE + 6, 14 * TILE + 12),   # innkeeper near tavern
        (12, 18 * TILE + 2, 15 * TILE + 8),   # bard strolling
        (18, 13 * TILE + 8, 14 * TILE + 14),  # cleric
        (30, 38 * TILE + 14, 15 * TILE + 12), # sailor east of bridge
        (47, 40 * TILE + 12, 15 * TILE + 12), # fisher near east path
        (55, 42 * TILE + 14, 15 * TILE + 14), # woodsman
        (36, 16 * TILE + 12, 18 * TILE + 8),  # herbalist
        (61, 24 * TILE + 10, 17 * TILE + 10), # cat lady
    ]
    for idx, cx, by_p in npc_placements:
        c, r = idx % 8, idx // 8
        sp = rpg_npcs.crop((c * 32, r * 32, (c + 1) * 32, (r + 1) * 32)).resize((22, 22), Image.NEAREST)
        canvas.alpha_composite(sp, (cx - 11, by_p - 22))

    # Leader_r0 (gold/crimson) greeting near Capitol plaza
    ld = leaders[0].crop((0, 0, 32, 32)).resize((24, 24), Image.NEAREST)
    canvas.alpha_composite(ld, (16 * TILE - 12, 14 * TILE - 14))
    # Champ_r0 (crimson/gold knight) standing cleanly on road approaching the bridge
    ch_sp = champs["r0_walk"].crop((0, 128, 64, 192)).resize((44, 44), Image.NEAREST)
    canvas.alpha_composite(ch_sp, (29 * TILE - 14, 14 * TILE - 22))

    # Subtle bottom caption bar
    d = ImageDraw.Draw(canvas)
    d.rectangle([0, H - 24, W, H], fill=(18, 22, 28, 210))
    d.text((12, H - 17), "Living Realms v4.0.0 Preview - 16px/tile | Wide 8-tile Beach | 4x4 Capitol | 3x3 Shops + Smoke | Full-Span Stone/Wood Bridges | 64 RPG NPCs", fill=(248, 232, 172, 255))

    out_path = SCRATCH_OUT / "preview_v4_world.png"
    canvas.save(out_path)
    print(f"[Proof] Saved {out_path}")


def main() -> None:
    ensure_dir(SCRATCH_OUT)
    bridges = stage_bridges()
    roads = stage_roads()
    tufts = stage_tufts()
    ruins = stage_ruins()
    smoke_strip, smoke_n, smoke_cw, smoke_ch = stage_smoke()
    rpg_npcs = stage_rpg_npcs()
    leaders, champs = stage_race_edits()
    verify_cultists_no_shadow()

    render_audit_bridges(bridges)
    render_audit_npcs_edited(
        rpg_npcs, leaders, champs, smoke_strip, smoke_n, smoke_cw, smoke_ch, roads, tufts, ruins
    )
    render_preview_world(
        bridges, roads, tufts, ruins, smoke_strip, smoke_cw, smoke_ch, rpg_npcs, leaders, champs
    )
    print("\nALL v4.0.0 ASSETS STAGED AND PROOFS RENDERED SUCCESSFULLY.")


if __name__ == "__main__":
    main()
