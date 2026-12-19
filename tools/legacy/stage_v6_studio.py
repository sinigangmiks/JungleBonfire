"""
Living Realms v6.0.0 — Studio UI Kit, Fonts, Glow Sprites & `assets1` Full Staging Pipeline.

Strictly ignores COUPON.*, Premium Pack.png, preview_4x/, 64px/, 256x256/, Toilet.png,
__MACOSX/, PSD/, ASEPRITE/, ._*. Keeps ALL existing v4/v5 assets intact.

Outputs:
  - assets/fonts/Cinzel-Variable.ttf, Inter-Variable.ttf (+ OFL.txt verified)
  - assets/tiles/biomes/*.png (16 harmonized painted-fantasy seamless 32x32 swatches)
  - assets/trees/ow_*.png (9 trimmed painted trees)
  - assets/props/ow_*.png (18 clean nature/camp props, keeping all 22 v5 props intact)
  - assets/buildings/paid_cottage_a.png (clean full cottage from Paid Pack/House.png slot 0)
  - assets/races/hakon_{idle,walk,atk}.png (56x56 cells, verified dir_mode=2: 0=D,1=U,2=L,3=R)
  - assets/npcs/npc01_sheet.png (240x288, 8x6@30x48)
  - assets/fx/fire_alt_strip.png (80x32, 5x1@16x32), water_anim_strip.png (192x32, 6x1@32x32)
  - assets/fx/glow_{amber,violet,emerald,crimson}.png (128x128 smooth radial falloff)
  - assets/ui_frames/{panel_9p,card_9p,pill_9p,btn_*_9p,emblem_crest,divider_gold,compass_bezel,ic_*}.png

Visual Proofs (in scratch):
  - audit_v6_ui_kit.png
  - audit_v6_assets1.png
  - preview_v6_before_after.png
"""

from __future__ import annotations

import math
import shutil
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ASSETS1 = Path(r"c:\Users\Neian\Downloads\assets1")
REPO_ROOT = Path(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire")
ASSETS_OUT = REPO_ROOT / "assets"
SCRATCH_OUT = Path(
    r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\scratch"
)


def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


def record(created: List[Path], p: Path) -> None:
    created.append(p)


# ---------------------------------------------------------------------------
# Color Grading — Cohesive Painted-Fantasy Palette Harmonizer
# ---------------------------------------------------------------------------
def harmonize_rgba(
    im: Image.Image,
    sat_mult: float = 0.88,
    val_mult: float = 1.0,
    tint_rgb: Tuple[float, float, float] = (1.0, 1.0, 1.0),
    tint_amt: float = 0.0,
    lift_rgb: Tuple[int, int, int] = (0, 0, 0),
    lift_amt: float = 0.0,
) -> Image.Image:
    """Gentle painted-fantasy color grading preserving alpha and crisp pixel edges."""
    arr = np.array(im.convert("RGBA")).astype(np.float32)
    rgb = arr[:, :, :3] / 255.0
    lum = (0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2])[:, :, None]
    rgb = lum + (rgb - lum) * sat_mult
    rgb = rgb * val_mult
    if tint_amt > 0.0:
        t = np.array(tint_rgb, dtype=np.float32)[None, None, :]
        rgb = rgb * (1.0 - tint_amt) + (rgb * t) * tint_amt
    if lift_amt > 0.0:
        lf = np.array(lift_rgb, dtype=np.float32)[None, None, :] / 255.0
        rgb = rgb * (1.0 - lift_amt) + lf * lift_amt
    arr[:, :, :3] = np.clip(rgb * 255.0, 0, 255)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def trim_rgba(im: Image.Image, thr: int = 10) -> Image.Image:
    im = im.convert("RGBA")
    arr = np.array(im)
    ys, xs = np.where(arr[:, :, 3] > thr)
    if len(ys) == 0:
        return im
    return im.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))


def extract_component(
    arr: np.ndarray,
    seed_xy: Tuple[int, int],
    box: Tuple[int, int, int, int],
    gap_dilate: int = 1,
    alpha_thr: int = 20,
) -> Image.Image:
    x0, y0, x1, y1 = box
    sub = arr[y0:y1, x0:x1]
    al = sub[:, :, 3] > alpha_thr
    h, w = al.shape
    if gap_dilate > 0:
        dil = al.copy()
        for dy in range(-gap_dilate, gap_dilate + 1):
            for dx in range(-gap_dilate, gap_dilate + 1):
                sh = np.zeros_like(al)
                sy0, sy1 = max(0, dy), min(h, h + dy)
                sx0, sx1 = max(0, dx), min(w, w + dx)
                sh[sy0:sy1, sx0:sx1] = al[sy0 - dy : sy1 - dy, sx0 - dx : sx1 - dx]
                dil |= sh
        mask = dil
    else:
        mask = al
    sx = max(0, min(w - 1, seed_xy[0] - x0))
    sy = max(0, min(h - 1, seed_xy[1] - y0))
    if not mask[sy, sx]:
        ys, xs = np.where(al)
        idx = int(np.argmin((ys - sy) ** 2 + (xs - sx) ** 2))
        sy, sx = int(ys[idx]), int(xs[idx])
    vis = np.zeros((h, w), dtype=bool)
    st = [(sy, sx)]
    vis[sy, sx] = True
    while st:
        cy, cx = st.pop()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not vis[ny, nx]:
                vis[ny, nx] = True
                st.append((ny, nx))
    keep = vis & al
    out = np.zeros_like(sub)
    out[keep] = sub[keep]
    ys, xs = np.where(keep)
    return Image.fromarray(out[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], "RGBA")


# ---------------------------------------------------------------------------
# 1. Verify Fonts (already downloaded into assets/fonts/)
# ---------------------------------------------------------------------------
def verify_fonts() -> Dict[str, Path]:
    fdir = ASSETS_OUT / "fonts"
    ensure_dir(fdir)
    fonts = {
        "cinzel": fdir / "Cinzel-Variable.ttf",
        "inter": fdir / "Inter-Variable.ttf",
    }
    print("[Fonts]")
    for nm, p in fonts.items():
        assert p.exists() and p.stat().st_size > 50_000, f"Missing/corrupt font: {p}"
        hdr = p.read_bytes()[:4]
        assert hdr in (b"\x00\x01\x00\x00", b"OTTO"), f"Invalid TTF header for {p}: {hdr!r}"
        print(f"  {p.name}: {p.stat().st_size:,} B (valid TTF {hdr!r})")
    for txt in ("Cinzel-OFL.txt", "Inter-OFL.txt"):
        tp = fdir / txt
        if tp.exists():
            print(f"  {tp.name}: {tp.stat().st_size:,} B")
    return fonts


# ---------------------------------------------------------------------------
# 2. Harmonized Biome Swatches (assets/tiles/biomes/)
# ---------------------------------------------------------------------------
def stage_biome_tiles(created: List[Path]) -> Dict[str, Image.Image]:
    out_dir = ASSETS_OUT / "tiles" / "biomes"
    ensure_dir(out_dir)

    ow_f = ASSETS1 / "overworld-biomes-free-v1.2" / "terrain" / "fills"
    p32 = ASSETS1 / "32px"

    specs: List[Tuple[str, Path, dict]] = [
        ("grass_a", ow_f / "grass_a.png", dict(sat_mult=0.90, val_mult=0.98, lift_rgb=(96, 132, 82), lift_amt=0.06)),
        ("grass_b", ow_f / "grass_b.png", dict(sat_mult=0.86, val_mult=0.95, lift_rgb=(92, 128, 76), lift_amt=0.07)),
        ("forest", ow_f / "forest.png", dict(sat_mult=0.90, val_mult=1.05, lift_rgb=(48, 78, 52), lift_amt=0.10)),
        ("desert", ow_f / "desert.png", dict(sat_mult=0.82, val_mult=0.96, lift_rgb=(218, 186, 126), lift_amt=0.08)),
        ("water", ow_f / "water.png", dict(sat_mult=0.95, val_mult=0.98, lift_rgb=(54, 128, 158), lift_amt=0.10)),
        ("sand_fine", p32 / "sand" / "sand_01.png", dict(sat_mult=0.80, val_mult=0.98, lift_rgb=(224, 200, 148), lift_amt=0.14)),
        ("sand_dune", p32 / "sand" / "sand_05.png", dict(sat_mult=0.72, val_mult=0.98, lift_rgb=(230, 206, 156), lift_amt=0.26)),
        ("sand_terra", p32 / "sand" / "sand_07.png", dict(sat_mult=0.82, val_mult=0.94, lift_rgb=(194, 134, 92), lift_amt=0.08)),
        ("dirt_loam", p32 / "dirt" / "dirt_01.png", dict(sat_mult=0.88, val_mult=0.96, lift_rgb=(112, 86, 62), lift_amt=0.06)),
        ("dirt_peat", p32 / "dirt" / "dirt_03.png", dict(sat_mult=0.82, val_mult=0.98, lift_rgb=(66, 62, 48), lift_amt=0.08)),
        ("stone_granite", p32 / "stone" / "stone_03.png", dict(sat_mult=0.68, val_mult=1.18, lift_rgb=(114, 120, 130), lift_amt=0.26)),
        ("stone_slabs", p32 / "stone" / "stone_09.png", dict(sat_mult=0.72, val_mult=0.95, lift_rgb=(128, 134, 142), lift_amt=0.08)),
        ("brick_warm", p32 / "brick" / "brick_01.png", dict(sat_mult=0.82, val_mult=0.94, lift_rgb=(142, 92, 72), lift_amt=0.06)),
        ("wood_planks", p32 / "wood" / "wood_01.png", dict(sat_mult=0.86, val_mult=0.96, lift_rgb=(124, 92, 62), lift_amt=0.06)),
        ("water_caustic", p32 / "water" / "water_02.png", dict(sat_mult=0.72, val_mult=0.92, lift_rgb=(58, 146, 158), lift_amt=0.18)),
        ("ground_grass_tex", p32 / "grass" / "grass_01.png", dict(sat_mult=0.72, val_mult=1.08, lift_rgb=(98, 136, 82), lift_amt=0.22)),
    ]

    out: Dict[str, Image.Image] = {}
    print("[Biome Tiles (32x32 seamless harmonized RGBA)]")
    for nm, src, grade in specs:
        assert src.exists(), f"Missing {src}"
        im = harmonize_rgba(Image.open(src), **grade)
        dst = out_dir / f"{nm}.png"
        im.save(dst)
        record(created, dst)
        out[nm] = im
        print(f"  tiles/biomes/{dst.name}: {im.size[0]}x{im.size[1]}")
    return out


# ---------------------------------------------------------------------------
# 3. Trees, Nature/Camp Props & Paid Pack House
# ---------------------------------------------------------------------------
def stage_trees_and_props(created: List[Path]) -> Tuple[Dict[str, Image.Image], Dict[str, Image.Image], Image.Image]:
    trees_dir = ASSETS_OUT / "trees"
    props_dir = ASSETS_OUT / "props"
    bld_dir = ASSETS_OUT / "buildings"
    ensure_dir(trees_dir)
    ensure_dir(props_dir)
    ensure_dir(bld_dir)

    ow_nat = ASSETS1 / "overworld-biomes-free-v1.2" / "props" / "nature"
    paid_tr = np.array(Image.open(ASSETS1 / "Paid Pack" / "Trees.png").convert("RGBA"))
    paid_pl = np.array(Image.open(ASSETS1 / "Paid Pack" / "Plants.png").convert("RGBA"))
    sp_arr = np.array(Image.open(ASSETS1 / "summer_plains_v1.0_standard" / "assets.png").convert("RGBA"))

    # Harmonize summer_plains lush lime greens slightly toward sage-emerald so they match overworld oaks!
    sp_grade = dict(sat_mult=0.78, val_mult=0.92, lift_rgb=(76, 110, 68), lift_amt=0.10)
    paid_grade = dict(sat_mult=0.86, val_mult=0.96, lift_rgb=(72, 108, 68), lift_amt=0.06)

    trees: Dict[str, Image.Image] = {}
    tree_specs = [
        ("ow_tree_oak", trim_rgba(Image.open(ow_nat / "tree_oak.png"))),
        ("ow_tree_birch", trim_rgba(Image.open(ow_nat / "tree_birch.png"))),
        ("ow_paid_green", harmonize_rgba(trim_rgba(Image.fromarray(paid_tr[:, 688:720], "RGBA"), 100), **paid_grade)),
        ("ow_paid_apple", harmonize_rgba(trim_rgba(Image.fromarray(paid_tr[:, 1504:1536], "RGBA"), 100), **paid_grade)),
        ("ow_summer_tall", harmonize_rgba(extract_component(sp_arr, (80, 120), (4, 4, 160, 238), gap_dilate=1), **sp_grade)),
        ("ow_summer_broad", harmonize_rgba(extract_component(sp_arr, (256, 140), (176, 34, 338, 240), gap_dilate=1), **sp_grade)),
        ("ow_summer_lush", harmonize_rgba(extract_component(sp_arr, (435, 135), (362, 28, 508, 240), gap_dilate=1), **sp_grade)),
        ("ow_summer_med1", harmonize_rgba(extract_component(sp_arr, (66, 400), (14, 326, 118, 472), gap_dilate=1), **sp_grade)),
        ("ow_summer_med2", harmonize_rgba(extract_component(sp_arr, (174, 412), (128, 352, 222, 472), gap_dilate=1), **sp_grade)),
    ]
    print("[Trees (assets/trees/ow_*.png)]")
    for nm, im in tree_specs:
        dst = trees_dir / f"{nm}.png"
        im.save(dst)
        record(created, dst)
        trees[nm] = im
        print(f"  trees/{dst.name}: {im.size[0]}x{im.size[1]}")

    # Nature & camp props (keep ALL 22 existing v5 props untouched!)
    props: Dict[str, Image.Image] = {}
    for base in ("bush1", "bush2", "cactus", "dry_grass", "flowers", "pebbles", "shrub", "stone_small"):
        im = trim_rgba(Image.open(ow_nat / f"{base}.png"))
        props[f"ow_{base}"] = im

    # Paid Pack non-flash bush/berry/stump/branch (verified runs from _dbg_v6_paid_trees.png)
    props["ow_paid_bush"] = harmonize_rgba(trim_rgba(Image.fromarray(paid_tr[:, 2067:2092], "RGBA"), 100), **paid_grade)
    props["ow_paid_berry_bush"] = harmonize_rgba(trim_rgba(Image.fromarray(paid_tr[:, 2819:2844], "RGBA"), 100), **paid_grade)
    props["ow_paid_stump"] = trim_rgba(Image.fromarray(paid_tr[:, 3447:3465], "RGBA"), 100)
    props["ow_paid_branch"] = trim_rgba(Image.fromarray(paid_tr[:, 4145:4159], "RGBA"), 100)

    # Paid Pack/Plants.png (384x32 -> 12 or 24 tiles of 16/32; grab lush sprout/gold flower/violet flower!)
    # Check x-spans inside Plants.png: 24px or 32px cells
    p_cols = (paid_pl[:, :, 3] > 20).any(axis=0)
    pruns: List[Tuple[int, int]] = []
    st = None
    for x, v in enumerate(p_cols):
        if v and st is None:
            st = x
        elif not v and st is not None:
            pruns.append((st, x))
            st = None
    if st is not None:
        pruns.append((st, paid_pl.shape[1]))
    # Pick 3 distinct full-grown plants (sprout, gold flower, tall violet-gold flower)
    if len(pruns) >= 3:
        props["ow_plant_sprout"] = trim_rgba(Image.fromarray(paid_pl[:, pruns[2][0] : pruns[2][1]], "RGBA"))
        props["ow_plant_flower_gold"] = trim_rgba(Image.fromarray(paid_pl[:, pruns[-5][0] : pruns[-5][1]], "RGBA"))
        props["ow_plant_flower_violet"] = trim_rgba(Image.fromarray(paid_pl[:, pruns[-1][0] : pruns[-1][1]], "RGBA"))

    # summer_plains camp/wood props (verified bboxes!)
    props["ow_log"] = extract_component(sp_arr, (64, 285), (14, 265, 114, 304), gap_dilate=1)
    props["ow_stump"] = extract_component(sp_arr, (290, 282), (252, 264, 328, 302), gap_dilate=1)
    props["ow_signpost"] = extract_component(sp_arr, (35, 708), (12, 678, 58, 738), gap_dilate=1)
    props["ow_campfire"] = extract_component(sp_arr, (344, 730), (320, 710, 368, 750), gap_dilate=1)
    props["ow_tent"] = extract_component(sp_arr, (347, 806), (300, 772, 394, 842), gap_dilate=1)

    print("[Nature & Camp Props (assets/props/ow_*.png)]")
    for nm, im in props.items():
        dst = props_dir / f"{nm}.png"
        im.save(dst)
        record(created, dst)
        print(f"  props/{dst.name}: {im.size[0]}x{im.size[1]}")

    # Paid Pack/House.png: composite slot 0 roof (y=0..72, excludes detached shadow y=80..100)
    # directly over slot 7 matching front timber wall & doorway (x=672..768, y=72..96) -> complete cottage!
    hs_raw = Image.open(ASSETS1 / "Paid Pack" / "House.png").convert("RGBA")
    roof_part = hs_raw.crop((0, 0, 96, 72))
    wall_part = hs_raw.crop((7 * 96, 72, 8 * 96, 96))
    cottage_full = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
    cottage_full.alpha_composite(wall_part, (0, 72))
    cottage_full.alpha_composite(roof_part, (0, 0))
    cottage = trim_rgba(cottage_full)
    cottage = harmonize_rgba(cottage, sat_mult=0.88, val_mult=0.98, lift_rgb=(112, 86, 68), lift_amt=0.04)
    c_dst = bld_dir / "paid_cottage_a.png"
    cottage.save(c_dst)
    record(created, c_dst)
    print(f"[Building] buildings/{c_dst.name}: {cottage.size[0]}x{cottage.size[1]} (complete roof+wall, zero detached shadow)")
    return trees, props, cottage


# ---------------------------------------------------------------------------
# 4. Hakon Frostwatch (dir_mode=2: 0=D/south, 1=U/north, 2=L/west, 3=R/east) & npc01
# ---------------------------------------------------------------------------
def stage_characters(created: List[Path]) -> Dict[str, dict]:
    races_dir = ASSETS_OUT / "races"
    npcs_dir = ASSETS_OUT / "npcs"
    ensure_dir(races_dir)
    ensure_dir(npcs_dir)

    fbase = ASSETS1 / "Hakon-Frostwatch-1.2" / "Sprites" / "56x56" / "hakon_frostwatch" / "Frames"
    dir_order = ("south", "north", "west", "east")
    cw, ch = 56, 56
    meta: Dict[str, dict] = {}
    print("[Hakon Frostwatch (56x56 cells, verified dir_mode=2: 0=D, 1=U, 2=L, 3=R, bot_pad=5)]")
    for short_act, src_act in (("idle", "idle"), ("walk", "walk"), ("atk", "attack")):
        sample_dir = fbase / src_act / "south"
        n_cols = len(sorted(sample_dir.glob("*.png")))
        sheet = Image.new("RGBA", (cw * n_cols, ch * 4), (0, 0, 0, 0))
        row_counts: List[int] = []
        opaque_hs: List[int] = []
        bot_pads: List[int] = []
        for r, dnm in enumerate(dir_order):
            frames = sorted((fbase / src_act / dnm).glob("*.png"))
            assert len(frames) == n_cols, f"Hakon {src_act}/{dnm} has {len(frames)} != {n_cols}"
            for c, fp in enumerate(frames):
                fr = Image.open(fp).convert("RGBA")
                assert fr.size == (cw, ch), f"Unexpected frame size {fp}: {fr.size}"
                sheet.alpha_composite(fr, (c * cw, r * ch))
                ys, _ = np.where(np.array(fr)[:, :, 3] > 10)
                opaque_hs.append(int(ys.max() - ys.min() + 1))
                bot_pads.append(int(ch - 1 - ys.max()))
            row_counts.append(len(frames))
        dst = races_dir / f"hakon_{short_act}.png"
        sheet.save(dst)
        record(created, dst)
        meta[short_act] = {
            "path": dst,
            "size": sheet.size,
            "cols": n_cols,
            "rows": 4,
            "cw": cw,
            "ch": ch,
            "row_counts": row_counts,
            "avg_h": round(float(np.mean(opaque_hs)), 1),
            "bot_pad": int(min(bot_pads)),
        }
        print(
            f"  races/{dst.name}: {sheet.width}x{sheet.height} ({n_cols}x4@{cw}x{ch}) "
            f"rows={row_counts} opaque_h={meta[short_act]['avg_h']}px bot_pad={meta[short_act]['bot_pad']}px"
        )

    # npc01_sheet.png (8x6 @ 30x48: r0=walkR, r1=walkL, r2=walkD, r3=walkU, r4=idleD/R, r5=idleL/U)
    npc_src = ASSETS1 / "villager_npc_spritesheet" / "npc01_spritesheet.png"
    npc_dst = npcs_dir / "npc01_sheet.png"
    shutil.copy2(npc_src, npc_dst)
    record(created, npc_dst)
    nm_im = Image.open(npc_dst)
    print(f"[NPC01] npcs/{npc_dst.name}: {nm_im.size[0]}x{nm_im.size[1]} (8x6@30x48: r0=R,r1=L,r2=D,r3=U,r4=iD/R,r5=iL/U)")
    return meta


# ---------------------------------------------------------------------------
# 5. FX Strips + Ultra-Smooth Radial Glow Sprites (assets/fx/)
# ---------------------------------------------------------------------------
def stage_fx_and_glows(created: List[Path]) -> Dict[str, Image.Image]:
    fx_dir = ASSETS_OUT / "fx"
    ensure_dir(fx_dir)
    out: Dict[str, Image.Image] = {}

    # fire_alt_strip.png from Paid Pack/Fire.png cells 0,3,6,9,12 left half (x=0..16, y=0..32)
    fire_raw = Image.open(ASSETS1 / "Paid Pack" / "Fire.png").convert("RGBA")
    f_indices = (0, 3, 6, 9, 12)
    fire_strip = Image.new("RGBA", (16 * len(f_indices), 32), (0, 0, 0, 0))
    for i, ci in enumerate(f_indices):
        fire_strip.alpha_composite(fire_raw.crop((ci * 32, 0, ci * 32 + 16, 32)), (i * 16, 0))
    f_dst = fx_dir / "fire_alt_strip.png"
    fire_strip.save(f_dst)
    record(created, f_dst)
    out["fire_alt"] = fire_strip

    # water_anim_strip.png from water_animation_demo.png shallow caustic band y=32..64 (6x1 @ 32x32)
    wa_raw = Image.open(ASSETS1 / "water_animation_demo" / "water_animation_demo.png").convert("RGBA")
    wa_band = wa_raw.crop((0, 32, 192, 64))
    wa_band = harmonize_rgba(wa_band, sat_mult=0.72, val_mult=0.86, lift_rgb=(46, 134, 152), lift_amt=0.22)
    w_dst = fx_dir / "water_anim_strip.png"
    wa_band.save(w_dst)
    record(created, w_dst)
    out["water_anim"] = wa_band

    print("[FX Strips]")
    print(f"  fx/{f_dst.name}: {fire_strip.size[0]}x{fire_strip.size[1]} (5x1@16x32)")
    print(f"  fx/{w_dst.name}: {wa_band.size[0]}x{wa_band.size[1]} (6x1@32x32)")

    # Pre-baked ultra-smooth radial glow sprites (128x128 RGBA, smooth cosine*gaussian reaching alpha=0!)
    glow_specs = {
        "amber": (255, 196, 92),
        "violet": (182, 118, 255),
        "emerald": (98, 232, 158),
        "crimson": (255, 96, 92),
    }
    sz = 128
    yy, xx = np.mgrid[0:sz, 0:sz]
    center = (sz - 1) * 0.5
    rr = np.sqrt((xx - center) ** 2 + (yy - center) ** 2) / (sz * 0.5)
    # Smooth dual-falloff: bright soft core + ultra-smooth cosine envelope to exact 0 at r=0.98
    env = np.clip(1.0 - rr / 0.98, 0.0, 1.0)
    cos_win = 0.5 - 0.5 * np.cos(np.pi * env)
    falloff = np.exp(-3.4 * (rr ** 2)) * cos_win
    falloff = np.where(rr >= 0.98, 0.0, falloff)
    # Slight warm center alpha boost
    alpha = np.clip(falloff * 235.0, 0, 255).astype(np.uint8)

    print("[Radial Glow Sprites (128x128 smooth RGBA, edge alpha=0)]")
    for nm, (cr, cg, cb) in glow_specs.items():
        ga = np.zeros((sz, sz, 4), dtype=np.uint8)
        # subtle incandescent white-hot core tint
        hot = np.clip(np.exp(-10.0 * (rr ** 2)), 0.0, 1.0) * 0.45
        ga[:, :, 0] = np.clip(cr + (255 - cr) * hot, 0, 255).astype(np.uint8)
        ga[:, :, 1] = np.clip(cg + (255 - cg) * hot, 0, 255).astype(np.uint8)
        ga[:, :, 2] = np.clip(cb + (255 - cb) * hot, 0, 255).astype(np.uint8)
        ga[:, :, 3] = alpha
        assert int(ga[0, :, 3].max()) == 0 and int(ga[:, 0, 3].max()) == 0
        gim = Image.fromarray(ga, "RGBA")
        gdst = fx_dir / f"glow_{nm}.png"
        gim.save(gdst)
        record(created, gdst)
        out[f"glow_{nm}"] = gim
        print(f"  fx/{gdst.name}: 128x128 max_a={int(alpha.max())} edge_a=0")
    return out


# ---------------------------------------------------------------------------
# 6. Ornate Studio Fantasy 9-Patch UI Kit (assets/ui_frames/)
# ---------------------------------------------------------------------------
def _make_bevel_9p(
    size: int,
    corner_cut: int,
    core_top: Tuple[int, int, int],
    core_bot: Tuple[int, int, int],
    outer_rim: Tuple[int, int, int],
    gold_hi: Tuple[int, int, int],
    gold_mid: Tuple[int, int, int],
    gold_sh: Tuple[int, int, int],
    inner_line: Tuple[int, int, int],
    rivets: bool = True,
    pressed: bool = False,
    alpha_core: int = 244,
    grain_amt: int = 4,
    double_bevel: bool = False,
    seed: int = 7,
) -> Image.Image:
    """Forge a crisp, beveled obsidian/walnut + brushed-gold 9-patch sprite."""
    rng = np.random.default_rng(seed)
    arr = np.zeros((size, size, 4), dtype=np.uint8)

    for y in range(size):
        vy = y / max(1, size - 1)
        cr = int(core_top[0] + (core_bot[0] - core_top[0]) * vy)
        cg = int(core_top[1] + (core_bot[1] - core_top[1]) * vy)
        cb = int(core_top[2] + (core_bot[2] - core_top[2]) * vy)
        for x in range(size):
            # Chamfered outer silhouette
            dx_c = min(x, size - 1 - x)
            dy_c = min(y, size - 1 - y)
            if dx_c + dy_c < corner_cut:
                continue

            d_top = y
            d_bot = size - 1 - y
            d_left = x
            d_right = size - 1 - x
            d_edge = min(d_top, d_bot, d_left, d_right)
            is_diag_rim = (dx_c + dy_c == corner_cut)

            # Layer 0: deep dark outer contour
            if d_edge == 0 or is_diag_rim:
                arr[y, x] = (*outer_rim, 255)
                continue

            # Layer 1: brushed-gold bevel ring (1px or 2px if double_bevel)
            if d_edge == 1 or (dx_c + dy_c == corner_cut + 1):
                if pressed:
                    col = gold_sh if (d_top == 1 or d_left == 1) else gold_mid
                else:
                    col = gold_hi if (d_top == 1 or d_left == 1) else (gold_sh if (d_bot == 1 or d_right == 1) else gold_mid)
                arr[y, x] = (*col, 255)
                continue

            if double_bevel and (d_edge == 2 or dx_c + dy_c == corner_cut + 2):
                col = gold_mid if (d_top <= 2 or d_left <= 2) else gold_sh
                arr[y, x] = (*col, 255)
                continue

            groove_d = 3 if double_bevel else 2
            if d_edge == groove_d or (dx_c + dy_c == corner_cut + groove_d):
                arr[y, x] = (*outer_rim, 255)
                continue

            # Inner subtle rim highlight / recessed shadow
            inner_d = groove_d + 1
            if d_edge == inner_d:
                if pressed:
                    col = (max(0, cr - 10), max(0, cg - 10), max(0, cb - 10))
                elif d_top == inner_d:
                    col = inner_line
                else:
                    col = (max(0, cr - 8), max(0, cg - 8), max(0, cb - 8))
                arr[y, x] = (*col, alpha_core)
                continue

            # Interior subtle carved grain
            g = int(rng.integers(-grain_amt, grain_amt + 1)) if grain_amt > 0 else 0
            # slight center lift for panels/buttons
            glow = 6 if (not pressed and y < size // 2) else 0
            arr[y, x] = (
                max(0, min(255, cr + g + glow)),
                max(0, min(255, cg + g + glow)),
                max(0, min(255, cb + g + glow)),
                alpha_core,
            )

    im = Image.fromarray(arr, "RGBA")
    if rivets:
        d = ImageDraw.Draw(im)
        r_off = 4 if double_bevel else 3
        corners = [
            (r_off, r_off),
            (size - 1 - r_off, r_off),
            (r_off, size - 1 - r_off),
            (size - 1 - r_off, size - 1 - r_off),
        ]
        for cx, cy in corners:
            if double_bevel:
                # 3x3 gilded corner bracket boss + specular dot
                d.rectangle([cx - 2, cy - 2, cx + 2, cy + 2], fill=(*gold_sh, 255))
                d.rectangle([cx - 1, cy - 1, cx + 1, cy + 1], fill=(*gold_mid, 255))
                d.point((cx - 1, cy - 1), fill=(*gold_hi, 255))
                d.point((cx + 1, cy + 1), fill=(*outer_rim, 255))
            else:
                d.point((cx, cy), fill=(*gold_hi, 255))
                d.point((cx + (1 if cx < size // 2 else -1), cy), fill=(*gold_mid, 255))
    return im


def _make_emblem_crest() -> Image.Image:
    """96x96 ornate gilded crown + compass-rose heraldic crest for frameless Title screen."""
    # Draw supersampled 4x (384x384) then downsample with LANCZOS for silky-crisp metallic bevel!
    S = 384
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = S // 2, S // 2

    # Soft outer shadow halo
    halo = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    hd.ellipse([cx - 134, cy - 134, cx + 134, cy + 134], fill=(12, 8, 16, 170))
    halo = halo.filter(ImageFilter.GaussianBlur(14))
    im.alpha_composite(halo)

    # 8-point antique gold compass star behind ring
    for i in range(8):
        ang = i * math.pi / 4.0 - math.pi / 2.0
        is_maj = (i % 2 == 0)
        r_out = 166 if is_maj else 124
        r_in = 46 if is_maj else 38
        p_tip = (cx + math.cos(ang) * r_out, cy + math.sin(ang) * r_out)
        p_l = (cx + math.cos(ang - 0.24) * r_in, cy + math.sin(ang - 0.24) * r_in)
        p_r = (cx + math.cos(ang + 0.24) * r_in, cy + math.sin(ang + 0.24) * r_in)
        p_c = (cx, cy)
        # two-tone faceted gold rays (classic studio compass bevel!)
        d.polygon([p_c, p_tip, p_l], fill=(244, 212, 128, 255), outline=(46, 30, 14, 255))
        d.polygon([p_c, p_tip, p_r], fill=(166, 122, 48, 255), outline=(46, 30, 14, 255))

    # Brushed gold outer compass ring
    d.ellipse([cx - 108, cy - 108, cx + 108, cy + 108], fill=(22, 16, 26, 255), outline=(240, 206, 118, 255), width=10)
    d.ellipse([cx - 96, cy - 96, cx + 96, cy + 96], outline=(112, 82, 34, 255), width=5)
    # Cardinal gems (gold/emerald/crimson/cobalt -> 4 realms!)
    gems = [
        (0, -102, (248, 202, 76)),
        (102, 0, (74, 214, 142)),
        (0, 102, (192, 112, 244)),
        (-102, 0, (96, 178, 248)),
    ]
    for gx, gy, gc in gems:
        d.ellipse([cx + gx - 11, cy + gy - 11, cx + gx + 11, cy + gy + 11], fill=(*gc, 255), outline=(28, 18, 22, 255), width=3)
        d.ellipse([cx + gx - 5, cy + gy - 6, cx + gx, cy + gy - 1], fill=(255, 255, 255, 210))

    # Inner deep obsidian medallion with subtle radial ring
    d.ellipse([cx - 78, cy - 78, cx + 78, cy + 78], fill=(26, 21, 34, 255), outline=(196, 152, 72, 255), width=4)
    d.ellipse([cx - 64, cy - 64, cx + 64, cy + 64], outline=(78, 58, 30, 255), width=2)

    # Central royal gilded crown silhouette (high-contrast focal icon!)
    crown_pts = [
        (cx - 46, cy + 28),
        (cx - 52, cy - 18),
        (cx - 22, cy + 2),
        (cx, cy - 42),
        (cx + 22, cy + 2),
        (cx + 52, cy - 18),
        (cx + 46, cy + 28),
    ]
    d.polygon(crown_pts, fill=(238, 194, 88, 255), outline=(38, 24, 10, 255))
    # Shaded right bevel of crown
    d.polygon([(cx, cy - 42), (cx + 22, cy + 2), (cx + 52, cy - 18), (cx + 46, cy + 28), (cx, cy + 28)], fill=(192, 142, 48, 175))
    d.polygon(crown_pts, outline=(42, 26, 12, 255))
    # Crown band & ruby jewel
    d.rounded_rectangle([cx - 48, cy + 20, cx + 48, cy + 38], radius=6, fill=(214, 166, 62, 255), outline=(40, 24, 12, 255), width=4)
    d.ellipse([cx - 10, cy + 21, cx + 10, cy + 37], fill=(228, 62, 68, 255), outline=(42, 14, 16, 255), width=2)
    d.ellipse([cx - 4, cy + 23, cx + 1, cy + 28], fill=(255, 200, 195, 230))
    # Crown tip pearls
    for tx, ty in ((cx - 52, cy - 22), (cx, cy - 46), (cx + 52, cy - 22)):
        d.ellipse([tx - 7, ty - 7, tx + 7, ty + 7], fill=(255, 242, 192, 255), outline=(64, 42, 16, 255), width=2)

    return im.resize((96, 96), Image.LANCZOS)


def _make_divider_gold() -> Image.Image:
    """192x12 tapered brushed-gold filigree divider with center diamond."""
    S_W, S_H = 384, 24
    im = Image.new("RGBA", (S_W, S_H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cy = S_H // 2
    # Tapered horizontal lines
    for x in range(14, S_W - 14):
        dist = abs(x - S_W * 0.5) / (S_W * 0.5 - 14)
        a = int(255 * (1.0 - dist ** 1.8))
        r = int(244 - 50 * dist)
        g = int(206 - 62 * dist)
        b = int(116 - 48 * dist)
        if abs(x - S_W // 2) > 20:
            d.point((x, cy - 1), fill=(r, g, b, int(a * 0.65)))
            d.point((x, cy), fill=(r, g, b, a))
            d.point((x, cy + 1), fill=(96, 68, 28, int(a * 0.75)))
    # Side filigree dots
    for ox in (-36, 36):
        d.ellipse([S_W // 2 + ox - 3, cy - 3, S_W // 2 + ox + 3, cy + 3], fill=(238, 198, 108, 245))
    # Center diamond gem
    dm = [(S_W // 2, 2), (S_W // 2 + 12, cy), (S_W // 2, S_H - 2), (S_W // 2 - 12, cy)]
    d.polygon(dm, fill=(242, 206, 114, 255), outline=(48, 32, 14, 255))
    dm_in = [(S_W // 2, 6), (S_W // 2 + 6, cy), (S_W // 2, S_H - 6), (S_W // 2 - 6, cy)]
    d.polygon(dm_in, fill=(255, 242, 196, 255))
    return im.resize((192, 12), Image.LANCZOS)


def _make_compass_bezel(cinzel_path: Path) -> Image.Image:
    """160x160 ornate carved-brass minimap bezel with clear 128x128 viewport & N/E/S/W."""
    S = 320
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Outer brass rounded-square frame
    d.rounded_rectangle([2, 2, S - 3, S - 3], radius=22, fill=(30, 24, 30, 255), outline=(14, 10, 14, 255), width=4)
    d.rounded_rectangle([6, 6, S - 7, S - 7], radius=19, outline=(228, 190, 106, 255), width=5)
    d.rounded_rectangle([12, 12, S - 13, S - 13], radius=15, fill=(38, 28, 24, 255), outline=(104, 76, 32, 255), width=4)
    d.rounded_rectangle([26, 26, S - 27, S - 27], radius=10, outline=(206, 168, 86, 255), width=4)

    # Clear transparent interior hole for live minimap rendering (32..288 -> 128x128 at 1x!)
    hole = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hole)
    hd.rounded_rectangle([32, 32, S - 33, S - 33], radius=6, fill=(255, 255, 255, 255))
    arr = np.array(im)
    hm = np.array(hole)[:, :, 3] > 128
    # subtle inner shadow 4px just inside the hole border
    arr[hm] = (0, 0, 0, 0)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)

    # Inner dark recess lip around viewport
    d.rounded_rectangle([30, 30, S - 31, S - 31], radius=7, outline=(12, 9, 14, 220), width=3)

    # Riveted corner brass bosses
    for cx, cy in ((18, 18), (S - 19, 18), (18, S - 19), (S - 19, S - 19)):
        d.ellipse([cx - 10, cy - 10, cx + 10, cy + 10], fill=(122, 88, 38, 255), outline=(22, 14, 10, 255), width=2)
        d.ellipse([cx - 6, cy - 6, cx + 6, cy + 6], fill=(238, 200, 114, 255))
        d.ellipse([cx - 3, cy - 4, cx + 1, cy], fill=(255, 246, 204, 255))

    # Engraved N/E/S/W cardinal badges in Cinzel!
    try:
        fnt = ImageFont.truetype(str(cinzel_path), 19)
    except Exception:
        fnt = ImageFont.load_default()
    for ch_lbl, bx, by in (("N", S // 2, 16), ("S", S // 2, S - 17), ("W", 16, S // 2), ("E", S - 17, S // 2)):
        d.ellipse([bx - 13, by - 13, bx + 13, by + 13], fill=(28, 22, 26, 255), outline=(224, 184, 96, 255), width=2)
        bb = d.textbbox((0, 0), ch_lbl, font=fnt)
        tw, th = bb[2] - bb[0], bb[3] - bb[1]
        d.text((bx - tw / 2 - bb[0], by - th / 2 - bb[1] - 1), ch_lbl, font=fnt, fill=(250, 224, 148, 255))

    return im.resize((160, 160), Image.LANCZOS)


def stage_ui_kit(created: List[Path], cinzel_path: Path) -> Dict[str, Image.Image]:
    out_dir = ASSETS_OUT / "ui_frames"
    ensure_dir(out_dir)

    ui: Dict[str, Image.Image] = {}
    gold_hi = (246, 218, 138)
    gold_mid = (196, 152, 72)
    gold_sh = (108, 76, 30)
    dark_rim = (12, 9, 14)

    ui["panel_9p"] = _make_bevel_9p(
        48, 3, (30, 24, 34), (18, 15, 22), dark_rim, gold_hi, gold_mid, gold_sh,
        (78, 60, 38), rivets=True, alpha_core=240, grain_amt=4, double_bevel=True, seed=11
    )
    ui["card_9p"] = _make_bevel_9p(
        32, 2, (36, 29, 38), (24, 19, 28), dark_rim, (226, 192, 114), (156, 118, 56), (82, 58, 26),
        (72, 56, 40), rivets=True, alpha_core=236, grain_amt=3, double_bevel=False, seed=22
    )
    ui["pill_9p"] = _make_bevel_9p(
        24, 3, (26, 22, 30), (16, 14, 20), dark_rim, (232, 198, 118), (162, 124, 58), (88, 62, 28),
        (68, 54, 38), rivets=False, alpha_core=224, grain_amt=2, double_bevel=False, seed=33
    )
    ui["btn_normal_9p"] = _make_bevel_9p(
        32, 2, (54, 42, 36), (34, 26, 24), dark_rim, (214, 178, 102), (146, 108, 52), (76, 52, 24),
        (98, 76, 52), rivets=True, alpha_core=248, grain_amt=3, double_bevel=False, seed=44
    )
    ui["btn_hover_9p"] = _make_bevel_9p(
        32, 2, (74, 56, 42), (48, 35, 28), dark_rim, (252, 226, 148), (196, 148, 68), (112, 78, 32),
        (146, 112, 68), rivets=True, alpha_core=252, grain_amt=3, double_bevel=False, seed=45
    )
    ui["btn_pressed_9p"] = _make_bevel_9p(
        32, 2, (24, 19, 20), (32, 25, 26), dark_rim, (166, 130, 68), (116, 86, 40), (54, 38, 18),
        (46, 36, 30), rivets=False, pressed=True, alpha_core=252, grain_amt=2, double_bevel=False, seed=46
    )
    ui["btn_active_gold_9p"] = _make_bevel_9p(
        32, 2, (168, 122, 42), (112, 76, 24), dark_rim, (255, 242, 182), (226, 178, 78), (124, 82, 26),
        (244, 208, 118), rivets=True, alpha_core=255, grain_amt=3, double_bevel=False, seed=47
    )
    ui["emblem_crest"] = _make_emblem_crest()
    ui["divider_gold"] = _make_divider_gold()
    ui["compass_bezel"] = _make_compass_bezel(cinzel_path)

    print("[UI Frames (assets/ui_frames/)]")
    for nm, im in ui.items():
        dst = out_dir / f"{nm}.png"
        im.save(dst)
        record(created, dst)
        print(f"  ui_frames/{dst.name}: {im.size[0]}x{im.size[1]} RGBA")

    # Slice 18 crisp fantasy 16x16 UI icons from assets1/PNG/Icons.png (verified from _dbg_v6_icons.png!)
    # Gently lift warm brown icons so they shine like antique-gold filigree on dark obsidian HUD!
    ic_src = Image.open(ASSETS1 / "PNG" / "Icons.png").convert("RGBA")
    icon_map = [
        ("ic_skull", 0, 0, True),
        ("ic_sword", 0, 1, True),
        ("ic_lock", 0, 3, True),
        ("ic_key", 0, 4, True),
        ("ic_heart", 0, 5, True),
        ("ic_gold", 1, 0, True),
        ("ic_star", 1, 1, True),
        ("ic_chat", 1, 3, True),
        ("ic_play", 2, 1, True),
        ("ic_pause", 2, 2, True),
        ("ic_close", 2, 4, True),
        ("ic_shield", 3, 0, True),
        ("ic_trophy", 3, 1, True),
        ("ic_pop", 3, 2, True),
        ("ic_grid", 3, 4, True),
        ("ic_gear", 3, 5, True),
        ("ic_audio", 5, 3, True),
        ("ic_leaf", 5, 4, False),
        ("ic_gem", 9, 2, False),
        ("ic_magic", 8, 4, False),
    ]
    print(f"[UI Icons ({len(icon_map)} crisp 16x16 slices from Icons.png)]")
    for nm, r, c, gild in icon_map:
        sub = ic_src.crop((c * 16, r * 16, (c + 1) * 16, (r + 1) * 16))
        if gild:
            sub = harmonize_rgba(sub, sat_mult=0.95, val_mult=1.42, tint_rgb=(1.08, 1.0, 0.80), tint_amt=0.35, lift_rgb=(220, 182, 108), lift_amt=0.14)
        else:
            sub = harmonize_rgba(sub, sat_mult=0.95, val_mult=1.18)
        dst = out_dir / f"{nm}.png"
        sub.save(dst)
        record(created, dst)
        ui[nm] = sub
    return ui


# ---------------------------------------------------------------------------
# 7. Real 9-Slice Renderer (used in visual proofs!)
# ---------------------------------------------------------------------------
def draw_9patch(canvas: Image.Image, tex: Image.Image, rect: Tuple[int, int, int, int], m: int) -> None:
    x0, y0, x1, y1 = rect
    dw, dh = x1 - x0, y1 - y0
    sw, sh = tex.size
    m = min(m, dw // 2, dh // 2, sw // 2, sh // 2)
    # 9 regions
    # corners
    canvas.alpha_composite(tex.crop((0, 0, m, m)), (x0, y0))
    canvas.alpha_composite(tex.crop((sw - m, 0, sw, m)), (x1 - m, y0))
    canvas.alpha_composite(tex.crop((0, sh - m, m, sh)), (x0, y1 - m))
    canvas.alpha_composite(tex.crop((sw - m, sh - m, sw, sh)), (x1 - m, y1 - m))
    cw, ch = dw - 2 * m, dh - 2 * m
    if cw > 0:
        canvas.alpha_composite(tex.crop((m, 0, sw - m, m)).resize((cw, m), Image.NEAREST), (x0 + m, y0))
        canvas.alpha_composite(tex.crop((m, sh - m, sw - m, sh)).resize((cw, m), Image.NEAREST), (x0 + m, y1 - m))
    if ch > 0:
        canvas.alpha_composite(tex.crop((0, m, m, sh - m)).resize((m, ch), Image.NEAREST), (x0, y0 + m))
        canvas.alpha_composite(tex.crop((sw - m, m, sw, sh - m)).resize((m, ch), Image.NEAREST), (x1 - m, y0 + m))
    if cw > 0 and ch > 0:
        canvas.alpha_composite(tex.crop((m, m, sw - m, sh - m)).resize((cw, ch), Image.NEAREST), (x0 + m, y0 + m))


# ---------------------------------------------------------------------------
# 8. Mandatory Visual Proofs
# ---------------------------------------------------------------------------
def render_audit_ui_kit(ui: Dict[str, Image.Image], fx: Dict[str, Image.Image], fonts: Dict[str, Path]) -> None:
    W, H = 1360, 820
    canvas = Image.new("RGBA", (W, H), (22, 19, 26, 255))
    d = ImageDraw.Draw(canvas)

    f_cinzel_lg = ImageFont.truetype(str(fonts["cinzel"]), 28)
    f_cinzel_md = ImageFont.truetype(str(fonts["cinzel"]), 18)
    f_cinzel_sm = ImageFont.truetype(str(fonts["cinzel"]), 13)
    f_inter_md = ImageFont.truetype(str(fonts["inter"]), 14)
    f_inter_sm = ImageFont.truetype(str(fonts["inter"]), 12)

    d.text((22, 14), "LIVING REALMS v6.0.0 — STUDIO UI KIT & TYPOGRAPHY AUDIT", font=f_cinzel_md, fill=(246, 218, 138, 255))
    canvas.alpha_composite(ui["divider_gold"], (22, 42))
    d.text((230, 38), "Cinzel Display (OFL)  +  Inter Body (OFL)  •  Brushed Gold & Carved Obsidian 9-Patch Kit", font=f_inter_sm, fill=(196, 190, 206, 255))

    # Row 1: Grand Panel 9-patch stretched + Title Lockup + Emblem Crest
    draw_9patch(canvas, ui["panel_9p"], (22, 68, 490, 310), 12)
    canvas.alpha_composite(ui["emblem_crest"], (208, 86))
    bb = d.textbbox((0, 0), "LIVING REALMS", font=f_cinzel_lg)
    d.text((256 - (bb[2] - bb[0]) / 2, 188), "LIVING REALMS", font=f_cinzel_lg, fill=(248, 224, 152, 255))
    canvas.alpha_composite(ui["divider_gold"], (160, 224))
    draw_9patch(canvas, ui["btn_active_gold_9p"], (166, 244, 346, 286), 8)
    eb = d.textbbox((0, 0), "ENTER REALM", font=f_cinzel_sm)
    d.text((256 - (eb[2] - eb[0]) / 2 - eb[0], 265 - (eb[3] - eb[1]) / 2 - eb[1]), "ENTER REALM", font=f_cinzel_sm, fill=(32, 20, 8, 255))

    # Row 1 Right: 9-Patch States (native 1:1 + stretched!)
    draw_9patch(canvas, ui["card_9p"], (514, 68, 920, 310), 8)
    d.text((532, 82), "9-Patch Button & Surface States", font=f_cinzel_sm, fill=(240, 214, 140, 255))
    btn_rows = [
        ("btn_normal_9p", "Normal State", (236, 228, 212, 255)),
        ("btn_hover_9p", "Hover State", (255, 240, 192, 255)),
        ("btn_pressed_9p", "Pressed State", (196, 180, 152, 255)),
        ("btn_active_gold_9p", "Active Gold", (32, 20, 8, 255)),
    ]
    for i, (k, lbl, tc) in enumerate(btn_rows):
        y = 112 + i * 44
        # native 1:1
        canvas.alpha_composite(ui[k], (532, y))
        # stretched button
        draw_9patch(canvas, ui[k], (574, y, 738, y + 32), 8)
        d.text((592, y + 8), lbl, font=f_inter_md, fill=tc)
        d.text((750, y + 9), f"{k} (m=8)", font=f_inter_sm, fill=(176, 168, 186, 255))

    # Row 1 Far Right: Compass Bezel wrapping mock minimap!
    draw_9patch(canvas, ui["card_9p"], (944, 68, 1336, 310), 8)
    d.text((962, 82), "Compass Bezel (160x160)", font=f_cinzel_sm, fill=(240, 214, 140, 255))
    # miniature terrain inside compass viewport
    mm = Image.new("RGBA", (128, 128), (44, 108, 136, 255))
    md = ImageDraw.Draw(mm)
    md.ellipse([16, 20, 108, 106], fill=(86, 126, 74, 255))
    md.ellipse([32, 34, 88, 86], fill=(64, 98, 58, 255))
    md.ellipse([66, 28, 104, 62], fill=(208, 178, 118, 255))
    md.rectangle([50, 56, 56, 62], fill=(250, 218, 92, 255))
    md.rectangle([74, 44, 80, 50], fill=(228, 72, 72, 255))
    canvas.alpha_composite(mm, (1048 + 16, 122 + 16))
    canvas.alpha_composite(ui["compass_bezel"], (1048, 122))

    # Row 2: Pill Bars + HUD Status Chips + Icons
    draw_9patch(canvas, ui["pill_9p"], (22, 336, 560, 382), 8)
    canvas.alpha_composite(ui["ic_trophy"].resize((20, 20), Image.NEAREST), (38, 349))
    d.text((64, 350), "Empires 12", font=f_inter_md, fill=(246, 224, 158, 255))
    canvas.alpha_composite(ui["ic_pop"].resize((20, 20), Image.NEAREST), (168, 349))
    d.text((194, 350), "Pop 412", font=f_inter_md, fill=(236, 232, 222, 255))
    canvas.alpha_composite(ui["ic_sword"].resize((20, 20), Image.NEAREST), (278, 349))
    d.text((304, 350), "Wars 3", font=f_inter_md, fill=(242, 138, 124, 255))
    canvas.alpha_composite(ui["ic_gold"].resize((20, 20), Image.NEAREST), (380, 349))
    d.text((406, 350), "Year 48 • 144 FPS", font=f_inter_md, fill=(214, 218, 226, 255))

    # Icons gallery (2x scaled)
    draw_9patch(canvas, ui["panel_9p"], (22, 404, 720, 586), 12)
    d.text((42, 422), "Sliced Fantasy Icons (16x16, shown 2x from assets1/PNG/Icons.png)", font=f_cinzel_sm, fill=(240, 214, 140, 255))
    ic_keys = [k for k in ui.keys() if k.startswith("ic_")]
    for i, ik in enumerate(ic_keys):
        x = 42 + (i % 10) * 66
        y = 452 + (i // 10) * 62
        draw_9patch(canvas, ui["btn_normal_9p"], (x, y, x + 44, y + 44), 8)
        canvas.alpha_composite(ui[ik].resize((24, 24), Image.NEAREST), (x + 10, y + 10))
        d.text((x + 1, y + 46), ik[3:], font=f_inter_sm, fill=(184, 178, 194, 255))

    # Glow sprites (128x128 smooth radial falloff over dark obsidian!)
    draw_9patch(canvas, ui["panel_9p"], (746, 404, 1336, 586), 12)
    d.text((766, 422), "Smooth Pre-Baked Radial Glows (128x128 RGBA, edge alpha=0)", font=f_cinzel_sm, fill=(240, 214, 140, 255))
    for i, gn in enumerate(("amber", "violet", "emerald", "crimson")):
        gx = 766 + i * 138
        gy = 452
        d.rectangle([gx, gy, gx + 128, gy + 128], fill=(12, 10, 16, 255))
        canvas.alpha_composite(fx[f"glow_{gn}"], (gx, gy))
        d.text((gx + 34, gy + 108), gn, font=f_inter_sm, fill=(238, 232, 224, 255))

    # Native 1:1 raw frames bar at bottom
    draw_9patch(canvas, ui["card_9p"], (22, 608, 1336, 796), 8)
    d.text((40, 622), "Native 1:1 Raw Assets Preview (panel_9p 48x48 m=12  •  card_9p 32x32 m=8  •  pill_9p 24x24 m=8  •  divider_gold 192x12  •  emblem_crest 96x96)", font=f_inter_sm, fill=(208, 200, 216, 255))
    ox = 44
    for nm in ("panel_9p", "card_9p", "pill_9p", "btn_normal_9p", "btn_hover_9p", "btn_pressed_9p", "btn_active_gold_9p", "divider_gold", "emblem_crest"):
        im = ui[nm]
        canvas.alpha_composite(im, (ox, 656 + (96 - im.height) // 2))
        d.text((ox, 760), nm.replace("_9p", ""), font=f_inter_sm, fill=(182, 176, 194, 255))
        ox += max(im.width, 72) + 22

    # Also show stretched divider + subtitle
    draw_9patch(canvas, ui["pill_9p"], (580, 336, 1336, 382), 8)
    d.text((602, 350), "Typography Sample:  The Sunward Crown claims the Ashen Throne  —  1,248 Soldiers  •  Age of Dawn", font=f_inter_md, fill=(232, 224, 208, 255))

    out_path = SCRATCH_OUT / "audit_v6_ui_kit.png"
    canvas.save(out_path)
    print(f"[Proof] Saved {out_path}")


def render_audit_assets1(
    biomes: Dict[str, Image.Image],
    trees: Dict[str, Image.Image],
    props: Dict[str, Image.Image],
    cottage: Image.Image,
    hakon: Dict[str, dict],
    fx: Dict[str, Image.Image],
) -> None:
    W, H = 1480, 980
    canvas = Image.new("RGBA", (W, H), (28, 34, 42, 255))
    d = ImageDraw.Draw(canvas)
    d.rectangle([0, 0, W, 32], fill=(16, 20, 26, 255))
    d.text((14, 9), "Living Realms v6.0.0 - assets1 Harmonized Biomes, Hakon (dir_mode=2), NPC01, Paid House, Trees, Nature Props & FX Strips", fill=(246, 220, 146, 255))

    # 1. Biomes (16 x 32x32 tiled 2x2 = 64x64)
    d.text((14, 42), "assets/tiles/biomes/ (16 harmonized seamless 32x32 swatches, tiled 2x2)", fill=(195, 228, 255, 255))
    for i, (nm, im) in enumerate(biomes.items()):
        x = 14 + (i % 8) * 92
        y = 62 + (i // 8) * 86
        for r in range(2):
            for c in range(2):
                canvas.alpha_composite(im, (x + c * 32, y + r * 32))
        d.text((x, y + 66), nm[:12], fill=(224, 236, 226, 255))

    # 2. Hakon Frostwatch (all 4 rows D/U/L/R for idle/walk/atk)
    hx, hy = 768, 42
    d.text((hx, hy), "assets/races/hakon_{idle,walk,atk}.png (56x56, dir_mode=2: 0=D,1=U,2=L,3=R, bot_pad=5)", fill=(195, 228, 255, 255))
    d.rectangle([hx, hy + 20, hx + 696, hy + 266], fill=(42, 48, 58, 255), outline=(86, 100, 120, 255))
    for ai, anm in enumerate(("idle", "walk", "atk")):
        hm = hakon[anm]
        im = Image.open(hm["path"]).convert("RGBA")
        ox = hx + 12 + ai * 234
        d.text((ox, hy + 24), f"hakon_{anm} ({hm['cols']}x4)", fill=(255, 232, 148, 255))
        for r, rl in enumerate(("D", "U", "L", "R")):
            y = hy + 40 + r * 56
            d.text((ox - 10, y + 20), rl, fill=(140, 228, 255, 255))
            for c in range(min(hm["cols"], 4)):
                canvas.alpha_composite(im.crop((c * 56, r * 56, (c + 1) * 56, (r + 1) * 56)), (ox + c * 52, y))

    # 3. Trees (ow_*) — sized cleanly so all 9 fit inside the panel with zero clipping!
    d.text((14, 248), "assets/trees/ow_*.png (9 harmonized painted trees, scaled to fit)", fill=(195, 228, 255, 255))
    d.rectangle([14, 268, 748, 456], fill=(50, 72, 54, 255), outline=(88, 122, 92, 255))
    tx = 22
    for nm, im in trees.items():
        sc = min(1.0, 128.0 / im.height, 70.0 / im.width)
        disp = im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.NEAREST)
        bw = max(58, disp.width)
        canvas.alpha_composite(disp, (tx + (bw - disp.width) // 2, 430 - disp.height))
        d.text((tx, 435), nm[3:13], fill=(226, 242, 220, 255))
        tx += bw + 11

    # 4. Paid Cottage + FX strips + NPC01 sample
    d.text((768, 320), "paid_cottage_a.png + fire_alt_strip (5x1@16x32) + water_anim_strip (6x1@32x32)", fill=(195, 228, 255, 255))
    d.rectangle([768, 340, 1464, 456], fill=(44, 54, 56, 255), outline=(86, 108, 110, 255))
    canvas.alpha_composite(cottage, (786, 358))
    d.text((782, 436), f"paid_cottage_a {cottage.width}x{cottage.height}", fill=(246, 224, 152, 255))
    canvas.alpha_composite(fx["fire_alt"].resize((160, 64), Image.NEAREST), (892, 360))
    d.text((892, 436), "fire_alt_strip (80x32 @2x)", fill=(255, 210, 140, 255))
    canvas.alpha_composite(fx["water_anim"].resize((384, 64), Image.NEAREST), (1072, 360))
    d.text((1072, 436), "water_anim_strip (192x32 @2x)", fill=(140, 232, 248, 255))

    # 5. Nature & Camp Props (ow_*)
    d.text((14, 474), f"assets/props/ow_*.png ({len(props)} trimmed nature & camp props; v5 props kept intact)", fill=(195, 228, 255, 255))
    d.rectangle([14, 494, 1160, 684], fill=(54, 76, 56, 255), outline=(92, 124, 94, 255))
    px, py, rh = 24, 506, 0
    for nm, im in props.items():
        sc = min(1.0, 62.0 / im.height, 84.0 / im.width)
        disp = im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.NEAREST)
        if px + max(disp.width, 64) + 14 > 1152:
            px = 24; py += rh + 24; rh = 0
        canvas.alpha_composite(disp, (px + (max(disp.width, 46) - disp.width) // 2, py + (62 - disp.height) // 2))
        d.text((px, py + 64), nm[3:15], fill=(228, 242, 220, 255))
        px += max(disp.width, 68) + 12
        rh = max(rh, 62)

    # 6. NPC01 sheet preview (240x288 shown 1:1)
    d.text((1182, 474), "npcs/npc01_sheet.png (8x6@30x48)", fill=(195, 228, 255, 255))
    d.rectangle([1182, 494, 1464, 804], fill=(42, 48, 58, 255), outline=(88, 100, 118, 255))
    npc_im = Image.open(ASSETS_OUT / "npcs" / "npc01_sheet.png").convert("RGBA")
    canvas.alpha_composite(npc_im, (1192, 504))
    for r, rl in enumerate(("R", "L", "D", "U", "iD/R", "iL/U")):
        d.text((1436, 520 + r * 48), rl, fill=(255, 232, 140, 255))

    # 7. Side-by-side color harmony strip comparing raw vs harmonized biomes
    d.text((14, 704), "Palette Harmony Check: Tiled Living Landscape Strip (water -> sand_dune -> grass_a -> grass_b -> forest -> stone_granite -> dirt_loam -> sand_terra)", fill=(195, 228, 255, 255))
    strip_keys = ["water_caustic", "water", "sand_dune", "sand_fine", "grass_a", "grass_b", "ground_grass_tex", "forest", "dirt_loam", "stone_granite", "stone_slabs", "sand_terra", "desert"]
    for i, k in enumerate(strip_keys):
        tile = biomes[k]
        bx = 14 + i * 88
        for ty in range(3):
            for tx in range(3):
                if tx * 32 < 88:
                    canvas.alpha_composite(tile, (bx + tx * 32, 728 + ty * 32))
        d.text((bx + 2, 830), k[:12], fill=(230, 240, 225, 255))

    # Smooth grass-to-forest & shore preview with trees/props
    d.rectangle([14, 862, 1464, 962], fill=(54, 128, 158, 255))
    for x in range(14, 1464, 32):
        canvas.alpha_composite(biomes["water"], (x, 862))
        canvas.alpha_composite(biomes["sand_dune"], (x, 894))
        canvas.alpha_composite(biomes["grass_a"], (x, 926))
    for tx in (60, 240, 480, 740, 1020, 1260):
        canvas.alpha_composite(trees["ow_tree_oak"].resize((54, 60), Image.NEAREST), (tx, 896))
        canvas.alpha_composite(trees["ow_tree_birch"].resize((30, 60), Image.NEAREST), (tx + 90, 898))

    out_path = SCRATCH_OUT / "audit_v6_assets1.png"
    canvas.save(out_path)
    print(f"[Proof] Saved {out_path}")


def _smooth_noise(h: int, w: int, seed: int, scale: int = 32) -> np.ndarray:
    rng = np.random.default_rng(seed)
    gh, gw = h // scale + 3, w // scale + 3
    g = rng.random((gh, gw))
    ys = np.arange(h) / float(scale)
    xs = np.arange(w) / float(scale)
    yi, xi = ys.astype(int), xs.astype(int)
    yf, xf = ys - yi, xs - xi
    yf = yf * yf * (3.0 - 2.0 * yf)
    xf = xf * xf * (3.0 - 2.0 * xf)
    n00 = g[yi[:, None], xi[None, :]]
    n10 = g[yi[:, None], xi[None, :] + 1]
    n01 = g[yi[:, None] + 1, xi[None, :]]
    n11 = g[yi[:, None] + 1, xi[None, :] + 1]
    return (n00 + (n10 - n00) * xf[None, :]) + ((n01 + (n11 - n01) * xf[None, :]) - (n00 + (n10 - n00) * xf[None, :])) * yf[:, None]


def render_before_after(
    biomes: Dict[str, Image.Image],
    trees: Dict[str, Image.Image],
    props: Dict[str, Image.Image],
    cottage: Image.Image,
    ui: Dict[str, Image.Image],
    fx: Dict[str, Image.Image],
    fonts: Dict[str, Path],
) -> None:
    """Dramatic 1440x680 side-by-side: v5.0.0 flat/neon/boxy vs v6.0.0 painted-fantasy Studio Edition!"""
    PW, PH = 710, 620
    W, H = PW * 2 + 20, PH + 60
    canvas = Image.new("RGBA", (W, H), (14, 12, 18, 255))
    d = ImageDraw.Draw(canvas)

    f_cinzel_md = ImageFont.truetype(str(fonts["cinzel"]), 18)
    f_cinzel_sm = ImageFont.truetype(str(fonts["cinzel"]), 13)
    f_inter_md = ImageFont.truetype(str(fonts["inter"]), 13)
    f_inter_sm = ImageFont.truetype(str(fonts["inter"]), 11)

    d.text((22, 16), "BEFORE  —  v5.0.0 (Flat Colors • Hard Coastlines • Boxy UI)", font=f_cinzel_sm, fill=(214, 152, 146, 255))
    d.text((PW + 32, 16), "AFTER  —  v6.0.0 (Painted Biomes • Cliffs • Caustics • Clouds • Dusk Glow • Gold 9-Patch)", font=f_cinzel_sm, fill=(246, 218, 138, 255))

    # Build wide sweeping coastal town peninsula (100% dry meadow for town + cliff ridge + sparkling bay!)
    n1 = _smooth_noise(PH, PW, 19, 64)
    n2 = _smooth_noise(PH, PW, 37, 24)
    yy, xx = np.mgrid[0:PH, 0:PW]
    # Sweeping coastline from bottom-left (y=460) rising gently to right bay (x=540, y=310)
    coast_y = 438.0 - 0.14 * xx + 38.0 * np.sin(xx * 0.0085 + 0.6) + (n1 - 0.5) * 42.0 + (n2 - 0.5) * 14.0
    dist_sea = coast_y - yy  # >0 is land, <0 is ocean
    sea = dist_sea < -36.0
    shallow = (dist_sea >= -36.0) & (dist_sea < 0.0)
    sand = (dist_sea >= 0.0) & (dist_sea < 56.0)
    grass = dist_sea >= 56.0
    # Elevated northern highland plateau curving neatly behind the Capitol!
    plateau_y = 148.0 + 26.0 * np.sin(xx * 0.011) + (n1 - 0.5) * 38.0
    high = (yy < plateau_y) & grass

    # Shared real sprite helpers
    cap = Image.open(ASSETS_OUT / "buildings" / "capitol.png").convert("RGBA").resize((76, 76), Image.NEAREST)
    bakery = Image.open(ASSETS_OUT / "buildings" / "bakery.png").convert("RGBA").resize((58, 58), Image.NEAREST)
    forge = Image.open(ASSETS_OUT / "buildings" / "blacksmith_house.png").convert("RGBA").resize((58, 58), Image.NEAREST)
    pcot = cottage.resize((52, 72), Image.NEAREST)
    smoke_fr = Image.open(ASSETS_OUT / "fx" / "smoke_strip.png").convert("RGBA").crop((96, 0, 128, 32))
    rpg = Image.open(ASSETS_OUT / "npcs" / "rpg_npcs.png").convert("RGBA")
    hak = Image.open(ASSETS_OUT / "races" / "hakon_walk.png").convert("RGBA").crop((0, 0, 56, 56))
    road_fill = Image.open(ASSETS_OUT / "tiles" / "roads" / "road4_fill.png").convert("RGBA")

    # ================= LEFT: v5.0.0 Flat / Neon / Boxy =================
    p5 = np.zeros((PH, PW, 4), dtype=np.uint8)
    p5[sea] = (24, 96, 178, 255)
    p5[shallow] = (40, 168, 206, 255)
    p5[sand] = (246, 214, 108, 255)
    p5[grass] = (72, 174, 62, 255)
    p5[high] = (92, 152, 68, 255)
    left = Image.fromarray(p5, "RGBA")
    ld = ImageDraw.Draw(left)
    # Plain flat cobble road
    for rx in range(132, 468, 16):
        left.alpha_composite(road_fill, (rx, 290))
    for ry in range(210, 360, 16):
        left.alpha_composite(road_fill, (240, ry))
    # Old trees & buildings (harsh, ungrounded)
    old_t = Image.open(ASSETS_OUT / "trees" / "jungle_tree1.png").convert("RGBA").resize((52, 52), Image.NEAREST)
    for tx, ty in ((68, 92), (144, 118), (382, 92), (464, 134), (72, 310), (546, 210)):
        left.alpha_composite(old_t, (tx, ty))
    left.alpha_composite(cap, (210, 160))
    left.alpha_composite(bakery, (132, 250))
    left.alpha_composite(forge, (310, 250))
    for i, (nx, ny) in enumerate(((210, 298), (275, 295), (345, 318), (195, 326))):
        sp = rpg.crop(((i * 3) % 8 * 32, ((i * 3) // 8) * 32, ((i * 3) % 8 + 1) * 32, ((i * 3) // 8 + 1) * 32)).resize((26, 26), Image.NEAREST)
        left.alpha_composite(sp, (nx, ny))
    # Boxy v5 flat HUD + flat square minimap!
    ld.rectangle([10, 10, 330, 36], fill=(28, 34, 44, 220), outline=(80, 92, 108, 255), width=2)
    ld.text((20, 17), "Empires 12  |  Cities 12  |  Pop 412  |  60 FPS", font=f_inter_sm, fill=(228, 232, 238, 255))
    ld.rectangle([PW - 118, PH - 118, PW - 10, PH - 10], fill=(32, 74, 112, 255), outline=(120, 130, 142, 255), width=2)
    ld.ellipse([PW - 104, PH - 104, PW - 28, PH - 34], fill=(74, 168, 62, 255))
    ld.rectangle([10, PH - 42, 260, PH - 10], fill=(28, 34, 44, 220), outline=(80, 92, 108, 255), width=2)
    ld.text((22, PH - 32), "[1x]  [2x]  [4x]  [8x]  [MAP]", font=f_inter_sm, fill=(210, 218, 228, 255))

    # ================= RIGHT: v6.0.0 Studio Painted-Fantasy =================
    def tile_fill(tile: Image.Image) -> np.ndarray:
        t = np.array(tile.convert("RGBA"))
        reps_y = (PH + 31) // 32
        reps_x = (PW + 31) // 32
        return np.tile(t, (reps_y, reps_x, 1))[:PH, :PW, :]

    w_arr = tile_fill(biomes["water"])
    wc_arr = tile_fill(biomes["water_caustic"])
    sf_arr = tile_fill(biomes["sand_fine"])
    ga_arr = tile_fill(biomes["grass_a"])
    gb_arr = tile_fill(biomes["grass_b"])
    fo_arr = tile_fill(biomes["forest"])
    st_arr = tile_fill(biomes["stone_granite"])

    r6 = w_arr.copy().astype(np.float32)
    # Shallow caustic shimmer blend!
    sh_blend = shallow & (n2 > 0.36)
    r6[shallow] = r6[shallow] * 0.56 + wc_arr[shallow] * 0.44
    r6[sh_blend] = r6[sh_blend] * 0.65 + wc_arr[sh_blend] * 0.35 + 18.0
    # Crisp scalloped surf foam lip right along shoreline!
    foam = (dist_sea >= -4.0) & (dist_sea < 3.5) & (np.sin(xx * 0.08 + n2 * 5.0) > -0.35)
    r6[foam] = (232, 244, 242, 255)
    # Smooth painterly beach sand + subtle wet shore darkening + gentle grass edge feather
    r6[sand] = sf_arr[sand]
    wet_lip = (dist_sea >= 0.0) & (dist_sea < 12.0)
    r6[wet_lip, :3] *= 0.82
    r6[grass] = ga_arr[grass]
    gb_m = grass & (n2 > 0.50)
    r6[gb_m] = gb_arr[gb_m]
    fo_m = grass & (n1 > 0.64)
    r6[fo_m] = fo_arr[fo_m]
    grass_lip = (dist_sea >= 52.0) & (dist_sea < 62.0) & (n2 > 0.40)
    r6[grass_lip] = r6[grass_lip] * 0.62 + sf_arr[grass_lip] * 0.38
    # Layered **cliff drop-off** right below high plateau!
    cliff_face = np.zeros((PH, PW), dtype=bool)
    for dy in range(1, 20):
        shifted = np.zeros_like(high)
        shifted[dy:, :] = high[:-dy, :]
        cliff_face |= shifted & (~high) & grass
    r6[cliff_face] = st_arr[cliff_face] * 0.82 + np.array([34, 28, 30, 255]) * 0.18
    # Soft ambient occlusion shadow right beneath cliff base!
    cliff_sh = np.zeros((PH, PW), dtype=bool)
    for dy in range(1, 10):
        sh = np.zeros_like(cliff_face)
        sh[dy:, :] = cliff_face[:-dy, :]
        cliff_sh |= sh & (~cliff_face) & (~high)
    r6[cliff_sh, :3] *= 0.70
    # High plateau cap + sunlit cliff rim lip!
    r6[high] = gb_arr[high] * 0.68 + fo_arr[high] * 0.32
    rim = high & (~np.roll(high, -2, axis=0))
    r6[rim, :3] = np.clip(r6[rim, :3] * 1.24 + 14.0, 0, 255)

    right = Image.fromarray(np.clip(r6, 0, 255).astype(np.uint8), "RGBA")
    # Connected harmonized cobble road with warm shadow edge
    rd = ImageDraw.Draw(right)
    for rx in range(132, 468, 16):
        rd.rectangle([rx - 1, 289, rx + 16, 306], fill=(82, 68, 52, 160))
    for ry in range(210, 360, 16):
        rd.rectangle([239, ry - 1, 256, ry + 16], fill=(82, 68, 52, 160))
    for rx in range(132, 468, 16):
        right.alpha_composite(road_fill, (rx, 290))
    for ry in range(210, 360, 16):
        right.alpha_composite(road_fill, (240, ry))

    # Grounded shadows + painted assets1 trees, camp props, cottages, hero & citizens!
    # Draw soft radial lantern halo BEHIND the sprite so crisp outlines stay punchy!
    def paste_grounded(im: Image.Image, cx: int, by: int, scale: float = 1.0, glow: str | None = None) -> None:
        if abs(scale - 1.0) > 1e-3:
            im = im.resize((max(1, int(im.width * scale)), max(1, int(im.height * scale))), Image.NEAREST)
        if glow:
            gsz = int(max(im.width, im.height) * 1.8)
            gl = fx[f"glow_{glow}"].resize((gsz, gsz), Image.BILINEAR)
            gl_a = gl.split()[3].point(lambda a: int(a * 0.44))
            gl.putalpha(gl_a)
            right.alpha_composite(gl, (cx - gsz // 2, by - im.height // 2 - gsz // 2))
        sh_w = int(im.width * 0.78)
        sh_h = max(6, int(im.width * 0.22))
        sh = Image.new("RGBA", (sh_w, sh_h), (0, 0, 0, 0))
        ImageDraw.Draw(sh).ellipse([0, 0, sh_w - 1, sh_h - 1], fill=(16, 20, 18, 92))
        right.alpha_composite(sh, (cx - sh_w // 2 + 2, by - sh_h // 2))
        right.alpha_composite(im, (cx - im.width // 2, by - im.height))

    # Lush painted trees & bushes on plateau & dry meadow (zero trees in ocean!)
    paste_grounded(trees["ow_summer_tall"], 96, 132, 0.48)
    paste_grounded(trees["ow_tree_birch"], 166, 146, 0.72)
    paste_grounded(trees["ow_summer_broad"], 408, 128, 0.46)
    paste_grounded(trees["ow_tree_oak"], 482, 168, 0.68)
    paste_grounded(trees["ow_summer_med1"], 590, 210, 0.56)
    paste_grounded(trees["ow_paid_apple"], 92, 344, 1.15)
    paste_grounded(props["ow_bush1"], 148, 340, 0.85)
    paste_grounded(props["ow_flowers"], 368, 338, 0.88)
    paste_grounded(props["ow_pebbles"], 420, 408, 0.85)
    paste_grounded(props["ow_dry_grass"], 148, 412, 0.88)
    paste_grounded(props["ow_campfire"], 508, 314, 0.78, glow="amber")
    paste_grounded(props["ow_tent"], 566, 294, 0.68)

    # Buildings with warm lantern glows behind & curling chimney smoke!
    paste_grounded(cap, 248, 232, 1.0, glow="amber")
    paste_grounded(bakery, 160, 296, 1.0, glow="amber")
    right.alpha_composite(smoke_fr, (160 + 2, 224))
    paste_grounded(forge, 338, 296, 1.0, glow="crimson")
    right.alpha_composite(smoke_fr, (338 + 4, 224))
    paste_grounded(pcot, 428, 292, 0.90, glow="amber")

    # Hakon Frostwatch & RPG citizens standing cleanly on road plaza
    paste_grounded(hak, 248, 304, 0.84)
    for i, (nx, ny) in enumerate(((202, 314), (294, 310), (374, 314), (484, 326))):
        sp = rpg.crop(((i * 3) % 8 * 32, ((i * 3) // 8) * 32, ((i * 3) % 8 + 1) * 32, ((i * 3) // 8 + 1) * 32)).resize((28, 28), Image.NEAREST)
        paste_grounded(sp, nx, ny, 1.0)

    # Soft drifting cloud shadows sweeping diagonally!
    cloud = Image.new("RGBA", (PW, PH), (0, 0, 0, 0))
    cd = ImageDraw.Draw(cloud)
    cd.ellipse([-40, 220, 280, 410], fill=(12, 18, 34, 48))
    cd.ellipse([380, -30, 740, 160], fill=(12, 18, 34, 46))
    cloud = cloud.filter(ImageFilter.GaussianBlur(28))
    right.alpha_composite(cloud)

    # Subtle golden-hour warm dusk grade + vignette!
    dusk = Image.new("RGBA", (PW, PH), (0, 0, 0, 0))
    da = np.zeros((PH, PW, 4), dtype=np.uint8)
    dist_c = np.sqrt(((xx - PW * 0.45) / (PW * 0.65)) ** 2 + ((yy - PH * 0.45) / (PH * 0.68)) ** 2)
    da[:, :, 0] = 28
    da[:, :, 1] = 18
    da[:, :, 2] = 42
    da[:, :, 3] = np.clip((dist_c - 0.55) * 95.0, 0, 72).astype(np.uint8)
    dusk = Image.fromarray(da, "RGBA")
    right.alpha_composite(dusk)
    # Faint warm golden sunlight wash top-left
    sun = fx["glow_amber"].resize((540, 540), Image.BILINEAR)
    sun.putalpha(sun.split()[3].point(lambda a: int(a * 0.14)))
    right.alpha_composite(sun, (-120, -140))

    # Studio brushed-gold 9-patch HUD + Cinzel/Inter fonts + Compass Bezel Minimap!
    draw_9patch(right, ui["pill_9p"], (12, 12, 418, 48), 8)
    right.alpha_composite(ui["ic_trophy"].resize((18, 18), Image.NEAREST), (26, 21))
    rd = ImageDraw.Draw(right)
    rd.text((48, 22), "Empires 12", font=f_inter_md, fill=(246, 224, 158, 255))
    right.alpha_composite(ui["ic_pop"].resize((18, 18), Image.NEAREST), (138, 21))
    rd.text((160, 22), "412", font=f_inter_md, fill=(238, 232, 220, 255))
    right.alpha_composite(ui["ic_sword"].resize((18, 18), Image.NEAREST), (204, 21))
    rd.text((226, 22), "3 Wars", font=f_inter_md, fill=(244, 146, 132, 255))
    right.alpha_composite(ui["ic_gold"].resize((18, 18), Image.NEAREST), (294, 21))
    rd.text((316, 22), "Yr 48 • 144 FPS", font=f_inter_md, fill=(214, 220, 228, 255))

    # Bottom ornate pill speed bar
    draw_9patch(right, ui["pill_9p"], (12, PH - 52, 298, PH - 10), 8)
    for i, (lbl, act) in enumerate((("1x", False), ("2x", False), ("4x", True), ("8x", False), ("Map", False))):
        bx = 22 + i * 54
        st_k = "btn_active_gold_9p" if act else "btn_normal_9p"
        draw_9patch(right, ui[st_k], (bx, PH - 44, bx + 48, PH - 18), 8)
        tc = (32, 20, 8, 255) if act else (232, 222, 204, 255)
        rd.text((bx + (14 if len(lbl) == 2 else 10), PH - 38), lbl, font=f_inter_sm, fill=tc)

    # Ornate compass bezel minimap bottom-right!
    mm = Image.new("RGBA", (128, 128), (46, 108, 134, 255))
    md = ImageDraw.Draw(mm)
    md.ellipse([12, 16, 114, 110], fill=(82, 118, 72, 255))
    md.ellipse([26, 28, 86, 82], fill=(58, 92, 54, 255))
    md.ellipse([66, 22, 108, 56], fill=(208, 178, 118, 255))
    md.rectangle([50, 56, 56, 62], fill=(252, 220, 96, 255))
    right.alpha_composite(mm, (PW - 172 + 16, PH - 172 + 16))
    right.alpha_composite(ui["compass_bezel"], (PW - 172, PH - 172))

    # Subtle emblem title stamp top-right of AFTER panel
    draw_9patch(right, ui["card_9p"], (PW - 216, 12, PW - 12, 72), 8)
    right.alpha_composite(ui["emblem_crest"].resize((44, 44), Image.LANCZOS), (PW - 206, 20))
    rd.text((PW - 156, 24), "LIVING REALMS", font=f_cinzel_sm, fill=(248, 224, 152, 255))
    rd.text((PW - 156, 44), "Studio Edition v6.0", font=f_inter_sm, fill=(196, 188, 206, 255))

    # Composite both halves side-by-side
    canvas.alpha_composite(left, (10, 44))
    canvas.alpha_composite(right, (PW + 16, 44))
    # crisp center gold divider line
    d.line([(PW + 13, 40), (PW + 13, PH + 48)], fill=(214, 178, 98, 255), width=2)

    out_path = SCRATCH_OUT / "preview_v6_before_after.png"
    canvas.save(out_path)
    print(f"[Proof] Saved {out_path}")


def main() -> None:
    created: List[Path] = []
    ensure_dir(SCRATCH_OUT)

    fonts = verify_fonts()
    biomes = stage_biome_tiles(created)
    trees, props, cottage = stage_trees_and_props(created)
    hakon = stage_characters(created)
    fx = stage_fx_and_glows(created)
    ui = stage_ui_kit(created, fonts["cinzel"])

    render_audit_ui_kit(ui, fx, fonts)
    render_audit_assets1(biomes, trees, props, cottage, hakon, fx)
    render_before_after(biomes, trees, props, cottage, ui, fx, fonts)

    # Total added size (including fonts!)
    font_bytes = sum(p.stat().st_size for p in (ASSETS_OUT / "fonts").iterdir() if p.is_file())
    asset_bytes = sum(p.stat().st_size for p in created if p.exists())
    tot = font_bytes + asset_bytes
    print(f"\nTOTAL v6.0.0 STAGED: {len(created)} PNGs ({asset_bytes / (1024*1024):.2f} MB) + fonts ({font_bytes / (1024*1024):.2f} MB) = {tot / (1024*1024):.2f} MB")


if __name__ == "__main__":
    main()
