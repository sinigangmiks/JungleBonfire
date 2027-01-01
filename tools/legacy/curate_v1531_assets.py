#!/usr/bin/env python3
"""
Living Realms v15.3.1 — Curated Kitbash Asset Packer & Audio Transcoder.
Reads ONLY from shortlisted folders inside asset_vault/02_review_later/ and writes
compact, 2px-extruded atlases + compact mono .ogg audio inside jungle-bonfire/assets/.
"""

import json
import math
import os
import subprocess
from typing import Dict, List, Optional, Tuple

from PIL import Image, ImageEnhance

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ASSETS = os.path.join(REPO_ROOT, "assets")
ARENA_DIR = os.path.join(ASSETS, "v15_arena")
KITBASH_DIR = os.path.join(ASSETS, "arena_kitbash")
UI_DIR = os.path.join(ASSETS, "ui")
MUSIC_DIR = os.path.join(ASSETS, "audio", "music")
SFX_ARENA_DIR = os.path.join(ASSETS, "audio", "sfx", "arena")
SFX_UI_DIR = os.path.join(ASSETS, "audio", "sfx", "ui")

VAULT = r"C:\Users\Neian\Downloads\MyApps\asset_vault\02_review_later"
A3 = os.path.join(VAULT, "ASSETS3")
INC = os.path.join(VAULT, "incoming_assets")

PAD = 2  # 2px border extrusion between atlas cells
OUTLINE_RGB = (26, 20, 16)  # #1A1410 dark outline harmonization


def ensure_dir(p: str) -> None:
    os.makedirs(p, exist_ok=True)


def clamp_u8(v: float) -> int:
    return 0 if v < 0 else (255 if v > 255 else int(round(v)))


def harmonize_outline_and_grade(
    im: Image.Image,
    warm_grade: float = 0.0,
    unify_outline: bool = True,
    contrast: float = 1.04,
) -> Image.Image:
    """Gentle #1A1410 outline snap for near-black opaque pixels + warm amber/sandstone chiaroscuro grade."""
    rgba = im.convert("RGBA")
    if abs(contrast - 1.0) > 0.005:
        r, g, b, a = rgba.split()
        rgb = ImageEnhance.Contrast(Image.merge("RGB", (r, g, b))).enhance(contrast)
        r2, g2, b2 = rgb.split()
        rgba = Image.merge("RGBA", (r2, g2, b2, a))
    px = rgba.load()
    w, h = rgba.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if unify_outline and a >= 180 and r < 42 and g < 36 and b < 44:
                px[x, y] = (OUTLINE_RGB[0], OUTLINE_RGB[1], OUTLINE_RGB[2], a)
            elif warm_grade > 0.0:
                # Warm sandstone / chiaroscuro shift (preserves highlights and shadows cleanly)
                lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
                wr = r * (1.0 - warm_grade * 0.10) + (242.0 * lum + 18.0) * (warm_grade * 0.14)
                wg = g * (1.0 - warm_grade * 0.10) + (208.0 * lum + 10.0) * (warm_grade * 0.12)
                wb = b * (1.0 - warm_grade * 0.12) + (164.0 * lum + 4.0) * (warm_grade * 0.09)
                px[x, y] = (clamp_u8(wr), clamp_u8(wg), clamp_u8(wb), a)
    return rgba


def paste_extruded(dst: Image.Image, src: Image.Image, x: int, y: int, pad: int = PAD) -> None:
    """Paste src at (x, y) and extrude edge pixels outward by `pad` px to eliminate bleeding."""
    sw, sh = src.size
    dst.paste(src, (x, y))
    if pad <= 0 or sw <= 0 or sh <= 0:
        return
    top = src.crop((0, 0, sw, 1))
    bot = src.crop((0, sh - 1, sw, sh))
    lft = src.crop((0, 0, 1, sh))
    rgt = src.crop((sw - 1, 0, sw, sh))
    for i in range(1, pad + 1):
        dst.paste(top, (x, y - i))
        dst.paste(bot, (x, y + sh - 1 + i))
        dst.paste(lft, (x - i, y))
        dst.paste(rgt, (x + sw - 1 + i, y))
    tl = src.getpixel((0, 0))
    tr = src.getpixel((sw - 1, 0))
    bl = src.getpixel((0, sh - 1))
    br = src.getpixel((sw - 1, sh - 1))
    for dy in range(1, pad + 1):
        for dx in range(1, pad + 1):
            dst.putpixel((x - dx, y - dy), tl)
            dst.putpixel((x + sw - 1 + dx, y - dy), tr)
            dst.putpixel((x - dx, y + sh - 1 + dy), bl)
            dst.putpixel((x + sw - 1 + dx, y + sh - 1 + dy), br)


def pack_shelf(items: List[Tuple[str, Image.Image]], max_w: int = 1024, pad: int = PAD) -> Tuple[Image.Image, Dict[str, dict]]:
    """Deterministic shelf packer with 2px border extrusion per sprite."""
    # Sort tallest first for tight packing
    ordered = sorted(items, key=lambda kv: (-kv[1].height, -kv[1].width, kv[0]))
    gap = pad * 2 + 1
    x = pad
    y = pad
    row_h = 0
    placed = []
    used_w = pad
    for key, im in ordered:
        w, h = im.size
        if x + w + pad > max_w and x > pad:
            x = pad
            y += row_h + gap
            row_h = 0
        placed.append((key, im, x, y))
        x += w + gap
        used_w = max(used_w, x)
        row_h = max(row_h, h)
    atlas_w = max(16, int(math.ceil(used_w / 4.0) * 4))
    atlas_h = max(16, int(math.ceil((y + row_h + pad) / 4.0) * 4))
    canvas = Image.new("RGBA", (atlas_w, atlas_h), (0, 0, 0, 0))
    entries: Dict[str, dict] = {}
    for key, im, px_x, px_y in placed:
        paste_extruded(canvas, im, px_x, px_y, pad)
        entries[key] = {"x": px_x, "y": px_y, "w": im.width, "h": im.height}
    return canvas, entries


def slice_strip(path: str, cell_w: int, cell_h: int, row: int = 0, cols: Optional[List[int]] = None) -> List[Image.Image]:
    im = Image.open(path).convert("RGBA")
    total_cols = im.width // cell_w
    idx_list = cols if cols is not None else list(range(total_cols))
    frames = []
    for c in idx_list:
        if c < total_cols:
            frames.append(im.crop((c * cell_w, row * cell_h, (c + 1) * cell_w, (row + 1) * cell_h)))
    return frames


def union_bbox(frames: List[Image.Image]) -> Tuple[int, int, int, int]:
    min_x, min_y = 99999, 99999
    max_x, max_y = -1, -1
    for fr in frames:
        bb = fr.getbbox()
        if not bb:
            continue
        min_x = min(min_x, bb[0])
        min_y = min(min_y, bb[1])
        max_x = max(max_x, bb[2])
        max_y = max(max_y, bb[3])
    if max_x < 0:
        return (0, 0, frames[0].width, frames[0].height)
    # 1px safety border
    w, h = frames[0].size
    return (max(0, min_x - 1), max(0, min_y - 1), min(w, max_x + 1), min(h, max_y + 1))


def make_strip(frames: List[Image.Image], box: Tuple[int, int, int, int], flip_x: bool = False) -> Image.Image:
    cw = box[2] - box[0]
    ch = box[3] - box[1]
    out = Image.new("RGBA", (cw * len(frames), ch), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sub = fr.crop(box)
        if flip_x:
            sub = sub.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        sub = harmonize_outline_and_grade(sub, warm_grade=0.14, unify_outline=True, contrast=1.04)
        out.paste(sub, (i * cw, 0))
    return out


def make_portrait(idle_frame: Image.Image, target: int = 64) -> Image.Image:
    bb = idle_frame.getbbox()
    if not bb:
        return Image.new("RGBA", (target, target), (0, 0, 0, 0))
    crop = idle_frame.crop(bb)
    # Take upper 72% for crisp head+shoulders portrait
    ch = max(12, int(round(crop.height * 0.72)))
    head = crop.crop((0, 0, crop.width, ch))
    sq = max(head.width, head.height)
    canvas = Image.new("RGBA", (sq, sq), (0, 0, 0, 0))
    canvas.paste(head, ((sq - head.width) // 2, (sq - head.height) // 2))
    out = canvas.resize((target, target), Image.Resampling.NEAREST)
    return harmonize_outline_and_grade(out, warm_grade=0.12, unify_outline=True, contrast=1.05)


def measure_idle(idle_frame: Image.Image) -> Tuple[float, float, float]:
    bb = idle_frame.getbbox()
    if not bb:
        return (idle_frame.width * 0.5, float(idle_frame.height), float(idle_frame.height))
    cx = (bb[0] + bb[2]) * 0.5
    foot_y = float(bb[3])
    vis_h = float(bb[3] - bb[1])
    return (round(cx, 1), round(foot_y, 1), round(vis_h, 1))


def pack_new_fighters() -> Dict[str, dict]:
    print("[1/5] Packing 5 new unique Coliseum fighters...")
    manifest_path = os.path.join(ARENA_DIR, "manifest.json")
    with open(manifest_path, "r", encoding="utf-8") as f:
        manifest = json.load(f)

    fighters_spec = [
        (
            "martial_hero_3",
            {
                "idle": slice_strip(os.path.join(A3, r"Martial Hero 3\Sprite\Idle.png"), 126, 126),
                "run": slice_strip(os.path.join(A3, r"Martial Hero 3\Sprite\Run.png"), 126, 126),
                "attack1": slice_strip(os.path.join(A3, r"Martial Hero 3\Sprite\Attack1.png"), 126, 126),
                "attack2": slice_strip(os.path.join(A3, r"Martial Hero 3\Sprite\Attack3.png"), 126, 126),
                "hit": slice_strip(os.path.join(A3, r"Martial Hero 3\Sprite\Take Hit.png"), 126, 126),
                "death": slice_strip(os.path.join(A3, r"Martial Hero 3\Sprite\Death.png"), 126, 126),
            },
            False,
            52.0,
        ),
        (
            "hero_knight_2",
            {
                "idle": slice_strip(os.path.join(A3, r"Hero Knight 2\Sprites\Idle.png"), 140, 140),
                "run": slice_strip(os.path.join(A3, r"Hero Knight 2\Sprites\Run.png"), 140, 140),
                "attack1": slice_strip(os.path.join(A3, r"Hero Knight 2\Sprites\Attack.png"), 140, 140),
                "attack2": slice_strip(os.path.join(A3, r"Hero Knight 2\Sprites\Dash.png"), 140, 140),
                "hit": slice_strip(os.path.join(A3, r"Hero Knight 2\Sprites\Take Hit.png"), 140, 140),
                "death": slice_strip(os.path.join(A3, r"Hero Knight 2\Sprites\Death.png"), 140, 140),
            },
            False,
            52.0,
        ),
        (
            "medieval_king_1",
            {
                "idle": slice_strip(os.path.join(A3, r"Medieval King Pack\Idle.png"), 155, 155),
                "run": slice_strip(os.path.join(A3, r"Medieval King Pack\Run.png"), 155, 155),
                "attack1": slice_strip(os.path.join(A3, r"Medieval King Pack\Attack_1.png"), 155, 155),
                "attack2": slice_strip(os.path.join(A3, r"Medieval King Pack\Attack_2.png"), 155, 155),
                "hit": slice_strip(os.path.join(A3, r"Medieval King Pack\Hit.png"), 155, 155),
                "death": slice_strip(os.path.join(A3, r"Medieval King Pack\Death.png"), 155, 155),
            },
            False,
            54.0,
        ),
        (
            "gh_archer_green",
            {
                "idle": slice_strip(os.path.join(INC, r"GandalfHardcore Archer\GandalfHardcore Archer\GandalfHardcore Archer green sheet.png"), 64, 64, row=0, cols=[0, 1, 2, 3, 4]),
                "run": slice_strip(os.path.join(INC, r"GandalfHardcore Archer\GandalfHardcore Archer\GandalfHardcore Archer green sheet.png"), 64, 64, row=2, cols=[0, 1, 2, 3, 4, 5, 6, 7]),
                "attack1": slice_strip(os.path.join(INC, r"GandalfHardcore Archer\GandalfHardcore Archer\GandalfHardcore Archer green sheet.png"), 64, 64, row=1, cols=[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
                "hit": slice_strip(os.path.join(INC, r"GandalfHardcore Archer\GandalfHardcore Archer\GandalfHardcore Archer green sheet.png"), 64, 64, row=3, cols=[0, 1, 2]),
                "death": slice_strip(os.path.join(INC, r"GandalfHardcore Archer\GandalfHardcore Archer\GandalfHardcore Archer green sheet.png"), 64, 64, row=4, cols=[0, 1, 2, 3, 4, 5]),
            },
            True,
            50.0,
        ),
        (
            "fl_warrior_1",
            {
                "idle": slice_strip(os.path.join(INC, r"FL_Warrior_v1.1\_PNG\Warrior_idle.png"), 80, 80, row=0, cols=[0, 1, 2, 3, 4, 5, 6, 7]),
                "run": slice_strip(os.path.join(INC, r"FL_Warrior_v1.1\_PNG\Warrior_walk_run.png"), 80, 80, row=0, cols=[0, 1, 2, 3, 4, 5]),
                "attack1": slice_strip(os.path.join(INC, r"FL_Warrior_v1.1\_PNG\Warrior_sword_attacks.png"), 80, 80, row=0, cols=[0, 1, 2, 3, 4, 5]),
                "attack2": slice_strip(os.path.join(INC, r"FL_Warrior_v1.1\_PNG\Warrior_dagger_attacks.png"), 80, 80, row=0, cols=[0, 1, 2, 3, 4, 5]),
                "hit": slice_strip(os.path.join(INC, r"FL_Warrior_v1.1\_PNG\Warrior_idle.png"), 80, 80, row=0, cols=[0, 2, 4]),
                "death": slice_strip(os.path.join(INC, r"FL_Warrior_v1.1\_PNG\Warrior_special_moves.png"), 80, 80, row=0, cols=[0, 1, 2, 3]),
            },
            False,
            50.0,
        ),
    ]

    metrics_out: Dict[str, dict] = {}
    total_bytes = 0
    for fid, clips_raw, is_ranged, tgt_h in fighters_spec:
        # Filter out completely empty frames for clean loops
        clips_clean = {}
        all_frames = []
        for cname, frs in clips_raw.items():
            non_empty = [fr for fr in frs if fr.getbbox() is not None]
            if not non_empty:
                non_empty = [frs[0]]
            clips_clean[cname] = non_empty
            all_frames.extend(non_empty)

        box = union_bbox(all_frames)
        cw = box[2] - box[0]
        ch = box[3] - box[1]
        clips_meta = {}
        for cname, frs in clips_clean.items():
            strip = make_strip(frs, box)
            fname = f"{fid}_{cname}.png"
            out_p = os.path.join(ARENA_DIR, fname)
            strip.save(out_p, optimize=True)
            total_bytes += os.path.getsize(out_p)
            fps = 10 if cname in ("idle", "hit", "death") else (12 if cname == "run" else 14)
            loop = cname in ("idle", "run")
            clips_meta[cname] = {"file": fname, "frames": len(frs), "fps": fps, "loop": loop}

        idle_cropped = clips_clean["idle"][0].crop(box)
        port = make_portrait(idle_cropped, 64)
        port_name = f"{fid}_portrait.png"
        port_p = os.path.join(ARENA_DIR, port_name)
        port.save(port_p, optimize=True)
        total_bytes += os.path.getsize(port_p)

        cx, foot_y, vis_h = measure_idle(idle_cropped)
        entry = {
            "frame_w": cw,
            "frame_h": ch,
            "portrait": port_name,
            "clips": clips_meta,
            "metrics": [cx, foot_y, vis_h, tgt_h, 0.0, is_ranged],
        }
        manifest[fid] = entry
        metrics_out[fid] = entry["metrics"]
        print(f"  + {fid}: {cw}x{ch}, clips={list(clips_meta.keys())}, metrics={entry['metrics']}")

    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print(f"  -> Saved updated manifest.json ({len(manifest)} fighters total, new PNGs={total_bytes/1024:.1f} KB)")
    return metrics_out


def pack_stage_atlas() -> None:
    print("[2/5] Packing v1531_stage_atlas.png (backdrops, columns, arches, sconces)...")
    items: List[Tuple[str, Image.Image]] = []

    # Painterly sky & mountain layers (scaled neatly to 640x180 max)
    m_base = os.path.join(INC, r"Free Pixel Art plataformer painted style\Free Pixel Art plataformer painted style\PNG\Mountains")
    if os.path.isdir(m_base):
        bg = Image.open(os.path.join(m_base, "Background.png")).convert("RGBA").resize((480, 140), Image.Resampling.NEAREST)
        items.append(("sky_mountains_bg", harmonize_outline_and_grade(bg, warm_grade=0.55, unify_outline=False, contrast=1.08)))
        l1 = Image.open(os.path.join(m_base, "Layer 1 anim1.png")).convert("RGBA").resize((480, 140), Image.Resampling.NEAREST)
        items.append(("mountains_far", harmonize_outline_and_grade(l1, warm_grade=0.45, unify_outline=False, contrast=1.05)))
        l2 = Image.open(os.path.join(m_base, "Layer 2 anim1.png")).convert("RGBA").resize((480, 140), Image.Resampling.NEAREST)
        items.append(("mountains_near", harmonize_outline_and_grade(l2, warm_grade=0.45, unify_outline=False, contrast=1.06)))

    # Rolling hills (cropped mid silhouettes)
    h_base = os.path.join(INC, r"Free Pixel Art Hill\Free Pixel Art Hill\PNG")
    if os.path.isdir(h_base):
        for idx, fn in [("hills_2", "Hills Layer 02.png"), ("hills_3", "Hills Layer 03.png"), ("hills_4", "Hills Layer 04.png")]:
            fp = os.path.join(h_base, fn)
            if os.path.isfile(fp):
                him = Image.open(fp).convert("RGBA").resize((480, 160), Image.Resampling.NEAREST)
                items.append((idx, harmonize_outline_and_grade(him, warm_grade=0.52, unify_outline=False, contrast=1.05)))

    # Gothicvania church columns & background arch silhouette
    gc_base = os.path.join(INC, r"gothicvania church files\gothicvania church files\Assets\ENVIRONMENT")
    if os.path.isdir(gc_base):
        col_im = Image.open(os.path.join(gc_base, "column.png")).convert("RGBA")
        bb = col_im.getbbox()
        if bb:
            col_im = col_im.crop(bb)
        items.append(("church_column", harmonize_outline_and_grade(col_im, warm_grade=0.62, unify_outline=True, contrast=1.10)))
        arch_bg = Image.open(os.path.join(gc_base, "backgrounds.png")).convert("RGBA")
        # Take a clean architectural 312x160 arch bay from the sheet
        bay = arch_bg.crop((0, 0, min(312, arch_bg.width), min(192, arch_bg.height)))
        items.append(("church_arch_bg", harmonize_outline_and_grade(bay, warm_grade=0.58, unify_outline=True, contrast=1.06)))

    # RFCastle wall sconces (lightA01..03, lightB01..03) + castle arch crop
    rf_base = os.path.join(INC, "RFCastle_1.0")
    if os.path.isdir(rf_base):
        for i in range(1, 4):
            la = Image.open(os.path.join(rf_base, f"lightA0{i}.png")).convert("RGBA")
            items.append((f"sconce_a_{i}", harmonize_outline_and_grade(la, warm_grade=0.35, unify_outline=True, contrast=1.08)))
            lb = Image.open(os.path.join(rf_base, f"lightB0{i}.png")).convert("RGBA")
            items.append((f"sconce_b_{i}", harmonize_outline_and_grade(lb, warm_grade=0.35, unify_outline=True, contrast=1.08)))
        dec = Image.open(os.path.join(rf_base, "decorative.png")).convert("RGBA")
        # Top-left decorative banners/shields/pillars strip
        dec_crop = dec.crop((0, 0, min(256, dec.width), min(128, dec.height)))
        items.append(("rf_decor_strip", harmonize_outline_and_grade(dec_crop, warm_grade=0.55, unify_outline=True, contrast=1.08)))

    # POINTCLAIR Imperivm Arena props (banners, pillars, shields)
    pc_base = os.path.join(INC, r"POINTCLAIR_IMPERIVM_ARENA_FREE_STARTER_PACK\PNG_64x64")
    if os.path.isdir(pc_base):
        for k, fn in [
            ("arena_prop_01", "pointclair.imperivm-arena-props.arena_prop_01_v00.png"),
            ("arena_prop_09", "pointclair.imperivm-arena-props.arena_prop_09_v00.png"),
            ("arena_prop_27", "pointclair.imperivm-arena-props.arena_prop_27_v00.png"),
            ("arena_prop_34", "pointclair.imperivm-arena-props.arena_prop_34_v00.png"),
        ]:
            fp = os.path.join(pc_base, fn)
            if os.path.isfile(fp):
                pim = Image.open(fp).convert("RGBA")
                bb = pim.getbbox()
                if bb:
                    pim = pim.crop(bb)
                items.append((k, harmonize_outline_and_grade(pim, warm_grade=0.55, unify_outline=True, contrast=1.08)))

    # NOTE: boss-arena-topdown-pack-free-sampler intentionally SKIPPED per Adjustment #5 (top-down angle clash).
    atlas, entries = pack_shelf(items, max_w=1024, pad=PAD)
    ensure_dir(KITBASH_DIR)
    out_png = os.path.join(KITBASH_DIR, "v1531_stage_atlas.png")
    out_json = os.path.join(KITBASH_DIR, "v1531_stage_atlas.json")
    atlas.save(out_png, optimize=True)
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump({"size": [atlas.width, atlas.height], "pad": PAD, "entries": entries}, f, indent=2)
    print(f"  -> v1531_stage_atlas.png: {atlas.width}x{atlas.height} ({os.path.getsize(out_png)/1024:.1f} KB, {len(entries)} entries)")


def split_blue_tunic(im: Image.Image) -> Tuple[Image.Image, Image.Image]:
    """
    Adjustment #2: Neutralize ONLY the blue clothing pixels of MinifolksVillagers2/Blue/Outline/
    into a clean desaturated base + white mask layer (preserving #1A1410 outlines, skin, hair, tools).
    """
    rgba = im.convert("RGBA")
    w, h = rgba.size
    base = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    mask = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sp = rgba.load()
    bp = base.load()
    mp = mask.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = sp[x, y]
            if a == 0:
                continue
            # Snap near-black outlines to #1A1410
            if a >= 180 and r < 42 and g < 36 and b < 44:
                bp[x, y] = (OUTLINE_RGB[0], OUTLINE_RGB[1], OUTLINE_RGB[2], a)
                continue
            # Detect blue clothing pixels (strong blue dominance, non-dark outline)
            if b > 52 and b >= r * 1.20 and b >= g * 1.05:
                lum = clamp_u8(0.299 * r + 0.587 * g + 0.114 * b + 34.0)
                # Keep subtle neutral shadow in base & put tintable brightness in mask
                bp[x, y] = (clamp_u8(lum * 0.28), clamp_u8(lum * 0.25), clamp_u8(lum * 0.23), a)
                mv = clamp_u8(min(255.0, lum * 1.25))
                mp[x, y] = (mv, mv, mv, a)
            else:
                bp[x, y] = (r, g, b, a)
    return base, mask


def pack_crowd_atlas() -> None:
    print("[3/5] Packing v1531_crowd_atlas.png (MinifolksVillagers2 blue-clothing neutralized)...")
    c_dir = os.path.join(INC, r"MinifolksVillagers2\Blue\Outline")
    files = sorted([f for f in os.listdir(c_dir) if f.endswith(".png")])
    items: List[Tuple[str, Image.Image]] = []
    meta_roles: List[dict] = []
    for fn in files:
        role_id = os.path.splitext(fn)[0].lower()
        frames = slice_strip(os.path.join(c_dir, fn), 32, 32, row=0, cols=[0, 1, 2, 3])
        non_empty = [fr for fr in frames if fr.getbbox() is not None][:4]
        if not non_empty:
            continue
        ub = union_bbox(non_empty)
        cw = ub[2] - ub[0]
        ch = ub[3] - ub[1]
        base_strip = Image.new("RGBA", (cw * len(non_empty), ch), (0, 0, 0, 0))
        mask_strip = Image.new("RGBA", (cw * len(non_empty), ch), (0, 0, 0, 0))
        for i, fr in enumerate(non_empty):
            sub = fr.crop(ub)
            b_im, m_im = split_blue_tunic(sub)
            base_strip.paste(b_im, (i * cw, 0))
            mask_strip.paste(m_im, (i * cw, 0))
        bk = f"{role_id}_base"
        mk = f"{role_id}_mask"
        items.append((bk, base_strip))
        items.append((mk, mask_strip))
        meta_roles.append({"id": role_id, "base": bk, "mask": mk, "frames": len(non_empty), "cw": cw, "ch": ch})

    atlas, entries = pack_shelf(items, max_w=512, pad=PAD)
    ensure_dir(KITBASH_DIR)
    out_png = os.path.join(KITBASH_DIR, "v1531_crowd_atlas.png")
    out_json = os.path.join(KITBASH_DIR, "v1531_crowd_atlas.json")
    atlas.save(out_png, optimize=True)
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump({"size": [atlas.width, atlas.height], "pad": PAD, "roles": meta_roles, "entries": entries}, f, indent=2)
    print(f"  -> v1531_crowd_atlas.png: {atlas.width}x{atlas.height} ({os.path.getsize(out_png)/1024:.1f} KB, {len(meta_roles)} villager types)")


def load_seq_frames(folder: str, max_frames: int = 8) -> List[Image.Image]:
    if not os.path.isdir(folder):
        return []
    files = sorted([f for f in os.listdir(folder) if f.endswith(".png")])
    # Sort numeric suffixes properly (e.g. 1.png, 2.png, 10.png or 1_0.png .. 1_10.png)
    def sort_key(s: str):
        stem = os.path.splitext(s)[0]
        parts = stem.replace("frame", "").split("_")
        nums = []
        for p in parts:
            if p.isdigit():
                nums.append(int(p))
        return (nums, s)
    files.sort(key=sort_key)
    if len(files) > max_frames:
        step = len(files) / float(max_frames)
        picked = [files[min(len(files) - 1, int(i * step))] for i in range(max_frames)]
    else:
        picked = files
    return [Image.open(os.path.join(folder, f)).convert("RGBA") for f in picked]


def pack_vfx_atlas() -> None:
    print("[4/5] Packing v1531_arena_vfx.png (Mini Fires, Pixel VFX Essentials, MagickArrow, subtle blood)...")
    items: List[Tuple[str, Image.Image]] = []
    clips_meta: Dict[str, dict] = {}

    def add_vfx(key: str, frames: List[Image.Image], max_h: int = 36, warm: float = 0.0, fps: float = 14.0):
        non_empty = [fr for fr in frames if fr.getbbox() is not None]
        if not non_empty:
            return
        ub = union_bbox(non_empty)
        cw = ub[2] - ub[0]
        ch = ub[3] - ub[1]
        if ch > max_h:
            sc = max_h / float(ch)
            ncw = max(8, int(round(cw * sc)))
            nch = max_h
        else:
            ncw, nch = cw, ch
        strip = Image.new("RGBA", (ncw * len(non_empty), nch), (0, 0, 0, 0))
        for i, fr in enumerate(non_empty):
            sub = fr.crop(ub)
            if (ncw, nch) != (cw, ch):
                sub = sub.resize((ncw, nch), Image.Resampling.NEAREST)
            if warm > 0.0:
                sub = harmonize_outline_and_grade(sub, warm_grade=warm, unify_outline=False, contrast=1.06)
            strip.paste(sub, (i * ncw, 0))
        items.append((key, strip))
        clips_meta[key] = {"frames": len(non_empty), "cw": ncw, "ch": nch, "fps": fps}

    add_vfx("brazier_fire_1", load_seq_frames(os.path.join(INC, r"Mini Fires\1"), 8), max_h=32, warm=0.1, fps=12.0)
    add_vfx("brazier_fire_2", load_seq_frames(os.path.join(INC, r"Mini Fires\2"), 8), max_h=32, warm=0.1, fps=11.0)

    pv = os.path.join(INC, r"Pixel VFX Essentials\Frames")
    vfx_map = [
        ("fire_slash", r"Slashes\Fire Slash", 6, 32, 18.0),
        ("dark_slash", r"Slashes\Dark Slash", 8, 32, 18.0),
        ("katana_draw", r"Slashes\Katana Draw", 5, 32, 18.0),
        ("arrow_trail", r"Projectiles\Arrow Trail", 6, 20, 18.0),
        ("energy_bolt", r"Projectiles\Energy Bolt", 6, 24, 16.0),
        ("magic_missile", r"Projectiles\Magic Missile", 6, 24, 16.0),
        ("cast_circle", r"Magic\Cast Circle", 8, 32, 12.0),
        ("dark_curse", r"Magic\Dark Curse", 8, 32, 14.0),
        ("critical_star", r"Hit Sparks\Critical Star", 6, 32, 18.0),
        ("parry_flash", r"Hit Sparks\Parry Flash", 6, 32, 18.0),
        ("sand_burst", r"Smoke and Dust\Sand Burst", 6, 28, 15.0),
        ("smoke_dissipate", r"Smoke and Dust\Dissipate", 8, 32, 14.0),
    ]
    for key, rel, mf, mh, fps in vfx_map:
        add_vfx(key, load_seq_frames(os.path.join(pv, rel), mf), max_h=mh, fps=fps)

    add_vfx("magick_arrow", load_seq_frames(os.path.join(INC, r"MagickArrow\1"), 6), max_h=24, fps=16.0)
    add_vfx("blood_drop", load_seq_frames(os.path.join(INC, r"NEw pack blood\NEw pack blood\1"), 6), max_h=28, fps=16.0)

    atlas, entries = pack_shelf(items, max_w=1024, pad=PAD)
    ensure_dir(KITBASH_DIR)
    out_png = os.path.join(KITBASH_DIR, "v1531_arena_vfx.png")
    out_json = os.path.join(KITBASH_DIR, "v1531_arena_vfx.json")
    atlas.save(out_png, optimize=True)
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump({"size": [atlas.width, atlas.height], "pad": PAD, "clips": clips_meta, "entries": entries}, f, indent=2)
    print(f"  -> v1531_arena_vfx.png: {atlas.width}x{atlas.height} ({os.path.getsize(out_png)/1024:.1f} KB, {len(clips_meta)} VFX clips)")


def pack_ui_icons() -> None:
    print("[5/5] Packing v1531_rpg_icons.png (24 crisp 16x16 UI icons)...")
    i_dir = os.path.join(INC, r"rpg_icons_free\rpg_icons_free")
    items: List[Tuple[str, Image.Image]] = []
    for fn in sorted(os.listdir(i_dir)):
        if fn.endswith(".png"):
            key = os.path.splitext(fn)[0].lower()
            im = Image.open(os.path.join(i_dir, fn)).convert("RGBA")
            items.append((key, harmonize_outline_and_grade(im, warm_grade=0.10, unify_outline=True, contrast=1.06)))
    ensure_dir(UI_DIR)
    atlas, entries = pack_shelf(items, max_w=256, pad=PAD)
    out_png = os.path.join(UI_DIR, "v1531_rpg_icons.png")
    out_json = os.path.join(UI_DIR, "v1531_rpg_icons.json")
    atlas.save(out_png, optimize=True)
    with open(out_json, "w", encoding="utf-8") as f:
        json.dump({"size": [atlas.width, atlas.height], "pad": PAD, "entries": entries}, f, indent=2)
    print(f"  -> v1531_rpg_icons.png: {atlas.width}x{atlas.height} ({os.path.getsize(out_png)/1024:.1f} KB, {len(entries)} icons)")


def transcode_audio() -> None:
    print("[Audio] Transcoding compact mono .ogg SFX & 2 seamless arena loops...")
    import imageio_ffmpeg
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    jobs = [
        # 2 seamless arena music loops (mono 80 kbps, 44.1 kHz)
        (os.path.join(INC, r"Loops ogg\Loops ogg\2. Shadowforge Convergence (Loop).ogg"), os.path.join(MUSIC_DIR, "coliseum_battle_2.ogg"), "80k", 44100),
        (os.path.join(INC, r"Loops ogg\Loops ogg\4. Cursed Citadel (After Intro & Loop).ogg"), os.path.join(MUSIC_DIR, "coliseum_grand_final.ogg"), "80k", 44100),
        # Selective SFX (mono 64 kbps, 22.05 kHz)
        (os.path.join(INC, r"Minifantasy_Dungeon_SFX\08_human_charge_1.wav"), os.path.join(SFX_ARENA_DIR, "special_charge.ogg"), "64k", 22050),
        (os.path.join(INC, r"kenney_impact-sounds\Audio\impactPunch_medium_000.ogg"), os.path.join(SFX_ARENA_DIR, "body_thud.ogg"), "64k", 22050),
        (os.path.join(INC, r"kenney_interface-sounds\Audio\confirmation_001.ogg"), os.path.join(SFX_UI_DIR, "walkout_confirm.ogg"), "64k", 22050),
        (os.path.join(INC, r"kenney_interface-sounds\Audio\back_001.ogg"), os.path.join(SFX_UI_DIR, "ui_back.ogg"), "64k", 22050),
    ]
    total_b = 0
    for src, dst, br, sr in jobs:
        if not os.path.isfile(src):
            print(f"  [MISS] {src}")
            continue
        ensure_dir(os.path.dirname(dst))
        cmd = [
            ffmpeg, "-y", "-i", src,
            "-vn", "-ac", "1", "-ar", str(sr),
            "-c:a", "libvorbis", "-b:a", br,
            "-loglevel", "error",
            dst,
        ]
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode != 0:
            print(f"  [ERR] {os.path.basename(dst)}: {res.stderr.strip()}")
        else:
            sz = os.path.getsize(dst)
            total_b += sz
            print(f"  + {os.path.relpath(dst, ASSETS)}: {sz/1024:.1f} KB")
    print(f"  -> Audio total: {total_b/1024:.1f} KB")


def main() -> None:
    pack_new_fighters()
    pack_stage_atlas()
    pack_crowd_atlas()
    pack_vfx_atlas()
    pack_ui_icons()
    transcode_audio()
    print("DONE: v15.3.1 asset curation complete.")


if __name__ == "__main__":
    main()
