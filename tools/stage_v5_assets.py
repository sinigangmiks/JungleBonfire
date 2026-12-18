"""
Living Realms v5.0.0 — Additional Assets Staging, Grid Verification & Proof Renderer.

Strictly reads from clean sources in `c:\\Users\\Neian\\Downloads\\Additional Assets\\PNG\\`
(ignoring __MACOSX/, PSD/, ASEPRITE/, With_shadow/, ._*, and split part sheets).
Keeps ALL existing v4.0.0 assets intact.

Stages:
  - assets/races/orc{1,2,3}_{idle,walk,attack}.png      (64x64 cells, verified 0=D, 1=U, 2=L, 3=R)
  - assets/races/vamp{1,2,3}_{idle,walk,attack}.png     (64x64 cells, verified 0=D, 1=U, 2=L, 3=R)
  - assets/enemies/slime{1,2,3}_{idle,walk,attack}.png  (64x64 cells, verified 0=D, 1=U, 2=L, 3=R)
  - assets/fx/siege_fire_strip.png                      (roaring vertical flames from fire_trap.png, zero nozzle)
  - assets/wonders/cursed_tree{1,2,3}_strip.png         (6x1 horizontal strips from Animation1..3.png row 0)
  - assets/wonders/throne_lord{1,2,3}_strip.png         (6x1 horizontal strips from Animation4..6.png row 0)
  - assets/ruins/{palette}_{1,2,3}.png                  (24 PNGs across 8 biome palettes)
  - assets/props/*.png                                  (clean trimmed war props, dragon skulls, barrels, banners, mini statues)

Renders proof sheet:
  - C:\\Users\\Neian\\.gemini\\antigravity\\brain\\9dbfb5a4-7e58-441f-946d-be1407137ff5\\scratch\\audit_v5_additional.png
"""

from __future__ import annotations

import os
import shutil
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

import numpy as np
from PIL import Image, ImageDraw

SRC_PNG = Path(r"c:\Users\Neian\Downloads\Additional Assets\PNG")
REPO_ROOT = Path(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire")
ASSETS_OUT = REPO_ROOT / "assets"
SCRATCH_OUT = Path(
    r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\scratch"
)


def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


def extract_component(
    arr: np.ndarray,
    seed_xy: Tuple[int, int],
    box: Tuple[int, int, int, int],
    gap_dilate: int = 1,
    alpha_thr: int = 10,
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


def crop_tight(arr: np.ndarray, box: Tuple[int, int, int, int]) -> Image.Image:
    x0, y0, x1, y1 = box
    sub = arr[y0:y1, x0:x1]
    ys, xs = np.where(sub[:, :, 3] > 10)
    if len(ys) == 0:
        return Image.new("RGBA", (1, 1), (0, 0, 0, 0))
    return Image.fromarray(sub[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1], "RGBA")


def track_added_bytes(paths: List[Path]) -> int:
    return sum(p.stat().st_size for p in paths if p.exists())


# ---------------------------------------------------------------------------
# 1. Animated 4-dir Character Sheets (orc1..3, vamp1..3, slime1..3)
# ---------------------------------------------------------------------------
def stage_characters(created: List[Path]) -> Dict[str, dict]:
    ensure_dir(ASSETS_OUT / "races")
    ensure_dir(ASSETS_OUT / "enemies")

    specs = [
        ("orc1", "races", "Orc1/Without_shadow/orc1_{}_without_shadow.png", False),
        ("orc2", "races", "Orc2/Without_shadow/orc2_{}_without_shadow.png", False),
        ("orc3", "races", "Orc3/Without_shadow/orc3_{}_without_shadow.png", False),
        ("vamp1", "races", "Vampires1/Without_shadow/Vampires1_{}_without_shadow.png", True),
        ("vamp2", "races", "Vampires2/Without_shadow/Vampires2_{}_without_shadow.png", True),
        ("vamp3", "races", "Vampires3/Without_shadow/Vampires3_{}_without_shadow.png", True),
        ("slime1", "enemies", "Slime1/Without_shadow/Slime1_{}_without_shadow.png", True),
        ("slime2", "enemies", "Slime2/Without_shadow/Slime2_{}_without_shadow.png", True),
        ("slime3", "enemies", "Slime3/Without_shadow/Slime3_{}_without_shadow.png", True),
    ]

    stats: Dict[str, dict] = {}
    print("[Characters (verified 64x64 cells, row order: 0=Down, 1=Up, 2=Left, 3=Right)]")
    for nm, subdir, pat, cap_act in specs:
        for act in ("idle", "walk", "attack"):
            src = SRC_PNG / pat.format(act.capitalize() if cap_act else act)
            assert src.exists(), f"Missing {src}"
            dst = ASSETS_OUT / subdir / f"{nm}_{act}.png"
            shutil.copy2(src, dst)
            created.append(dst)

            im = Image.open(dst).convert("RGBA")
            arr = np.array(im)
            assert im.width % 64 == 0 and im.height == 256, f"Bad dims {dst}: {im.size}"
            cols = im.width // 64
            rows = 4
            row_counts: List[int] = []
            opaque_hs: List[int] = []
            bottom_pads: List[int] = []
            for r in range(rows):
                n = 0
                for c in range(cols):
                    cell = arr[r * 64 : (r + 1) * 64, c * 64 : (c + 1) * 64]
                    al = cell[:, :, 3] > 10
                    if int(al.sum()) > 5:
                        n += 1
                        ys, _ = np.where(al)
                        opaque_hs.append(int(ys.max() - ys.min() + 1))
                        bottom_pads.append(int(63 - ys.max()))
                row_counts.append(n)
            # Check for trailing empty cols or clipped borders across all rows
            assert all(rc == cols for rc in row_counts), f"{dst.name} uneven rows: {row_counts}"
            # Compute representative idle/walk metrics (row 0 average height & feet bottom pad)
            avg_h = round(float(np.mean(opaque_hs)), 1)
            min_bp = int(min(bottom_pads))
            med_bp = round(float(np.median(bottom_pads)), 1)
            key = f"{nm}_{act}"
            stats[key] = {
                "path": dst,
                "size": im.size,
                "cols": cols,
                "rows": rows,
                "cw": 64,
                "ch": 64,
                "row_counts": row_counts,
                "avg_h": avg_h,
                "max_h": int(max(opaque_hs)),
                "min_bottom_pad": min_bp,
                "med_bottom_pad": med_bp,
            }
            print(
                f"  {subdir}/{dst.name}: {im.width}x{im.height} ({cols}x{rows}@64x64) "
                f"rows={row_counts} opaque_h={avg_h}px (max={max(opaque_hs)}) feet_bot_pad={med_bp}px (min={min_bp})"
            )
    return stats


# ---------------------------------------------------------------------------
# 2. Animated Wonders (cursed_tree1..3, throne_lord1..3) & Siege Fire
# ---------------------------------------------------------------------------
def stage_siege_fire(created: List[Path]) -> Tuple[Image.Image, dict]:
    ensure_dir(ASSETS_OUT / "fx")
    raw = np.array(Image.open(SRC_PNG / "fire_trap.png").convert("RGBA"))

    # Verified repeating stride in fire_trap.png (1008x128): 9 frames of 112px!
    # Left-up vertical nozzle sits at local_x center = 17, metal slate nozzle occupies y >= 51.
    # Tiles 2..7 (6 frames) give the complete roaring vertical golden flame cycle (build -> peak -> embers).
    tile_indices = [2, 3, 4, 5, 6, 7]
    cw, ch = 32, 56
    strip = Image.new("RGBA", (cw * len(tile_indices), ch), (0, 0, 0, 0))

    # Strip the slate-blue nozzle cleanly (y <= 51 or non-slate pixels right at nozzle lip y=50..53)
    for fi, ti in enumerate(tile_indices):
        tx0 = ti * 112
        # local_x = 1..33 centers on nozzle center x=17 (flame max x=[5..30] inside left nozzle zone)
        sub = raw[0:56, tx0 + 1 : tx0 + 33].copy()
        # Erase right-up / side nozzle bleed if any (only x<=29 belongs to left-up flame)
        # Keep strictly warm golden/orange/charcoal flame pixels & erase cool slate nozzle (b > r+5) at y>=48
        for y in range(48, 56):
            for x in range(cw):
                r, g, b, a = int(sub[y, x, 0]), int(sub[y, x, 1]), int(sub[y, x, 2]), int(sub[y, x, 3])
                if a == 0:
                    continue
                if y >= 52 or (b >= r + 4) or (r < 95 and g < 95 and b >= r - 2):
                    sub[y, x, 3] = 0
        # Also remove stray dark metal nozzle outline around y=50..52 (exact nozzle top is x=10..23, y=51)
        # Keep flame strictly connected above y=52
        sub[52:, :, 3] = 0
        # Erase the tiny side-edge pixels of the neighboring right-up nozzle if x>=30
        strip.alpha_composite(Image.fromarray(sub, "RGBA"), (fi * cw, 0))

    # Verify zero slate nozzle pixels left at bottom
    sa = np.array(strip)
    nozz_px = int(((sa[48:, :, 2].astype(int) > sa[48:, :, 0].astype(int) + 6) & (sa[48:, :, 3] > 0)).sum())
    assert nozz_px == 0, f"siege_fire_strip still has {nozz_px} slate nozzle pixels!"

    out_path = ASSETS_OUT / "fx" / "siege_fire_strip.png"
    strip.save(out_path)
    created.append(out_path)
    meta = {"size": strip.size, "cols": len(tile_indices), "rows": 1, "cw": cw, "ch": ch, "src_tiles": tile_indices}
    print(f"[Siege Fire] fx/{out_path.name}: {strip.width}x{strip.height} ({len(tile_indices)}x1@{cw}x{ch}) nozz_px={nozz_px}")
    return strip, meta


def stage_wonders(created: List[Path]) -> Dict[str, dict]:
    ensure_dir(ASSETS_OUT / "wonders")

    # Animation1..6.png are 6 cols x 3 rows where row 0 is the brightest crispest loop.
    # Animation1 (592x384) has exact 96px root stride starting at x=7, with ~4px right branch tip overhang.
    # Component-mask each tree in row 0 inside a generous padded window and center cleanly on a 104x128 cell!
    out_meta: Dict[str, dict] = {}
    print("[Wonders (row 0 = brightest crispest 6-frame loop)]")

    # cursed_tree1 from Animation1.png
    a1 = np.array(Image.open(SRC_PNG / "Animation1.png").convert("RGBA"))
    cw1, ch1 = 104, 128
    t1_strip = Image.new("RGBA", (cw1 * 6, ch1), (0, 0, 0, 0))
    for i in range(6):
        root_x = 7 + i * 96
        win_x0 = max(0, root_x - 2)
        win_x1 = min(a1.shape[1], root_x + 104)
        # Seed firmly on trunk center (root_x + 28, y=95) with gap_dilate=3?
        # Wait: dripping green dots float slightly beside branches — use pure x-window slice on the 96px
        # seam (local minima at 9 + i*96 except left root starts at 7!) or exact mask + nearby drip dots.
        # Better: slice [max(0, 7+i*96) .. min(592, 7+i*96+96)]? Only 1-2 twig tip pixels cross x=i*96+9.
        # Let's check exact component with gap_dilate=1; add any isolated drip pixels strictly inside [root_x+8, root_x+88].
        sub = a1[0:128, win_x0:win_x1].copy()
        # Clean stray left pixels from previous tree's branch tip (x < root_x, y < 100)
        if i > 0:
            sub[0:100, 0 : (root_x - win_x0), 3] = 0
        # Clean stray right pixels from next tree's left root edge (x >= root_x + 96, y >= 100)
        if i < 5:
            rx_cut = (root_x + 96) - win_x0
            if rx_cut < sub.shape[1]:
                sub[100:, rx_cut:, 3] = 0
        # Place cleanly into cw1 x ch1 aligned so root_x sits at x=4 inside cell (keeps full 96..102 branch span!)
        frame = np.zeros((ch1, cw1, 4), dtype=np.uint8)
        copy_w = min(cw1 - 2, sub.shape[1])
        frame[:, 2 : 2 + copy_w] = sub[:, :copy_w]
        t1_strip.alpha_composite(Image.fromarray(frame, "RGBA"), (i * cw1, 0))
    p1 = ASSETS_OUT / "wonders" / "cursed_tree1_strip.png"
    t1_strip.save(p1)
    created.append(p1)
    out_meta["cursed_tree1"] = {"path": p1, "size": t1_strip.size, "cols": 6, "rows": 1, "cw": cw1, "ch": ch1}
    print(f"  wonders/{p1.name}: {t1_strip.width}x{t1_strip.height} (6x1@{cw1}x{ch1})")

    # Exact integer grids for Animation2..6 row 0
    specs = [
        ("cursed_tree2", "Animation2.png", 80, 96),
        ("cursed_tree3", "Animation3.png", 64, 64),
        ("throne_lord1", "Animation4.png", 80, 112),
        ("throne_lord2", "Animation5.png", 96, 112),
        ("throne_lord3", "Animation6.png", 48, 80),
    ]
    for nm, fname, cw, ch in specs:
        im = Image.open(SRC_PNG / fname).convert("RGBA")
        assert im.width == cw * 6 and im.height == ch * 3, f"Bad grid {fname}: {im.size}"
        strip = im.crop((0, 0, cw * 6, ch))
        out_path = ASSETS_OUT / "wonders" / f"{nm}_strip.png"
        strip.save(out_path)
        created.append(out_path)
        out_meta[nm] = {"path": out_path, "size": strip.size, "cols": 6, "rows": 1, "cw": cw, "ch": ch}
        print(f"  wonders/{out_path.name}: {strip.width}x{strip.height} (6x1@{cw}x{ch})")
    return out_meta


# ---------------------------------------------------------------------------
# 3. Biome-matched Ruins (8 palettes x 3 variants = 24 PNGs)
# ---------------------------------------------------------------------------
def stage_biome_ruins(created: List[Path]) -> List[Tuple[str, Tuple[int, int]]]:
    out_dir = ASSETS_OUT / "ruins"
    ensure_dir(out_dir)

    palettes = [
        ("Blue-gray", "blue_gray"),
        ("Brown-gray", "brown_gray"),
        ("Brown", "brown"),
        ("Sand", "sand"),
        ("Snow", "snow"),
        ("Water", "water"),
        ("White", "white"),
        ("Yellow", "yellow"),
    ]
    staged: List[Tuple[str, Tuple[int, int]]] = []
    print("[Biome Ruins (24 PNGs, kept existing arch1/arch2/pillar1/statue_marble)]")
    for src_pal, dst_pal in palettes:
        sizes_str = []
        for idx in (1, 2, 3):
            src = SRC_PNG / "Assets" / f"{src_pal}_ruins{idx}.png"
            assert src.exists(), f"Missing {src}"
            dst = out_dir / f"{dst_pal}_{idx}.png"
            shutil.copy2(src, dst)
            created.append(dst)
            sz = Image.open(dst).size
            staged.append((dst.name, sz))
            sizes_str.append(f"{sz[0]}x{sz[1]}")
        print(f"  {dst_pal}_{{1,2,3}}.png: {', '.join(sizes_str)}")
    return staged


# ---------------------------------------------------------------------------
# 4. War Props & Banners (connected-component slice from Other_objects.png)
# ---------------------------------------------------------------------------
def stage_props(created: List[Path]) -> List[Tuple[str, Tuple[int, int], Image.Image]]:
    out_dir = ASSETS_OUT / "props"
    ensure_dir(out_dir)
    arr = np.array(Image.open(SRC_PNG / "Other_objects.png").convert("RGBA"))

    # Verified component bounding boxes from _dbg_v5_Other_objects.png (352x112)
    # Note: split [16] and [19] small pennant pairs right down the gap between red & blue!
    specs = [
        ("dragon_skull_big", (24, 24), (5, 2, 43, 50), 1),
        ("dragon_skull_med", (64, 24), (50, 9, 78, 39), 1),
        ("dragon_skull_sm", (96, 22), (85, 6, 108, 39), 1),
        ("dragon_skull_axe_big", (139, 26), (116, 2, 162, 50), 1),
        ("dragon_skull_axe_med", (177, 24), (162, 9, 193, 39), 1),
        ("dragon_skull_axe_sm", (209, 22), (197, 6, 221, 39), 1),
        ("dragon_skull_gold_big", (251, 26), (228, 2, 274, 52), 1),
        ("dragon_skull_gold_med", (289, 25), (274, 9, 305, 42), 1),
        ("dragon_skull_gold_sm", (320, 24), (307, 6, 333, 42), 1),
        ("barrel_a", (16, 75), (0, 52, 33, 98), 1),
        ("barrel_b", (48, 75), (32, 52, 65, 98), 1),
        ("statue_knight_a", (80, 72), (68, 56, 93, 88), 1),
        ("statue_knight_b", (111, 72), (100, 56, 123, 88), 1),
        ("statue_knight_c", (143, 72), (131, 57, 156, 88), 1),
        ("banner_red_tall", (175, 78), (162, 61, 189, 96), 1),
        ("banner_blue_tall", (207, 78), (194, 61, 221, 96), 1),
        ("banner_red_round", (271, 87), (258, 70, 285, 105), 1),
        ("banner_blue_round", (303, 87), (290, 70, 317, 105), 1),
    ]

    props: List[Tuple[str, Tuple[int, int], Image.Image]] = []
    print("[War Props & Banners (assets/props/)]")
    for nm, seed_xy, box, dil in specs:
        im = extract_component(arr, seed_xy, box, gap_dilate=dil)
        dst = out_dir / f"{nm}.png"
        im.save(dst)
        created.append(dst)
        props.append((nm, im.size, im))
        print(f"  props/{dst.name}: {im.width}x{im.height} RGBA")

    # Split small red/blue pennant pairs tightly at midpoint x (checked visually: [16]=(225..256), [19]=(321..352))
    for pair_label, x0, x1, y0, y1 in (
        ("sm", 225, 256, 61, 85),
        ("sm_low", 321, 352, 70, 94),
    ):
        mid = (x0 + x1) // 2
        for side, sx0, sx1 in (("red", x0, mid), ("blue", mid, x1)):
            im = crop_tight(arr, (sx0, y0, sx1, y1))
            nm = f"banner_{side}_{pair_label}"
            dst = out_dir / f"{nm}.png"
            im.save(dst)
            created.append(dst)
            props.append((nm, im.size, im))
            print(f"  props/{dst.name}: {im.width}x{im.height} RGBA")
    return props


# ---------------------------------------------------------------------------
# 5. Offline Visual Proof Sheet (audit_v5_additional.png)
# ---------------------------------------------------------------------------
def render_audit_sheet(
    char_stats: Dict[str, dict],
    fire_strip: Image.Image,
    fire_meta: dict,
    wonders_meta: Dict[str, dict],
    biome_ruins: List[Tuple[str, Tuple[int, int]]],
    props: List[Tuple[str, Tuple[int, int], Image.Image]],
) -> Path:
    ensure_dir(SCRATCH_OUT)
    W, H = 1480, 1080
    canvas = Image.new("RGBA", (W, H), (30, 38, 48, 255))
    d = ImageDraw.Draw(canvas)

    d.rectangle([0, 0, W, 34], fill=(16, 20, 28, 255))
    d.text((14, 10), "Living Realms v5.0.0 - Additional Assets Audit (Orc/Vamp/Slime 4-dir rows, Siege Fire, Cursed Trees, Throne Lords, 24 Ruins, War Props)", fill=(255, 232, 150, 255))

    # --- Left Column: Orc1..3, Vamp1..3, Slime1..3 (all 4 rows: 0=D, 1=U, 2=L, 3=R + attack f3) ---
    d.text((14, 44), "Characters (64x64 cells | verified 0=Down, 1=Up, 2=Left, 3=Right | zero shadow discs)", fill=(195, 228, 255, 255))
    char_names = ["orc1", "orc2", "orc3", "vamp1", "vamp2", "vamp3", "slime1", "slime2", "slime3"]
    for i, nm in enumerate(char_names):
        y = 66 + i * 68
        st_w = char_stats[f"{nm}_walk"]
        st_a = char_stats[f"{nm}_attack"]
        im_w = Image.open(st_w["path"]).convert("RGBA")
        im_a = Image.open(st_a["path"]).convert("RGBA")
        d.rectangle([12, y, 560, y + 64], fill=(42, 52, 66, 255), outline=(74, 90, 112, 255))
        d.text((18, y + 6), f"{nm}", fill=(255, 232, 140, 255))
        d.text((18, y + 22), f"w:{st_w['cols']}f i:{char_stats[nm+'_idle']['cols']}f", fill=(190, 210, 230, 255))
        d.text((18, y + 36), f"a:{st_a['cols']}f h:{int(st_w['avg_h'])}", fill=(190, 210, 230, 255))
        # Walk f0 across all 4 direction rows
        for r, rl in enumerate(("D", "U", "L", "R")):
            cell = im_w.crop((0, r * 64, 64, (r + 1) * 64))
            canvas.alpha_composite(cell, (116 + r * 64, y))
            d.text((118 + r * 64, y + 2), rl, fill=(140, 235, 255, 255))
        # Attack sample frame (mid swing) row 0 & row 3
        ac_mid = min(st_a["cols"] - 1, st_a["cols"] // 2)
        d.line([(374, y + 4), (374, y + 60)], fill=(96, 114, 140, 255))
        canvas.alpha_composite(im_a.crop((ac_mid * 64, 0, (ac_mid + 1) * 64, 64)), (382, y))
        canvas.alpha_composite(im_a.crop((ac_mid * 64, 3 * 64, (ac_mid + 1) * 64, 4 * 64)), (466, y))
        d.text((384, y + 2), f"atk f{ac_mid} D", fill=(255, 190, 140, 255))
        d.text((468, y + 2), f"atk f{ac_mid} R", fill=(255, 190, 140, 255))

    # --- Top-Right: Siege Fire Strip (all 6 frames, zero nozzle) ---
    fx, fy = 582, 44
    d.text((fx, fy), f"fx/siege_fire_strip.png ({fire_strip.width}x{fire_strip.height}, 6x1 @ {fire_meta['cw']}x{fire_meta['ch']}, zero nozzle)", fill=(195, 228, 255, 255))
    d.rectangle([fx, fy + 22, fx + 882, fy + 150], fill=(38, 30, 32, 255), outline=(108, 86, 78, 255))
    for fi in range(fire_meta["cols"]):
        fr = fire_strip.crop((fi * fire_meta["cw"], 0, (fi + 1) * fire_meta["cw"], fire_meta["ch"]))
        fr2 = fr.resize((fire_meta["cw"] * 2, fire_meta["ch"] * 2), Image.NEAREST)
        canvas.alpha_composite(fr2, (fx + 18 + fi * 138, fy + 30))
        d.text((fx + 32 + fi * 138, fy + 132), f"f{fi} (t{fire_meta['src_tiles'][fi]})", fill=(255, 220, 140, 255))

    # --- Mid-Right: Cursed Trees 1..3 (f0, f2, f4 each) ---
    wx, wy = 582, 210
    d.text((wx, wy), "wonders/cursed_tree1..3_strip.png (6x1 strips, showing f0/f2/f4)", fill=(195, 228, 255, 255))
    cx = wx
    for nm in ("cursed_tree1", "cursed_tree2", "cursed_tree3"):
        wm = wonders_meta[nm]
        im = Image.open(wm["path"]).convert("RGBA")
        cw, ch = wm["cw"], wm["ch"]
        sc = min(1.0, 108.0 / ch)
        dw = int(round(cw * sc))
        dh = int(round(ch * sc))
        box_w = dw * 3 + 20
        d.rectangle([cx, wy + 20, cx + box_w, wy + 158], fill=(42, 54, 46, 255), outline=(86, 112, 92, 255))
        d.text((cx + 6, wy + 24), f"{nm} ({cw}x{ch}x6)", fill=(235, 248, 210, 255))
        for k, fi in enumerate((0, 2, 4)):
            fr = im.crop((fi * cw, 0, (fi + 1) * cw, ch)).resize((dw, dh), Image.NEAREST)
            canvas.alpha_composite(fr, (cx + 8 + k * (dw + 2), wy + 150 - dh))
        cx += box_w + 10

    # --- Lower-Right: Throne Lords 1..3 (f0, f2, f4 each) ---
    tx, ty = 582, 386
    d.text((tx, ty), "wonders/throne_lord1..3_strip.png (6x1 strips, showing f0/f2/f4)", fill=(195, 228, 255, 255))
    cx = tx
    for nm in ("throne_lord1", "throne_lord2", "throne_lord3"):
        wm = wonders_meta[nm]
        im = Image.open(wm["path"]).convert("RGBA")
        cw, ch = wm["cw"], wm["ch"]
        sc = min(1.0, 108.0 / ch)
        dw = int(round(cw * sc))
        dh = int(round(ch * sc))
        box_w = dw * 3 + 20
        d.rectangle([cx, ty + 20, cx + box_w, ty + 158], fill=(40, 42, 58, 255), outline=(92, 98, 130, 255))
        d.text((cx + 6, ty + 24), f"{nm} ({cw}x{ch}x6)", fill=(230, 228, 255, 255))
        for k, fi in enumerate((0, 2, 4)):
            fr = im.crop((fi * cw, 0, (fi + 1) * cw, ch)).resize((dw, dh), Image.NEAREST)
            canvas.alpha_composite(fr, (cx + 8 + k * (dw + 2), ty + 150 - dh))
        cx += box_w + 10

    # --- Bottom-Right: War Props & Banners (all 22 sliced PNGs!) ---
    px, py = 582, 560
    d.text((px, py), f"assets/props/ ({len(props)} clean trimmed RGBA war props, barrels, dragon skulls, banners, mini statues)", fill=(195, 228, 255, 255))
    d.rectangle([px, py + 20, px + 882, py + 154], fill=(48, 56, 68, 255), outline=(88, 102, 122, 255))
    ox, oy = px + 10, py + 28
    row_h = 0
    for nm, (pw, ph), pim in props:
        if ox + max(pw, 40) + 12 > px + 876:
            ox = px + 10
            oy += row_h + 18
            row_h = 0
        canvas.alpha_composite(pim, (ox, oy))
        lbl = nm.replace("dragon_skull_", "ds_").replace("statue_knight_", "sk_").replace("banner_", "bn_").replace("_sm_low", "_sl")
        d.text((ox, oy + ph + 2), lbl, fill=(225, 235, 245, 255))
        ox += max(pw, len(lbl) * 6 + 6, 46) + 8
        row_h = max(row_h, ph)

    # --- Bottom Full-Width: All 8 Biome Ruin Palettes x 3 Variants (24 PNGs) ---
    rx, ry = 14, 706
    d.text((rx, ry), "assets/ruins/ - 8 Biome Palettes x 3 Variants (24 PNGs, scaled to fit; existing arch1/arch2/pillar1/statue_marble kept intact)", fill=(195, 228, 255, 255))
    pals = ["blue_gray", "brown_gray", "brown", "sand", "snow", "water", "white", "yellow"]
    for pi, pal in enumerate(pals):
        bx = rx + pi * 182
        by = ry + 22
        d.rectangle([bx, by, bx + 174, by + 320], fill=(46, 56, 62, 255), outline=(84, 102, 112, 255))
        d.text((bx + 8, by + 6), pal, fill=(255, 236, 160, 255))
        cy = by + 26
        for idx in (1, 2, 3):
            fp = ASSETS_OUT / "ruins" / f"{pal}_{idx}.png"
            im = Image.open(fp).convert("RGBA")
            sc = min(1.0, 74.0 / im.height, 146.0 / im.width)
            disp = im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.NEAREST)
            canvas.alpha_composite(disp, (bx + (174 - disp.width) // 2, cy + (76 - disp.height) // 2))
            d.text((bx + 8, cy + 78), f"#{idx} ({im.width}x{im.height})", fill=(210, 228, 220, 255))
            cy += 98

    out_path = SCRATCH_OUT / "audit_v5_additional.png"
    canvas.save(out_path)
    print(f"[Proof] Saved {out_path}")
    return out_path


def main() -> None:
    created: List[Path] = []
    char_stats = stage_characters(created)
    fire_strip, fire_meta = stage_siege_fire(created)
    wonders_meta = stage_wonders(created)
    biome_ruins = stage_biome_ruins(created)
    props = stage_props(created)
    render_audit_sheet(char_stats, fire_strip, fire_meta, wonders_meta, biome_ruins, props)

    total_bytes = track_added_bytes(created)
    print(f"\nTOTAL STAGED FILES: {len(created)} PNGs, TOTAL SIZE: {total_bytes / (1024 * 1024):.2f} MB ({total_bytes // 1024} KB)")


if __name__ == "__main__":
    main()
