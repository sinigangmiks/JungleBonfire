#!/usr/bin/env python3
"""
Living Realms v15.8.0 — Cohesive Obsidian & Brass Compass-Crest APK Icon Generator.

Palette aligned directly to assets/branding/splash_bg.png:
  Obsidian #181C11, Dark Stone #3F3B27, Warm Stone #716D53,
  Warm Brass #B08E62, Lantern Gold #C6A476, Parchment #EFE6D0, Dark Ink #19150E.

Outputs (existing wired paths in project.godot & export_presets.cfg):
  - icon.png                              (512x512 RGBA, full-bleed obsidian + centered crest)
  - assets/branding/icon_192.png          (192x192 RGBA, legacy launcher icon)
  - assets/branding/icon_adaptive_fg.png  (432x432 RGBA transparent canvas; 100% emblem strictly inside 264x264 safe circle!)
  - assets/branding/icon_adaptive_bg.png  (432x432 RGBA full-bleed opaque obsidian radial vignette, zero rounded corners)
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parents[1]

OBS = (0x18, 0x1C, 0x11)
OBS_DEEP = (0x0C, 0x0F, 0x08)
DSTONE = (0x3F, 0x3B, 0x27)
WSTONE = (0x71, 0x6D, 0x53)
BRASS = (0xB0, 0x8E, 0x62)
GOLD = (0xC6, 0xA4, 0x76)
GOLD_HI = (0xE8, 0xCE, 0x9C)
PARCH = (0xEF, 0xE6, 0xD0)
INK = (0x19, 0x15, 0x0E)
AMBER_GLOW = (0xD9, 0xA2, 0x4E)


def lerp_rgb(a, b, t: float):
    t = max(0.0, min(1.0, t))
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def make_obsidian_bg(size: int) -> Image.Image:
    """Full-bleed dark obsidian radial vignette with warm brass lantern core (alpha=255 everywhere)."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) * 0.5
    dx = (xx - c) / c
    dy = (yy - c) / c
    dist = np.sqrt(dx * dx + dy * dy)

    # Smooth radial glow: subtle dark stone center -> obsidian -> deep espresso rim
    arr = np.zeros((size, size, 4), dtype=np.uint8)
    for ch in range(3):
        center_v = float(DSTONE[ch]) * 0.90 + float(BRASS[ch]) * 0.14
        mid_v = float(OBS[ch])
        edge_v = float(OBS_DEEP[ch])
        v = np.where(
            dist < 0.65,
            center_v + (mid_v - center_v) * (dist / 0.65),
            mid_v + (edge_v - mid_v) * np.clip((dist - 0.65) / 0.72, 0.0, 1.0),
        )
        arr[:, :, ch] = np.clip(v, 0, 255).astype(np.uint8)
    arr[:, :, 3] = 255
    return Image.fromarray(arr, mode="RGBA")


def draw_compass_crest(size: int, max_radius_frac: float) -> Image.Image:
    """
    Renders crisp anti-aliased compass-rose + crowned shield emblem at 2x supersampling
    strictly inside `max_radius_frac * (size / 2)` from image center.
    """
    ss = size * 2
    cx = cy = ss * 0.5
    R = ss * 0.5 * max_radius_frac  # Hard outer emblem radius (stays strictly inside safe circle!)

    im = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Subtle warm lantern halo strictly clipped inside R * 0.96
    halo_r = R * 0.95
    halo = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
    yy, xx = np.mgrid[0:ss, 0:ss].astype(np.float32)
    dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / halo_r
    ha = np.clip(1.0 - dist, 0.0, 1.0) ** 2.1 * 90.0
    harr = np.zeros((ss, ss, 4), dtype=np.uint8)
    harr[:, :, 0] = AMBER_GLOW[0]
    harr[:, :, 1] = AMBER_GLOW[1]
    harr[:, :, 2] = AMBER_GLOW[2]
    harr[:, :, 3] = np.where(dist <= 1.0, ha, 0.0).astype(np.uint8)
    im.alpha_composite(Image.fromarray(harr, mode="RGBA"))

    # Outer forged brass ring + inner dark stone medallion
    r_outer = R * 0.90
    r_bevel = R * 0.84
    r_inner = R * 0.72
    d.ellipse([cx - r_outer, cy - r_outer, cx + r_outer, cy + r_outer], fill=INK + (255,))
    d.ellipse([cx - r_bevel, cy - r_bevel, cx + r_bevel, cy + r_bevel], fill=BRASS + (255,))
    d.arc([cx - r_bevel, cy - r_bevel, cx + r_bevel, cy + r_bevel], start=200, end=340, fill=GOLD_HI + (255,), width=max(2, int(ss * 0.012)))
    d.ellipse([cx - r_inner, cy - r_inner, cx + r_inner, cy + r_inner], fill=OBS + (255,), outline=INK + (255,), width=max(2, int(ss * 0.008)))

    # 8 small brass compass ring rivets
    riv_r = (r_bevel + r_inner) * 0.50
    for i in range(8):
        ang = math.radians(i * 45.0)
        rx = cx + math.cos(ang) * riv_r
        ry = cy + math.sin(ang) * riv_r
        rr = R * 0.032
        d.ellipse([rx - rr, ry - rr, rx + rr, ry + rr], fill=INK + (255,))
        d.ellipse([rx - rr * 0.72, ry - rr * 0.72, rx + rr * 0.72, ry + rr * 0.72], fill=GOLD_HI + (255,))

    # Heraldic recessed shield silhouette behind the star
    sw = R * 0.44
    sh_top = cy - R * 0.42
    sh_mid = cy + R * 0.06
    sh_bot = cy + R * 0.50
    shield_pts = [
        (cx - sw, sh_top),
        (cx + sw, sh_top),
        (cx + sw * 0.94, sh_mid),
        (cx + sw * 0.46, cy + R * 0.34),
        (cx, sh_bot),
        (cx - sw * 0.46, cy + R * 0.34),
        (cx - sw * 0.94, sh_mid),
    ]
    d.polygon(shield_pts, fill=DSTONE + (255,), outline=BRASS + (255,))

    # 4 minor diagonal compass points (muted warm brass)
    for i in range(4):
        ang = math.radians(45.0 + i * 90.0)
        tip = (cx + math.cos(ang) * R * 0.66, cy + math.sin(ang) * R * 0.66)
        side_l = (cx + math.cos(ang - 0.36) * R * 0.16, cy + math.sin(ang - 0.36) * R * 0.16)
        side_r = (cx + math.cos(ang + 0.36) * R * 0.16, cy + math.sin(ang + 0.36) * R * 0.16)
        d.polygon([tip, side_l, (cx, cy)], fill=GOLD + (255,))
        d.polygon([tip, side_r, (cx, cy)], fill=lerp_rgb(BRASS, INK, 0.40) + (255,))
        d.line([tip, side_l, side_r, tip], fill=INK + (255,), width=max(1, int(ss * 0.005)))

    # 4 cardinal compass needles (bold two-tone split brass/parchment, crisp silhouette at 48dp!)
    for i in range(4):
        ang = math.radians(-90.0 + i * 90.0)
        length = R * (0.94 if i == 0 else 0.88)
        tip = (cx + math.cos(ang) * length, cy + math.sin(ang) * length)
        side_l = (cx + math.cos(ang - 0.44) * R * 0.21, cy + math.sin(ang - 0.44) * R * 0.21)
        side_r = (cx + math.cos(ang + 0.44) * R * 0.21, cy + math.sin(ang + 0.44) * R * 0.21)
        d.polygon([tip, side_l, (cx, cy)], fill=(PARCH if i == 0 else GOLD_HI) + (255,))
        d.polygon([tip, side_r, (cx, cy)], fill=lerp_rgb(BRASS, INK, 0.32) + (255,))
        d.line([tip, side_l], fill=INK + (255,), width=max(2, int(ss * 0.008)))
        d.line([tip, side_r], fill=INK + (255,), width=max(2, int(ss * 0.008)))

    # Subtle 3-peak crown motif above the central boss
    cr_y = cy - R * 0.56
    cr_w = R * 0.22
    cr_pts = [
        (cx - cr_w, cr_y + R * 0.12),
        (cx - cr_w * 0.92, cr_y - R * 0.02),
        (cx - cr_w * 0.40, cr_y + R * 0.05),
        (cx, cr_y - R * 0.08),
        (cx + cr_w * 0.40, cr_y + R * 0.05),
        (cx + cr_w * 0.92, cr_y - R * 0.02),
        (cx + cr_w, cr_y + R * 0.12),
    ]
    d.polygon(cr_pts, fill=GOLD_HI + (255,), outline=INK + (255,))

    # Central lantern diamond jewel
    jew_r = R * 0.16
    jew_pts = [(cx, cy - jew_r), (cx + jew_r, cy), (cx, cy + jew_r), (cx - jew_r, cy)]
    d.polygon(jew_pts, fill=INK + (255,))
    jr2 = jew_r * 0.76
    d.polygon([(cx, cy - jr2), (cx + jr2, cy), (cx, cy + jr2), (cx - jr2, cy)], fill=PARCH + (255,))
    d.polygon([(cx, cy - jr2 * 0.55), (cx + jr2 * 0.55, cy), (cx, cy + jr2 * 0.55), (cx - jr2 * 0.55, cy)], fill=AMBER_GLOW + (255,))

    out = im.resize((size, size), Image.LANCZOS)

    # Hard circular alpha safety clip for adaptive foregrounds
    oa = np.array(out)
    yy2, xx2 = np.mgrid[0:size, 0:size].astype(np.float32)
    c2 = (size - 1) * 0.5
    max_px = c2 * max_radius_frac
    oa[:, :, 3] = np.where(np.sqrt((xx2 - c2) ** 2 + (yy2 - c2) ** 2) <= max_px, oa[:, :, 3], 0)
    return Image.fromarray(oa, mode="RGBA")


def main() -> None:
    # 1. Adaptive foreground: 432x432 transparent canvas, 100% emblem strictly inside centered 264x264 safe circle (radius <= 128px < 132px!)
    fg_432 = draw_compass_crest(432, max_radius_frac=126.0 / 215.5)
    fg_path = REPO / "assets" / "branding" / "icon_adaptive_fg.png"
    fg_432.save(fg_path, optimize=True)

    # Verify safe circle mathematically
    arr = np.array(fg_432)
    ys, xs = np.where(arr[:, :, 3] > 0)
    dists = np.sqrt((xs - 215.5) ** 2 + (ys - 215.5) ** 2)
    max_dist = float(dists.max()) if dists.size else 0.0
    assert max_dist <= 130.0, f"Adaptive FG exceeds safe circle! max_dist={max_dist:.2f}"

    # 2. Adaptive background: 432x432 full-bleed obsidian vignette (alpha=255 everywhere, zero rounded corners)
    bg_432 = make_obsidian_bg(432)
    bg_path = REPO / "assets" / "branding" / "icon_adaptive_bg.png"
    bg_432.save(bg_path, optimize=True)
    assert int(np.array(bg_432)[:, :, 3].min()) == 255, "Adaptive BG must be fully opaque!"

    # 3. Full composite icon.png (512x512) & icon_192.png (192x192)
    comp_512 = make_obsidian_bg(512)
    crest_512 = draw_compass_crest(512, max_radius_frac=0.80)
    comp_512.alpha_composite(crest_512)
    comp_512.save(REPO / "icon.png", optimize=True)

    comp_192 = comp_512.resize((192, 192), Image.LANCZOS)
    comp_192.save(REPO / "assets" / "branding" / "icon_192.png", optimize=True)

    print(f"Wrote icon.png (512x512), icon_192.png (192x192), icon_adaptive_bg.png (432x432), icon_adaptive_fg.png (432x432, max_r={max_dist:.1f}px <= 132px)")


if __name__ == "__main__":
    main()
