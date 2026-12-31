#!/usr/bin/env python3
"""
Living Realms v16.1.0 - Unified Royal Obsidian & Burnished Gold 9-Slice/3-Slice UI Atlas Packer.

Builds a crisp, lossless 512x512 atlas harmonized to splash_bg.png & splash_coliseum.png by
combining the specular gilded metallic frames in assets/ui/v14/ with matching obsidian-glass,
crimson-velvet, open-bottom tab, swallowtail ribbon, and sculpted metallic bar-casing slices.

Outputs:
  assets/ui/v161_cinematic_ui.png   (512x512 RGBA, lossless, nearest/clean corners, 1px extrusion)
  assets/ui/v161_cinematic_ui.json  (rects + fixed-corner 9-slice margins + content margins)

Run:  python tools/pack_v161_ui.py
"""
from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance

REPO = Path(__file__).resolve().parents[1]
V14 = REPO / "assets" / "ui" / "v14"
OUT_PNG = REPO / "assets" / "ui" / "v161_cinematic_ui.png"
OUT_JSON = REPO / "assets" / "ui" / "v161_cinematic_ui.json"

# Royal Obsidian & Burnished Gold palette
OBS = (0x15, 0x12, 0x10)
OBS_WARM = (0x1C, 0x17, 0x14)
ESPRESSO = (0x24, 0x1F, 0x1B)
BRONZE_DARK = (0x44, 0x3B, 0x31)
BRASS = (0xC8, 0x9B, 0x4B)
GOLD = (0xE6, 0xBE, 0x6A)
GOLD_HI = (0xF6, 0xDE, 0x9C)
PARCH = (0xF4, 0xEC, 0xE0)
INK = (0x12, 0x0E, 0x0A)
CRIMSON = (0x8E, 0x27, 0x28)
CRIMSON_HI = (0xB8, 0x3B, 0x39)
CRIMSON_SH = (0x4E, 0x14, 0x15)


def mix(a, b, t: float):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def rgba(c, a: int = 255):
    return (c[0], c[1], c[2], a)


def load_v14(name: str, size=None) -> Image.Image:
    im = Image.open(V14 / name).convert("RGBA")
    if size is not None and im.size != size:
        im = im.resize(size, Image.Resampling.LANCZOS)
    return im


def deepen_obsidian_interior(im: Image.Image, target_alpha: int = 242, interior_pad: int = 12) -> Image.Image:
    """Shift flat brownish center of v14 panels toward rich warm obsidian #151210 while keeping gilded rims."""
    out = im.copy()
    w, h = out.size
    px = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            in_core = interior_pad <= x < w - interior_pad and interior_pad <= y < h - interior_pad
            # Detect dark neutral interior pixels (low saturation & low luminance)
            mx = max(r, g, b)
            mn = min(r, g, b)
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            if in_core and lum < 75 and (mx - mn) < 28:
                nr = int(round(mix((r, g, b), OBS, 0.62)[0]))
                ng = int(round(mix((r, g, b), OBS, 0.62)[1]))
                nb = int(round(mix((r, g, b), OBS, 0.62)[2]))
                px[x, y] = (nr, ng, nb, min(a, target_alpha))
            elif lum > 110 and r >= g and g >= b:
                # Subtle warm-gold luster boost on brass corners & highlights
                nr = min(255, int(round(r * 1.04)))
                ng = min(255, int(round(g * 1.02)))
                nb = min(255, int(round(b * 0.94)))
                px[x, y] = (nr, ng, nb, a)
    return out


def recolor_to_crimson(base_gold_btn: Image.Image, brightness: float = 1.0) -> Image.Image:
    """Transform specular v14 gold button bevels into regal crimson velvet with antique-gold inner trim."""
    out = base_gold_btn.copy()
    w, h = out.size
    px = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            is_rim = x < 4 or x >= w - 4 or y < 4 or y >= h - 4
            if is_rim:
                # Keep dark outer keyline + warm antique bronze/gold rim
                if lum < 0.25:
                    px[x, y] = rgba(INK, a)
                else:
                    col = mix(BRONZE_DARK, GOLD, min(1.0, (lum - 0.22) * 1.2))
                    px[x, y] = rgba(col, a)
            else:
                if lum > 0.78 and (x == 5 or x == w - 6 or y == 5 or y == h - 6):
                    # Preserve crisp bright specular inner rim tinted warm rose-gold
                    col = mix(CRIMSON_HI, GOLD_HI, 0.55)
                else:
                    t = max(0.0, min(1.0, (lum - 0.25) / 0.58))
                    col = mix(CRIMSON_SH, CRIMSON_HI, t)
                col = tuple(max(0, min(255, int(round(c * brightness)))) for c in col)
                px[x, y] = rgba(col, a)
    return out


def make_sunk_variant(im: Image.Image, darken: float = 0.88) -> Image.Image:
    """Shift button down by 1px and subtly darken for tactile press feedback."""
    w, h = im.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shifted = ImageEnhance.Brightness(im).enhance(darken)
    out.alpha_composite(shifted.crop((0, 0, w, h - 1)), (0, 1))
    return out


def make_disabled_variant(im: Image.Image) -> Image.Image:
    """Desaturate and dim a button slice cleanly for inactive/cooldown states."""
    out = ImageEnhance.Color(im).enhance(0.18)
    out = ImageEnhance.Brightness(out).enhance(0.56)
    return out


def make_hud_glass(w: int = 48, h: int = 36, alpha: int = 216, strong_gold: bool = False) -> Image.Image:
    """Ultra-sleek translucent obsidian glass pill with razor-thin bronze-gold hairline & top sheen."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    border_col = BRASS if strong_gold else mix(BRONZE_DARK, BRASS, 0.72)
    top_sheen = GOLD if strong_gold else mix(BRASS, GOLD_HI, 0.45)

    # Outer dark keyline + metallic hairline + translucent warm-obsidian body
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK, 235))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(border_col, 240))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(OBS, alpha))
    # Subtle inner vertical depth gradient
    px = im.load()
    for y in range(2, h - 2):
        t = (y - 2) / max(1.0, float(h - 5))
        c = mix(OBS_WARM, (0x0E, 0x0B, 0x09), t)
        a_row = min(255, int(alpha + t * 14))
        for x in range(2, w - 2):
            px[x, y] = rgba(c, a_row)
    # Specular 1px top gold hairline + subtle inner bottom bevel
    d.line([(2, 1), (w - 3, 1)], fill=rgba(top_sheen, 245))
    d.line([(3, 2), (w - 4, 2)], fill=rgba(GOLD_HI, 48 if not strong_gold else 86))
    d.line([(2, h - 2), (w - 3, h - 2)], fill=rgba(mix(INK, BRONZE_DARK, 0.65), 240))
    # Micro 2px corner studs
    for (cx, cy) in ((2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)):
        px[cx, cy] = rgba(GOLD if strong_gold else BRASS, 185)
    # Clean 1px rounded outer corners
    for (cx, cy) in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        px[cx, cy] = (0, 0, 0, 0)
    return im


def make_tab_open(active: bool, hover: bool = False) -> Image.Image:
    w, h = 48, 36
    if active:
        base = load_v14("btn_tab_active_9p.png", (w, h))
        out = base.copy()
        d = ImageDraw.Draw(out)
        # Luminous gold top bar & cleanly opened bottom edge to flow into active panel
        d.line([(4, 1), (w - 5, 1)], fill=rgba(GOLD_HI, 255))
        d.line([(4, 2), (w - 5, 2)], fill=rgba(GOLD, 255))
        px = out.load()
        for y in range(h - 4, h):
            for x in range(3, w - 3):
                px[x, y] = rgba(mix(ESPRESSO, OBS, 0.45), 242)
        return out
    base_name = "btn_brass_hover_9p.png" if hover else "btn_brass_9p.png"
    base = load_v14(base_name, (w, h))
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # Sit slightly shorter (2px lower) so active tab visibly stands proud
    sub = base.resize((w, h - 2), Image.Resampling.LANCZOS)
    if not hover:
        sub = ImageEnhance.Brightness(sub).enhance(0.76)
    out.alpha_composite(sub, (0, 2))
    d = ImageDraw.Draw(out)
    d.line([(1, h - 1), (w - 2, h - 1)], fill=rgba(BRASS, 220))
    return out


def make_ribbon_header(w: int = 128, h: int = 36) -> Image.Image:
    """Gilded obsidian swallowtail ribbon header for Lobby / Victory banners."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    notch = 12
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(BRASS))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(INK))
    px = im.load()
    for y in range(3, h - 3):
        t = (y - 3) / max(1.0, float(h - 7))
        # Rich royal espresso-bronze center with subtle specular upper band
        c = mix((0x34, 0x26, 0x19), (0x1B, 0x14, 0x10), t)
        if y == 3:
            c = mix(c, GOLD_HI, 0.25)
        for x in range(3, w - 3):
            px[x, y] = rgba(c, 248)
    d.line([(2, 1), (w - 3, 1)], fill=rgba(GOLD_HI))
    d.line([(2, h - 2), (w - 3, h - 2)], fill=rgba(mix(BRASS, INK, 0.45)))
    # Crisp swallowtail cutout on left and right ends
    mid = h // 2
    for y in range(h):
        dist = abs(y - mid)
        cut = max(0, notch - int(round(dist * notch / float(mid))))
        for x in range(cut):
            px[x, y] = (0, 0, 0, 0)
            px[w - 1 - x, y] = (0, 0, 0, 0)
        if 0 < cut < w - 1:
            px[cut, y] = rgba(INK)
            px[w - 1 - cut, y] = rgba(INK)
            if cut + 1 < w - 2:
                px[cut + 1, y] = rgba(BRASS)
                px[w - 2 - cut, y] = rgba(BRASS)
    return im


def make_bar_casing(w: int = 40, h: int = 18) -> Image.Image:
    """Forged obsidian-and-brass 3-slice metallic HP/Fury bar bezel."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], fill=rgba(INK))
    d.rectangle([1, 1, w - 2, h - 2], fill=rgba(BRASS))
    d.rectangle([2, 2, w - 3, h - 3], fill=rgba(mix(BRASS, INK, 0.62)))
    d.rectangle([3, 3, w - 4, h - 4], fill=rgba((0x0C, 0x09, 0x07), 245))
    d.line([(1, 1), (w - 2, 1)], fill=rgba(GOLD_HI))
    d.line([(1, h - 2), (w - 2, h - 2)], fill=rgba(mix(BRASS, INK, 0.50)))
    # Inner top recess shadow for crisp 3D depth
    d.line([(3, 3), (w - 4, 3)], fill=rgba((0x05, 0x04, 0x03), 255))
    px = im.load()
    for (cx, cy) in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        px[cx, cy] = (0, 0, 0, 0)
    return im


def build_slices():
    s = {}

    # Modal Frame (96x96 sourced from rich gilded v14/frame_panel_9p.png)
    mf = deepen_obsidian_interior(load_v14("frame_panel_9p.png"), target_alpha=244, interior_pad=14)
    s["modal_frame"] = (mf, (22, 22, 22, 22), (16, 14, 16, 14))

    # Inset Card (64x64 sourced from v14/frame_subcard_9p.png)
    ic = deepen_obsidian_interior(load_v14("frame_subcard_9p.png"), target_alpha=236, interior_pad=8)
    s["inset_card"] = (ic, (12, 12, 12, 12), (12, 10, 12, 10))

    # Breathable HUD Glass & Strips
    s["hud_glass"] = (make_hud_glass(48, 36, alpha=216, strong_gold=False), (8, 8, 8, 8), (10, 5, 10, 5))
    s["hud_strip"] = (make_hud_glass(48, 32, alpha=228, strong_gold=True), (8, 8, 8, 8), (10, 4, 10, 4))
    s["panel_compact"] = (make_hud_glass(32, 26, alpha=232, strong_gold=False), (6, 6, 6, 6), (8, 3, 8, 3))

    # Swallowtail Header Ribbon & Metallic Bar Casing
    s["ribbon_header"] = (make_ribbon_header(128, 36), (20, 8, 20, 8), (22, 5, 22, 5))
    s["bar_casing"] = (make_bar_casing(40, 18), (5, 5, 5, 5), (3, 3, 3, 3))

    # Stone / Bronze Buttons (sourced from v14/btn_brass_9p.png)
    st_n = deepen_obsidian_interior(load_v14("btn_brass_9p.png", (48, 36)), target_alpha=246, interior_pad=8)
    st_h = deepen_obsidian_interior(load_v14("btn_brass_hover_9p.png", (48, 36)), target_alpha=250, interior_pad=8)
    st_h = ImageEnhance.Brightness(st_h).enhance(1.16)
    st_p = deepen_obsidian_interior(load_v14("btn_pressed_9p.png", (48, 36)), target_alpha=252, interior_pad=8)
    st_p = make_sunk_variant(st_p, 0.96)
    st_d = make_disabled_variant(st_n)
    s["btn_stone_normal"] = (st_n, (11, 10, 11, 10), (12, 6, 12, 6))
    s["btn_stone_hover"] = (st_h, (11, 10, 11, 10), (12, 6, 12, 6))
    s["btn_stone_pressed"] = (st_p, (11, 10, 11, 10), (12, 7, 12, 5))
    s["btn_stone_disabled"] = (st_d, (11, 10, 11, 10), (12, 6, 12, 6))

    # Royal Gold CTA Buttons (sourced from v14/btn_royal_gold_9p.png)
    gd_n = load_v14("btn_royal_gold_9p.png", (48, 36))
    gd_h = ImageEnhance.Brightness(gd_n).enhance(1.14)
    gd_p = make_sunk_variant(gd_n, 0.86)
    gd_d = make_disabled_variant(gd_n)
    s["btn_gold_normal"] = (gd_n, (11, 10, 11, 10), (14, 6, 14, 6))
    s["btn_gold_hover"] = (gd_h, (11, 10, 11, 10), (14, 6, 14, 6))
    s["btn_gold_pressed"] = (gd_p, (11, 10, 11, 10), (14, 7, 14, 5))
    s["btn_gold_disabled"] = (gd_d, (11, 10, 11, 10), (14, 6, 14, 6))

    # Royal Crimson Destructive / Lethal Buttons
    cr_n = recolor_to_crimson(gd_n, 1.0)
    cr_h = recolor_to_crimson(gd_n, 1.18)
    cr_p = make_sunk_variant(cr_n, 0.86)
    cr_d = make_disabled_variant(cr_n)
    s["btn_crimson_normal"] = (cr_n, (11, 10, 11, 10), (12, 6, 12, 6))
    s["btn_crimson_hover"] = (cr_h, (11, 10, 11, 10), (12, 6, 12, 6))
    s["btn_crimson_pressed"] = (cr_p, (11, 10, 11, 10), (12, 7, 12, 5))
    s["btn_crimson_disabled"] = (cr_d, (11, 10, 11, 10), (12, 6, 12, 6))

    # Connected Open-Bottom Tabs
    s["tab_active"] = (make_tab_open(True, False), (10, 10, 10, 6), (12, 7, 12, 5))
    s["tab_inactive"] = (make_tab_open(False, False), (10, 10, 10, 6), (12, 6, 12, 6))
    s["tab_hover"] = (make_tab_open(False, True), (10, 10, 10, 6), (12, 6, 12, 6))

    # Ornate tapered brass divider (from v14/divider_ornate.png)
    s["divider_brass"] = (load_v14("divider_ornate.png", (192, 12)), (0, 0, 0, 0), (0, 0, 0, 0))
    return s


def pack(slices, size: int = 512, pad: int = 3):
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
            raise SystemExit(f"Atlas {size}x{size} too small for slice '{key}'")
        atlas.alpha_composite(im, (x, y))
        # 1px edge extrusion so zero seam bleeding occurs at any scale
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
    # Trim unused bottom height to keep atlas compact (power-of-two height >= 256)
    used_h = y + row_h + pad
    final_h = 256 if used_h <= 256 else 512
    if final_h < size:
        atlas = atlas.crop((0, 0, size, final_h))
    return atlas, rects


def main() -> None:
    slices = build_slices()
    atlas, rects = pack(slices, size=512, pad=3)
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_PNG, optimize=True)
    OUT_JSON.write_text(
        json.dumps({"version": "16.1.0", "size": list(atlas.size), "slices": rects}, indent=1),
        encoding="utf-8",
    )
    print(f"Wrote {OUT_PNG} {atlas.size} ({OUT_PNG.stat().st_size} bytes), {len(rects)} slices")
    print(f"Wrote {OUT_JSON}")


if __name__ == "__main__":
    main()
