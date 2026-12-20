#!/usr/bin/env python3
"""Living Realms v15.0.0 — Perspective-Safe Dual-Scale ASSETS3 Staging Pipeline.

Reads curated assets from C:\\Users\\Neian\\Downloads\\ASSETS3 (ignoring __MACOSX junk),
applies a consistent warm palette harmonization + #1A1410 1px dark exterior outline pass
where appropriate, and writes:
  1. assets/v15_macro/   — Top-down macro assets sized for 8px/tile continent density.
                           NEVER places side-view platformer fighters here.
  2. assets/v15_arena/   — 16 complete side-view Coliseum fighters (consistent union-trimmed
                           frames + 64x64 idle0 portraits) + manifest.json.
                           Strict disk budget: < 8 MB (typically ~0.5–2 MB).

Uses lossless indexed PNG (P mode + tRNS) when unique RGBA colors <= 256, otherwise
optimized RGBA PNG (optimize=True, compress_level=9). Zero blurry scaling (NEAREST).
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
SRC_ROOT = Path(r"C:\Users\Neian\Downloads\ASSETS3")
OUT_MACRO = REPO_ROOT / "assets" / "v15_macro"
OUT_ARENA = REPO_ROOT / "assets" / "v15_arena"

OUTLINE_COL = (26, 20, 16, 255)  # #1A1410


def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


def clear_dir_pngs_json(p: Path) -> None:
    if not p.is_dir():
        return
    for f in p.iterdir():
        if f.is_file() and f.suffix.lower() in {".png", ".json"}:
            f.unlink()


def assert_not_macosx(path: Path) -> None:
    if "__MACOSX" in path.parts:
        raise ValueError(f"Refusing to read __MACOSX junk: {path}")


def load_rgba(path: Path) -> Image.Image:
    assert_not_macosx(path)
    if not path.is_file():
        raise FileNotFoundError(f"Missing source asset: {path}")
    return Image.open(path).convert("RGBA")


def clean_alpha(arr: np.ndarray, hard_alpha: bool = True, thr: int = 16) -> np.ndarray:
    out = arr.copy()
    if hard_alpha:
        out[:, :, 3] = np.where(out[:, :, 3] >= thr, 255, 0).astype(np.uint8)
        out[out[:, :, 3] == 0] = (0, 0, 0, 0)
    else:
        out[out[:, :, 3] < 4] = (0, 0, 0, 0)
    return out


def harmonize_warm(arr: np.ndarray, warmth: float = 0.08, hard_alpha: bool = True) -> np.ndarray:
    """Subtle warm espresso/parchment harmonization preserving vivid hues and alpha."""
    out = clean_alpha(arr, hard_alpha=hard_alpha)
    a = out[:, :, 3]
    mask = a > 0
    if not np.any(mask):
        return out

    rgb = out[:, :, :3].astype(np.float32) / 255.0
    # Slight warm key shift (+R, neutral G, -B) blended smoothly so blues/greens/violets stay vivid
    warm_mul = np.array([1.0 + 0.35 * warmth, 1.0 + 0.02 * warmth, 1.0 - 0.45 * warmth], dtype=np.float32)
    warped = rgb * warm_mul

    # Pull very dark ink pixels gently toward warm espresso #1A1410 instead of cold pure black
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    dark_w = np.clip((0.18 - lum) / 0.18, 0.0, 1.0)[:, :, None] * 0.45
    espresso = np.array([26.0 / 255.0, 20.0 / 255.0, 16.0 / 255.0], dtype=np.float32)
    warped = warped * (1.0 - dark_w) + np.maximum(warped, espresso) * dark_w

    blended = np.clip(rgb * (1.0 - warmth) + warped * warmth, 0.0, 1.0)
    # Apply subtle multiplier everywhere for cohesive warm feel
    blended = np.clip(blended * np.array([1.02, 1.00, 0.96], dtype=np.float32), 0.0, 1.0)
    out[mask, :3] = np.round(blended[mask] * 255.0).astype(np.uint8)
    return out


def add_outline(arr: np.ndarray, col: Tuple[int, int, int, int] = OUTLINE_COL, thr: int = 128) -> np.ndarray:
    """1px 4-connected exterior outline on transparent pixels bordering opaque pixels."""
    al = arr[:, :, 3] >= thr
    nbr = np.zeros_like(al)
    nbr[1:, :] |= al[:-1, :]
    nbr[:-1, :] |= al[1:, :]
    nbr[:, 1:] |= al[:, :-1]
    nbr[:, :-1] |= al[:, 1:]
    out = arr.copy()
    out[nbr & (~al)] = col
    return out


def save_png_optimized(im: Image.Image, dest: Path, max_lossy_colors: Optional[int] = None) -> int:
    """Save crisp PNG losslessly (indexed P+tRNS when <=256 RGBA colors), else optimized RGBA.

    If max_lossy_colors is specified and unique colors exceed 256, uses FASTOCTREE (no dither)
    while strictly preserving zero-alpha transparency.
    """
    rgba = im.convert("RGBA")
    arr = np.array(rgba, dtype=np.uint8)
    # Zero out RGB on fully transparent pixels so deflate compresses massively
    arr[arr[:, :, 3] == 0] = (0, 0, 0, 0)
    rgba = Image.fromarray(arr, "RGBA")

    # Fast check for <= 256 unique RGBA tuples -> 100% lossless P+tRNS (only if alpha is binary 0/255)
    flat = arr.reshape(-1, 4)
    uniq_alpha = np.unique(flat[:, 3])
    if len(uniq_alpha) <= 2 and set(uniq_alpha.tolist()).issubset({0, 255}):
        # Pack RGBA into uint32 for fast unique count
        packed = (
            (flat[:, 0].astype(np.uint32) << 24)
            | (flat[:, 1].astype(np.uint32) << 16)
            | (flat[:, 2].astype(np.uint32) << 8)
            | flat[:, 3].astype(np.uint32)
        )
        uniq = np.unique(packed)
        if len(uniq) <= 256:
            has_trans = 0 in uniq_alpha
            # Put transparent (0x00000000) at palette index 0
            colors = [int(c) for c in uniq if (c & 0xFF) == 255]
            if has_trans:
                palette_rgba = [(0, 0, 0, 0)]
            else:
                palette_rgba = []
            for c in colors:
                palette_rgba.append(((c >> 24) & 0xFF, (c >> 16) & 0xFF, (c >> 8) & 0xFF, 255))
            if len(palette_rgba) <= 256:
                lut = {
                    (r << 24) | (g << 16) | (b << 8) | a: idx
                    for idx, (r, g, b, a) in enumerate(palette_rgba)
                }
                # Vectorized remap via searchsorted on sorted keys
                keys = np.array(sorted(lut.keys()), dtype=np.uint32)
                vals = np.array([lut[int(k)] for k in keys], dtype=np.uint8)
                pos = np.searchsorted(keys, packed)
                idx_img = vals[pos].reshape(arr.shape[0], arr.shape[1])
                pal_im = Image.fromarray(idx_img, mode="P")
                rgb_pal: List[int] = []
                for r, g, b, _a in palette_rgba:
                    rgb_pal.extend([r, g, b])
                rgb_pal.extend([0] * (768 - len(rgb_pal)))
                pal_im.putpalette(rgb_pal)
                save_kwargs = {"optimize": True, "compress_level": 9}
                if has_trans:
                    save_kwargs["transparency"] = 0
                pal_im.save(dest, format="PNG", **save_kwargs)
                return dest.stat().st_size

    if max_lossy_colors is not None:
        q = rgba.quantize(colors=max_lossy_colors, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
        q.save(dest, format="PNG", optimize=True, compress_level=9)
        return dest.stat().st_size

    rgba.save(dest, format="PNG", optimize=True, compress_level=9)
    return dest.stat().st_size


def union_bbox(frames: List[Image.Image], alpha_thr: int = 8) -> Tuple[int, int, int, int]:
    ux0, uy0, ux1, uy1 = 99999, 99999, 0, 0
    for f in frames:
        a = np.array(f.convert("RGBA"))[:, :, 3] > alpha_thr
        if not np.any(a):
            continue
        ys = np.where(a.any(axis=1))[0]
        xs = np.where(a.any(axis=0))[0]
        ux0 = min(ux0, int(xs[0]))
        ux1 = max(ux1, int(xs[-1]) + 1)
        uy0 = min(uy0, int(ys[0]))
        uy1 = max(uy1, int(ys[-1]) + 1)
    if ux1 <= ux0 or uy1 <= uy0:
        return (0, 0, frames[0].width, frames[0].height)
    return (ux0, uy0, ux1, uy1)


def fit_nearest_into_canvas(
    im: Image.Image,
    cw: int,
    ch: int,
    pad: int = 2,
    bottom_align: bool = True,
) -> Image.Image:
    inner_w = max(1, cw - pad * 2)
    inner_h = max(1, ch - pad * 2)
    sc = min(inner_w / max(1, im.width), inner_h / max(1, im.height))
    nw = max(1, int(round(im.width * sc)))
    nh = max(1, int(round(im.height * sc)))
    resized = im.resize((nw, nh), Image.NEAREST)
    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    dx = (cw - nw) // 2
    dy = (ch - pad - nh) if bottom_align else (ch - nh) // 2
    canvas.alpha_composite(resized, (dx, dy))
    return canvas


def process_frame_arr(im: Image.Image, outline: bool = True, hard_alpha: bool = True, warmth: float = 0.08) -> Image.Image:
    arr = np.array(im.convert("RGBA"), dtype=np.uint8)
    arr = harmonize_warm(arr, warmth=warmth, hard_alpha=hard_alpha)
    if outline:
        arr = add_outline(arr, OUTLINE_COL, thr=128)
    return Image.fromarray(arr, "RGBA")


# ---------------------------------------------------------------------------
# 1. TOP-DOWN MACRO STAGING (assets/v15_macro/)
# ---------------------------------------------------------------------------

def stage_macro() -> Dict[str, str]:
    ensure_dir(OUT_MACRO)
    clear_dir_pngs_json(OUT_MACRO)
    staged: Dict[str, str] = {}

    def emit(key: str, filename: str, im: Image.Image, outline: bool = True, hard_alpha: bool = True, warmth: float = 0.07) -> None:
        out_im = process_frame_arr(im, outline=outline, hard_alpha=hard_alpha, warmth=warmth)
        sz = save_png_optimized(out_im, OUT_MACRO / filename)
        staged[key] = filename
        print(f"  [macro] {key:20s} -> {filename:24s} {out_im.width:4d}x{out_im.height:<4d} ({sz:7d} B)")

    # Tileable sheets: downscaled 0.5x NEAREST for 8px/tile continent density; NO outline on seamless tile sheets
    wt = load_rgba(SRC_ROOT / "WaterTiles-6frames.png")
    emit("water_tiles_6f", "water_tiles_6f.png", wt.resize((wt.width // 2, wt.height // 2), Image.NEAREST), outline=False, warmth=0.04)

    aa = load_rgba(SRC_ROOT / "AnimatedTreeFree" / "AnimatedAutum.png")
    # 16 frames of 64x64 -> 16 frames of 32x32 (512x32)
    aa_half = aa.resize((aa.width // 2, aa.height // 2), Image.NEAREST)
    aa_frames = [process_frame_arr(aa_half.crop((i * 32, 0, (i + 1) * 32, 32)), outline=True, hard_alpha=False, warmth=0.08) for i in range(16)]
    aa_strip = Image.new("RGBA", (16 * 32, 32), (0, 0, 0, 0))
    for i, fr in enumerate(aa_frames):
        aa_strip.alpha_composite(fr, (i * 32, 0))
    sz = save_png_optimized(aa_strip, OUT_MACRO / "tree_autumn_strip.png")
    staged["tree_autumn_strip"] = "tree_autumn_strip.png"
    print(f"  [macro] {'tree_autumn_strip':20s} -> {'tree_autumn_strip.png':24s} {aa_strip.width:4d}x{aa_strip.height:<4d} ({sz:7d} B)")

    fd = load_rgba(SRC_ROOT / "AnimatedTreeFree" / "Freedecorations.png")
    emit("decor_free", "decor_free.png", fd, outline=True, hard_alpha=False, warmth=0.07)

    pl = load_rgba(SRC_ROOT / "Plants.png")
    emit("plants_sheet", "plants_sheet.png", pl.resize((pl.width // 2, pl.height // 2), Image.NEAREST), outline=False, warmth=0.07)

    pr = load_rgba(SRC_ROOT / "Props.png")
    emit("props_sheet", "props_sheet.png", pr.resize((pr.width // 2, pr.height // 2), Image.NEAREST), outline=False, warmth=0.08)

    wl = load_rgba(SRC_ROOT / "Wall.png")
    emit("wall_sheet", "wall_sheet.png", wl.resize((wl.width // 2, wl.height // 2), Image.NEAREST), outline=False, warmth=0.06)

    # Portal strip: 17 frames of 192x112 -> 17 frames of 96x56 (1632x56); preserve soft star/moon glow alpha!
    pt = load_rgba(SRC_ROOT / "portal-Sheet.png")
    pt_n = pt.width // 192
    pt_fw, pt_fh = 96, 56
    pt_strip = Image.new("RGBA", (pt_n * pt_fw, pt_fh), (0, 0, 0, 0))
    for i in range(pt_n):
        fr = pt.crop((i * 192, 0, (i + 1) * 192, pt.height)).resize((pt_fw, pt_fh), Image.NEAREST)
        fr_proc = process_frame_arr(fr, outline=True, hard_alpha=False, warmth=0.06)
        pt_strip.alpha_composite(fr_proc, (i * pt_fw, 0))
    sz = save_png_optimized(pt_strip, OUT_MACRO / "portal_strip.png")
    staged["portal_strip"] = "portal_strip.png"
    print(f"  [macro] {'portal_strip':20s} -> {'portal_strip.png':24s} {pt_strip.width:4d}x{pt_strip.height:<4d} ({sz:7d} B)")

    # Pet Dogs Pack: 6 breeds, 8-frame run strip from 100x100 -> compact 24x24 frames (192x24)
    dog_specs = [
        ("dog_golden", "Dog-1-Golden-Retriever/Golden-Retriever-run.png"),
        ("dog_akita", "Dog-2-Akita/Akita-run.png"),
        ("dog_dane", "Dog-3-Great-Dane/Great-Dane-run.png"),
        ("dog_schnauzer", "Dog-4-Schnauzer/Schnauzer-run.png"),
        ("dog_bernard", "Dog-5-Saint-Bernard/Saint-Bernard-run.png"),
        ("dog_husky", "Dog-6-Siberian-Husky/Siberian-Husky-run.png"),
    ]
    dog_sz = 24
    for dkey, drel in dog_specs:
        d_im = load_rgba(SRC_ROOT / "Pet Dogs Pack" / drel)
        n_f = d_im.width // 100
        raw_frames = [d_im.crop((i * 100, 0, (i + 1) * 100, d_im.height)) for i in range(n_f)]
        ux0, uy0, ux1, uy1 = union_bbox(raw_frames)
        bw, bh = ux1 - ux0, uy1 - uy0
        inner = dog_sz - 4  # 2px margin on each side for 1px outline
        sc = min(inner / max(1, bw), inner / max(1, bh))
        strip = Image.new("RGBA", (n_f * dog_sz, dog_sz), (0, 0, 0, 0))
        for i, fr in enumerate(raw_frames):
            cropped = fr.crop((ux0, uy0, ux1, uy1))
            nw = max(1, int(round(cropped.width * sc)))
            nh = max(1, int(round(cropped.height * sc)))
            rs = cropped.resize((nw, nh), Image.NEAREST)
            cell = Image.new("RGBA", (dog_sz, dog_sz), (0, 0, 0, 0))
            cell.alpha_composite(rs, ((dog_sz - nw) // 2, dog_sz - 2 - nh))
            cell = process_frame_arr(cell, outline=True, hard_alpha=True, warmth=0.07)
            strip.alpha_composite(cell, (i * dog_sz, 0))
        fn = f"{dkey}.png"
        sz = save_png_optimized(strip, OUT_MACRO / fn)
        staged[dkey] = fn
        print(f"  [macro] {dkey:20s} -> {fn:24s} {strip.width:4d}x{strip.height:<4d} ({sz:7d} B)")

    # Trees_seperated.png: 5 complete middle-row trees + 5 matching stumps (no detached parts/shadows)
    ts = load_rgba(SRC_ROOT / "Trees_seperated.png")
    tree_crops = [
        # (bbox, target_max_dim)
        ((18, 307, 92, 416), 36),    # tree_sep_0: autumn broadleaf
        ((102, 310, 196, 416), 36),  # tree_sep_1: teal oak
        ((199, 316, 255, 416), 34),  # tree_sep_2: golden birch
        ((268, 321, 315, 413), 32),  # tree_sep_3: highland pine
        ((330, 273, 509, 439), 48),  # tree_sep_4: giant ancient willow/oak
        ((47, 435, 73, 460), 14),    # tree_sep_5: autumn stump
        ((137, 435, 165, 461), 14),  # tree_sep_6: teal oak stump
        ((221, 442, 238, 462), 12),  # tree_sep_7: birch stump
        ((283, 436, 300, 458), 12),  # tree_sep_8: pine stump
        ((403, 442, 456, 495), 22),  # tree_sep_9: ancient willow stump
    ]
    for idx, (box, max_d) in enumerate(tree_crops):
        part = ts.crop(box)
        sc = max_d / max(part.width, part.height)
        nw = max(4, int(round(part.width * sc)))
        nh = max(4, int(round(part.height * sc)))
        rs = part.resize((nw, nh), Image.NEAREST)
        canvas = Image.new("RGBA", (nw + 2, nh + 2), (0, 0, 0, 0))
        canvas.alpha_composite(rs, (1, 1))
        key = f"tree_sep_{idx}"
        fn = f"{key}.png"
        emit(key, fn, canvas, outline=True, hard_alpha=True, warmth=0.07)

    return staged


# ---------------------------------------------------------------------------
# 2. SIDE-VIEW COLISEUM & PORTRAITS (assets/v15_arena/)
# ---------------------------------------------------------------------------

# Strip-based fighter definitions:
# fighter_id -> (relative_dir, frame_w, {clip_name: (filename, fps, loop)})
STRIP_FIGHTERS: Dict[str, Tuple[str, int, Dict[str, Tuple[str, int, bool]]]] = {
    "hero_knight_1": (
        "Hero Knight/Sprites", 180,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 14, False),
            "attack2": ("Attack2.png", 14, False),
            "hit": ("Take Hit.png", 10, False),
            "death": ("Death.png", 10, False),
        },
    ),
    "medieval_king_2": (
        "Medieval King Pack 2/Sprites", 160,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 12, False),
            "attack2": ("Attack2.png", 12, False),
            "hit": ("Take Hit.png", 10, False),
            "death": ("Death.png", 9, False),
        },
    ),
    "medieval_warrior_2": (
        "Medieval Warrior Pack 2/Sprites", 150,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 12, False),
            "attack2": ("Attack2.png", 12, False),
            "hit": ("Take Hit.png", 10, False),
            "death": ("Death.png", 9, False),
        },
    ),
    "medieval_warrior_3": (
        "Medieval Warrior Pack 3/Sprites", 135,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 11, True),
            "attack1": ("Attack1.png", 12, False),
            "attack2": ("Attack2.png", 12, False),
            "hit": ("Get Hit.png", 10, False),
            "death": ("Death.png", 10, False),
        },
    ),
    "martial_hero_1": (
        "Martial Hero/Sprites", 200,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 14, False),
            "attack2": ("Attack2.png", 14, False),
            "hit": ("Take Hit.png", 10, False),
            "death": ("Death.png", 9, False),
        },
    ),
    "martial_hero_2": (
        "Martial Hero 2/Sprites", 200,
        {
            "idle": ("Idle.png", 8, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 12, False),
            "attack2": ("Attack2.png", 12, False),
            "hit": ("Take hit.png", 10, False),
            "death": ("Death.png", 10, False),
        },
    ),
    "huntress_1": (
        "Huntress/Sprites", 150,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 13, False),
            "attack2": ("Attack2.png", 13, False),
            "hit": ("Take hit.png", 10, False),
            "death": ("Death.png", 10, False),
        },
    ),
    "huntress_2": (
        "Huntress 2/Sprites/Character", 100,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack.png", 13, False),
            "hit": ("Get Hit.png", 10, False),
            "death": ("Death.png", 10, False),
        },
    ),
    "wizard": (
        "Wizard Pack", 231,
        {
            "idle": ("Idle.png", 9, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 13, False),
            "attack2": ("Attack2.png", 13, False),
            "hit": ("Hit.png", 10, False),
            "death": ("Death.png", 10, False),
        },
    ),
    "evil_wizard_1": (
        "Evil Wizard/Sprites", 150,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Move.png", 12, True),
            "attack1": ("Attack.png", 13, False),
            "hit": ("Take Hit.png", 10, False),
            "death": ("Death.png", 9, False),
        },
    ),
    "evil_wizard_2": (
        "EVil Wizard 2/Sprites", 250,
        {
            "idle": ("Idle.png", 10, True),
            "run": ("Run.png", 12, True),
            "attack1": ("Attack1.png", 13, False),
            "attack2": ("Attack2.png", 13, False),
            "hit": ("Take hit.png", 10, False),
            "death": ("Death.png", 10, False),
        },
    ),
    "slime": (
        "Monsters Creatures Fantasy 2/Slime", 156,
        {
            "idle": ("idle.png", 10, True),
            "run": ("walk.png", 10, True),
            "attack1": ("attack.png", 14, False),
            "hit": ("hurt.png", 9, False),
            "death": ("death.png", 10, False),
        },
    ),
    "mimic": (
        "Monsters Creatures Fantasy 2/Mimic", 146,
        {
            "idle": ("idle_transformed.png", 10, True),
            "run": ("walk.png", 10, True),
            "attack1": ("attack_1.png", 13, False),
            "hit": ("hurt.png", 9, False),
            "death": ("death.png", 9, False),
        },
    ),
    "bat": (
        "Monsters Creatures Fantasy 2/Bat", 87,
        {
            "idle": ("fly.png", 11, True),
            "run": ("fly.png", 13, True),
            "attack1": ("attack.png", 13, False),
            "hit": ("hurt.png", 10, False),
            "death": ("death.png", 9, False),
        },
    ),
}

# Individual-frame fighter definitions (imp_axe_demon packs)
# Note: imp_red 50x48 frames align to 100x65 canvas via exact foot offset (+15, +17)
FRAME_FIGHTERS = {
    "imp_red": {
        "dir": "imp_axe_demon/imp_red",
        "canvas": (100, 65),
        "offsets": {"50x48": (15, 17), "100x65": (0, 0)},
        "clips": {
            "idle": ("ready", 10, True),
            "run": ("run", 12, True),
            "attack1": ("attack1", 12, False),
            "attack2": ("attack2", 12, False),
            "hit": ("hit", 10, False),
            "death": ("fall_back", 9, False),
        },
    },
    "demon_axe_red": {
        "dir": "imp_axe_demon/demon_axe_red",
        "canvas": (100, 80),
        "offsets": {"100x80": (0, 0)},
        "clips": {
            "idle": ("ready", 10, True),
            "run": ("run", 12, True),
            "attack1": ("attack1", 12, False),
            "attack2": ("attack2", 12, False),
            "hit": ("hit", 10, False),
            "death": ("dead", 9, False),
        },
    },
}


def load_individual_clip(dp: Path, prefix: str, canvas_sz: Tuple[int, int], offsets: Dict[str, Tuple[int, int]]) -> List[Image.Image]:
    files = sorted(
        [f for f in dp.glob(f"{prefix}_*.png") if f.is_file() and f.stem.split("_")[-1].isdigit()],
        key=lambda x: int(x.stem.split("_")[-1]),
    )
    if not files:
        raise FileNotFoundError(f"No frames matching {prefix}_*.png in {dp}")
    out: List[Image.Image] = []
    for f in files:
        im = load_rgba(f)
        key = f"{im.width}x{im.height}"
        if key not in offsets:
            raise ValueError(f"Unexpected frame size {key} for {f}")
        dx, dy = offsets[key]
        cv = Image.new("RGBA", canvas_sz, (0, 0, 0, 0))
        cv.alpha_composite(im, (dx, dy))
        out.append(cv)
    return out


def export_fighter(
    fid: str,
    clip_frames: Dict[str, List[Image.Image]],
    clip_meta: Dict[str, Tuple[int, bool]],
) -> Dict:
    all_frames: List[Image.Image] = []
    for frs in clip_frames.values():
        all_frames.extend(frs)

    # Consistent union bbox across all clips + 2px transparent pad so 1px outline never clips
    ux0, uy0, ux1, uy1 = union_bbox(all_frames, alpha_thr=8)
    raw_w = ux1 - ux0
    raw_h = uy1 - uy0
    pad = 2
    fw = raw_w + pad * 2
    fh = raw_h + pad * 2

    manifest_clips: Dict[str, Dict] = {}
    total_bytes = 0
    processed_idle0: Optional[Image.Image] = None

    for cname, frs in clip_frames.items():
        fps, loop = clip_meta[cname]
        strip = Image.new("RGBA", (fw * len(frs), fh), (0, 0, 0, 0))
        for i, fr in enumerate(frs):
            cropped = fr.crop((ux0, uy0, ux1, uy1))
            cell = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
            cell.alpha_composite(cropped, (pad, pad))
            cell_proc = process_frame_arr(cell, outline=True, hard_alpha=True, warmth=0.06)
            strip.alpha_composite(cell_proc, (i * fw, 0))
            if cname == "idle" and i == 0:
                processed_idle0 = cell_proc
        fn = f"{fid}_{cname}.png"
        total_bytes += save_png_optimized(strip, OUT_ARENA / fn)
        manifest_clips[cname] = {
            "file": fn,
            "frames": len(frs),
            "fps": fps,
            "loop": loop,
        }

    # Portrait 64x64 from tightly cropped idle frame 0
    if processed_idle0 is None:
        raise RuntimeError(f"Fighter {fid} missing idle frame 0")
    px0, py0, px1, py1 = union_bbox([processed_idle0], alpha_thr=8)
    idle_tight = processed_idle0.crop((px0, py0, px1, py1))
    portrait = fit_nearest_into_canvas(idle_tight, 64, 64, pad=3, bottom_align=True)
    port_fn = f"{fid}_portrait.png"
    total_bytes += save_png_optimized(portrait, OUT_ARENA / port_fn)

    print(
        f"  [arena] {fid:20s} frame={fw:3d}x{fh:<3d} clips={len(manifest_clips)} "
        f"total={total_bytes / 1024:6.1f} KB"
    )
    return {
        "frame_w": fw,
        "frame_h": fh,
        "portrait": port_fn,
        "clips": manifest_clips,
    }


def stage_arena() -> Dict[str, Dict]:
    ensure_dir(OUT_ARENA)
    clear_dir_pngs_json(OUT_ARENA)
    manifest: Dict[str, Dict] = {}

    for fid, (rel_dir, frame_w, clips) in STRIP_FIGHTERS.items():
        dp = SRC_ROOT / rel_dir
        clip_frames: Dict[str, List[Image.Image]] = {}
        clip_meta: Dict[str, Tuple[int, bool]] = {}
        for cname, (fn, fps, loop) in clips.items():
            sheet = load_rgba(dp / fn)
            if sheet.width % frame_w != 0:
                raise ValueError(f"{fid}/{cname}: width {sheet.width} not divisible by {frame_w}")
            n_f = sheet.width // frame_w
            clip_frames[cname] = [
                sheet.crop((i * frame_w, 0, (i + 1) * frame_w, sheet.height))
                for i in range(n_f)
            ]
            clip_meta[cname] = (fps, loop)
        manifest[fid] = export_fighter(fid, clip_frames, clip_meta)

    for fid, spec in FRAME_FIGHTERS.items():
        dp = SRC_ROOT / spec["dir"]
        clip_frames = {}
        clip_meta = {}
        for cname, (prefix, fps, loop) in spec["clips"].items():
            clip_frames[cname] = load_individual_clip(dp, prefix, spec["canvas"], spec["offsets"])
            clip_meta[cname] = (fps, loop)
        manifest[fid] = export_fighter(fid, clip_frames, clip_meta)

    manifest_path = OUT_ARENA / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return manifest


def dir_stats(d: Path) -> Tuple[int, int]:
    files = [f for f in d.iterdir() if f.is_file()]
    return len(files), sum(f.stat().st_size for f in files)


def main() -> int:
    if not SRC_ROOT.is_dir():
        print(f"ERROR: Source directory not found: {SRC_ROOT}", file=sys.stderr)
        return 1

    print("=== Staging Top-Down Macro (assets/v15_macro/) ===")
    macro = stage_macro()
    m_cnt, m_bytes = dir_stats(OUT_MACRO)
    print(f"Macro summary: {len(macro)} keys, {m_cnt} files, {m_bytes:,} bytes ({m_bytes / 1024:.1f} KB)\n")

    print("=== Staging Side-View Coliseum & Portraits (assets/v15_arena/) ===")
    manifest = stage_arena()
    a_cnt, a_bytes = dir_stats(OUT_ARENA)
    a_mb = a_bytes / (1024 * 1024)
    print(f"Arena summary: {len(manifest)} fighters, {a_cnt} files, {a_bytes:,} bytes ({a_mb:.2f} MB)")

    if a_bytes >= 8 * 1024 * 1024:
        print(f"ERROR: assets/v15_arena/ exceeded 8 MB cap ({a_mb:.2f} MB)!", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
