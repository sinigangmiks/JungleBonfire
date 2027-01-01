"""Living Realms v13.0.0 — Aetherial Glass HUD Mockup Generator (Pillow).

Renders high-fidelity 1280x720 preview PNGs using the real Inter/Cinzel TTFs,
real assets/ui/hud icons if available (else clean drawn vector placeholders),
and assets/branding/splash_bg.png darkened as backdrop.

Outputs:
  - <out_dir>/audit_v13_hud_mock.png       (full gameplay HUD + Powers Dock + Inspector)
  - <out_dir>/audit_v13_hud_menu_title.png (Menu Modal + Title Overlay side-by-side)
"""

from __future__ import annotations

import os
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT_DISPLAY = ROOT / "assets" / "fonts" / "Cinzel-Variable.ttf"
FONT_BODY = ROOT / "assets" / "fonts" / "Inter-Variable.ttf"
SPLASH_BG = ROOT / "assets" / "branding" / "splash_bg.png"
CREST_PATH = ROOT / "assets" / "ui_frames" / "emblem_crest.png"
HUD_ICON_DIR = ROOT / "assets" / "ui" / "hud"

OUT_DIR = Path(
    r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5"
)

# Aetherial Glass Design Tokens
COL_BG = (14, 16, 20, 208)           # Color(0.055, 0.062, 0.08, 0.80)
COL_BG_DEEP = (9, 11, 15, 224)       # sub-cards / recessed tracks
COL_BG_ELEV = (22, 26, 34, 218)      # elevated button / card
COL_BORDER = (255, 255, 255, 28)     # 1px subtle glass border
COL_HIGHLIGHT = (255, 255, 255, 42)  # 1px top highlight
COL_GOLD = (232, 184, 74, 255)       # #E8B84A
COL_GOLD_DIM = (232, 184, 74, 64)
COL_GOLD_GLOW = (232, 184, 74, 96)
COL_GOLD_TEXT = (255, 245, 214, 255)
COL_TEXT = (242, 244, 248, 255)
COL_MUTED = (166, 174, 188, 255)
COL_EMERALD = (74, 212, 146, 255)
COL_AMBER = (245, 178, 72, 255)
COL_CRIMSON = (242, 92, 92, 255)
COL_SKY = (104, 198, 250, 255)
COL_SHADOW = (0, 0, 0, 108)


def load_font(path: Path, size: int, weight: int | None = None) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(str(path), size)
    if weight is not None:
        try:
            f.set_variation_by_axes([weight])
        except Exception:
            pass
    return f


def make_backdrop(w: int = 1280, h: int = 720, darken: float = 0.52) -> Image.Image:
    if SPLASH_BG.exists():
        img = Image.open(SPLASH_BG).convert("RGBA")
        # cover-crop to w x h
        sr = img.width / img.height
        tr = w / h
        if sr > tr:
            nw = int(img.height * tr)
            x0 = (img.width - nw) // 2
            img = img.crop((x0, 0, x0 + nw, img.height))
        else:
            nh = int(img.width / tr)
            y0 = (img.height - nh) // 2
            img = img.crop((0, y0, img.width, y0 + nh))
        img = img.resize((w, h), Image.Resampling.LANCZOS)
        img = img.filter(ImageFilter.GaussianBlur(radius=1.2))
    else:
        img = Image.new("RGBA", (w, h), (18, 24, 30, 255))
    overlay = Image.new("RGBA", (w, h), (8, 11, 16, int(255 * darken)))
    return Image.alpha_composite(img, overlay)


def draw_glass_panel(
    canvas: Image.Image,
    box: tuple[int, int, int, int],
    radius: int = 12,
    bg: tuple[int, int, int, int] = COL_BG,
    border: tuple[int, int, int, int] = COL_BORDER,
    shadow_size: int = 10,
    top_highlight: bool = True,
    left_stripe: tuple[int, int, int, int] | None = None,
) -> None:
    x0, y0, x1, y1 = box
    pad = shadow_size + 6
    lw = (x1 - x0) + pad * 2
    lh = (y1 - y0) + pad * 2

    # Soft drop shadow layer
    if shadow_size > 0:
        sh = Image.new("RGBA", (lw, lh), (0, 0, 0, 0))
        sd = ImageDraw.Draw(sh)
        sd.rounded_rectangle(
            (pad, pad + 3, pad + (x1 - x0), pad + (y1 - y0) + 3),
            radius=radius,
            fill=COL_SHADOW,
        )
        sh = sh.filter(ImageFilter.GaussianBlur(radius=shadow_size * 0.65))
        canvas.alpha_composite(sh, (x0 - pad, y0 - pad))

    # Main flat glass panel
    layer = Image.new("RGBA", (x1 - x0 + 2, y1 - y0 + 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.rounded_rectangle((0, 0, x1 - x0, y1 - y0), radius=radius, fill=bg, outline=border, width=1)

    if top_highlight:
        d.line((radius, 1, (x1 - x0) - radius, 1), fill=COL_HIGHLIGHT, width=1)

    if left_stripe is not None:
        stripe_layer = Image.new("RGBA", (x1 - x0 + 2, y1 - y0 + 2), (0, 0, 0, 0))
        sd2 = ImageDraw.Draw(stripe_layer)
        sd2.rounded_rectangle((0, 0, 4, y1 - y0), radius=2, fill=left_stripe)
        mask = Image.new("L", (x1 - x0 + 2, y1 - y0 + 2), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, x1 - x0, y1 - y0), radius=radius, fill=255)
        layer.paste(stripe_layer, (0, 0), mask=Image.composite(stripe_layer.split()[3], Image.new("L", mask.size, 0), mask))

    canvas.alpha_composite(layer, (x0, y0))


def load_icon(name: str, size: int, tint: tuple[int, int, int, int]) -> Image.Image:
    p = HUD_ICON_DIR / f"hud_{name}.png"
    if p.exists():
        ic = Image.open(p).convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
        r, g, b, a = ic.split()
        colored = Image.new("RGBA", (size, size), tint[:3] + (255,))
        alpha = a.point(lambda v: int(v * (tint[3] / 255.0)))
        colored.putalpha(alpha)
        return colored
    # Clean vector placeholder fallback (circle/diamond/glyph)
    ic = Image.new("RGBA", (size * 2, size * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(ic)
    s = size * 2
    m = s // 5
    w = max(3, s // 14)
    if name in ("empire", "realms", "shield"):
        d.polygon([(s // 2, m), (s - m, m + 6), (s - m - 2, s // 2 + 4), (s // 2, s - m), (m + 2, s // 2 + 4), (m, m + 6)], outline=tint, width=w)
    elif name in ("city", "gold"):
        d.rectangle((m, s // 2 - 4, s - m, s - m), outline=tint, width=w)
        d.polygon([(m - 2, s // 2 - 4), (s // 2, m), (s - m + 2, s // 2 - 4)], outline=tint, width=w)
    elif name in ("pop", "heart", "bless"):
        d.ellipse((s // 2 - 8, m, s // 2 + 8, m + 16), outline=tint, width=w)
        d.arc((m + 2, s // 2 - 2, s - m - 2, s - m + 10), 180, 360, fill=tint, width=w)
    elif name in ("war", "chaos", "action"):
        d.line((m, s - m, s - m, m), fill=tint, width=w)
        d.line((s - m - 10, m, s - m, m), fill=tint, width=w)
        d.line((s - m, m, s - m, m + 10), fill=tint, width=w)
    elif name == "pause":
        d.rounded_rectangle((m + 4, m + 2, s // 2 - 4, s - m - 2), radius=2, fill=tint)
        d.rounded_rectangle((s // 2 + 4, m + 2, s - m - 4, s - m - 2), radius=2, fill=tint)
    elif name == "close":
        d.line((m + 4, m + 4, s - m - 4, s - m - 4), fill=tint, width=w)
        d.line((s - m - 4, m + 4, m + 4, s - m - 4), fill=tint, width=w)
    else:
        d.ellipse((m, m, s - m, s - m), outline=tint, width=w)
        d.ellipse((s // 2 - 3, s // 2 - 3, s // 2 + 3, s // 2 + 3), fill=tint)
    return ic.resize((size, size), Image.Resampling.LANCZOS)


def paste_icon(canvas: Image.Image, name: str, cx: int, cy: int, size: int, tint: tuple[int, int, int, int]) -> None:
    ic = load_icon(name, size, tint)
    canvas.alpha_composite(ic, (cx - size // 2, cy - size // 2))


def draw_alpha_line(
    canvas: Image.Image,
    p0: tuple[int, int],
    p1: tuple[int, int],
    color: tuple[int, int, int, int],
    width: int = 1,
) -> None:
    ov = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(ov).line((p0, p1), fill=color, width=width)
    canvas.alpha_composite(ov)


def draw_alpha_rect(
    canvas: Image.Image,
    box: tuple[int, int, int, int],
    radius: int,
    fill: tuple[int, int, int, int],
) -> None:
    x0, y0, x1, y1 = box
    ov = Image.new("RGBA", (x1 - x0 + 2, y1 - y0 + 2), (0, 0, 0, 0))
    ImageDraw.Draw(ov).rounded_rectangle((0, 0, x1 - x0, y1 - y0), radius=radius, fill=fill)
    canvas.alpha_composite(ov, (x0, y0))


def draw_gameplay_hud(base: Image.Image) -> Image.Image:
    c = base.copy()
    d = ImageDraw.Draw(c)

    f_era = load_font(FONT_DISPLAY, 15, 600)
    f_title = load_font(FONT_DISPLAY, 14, 600)
    f_sub = load_font(FONT_BODY, 11, 500)
    f_num = load_font(FONT_BODY, 13, 650)
    f_cap = load_font(FONT_BODY, 10, 500)
    f_lbl = load_font(FONT_BODY, 12, 500)
    f_semi = load_font(FONT_BODY, 12, 600)
    f_small = load_font(FONT_BODY, 10, 500)

    # 1. Top-Left Realm Card (x: 12..444, y: 10..66) -> 432x56
    draw_glass_panel(c, (12, 10, 444, 66), radius=13)
    d = ImageDraw.Draw(c)
    d.text((26, 17), "AGE OF ASCENSION", font=f_era, fill=COL_GOLD)
    # Date chip inside Realm Card
    draw_glass_panel(c, (296, 15, 434, 37), radius=8, bg=(255, 255, 255, 16), border=(255, 255, 255, 20), shadow_size=0, top_highlight=False)
    paste_icon(c, "season_spring", 310, 26, 14, COL_EMERALD)
    paste_icon(c, "weather_clear", 328, 26, 14, COL_SKY)
    d = ImageDraw.Draw(c)
    d.text((342, 19), "Y12 · Spring", font=f_sub, fill=COL_TEXT)
    # Subtle divider line
    draw_alpha_line(c, (24, 41), (432, 41), (255, 255, 255, 22), 1)
    # 4 stat chips row (evenly spaced across 416px)
    stats = [
        ("empire", "12", COL_AMBER, 30),
        ("city", "34", COL_TEXT, 128),
        ("pop", "1,480", COL_EMERALD, 226),
        ("war", "3", COL_CRIMSON, 354),
    ]
    for ic_n, val, col, sx in stats:
        paste_icon(c, ic_n, sx + 8, 53, 15, col)
        d = ImageDraw.Draw(c)
        d.text((sx + 21, 45), val, font=f_num, fill=col)

    # 2. Top-Center Speed Segmented Control (x: 514..766, y: 12..64) -> 252x52
    draw_glass_panel(c, (514, 12, 766, 64), radius=13)
    spd_labels = [None, "1×", "2×", "4×", "8×"]
    active_spd = 2  # 2x glowing gold
    bx = 520
    for i, lab in enumerate(spd_labels):
        is_act = i == active_spd
        if is_act:
            draw_glass_panel(
                c, (bx, 18, bx + 46, 58), radius=9,
                bg=(232, 184, 74, 48), border=COL_GOLD, shadow_size=4, top_highlight=True
            )
        if lab is None:
            paste_icon(c, "pause", bx + 23, 38, 18, COL_GOLD if is_act else COL_MUTED)
        else:
            d = ImageDraw.Draw(c)
            tw = d.textlength(lab, font=f_num)
            d.text((bx + 23 - tw / 2, 30), lab, font=f_num, fill=COL_GOLD_TEXT if is_act else COL_TEXT)
        bx += 49

    # 3. Top-Right Action Bar (x: 956..1268, y: 10..66) -> 312x56
    draw_glass_panel(c, (956, 10, 1268, 66), radius=13)
    actions = [
        ("action", "Action", True),
        ("camera", "Cam", False),
        ("realms", "Realms", False),
        ("powers", "Powers", False),
        ("menu", "Menu", False),
    ]
    ax = 964
    for ic_n, cap, accent in actions:
        if accent:
            draw_glass_panel(
                c, (ax, 16, ax + 56, 60), radius=10,
                bg=(232, 184, 74, 44), border=COL_GOLD, shadow_size=0, top_highlight=True
            )
        else:
            draw_glass_panel(
                c, (ax, 16, ax + 56, 60), radius=10,
                bg=(255, 255, 255, 10), border=(255, 255, 255, 16), shadow_size=0, top_highlight=False
            )
        paste_icon(c, ic_n, ax + 28, 30, 19, COL_GOLD if accent else COL_TEXT)
        d = ImageDraw.Draw(c)
        tw = d.textlength(cap, font=f_cap)
        d.text((ax + 28 - tw / 2, 43), cap, font=f_cap, fill=COL_GOLD if accent else COL_MUTED)
        ax += 60

    # 4. ArmedPill Banner (x: 490..790, y: 74..110)
    draw_glass_panel(c, (490, 74, 790, 110), radius=18, bg=(28, 22, 12, 232), border=COL_GOLD, shadow_size=6)
    paste_icon(c, "sky", 514, 92, 18, COL_GOLD)
    d = ImageDraw.Draw(c)
    d.text((532, 84), "Meteor · Tap map to cast", font=f_semi, fill=COL_GOLD_TEXT)
    paste_icon(c, "close", 770, 92, 14, COL_GOLD)

    # 5. Bottom-Left Minimap + Lens Strip (x: 12..176, y: 496..710)
    draw_glass_panel(c, (12, 496, 176, 660), radius=14, bg=COL_BG_DEEP)
    # Stylized mini world render inside frame
    mini = Image.new("RGBA", (152, 152), (18, 52, 74, 255))
    md = ImageDraw.Draw(mini)
    md.polygon([(22, 42), (76, 20), (128, 48), (138, 102), (96, 134), (44, 122), (18, 86)], fill=(64, 118, 72, 255))
    md.polygon([(44, 48), (78, 36), (102, 58), (82, 86), (48, 76)], fill=(196, 142, 62, 110))
    md.polygon([(82, 86), (126, 72), (122, 114), (88, 122)], fill=(182, 72, 72, 110))
    md.ellipse((62, 54, 68, 60), fill=COL_GOLD)
    md.ellipse((104, 88, 110, 94), fill=COL_CRIMSON)
    md.rectangle((56, 46, 98, 78), outline=(255, 240, 196, 245), width=2)
    mask = Image.new("L", (152, 152), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 151, 151), radius=10, fill=255)
    c.paste(mini, (18, 502), mask=mask)
    # Lens chips strip docked under minimap (y: 666..710)
    draw_glass_panel(c, (12, 666, 176, 710), radius=11)
    lenses = [("lens_pol", "Pol", True), ("lens_bio", "Bio", False), ("lens_war", "War", False)]
    lx = 16
    for ic_n, lab, act in lenses:
        if act:
            draw_glass_panel(c, (lx, 670, lx + 50, 706), radius=8, bg=(232, 184, 74, 46), border=COL_GOLD, shadow_size=0)
        paste_icon(c, ic_n, lx + 14, 688, 13, COL_GOLD if act else COL_MUTED)
        d = ImageDraw.Draw(c)
        d.text((lx + 24, 681), lab, font=f_small, fill=COL_GOLD_TEXT if act else COL_MUTED)
        lx += 52

    # 6. Bottom-Center Powers Dock (x: 370..910, y: 560..710) -> 540x150
    draw_glass_panel(c, (370, 560, 910, 710), radius=14)
    tabs = [("sky", "Sky", True), ("heart", "Bless", False), ("chaos", "Chaos", False)]
    tx = 382
    for ic_n, lab, act in tabs:
        if act:
            draw_glass_panel(c, (tx, 570, tx + 148, 602), radius=9, bg=(232, 184, 74, 42), border=COL_GOLD, shadow_size=0)
        else:
            draw_glass_panel(c, (tx, 570, tx + 148, 602), radius=9, bg=(255, 255, 255, 10), border=(255, 255, 255, 14), shadow_size=0, top_highlight=False)
        paste_icon(c, ic_n, tx + 52, 586, 15, COL_GOLD if act else COL_MUTED)
        d = ImageDraw.Draw(c)
        d.text((tx + 65, 579), lab, font=f_semi, fill=COL_GOLD_TEXT if act else COL_MUTED)
        tx += 156
    # Close button
    draw_glass_panel(c, (860, 570, 898, 602), radius=9, bg=(255, 255, 255, 12), border=(255, 255, 255, 18), shadow_size=0, top_highlight=False)
    paste_icon(c, "close", 879, 586, 14, COL_MUTED)

    powers = [
        ("sky", "Meteor", "AoE fire", True, COL_AMBER),
        ("weather_rain", "Bolt", "Strike", False, COL_SKY),
        ("war", "Quake", "Shake", False, COL_GOLD),
        ("weather_snow", "Storm", "Tempest", False, COL_SKY),
        ("chaos", "Tornado", "Vortex", False, COL_TEXT),
    ]
    px = 382
    for ic_n, nm, hint, armed, tint in powers:
        draw_glass_panel(
            c, (px, 612, px + 96, 698), radius=11,
            bg=(232, 184, 74, 40) if armed else COL_BG_ELEV,
            border=COL_GOLD if armed else (255, 255, 255, 18),
            shadow_size=0,
        )
        paste_icon(c, ic_n, px + 48, 638, 24, tint)
        d = ImageDraw.Draw(c)
        tw = d.textlength(nm, font=f_semi)
        d.text((px + 48 - tw / 2, 657), nm, font=f_semi, fill=COL_GOLD_TEXT if armed else COL_TEXT)
        tw2 = d.textlength(hint, font=f_small)
        d.text((px + 48 - tw2 / 2, 675), hint, font=f_small, fill=COL_MUTED)
        px += 104

    # 7. Bottom-Right Chronicle (up to 3 slim toast cards, x: 936..1268, y: 554..710)
    chronicles = [
        (COL_CRIMSON, "war", "Siege of Highspire began", 255),
        (COL_GOLD, "milestone", "Era of Sail reached", 214),
        (COL_EMERALD, "city", "Oakvale grew to City", 174),
    ]
    cy = 562
    for col, ic_n, txt, alpha in chronicles:
        bg_c = (14, 16, 20, int(alpha * 0.80))
        draw_glass_panel(c, (936, cy, 1268, cy + 42), radius=10, bg=bg_c, left_stripe=col, shadow_size=5)
        paste_icon(c, ic_n, 959, cy + 21, 16, col)
        d = ImageDraw.Draw(c)
        d.text((976, cy + 13), txt, font=f_lbl, fill=(242, 244, 248, alpha))
        cy += 50

    # 8. Inspector Side Sheet (x: 12..332, y: 78..454) — zero overlap w/ top bar & minimap!
    draw_glass_panel(c, (12, 78, 332, 454), radius=14, left_stripe=COL_SKY)
    d = ImageDraw.Draw(c)
    # Header
    draw_glass_panel(c, (24, 90, 320, 146), radius=10, bg=(104, 198, 250, 26), border=(104, 198, 250, 72), shadow_size=0)
    paste_icon(c, "empire", 46, 118, 26, COL_SKY)
    d = ImageDraw.Draw(c)
    d.text((68, 98), "AURELIAN CROWN", font=f_title, fill=COL_TEXT)
    d.text((68, 118), "Highspire · Capital · Pop 412", font=f_sub, fill=COL_MUTED)
    paste_icon(c, "close", 304, 108, 14, COL_MUTED)

    # Stability & HP bars (properly alpha-composited)
    d = ImageDraw.Draw(c)
    d.text((26, 158), "Stability", font=f_small, fill=COL_MUTED)
    d.text((288, 158), "86%", font=f_small, fill=COL_EMERALD)
    draw_alpha_rect(c, (26, 174, 318, 182), radius=4, fill=(255, 255, 255, 28))
    draw_alpha_rect(c, (26, 174, 276, 182), radius=4, fill=COL_EMERALD)

    d = ImageDraw.Draw(c)
    d.text((26, 192), "Garrison HP", font=f_small, fill=COL_MUTED)
    d.text((272, 192), "740/900", font=f_small, fill=COL_GOLD)
    draw_alpha_rect(c, (26, 208, 318, 216), radius=4, fill=(255, 255, 255, 28))
    draw_alpha_rect(c, (26, 208, 264, 216), radius=4, fill=COL_GOLD)

    # Stat grid in sub-cards (2x2)
    grid = [
        ("gold", "Gold", "1,840", COL_GOLD, 24, 230),
        ("food", "Food", "920", COL_EMERALD, 176, 230),
        ("city", "Cities", "7", COL_TEXT, 24, 286),
        ("war", "Wars", "2", COL_CRIMSON, 176, 286),
    ]
    for ic_n, lab, val, col, gx, gy in grid:
        draw_glass_panel(c, (gx, gy, gx + 144, gy + 48), radius=9, bg=COL_BG_DEEP, border=(255, 255, 255, 16), shadow_size=0, top_highlight=False)
        paste_icon(c, ic_n, gx + 20, gy + 24, 17, col)
        d = ImageDraw.Draw(c)
        d.text((gx + 36, gy + 8), lab, font=f_small, fill=COL_MUTED)
        d.text((gx + 36, gy + 23), val, font=f_num, fill=col)

    # Action row (Feast, Recruit, Peace, Bless, Follow)
    insp_acts = [
        ("feast", "Feast"),
        ("recruit", "Recruit"),
        ("peace", "Peace"),
        ("bless", "Bless"),
        ("follow", "Follow"),
    ]
    ix = 24
    for ic_n, cap in insp_acts:
        draw_glass_panel(c, (ix, 352, ix + 56, 404), radius=9, bg=COL_BG_ELEV, border=(255, 255, 255, 20), shadow_size=0)
        paste_icon(c, ic_n, ix + 28, 371, 18, COL_TEXT)
        d = ImageDraw.Draw(c)
        tw = d.textlength(cap, font=f_small)
        d.text((ix + 28 - tw / 2, 386), cap, font=f_small, fill=COL_MUTED)
        ix += 60

    # Primary follow button
    draw_glass_panel(c, (24, 412, 232, 444), radius=9, bg=(232, 184, 74, 42), border=COL_GOLD, shadow_size=0)
    d = ImageDraw.Draw(c)
    d.text((88, 421), "Follow Empire", font=f_semi, fill=COL_GOLD_TEXT)
    draw_glass_panel(c, (240, 412, 320, 444), radius=9, bg=(255, 255, 255, 12), border=(255, 255, 255, 20), shadow_size=0)
    d = ImageDraw.Draw(c)
    d.text((264, 421), "Close", font=f_semi, fill=COL_TEXT)

    return c


def draw_menu_and_title(base: Image.Image) -> Image.Image:
    w, h = 1280, 720
    # Left half: Menu Modal | Right half: Title Overlay (clean composite showcase)
    c = Image.new("RGBA", (w, h), (10, 12, 16, 255))

    left_bg = base.copy()
    # Menu Modal centered in left 640px region
    mx0, my0, mx1, my1 = 44, 170, 596, 546  # 552 x 376 (<= 380px max!)
    c.alpha_composite(left_bg.crop((0, 0, 640, h)), (0, 0))
    draw_glass_panel(c, (mx0, my0, mx1, my1), radius=16, bg=(12, 14, 18, 228))
    f_h = load_font(FONT_DISPLAY, 20, 600)
    f_sec = load_font(FONT_BODY, 11, 650)
    f_row = load_font(FONT_BODY, 13, 500)
    f_btn = load_font(FONT_BODY, 13, 600)
    d = ImageDraw.Draw(c)
    d.text((mx0 + 24, my0 + 18), "KINGDOM MENU", font=f_h, fill=COL_GOLD)
    paste_icon(c, "close", mx1 - 28, my0 + 28, 16, COL_MUTED)
    draw_alpha_line(c, (mx0 + 20, my0 + 50), (mx1 - 20, my0 + 50), (255, 255, 255, 22), 1)

    # World column
    draw_glass_panel(c, (mx0 + 20, my0 + 62, mx0 + 270, my1 - 66), radius=12, bg=COL_BG_DEEP, shadow_size=0)
    d = ImageDraw.Draw(c)
    d.text((mx0 + 34, my0 + 72), "WORLD", font=f_sec, fill=COL_GOLD)
    w_items = [
        ("world_new", "New World"),
        ("save", "Saves & Storage"),
        ("labels", "City Names: ON"),
        ("borders", "Borders: ON"),
    ]
    ry = my0 + 94
    for ic_n, lab in w_items:
        draw_glass_panel(c, (mx0 + 32, ry, mx0 + 258, ry + 42), radius=9, bg=COL_BG_ELEV, border=(255, 255, 255, 16), shadow_size=0, top_highlight=False)
        paste_icon(c, ic_n, mx0 + 52, ry + 21, 16, COL_TEXT)
        d = ImageDraw.Draw(c)
        d.text((mx0 + 68, ry + 13), lab, font=f_row, fill=COL_TEXT)
        ry += 48

    # Display & Audio column
    draw_glass_panel(c, (mx0 + 282, my0 + 62, mx1 - 20, my1 - 66), radius=12, bg=COL_BG_DEEP, shadow_size=0)
    d = ImageDraw.Draw(c)
    d.text((mx0 + 296, my0 + 72), "DISPLAY & AUDIO", font=f_sec, fill=COL_SKY)
    d_items = [
        ("daynight", "Day / Night: ON"),
        ("perf", "Perf: 60 FPS"),
        ("hud", "FPS Overlay: OFF"),
        ("audio_on", "Audio: ON"),
    ]
    ry = my0 + 94
    for ic_n, lab in d_items:
        draw_glass_panel(c, (mx0 + 294, ry, mx1 - 32, ry + 42), radius=9, bg=COL_BG_ELEV, border=(255, 255, 255, 16), shadow_size=0, top_highlight=False)
        paste_icon(c, ic_n, mx0 + 314, ry + 21, 16, COL_TEXT)
        d = ImageDraw.Draw(c)
        d.text((mx0 + 330, ry + 13), lab, font=f_row, fill=COL_TEXT)
        ry += 48

    # Footer row
    d = ImageDraw.Draw(c)
    d.text((mx0 + 24, my1 - 40), "v13.0.0", font=f_sec, fill=COL_MUTED)
    draw_glass_panel(c, (mx0 + 190, my1 - 52, mx0 + 368, my1 - 14), radius=10, bg=(255, 255, 255, 12), border=(255, 255, 255, 22), shadow_size=0)
    paste_icon(c, "update", mx0 + 212, my1 - 33, 15, COL_TEXT)
    d = ImageDraw.Draw(c)
    d.text((mx0 + 228, my1 - 41), "Check Updates", font=f_btn, fill=COL_TEXT)
    draw_glass_panel(c, (mx0 + 380, my1 - 52, mx1 - 20, my1 - 14), radius=10, bg=COL_GOLD, border=COL_GOLD, shadow_size=4)
    d = ImageDraw.Draw(c)
    d.text((mx0 + 432, my1 - 41), "Resume", font=f_btn, fill=(22, 18, 12, 255))

    # Divider between halves
    d.line((640, 0, 640, h), fill=(255, 255, 255, 36), width=2)

    # Right half: Title Overlay
    right_bg = base.copy()
    c.alpha_composite(right_bg.crop((640, 0, 1280, h)), (640, 0))
    # Bottom scrim gradient
    scrim = Image.new("RGBA", (640, 380), (0, 0, 0, 0))
    sd = ImageDraw.Draw(scrim)
    for y in range(380):
        a = int(225 * (y / 380.0) ** 1.35)
        sd.line((0, y, 640, y), fill=(8, 10, 14, a))
    c.alpha_composite(scrim, (640, h - 380))

    cx = 960
    if CREST_PATH.exists():
        crest = Image.open(CREST_PATH).convert("RGBA").resize((84, 84), Image.Resampling.LANCZOS)
        c.alpha_composite(crest, (cx - 42, 340))
    f_hero = load_font(FONT_DISPLAY, 38, 700)
    f_tag = load_font(FONT_DISPLAY, 13, 500)
    d = ImageDraw.Draw(c)
    tw = d.textlength("LIVING REALMS", font=f_hero)
    d.text((cx - tw / 2, 438), "LIVING REALMS", font=f_hero, fill=COL_GOLD)
    draw_alpha_line(c, (cx - 96, 488), (cx + 96, 488), (232, 184, 74, 150), 1)
    tw2 = d.textlength("Chronicles of a Living Continent", font=f_tag)
    d.text((cx - tw2 / 2, 498), "Chronicles of a Living Continent", font=f_tag, fill=(236, 232, 224, 230))

    # Title Buttons
    draw_glass_panel(c, (cx - 122, 540, cx + 122, 588), radius=12, bg=COL_GOLD, border=COL_GOLD, shadow_size=8)
    d = ImageDraw.Draw(c)
    tw3 = d.textlength("CONTINUE REALM", font=f_btn)
    d.text((cx - tw3 / 2, 556), "CONTINUE REALM", font=f_btn, fill=(20, 16, 10, 255))

    draw_glass_panel(c, (cx - 150, 600, cx - 8, 644), radius=10, bg=(255, 255, 255, 16), border=(255, 255, 255, 38), shadow_size=0)
    paste_icon(c, "world_new", cx - 126, 622, 15, COL_TEXT)
    d = ImageDraw.Draw(c)
    d.text((cx - 108, 614), "New World", font=f_btn, fill=COL_TEXT)

    draw_glass_panel(c, (cx + 8, 600, cx + 150, 644), radius=10, bg=(255, 255, 255, 16), border=(255, 255, 255, 38), shadow_size=0)
    paste_icon(c, "update", cx + 38, 622, 15, COL_TEXT)
    d = ImageDraw.Draw(c)
    d.text((cx + 56, 614), "Updates", font=f_btn, fill=COL_TEXT)

    d.text((1206, 690), "v13.0.0", font=f_sec, fill=(220, 218, 210, 160))

    # Labels at top
    d.text((22, 16), "MENU MODAL (552×376)", font=f_sec, fill=(255, 255, 255, 160))
    d.text((662, 16), "TITLE OVERLAY", font=f_sec, fill=(255, 255, 255, 160))
    return c


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    bg = make_backdrop(1280, 720, darken=0.45)

    p1 = OUT_DIR / "audit_v13_hud_mock.png"
    draw_gameplay_hud(bg).save(p1)
    print(f"Wrote {p1}")

    p2 = OUT_DIR / "audit_v13_hud_menu_title.png"
    draw_menu_and_title(make_backdrop(1280, 720, darken=0.36)).save(p2)
    print(f"Wrote {p2}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
