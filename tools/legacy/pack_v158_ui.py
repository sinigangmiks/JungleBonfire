#!/usr/bin/env python3
"""
Living Realms v15.8.0 - Unified Medieval 9-Slice UI Atlas Packer.

Generates a compact native-scale pixel-art UI atlas aligned to the painted splash_bg.png palette:
  assets/ui/v158_medieval_ui.png   (<= 1024x1024, lossless, nearest)
  assets/ui/v158_medieval_ui.json  (rects + fixed-corner 9-slice margins + content margins)

Slices: ornate riveted modal frame, recessed stone inset card, compact HUD strip, compact panel,
notched header ribbon, framed HP/Fury bar casings, brass divider, connected open-bottom tabs and
4-state beveled buttons (normal / hover / pressed-with-1px-sink / disabled) in Stone, Forged Gold, Crimson.

Corners are fixed-size pixels (StyleBoxTexture texture_margin_* never stretches them).
Run:  python tools/pack_v158_ui.py
"""
from __future__ import annotations

import json
import random
from pathlib import Path

from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parents[1]
OUT_PNG = REPO / "assets" / "ui" / "v158_medieval_ui.png"
OUT_JSON = REPO / "assets" / "ui" / "v158_medieval_ui.json"

# Palette aligned to splash_bg.png
OBS = (0x18, 0x1C, 0x11)
DSTONE = (0x3F, 0x3B, 0x27)
WSTONE = (0x71, 0x6D, 0x53)
BRASS = (0xB0, 0x8E, 0x62)
GOLD = (0xC6, 0xA4, 0x76)
PARCH = (0xEF, 0xE6, 0xD0)
SAND = (0xB9, 0xAC, 0x91)
INK = (0x19, 0x15, 0x0E)
CRIM = (0x7E, 0x2C, 0x28)


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def dark(c, t=0.35):
    return mix(c, INK, t)


def light(c, t=0.25):
    return mix(c, PARCH, t)


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


def new(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def noise(im: Image.Image, rect, rng: random.Random, amt=4):
    x0, y0, x1, y1 = rect
    px = im.load()
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            n = rng.randint(-amt, amt)
            px[x, y] = (max(0, min(255, r + n)), max(0, min(255, g + n)), max(0, min(255, b + n)), a)


def cut_corners(im: Image.Image, n=1):
    w, h = im.size
    px = im.load()
    for i in range(n):
        for j in range(n - i):
            for (x, y) in ((i, j), (w - 1 - i, j), (i, h - 1 - j), (w - 1 - i, h - 1 - j)):
                px[x, y] = (0, 0, 0, 0)


def rivet(d: ImageDraw.ImageDraw, x, y):
    d.rectangle([x, y, x + 2, y + 2], fill=rgba(dark(BRASS, 0.55)))
    d.rectangle([x, y, x + 1, y + 1], fill=rgba(light(GOLD, 0.35)))
    d.point((x + 1, y + 1), fill=rgba(BRASS))


def modal_frame(rng):
    w = h = 48
    im = new(w, h)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(dark(BRASS, 0.30)))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(BRASS))
    d.rectangle([3, 3, w - 4, h - 4], fill=rgba(dark(BRASS, 0.55)))
    d.rectangle([4, 4, w - 5, h - 5], fill=rgba(INK))
    d.rectangle([5, 5, w - 6, h - 6], fill=rgba(OBS, 246))
    d.rectangle([6, 6, w - 7, h - 7], outline=rgba(mix(OBS, DSTONE, 0.45), 246))
    d.line([(1, 1), (w - 2, 1)], fill=rgba(light(GOLD, 0.2)))
    d.line([(1, 1), (1, h - 2)], fill=rgba(light(GOLD, 0.2)))
    d.line([(1, h - 2), (w - 2, h - 2)], fill=rgba(dark(BRASS, 0.5)))
    d.line([(w - 2, 1), (w - 2, h - 2)], fill=rgba(dark(BRASS, 0.5)))
    noise(im, (5, 5, w - 6, h - 6), rng, 3)
    # corner brackets + rivets
    for (cx, cy, sx, sy) in ((7, 7, 1, 1), (w - 8, 7, -1, 1), (7, h - 8, 1, -1), (w - 8, h - 8, -1, -1)):
        for k in range(0, 7):
            d.point((cx + sx * k, cy), fill=rgba(GOLD))
            d.point((cx, cy + sy * k), fill=rgba(GOLD))
            d.point((cx + sx * k, cy + sy), fill=rgba(dark(BRASS, 0.5)))
            d.point((cx + sx, cy + sy * k), fill=rgba(dark(BRASS, 0.5)))
    for (rx, ry) in ((2, 2), (w - 5, 2), (2, h - 5), (w - 5, h - 5)):
        rivet(d, rx, ry)
    cut_corners(im, 2)
    return im


def inset_card(rng):
    w = h = 32
    im = new(w, h)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(mix(DSTONE, OBS, 0.55), 240))
    d.line([(1, 1), (w - 2, 1)], fill=rgba(dark(OBS, 0.4)))
    d.line([(1, 1), (1, h - 2)], fill=rgba(dark(OBS, 0.4)))
    d.line([(1, h - 2), (w - 2, h - 2)], fill=rgba(mix(WSTONE, DSTONE, 0.35)))
    d.line([(w - 2, 2), (w - 2, h - 2)], fill=rgba(mix(WSTONE, DSTONE, 0.35)))
    noise(im, (2, 2, w - 3, h - 3), rng, 3)
    cut_corners(im, 1)
    return im


def hud_strip(rng):
    w, h = 32, 24
    im = new(w, h)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(dark(BRASS, 0.35)))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(OBS, 232))
    d.line([(2, 2), (w - 3, 2)], fill=rgba(mix(BRASS, OBS, 0.45)))
    d.line([(2, h - 3), (w - 3, h - 3)], fill=rgba(dark(OBS, 0.4)))
    noise(im, (2, 2, w - 3, h - 3), rng, 2)
    cut_corners(im, 1)
    return im


def compact_panel(rng):
    w = h = 24
    im = new(w, h)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(BRASS))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(INK))
    d.rectangle([3, 3, w - 4, h - 4], fill=rgba(OBS, 236))
    d.line([(1, 1), (w - 2, 1)], fill=rgba(light(GOLD, 0.2)))
    d.line([(1, h - 2), (w - 2, h - 2)], fill=rgba(dark(BRASS, 0.45)))
    noise(im, (3, 3, w - 4, h - 4), rng, 2)
    cut_corners(im, 1)
    return im


def ribbon_header(rng):
    w, h = 96, 28
    im = new(w, h)
    d = ImageDraw.Draw(im)
    notch = 8
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(dark(BRASS, 0.35)))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(mix(DSTONE, BRASS, 0.18)))
    d.line([(2, 2), (w - 3, 2)], fill=rgba(light(GOLD, 0.15)))
    d.line([(2, h - 3), (w - 3, h - 3)], fill=rgba(dark(BRASS, 0.5)))
    noise(im, (2, 2, w - 3, h - 3), rng, 3)
    px = im.load()
    mid = h // 2
    for y in range(h):
        dist = abs(y - mid)
        cut = max(0, notch - int(dist * notch / float(mid)))  # swallowtail wedge
        for x in range(cut):
            px[x, y] = (0, 0, 0, 0)
            px[w - 1 - x, y] = (0, 0, 0, 0)
    return im


def bar_casing(rng):
    w, h = 32, 14
    im = new(w, h)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(BRASS))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(dark(BRASS, 0.6)))
    d.rectangle([3, 3, w - 4, h - 4], fill=rgba(dark(OBS, 0.35)))
    d.line([(1, 1), (w - 2, 1)], fill=rgba(light(GOLD, 0.25)))
    d.line([(1, h - 2), (w - 2, h - 2)], fill=rgba(dark(BRASS, 0.5)))
    cut_corners(im, 1)
    return im


def divider_brass():
    w, h = 96, 8
    im = new(w, h)
    d = ImageDraw.Draw(im)
    d.line([(0, 3), (w - 1, 3)], fill=rgba(dark(BRASS, 0.4)))
    d.line([(0, 4), (w - 1, 4)], fill=rgba(BRASS))
    d.line([(10, 2), (w - 11, 2)], fill=rgba(dark(BRASS, 0.7), 140))
    cx = w // 2
    for i in range(4):
        d.line([(cx - 3 + i, 4 - i), (cx + 3 - i, 4 - i)], fill=rgba(GOLD))
        d.line([(cx - 3 + i, 3 + i), (cx + 3 - i, 3 + i)], fill=rgba(GOLD if i < 3 else light(GOLD)))
    d.point((cx, 3), fill=rgba(INK))
    return im


def button_tile(base, state, rng):
    """32x28 beveled button, fixed 8px corners. pressed = whole art sinks 1px (top row empty)."""
    w, h = 32, 28
    im = new(w, h)
    d = ImageDraw.Draw(im)
    y0 = 1 if state == "pressed" else 0
    hh = h - y0
    if state == "disabled":
        fill = mix(base, OBS, 0.62)
        d.rectangle([0, y0, w - 1, h - 1], fill=rgba(INK))
        d.rectangle([1, y0 + 1, w - 2, h - 2], fill=rgba(fill))
        d.rectangle([1, y0 + 1, w - 2, h - 2], outline=rgba(mix(fill, WSTONE, 0.18)))
        noise(im, (2, y0 + 2, w - 3, h - 3), rng, 2)
        cut_corners_off(im, y0)
        return im
    hi = light(base, 0.30)
    sh = dark(base, 0.45)
    fill = base
    if state == "hover":
        fill = light(base, 0.14)
        hi = light(base, 0.42)
    if state == "pressed":
        fill = dark(base, 0.14)
        hi, sh = sh, light(base, 0.12)
    d.rectangle([0, y0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, y0 + 1, w - 2, h - 2], fill=rgba(fill))
    d.line([(1, y0 + 1), (w - 2, y0 + 1)], fill=rgba(hi))
    d.line([(1, y0 + 1), (1, h - 2)], fill=rgba(hi))
    d.line([(1, h - 2), (w - 2, h - 2)], fill=rgba(sh))
    d.line([(w - 2, y0 + 1), (w - 2, h - 2)], fill=rgba(sh))
    # soft lower-half shading band
    d.rectangle([2, y0 + 2 + (hh - 6) // 2, w - 3, h - 3], fill=rgba(mix(fill, sh, 0.18)))
    d.line([(2, y0 + 2), (w - 3, y0 + 2)], fill=rgba(mix(fill, hi, 0.5)))
    noise(im, (2, y0 + 2, w - 3, h - 3), rng, 2)
    cut_corners_off(im, y0)
    return im


def cut_corners_off(im, y0):
    w, h = im.size
    px = im.load()
    for (x, y) in ((0, y0), (w - 1, y0), (0, h - 1), (w - 1, h - 1)):
        px[x, y] = (0, 0, 0, 0)


def tab_tile(active, hover, rng):
    """32x30. Active = connected open-bottom tab sharing the panel fill; inactive = stone tab with bottom edge."""
    w, h = 32, 30
    im = new(w, h)
    d = ImageDraw.Draw(im)
    if active:
        panel_fill = mix(DSTONE, OBS, 0.40)
        d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
        d.rectangle([1, 1, w - 2, h - 1], fill=rgba(BRASS))
        d.rectangle([2, 2, w - 3, h - 1], fill=rgba(panel_fill))
        d.line([(1, 1), (w - 2, 1)], fill=rgba(light(GOLD, 0.25)))
        d.rectangle([2, 3, w - 3, h - 1], fill=rgba(panel_fill))
        d.line([(0, h - 1), (0, h - 1)], fill=(0, 0, 0, 0))
        # open bottom: clear border columns at the very bottom rows
        for y in range(h - 3, h):
            d.point((0, y), fill=rgba(INK))
            d.point((w - 1, y), fill=rgba(INK))
            d.point((1, y), fill=rgba(BRASS))
            d.point((w - 2, y), fill=rgba(BRASS))
    else:
        base = mix(DSTONE, WSTONE, 0.35 if hover else 0.12)
        d.rectangle([0, 3, w - 1, h - 1], fill=rgba(INK))
        d.rectangle([1, 4, w - 2, h - 2], fill=rgba(base))
        d.line([(1, 4), (w - 2, 4)], fill=rgba(light(base, 0.3)))
        d.line([(0, h - 1), (w - 1, h - 1)], fill=rgba(BRASS))
        d.line([(1, h - 2), (w - 2, h - 2)], fill=rgba(dark(base, 0.4)))
    noise(im, (2, 4, w - 3, h - 3), rng, 2)
    px = im.load()
    for (x, y) in ((0, 0 if active else 3), (w - 1, 0 if active else 3)):
        px[x, y] = (0, 0, 0, 0)
    return im


# key -> (image, margin[l,t,r,b], content[l,t,r,b])
def build_slices():
    rng = random.Random(158)
    s = {}
    s["modal_frame"] = (modal_frame(rng), (14, 14, 14, 14), (14, 12, 14, 12))
    s["inset_card"] = (inset_card(rng), (6, 6, 6, 6), (10, 8, 10, 8))
    s["hud_strip"] = (hud_strip(rng), (6, 6, 6, 6), (8, 3, 8, 3))
    s["panel_compact"] = (compact_panel(rng), (5, 5, 5, 5), (6, 3, 6, 3))
    s["ribbon_header"] = (ribbon_header(rng), (14, 8, 14, 8), (18, 4, 18, 4))
    s["bar_casing"] = (bar_casing(rng), (4, 4, 4, 4), (3, 3, 3, 3))
    for var, base in (("stone", WSTONE), ("gold", BRASS), ("crimson", CRIM)):
        if var == "stone":
            base = mix(DSTONE, WSTONE, 0.42)
        if var == "gold":
            base = mix(BRASS, GOLD, 0.45)
        for st in ("normal", "hover", "pressed", "disabled"):
            cm_top = 7 if st == "pressed" else 6
            cm_bot = 5 if st == "pressed" else 6
            s[f"btn_{var}_{st}"] = (button_tile(base, st, rng), (8, 8, 8, 8), (12, cm_top, 12, cm_bot))
    s["tab_active"] = (tab_tile(True, False, rng), (8, 9, 8, 6), (12, 7, 12, 5))
    s["tab_inactive"] = (tab_tile(False, False, rng), (8, 9, 8, 6), (12, 6, 12, 6))
    s["tab_hover"] = (tab_tile(False, True, rng), (8, 9, 8, 6), (12, 6, 12, 6))
    s["divider_brass"] = (divider_brass(), (0, 0, 0, 0), (0, 0, 0, 0))
    return s


def pack(slices, size=256, pad=2):
    order = sorted(slices.items(), key=lambda kv: (-kv[1][0].height, -kv[1][0].width, kv[0]))
    atlas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rects = {}
    x = y = pad
    row_h = 0
    for key, (im, margin, content) in order:
        w, h = im.size
        if x + w + pad > size:
            x = pad
            y += row_h + pad * 2
            row_h = 0
        if y + h + pad > size:
            raise SystemExit("atlas too small for " + key)
        atlas.alpha_composite(im, (x, y))
        # 1px edge extrusion (replicate border pixels) to prevent bleed at any zoom
        px = atlas.load()
        for xx in range(x, x + w):
            px[xx, y - 1] = px[xx, y]
            px[xx, y + h] = px[xx, y + h - 1]
        for yy in range(y - 1, y + h + 1):
            px[x - 1, yy] = px[x, yy]
            px[x + w, yy] = px[x + w - 1, yy]
        rects[key] = {"rect": [x, y, w, h], "margin": list(margin), "content": list(content)}
        x += w + pad * 2
        row_h = max(row_h, h)
    return atlas, rects


def main():
    slices = build_slices()
    atlas, rects = pack(slices)
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_PNG, optimize=True)
    OUT_JSON.write_text(
        json.dumps({"version": "15.8.0", "size": list(atlas.size), "slices": rects}, indent=1),
        encoding="utf-8",
    )
    print(f"Wrote {OUT_PNG} {atlas.size} ({OUT_PNG.stat().st_size} bytes), {len(rects)} slices")
    print(f"Wrote {OUT_JSON}")


if __name__ == "__main__":
    main()
