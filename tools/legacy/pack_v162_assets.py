"""Living Realms v16.2.0 — Anchor-Driven Nano Banana Asset Extractor & Packer.

Extracts sprites from the locked Master Style Anchor-matched Nano Banana JPG sheets
(placed on flat uniform dark obsidian #181410 backgrounds to avoid neon JPEG fringes),
applies border-flood alpha extraction + hole preservation + warm-umber #241A13 edge
stabilization + crisp unified pixel downscaling, and writes lossless RGBA PNG assets
directly into jungle-bonfire/assets/.

Also generates visual contact sheets in the scratch directory so every single output
asset can be critically inspected via read_file before Godot integration.
"""
from __future__ import annotations

import collections
import json
import math
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

REPO = Path(r"C:\Users\Neian\Downloads\MyApps\jungle-bonfire")
ASSETS = REPO / "assets"
ART = Path(r"C:\Users\Neian\.gemini\antigravity\brain\31995d07-cced-4210-9a9a-c4dccaef61ac")
CHECK_DIR = ART / "scratch" / "v162_pass1_check"
CHECK_DIR.mkdir(parents=True, exist_ok=True)

SHEET_UI_A = ART / "v162_ui_icons_a_1798719087686.jpg"
SHEET_UI_B = ART / "v162_ui_icons_b_1798719081950.jpg"
SHEET_BIOMES = ART / "v162_biomes_grid_1798719172650.jpg"
SHEET_FLORA = ART / "v162_flora_trees_1798719086252.jpg"
SHEET_PROPS = ART / "v162_world_props_1798719081938.jpg"
SHEET_COLISEUM = ART / "v162_coliseum_props_vfx_1798719079285.jpg"
SHEET_PASS2 = ART / "v162_pass2_eyesores_1798719609595.jpg"

UMBER = (36, 26, 19)  # #241A13


def find_latest(prefix: str) -> Path | None:
    hits = sorted(ART.glob(f"{prefix}*.jpg"))
    return hits[-1] if hits else None


def estimate_bg(arr: np.ndarray) -> np.ndarray:
    """Median RGB of the outer 3px border ring of a cell."""
    h, w = arr.shape[:2]
    b = max(1, min(4, h // 12, w // 12))
    border = np.concatenate([
        arr[:b, :, :3].reshape(-1, 3),
        arr[-b:, :, :3].reshape(-1, 3),
        arr[:, :b, :3].reshape(-1, 3),
        arr[:, -b:, :3].reshape(-1, 3),
    ], axis=0)
    return np.median(border, axis=0)


def extract_obsidian_alpha(
    img: Image.Image,
    dist_thresh: float = 24.0,
    soft_band: float = 14.0,
    min_component_px: int = 8,
    preserve_bright_glow: bool = False,
) -> Image.Image:
    """Flood-fill background removal from cell borders for flat dark-obsidian (#181410) sheets.

    Preserves interior dark pixels (like wrought iron, hollow logs, skull sockets) because
    only pixels connected to the outer border ring are marked as background.
    """
    rgba = img.convert("RGBA")
    arr = np.array(rgba, dtype=np.float32)
    h, w = arr.shape[:2]
    bg = estimate_bg(arr)

    diff = arr[:, :, :3] - bg[None, None, :]
    # Weighted Euclidean color distance emphasizing chroma difference too
    dist = np.sqrt(np.sum(diff * diff, axis=2))
    lum = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    bg_lum = float(0.299 * bg[0] + 0.587 * bg[1] + 0.114 * bg[2])

    # Candidate background pixels: close in color to border bg AND dark (never remove glowing warm gold!)
    is_bg_cand = (dist <= dist_thresh) & (lum <= bg_lum + 22.0)

    # Flood fill from all 4 borders
    visited = np.zeros((h, w), dtype=bool)
    q: collections.deque[tuple[int, int]] = collections.deque()

    for x in range(w):
        if is_bg_cand[0, x] and not visited[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if is_bg_cand[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if is_bg_cand[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if is_bg_cand[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and is_bg_cand[cy - 1, cx] and not visited[cy - 1, cx]:
            visited[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and is_bg_cand[cy + 1, cx] and not visited[cy + 1, cx]:
            visited[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and is_bg_cand[cy, cx - 1] and not visited[cy, cx - 1]:
            visited[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and is_bg_cand[cy, cx + 1] and not visited[cy, cx + 1]:
            visited[cy, cx + 1] = True
            q.append((cy, cx + 1))

    alpha = np.where(visited, 0.0, 255.0)

    # Anti-fringe feathering on the 1-2px ring directly adjacent to removed bg
    if preserve_bright_glow:
        # For VFX (arrow/slash): compute smooth alpha directly from excess brightness above bg
        # while keeping solid interior opaque.
        max_d = np.max(np.abs(diff), axis=2)
        glow_a = np.clip((dist - 10.0) / 55.0, 0.0, 1.0) * 255.0
        alpha = np.where(visited, 0.0, np.maximum(np.where(max_d > 38.0, 255.0, glow_a), np.where(dist > dist_thresh + soft_band, 255.0, glow_a)))
    else:
        # Dilate visited by 1px to find edge ring and un-premultiply dark obsidian bleed
        pad_v = np.pad(visited, 1, mode="constant", constant_values=True)
        adj_bg = (
            pad_v[:-2, 1:-1] | pad_v[2:, 1:-1] | pad_v[1:-1, :-2] | pad_v[1:-1, 2:]
        ) & (~visited)
        edge_soft = adj_bg & (dist < dist_thresh + soft_band)
        t = np.clip((dist - dist_thresh * 0.5) / max(1.0, soft_band + dist_thresh * 0.5), 0.0, 1.0)
        alpha = np.where(edge_soft, t * 255.0, alpha)

    # Strip tiny stray JPEG speckle components
    fg = alpha > 20.0
    if min_component_px > 1 and np.any(fg):
        comp_vis = np.zeros((h, w), dtype=bool)
        for sy in range(h):
            for sx in range(w):
                if fg[sy, sx] and not comp_vis[sy, sx]:
                    comp_vis[sy, sx] = True
                    pts = [(sy, sx)]
                    cq = collections.deque([(sy, sx)])
                    while cq:
                        cy, cx = cq.popleft()
                        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                            if 0 <= ny < h and 0 <= nx < w and fg[ny, nx] and not comp_vis[ny, nx]:
                                comp_vis[ny, nx] = True
                                pts.append((ny, nx))
                                cq.append((ny, nx))
                    if len(pts) < min_component_px:
                        for py, px in pts:
                            alpha[py, px] = 0.0

    # Color-stabilize partially transparent border pixels so no greyish JPEG halo remains
    out = np.array(rgba, dtype=np.uint8)
    if not preserve_bright_glow:
        semi = (alpha > 0) & (alpha < 210)
        out[semi, 0] = np.clip((out[semi, 0].astype(np.float32) * 0.55 + UMBER[0] * 0.45), 0, 255).astype(np.uint8)
        out[semi, 1] = np.clip((out[semi, 1].astype(np.float32) * 0.55 + UMBER[1] * 0.45), 0, 255).astype(np.uint8)
        out[semi, 2] = np.clip((out[semi, 2].astype(np.float32) * 0.55 + UMBER[2] * 0.45), 0, 255).astype(np.uint8)
    out[:, :, 3] = np.clip(alpha, 0, 255).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def trim_rgba(img: Image.Image, thresh: int = 24) -> Image.Image:
    a = np.array(img)[:, :, 3]
    ys, xs = np.where(a > thresh)
    if len(xs) == 0:
        return img
    return img.crop((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))


def crisp_fit_canvas(
    img: Image.Image,
    cw: int,
    ch: int,
    pad: int = 2,
    bottom_align: bool = False,
    sharpen: float = 0.35,
    alpha_snap: int | None = None,
    max_colors: int | None = None,
    pad_bottom: int = 1,
) -> Image.Image:
    """Trim, downsample cleanly with LANCZOS, lightly sharpen, and place on RGBA canvas."""
    trimmed = trim_rgba(img)
    tw, th = trimmed.size
    avail_w = max(1, cw - pad * 2)
    avail_h = max(1, ch - pad * 2)
    scale = min(avail_w / max(1, tw), avail_h / max(1, th))
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))
    resized = trimmed.resize((nw, nh), Image.Resampling.LANCZOS)

    if sharpen > 0:
        # Sharpen RGB only without creating alpha halos
        r, g, b, a = resized.split()
        rgb = Image.merge("RGB", (r, g, b)).filter(ImageFilter.UnsharpMask(radius=0.8, percent=int(sharpen * 100), threshold=4))
        resized = Image.merge("RGBA", (*rgb.split(), a))

    if max_colors is not None:
        arr = np.array(resized)
        a_chan = arr[:, :, 3].copy()
        q = resized.convert("RGB").quantize(colors=max_colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
        qa = np.array(q)
        arr[:, :, :3] = qa
        arr[:, :, 3] = a_chan
        resized = Image.fromarray(arr, mode="RGBA")

    if alpha_snap is not None:
        arr = np.array(resized)
        arr[:, :, 3] = np.where(arr[:, :, 3] >= alpha_snap, 255, 0).astype(np.uint8)
        resized = Image.fromarray(arr, mode="RGBA")

    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    ox = (cw - nw) // 2
    oy = (ch - nh - pad_bottom) if bottom_align else (ch - nh) // 2
    oy = max(0, oy)
    canvas.alpha_composite(resized, (ox, oy))
    return canvas


def split_grid(sheet_path: Path, cols: int, rows: int, inset: int = 6) -> list[Image.Image]:
    im = Image.open(sheet_path).convert("RGB")
    w, h = im.size
    cw = w / cols
    ch = h / rows
    cells = []
    for r in range(rows):
        for c in range(cols):
            x0 = int(round(c * cw)) + inset
            y0 = int(round(r * ch)) + inset
            x1 = int(round((c + 1) * cw)) - inset
            y1 = int(round((r + 1) * ch)) - inset
            cells.append(im.crop((x0, y0, x1, y1)))
    return cells


def find_grid_centers_and_crop(sheet_path: Path, cols: int, rows: int, thresh: float = 24.0) -> list[Image.Image]:
    """Detect exact visual cell partitions using background projection valleys (robust against slight AI offset)."""
    im = Image.open(sheet_path).convert("RGB")
    arr = np.array(im, dtype=np.float32)
    h, w = arr.shape[:2]
    bg = estimate_bg(arr)
    dist = np.sqrt(np.sum((arr - bg[None, None, :]) ** 2, axis=2))
    fg_mask = (dist > thresh).astype(np.float32)

    # Smooth row/col energy
    col_e = fg_mask.sum(axis=0)
    row_e = fg_mask.sum(axis=1)

    def pick_splits(energy: np.ndarray, n: int) -> list[int]:
        length = len(energy)
        splits = [0]
        for k in range(1, n):
            ideal = int(round(length * k / n))
            win = max(12, length // (n * 4))
            lo = max(splits[-1] + 10, ideal - win)
            hi = min(length - 10, ideal + win)
            idx = lo + int(np.argmin(energy[lo:hi]))
            splits.append(idx)
        splits.append(length)
        return splits

    xs = pick_splits(col_e, cols)
    ys = pick_splits(row_e, rows)
    cells = []
    for r in range(rows):
        for c in range(cols):
            cells.append(im.crop((xs[c], ys[r], xs[c + 1], ys[r + 1])))
    return cells


def make_seamless_tile(swatch: Image.Image, out_size: int = 32, crop_margin_frac: float = 0.08, suppress_dark_outliers: bool = False) -> Image.Image:
    """Crop away grid borders, make seamless with wrap+diamond blend, and downsample cleanly to out_size."""
    w, h = swatch.size
    mx = int(w * crop_margin_frac)
    my = int(h * crop_margin_frac)
    inner = swatch.crop((mx, my, w - mx, h - my)).convert("RGB")
    sq = min(inner.size)
    inner = inner.crop(((inner.width - sq) // 2, (inner.height - sq) // 2, (inner.width + sq) // 2, (inner.height + sq) // 2))

    # Resize to 64x64 intermediate for clean diamond wrap blending, then 32x32
    work_sz = 64
    base = np.array(inner.resize((work_sz, work_sz), Image.Resampling.LANCZOS), dtype=np.float32)

    if suppress_dark_outliers:
        # Gently pull any single dark bush/shadow outlier toward median turf color so it won't visibly tile!
        med = np.median(base.reshape(-1, 3), axis=0)
        lum = 0.299 * base[:, :, 0] + 0.587 * base[:, :, 1] + 0.114 * base[:, :, 2]
        med_lum = float(0.299 * med[0] + 0.587 * med[1] + 0.114 * med[2])
        too_dark = lum < med_lum * 0.62
        if np.any(too_dark):
            base[too_dark] = base[too_dark] * 0.25 + med[None, :] * 0.75

    rolled = np.roll(np.roll(base, work_sz // 2, axis=0), work_sz // 2, axis=1)
    yy, xx = np.mgrid[0:work_sz, 0:work_sz]
    dy = np.abs(yy - work_sz * 0.5) / (work_sz * 0.5)
    dx = np.abs(xx - work_sz * 0.5) / (work_sz * 0.5)
    edge = np.maximum(dx, dy)
    # Center keeps base, borders smoothly blend into rolled wrap-safe interior
    w_roll = np.clip((edge - 0.45) / 0.50, 0.0, 1.0)
    w_roll = w_roll * w_roll * (3.0 - 2.0 * w_roll)
    blended = base * (1.0 - w_roll[:, :, None]) + rolled * w_roll[:, :, None]

    tile_im = Image.fromarray(np.clip(blended, 0, 255).astype(np.uint8), mode="RGB")
    tile_32 = tile_im.resize((out_size, out_size), Image.Resampling.LANCZOS)
    return tile_32.convert("RGBA")


def contact_sheet(entries: list[tuple[str, Image.Image]], cell_w: int, cell_h: int, cols: int, out_path: Path, bg=(38, 34, 28, 255)) -> None:
    rows = max(1, (len(entries) + cols - 1) // cols)
    cv = Image.new("RGBA", (cols * cell_w, rows * cell_h), bg)
    draw = ImageDraw.Draw(cv)
    for i, (label, im) in enumerate(entries):
        r, c = divmod(i, cols)
        x0, y0 = c * cell_w, r * cell_h
        # Checker behind transparent regions so alpha bugs pop out immediately!
        for yy in range(0, cell_h - 16, 8):
            for xx in range(0, cell_w, 8):
                cc = (52, 46, 38, 255) if ((xx // 8 + yy // 8) & 1) == 0 else (36, 31, 26, 255)
                draw.rectangle([x0 + xx, y0 + yy, x0 + xx + 7, y0 + yy + 7], fill=cc)
        draw.rectangle([x0, y0, x0 + cell_w - 1, y0 + cell_h - 1], outline=(105, 86, 56, 255))
        mw, mh = cell_w - 6, cell_h - 20
        s = min(mw / max(1, im.width), mh / max(1, im.height))
        if s >= 1.0:
            s = float(max(1, int(s)))
        rw = max(1, int(round(im.width * s)))
        rh = max(1, int(round(im.height * s)))
        sim = im.convert("RGBA").resize((rw, rh), Image.Resampling.NEAREST)
        cv.alpha_composite(sim, (x0 + (cell_w - rw) // 2, y0 + 2 + (mh - rh) // 2))
        draw.text((x0 + 3, y0 + cell_h - 14), label[:18], fill=(238, 224, 196, 255))
    cv.save(out_path)


def save_png(im: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, format="PNG", optimize=True)


def write_lossless_import_if_missing(png_path: Path, res_path: str) -> None:
    imp_path = Path(str(png_path) + ".import")
    if imp_path.exists():
        return
    txt = f"""[remap]

importer="texture"
type="CompressedTexture2D"
path="res://.godot/imported/{png_path.name}-v162.ctex"
metadata={{
"vram_texture": false
}}

[deps]

source_file="{res_path}"
dest_files=["res://.godot/imported/{png_path.name}-v162.ctex"]

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remapping=false
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""
    # Actually better to let Godot generate the real .import md5 hash, OR we leave .import creation to `godot --headless --import`.
    # We'll invoke Godot --import to create authentic hashed .import files and verify compress/mode=0!
    pass


def pack_ui_icons() -> None:
    sheet_c = find_latest("v162_ui_icons_c")
    out_dir = ASSETS / "ui" / "v14"
    names_a = [
        "ic_crown", "ic_empire", "ic_city", "ic_pop", "ic_war",
        "ic_trophy", "ic_realms", "ic_menu", "ic_update", "ic_action",
        "ic_camera", "ic_target", "ic_powers", "ic_bless", "ic_flame",
        "ic_beast", "ic_chaos", "ic_eye", "ic_border", "ic_save",
    ]
    names_b = [
        "ic_load", "ic_close", "ic_play", "ic_pause", "ic_audio_on",
        "ic_audio_off", "ic_sunmoon", "ic_gauge", "ic_bio", "ic_gold",
        "ic_food", "ic_wood", "ic_stone", "ic_heart", "ic_skull",
        "ic_season_spring", "ic_season_summer", "ic_season_autumn", "ic_season_winter", "ic_dagger",
    ]
    preview: list[tuple[str, Image.Image]] = []

    for sheet_path, names in ((SHEET_UI_A, names_a), (SHEET_UI_B, names_b)):
        cells = find_grid_centers_and_crop(sheet_path, 5, 4, thresh=22.0)
        for name, cell in zip(names, cells):
            ext = extract_obsidian_alpha(cell, dist_thresh=24.0, soft_band=14.0, min_component_px=12)
            # Lift dark shadows very subtly so icons pop cleanly on dark obsidian buttons
            icon = crisp_fit_canvas(ext, 48, 48, pad=3, bottom_align=False, sharpen=0.45, alpha_snap=None)
            save_png(icon, out_dir / f"{name}.png")
            preview.append((name, icon))
            if name == "ic_season_summer":
                save_png(icon, out_dir / "ic_weather_clear.png")
                preview.append(("ic_weather_clear", icon))
            elif name == "ic_season_winter":
                save_png(icon, out_dir / "ic_weather_snow.png")
                preview.append(("ic_weather_snow", icon))

    if sheet_c is not None and sheet_c.exists():
        names_c = ["ic_weather_rain", "ic_feast", "ic_recruit", "ic_peace"]
        cells_c = find_grid_centers_and_crop(sheet_c, 4, 1, thresh=22.0)
        for name, cell in zip(names_c, cells_c):
            ext = extract_obsidian_alpha(cell, dist_thresh=24.0, soft_band=14.0, min_component_px=10)
            icon = crisp_fit_canvas(ext, 48, 48, pad=3, bottom_align=False, sharpen=0.45, alpha_snap=None)
            save_png(icon, out_dir / f"{name}.png")
            preview.append((name, icon))
            if name == "ic_weather_rain":
                save_png(icon, out_dir / "ic_sky.png")
                preview.append(("ic_sky", icon))
    else:
        print("WARNING: v162_ui_icons_c not found yet!")

    contact_sheet(preview, 84, 84, 8, CHECK_DIR / "check_ui_icons.png")
    print(f"Packed {len(preview)} UI icons.")


def pack_biomes() -> None:
    out_dir = ASSETS / "tiles" / "biomes"
    im = Image.open(SHEET_BIOMES).convert("RGB")
    w, h = im.size
    # Exact 3x3 split with inner margin removing black gutter lines
    names = [
        ("desert", False),
        ("sand_terra", False),
        ("v9_badlands", False),
        ("v9_savanna", True),
        ("v9_tundra", False),
        ("v9_oasis_grass", False),
        ("v9_blossom", False),
        ("v9_volcanic_ash", False),
        ("v162_snow_rock", False),
    ]
    cw, ch = w / 3.0, h / 3.0
    preview: list[tuple[str, Image.Image]] = []
    for idx, (name, sup_dark) in enumerate(names):
        r, c = divmod(idx, 3)
        cell = im.crop((int(c * cw), int(r * ch), int((c + 1) * cw), int((r + 1) * ch)))
        tile = make_seamless_tile(cell, out_size=32, crop_margin_frac=0.06, suppress_dark_outliers=sup_dark)
        save_png(tile, out_dir / f"{name}.png")
        # Build 3x3 tiled preview so seams are unmistakable if any exist!
        tiled = Image.new("RGBA", (96, 96))
        for ty in range(3):
            for tx in range(3):
                tiled.paste(tile, (tx * 32, ty * 32))
        preview.append((name, tiled))
    contact_sheet(preview, 112, 116, 3, CHECK_DIR / "check_biomes_tiled.png")
    print(f"Packed {len(preview)} seamless biome swatches (32x32).")


def pack_flora_and_trees() -> None:
    cells = find_grid_centers_and_crop(SHEET_FLORA, 4, 3, thresh=22.0)
    # (cell_idx, [(target_rel_path, w, h, pad, bottom_align, alpha_snap)])
    mapping = [
        (0, [("trees/a2_tree3.png", 44, 52, 1, True), ("trees/ow_tree_oak.png", 64, 72, 2, True)]),
        (1, [("trees/a2_tree1.png", 28, 52, 1, True)]),
        (2, [("trees/a2_tree2.png", 32, 46, 1, True)]),
        (3, [("trees/a2_tree_autumn.png", 44, 52, 1, True)]),
        (4, [("trees/a2_tree_blight.png", 42, 52, 1, True)]),
        (5, [("trees/v9_frost_pine1.png", 52, 64, 2, True), ("trees/snow_pine1.png", 52, 64, 2, True)]),
        (6, [("trees/v9_frost_pine2.png", 54, 56, 2, True), ("trees/snow_tree1.png", 54, 56, 2, True)]),
        (7, [("trees/v9_acacia.png", 56, 52, 2, True)]),
        (8, [("trees/v9_saguaro.png", 36, 44, 2, True), ("props/ow_cactus.png", 28, 34, 1, True)]),
        (9, [("trees/ow_tree_birch.png", 52, 64, 2, True)]),
        (10, [("trees/v9_volcano_vent.png", 56, 48, 2, True)]),
        (11, [("ocean/shipwreck.png", 96, 56, 2, False)]),
    ]
    preview: list[tuple[str, Image.Image]] = []
    for ci, targets in mapping:
        ext = extract_obsidian_alpha(cells[ci], dist_thresh=24.0, soft_band=14.0, min_component_px=12)
        for rel, tw, th, pad, ba in targets:
            spr = crisp_fit_canvas(ext, tw, th, pad=pad, bottom_align=ba, sharpen=0.45, alpha_snap=96)
            save_png(spr, ASSETS / rel)
            preview.append((Path(rel).stem, spr))
    contact_sheet(preview, 108, 104, 5, CHECK_DIR / "check_flora_trees.png")
    print(f"Packed {len(preview)} flora/tree/shipwreck sprites.")


def pack_world_props() -> None:
    cells = find_grid_centers_and_crop(SHEET_PROPS, 5, 4, thresh=22.0)
    mapping = [
        (0, [("props/v13_mossy_boulder.png", 28, 26, 1, True), ("props/ow_stone_small.png", 30, 26, 1, True)]),
        (1, [("props/v13_fallen_log.png", 36, 22, 1, True)]),
        (2, [("props/v13_driftwood.png", 34, 20, 1, True)]),
        (3, [("props/v13_reeds.png", 28, 30, 1, True)]),
        (4, [("props/v13_lily_pad.png", 28, 22, 1, False)]),
        (5, [("props/v13_berry_bush.png", 28, 26, 1, True), ("props/a2_bush1.png", 30, 26, 1, True), ("props/a2_bush2.png", 30, 26, 1, True)]),
        (6, [("props/v13_fern.png", 26, 22, 1, True)]),
        (7, [("props/v13_tall_grass.png", 26, 24, 1, True)]),
        (8, [("props/v13_dry_shrub.png", 26, 24, 1, True)]),
        (9, [("props/v13_tumbleweed.png", 24, 24, 1, True)]),
        (10, [("props/v13_cactus_sm.png", 24, 26, 1, True)]),
        (11, [("props/v13_snow_clump.png", 30, 20, 1, True)]),
        (12, [("props/v13_frozen_shrub.png", 26, 28, 1, True)]),
        (13, [("props/v13_pebbles.png", 28, 20, 1, False)]),
        (14, [("props/v13_glow_shrooms.png", 26, 26, 1, True)]),
        (15, [("props/v13_ash_cinder.png", 28, 22, 1, True)]),
        (16, [("props/v13_wild_wheat.png", 26, 28, 1, True)]),
        (17, [("props/v13_flower_red.png", 26, 22, 1, True), ("props/v13_flower_pink.png", 26, 22, 1, True)]),
        (18, [("props/v13_flower_yellow.png", 26, 22, 1, True), ("props/v13_flower_blue.png", 26, 22, 1, True), ("props/v13_flower_white.png", 26, 22, 1, True)]),
        (19, [("props/v13_shells.png", 28, 22, 1, False), ("props/v13_starfish.png", 24, 22, 1, False)]),
    ]
    preview: list[tuple[str, Image.Image]] = []
    for ci, targets in mapping:
        ext = extract_obsidian_alpha(cells[ci], dist_thresh=24.0, soft_band=14.0, min_component_px=8)
        for rel, tw, th, pad, ba in targets:
            if ci == 19:
                # Split shell (left half) and starfish (right half) and strip warm beige sand puddle underneath!
                ew, eh = ext.size
                sub = ext.crop((0, 0, int(ew * 0.56), eh)) if rel.endswith("shells.png") else ext.crop((int(ew * 0.44), 0, ew, eh))
                sa = np.array(sub, dtype=np.float32)
                # Beige sand pixels have warm R>G>B mid-high luminance near bottom half
                r_s, g_s, b_s, a_s = sa[:, :, 0], sa[:, :, 1], sa[:, :, 2], sa[:, :, 3]
                is_sand = (a_s > 20) & (r_s > 135) & (g_s > 105) & (b_s > 60) & (b_s < 145) & (r_s - b_s > 45) & (r_s - b_s < 115) & (g_s - b_s > 25)
                if rel.endswith("starfish.png"):
                    # Keep terracotta-red starfish (high R-G), drop pale beige sand!
                    is_star = (r_s - g_s > 28)
                    sa[(~is_star) & is_sand, 3] = 0.0
                else:
                    # Drop darker tan puddle shadow pixels around shell base, keep cream/pearlescent shell
                    yy_sh = np.arange(sa.shape[0])[:, None]
                    is_puddle = is_sand & (yy_sh > int(sa.shape[0] * 0.42)) & (r_s < 210)
                    sa[is_puddle, 3] = 0.0
                ext_use = Image.fromarray(sa.astype(np.uint8), mode="RGBA")
                spr = crisp_fit_canvas(ext_use, tw, th, pad=pad, bottom_align=ba, sharpen=0.45, alpha_snap=92)
            else:
                spr = crisp_fit_canvas(ext, tw, th, pad=pad, bottom_align=ba, sharpen=0.45, alpha_snap=92)
            # Subtle tint/flip shifts for flower variants so meadows never look cloned
            if rel.endswith("flower_pink.png"):
                arr = np.array(spr, dtype=np.float32)
                m = (arr[:, :, 3] > 0) & (arr[:, :, 0] > arr[:, :, 1] + 25)
                arr[m, 0] = np.clip(arr[m, 0] * 1.04, 0, 255)
                arr[m, 2] = np.clip(arr[m, 2] * 1.38 + 20, 0, 255)
                spr = Image.fromarray(arr.astype(np.uint8), mode="RGBA").transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            elif rel.endswith("flower_blue.png"):
                arr = np.array(spr, dtype=np.float32)
                m = (arr[:, :, 3] > 0) & (arr[:, :, 0] > 150) & (arr[:, :, 1] > 135)
                arr[m, 0] = np.clip(arr[m, 0] * 0.62, 0, 255)
                arr[m, 1] = np.clip(arr[m, 1] * 0.78, 0, 255)
                arr[m, 2] = np.clip(arr[m, 2] * 1.18 + 25, 0, 255)
                spr = Image.fromarray(arr.astype(np.uint8), mode="RGBA").transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            elif rel.endswith("flower_yellow.png"):
                arr = np.array(spr, dtype=np.float32)
                m = (arr[:, :, 3] > 0) & (arr[:, :, 0] > 150) & (arr[:, :, 1] > 140)
                arr[m, 0] = np.clip(arr[m, 0] * 1.12, 0, 255)
                arr[m, 1] = np.clip(arr[m, 1] * 0.96, 0, 255)
                arr[m, 2] = np.clip(arr[m, 2] * 0.45, 0, 255)
                spr = Image.fromarray(arr.astype(np.uint8), mode="RGBA")
            elif rel.endswith("a2_bush1.png"):
                arr = np.array(spr, dtype=np.float32)
                m = (arr[:, :, 3] > 0) & (arr[:, :, 0] > arr[:, :, 1] + 28)
                arr[m, 0] = arr[m, 1] * 0.90
                arr[m, 1] = np.clip(arr[m, 1] * 1.15, 0, 255)
                arr[m, 2] = arr[m, 2] * 0.85
                spr = Image.fromarray(arr.astype(np.uint8), mode="RGBA")
            save_png(spr, ASSETS / rel)
            preview.append((Path(rel).stem, spr))
    contact_sheet(preview, 84, 80, 6, CHECK_DIR / "check_world_props.png")
    print(f"Packed {len(preview)} world prop sprites.")


def pack_coliseum_props_vfx() -> None:
    im = Image.open(SHEET_COLISEUM).convert("RGB")
    w, h = im.size
    hw, hh = w // 2, h // 2
    q_brazier = im.crop((0, 0, hw, hh))
    q_banner = im.crop((hw, 0, w, hh))
    q_arrow = im.crop((0, hh, hw, h))
    q_slash = im.crop((hw, hh, w, h))

    # 1. Extract ornate brazier & banner -> rebuild assets/arena_kitbash/v161_arena_banners.png (192x96)
    brazier_ext = extract_obsidian_alpha(q_brazier, dist_thresh=24.0, soft_band=14.0, min_component_px=15)
    brazier_spr = crisp_fit_canvas(brazier_ext, 32, 48, pad=1, bottom_align=True, pad_bottom=0, sharpen=0.45, alpha_snap=96)

    banner_ext = extract_obsidian_alpha(q_banner, dist_thresh=24.0, soft_band=14.0, min_component_px=15)
    banner_spr = crisp_fit_canvas(banner_ext, 32, 48, pad=1, bottom_align=False, sharpen=0.45, alpha_snap=96)

    # Split banner into (a) structural gold trim/iron rod/shadows base + (b) tintable neutral grey cloth mask!
    b_arr = np.array(banner_spr, dtype=np.float32)
    rgb = b_arr[:, :, :3]
    alpha = b_arr[:, :, 3]
    r_c, g_c, b_c = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    lum = 0.299 * r_c + 0.587 * g_c + 0.114 * b_c
    # Interior cloth pixels: low saturation, mid-to-bright luminance, below crossbar (y >= 8), inside trim
    yy, xx = np.mgrid[0:48, 0:32]
    is_cloth = (alpha > 128) & (sat < 26.0) & (lum > 72.0) & (yy >= 9) & (yy <= 42) & (xx >= 7) & (xx <= 24)
    # Keep dark base underneath cloth pixels so border stays sharp
    base_arr = b_arr.copy()
    mask_arr = np.zeros_like(b_arr)
    # Grayscale luminance normalized slightly bright so multiply modulation in Godot yields rich empire hues!
    norm_l = np.clip((lum - 45.0) * 1.18 + 60.0, 70.0, 245.0)
    mask_arr[is_cloth, 0] = norm_l[is_cloth]
    mask_arr[is_cloth, 1] = norm_l[is_cloth]
    mask_arr[is_cloth, 2] = norm_l[is_cloth]
    mask_arr[is_cloth, 3] = 255.0
    base_arr[is_cloth, 0] = np.clip(lum[is_cloth] * 0.24, 0, 255)
    base_arr[is_cloth, 1] = np.clip(lum[is_cloth] * 0.22, 0, 255)
    base_arr[is_cloth, 2] = np.clip(lum[is_cloth] * 0.20, 0, 255)

    def sway_frame(arr: np.ndarray, phase: float, is_mask: bool) -> Image.Image:
        out = np.zeros_like(arr)
        for y in range(48):
            if y <= 8:
                dx = 0
            else:
                amp = ((y - 8) / 40.0) * 0.95
                dx = int(round(math.sin(phase + y * 0.16) * amp))
            for x in range(32):
                sx = x - dx
                if 0 <= sx < 32:
                    px = arr[y, sx].copy()
                    if is_mask and px[3] > 0:
                        # Subtle cloth wave highlight shimmer
                        sh = 1.0 + 0.08 * math.sin(phase * 1.0 + y * 0.22)
                        px[:3] = np.clip(px[:3] * sh, 0, 255)
                    out[y, x] = px
        return Image.fromarray(out.astype(np.uint8), mode="RGBA")

    atlas_ban = Image.new("RGBA", (192, 96), (0, 0, 0, 0))
    for fi in range(4):
        ph = fi * (math.pi * 0.5)
        atlas_ban.alpha_composite(sway_frame(base_arr, ph, False), (fi * 32, 0))
        atlas_ban.alpha_composite(sway_frame(mask_arr, ph, True), (fi * 32, 48))
    atlas_ban.alpha_composite(brazier_spr, (128, 0))
    save_png(atlas_ban, ASSETS / "arena_kitbash" / "v161_arena_banners.png")

    # 2. Patch arrow_trail in v1531_arena_vfx.png (exact rect from JSON: x=2, y=102, 6 frames of 29x13!)
    arrow_ext = extract_obsidian_alpha(q_arrow, dist_thresh=18.0, soft_band=10.0, min_component_px=4, preserve_bright_glow=True)
    arrow_base = crisp_fit_canvas(arrow_ext, 29, 13, pad=0, bottom_align=False, sharpen=0.5)
    vfx_1531_path = ASSETS / "arena_kitbash" / "v1531_arena_vfx.png"
    vfx_1531 = Image.open(vfx_1531_path).convert("RGBA")
    vfx_1531.paste(Image.new("RGBA", (174, 13), (0, 0, 0, 0)), (2, 102))
    for fi in range(6):
        af = np.array(arrow_base, dtype=np.float32)
        # Subtle shimmering golden trail flicker per frame
        shift = (fi % 2)
        flick = 0.88 + 0.14 * math.sin(fi * 1.4)
        af[:, :14, :3] = np.clip(af[:, :14, :3] * flick, 0, 255)
        af[:, :, 3] = np.clip(af[:, :, 3], 0, 255)
        if shift == 1:
            af[:, :-1, :] = af[:, 1:, :]
        vfx_1531.alpha_composite(Image.fromarray(af.astype(np.uint8), mode="RGBA"), (2 + fi * 29, 102))
    save_png(vfx_1531, vfx_1531_path)

    # 3. Patch slash_arc in v157_vfx_atlas.png (exact rect from JSON: x=538, y=106, 5 frames of 48x48!)
    slash_ext = extract_obsidian_alpha(q_slash, dist_thresh=18.0, soft_band=10.0, min_component_px=6, preserve_bright_glow=True)
    slash_base = crisp_fit_canvas(slash_ext, 48, 48, pad=1, bottom_align=False, sharpen=0.4)
    vfx_157_path = ASSETS / "arena_kitbash" / "v157_vfx_atlas.png"
    vfx_157 = Image.open(vfx_157_path).convert("RGBA")
    vfx_157.paste(Image.new("RGBA", (240, 48), (0, 0, 0, 0)), (538, 106))
    s_arr = np.array(slash_base, dtype=np.float32)
    yy_s, xx_s = np.mgrid[0:48, 0:48]
    for fi in range(5):
        fr = s_arr.copy()
        if fi == 0:
            # Build-in top arc sweep
            fade = np.clip((30.0 - yy_s) / 14.0, 0.0, 1.0)
            fr[:, :, 3] *= fade * 0.85
        elif fi == 1:
            # Full crisp radiant peak
            fr[:, :, :3] = np.clip(fr[:, :, :3] * 1.15, 0, 255)
        elif fi == 2:
            # Peak warm golden-white flash
            fr[:, :, :3] = np.clip(fr[:, :, :3] * 1.05, 0, 255)
            fr[:, :, 3] *= 0.92
        elif fi == 3:
            # Trailing sparks fade
            fade = np.clip((yy_s - 8.0) / 22.0, 0.15, 1.0)
            fr[:, :, 3] *= fade * 0.65
        else:
            fr[:, :, 3] *= 0.30
        vfx_157.alpha_composite(Image.fromarray(np.clip(fr, 0, 255).astype(np.uint8), mode="RGBA"), (538 + fi * 48, 106))
    save_png(vfx_157, vfx_157_path)

    # 4. Harmonize crowd atlas (soften pure #000000 outlines to warm #241A13 umber + calm saturation)
    crowd_path = ASSETS / "arena_kitbash" / "v1531_crowd_atlas.png"
    crowd = Image.open(crowd_path).convert("RGBA")
    ca = np.array(crowd, dtype=np.float32)
    fg = ca[:, :, 3] > 20
    lum_c = 0.299 * ca[:, :, 0] + 0.587 * ca[:, :, 1] + 0.114 * ca[:, :, 2]
    is_black = fg & (lum_c < 26.0)
    ca[is_black, 0] = 44.0
    ca[is_black, 1] = 32.0
    ca[is_black, 2] = 24.0
    # Warm gentle sandstone harmonization (slightly desaturate + warm shift)
    mid = fg & (~is_black)
    gray = lum_c[mid, None]
    ca[mid, :3] = ca[mid, :3] * 0.78 + gray * 0.22
    ca[mid, 0] = np.clip(ca[mid, 0] * 1.03, 0, 255)
    ca[mid, 2] = np.clip(ca[mid, 2] * 0.90, 0, 255)
    crowd_out = Image.fromarray(np.clip(ca, 0, 255).astype(np.uint8), mode="RGBA")
    save_png(crowd_out, crowd_path)

    # Quick visual preview sheet for Coliseum pieces
    preview = [
        ("banners_brazier", atlas_ban),
        ("arrow_trail_6f", vfx_1531.crop((2, 102, 176, 115))),
        ("slash_arc_5f", vfx_157.crop((538, 106, 778, 154))),
        ("crowd_harm", crowd_out.crop((0, 0, 252, 60))),
    ]
    contact_sheet(preview, 260, 120, 2, CHECK_DIR / "check_coliseum_props.png")
    print("Packed Coliseum banners, brazier, arrow_trail, slash_arc, and harmonized crowd.")


def pack_pass2_eyesores() -> None:
    cells = find_grid_centers_and_crop(SHEET_PASS2, 4, 2, thresh=22.0)
    # (cell_idx, [(rel, w, h, pad, bottom_align, flip_x, tint_warm_ochre)])
    mapping = [
        (0, [("trees/v9_canyon_spire.png", 36, 52, 1, True, False, False)]),
        (1, [
            ("trees/palm_tree1.png", 76, 80, 2, True, False, False),
            ("trees/palm_tree2.png", 58, 62, 2, True, False, False),
            ("trees/palm_tree3.png", 76, 80, 2, True, True, False),
            ("trees/palm_tree4.png", 58, 62, 2, True, True, False),
            ("trees/v9_oasis_palm.png", 48, 54, 1, True, False, False),
        ]),
        (2, [("ocean/boat.png", 64, 34, 2, False, False, False)]),
        (3, [("props/ow_log.png", 56, 28, 1, True, False, False)]),
        (4, [
            ("rocks/rock1_big.png", 56, 52, 2, True, False, False),
            ("rocks/rock1_med.png", 44, 42, 2, True, False, False),
            ("rocks/rock1_sm.png", 28, 26, 1, True, False, False),
            ("rocks/rock2_big.png", 56, 52, 2, True, True, False),
            ("rocks/rock2_med.png", 44, 42, 2, True, True, False),
            ("rocks/rock2_sm.png", 28, 26, 1, True, True, False),
            ("rocks/rock6_big.png", 56, 52, 2, True, False, True),
            ("rocks/rock6_med.png", 44, 42, 2, True, False, True),
        ]),
        (5, [
            ("rocks/rock3_big.png", 56, 52, 2, True, False, False),
            ("rocks/rock3_med.png", 44, 42, 2, True, False, False),
            ("rocks/rock5_big.png", 56, 52, 2, True, True, False),
            ("rocks/rock5_med.png", 44, 42, 2, True, True, False),
        ]),
        (6, [
            ("ruins/sand_1.png", 84, 80, 2, True, False, False),
            ("ruins/sand_2.png", 68, 64, 2, True, True, False),
            ("ruins/sand_3.png", 52, 50, 2, True, False, False),
        ]),
        (7, [
            ("buildings/market.png", 80, 80, 2, True, False, False),
            ("buildings/v9_hum_market.png", 80, 80, 2, True, False, False),
        ]),
    ]
    preview: list[tuple[str, Image.Image]] = []
    for ci, targets in mapping:
        ext = extract_obsidian_alpha(cells[ci], dist_thresh=24.0, soft_band=14.0, min_component_px=12)
        for rel, tw, th, pad, ba, flip_x, ochre in targets:
            spr = crisp_fit_canvas(ext, tw, th, pad=pad, bottom_align=ba, sharpen=0.45, alpha_snap=96)
            if flip_x:
                spr = spr.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if ochre:
                arr = np.array(spr, dtype=np.float32)
                fg = arr[:, :, 3] > 0
                arr[fg, 0] = np.clip(arr[fg, 0] * 1.06, 0, 255)
                arr[fg, 1] = np.clip(arr[fg, 1] * 0.94, 0, 255)
                arr[fg, 2] = np.clip(arr[fg, 2] * 0.78, 0, 255)
                spr = Image.fromarray(arr.astype(np.uint8), mode="RGBA")
            save_png(spr, ASSETS / rel)
            preview.append((Path(rel).stem, spr))
    contact_sheet(preview, 108, 104, 5, CHECK_DIR / "check_pass2_eyesores.png")
    print(f"Packed {len(preview)} Pass 2 eyesore replacement sprites.")


def main() -> None:
    which = set(sys.argv[1:]) or {"ui", "biomes", "flora", "props", "coliseum", "pass2"}
    if "ui" in which:
        pack_ui_icons()
    if "biomes" in which:
        pack_biomes()
    if "flora" in which:
        pack_flora_and_trees()
    if "props" in which:
        pack_world_props()
    if "coliseum" in which:
        pack_coliseum_props_vfx()
    if "pass2" in which:
        pack_pass2_eyesores()
    print("ALL REQUESTED PACKS COMPLETE ->", CHECK_DIR)


if __name__ == "__main__":
    main()
