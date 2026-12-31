#!/usr/bin/env python3
"""Offline Chroma-Key & Lossless Atlas Packer for Living Realms v17.0.0.

Reads C:\\Users\\Neian\\Downloads\\Living_Realms_Asset_Pack STRICTLY READ-ONLY and emits:
  - assets/arena_kitbash/v170_coliseum_stage.png (1024x576 full-bleed 16:9 stage)
  - assets/arena_kitbash/v170_coliseum_props.png + .json (crests, braziers, portcullis, torches,
    rack/barrels, demon portal, feathered sand decals, and 3x4 dyeable banner base+mask frames)
  - assets/arena_kitbash/v170_coliseum_crowd.png + .json (8 archetypes x 4 frames base+mask)
  - assets/ui/v164_royal_ui.png + .json (all 45 existing slice keys + 11 new 2B keys)
  - assets/ui/v170_icons_48.png + .json (48 unified 48x48 icons)
  - assets/buildings/v170_civ_buildings_0.png (+ _1.png) + v170_civ_buildings.json (84 structures)
  - assets/world/v170_world_props.png + .json (3 ships hull+sail, dock, shipwreck, 8 H/V bridges,
    2 wonders, 2 volcanoes, 8 biome trees, 4 natural/farm props)
  - assets/tiles/biomes/*.png (10 seamless edge-wrapped 32x32 biome ground swatches)
  - assets/branding/splash_*.png (1280x720) & icon_192.png / icon_adaptive_*.png + root icon.png
"""
from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw

SRC_ROOT = Path(r"C:\Users\Neian\Downloads\Living_Realms_Asset_Pack")
REPO_ROOT = Path(__file__).resolve().parent.parent
ASSETS = REPO_ROOT / "assets"

# ---------------------------------------------------------------------------
# Core Chroma-Key, De-Fringe, White-Cloth Mask Separation & Atlas Packing
# ---------------------------------------------------------------------------

def chroma_key_magenta(img: Image.Image, soft_edge: bool = False) -> Image.Image:
    """Clean #FF00FF chroma-key with 1-2px magenta spill suppression (zero pink halos)."""
    rgb = np.array(img.convert("RGB"), dtype=np.float32)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]

    # Distance from pure magenta (255, 0, 255)
    dist_mag = np.sqrt((255.0 - r) ** 2 + g ** 2 + (255.0 - b) ** 2)
    mag_excess = np.minimum(r, b) - g

    # Solid background mask (handles JPEG/quantized magenta noise ~251..255, 0..6, 251..255)
    is_bg = (
        ((r > 180.0) & (b > 180.0) & (g < 120.0) & ((r - g) > 72.0) & ((b - g) > 72.0))
        | (dist_mag < 96.0)
        | ((mag_excess > 115.0) & (r > 140.0) & (b > 140.0))
    )

    alpha = np.where(is_bg, 0.0, 255.0).astype(np.float32)

    if soft_edge:
        # Smooth alpha for semi-transparent edges (e.g., adaptive emblem, portal glows)
        trans_band = (~is_bg) & (mag_excess > 45.0) & (r > 120.0) & (b > 120.0)
        alpha = np.where(trans_band, np.clip(255.0 - (mag_excess - 45.0) * 3.2, 0.0, 255.0), alpha)

    # 2px morphological adjacency ring to background
    bg_bool = alpha < 32.0
    ring1 = np.zeros_like(bg_bool)
    ring1[1:, :] |= bg_bool[:-1, :]
    ring1[:-1, :] |= bg_bool[1:, :]
    ring1[:, 1:] |= bg_bool[:, :-1]
    ring1[:, :-1] |= bg_bool[:, 1:]
    ring2 = ring1.copy()
    ring2[1:, :] |= ring1[:-1, :]
    ring2[:-1, :] |= ring1[1:, :]
    ring2[:, 1:] |= ring1[:, :-1]
    ring2[:, :-1] |= ring1[:, 1:]
    edge_zone = (~bg_bool) & ring2

    # Suppress magenta spill cleanly ONLY in the 2px border edge_zone (never mutate interior warm gold/fire!)
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    spill = (mag_excess > 18.0) & edge_zone
    fix_dark = spill & (lum < 95.0)
    fix_mid = spill & (~fix_dark)

    out_r = r.copy()
    out_g = g.copy()
    out_b = b.copy()

    # Pull dark fringe cleanly toward dark warm outline #1A1410 (26, 20, 16)
    out_r[fix_dark] = np.minimum(out_r[fix_dark], 26.0 + np.maximum(0.0, lum[fix_dark] - 20.0) * 0.45)
    out_g[fix_dark] = np.minimum(out_g[fix_dark], 20.0 + np.maximum(0.0, lum[fix_dark] - 20.0) * 0.40)
    out_b[fix_dark] = np.minimum(out_b[fix_dark], 16.0 + np.maximum(0.0, lum[fix_dark] - 20.0) * 0.36)

    # Neutralize mid/bright fringe magenta excess safely without ever creating green spikes!
    # On warm pixels (R >= G), suppress only excessive blue; on true magenta/cool fringe, cap R/B toward max(G, 0.9*lum).
    warm_m = fix_mid & (r > g + 16.0) & (r > b)
    cool_m = fix_mid & (~warm_m)
    out_b[warm_m] = np.minimum(out_b[warm_m], out_g[warm_m])
    cap_c = np.maximum(out_g[cool_m], lum[cool_m] * 0.92)
    out_r[cool_m] = np.minimum(out_r[cool_m], cap_c)
    out_b[cool_m] = np.minimum(out_b[cool_m], cap_c)

    # Crisp alpha cleanup for stray single faint magenta pixels
    if not soft_edge:
        alpha = np.where(alpha < 110.0, 0.0, 255.0)
        # Drop any leftover 1px ultra-magenta rim
        kill_rim = edge_zone & (mag_excess > 95.0) & (lum > 100.0)
        alpha[kill_rim] = 0.0

    # Zero RGB on fully transparent pixels to avoid edge bleed during resize
    trans = alpha == 0.0
    out_r[trans] = 0.0
    out_g[trans] = 0.0
    out_b[trans] = 0.0

    rgba = np.stack([
        np.clip(out_r, 0, 255),
        np.clip(out_g, 0, 255),
        np.clip(out_b, 0, 255),
        np.clip(alpha, 0, 255),
    ], axis=-1).astype(np.uint8)
    return Image.fromarray(rgba, mode="RGBA")


def rgb_to_hsv_np(rgb_01: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    r, g, b = rgb_01[:, :, 0], rgb_01[:, :, 1], rgb_01[:, :, 2]
    cmax = np.maximum(np.maximum(r, g), b)
    cmin = np.minimum(np.minimum(r, g), b)
    delta = cmax - cmin
    s = np.where(cmax > 1e-5, delta / np.maximum(cmax, 1e-5), 0.0)
    h = np.zeros_like(cmax)
    nz = delta > 1e-5
    mr = nz & (cmax == r)
    mg = nz & (cmax == g) & (~mr)
    mb = nz & (~mr) & (~mg)
    h[mr] = ((g[mr] - b[mr]) / delta[mr]) % 6.0
    h[mg] = ((b[mg] - r[mg]) / delta[mg]) + 2.0
    h[mb] = ((r[mb] - g[mb]) / delta[mb]) + 4.0
    h /= 6.0
    return h, s, cmax


def split_white_dye_mask(img_rgba: Image.Image, mode: str) -> tuple[Image.Image, Image.Image]:
    """Split neutral-white dyeable cloth/tunic/sail into (base_rgba, mask_rgba)."""
    arr = np.array(img_rgba.convert("RGBA"), dtype=np.float32)
    rgb01 = arr[:, :, :3] / 255.0
    a = arr[:, :, 3]
    opaque = a > 128.0
    h, s, v = rgb_to_hsv_np(rgb01)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    lum = 0.299 * r + 0.587 * g + 0.114 * b

    if mode == "banner":
        # Banner cloth: classify ALL opaque non-outline, non-gold, non-iron-rod pixels as dyeable cloth,
        # then apply 1 pass of 3x3 neighbor majority smoothing so zero white AA speckles remain on base!
        yy = np.arange(arr.shape[0])[:, None]
        is_rod_zone = yy < int(arr.shape[0] * 0.24)
        warm_gold = (s > 0.28) & ((r - b) > 28.0)
        dark_iron = is_rod_zone & (v < 0.50) & (s < 0.16)
        is_cloth = opaque & (v >= 0.34) & (~warm_gold) & (~dark_iron)
        # 3x3 neighbor majority close inside opaque non-gold pixels
        pad_c = np.pad(is_cloth.astype(np.int32), 1, mode="constant", constant_values=0)
        h_c, w_c = is_cloth.shape
        nb = np.zeros((h_c, w_c), dtype=np.int32)
        for dy in range(3):
            for dx in range(3):
                nb += pad_c[dy:dy + h_c, dx:dx + w_c]
        is_cloth = is_cloth | (opaque & (~warm_gold) & (v >= 0.30) & (nb >= 5))
    elif mode == "crowd":
        # Tunics/cloaks/flags are warm cream (H~0.095, S~0.15..0.24, V~0.62..0.93).
        # Skin is noticeably more saturated (S>=0.27) and leather/hair/outlines are darker (V<0.55).
        is_warm_skin = (s >= 0.27) & (h < 0.13)
        is_iron = (b >= r - 6.0) & (s < 0.10) & (v < 0.68)
        is_cloth = opaque & (s <= 0.25) & (v >= 0.55) & (~is_warm_skin) & (~is_iron)
    elif mode == "ship":
        # Billowing white/cream sails; preserve warm brown wood hull (R-B>68 / S>0.30), masts, brass & outlines
        warm_wood = ((r - b) > 72.0) | ((s > 0.30) & (h < 0.15))
        is_cloth = opaque & (s <= 0.29) & (v >= 0.50) & (~warm_wood)
    else:
        is_cloth = np.zeros_like(opaque)

    base = arr.copy()
    mask = np.zeros_like(arr)

    if mode == "banner":
        # Keep cloth completely out of base so modulate gives pure clean empire color
        base[is_cloth] = [0.0, 0.0, 0.0, 0.0]
        mlum = np.clip(lum * 1.08, 0.0, 255.0)
        mask[is_cloth, 0] = mlum[is_cloth]
        mask[is_cloth, 1] = mlum[is_cloth]
        mask[is_cloth, 2] = mlum[is_cloth]
        mask[is_cloth, 3] = 255.0
    elif mode == "crowd":
        # Draw cloth transparently in base, grayscale shaded mask in pass 2
        base[is_cloth] = [0.0, 0.0, 0.0, 0.0]
        mlum = np.clip(lum * 1.10, 0.0, 255.0)
        mask[is_cloth, 0] = mlum[is_cloth]
        mask[is_cloth, 1] = mlum[is_cloth]
        mask[is_cloth, 2] = mlum[is_cloth]
        mask[is_cloth, 3] = 255.0
    elif mode == "ship":
        base[is_cloth] = [0.0, 0.0, 0.0, 0.0]
        mlum = np.clip(lum * 1.06, 0.0, 255.0)
        mask[is_cloth, 0] = mlum[is_cloth]
        mask[is_cloth, 1] = mlum[is_cloth]
        mask[is_cloth, 2] = mlum[is_cloth]
        mask[is_cloth, 3] = 255.0

    return (
        Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), mode="RGBA"),
        Image.fromarray(np.clip(mask, 0, 255).astype(np.uint8), mode="RGBA"),
    )


def bbox_alpha(im: Image.Image, thresh: int = 24) -> tuple[int, int, int, int] | None:
    a = np.array(im.convert("RGBA"))[:, :, 3]
    ys, xs = np.where(a >= thresh)
    if len(xs) == 0:
        return None
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)


def find_components(im_rgba: Image.Image, min_area: int = 300, ds: int = 2) -> list[tuple[int, int, int, int, int]]:
    """Fast BFS connected components returning list of (x0, y0, x1, y1, area)."""
    a = np.array(im_rgba)[:, :, 3]
    fg = (a >= 32)[::ds, ::ds]
    dh, dw = fg.shape
    vis = np.zeros_like(fg, dtype=bool)
    comps: list[tuple[int, int, int, int, int]] = []
    h, w = a.shape
    for y in range(dh):
        xs = np.where(fg[y] & ~vis[y])[0]
        for x in xs:
            if vis[y, x]:
                continue
            stack = [(y, x)]
            vis[y, x] = True
            x0 = x1 = x
            y0 = y1 = y
            cnt = 0
            while stack:
                cy, cx = stack.pop()
                cnt += 1
                if cx < x0: x0 = cx
                if cx > x1: x1 = cx
                if cy < y0: y0 = cy
                if cy > y1: y1 = cy
                if cy > 0 and fg[cy - 1, cx] and not vis[cy - 1, cx]:
                    vis[cy - 1, cx] = True; stack.append((cy - 1, cx))
                if cy + 1 < dh and fg[cy + 1, cx] and not vis[cy + 1, cx]:
                    vis[cy + 1, cx] = True; stack.append((cy + 1, cx))
                if cx > 0 and fg[cy, cx - 1] and not vis[cy, cx - 1]:
                    vis[cy, cx - 1] = True; stack.append((cy, cx - 1))
                if cx + 1 < dw and fg[cy, cx + 1] and not vis[cy, cx + 1]:
                    vis[cy, cx + 1] = True; stack.append((cy, cx + 1))
            area = cnt * ds * ds
            if area >= min_area:
                bx0 = max(0, x0 * ds - ds)
                by0 = max(0, y0 * ds - ds)
                bx1 = min(w, (x1 + 1) * ds + ds)
                by1 = min(h, (y1 + 1) * ds + ds)
                # Refine tightly on full-res crop
                sub_a = a[by0:by1, bx0:bx1]
                ry, rx = np.where(sub_a >= 24)
                if len(rx) > 0:
                    comps.append((bx0 + int(rx.min()), by0 + int(ry.min()), bx0 + int(rx.max()) + 1, by0 + int(ry.max()) + 1, area))
    return comps


def find_bands(mask_bool: np.ndarray, min_len: int = 8) -> list[tuple[int, int]]:
    proj = mask_bool.any(axis=1)
    bands: list[tuple[int, int]] = []
    start = None
    for i, val in enumerate(proj):
        if val and start is None:
            start = i
        elif not val and start is not None:
            if i - start >= min_len:
                bands.append((start, i))
            start = None
    if start is not None and len(proj) - start >= min_len:
        bands.append((start, len(proj)))
    return bands


def resize_fit(im: Image.Image, max_w: int, max_h: int, mode: str = "lanczos") -> Image.Image:
    w, h = im.size
    if w <= 0 or h <= 0:
        return im
    sc = min(max_w / w, max_h / h)
    nw = max(1, int(round(w * sc)))
    nh = max(1, int(round(h * sc)))
    filt = Image.Resampling.LANCZOS if mode == "lanczos" else Image.Resampling.NEAREST
    return im.resize((nw, nh), filt)


def resize_exact(im: Image.Image, tw: int, th: int, mode: str = "lanczos") -> Image.Image:
    filt = Image.Resampling.LANCZOS if mode == "lanczos" else Image.Resampling.NEAREST
    return im.resize((tw, th), filt)


def paste_centered(canvas: Image.Image, spr: Image.Image, align: str = "center") -> Image.Image:
    cw, ch = canvas.size
    sw, sh = spr.size
    ox = (cw - sw) // 2
    if align == "bottom":
        oy = ch - sh
    elif align == "top":
        oy = 0
    else:
        oy = (ch - sh) // 2
    canvas.alpha_composite(spr, (ox, oy))
    return canvas


def feather_ellipse_decal(im: Image.Image, inner: float = 0.72, outer: float = 1.0) -> Image.Image:
    arr = np.array(im.convert("RGBA"), dtype=np.float32)
    h, w, _ = arr.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx - (w - 1) * 0.5) / max(1.0, w * 0.5)
    ny = (yy - (h - 1) * 0.5) / max(1.0, h * 0.5)
    r = np.sqrt(nx * nx + ny * ny)
    t = np.clip((r - inner) / max(1e-4, outer - inner), 0.0, 1.0)
    # Smoothstep fade 1 -> 0
    fade = 1.0 - (t * t * (3.0 - 2.0 * t))
    arr[:, :, 3] *= fade
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGBA")


def make_seamless_tile(im_rgb: Image.Image, size: int = 32) -> Image.Image:
    """Create a seamless square tile via mirror-safe toroidal blend + Lanczos downsample."""
    # Downscale slightly larger first (2x target) so texture detail stays crisp
    work_sz = size * 2
    base = np.array(im_rgb.convert("RGB").resize((work_sz, work_sz), Image.Resampling.LANCZOS), dtype=np.float32)
    # Roll by half to put original seams in center, then blend cleanly with unrolled base via diamond weight
    shifted = np.roll(np.roll(base, work_sz // 2, axis=0), work_sz // 2, axis=1)
    yy, xx = np.mgrid[0:work_sz, 0:work_sz].astype(np.float32)
    dx = np.abs(xx - (work_sz - 1) * 0.5) / (work_sz * 0.5)
    dy = np.abs(yy - (work_sz - 1) * 0.5) / (work_sz * 0.5)
    # Smooth mask: 1 in center (keep base), 0 near edges (use shifted interior)
    edge = np.maximum(dx, dy)
    t = np.clip((edge - 0.68) / 0.32, 0.0, 1.0)
    w_shifted = t * t * (3.0 - 2.0 * t)
    blended = base * (1.0 - w_shifted[:, :, None]) + shifted * w_shifted[:, :, None]
    out = Image.fromarray(np.clip(blended, 0, 255).astype(np.uint8), mode="RGB").resize(
        (size, size), Image.Resampling.LANCZOS
    )
    return out.convert("RGBA")


def _draw_extruded(page: Image.Image, spr: Image.Image, x: int, y: int, extrude: int = 2) -> None:
    arr = np.array(spr.convert("RGBA"))
    sh, sw, _ = arr.shape
    padded = np.pad(arr, ((extrude, extrude), (extrude, extrude), (0, 0)), mode="edge")
    page.paste(Image.fromarray(padded, mode="RGBA"), (x - extrude, y - extrude))


def pack_shelf_extruded(
    items: list[tuple[str, Image.Image]],
    max_w: int = 2048,
    max_h: int = 2048,
    extrude: int = 2,
    pad: int = 2,
    sort_by_height: bool = True,
) -> tuple[list[Image.Image], dict[str, dict[str, int]]]:
    """Shelf packer with 2px border extrusion -> (pages, rects_dict)."""
    ordered = sorted(items, key=lambda kv: (-kv[1].height, kv[0])) if sort_by_height else list(items)
    step_pad = extrude * 2 + pad
    pages_items: list[list[tuple[str, Image.Image, int, int]]] = []
    pages_size: list[tuple[int, int]] = []

    cur_items: list[tuple[str, Image.Image, int, int]] = []
    cx = extrude + pad
    cy = extrude + pad
    row_h = 0
    used_w = 0

    for name, im in ordered:
        w, h = im.size
        if cx + w + extrude + pad > max_w:
            if cur_items:
                cx = extrude + pad
                cy += row_h + step_pad
                row_h = 0
        if cy + h + extrude + pad > max_h:
            if cur_items:
                pages_items.append(cur_items)
                pages_size.append((used_w, cy + row_h + extrude + pad))
            cur_items = []
            cx = extrude + pad
            cy = extrude + pad
            row_h = 0
            used_w = 0
        cur_items.append((name, im, cx, cy))
        cx += w + step_pad
        row_h = max(row_h, h)
        used_w = max(used_w, cx)

    if cur_items:
        pages_items.append(cur_items)
        pages_size.append((used_w, cy + row_h + extrude + pad))

    pages: list[Image.Image] = []
    rects: dict[str, dict[str, int]] = {}
    for pi, (plist, (uw, uh)) in enumerate(zip(pages_items, pages_size)):
        # Round up to multiple of 4 (keep compact, <= max_w/max_h)
        pw = min(max_w, ((max(16, uw) + 3) // 4) * 4)
        ph = min(max_h, ((max(16, uh) + 3) // 4) * 4)
        canvas = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        for name, im, x, y in plist:
            _draw_extruded(canvas, im, x, y, extrude=extrude)
            rects[name] = {"page": pi, "x": x, "y": y, "w": im.width, "h": im.height}
        pages.append(canvas)
    return pages, rects


def _save_png(im: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, format="PNG", optimize=True)


# ---------------------------------------------------------------------------
# Builders for Each Asset Category
# ---------------------------------------------------------------------------

def build_coliseum_stage() -> dict[str, Any]:
    src = Image.open(SRC_ROOT / "02_coliseum" / "coliseum_arena_master_stage.png").convert("RGBA")
    dst = src.resize((1024, 576), Image.Resampling.LANCZOS)
    out_p = ASSETS / "arena_kitbash" / "v170_coliseum_stage.png"
    _save_png(dst, out_p)
    return {"stage": f"{dst.width}x{dst.height}", "bytes": out_p.stat().st_size}


def build_coliseum_props_and_banners() -> dict[str, Any]:
    src = chroma_key_magenta(Image.open(SRC_ROOT / "02_coliseum" / "coliseum_banners_and_stage_props_sheet.png"))
    comps = find_components(src, min_area=400, ds=2)
    items: list[tuple[str, Image.Image]] = []

    # Row 2 (8 crests): y ~ 250..395
    crest_comps = sorted([c for c in comps if 240 <= c[1] < 395], key=lambda c: c[0])
    assert len(crest_comps) == 8, f"Expected 8 crests, got {len(crest_comps)}"
    for i, (x0, y0, x1, y1, _) in enumerate(crest_comps):
        crop = resize_fit(src.crop((x0, y0, x1, y1)), 48, 48)
        cell = paste_centered(Image.new("RGBA", (48, 48), (0, 0, 0, 0)), crop, "center")
        items.append((f"crest_{i}", cell))

    # Row 3 (brazier unlit + 4 burning + 2 portcullis + 2 wall torches + rack/barrels + 4 demon portals): y ~ 395..560
    r3 = sorted([c for c in comps if 395 <= c[1] < 560], key=lambda c: c[0])
    assert len(r3) == 14, f"Expected 14 row-3 props, got {len(r3)}: {r3}"
    # Braziers (0..4): align bottom-center into uniform 56x68 cells
    brazier_names = ["brazier_unlit", "brazier_fire_0", "brazier_fire_1", "brazier_fire_2", "brazier_fire_3"]
    b_max_w = max(c[2] - c[0] for c in r3[0:5])
    b_max_h = max(c[3] - c[1] for c in r3[0:5])
    b_sc = min(54.0 / b_max_w, 66.0 / b_max_h)
    for idx, bname in enumerate(brazier_names):
        x0, y0, x1, y1, _ = r3[idx]
        raw = src.crop((x0, y0, x1, y1))
        nw = max(1, int(round(raw.width * b_sc)))
        nh = max(1, int(round(raw.height * b_sc)))
        spr = raw.resize((nw, nh), Image.Resampling.LANCZOS)
        cell = paste_centered(Image.new("RGBA", (56, 68), (0, 0, 0, 0)), spr, "bottom")
        items.append((bname, cell))

    # Portcullis Left & Right (5..6)
    for idx, pname in [(5, "portcullis_left"), (6, "portcullis_right")]:
        x0, y0, x1, y1, _ = r3[idx]
        crop = resize_fit(src.crop((x0, y0, x1, y1)), 56, 98)
        cell = paste_centered(Image.new("RGBA", (56, 98), (0, 0, 0, 0)), crop, "bottom")
        items.append((pname, cell))

    # Wall torches (7..8)
    for idx, tname in [(7, "wall_torch_0"), (8, "wall_torch_1")]:
        x0, y0, x1, y1, _ = r3[idx]
        crop = resize_fit(src.crop((x0, y0, x1, y1)), 32, 68)
        cell = paste_centered(Image.new("RGBA", (32, 68), (0, 0, 0, 0)), crop, "bottom")
        items.append((tname, cell))

    # Weapon rack / barrels / crate (9)
    x0, y0, x1, y1, _ = r3[9]
    items.append(("prop_rack_barrels", resize_fit(src.crop((x0, y0, x1, y1)), 112, 86)))

    # 4 Demon Portal frames (10..13)
    for k in range(4):
        x0, y0, x1, y1, _ = r3[10 + k]
        crop = resize_fit(src.crop((x0, y0, x1, y1)), 64, 92)
        cell = paste_centered(Image.new("RGBA", (64, 92), (0, 0, 0, 0)), crop, "bottom")
        items.append((f"demon_portal_{k}", cell))

    # Row 4 (4 feathered sand decals): y >= 560
    r4 = sorted([c for c in comps if c[1] >= 560], key=lambda c: c[0])
    assert len(r4) == 4, f"Expected 4 floor decals, got {len(r4)}"
    for k, dname in enumerate(["decal_crater", "decal_scorch", "decal_debris", "decal_rune"]):
        x0, y0, x1, y1, _ = r4[k]
        crop = resize_exact(src.crop((x0, y0, x1, y1)), 160, 76)
        items.append((dname, feather_ellipse_decal(crop, inner=0.68, outer=0.98)))

    # Row 1 (5 curved 4-pennant imperial banner swags): y < 250
    swag_defs = [
        ("swag_l2", (24, 36, 266, 246)),
        ("swag_l1", (286, 65, 530, 224)),
        ("swag_c",  (550, 90, 794, 203)),
        ("swag_r1", (813, 65, 1057, 224)),
        ("swag_r2", (1078, 36, 1320, 246)),
    ]
    banner_meta: dict[str, Any] = {}
    for sname, (sx0, sy0, sx1, sy1) in swag_defs:
        raw_sw = src.crop((sx0, sy0, sx1, sy1))
        sw_fit = resize_fit(raw_sw, 116, 76, mode="lanczos")
        base_im, mask_im = split_white_dye_mask(sw_fit, "banner")
        banner_meta[sname] = {"cw": sw_fit.width, "ch": sw_fit.height, "frames": 1}
        items.append((f"banner_{sname}_base", base_im))
        items.append((f"banner_{sname}_mask", mask_im))

    pages, rects = pack_shelf_extruded(items, max_w=2048, max_h=2048, extrude=2, pad=2)
    assert len(pages) == 1, f"Expected 1 coliseum props page, got {len(pages)}"
    out_png = ASSETS / "arena_kitbash" / "v170_coliseum_props.png"
    out_json = ASSETS / "arena_kitbash" / "v170_coliseum_props.json"
    _save_png(pages[0], out_png)
    meta = {
        "page_size": list(pages[0].size),
        "banners": banner_meta,
        "crests": [f"crest_{i}" for i in range(8)],
        "brazier_frames": [f"brazier_fire_{i}" for i in range(4)],
        "portal_frames": [f"demon_portal_{i}" for i in range(4)],
        "decals": ["decal_crater", "decal_scorch", "decal_debris", "decal_rune"],
        "rects": {k: {"x": v["x"], "y": v["y"], "w": v["w"], "h": v["h"]} for k, v in rects.items()},
    }
    out_json.write_text(json.dumps(meta, indent=2), encoding="utf-8")
    return {"props": f"{pages[0].width}x{pages[0].height}", "count": len(rects), "bytes": out_png.stat().st_size}


def build_coliseum_crowd() -> dict[str, Any]:
    src = chroma_key_magenta(Image.open(SRC_ROOT / "02_coliseum" / "coliseum_spectator_crowd_4x8_anim.png"))
    a = np.array(src)[:, :, 3] >= 32
    ybands = find_bands(a, min_len=30)
    assert len(ybands) == 8, f"Expected 8 crowd rows, got {len(ybands)}"
    items: list[tuple[str, Image.Image]] = []
    roles_meta: list[dict[str, Any]] = []
    CELL_W, CELL_H = 38, 40

    for ri, (y0, y1) in enumerate(ybands):
        xbands = find_bands(a[y0:y1, :].T, min_len=24)
        assert len(xbands) == 4, f"Crowd row {ri}: expected 4 frames, got {len(xbands)}"
        max_cw = max(xb[1] - xb[0] for xb in xbands)
        max_ch = y1 - y0
        sc = min((CELL_W - 2) / max_cw, (CELL_H - 2) / max_ch)
        base_strip = Image.new("RGBA", (CELL_W * 4, CELL_H), (0, 0, 0, 0))
        mask_strip = Image.new("RGBA", (CELL_W * 4, CELL_H), (0, 0, 0, 0))
        for ci, (x0, x1) in enumerate(xbands):
            raw = src.crop((x0, y0, x1, y1))
            nw = max(1, int(round(raw.width * sc)))
            nh = max(1, int(round(raw.height * sc)))
            spr = raw.resize((nw, nh), Image.Resampling.LANCZOS)
            cell = paste_centered(Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0)), spr, "bottom")
            b_im, m_im = split_white_dye_mask(cell, "crowd")
            base_strip.alpha_composite(b_im, (ci * CELL_W, 0))
            mask_strip.alpha_composite(m_im, (ci * CELL_W, 0))
        bkey = f"role_{ri}_base"
        mkey = f"role_{ri}_mask"
        items.append((bkey, base_strip))
        items.append((mkey, mask_strip))
        roles_meta.append({"base": bkey, "mask": mkey, "cw": CELL_W, "ch": CELL_H, "frames": 4})

    pages, rects = pack_shelf_extruded(items, max_w=1024, max_h=1024, extrude=2, pad=2, sort_by_height=False)
    assert len(pages) == 1, f"Expected 1 crowd page, got {len(pages)}"
    out_png = ASSETS / "arena_kitbash" / "v170_coliseum_crowd.png"
    out_json = ASSETS / "arena_kitbash" / "v170_coliseum_crowd.json"
    _save_png(pages[0], out_png)
    meta = {
        "page_size": list(pages[0].size),
        "roles": roles_meta,
        "entries": {k: {"x": v["x"], "y": v["y"], "w": v["w"], "h": v["h"]} for k, v in rects.items()},
    }
    out_json.write_text(json.dumps(meta, indent=2), encoding="utf-8")
    return {"crowd": f"{pages[0].width}x{pages[0].height}", "roles": len(roles_meta), "bytes": out_png.stat().st_size}


def build_royal_ui() -> dict[str, Any]:
    s2a = chroma_key_magenta(Image.open(SRC_ROOT / "03_ui_and_icons" / "ui_9slice_medieval_kit.png"))
    s2b = chroma_key_magenta(Image.open(SRC_ROOT / "03_ui_and_icons" / "ui_hud_bars_and_ceremonial_crests.png"))

    def _row_comps(im: Image.Image, row_defs: list[tuple[int, int]]) -> list[list[tuple[int, int, int, int, int]]]:
        cs = find_components(im, min_area=400, ds=2)
        out = []
        for ylo, yhi in row_defs:
            rc = sorted([c for c in cs if ylo <= ((c[1] + c[3]) // 2) < yhi], key=lambda c: c[0])
            out.append(rc)
        return out

    rows_2a = _row_comps(s2a, [(0, 300), (300, 440), (440, 585), (585, 756)])
    assert [len(r) for r in rows_2a] == [7, 8, 8, 12], f"2A rows mismatch: {[len(r) for r in rows_2a]}"

    rows_2b = _row_comps(s2b, [(0, 195), (195, 290), (290, 465), (465, 756)])
    assert [len(r) for r in rows_2b] == [4, 6, 6, 2], f"2B rows mismatch: {[len(r) for r in rows_2b]}"

    items: list[tuple[str, Image.Image]] = []
    slice_meta: dict[str, dict[str, Any]] = {}

    def _add(key: str, crop_im: Image.Image, tw: int, th: int, margin: list[int], content: list[int], keep_aspect: bool = False) -> None:
        if keep_aspect:
            spr = resize_fit(crop_im, tw, th)
            im = paste_centered(Image.new("RGBA", (tw, th), (0, 0, 0, 0)), spr, "center")
        else:
            im = resize_exact(crop_im, tw, th)
        items.append((key, im))
        slice_meta[key] = {"margin": margin, "content": content}

    def _crop(src: Image.Image, c: tuple[int, int, int, int, int]) -> Image.Image:
        return src.crop((c[0], c[1], c[2], c[3]))

    # 2A Row 0 (7 comps)
    _add("modal_frame", _crop(s2a, rows_2a[0][0]), 128, 128, [44, 44, 44, 44], [28, 22, 28, 22])
    _add("inset_card", _crop(s2a, rows_2a[0][1]), 80, 80, [14, 14, 14, 14], [10, 8, 10, 8])
    _add("inset_card_selected", _crop(s2a, rows_2a[0][2]), 80, 80, [14, 14, 14, 14], [10, 8, 10, 8])
    _add("parchment_card", _crop(s2a, rows_2a[0][3]), 96, 74, [14, 14, 14, 14], [12, 8, 12, 8])
    _add("portrait_frame", _crop(s2a, rows_2a[0][4]), 72, 72, [14, 14, 14, 14], [6, 6, 6, 6])
    _add("portrait_frame_gold", _crop(s2a, rows_2a[0][5]), 76, 82, [14, 20, 14, 14], [6, 14, 6, 6])
    _add("ribbon_header", _crop(s2a, rows_2a[0][6]), 184, 52, [34, 10, 34, 10], [20, 6, 20, 6])

    # 2A Row 1 (Gold 0..3, Stone 4..7)
    for st_i, st in enumerate(["normal", "hover", "pressed", "disabled"]):
        _add(f"btn_gold_{st}", _crop(s2a, rows_2a[1][st_i]), 96, 44, [14, 10, 14, 10], [12, 6, 12, 6])
        _add(f"btn_stone_{st}", _crop(s2a, rows_2a[1][4 + st_i]), 96, 44, [14, 10, 14, 10], [12, 6, 12, 6])

    # 2A Row 2 (Crimson 0..3, Obsidian 4..7)
    for st_i, st in enumerate(["normal", "hover", "pressed", "disabled"]):
        _add(f"btn_crimson_{st}", _crop(s2a, rows_2a[2][st_i]), 96, 44, [14, 10, 14, 10], [12, 6, 12, 6])
        _add(f"btn_obsidian_{st}", _crop(s2a, rows_2a[2][4 + st_i]), 96, 44, [14, 10, 14, 10], [12, 6, 12, 6])

    # 2A Row 3 (12 comps)
    _add("god_slot_normal", _crop(s2a, rows_2a[3][0]), 60, 60, [12, 12, 12, 12], [6, 5, 6, 5])
    _add("god_slot_armed", _crop(s2a, rows_2a[3][1]), 60, 60, [12, 12, 12, 12], [6, 5, 6, 5])
    _add("god_slot_cooldown", _crop(s2a, rows_2a[3][2]), 60, 60, [12, 12, 12, 12], [6, 5, 6, 5])
    _add("tab_active", _crop(s2a, rows_2a[3][3]), 64, 32, [10, 8, 10, 4], [10, 5, 10, 4])
    _add("tab_inactive", _crop(s2a, rows_2a[3][4]), 64, 28, [10, 8, 10, 4], [10, 5, 10, 4])
    _add("tab_hover", _crop(s2a, rows_2a[3][5]), 64, 28, [10, 8, 10, 4], [10, 5, 10, 4])
    _add("hud_strip", _crop(s2a, rows_2a[3][6]), 128, 40, [18, 8, 18, 8], [10, 4, 10, 4])
    _add("panel_compact", _crop(s2a, rows_2a[3][7]), 96, 32, [14, 8, 14, 8], [8, 4, 8, 4])
    _add("mini_pill_dark", _crop(s2a, rows_2a[2][4]), 48, 24, [6, 4, 6, 4], [6, 2, 6, 2])
    _add("divider_brass", _crop(s2a, rows_2a[3][8]), 160, 24, [24, 4, 24, 4], [0, 0, 0, 0], keep_aspect=True)
    _add("scroll_track", _crop(s2a, rows_2a[3][9]), 16, 72, [4, 8, 4, 8], [2, 2, 2, 2])
    _add("scroll_grabber", _crop(s2a, rows_2a[3][10]), 14, 64, [3, 10, 3, 10], [2, 2, 2, 2])
    _add("scroll_grabber_hover", _crop(s2a, rows_2a[3][11]), 14, 64, [3, 10, 3, 10], [2, 2, 2, 2])

    # 2B Row 0 (4 bar casings)
    _add("bar_casing", _crop(s2b, rows_2b[0][0]), 192, 48, [26, 10, 26, 10], [8, 5, 8, 5])
    _add("fury_casing", _crop(s2b, rows_2b[0][1]), 192, 56, [36, 12, 36, 12], [10, 6, 10, 6])
    _add("tow_bar_casing", _crop(s2b, rows_2b[0][2]), 240, 64, [32, 12, 32, 12], [10, 6, 10, 6])
    _add("loading_bar_casing", _crop(s2b, rows_2b[0][3]), 196, 60, [36, 18, 36, 18], [34, 14, 34, 14])

    # 2B Row 1 (6 enamel fills)
    for fi, fkey in enumerate(["hp_fill_emerald", "hp_fill_amber", "hp_fill_crimson", "fury_fill_gold", "hp_fill_arcane", "trail_fill_cream"]):
        _add(fkey, _crop(s2b, rows_2b[1][fi]), 120, 26, [6, 3, 6, 3], [0, 0, 0, 0])

    # 2B Row 2 (Victory/Defeat banners + 4 Mode Seals)
    _add("victory_banner", _crop(s2b, rows_2b[2][0]), 220, 110, [0, 0, 0, 0], [0, 0, 0, 0], keep_aspect=True)
    _add("defeat_banner", _crop(s2b, rows_2b[2][1]), 220, 70, [0, 0, 0, 0], [0, 0, 0, 0], keep_aspect=True)
    for si, skey in enumerate(["seal_1v1", "seal_squad", "seal_cup", "seal_empire"]):
        _add(skey, _crop(s2b, rows_2b[2][2 + si]), 72, 72, [0, 0, 0, 0], [0, 0, 0, 0], keep_aspect=True)

    # 2B Row 3 (Royal Emblem Crest + Brass Compass Rose)
    _add("royal_emblem_crest", _crop(s2b, rows_2b[3][0]), 144, 144, [0, 0, 0, 0], [0, 0, 0, 0], keep_aspect=True)
    _add("brass_compass_rose", _crop(s2b, rows_2b[3][1]), 144, 144, [0, 0, 0, 0], [0, 0, 0, 0], keep_aspect=True)

    pages, rects = pack_shelf_extruded(items, max_w=2048, max_h=1024, extrude=2, pad=2)
    assert len(pages) == 1, f"Expected 1 royal UI page, got {len(pages)}"
    out_png = ASSETS / "ui" / "v164_royal_ui.png"
    out_json = ASSETS / "ui" / "v164_royal_ui.json"
    _save_png(pages[0], out_png)

    slices_out: dict[str, Any] = {}
    for k, sm in slice_meta.items():
        r = rects[k]
        slices_out[k] = {
            "rect": [r["x"], r["y"], r["w"], r["h"]],
            "margin": sm["margin"],
            "content": sm["content"],
        }
    # Preserve all legacy v164 slice aliases so zero UI callers break!
    slices_out["hud_glass"] = dict(slices_out["hud_strip"])
    slices_out["hud_bezel_gold"] = dict(slices_out["hud_strip"])
    slices_out["fury_fill_blazing"] = dict(slices_out["fury_fill_gold"])

    # Verify all 45 original keys exist
    orig_keys = {
        "modal_frame", "inset_card", "inset_card_selected", "parchment_card",
        "portrait_frame", "portrait_frame_gold", "god_slot_normal", "god_slot_armed",
        "god_slot_cooldown", "ribbon_header", "btn_gold_normal", "btn_gold_hover",
        "btn_gold_pressed", "btn_gold_disabled", "btn_stone_normal", "btn_stone_hover",
        "btn_stone_pressed", "btn_stone_disabled", "btn_crimson_normal", "btn_crimson_hover",
        "btn_crimson_pressed", "btn_crimson_disabled", "btn_obsidian_normal", "btn_obsidian_hover",
        "btn_obsidian_pressed", "btn_obsidian_disabled", "hud_glass", "hud_strip",
        "hud_bezel_gold", "panel_compact", "tab_active", "tab_inactive", "tab_hover",
        "scroll_track", "scroll_grabber", "scroll_grabber_hover", "bar_casing", "fury_casing",
        "hp_fill_emerald", "hp_fill_amber", "hp_fill_crimson", "fury_fill_gold",
        "fury_fill_blazing", "trail_fill_cream", "divider_brass",
    }
    missing = orig_keys - set(slices_out.keys())
    assert not missing, f"Missing legacy UI slice keys: {missing}"

    out_json.write_text(json.dumps({"size": list(pages[0].size), "slices": slices_out}, indent=2), encoding="utf-8")
    return {"royal_ui": f"{pages[0].width}x{pages[0].height}", "slices": len(slices_out), "bytes": out_png.stat().st_size}


def build_icons_48() -> dict[str, Any]:
    src = chroma_key_magenta(Image.open(SRC_ROOT / "03_ui_and_icons" / "icons_rpg_and_hud_48_8x6.png"))
    cw_src = src.width // 8   # 144
    ch_src = src.height // 6  # 144
    names = [
        ["meteor_shower", "lightning", "quake", "storm", "tornado", "erupt", "blight_seed", "apex_raid"],
        ["golden_age", "bloom", "festival", "spawn_champion", "raise_city", "spark_war", "spawn_herd", "grasp"],
        ["sword", "bow", "staff", "axe", "shield", "armor", "daggers", "potion"],
        ["trap", "skull", "crown", "coliseum", "boots", "lock", "key", "star"],
        ["play", "pause", "fast_forward", "gear", "audio", "shake", "map", "update"],
        ["book", "scroll", "gold", "gem", "heart", "pop", "build", "close"],
    ]
    items: list[tuple[str, Image.Image]] = []
    for r in range(6):
        for c in range(8):
            cell_raw = src.crop((c * cw_src, r * ch_src, (c + 1) * cw_src, (r + 1) * ch_src))
            bb = bbox_alpha(cell_raw, 24)
            if bb is None:
                trimmed = cell_raw
            else:
                trimmed = cell_raw.crop(bb)
            spr = resize_fit(trimmed, 44, 44)
            out_cell = paste_centered(Image.new("RGBA", (48, 48), (0, 0, 0, 0)), spr, "center")
            items.append((names[r][c], out_cell))

    pages, rects = pack_shelf_extruded(items, max_w=512, max_h=512, extrude=2, pad=2, sort_by_height=False)
    assert len(pages) == 1, f"Expected 1 icons page, got {len(pages)}"
    out_png = ASSETS / "ui" / "v170_icons_48.png"
    out_json = ASSETS / "ui" / "v170_icons_48.json"
    _save_png(pages[0], out_png)
    meta = {
        "page_size": list(pages[0].size),
        "cell_size": 48,
        "entries": {k: {"x": v["x"], "y": v["y"], "w": v["w"], "h": v["h"]} for k, v in rects.items()},
    }
    out_json.write_text(json.dumps(meta, indent=2), encoding="utf-8")
    return {"icons_48": f"{pages[0].width}x{pages[0].height}", "count": len(rects), "bytes": out_png.stat().st_size}


def build_civ_buildings() -> dict[str, Any]:
    sheets = [
        ("buildings_sheet1_humans_sylvan_3x4.png", [
            ("v170_hum_keep", "bld_keep"), ("v170_hum_cathedral", "bld_cathedral"), ("v170_hum_manor", "bld_manor"),
            ("v170_hum_windmill", "bld_workshop"), ("v170_hum_watchtower", "bld_tower"), ("v170_hum_market", "bld_house"),
            ("v170_syl_great_tree", "bld_keep"), ("v170_syl_leaf_hut", "bld_hut"), ("v170_syl_canopy_tower", "bld_tower"),
            ("v170_syl_conservatory", "bld_manor"), ("v170_syl_root_shrine", "bld_workshop"), ("v170_syl_grove_hall", "bld_house"),
        ]),
        ("buildings_sheet2_ashveil_ironkin_3x4.png", [
            ("v170_ash_blood_spire", "bld_cathedral"), ("v170_ash_mausoleum", "bld_manor"), ("v170_ash_belfry", "bld_tower"),
            ("v170_ash_observatory", "bld_tower"), ("v170_ash_velvet_manor", "bld_manor"), ("v170_ash_lantern_gate", "bld_house"),
            ("v170_irn_citadel", "bld_keep"), ("v170_irn_foundry", "bld_workshop"), ("v170_irn_stone_hall", "bld_house"),
            ("v170_irn_clocktower", "bld_tower"), ("v170_irn_bastion", "bld_tower"), ("v170_irn_smelter", "bld_workshop"),
        ]),
        ("buildings_sheet3_sporeborn_orcs_3x4.png", [
            ("v170_blt_spore_hive", "bld_keep"), ("v170_blt_bulb_dome", "bld_house"), ("v170_blt_chitin_spire", "bld_tower"),
            ("v170_blt_pustule_nest", "bld_hut"), ("v170_blt_acid_pit", "bld_workshop"), ("v170_blt_mycel_gate", "bld_house"),
            ("v170_orc_warhall", "bld_keep"), ("v170_orc_skull_tent", "bld_hut"), ("v170_orc_longhouse", "bld_house"),
            ("v170_orc_bone_forge", "bld_workshop"), ("v170_orc_palisade_tower", "bld_tower"), ("v170_orc_war_pit", "bld_manor"),
        ]),
        ("buildings_sheet4_biomes_ruins_3x4.png", [
            ("v170_bio_tundra_lodge", "bld_hut"), ("v170_bio_tundra_hall", "bld_manor"), ("v170_bio_tundra_tower", "bld_tower"),
            ("v170_bio_desert_adobe", "bld_house"), ("v170_bio_desert_bazaar", "bld_manor"), ("v170_bio_desert_minaret", "bld_tower"),
            ("v170_bio_volc_shrine", "bld_tower"), ("v170_bio_volc_forge", "bld_workshop"), ("v170_bio_sakura_pagoda", "bld_cathedral"),
            ("v170_ruin_castle", "bld_ruin"), ("v170_ruin_house", "bld_ruin"), ("v170_rural_barn_well", "bld_hut"),
        ]),
        ("buildings_sheet5_shogunate_valkyrie_3x4.png", [
            ("v170_sho_tenshu", "bld_keep"), ("v170_sho_shrine", "bld_manor"), ("v170_sho_fortress", "bld_manor"),
            ("v170_sho_dojo", "bld_house"), ("v170_sho_pagoda", "bld_tower"), ("v170_sho_teahouse", "bld_house"),
            ("v170_valk_citadel", "bld_keep"), ("v170_valk_sanctuary", "bld_cathedral"), ("v170_valk_spire", "bld_tower"),
            ("v170_valk_cloister", "bld_manor"), ("v170_valk_belltower", "bld_tower"), ("v170_valk_fountain", "bld_house"),
        ]),
        ("buildings_sheet6_necropolis_demons_3x4.png", [
            ("v170_nec_ziggurat", "bld_keep"), ("v170_nec_ossuary", "bld_manor"), ("v170_nec_apothecary", "bld_tower"),
            ("v170_nec_chapel", "bld_house"), ("v170_nec_spire", "bld_tower"), ("v170_nec_altar", "bld_workshop"),
            ("v170_dem_citadel", "bld_keep"), ("v170_dem_hellforge", "bld_workshop"), ("v170_dem_magma_spire", "bld_tower"),
            ("v170_dem_barracks", "bld_house"), ("v170_dem_altar", "bld_workshop"), ("v170_dem_watchtower", "bld_tower"),
        ]),
        ("buildings_sheet7_runetech_tide_3x4.png", [
            ("v170_rune_reactor", "bld_keep"), ("v170_rune_tesla", "bld_tower"), ("v170_rune_hangar", "bld_workshop"),
            ("v170_rune_dome", "bld_manor"), ("v170_rune_steamworks", "bld_workshop"), ("v170_rune_beacon", "bld_tower"),
            ("v170_tide_palace", "bld_keep"), ("v170_tide_pavilion", "bld_manor"), ("v170_tide_lighthouse", "bld_tower"),
            ("v170_tide_hall", "bld_house"), ("v170_tide_watchtower", "bld_tower"), ("v170_tide_gate", "bld_manor"),
        ]),
    ]

    items: list[tuple[str, Image.Image]] = []
    class_map: dict[str, str] = {}
    for fname, defs in sheets:
        im = chroma_key_magenta(Image.open(SRC_ROOT / "04_world_buildings" / fname))
        cw, ch = im.width // 3, im.height // 4  # 288x288
        for idx, (bkey, bcls) in enumerate(defs):
            r, c = divmod(idx, 3)
            cell_raw = im.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
            bb = bbox_alpha(cell_raw, 24)
            assert bb is not None, f"Empty cell {bkey} in {fname}"
            trimmed = cell_raw.crop(bb)
            # Crisp high-res diorama resolution: keeps/cathedrals up to 176px, others up to 148px
            max_dim = 176 if bcls in ("bld_keep", "bld_cathedral") else 148
            spr = resize_fit(trimmed, max_dim, max_dim)
            items.append((bkey, spr))
            class_map[bkey] = bcls

    pages, rects = pack_shelf_extruded(items, max_w=2048, max_h=2048, extrude=2, pad=2)
    assert len(pages) <= 2, f"Expected <= 2 civ building pages, got {len(pages)}"
    page_names: list[str] = []
    total_bytes = 0
    for pi, pg in enumerate(pages):
        pname = f"v170_civ_buildings_{pi}.png"
        ppath = ASSETS / "buildings" / pname
        _save_png(pg, ppath)
        page_names.append(pname)
        total_bytes += ppath.stat().st_size

    out_json = ASSETS / "buildings" / "v170_civ_buildings.json"
    entries = {
        k: {"page": v["page"], "x": v["x"], "y": v["y"], "w": v["w"], "h": v["h"], "class": class_map[k]}
        for k, v in rects.items()
    }
    out_json.write_text(json.dumps({"pages": page_names, "entries": entries}, indent=2), encoding="utf-8")
    return {"civ_buildings_pages": [f"{p.width}x{p.height}" for p in pages], "count": len(entries), "bytes": total_bytes}


def build_world_props_naval_bridges() -> dict[str, Any]:
    s5a = chroma_key_magenta(Image.open(SRC_ROOT / "05_world_props_and_biomes" / "world_naval_and_bridges_sheet.png"))
    c5a = find_components(s5a, min_area=1200, ds=2)
    # Sort into 3 explicit rows: ships/dock/wreck (y<280), H bridges (280..470), V bridges (y>=470)
    r0 = sorted([c for c in c5a if ((c[1] + c[3]) // 2) < 280], key=lambda c: c[0])
    r1 = sorted([c for c in c5a if 280 <= ((c[1] + c[3]) // 2) < 470], key=lambda c: c[0])
    r2 = sorted([c for c in c5a if ((c[1] + c[3]) // 2) >= 470], key=lambda c: c[0])
    assert len(r0) == 5 and len(r1) == 4 and len(r2) == 4, f"5A comps mismatch: {len(r0)}, {len(r1)}, {len(r2)}"

    items: list[tuple[str, Image.Image]] = []
    class_map: dict[str, str] = {}

    def _crop(src: Image.Image, c: tuple[int, int, int, int, int]) -> Image.Image:
        return src.crop((c[0], c[1], c[2], c[3]))

    # Ships: merchant (white sail mask), pirate (dark/red sail stays in base), warship (white sail mask)
    for idx, srole in [(0, "merchant"), (1, "pirate"), (2, "warship")]:
        max_w = 104 if srole == "warship" else (96 if srole == "pirate" else 92)
        spr = resize_fit(_crop(s5a, r0[idx]), max_w, max_w)
        if srole in ("merchant", "warship"):
            hull, sail = split_white_dye_mask(spr, "ship")
        else:
            hull = spr
            sail = Image.new("RGBA", spr.size, (0, 0, 0, 0))
        items.append((f"ship_{srole}_hull", hull))
        items.append((f"ship_{srole}_sail", sail))
        class_map[f"ship_{srole}_hull"] = "boat"
        class_map[f"ship_{srole}_sail"] = "boat"

    items.append(("coastal_dock", resize_fit(_crop(s5a, r0[3]), 120, 108)))
    class_map["coastal_dock"] = "bld_dock"
    items.append(("shipwreck", resize_fit(_crop(s5a, r0[4]), 112, 96)))
    class_map["shipwreck"] = "shipwreck"

    for idx, bstyle in enumerate(["wood", "stone", "rope", "blight"]):
        items.append((f"bridge_{bstyle}_h", resize_fit(_crop(s5a, r1[idx]), 128, 72)))
        class_map[f"bridge_{bstyle}_h"] = "prop_med"
        items.append((f"bridge_{bstyle}_v", resize_fit(_crop(s5a, r2[idx]), 72, 128)))
        class_map[f"bridge_{bstyle}_v"] = "prop_tall"

    # 5B (4x4 strict grid = 256x256 cells)
    s5b = chroma_key_magenta(Image.open(SRC_ROOT / "05_world_props_and_biomes" / "world_wonders_volcanoes_trees_props_4x4.png"))
    cw, ch = s5b.width // 4, s5b.height // 4
    defs_5b = [
        ("wonder_world_tree", "wonder", 176),
        ("wonder_obsidian_throne", "wonder", 176),
        ("volcano_1", "volcano", 192),
        ("volcano_2", "volcano", 192),
        ("tree_oak", "tree_std", 112),
        ("tree_pine", "tree_std", 112),
        ("tree_snow_pine", "tree_std", 112),
        ("tree_palm", "tree_std", 112),
        ("tree_acacia", "tree_std", 112),
        ("tree_sakura", "tree_std", 112),
        ("tree_burned", "tree_std", 112),
        ("tree_shroom", "tree_std", 112),
        ("prop_mossy_boulder", "rock", 88),
        ("prop_desert_cactus_rock", "rock", 88),
        ("prop_obsidian_spire", "prop_tall", 96),
        ("prop_farm_scarecrow", "prop_med", 88),
    ]
    for idx, (pkey, pcls, maxd) in enumerate(defs_5b):
        r, c = divmod(idx, 4)
        cell_raw = s5b.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
        bb = bbox_alpha(cell_raw, 24)
        assert bb is not None, f"Empty cell {pkey} in 5B"
        items.append((pkey, resize_fit(cell_raw.crop(bb), maxd, maxd)))
        class_map[pkey] = pcls

    pages, rects = pack_shelf_extruded(items, max_w=2048, max_h=2048, extrude=2, pad=2)
    assert len(pages) == 1, f"Expected 1 world props page, got {len(pages)}"
    out_png = ASSETS / "world" / "v170_world_props.png"
    out_json = ASSETS / "world" / "v170_world_props.json"
    _save_png(pages[0], out_png)
    entries = {
        k: {"x": v["x"], "y": v["y"], "w": v["w"], "h": v["h"], "class": class_map[k]}
        for k, v in rects.items()
    }
    out_json.write_text(json.dumps({"page_size": list(pages[0].size), "entries": entries}, indent=2), encoding="utf-8")
    return {"world_props": f"{pages[0].width}x{pages[0].height}", "count": len(entries), "bytes": out_png.stat().st_size}


def build_biome_swatches() -> dict[str, Any]:
    raw = Image.open(SRC_ROOT / "05_world_props_and_biomes" / "biome_ground_textures_5x2.png").convert("RGB")
    arr = np.array(raw, dtype=np.int16)
    fg = ~((arr[:, :, 0] > 185) & (arr[:, :, 1] < 115) & (arr[:, :, 2] > 185))
    ybands = find_bands(fg, min_len=60)
    assert len(ybands) == 2, f"Expected 2 biome rows, got {ybands}"

    mapping = [
        # Row 0: Grass, Forest, Desert, Tundra, Savanna
        [
            ["grass_a.png", "grass_b.png", "ground_grass_tex.png", "v9_oasis_grass.png"],
            ["forest.png"],
            ["desert.png", "sand_fine.png", "sand_dune.png"],
            ["v9_tundra.png", "v162_snow_rock.png"],
            ["v9_savanna.png"],
        ],
        # Row 1: Badlands, Volcanic Ash, Blight Roots, Blossom Grass, Wheat Farmland
        [
            ["v9_badlands.png", "sand_terra.png"],
            ["v9_volcanic_ash.png", "stone_granite.png"],
            ["dirt_peat.png"],
            ["v9_blossom.png"],
            ["v11_farm_wheat.png"],
        ],
    ]

    written = 0
    for ri, (y0, y1) in enumerate(ybands):
        xbands = find_bands(fg[y0:y1, :].T, min_len=60)
        assert len(xbands) == 5, f"Biome row {ri}: expected 5 cols, got {xbands}"
        for ci, (x0, x1) in enumerate(xbands):
            # Inset 4px away from magenta edge before tiling
            sq = raw.crop((x0 + 4, y0 + 4, x1 - 4, y1 - 4))
            tile32 = make_seamless_tile(sq, size=32)
            for fn in mapping[ri][ci]:
                _save_png(tile32, ASSETS / "tiles" / "biomes" / fn)
                written += 1
    return {"biome_swatches_written": written}


def build_branding_and_icons() -> dict[str, Any]:
    splashes = [
        ("title_screen_key_art.png", "splash_bg.png"),
        ("loading_01_coliseum_tunnel.png", "splash_coliseum.png"),
        ("loading_02_cartographer_table.png", "splash_worldgen.png"),
        ("loading_03_naval_armada.png", "splash_voyage.png"),
        ("loading_04_bridge_battle.png", "splash_war_realm.png"),
    ]
    total_b = 0
    for src_name, dst_name in splashes:
        im = Image.open(SRC_ROOT / "06_key_art_and_loading" / src_name).convert("RGB")
        # Save as crisp quantized PNG or RGB optimized PNG (keep clean gradients with RGB PNG <= ~1MB)
        dst = im.resize((1280, 720), Image.Resampling.LANCZOS)
        out_p = ASSETS / "branding" / dst_name
        _save_png(dst, out_p)
        total_b += out_p.stat().st_size

    # App icons (6F full 1:1 + 6G isolated emblem inside 62% safe circle)
    full_icon = Image.open(SRC_ROOT / "07_app_icon" / "app_icon_1024.png").convert("RGBA")
    _save_png(full_icon.resize((192, 192), Image.Resampling.LANCZOS), ASSETS / "branding" / "icon_192.png")
    _save_png(full_icon.resize((512, 512), Image.Resampling.LANCZOS), REPO_ROOT / "icon.png")

    # Build smooth 432x432 obsidian vignette adaptive background sampled from 6F corners
    arr = np.array(full_icon, dtype=np.float32)
    corner_col = np.mean([arr[8, 8, :3], arr[8, -9, :3], arr[-9, 8, :3], arr[-9, -9, :3]], axis=0)
    center_col = np.clip(corner_col * 2.15 + np.array([18.0, 14.0, 8.0]), 0, 255)
    yy, xx = np.mgrid[0:432, 0:432].astype(np.float32)
    r = np.sqrt(((xx - 215.5) / 215.5) ** 2 + ((yy - 215.5) / 215.5) ** 2)
    t = np.clip(r / 1.15, 0.0, 1.0)
    bg_rgb = center_col[None, None, :] * (1.0 - t[:, :, None]) + corner_col[None, None, :] * t[:, :, None]
    bg_rgba = np.concatenate([bg_rgb, np.full((432, 432, 1), 255.0)], axis=-1).astype(np.uint8)
    _save_png(Image.fromarray(bg_rgba, mode="RGBA"), ASSETS / "branding" / "icon_adaptive_bg.png")

    emb_raw = chroma_key_magenta(Image.open(SRC_ROOT / "07_app_icon" / "app_icon_emblem_isolated_chroma.png"), soft_edge=False)
    bb = bbox_alpha(emb_raw, 24)
    emb_crop = emb_raw.crop(bb) if bb else emb_raw
    # 252px fits strictly inside 264x264 (r<=132) Android adaptive safe circle even with rounded sword tips
    emb_fit = resize_fit(emb_crop, 252, 252)
    fg = paste_centered(Image.new("RGBA", (432, 432), (0, 0, 0, 0)), emb_fit, "center")
    _save_png(fg, ASSETS / "branding" / "icon_adaptive_fg.png")

    return {"branding_splash_bytes": total_b}


def main() -> None:
    report: dict[str, Any] = {}
    report.update(build_coliseum_stage())
    report.update(build_coliseum_props_and_banners())
    report.update(build_coliseum_crowd())
    report.update(build_royal_ui())
    report.update(build_icons_48())
    report.update(build_civ_buildings())
    report.update(build_world_props_naval_bridges())
    report.update(build_biome_swatches())
    report.update(build_branding_and_icons())
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
