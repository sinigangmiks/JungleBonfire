"""Living Realms v16.3.0 — Anchor-Driven Diverse Fighter Atlas Packer.

Extracts all 12 diverse race fighters from the locked Master Character Anchor
(`v163_character_race_anchor_*.jpg`) and real 4-pose Nano Banana keyframe sheets
(`v163_poses_a_*.jpg`, `v163_poses_c_*.jpg`, plus auto-detection of `b`/`d` if added later).
Synthesizes crisp pixel-art multi-frame clips (`idle`, `run`, `attack1`, `attack2`, `hit`, `death`)
plus 64x64 bust portraits, packs them into a single lossless mobile atlas
`assets/arena_kitbash/v163_fighters_0.png` (<= 2048x2048) + `v163_fighters.json`,
creates the lossless `.png.import` sidecar, prints exact `GameProportions.gd` dicts,
and renders visual verification proofs (`v163_fighters_contact.png`, `v163_lineup_proof.png`).
"""
from __future__ import annotations

import collections
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

REPO = Path(r"C:\Users\Neian\Downloads\MyApps\jungle-bonfire")
ASSETS = REPO / "assets"
OUT_DIR = ASSETS / "arena_kitbash"
ART = Path(r"C:\Users\Neian\.gemini\antigravity\brain\31995d07-cced-4210-9a9a-c4dccaef61ac")
SCRATCH = ART / "scratch"
SCRATCH.mkdir(parents=True, exist_ok=True)
OUT_DIR.mkdir(parents=True, exist_ok=True)

UMBER = (36, 26, 19)  # #241A13
PAD = 2

TIER_CELLS = {
    "swarm": (64, 56, 36),      # cell_w, cell_h, target_idle_h
    "small": (84, 68, 46),
    "medium": (96, 76, 56),
    "large": (116, 88, 70),
    "colossus": (128, 96, 80),
}

# Exact roster matching v163_character_race_anchor row-major 4x3 grid
ROSTER = [
    # (fid, anchor_r, anchor_c, tier, pose_sheet, pose_row, hover_y, is_ranged, arc_rgb, strip_smoke)
    ("sun_flagellant",       0, 0, "medium",   "a", 0, 0.0, False, (255, 196, 72),  False),
    ("clockwork_arbalester", 0, 1, "small",    "a", 1, 0.0, True,  (255, 214, 118), False),
    ("thorn_dryad",          0, 2, "medium",   "a", 2, 0.0, True,  (124, 232, 132), False),
    ("stag_lancer",          0, 3, "large",    "b", 0, 0.0, False, (96, 224, 160),  False),
    ("mirror_duelist",       1, 0, "medium",   "b", 1, 0.0, False, (226, 214, 252), False),
    ("lantern_chronomancer", 1, 1, "small",    "b", 2, 6.0, True,  (248, 196, 88),  False),
    ("steam_bastion",        1, 2, "colossus", "c", 0, 0.0, False, (255, 198, 92),  True),
    ("rune_sapper",          1, 3, "swarm",    "c", 1, 0.0, False, (255, 152, 54),  False),
    ("spore_alchemist",      2, 0, "medium",   "c", 2, 0.0, True,  (168, 246, 72),  False),
    ("carrion_matriarch",    2, 1, "large",    "d", 0, 0.0, False, (214, 228, 108), False),
    ("dune_dervish",         2, 2, "medium",   "d", 1, 0.0, False, (248, 108, 72),  False),
    ("frost_tusk_titan",     2, 3, "colossus", "d", 2, 0.0, False, (148, 228, 255), False),
]


def find_latest(prefix: str) -> Path | None:
    hits = sorted(ART.glob(f"{prefix}*.jpg"))
    return hits[-1] if hits else None


def estimate_bg(arr: np.ndarray) -> np.ndarray:
    h, w = arr.shape[:2]
    b = max(2, min(6, h // 12, w // 12))
    border = np.concatenate([
        arr[:b, :, :3].reshape(-1, 3),
        arr[-b:, :, :3].reshape(-1, 3),
        arr[:, :b, :3].reshape(-1, 3),
        arr[:, -b:, :3].reshape(-1, 3),
    ], axis=0)
    return np.median(border, axis=0)


def split_grid_cells(sheet_path: Path, cols: int = 4, rows: int = 3) -> list[list[Image.Image]]:
    """Use uniform grid with projection-valley refinement so tall sprites never get clipped."""
    im = Image.open(sheet_path).convert("RGB")
    arr = np.array(im, dtype=np.float32)
    h, w = arr.shape[:2]
    bg = estimate_bg(arr)
    dist = np.sqrt(np.sum((arr - bg[None, None, :]) ** 2, axis=2))
    fg = (dist > 26.0).astype(np.float32)

    col_prof = np.sum(fg, axis=0)
    row_prof = np.sum(fg, axis=1)

    xs = [0]
    for ci in range(1, cols):
        nom = int(round(ci * w / cols))
        lo = max(1, nom - w // (cols * 5))
        hi = min(w - 1, nom + w // (cols * 5))
        best = lo + int(np.argmin(col_prof[lo:hi]))
        xs.append(best)
    xs.append(w)

    ys = [0]
    for ri in range(1, rows):
        nom = int(round(ri * h / rows))
        lo = max(1, nom - h // (rows * 5))
        hi = min(h - 1, nom + h // (rows * 5))
        best = lo + int(np.argmin(row_prof[lo:hi]))
        ys.append(best)
    ys.append(h)

    grid: list[list[Image.Image]] = []
    for ri in range(rows):
        row_imgs = []
        for ci in range(cols):
            x0, x1 = xs[ci] + 2, xs[ci + 1] - 2
            y0, y1 = ys[ri] + 2, ys[ri + 1] - 2
            row_imgs.append(im.crop((x0, y0, x1, y1)))
        grid.append(row_imgs)
    return grid


def extract_obsidian_sprite(
    cell: Image.Image,
    dist_thresh: float = 24.0,
    soft_band: float = 12.0,
    min_component_px: int = 24,
    strip_smoke: bool = False,
) -> Image.Image:
    """Border-only flood fill against flat #181410 obsidian background with warm-umber edge trim."""
    rgba = cell.convert("RGBA")
    arr = np.array(rgba, dtype=np.float32)
    h, w = arr.shape[:2]
    bg = estimate_bg(arr)

    diff = arr[:, :, :3] - bg[None, None, :]
    dist = np.sqrt(np.sum(diff * diff, axis=2))
    lum = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    bg_lum = float(0.299 * bg[0] + 0.587 * bg[1] + 0.114 * bg[2])
    sat = np.max(arr[:, :, :3], axis=2) - np.min(arr[:, :, :3], axis=2)

    is_bg = (dist <= dist_thresh) & (lum <= bg_lum + 26.0)
    if strip_smoke:
        # Remove faint unsaturated grey chimney smoke wisps above steam_bastion
        upper = np.zeros((h, w), dtype=bool)
        upper[: int(h * 0.34), :] = True
        is_bg = is_bg | (upper & (sat < 26.0) & (lum < 148.0))

    vis = np.zeros((h, w), dtype=bool)
    q: collections.deque[tuple[int, int]] = collections.deque()
    for x in range(w):
        for y in (0, h - 1):
            if is_bg[y, x] and not vis[y, x]:
                vis[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if is_bg[y, x] and not vis[y, x]:
                vis[y, x] = True
                q.append((y, x))
    while q:
        cy, cx = q.popleft()
        if cy > 0 and is_bg[cy - 1, cx] and not vis[cy - 1, cx]:
            vis[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and is_bg[cy + 1, cx] and not vis[cy + 1, cx]:
            vis[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and is_bg[cy, cx - 1] and not vis[cy, cx - 1]:
            vis[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and is_bg[cy, cx + 1] and not vis[cy, cx + 1]:
            vis[cy, cx + 1] = True
            q.append((cy, cx + 1))

    alpha = np.where(vis, 0.0, 255.0)
    pad_v = np.pad(vis, 1, mode="constant", constant_values=True)
    adj_bg = (pad_v[:-2, 1:-1] | pad_v[2:, 1:-1] | pad_v[1:-1, :-2] | pad_v[1:-1, 2:]) & (~vis)
    soft_ring = adj_bg & (dist < dist_thresh + soft_band)
    t = np.clip((dist - dist_thresh * 0.45) / max(1.0, soft_band + dist_thresh * 0.55), 0.0, 1.0)
    alpha = np.where(soft_ring, t * 255.0, alpha)

    # Remove disconnected JPEG dust/glow speckles while keeping main body & floating astrolabe
    fg = alpha > 40.0
    if np.any(fg):
        cvis = np.zeros((h, w), dtype=bool)
        comps = []
        for sy in range(h):
            for sx in range(w):
                if fg[sy, sx] and not cvis[sy, sx]:
                    cvis[sy, sx] = True
                    pts = [(sy, sx)]
                    cq = collections.deque([(sy, sx)])
                    while cq:
                        cy, cx = cq.popleft()
                        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                            if 0 <= ny < h and 0 <= nx < w and fg[ny, nx] and not cvis[ny, nx]:
                                cvis[ny, nx] = True
                                pts.append((ny, nx))
                                cq.append((ny, nx))
                    comps.append(pts)
        biggest = max((len(c) for c in comps), default=0)
        for pts in comps:
            # Keep main body and meaningful accessories (like chronomancer's astrolabe / sparks)
            if len(pts) < min_component_px or (len(pts) < biggest * 0.008 and len(pts) < 120):
                for py, px in pts:
                    alpha[py, px] = 0.0

    # Also prune faint detached outer glow haze pixels with very low saturation & darkness
    out = np.array(rgba, dtype=np.uint8)
    semi = (alpha > 0) & (alpha < 210)
    out[semi, 0] = np.clip(out[semi, 0].astype(np.float32) * 0.5 + UMBER[0] * 0.5, 0, 255).astype(np.uint8)
    out[semi, 1] = np.clip(out[semi, 1].astype(np.float32) * 0.5 + UMBER[1] * 0.5, 0, 255).astype(np.uint8)
    out[semi, 2] = np.clip(out[semi, 2].astype(np.float32) * 0.5 + UMBER[2] * 0.5, 0, 255).astype(np.uint8)
    out[:, :, 3] = np.clip(alpha, 0, 255).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def trim_alpha(img: Image.Image, thresh: int = 80) -> Image.Image:
    a = np.array(img)[:, :, 3]
    ys, xs = np.where(a > thresh)
    if len(xs) == 0:
        return img
    return img.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))


def add_umber_outline(img: Image.Image, rgb: tuple[int, int, int] = UMBER) -> Image.Image:
    arr = np.array(img)
    a = arr[:, :, 3] > 127
    h, w = a.shape
    pad = np.pad(a, 1, mode="constant", constant_values=False)
    border = (~a) & (pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:])
    # Only tint existing interior outline gently: avoid inflating width unnecessarily except faint edges
    out = arr.copy()
    # Clean crisp alpha snap
    out[:, :, 3] = np.where(a, 255, 0).astype(np.uint8)
    # Darken outermost opaque edge pixels subtly toward warm umber if overly bright/noisy
    inv = np.pad(~a, 1, mode="constant", constant_values=True)
    outer_edge = a & (inv[:-2, 1:-1] | inv[2:, 1:-1] | inv[1:-1, :-2] | inv[1:-1, 2:])
    lum = 0.299 * out[:, :, 0] + 0.587 * out[:, :, 1] + 0.114 * out[:, :, 2]
    fix = outer_edge & (lum < 88)
    out[fix, 0] = np.clip(out[fix, 0] * 0.45 + rgb[0] * 0.55, 0, 255).astype(np.uint8)
    out[fix, 1] = np.clip(out[fix, 1] * 0.45 + rgb[1] * 0.55, 0, 255).astype(np.uint8)
    out[fix, 2] = np.clip(out[fix, 2] * 0.45 + rgb[2] * 0.55, 0, 255).astype(np.uint8)
    # Keep tiny 1px outline only where fully missing isn't desirable (most sprites already have #241A13 outlines)
    _ = border
    return Image.fromarray(out, mode="RGBA")


def quantize_crisp(img: Image.Image, max_colors: int = 56) -> Image.Image:
    arr = np.array(img)
    alpha = arr[:, :, 3].copy()
    rgb_img = Image.fromarray(arr[:, :, :3], mode="RGB")
    q = rgb_img.quantize(colors=max_colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
    qa = np.array(q)
    out = np.zeros_like(arr)
    out[:, :, :3] = qa
    out[:, :, 3] = np.where(alpha >= 128, 255, 0).astype(np.uint8)
    return add_umber_outline(Image.fromarray(out, mode="RGBA"))


def fit_pose_to_cell(
    trimmed: Image.Image,
    cw: int,
    ch: int,
    scale: float,
    foot_x: int,
    foot_y: int,
    shift_x: int = 0,
    shift_y: int = 0,
) -> Image.Image:
    nw = max(4, int(round(trimmed.width * scale)))
    nh = max(4, int(round(trimmed.height * scale)))
    # Clamp inside cell if an attack weapon extends extra far
    max_w = cw - 6
    max_h = ch - 4
    if nw > max_w or nh > max_h:
        s_cl = min(max_w / max(1, nw), max_h / max(1, nh))
        nw = max(4, int(round(nw * s_cl)))
        nh = max(4, int(round(nh * s_cl)))

    rs = trimmed.resize((nw, nh), Image.Resampling.LANCZOS)
    r, g, b, a = rs.split()
    rgb = Image.merge("RGB", (r, g, b)).filter(ImageFilter.UnsharpMask(radius=0.75, percent=55, threshold=4))
    rs = Image.merge("RGBA", (*rgb.split(), a))
    rs = quantize_crisp(rs, 56)

    # Anchor bottom-center strictly onto foot_x, foot_y using solid bottom-20% pixel mass
    aa = np.array(rs)[:, :, 3] > 127
    ys, xs = np.where(aa)
    if len(xs) > 0:
        bot_y = int(ys.max())
        foot_band = ys >= (bot_y - max(3, int(nh * 0.22)))
        cx_body = int(round(float(np.median(xs[foot_band])))) if np.any(foot_band) else int(round(float(np.median(xs))))
    else:
        bot_y = nh - 1
        cx_body = nw // 2

    ox = clamp_int(foot_x - cx_body + shift_x, 2, max(2, cw - nw - 2))
    oy = clamp_int(foot_y - bot_y + shift_y, 2, max(2, ch - nh - 1))

    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    canvas.alpha_composite(rs, (ox, oy))
    return canvas


def clamp_int(v: int, lo: int, hi: int) -> int:
    return max(lo, min(hi, v))


def make_breathing_frame(base: Image.Image, foot_x: int, foot_y: int, scale_x: float, scale_y: float, dy: int = 0) -> Image.Image:
    trimmed = trim_alpha(base, 127)
    nw = max(4, int(round(trimmed.width * scale_x)))
    nh = max(4, int(round(trimmed.height * scale_y)))
    rs = trimmed.resize((nw, nh), Image.Resampling.NEAREST)
    cw, ch = base.size
    aa = np.array(rs)[:, :, 3] > 127
    ys, xs = np.where(aa)
    bot_y = int(ys.max()) if len(ys) > 0 else nh - 1
    foot_band = ys >= (bot_y - max(3, int(nh * 0.22)))
    cx_b = int(round(float(np.median(xs[foot_band])))) if np.any(foot_band) else nw // 2
    ox = clamp_int(foot_x - cx_b, 1, max(1, cw - nw - 1))
    oy = clamp_int(foot_y - bot_y + dy, 1, max(1, ch - nh - 1))
    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    out.alpha_composite(rs, (ox, oy))
    return out


def transform_pivot_bottom(
    base: Image.Image,
    foot_x: int,
    foot_y: int,
    angle_deg: float = 0.0,
    shear_x: float = 0.0,
    scale_x: float = 1.0,
    scale_y: float = 1.0,
    dx: int = 0,
    dy: int = 0,
    pin_bottom: bool = True,
) -> Image.Image:
    """Rotate/shear a sprite around its bottom-center foot anchor using NEAREST for crisp pixels."""
    cw, ch = base.size
    trimmed = trim_alpha(base, 127)
    if scale_x != 1.0 or scale_y != 1.0:
        nw = max(4, int(round(trimmed.width * scale_x)))
        nh = max(4, int(round(trimmed.height * scale_y)))
        trimmed = trimmed.resize((nw, nh), Image.Resampling.NEAREST)

    if abs(shear_x) > 0.001:
        pad_x = max(12, int(abs(shear_x) * trimmed.height) + 6)
        sh_w = trimmed.width + pad_x * 2
        sh_img = Image.new("RGBA", (sh_w, trimmed.height), (0, 0, 0, 0))
        sh_img.alpha_composite(trimmed, (pad_x, 0))
        # Shear keeping bottom row anchored
        coeffs = (1.0, shear_x, -shear_x * trimmed.height, 0.0, 1.0, 0.0)
        trimmed = sh_img.transform((sh_w, trimmed.height), Image.Transform.AFFINE, coeffs, resample=Image.Resampling.NEAREST)
        trimmed = trim_alpha(trimmed, 127)

    if abs(angle_deg) > 0.1:
        trimmed = trimmed.rotate(angle_deg, resample=Image.Resampling.NEAREST, expand=True)
        trimmed = trim_alpha(trimmed, 127)

    # Keep inside cell bounds cleanly
    if trimmed.width > cw - 4 or trimmed.height > ch - 4:
        sc = min((cw - 4) / max(1, trimmed.width), (ch - 4) / max(1, trimmed.height))
        trimmed = trimmed.resize((max(4, int(trimmed.width * sc)), max(4, int(trimmed.height * sc))), Image.Resampling.NEAREST)

    aa = np.array(trimmed)[:, :, 3] > 127
    ys, xs = np.where(aa)
    bot_y = int(ys.max()) if len(ys) > 0 else trimmed.height - 1
    cx_b = int(round(float(np.median(xs)))) if len(xs) > 0 else trimmed.width // 2
    ox = clamp_int(foot_x - cx_b + dx, 1, max(1, cw - trimmed.width - 1))
    oy = clamp_int((foot_y - bot_y + dy) if pin_bottom else (foot_y - trimmed.height + dy), 1, max(1, ch - trimmed.height - 1))

    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    out.alpha_composite(trimmed, (ox, oy))
    return out


def apply_bright_flash(img: Image.Image, mix: float = 0.45, tint: tuple[int, int, int] = (255, 240, 200)) -> Image.Image:
    arr = np.array(img).astype(np.float32)
    mask = arr[:, :, 3] > 127
    arr[mask, 0] = arr[mask, 0] * (1.0 - mix) + tint[0] * mix
    arr[mask, 1] = arr[mask, 1] * (1.0 - mix) + tint[1] * mix
    arr[mask, 2] = arr[mask, 2] * (1.0 - mix) + tint[2] * mix
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGBA")


def apply_dim(img: Image.Image, factor: float = 0.78) -> Image.Image:
    arr = np.array(img).astype(np.float32)
    mask = arr[:, :, 3] > 127
    arr[mask, :3] *= factor
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGBA")


def make_lying_corpse(base: Image.Image, fx: int, fy: int, deg: float, squash_y: float = 0.65, dim: float = 0.78) -> Image.Image:
    """Rotate sprite FIRST so it lies flat horizontally on the ground, then squash vertically and pin bottom to foot_y."""
    cw, ch = base.size
    trimmed = trim_alpha(base, 127)
    rot = trimmed.rotate(deg, resample=Image.Resampling.NEAREST, expand=True)
    rot = trim_alpha(rot, 127)
    # Squash vertically AFTER rotation so a fallen corpse genuinely lies low and flat on the sand!
    nw = max(8, rot.width)
    nh = max(6, int(round(rot.height * squash_y)))
    flat = rot.resize((nw, nh), Image.Resampling.NEAREST)
    if flat.width > cw - 4 or flat.height > ch - 6:
        sc = min((cw - 4) / max(1, flat.width), (ch - 6) / max(1, flat.height))
        flat = flat.resize((max(6, int(round(flat.width * sc))), max(5, int(round(flat.height * sc)))), Image.Resampling.NEAREST)
    aa = np.array(flat)[:, :, 3] > 127
    ys, xs = np.where(aa)
    bot_y = int(ys.max()) if len(ys) > 0 else flat.height - 1
    cx_b = int(round(float(np.median(xs)))) if len(xs) > 0 else flat.width // 2
    ox = clamp_int(fx - cx_b, 2, max(2, cw - flat.width - 2))
    oy = clamp_int(fy - bot_y, 2, max(2, ch - flat.height - 1))
    out = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    out.alpha_composite(flat, (ox, oy))
    return apply_dim(out, dim)


def draw_weapon_arc(frame: Image.Image, arc_rgb: tuple[int, int, int], phase: float = 0.5, heavy: bool = False) -> Image.Image:
    """Draw a crisp pixel-art crescent weapon/spell slash arc clearly inside cell bounds."""
    out = frame.copy()
    cw, ch = out.size
    draw = ImageDraw.Draw(out)
    aa = np.array(out)[:, :, 3] > 127
    ys, xs = np.where(aa)
    if len(xs) == 0:
        return out
    body_h = int(ys.max() - ys.min()) + 1
    r = max(10, min(int(body_h * (0.38 if heavy else 0.31)), (ch // 2) - 5))
    mid_y = int(round(float(np.median(ys))))
    # Place arc clearly centered near the forward strike zone while staying strictly inside [4..cw-4]
    cx_est = int(round(float(np.percentile(xs, 82)))) - r // 3
    cx = clamp_int(cx_est, r + 4, max(r + 4, cw - r - 4))
    cy = clamp_int(mid_y - (2 if heavy else 0), r + 4, max(r + 4, ch - r - 4))
    bbox = [cx - r, cy - r, cx + r, cy + r]
    bright = tuple(min(255, int(c * 1.18 + 55)) for c in arc_rgb)
    start_a = -72 if phase < 0.6 else -44
    end_a = 44 if phase < 0.6 else 68
    draw.arc(bbox, start=start_a, end=end_a, fill=(*UMBER, 255), width=5 if heavy else 4)
    draw.arc(bbox, start=start_a, end=end_a, fill=(*arc_rgb, 255), width=3 if heavy else 2)
    draw.arc([cx - r + 1, cy - r + 1, cx + r - 1, cy + r - 1], start=start_a + 8, end=end_a - 8, fill=(*bright, 255), width=1)
    return out


def draw_foot_dust(frame: Image.Image, foot_x: int, foot_y: int, shift: int = 0) -> Image.Image:
    out = frame.copy()
    draw = ImageDraw.Draw(out)
    dust = (176, 152, 118, 255)
    dk = (118, 96, 70, 255)
    bx = max(4, foot_x - 14 - shift)
    by = min(out.height - 3, foot_y - 2)
    for ox, oy, c in [(0, 0, dust), (-3, -1, dust), (-5, 1, dk), (2, -2, dk)]:
        px, py = bx + ox, by + oy
        if 1 <= px < out.width - 1 and 1 <= py < out.height - 1:
            draw.rectangle([px, py, px + 1, py + 1], fill=c)
    return out


def make_leg_stride_frame(base: Image.Image, foot_x: int, foot_y: int, leg_dx: int, bob_y: int, lean_shear: float) -> Image.Image:
    """Shift the bottom 26% leg band horizontally for lively stride motion while leaning forward."""
    cw, ch = base.size
    arr = np.array(base)
    aa = arr[:, :, 3] > 127
    ys, _ = np.where(aa)
    if len(ys) > 0:
        bot_y = int(ys.max())
        top_y = int(ys.min())
        split_y = max(top_y + 4, bot_y - max(4, int((bot_y - top_y) * 0.25)))
        shifted = np.zeros_like(arr)
        shifted[:split_y, :] = arr[:split_y, :]
        src = arr[split_y:, :]
        if leg_dx > 0:
            shifted[split_y:, leg_dx:] = src[:, : cw - leg_dx]
        elif leg_dx < 0:
            shifted[split_y:, : cw + leg_dx] = src[:, -leg_dx:]
        else:
            shifted[split_y:, :] = src
        st = Image.fromarray(shifted, mode="RGBA")
    else:
        st = base
    return transform_pivot_bottom(st, foot_x, foot_y, shear_x=lean_shear, dy=bob_y, pin_bottom=True)


def make_portrait_64(idle_trimmed: Image.Image) -> Image.Image:
    """Create a crisp 64x64 bust portrait tightly centered on head & upper torso."""
    pw, ph = 64, 64
    bg = Image.new("RGBA", (pw, ph), (26, 20, 15, 255))
    draw = ImageDraw.Draw(bg)
    for r in range(38, 2, -2):
        t = 1.0 - r / 38.0
        col = (int(26 + 38 * t), int(20 + 26 * t), int(15 + 14 * t), 255)
        draw.ellipse([32 - r, 28 - r, 32 + r, 28 + r], fill=col)

    w, h = idle_trimmed.size
    # Take the upper 54% head+shoulder band and find the dense horizontal torso center (ignore outstretched lances/weapons)
    bust_h = max(14, int(h * 0.54))
    head_band = idle_trimmed.crop((0, 0, w, bust_h))
    aa = np.array(head_band)[:, :, 3] > 80
    ys, xs = np.where(aa)
    if len(xs) > 0:
        cx_med = float(np.median(xs))
        half_span = max(float(bust_h) * 0.62, min(float(w) * 0.42, float(np.percentile(xs, 84) - np.percentile(xs, 16)) * 0.68))
        x0 = max(0, int(round(cx_med - half_span)))
        x1 = min(w, int(round(cx_med + half_span)))
        y0 = max(0, int(ys.min()) - 2)
        y1 = min(h, max(int(ys.min()) + bust_h, y0 + 16))
        bust = idle_trimmed.crop((x0, y0, max(x0 + 8, x1), max(y0 + 8, y1)))
    else:
        bust = head_band

    # Cover-scale to fill 92% of portrait height cleanly (clamp max overflow slightly on sides)
    sc = min(66.0 / max(1, bust.width), 60.0 / max(1, bust.height))
    sc = max(sc, 54.0 / max(1, bust.height))
    nw = max(4, int(round(bust.width * sc)))
    nh = max(4, int(round(bust.height * sc)))
    rs = bust.resize((nw, nh), Image.Resampling.LANCZOS)
    rs = quantize_crisp(rs, 48)
    # Center horizontally and vertically with slight bottom anchoring
    ox = (pw - nw) // 2
    oy = clamp_int((ph - nh) // 2 + 1, 2 - max(0, nh - ph), ph - nh + max(0, nh - ph))
    bg.alpha_composite(rs, (ox, max(-4, min(4, oy)) if nh >= ph else oy))
    draw.rectangle([0, 0, pw - 1, ph - 1], outline=(36, 26, 19, 255), width=1)
    draw.rectangle([1, 1, pw - 2, ph - 2], outline=(136, 106, 64, 210), width=1)
    return bg


def build_clips_from_4_poses(p_idle: Image.Image, p_run: Image.Image, p_atk: Image.Image, p_dead: Image.Image, fx: int, fy: int, arc_rgb: tuple[int, int, int]) -> dict[str, tuple[list[Image.Image], int]]:
    idle_f = [
        p_idle,
        make_breathing_frame(p_idle, fx, fy, 1.01, 0.98),
        make_breathing_frame(p_idle, fx, fy, 1.02, 0.96),
        make_breathing_frame(p_idle, fx, fy, 1.01, 0.98),
    ]
    run_f = [
        transform_pivot_bottom(p_run, fx, fy, dy=-2),
        draw_foot_dust(p_idle, fx, fy, 0),
        draw_foot_dust(transform_pivot_bottom(p_run, fx, fy, dy=-1, shear_x=0.05), fx, fy, 2),
        make_breathing_frame(p_idle, fx, fy, 1.02, 0.96),
    ]
    atk1_f = [
        transform_pivot_bottom(p_idle, fx, fy, dx=-3, shear_x=-0.06),
        transform_pivot_bottom(p_run, fx, fy, dx=2, shear_x=0.06),
        draw_weapon_arc(transform_pivot_bottom(p_atk, fx, fy, dx=5), arc_rgb, 0.45, False),
        draw_weapon_arc(apply_bright_flash(transform_pivot_bottom(p_atk, fx, fy, dx=6), 0.14, arc_rgb), arc_rgb, 0.85, False),
        transform_pivot_bottom(p_idle, fx, fy, dx=1),
    ]
    atk2_f = [
        apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, dx=-4, shear_x=-0.08), 0.25, (255, 212, 108)),
        transform_pivot_bottom(p_atk, fx, fy, dx=4, scale_x=1.04, scale_y=1.02),
        draw_weapon_arc(apply_bright_flash(transform_pivot_bottom(p_atk, fx, fy, dx=6), 0.22, arc_rgb), arc_rgb, 0.72, True),
        transform_pivot_bottom(p_idle, fx, fy, dx=0),
    ]
    hit_f = [
        apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, angle_deg=6.0, dx=-3), 0.28, (255, 240, 212)),
        transform_pivot_bottom(p_idle, fx, fy, angle_deg=3.0, dx=-2),
    ]
    death_f = [
        apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, angle_deg=12.0, dx=-2), 0.22, (255, 190, 170)),
        transform_pivot_bottom(p_idle, fx, fy, angle_deg=34.0, scale_y=0.90),
        apply_dim(p_dead, 0.90),
        apply_dim(p_dead, 0.78),
    ]
    return {
        "idle": (idle_f, 6),
        "run": (run_f, 9),
        "attack1": (atk1_f, 12),
        "attack2": (atk2_f, 11),
        "hit": (hit_f, 10),
        "death": (death_f, 8),
    }


def build_clips_from_anchor(p_idle: Image.Image, fx: int, fy: int, arc_rgb: tuple[int, int, int], hover_y: float) -> dict[str, tuple[list[Image.Image], int]]:
    if hover_y > 0.0:
        idle_f = [
            transform_pivot_bottom(p_idle, fx, fy, dy=0),
            transform_pivot_bottom(p_idle, fx, fy, dy=-2),
            transform_pivot_bottom(p_idle, fx, fy, dy=-3),
            transform_pivot_bottom(p_idle, fx, fy, dy=-1),
        ]
        run_f = [
            transform_pivot_bottom(p_idle, fx, fy, shear_x=0.12, dy=-2),
            transform_pivot_bottom(p_idle, fx, fy, shear_x=0.15, dy=-4),
            transform_pivot_bottom(p_idle, fx, fy, shear_x=0.12, dy=-2),
            transform_pivot_bottom(p_idle, fx, fy, shear_x=0.09, dy=-1),
        ]
    else:
        idle_f = [
            p_idle,
            make_breathing_frame(p_idle, fx, fy, 1.015, 0.975),
            make_breathing_frame(p_idle, fx, fy, 1.025, 0.955),
            make_breathing_frame(p_idle, fx, fy, 1.015, 0.975),
        ]
        run_f = [
            draw_foot_dust(make_leg_stride_frame(p_idle, fx, fy, 3, -2, 0.09), fx, fy, 0),
            make_leg_stride_frame(p_idle, fx, fy, 0, 0, 0.06),
            draw_foot_dust(make_leg_stride_frame(p_idle, fx, fy, -3, -2, 0.11), fx, fy, 2),
            make_leg_stride_frame(p_idle, fx, fy, 0, 0, 0.05),
        ]
    atk1_f = [
        transform_pivot_bottom(p_idle, fx, fy, dx=-4, shear_x=-0.10, scale_y=0.95),
        transform_pivot_bottom(p_idle, fx, fy, dx=3, shear_x=0.10),
        draw_weapon_arc(transform_pivot_bottom(p_idle, fx, fy, dx=7, shear_x=0.16), arc_rgb, 0.45, False),
        draw_weapon_arc(apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, dx=6, shear_x=0.12), 0.18, arc_rgb), arc_rgb, 0.85, False),
        transform_pivot_bottom(p_idle, fx, fy, dx=1, shear_x=0.03),
    ]
    atk2_f = [
        apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, dx=-4, shear_x=-0.12), 0.28, (255, 212, 108)),
        draw_weapon_arc(transform_pivot_bottom(p_idle, fx, fy, dx=6, shear_x=0.16, scale_x=1.05, scale_y=1.02), arc_rgb, 0.50, True),
        draw_weapon_arc(apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, dx=8, shear_x=0.18), 0.24, arc_rgb), arc_rgb, 0.88, True),
        transform_pivot_bottom(p_idle, fx, fy, dx=0),
    ]
    hit_f = [
        apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, angle_deg=8.0, dx=-3), 0.30, (255, 240, 212)),
        transform_pivot_bottom(p_idle, fx, fy, angle_deg=4.0, dx=-2),
    ]
    # Progressive topple lying FLAT horizontally on foot_y ground baseline (zero floating!)
    death_f = [
        apply_bright_flash(transform_pivot_bottom(p_idle, fx, fy, angle_deg=16.0, dx=-2), 0.22, (255, 188, 168)),
        make_lying_corpse(p_idle, fx, fy, 46.0, 0.88, 0.94),
        make_lying_corpse(p_idle, fx, fy, 84.0, 0.66, 0.84),
        make_lying_corpse(p_idle, fx, fy, 90.0, 0.58, 0.76),
    ]
    return {
        "idle": (idle_f, 6),
        "run": (run_f, 9),
        "attack1": (atk1_f, 12),
        "attack2": (atk2_f, 11),
        "hit": (hit_f, 10),
        "death": (death_f, 8),
    }


def make_strip(frames: list[Image.Image], cw: int, ch: int) -> Image.Image:
    strip = Image.new("RGBA", (cw * len(frames), ch), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        strip.alpha_composite(f, (i * cw, 0))
    return strip


def shelf_pack(items: list[tuple[str, Image.Image]], max_w: int = 2048, max_h: int = 2048) -> tuple[list[Image.Image], dict[str, dict]]:
    """Deterministic descending-height shelf packer supporting multiple <=2048x2048 pages."""
    ordered = sorted(items, key=lambda kv: (-kv[1].height, -kv[1].width, kv[0]))
    pages: list[Image.Image] = []
    rects: dict[str, dict] = {}
    cur_items: list[tuple[str, Image.Image, int, int]] = []
    cx = PAD
    cy = PAD
    row_h = 0
    page_idx = 0
    used_w = 0

    def flush_page() -> None:
        nonlocal cur_items, cx, cy, row_h, page_idx, used_w
        if not cur_items:
            return
        pw = max(64, used_w + PAD)
        ph = max(64, cy + row_h + PAD)
        canvas = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        for k, im, ix, iy in cur_items:
            canvas.alpha_composite(im, (ix, iy))
            rects[k] = {"page": page_idx, "x": ix, "y": iy, "w": im.width, "h": im.height}
        pages.append(canvas)
        cur_items = []
        cx = PAD
        cy = PAD
        row_h = 0
        used_w = 0
        page_idx += 1

    for k, im in ordered:
        w, h = im.size
        if cx + w + PAD > max_w:
            cx = PAD
            cy += row_h + PAD
            row_h = 0
        if cy + h + PAD > max_h:
            flush_page()
        cur_items.append((k, im, cx, cy))
        used_w = max(used_w, cx + w)
        cx += w + PAD
        row_h = max(row_h, h)

    flush_page()
    return pages, rects


def draw_checker(canvas: Image.Image, x0: int, y0: int, w: int, h: int, sq: int = 8) -> None:
    draw = ImageDraw.Draw(canvas)
    for yy in range(y0, y0 + h, sq):
        for xx in range(x0, x0 + w, sq):
            c = (48, 42, 36, 255) if ((xx // sq + yy // sq) % 2 == 0) else (32, 28, 24, 255)
            draw.rectangle([xx, yy, min(x0 + w - 1, xx + sq - 1), min(y0 + h - 1, yy + sq - 1)], fill=c)


def measure_idle_bounds(frame: Image.Image) -> tuple[float, float, float, float, float]:
    """Return (cx, foot_y, vis_w, vis_h, stance_ring_r) matching GameProportions.gd."""
    aa = np.array(frame)[:, :, 3] > 127
    ys, xs = np.where(aa)
    if len(xs) == 0:
        return (frame.width * 0.5, frame.height - 2.0, 24.0, 36.0, 12.0)
    top_y = int(ys.min())
    bot_y = int(ys.max())
    vis_h = float(bot_y - top_y + 1)
    # Use dense core x bounds (2nd..98th percentile to avoid tiny loose pixels)
    lo_x = float(np.percentile(xs, 2))
    hi_x = float(np.percentile(xs, 98))
    vis_w = max(8.0, hi_x - lo_x + 1.0)
    foot_band = ys >= (bot_y - max(3, int(vis_h * 0.25)))
    fx_med = float(np.median(xs[foot_band])) if np.any(foot_band) else float(np.median(xs))
    if np.any(foot_band):
        bxs = xs[foot_band]
        ring_r = max(9.0, min(24.0, (float(np.percentile(bxs, 95)) - float(np.percentile(bxs, 5))) * 0.42))
    else:
        ring_r = max(9.0, min(24.0, vis_w * 0.34))
    return (round(fx_med, 1), float(bot_y), round(vis_w, 1), round(vis_h, 1), round(ring_r, 1))


def load_legacy_sample(fid: str, target_h: float) -> Image.Image | None:
    man_path = ASSETS / "v15_arena" / "manifest.json"
    if man_path.exists():
        man = json.loads(man_path.read_text(encoding="utf-8"))
        if fid in man and "idle" in man[fid].get("clips", {}):
            cd = man[fid]["clips"]["idle"]
            sp = Image.open(ASSETS / "v15_arena" / cd["file"]).convert("RGBA")
            fw = int(man[fid]["frame_w"])
            fh = int(man[fid]["frame_h"])
            cell = trim_alpha(sp.crop((0, 0, fw, fh)), 127)
            sc = target_h / max(1, cell.height)
            return cell.resize((max(4, int(round(cell.width * sc))), max(4, int(round(cell.height * sc)))), Image.Resampling.NEAREST)
    v154_path = OUT_DIR / "v154_fighters.json"
    if v154_path.exists():
        m = json.loads(v154_path.read_text(encoding="utf-8"))
        if fid in m.get("fighters", {}):
            fd = m["fighters"][fid]
            ik = fd["clips"]["idle"]["key"]
            r = m["rects"][ik]
            pg = Image.open(OUT_DIR / m["pages"][r["page"]]).convert("RGBA")
            cw = int(fd["cell_w"])
            ch = int(fd["cell_h"])
            cell = trim_alpha(pg.crop((r["x"], r["y"], r["x"] + cw, r["y"] + ch)), 127)
            sc = target_h / max(1, cell.height)
            return cell.resize((max(4, int(round(cell.width * sc))), max(4, int(round(cell.height * sc)))), Image.Resampling.NEAREST)
    return None


def main() -> None:
    anchor_path = find_latest("v163_character_race_anchor")
    if anchor_path is None:
        raise FileNotFoundError("Missing v163_character_race_anchor*.jpg in artifact dir")
    sheet_paths = {k: find_latest(f"v163_poses_{k}") for k in ("a", "b", "c", "d")}
    print(f"Anchor: {anchor_path.name}")
    for k, p in sheet_paths.items():
        print(f"Pose sheet {k}: {p.name if p else 'MISSING (will synthesize from anchor)'}")

    anchor_grid = split_grid_cells(anchor_path, 4, 3)
    pose_grids = {k: split_grid_cells(p, 4, 3) for k, p in sheet_paths.items() if p is not None}

    pack_items: list[tuple[str, Image.Image]] = []
    fighters_json: dict[str, dict] = {}
    gp_bounds_lines: list[str] = []
    gp_ring_lines: list[str] = []
    gp_frame_h_lines: list[str] = []
    proof_rows: list[tuple[str, str, Image.Image, dict[str, Image.Image], tuple[float, float, float, float, float], float]] = []

    for fid, ar, ac, tier, ps_key, pr, hover_y, is_ranged, arc_rgb, strip_smoke in ROSTER:
        cw, ch, target_idle_h = TIER_CELLS[tier]
        fx = cw // 2
        fy = ch - 2

        anchor_raw = extract_obsidian_sprite(anchor_grid[ar][ac], dist_thresh=24.0, strip_smoke=strip_smoke)
        anchor_trim = trim_alpha(anchor_raw, 80)
        # Uniform base scale derived from anchor idle height so proportions match GameProportions
        base_scale = target_idle_h / max(1, anchor_trim.height)
        portrait = make_portrait_64(anchor_trim)

        if ps_key in pose_grids:
            row_cells = pose_grids[ps_key][pr]
            raw_poses = [extract_obsidian_sprite(c, dist_thresh=24.0, strip_smoke=strip_smoke) for c in row_cells]
            trims = [trim_alpha(rp, 80) for rp in raw_poses]
            # Derive consistent scale from Col 1 (Idle pose)
            ps_scale = target_idle_h / max(1, trims[0].height)
            p_idle = fit_pose_to_cell(trims[0], cw, ch, ps_scale, fx, fy)
            p_run = fit_pose_to_cell(trims[1], cw, ch, ps_scale, fx, fy)
            p_atk = fit_pose_to_cell(trims[2], cw, ch, ps_scale, fx, fy)
            # Collapse pose scales down cleanly horizontally so it sits neatly on ground
            p_dead = fit_pose_to_cell(trims[3], cw, ch, ps_scale * 0.96, fx, fy)
            clips = build_clips_from_4_poses(p_idle, p_run, p_atk, p_dead, fx, fy, arc_rgb)
            mode_tag = f"4-pose ({ps_key})"
        else:
            p_idle = fit_pose_to_cell(anchor_trim, cw, ch, base_scale, fx, fy)
            clips = build_clips_from_anchor(p_idle, fx, fy, arc_rgb, hover_y)
            mode_tag = "anchor-synth"

        idle_cx, idle_fy, vis_w, vis_h, ring_r = measure_idle_bounds(clips["idle"][0][0])
        pk = f"{fid}_portrait"
        pack_items.append((pk, portrait))

        clip_meta: dict[str, dict] = {}
        for cname, (frames, fps) in clips.items():
            ck = f"{fid}_{cname}"
            pack_items.append((ck, make_strip(frames, cw, ch)))
            clip_meta[cname] = {"key": ck, "frames": len(frames), "fps": fps}

        fighters_json[fid] = {
            "cell_w": cw,
            "cell_h": ch,
            "foot_x": fx,
            "foot_y": fy,
            "clips": clip_meta,
            "portrait_key": pk,
        }

        gp_bounds_lines.append(
            f'\t"{fid}": [{idle_cx:.1f}, {idle_fy:.1f}, {vis_w:.1f}, {vis_h:.1f}, {hover_y:.1f}, {"true" if is_ranged else "false"}, "{tier}"],'
        )
        gp_ring_lines.append(f'\t"{fid}": {ring_r:.1f},')
        gp_frame_h_lines.append(f'\t"{fid}": {float(ch):.1f},')

        proof_rows.append((
            fid,
            f"{tier} · {mode_tag}",
            portrait,
            {
                "idle": clips["idle"][0][0],
                "run": clips["run"][0][0],
                "attack1": clips["attack1"][0][2],
                "hit": clips["hit"][0][0],
                "death": clips["death"][0][-1],
            },
            (idle_cx, idle_fy, vis_w, vis_h, ring_r),
            hover_y,
        ))
        print(f"  {fid:22s} tier={tier:8s} cell={cw}x{ch} vis={vis_w:.0f}x{vis_h:.0f} ring={ring_r:.1f} [{mode_tag}]")

    pages, rects = shelf_pack(pack_items, 2048, 2048)
    page_names = []
    page_sizes = []
    for idx, pg in enumerate(pages):
        pname = f"v163_fighters_{idx}.png"
        ppath = OUT_DIR / pname
        pg.save(ppath, format="PNG", optimize=True)
        kb = ppath.stat().st_size / 1024.0
        print(f"Saved atlas page {pname}: {pg.width}x{pg.height} ({kb:.1f} KB)")
        page_names.append(pname)
        page_sizes.append([pg.width, pg.height])

        # Copy lossless .png.import template from v154_fighters_0.png.import if missing
        imp_path = OUT_DIR / f"{pname}.import"
        src_imp = OUT_DIR / "v154_fighters_0.png.import"
        if src_imp.exists() and not imp_path.exists():
            txt = src_imp.read_text(encoding="utf-8")
            txt = txt.replace("v154_fighters_0.png", pname)
            # Clear uid & hash path so Godot cleanly generates fresh unique import cache on --import
            lines = [ln for ln in txt.splitlines() if not ln.startswith("uid=") and not ln.startswith("path=") and not ln.startswith("dest_files=")]
            imp_path.write_text("\n".join(lines) + "\n", encoding="utf-8")

    meta_out = {
        "pages": page_names,
        "page_sizes": page_sizes,
        "rects": rects,
        "fighters": fighters_json,
    }
    json_path = OUT_DIR / "v163_fighters.json"
    json_path.write_text(json.dumps(meta_out, indent=2), encoding="utf-8")
    print(f"Saved metadata: {json_path.name} ({json_path.stat().st_size / 1024.0:.1f} KB)")

    # Build Contact Sheet (portrait + idle/run/attack1/hit/death over checkerboard)
    row_h = 108
    cw_disp = 136
    contact = Image.new("RGBA", (220 + 6 * cw_disp, 36 + len(proof_rows) * row_h), (20, 16, 13, 255))
    cdraw = ImageDraw.Draw(contact)
    headers = ["Fighter / Source", "Portrait", "Idle F0", "Run F0", "Attack1 F2", "Hit F0", "Death Last"]
    for i, ht in enumerate(headers):
        hx = 12 if i == 0 else (220 + (i - 1) * cw_disp + 18)
        cdraw.text((hx, 10), ht, fill=(224, 196, 136, 255))

    for ri, (fid, src_lbl, port, kfs, bounds, _hy) in enumerate(proof_rows):
        y0 = 32 + ri * row_h
        cdraw.text((12, y0 + 28), fid, fill=(242, 232, 208, 255))
        cdraw.text((12, y0 + 46), src_lbl, fill=(182, 162, 128, 255))
        cdraw.text((12, y0 + 64), f"vis {bounds[2]:.0f}x{bounds[3]:.0f}  r={bounds[4]:.1f}", fill=(142, 196, 152, 255))

        px0 = 220 + 28
        draw_checker(contact, px0, y0 + 18, 64, 64)
        contact.alpha_composite(port, (px0, y0 + 18))

        for ci, ck in enumerate(("idle", "run", "attack1", "hit", "death")):
            im_c = kfs[ck]
            bx0 = 220 + (ci + 1) * cw_disp + 4
            by0 = y0 + 4
            draw_checker(contact, bx0, by0, 128, 96)
            # Draw baseline line near bottom
            ox = bx0 + (128 - im_c.width) // 2
            oy = by0 + (96 - im_c.height) // 2
            base_y = oy + im_c.height - 2
            cdraw.line([bx0 + 4, base_y, bx0 + 123, base_y], fill=(120, 96, 62, 180), width=1)
            contact.alpha_composite(im_c, (ox, oy))

    contact_path = SCRATCH / "v163_fighters_contact.png"
    contact.save(contact_path, format="PNG")
    print(f"Saved contact proof: {contact_path}")

    # Build Lineup Proof Sheet (12 new + 4 legacy reference fighters at exact 2x GameProportions scale)
    tier_target = {"swarm": 28.0, "small": 36.0, "medium": 46.0, "large": 59.0, "colossus": 70.0}
    lineup_items = []
    for fid, _ar, _ac, tier, _pk, _pr, hover_y, _rng, _arc, _smk in ROSTER:
        row_match = [r for r in proof_rows if r[0] == fid][0]
        idle_im = row_match[3]["idle"]
        bounds = row_match[4]
        th = tier_target[tier]
        sc = (th / max(1.0, bounds[3])) * 2.0  # 2x display scale for crisp inspection
        lineup_items.append((fid, tier, idle_im, bounds, sc, hover_y, True))

    for leg_fid, leg_tier in [("imp_red", "swarm"), ("hero_knight_1", "medium"), ("undead_exec", "large"), ("mecha_golem", "colossus")]:
        lim = load_legacy_sample(leg_fid, tier_target[leg_tier] * 2.0)
        if lim is not None:
            lineup_items.append((leg_fid, leg_tier, lim, (lim.width * 0.5, lim.height - 1.0, float(lim.width), float(lim.height), 14.0), 1.0, 0.0, False))

    lw = 40 + len(lineup_items) * 116
    lh = 320
    baseline_y = 248
    lineup = Image.new("RGBA", (lw, lh), (22, 18, 14, 255))
    ldraw = ImageDraw.Draw(lineup)
    ldraw.line([16, baseline_y, lw - 16, baseline_y], fill=(186, 152, 92, 220), width=2)
    ldraw.text((20, 12), "v16.3.0 Lineup Proof (2x Arena Render Scale) — New 12 (gold labels) + 4 Legacy Refs (silver)", fill=(238, 224, 192, 255))

    for idx, (fid, tier, im_s, bounds, sc, hover_y, is_new) in enumerate(lineup_items):
        cx = 76 + idx * 116
        if is_new:
            nw = max(4, int(round(im_s.width * sc)))
            nh = max(4, int(round(im_s.height * sc)))
            rs = im_s.resize((nw, nh), Image.Resampling.NEAREST)
            ox = int(round(cx - bounds[0] * sc))
            oy = int(round(baseline_y - bounds[1] * sc - hover_y * 2.0))
            ren_h = bounds[3] * sc
            ring_r = bounds[4] * 2.0
            ldraw.ellipse([cx - ring_r, baseline_y - ring_r * 0.35, cx + ring_r, baseline_y + ring_r * 0.35], outline=(92, 210, 140, 210), width=2)
            lineup.alpha_composite(rs, (ox, oy))
            head_y = int(round(baseline_y - ren_h - hover_y * 2.0))
            ldraw.line([cx - 18, head_y, cx + 18, head_y], fill=(96, 196, 255, 200), width=1)
            cry_y = head_y - 16
            ldraw.polygon([(cx, cry_y - 5), (cx + 4, cry_y), (cx, cry_y + 5), (cx - 4, cry_y)], fill=(250, 210, 82, 255))
        else:
            ox = cx - im_s.width // 2
            oy = baseline_y - im_s.height
            lineup.alpha_composite(im_s, (ox, oy))
        col_txt = (242, 212, 134, 255) if is_new else (178, 190, 204, 255)
        ldraw.text((cx - 46, baseline_y + 18), fid[:14], fill=col_txt)
        ldraw.text((cx - 32, baseline_y + 34), tier, fill=(166, 152, 130, 255))

    lineup_path = SCRATCH / "v163_lineup_proof.png"
    lineup.save(lineup_path, format="PNG")
    print(f"Saved lineup proof: {lineup_path}")

    print("\n--- GameProportions.gd FIGHTER_TRUE_BOUNDS ---")
    for ln in gp_bounds_lines:
        print(ln)
    print("\n--- GameProportions.gd STANCE_RING_R ---")
    for ln in gp_ring_lines:
        print(ln)
    print("\n--- GameProportions.gd FIGHTER_FRAME_H ---")
    for ln in gp_frame_h_lines:
        print(ln)


if __name__ == "__main__":
    main()
