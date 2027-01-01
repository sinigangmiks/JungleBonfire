"""Living Realms v14.0.0 — Royal Cartographer's Atlas UI Asset Baker & Mockup Renderer.

Generates cohesive, rich, painted-fantasy 9-patch frames, antique-brass minimap bezel,
ornate gold dividers, 45 full-color painted miniature HUD icons, and 10 distinct painted
weapon icons (all supersampled 4x via Pillow and downsampled with LANCZOS for razor-sharp
rendering across 1280x720, 16:10, and 20:9 displays).

Also renders:
  - audit_v14_weapons_icons.png (visual sheet of all icons, 10 weapons, and 9-patch frames)
  - audit_v14_hud_mockup.png    (exact 1280x720 gameplay HUD + Character Card + PowersDock preview)
"""

from __future__ import annotations

import math
import pathlib
import random
from typing import Callable

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire")
OUT_DIR = ROOT / "assets" / "ui" / "v14"
ART_DIR = pathlib.Path(r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5")
SPLASH_PATH = ROOT / "assets" / "branding" / "splash_bg.png"
FONT_DISPLAY = ROOT / "assets" / "fonts" / "Cinzel-Variable.ttf"
FONT_BODY = ROOT / "assets" / "fonts" / "Inter-Variable.ttf"


# -----------------------------------------------------------------------------
# Palette — Warm Forged Espresso-Oak, Antique Brushed Gold, Vellum & Enamel
# -----------------------------------------------------------------------------
OAK_TOP = (38, 28, 21)
OAK_BOT = (19, 14, 11)
OAK_DEEP = (15, 11, 8)
OAK_CARD_TOP = (32, 24, 18)
OAK_CARD_BOT = (20, 15, 12)

GOLD_BRIGHT = (248, 212, 122)
GOLD_MID = (208, 156, 62)
GOLD_DARK = (118, 82, 26)
BRONZE_MID = (138, 102, 54)
BRONZE_DARK = (74, 52, 26)
INK = (12, 8, 6)
VELLUM_TXT = (246, 236, 210)
MUTED_TXT = (178, 160, 132)


def lerp_rgb(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(a[0] + (b[0] - a[0]) * t)),
        int(round(a[1] + (b[1] - a[1]) * t)),
        int(round(a[2] + (b[2] - a[2]) * t)),
    )


def add_grain(img: Image.Image, strength: int = 4, seed: int = 7) -> Image.Image:
    rng = random.Random(seed)
    px = img.load()
    w, h = img.size
    for y in range(h):
        # subtle horizontal wood/leather streak
        streak = rng.randint(-strength // 2, strength // 2)
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            n = streak + rng.randint(-strength // 2, strength // 2)
            px[x, y] = (
                max(0, min(255, r + n)),
                max(0, min(255, g + n)),
                max(0, min(255, b + n)),
                a,
            )
    return img


def make_bevel_9p(
    w: int,
    h: int,
    radius: int,
    fill_top: tuple[int, int, int],
    fill_bot: tuple[int, int, int],
    fill_alpha: int,
    rim_hi: tuple[int, int, int],
    rim_mid: tuple[int, int, int],
    rim_lo: tuple[int, int, int],
    outer_w: int = 3,
    inner_line: tuple[int, int, int, int] | None = None,
    rivets: bool = True,
    corner_flourish: bool = False,
    top_sheen: int = 24,
    grain: int = 4,
    seed: int = 11,
) -> Image.Image:
    """Create a 2x-supersampled crisp beveled 9-patch RGBA texture."""
    ss = 2
    W, H = w * ss, h * ss
    R = radius * ss
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Outer dark ink edge
    d.rounded_rectangle([0, 0, W - 1, H - 1], radius=R, fill=(INK[0], INK[1], INK[2], 245))

    # Metallic outer rim gradient
    rim_img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rm = ImageDraw.Draw(rim_img)
    pad = ss
    for y in range(pad, H - pad):
        t = (y - pad) / max(1, (H - 2 * pad - 1))
        if t < 0.45:
            c = lerp_rgb(rim_hi, rim_mid, t / 0.45)
        else:
            c = lerp_rgb(rim_mid, rim_lo, (t - 0.45) / 0.55)
        rm.line([(pad, y), (W - pad - 1, y)], fill=(*c, 255))
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).rounded_rectangle([pad, pad, W - pad - 1, H - pad - 1], radius=max(1, R - pad), fill=255)
    img.paste(rim_img, (0, 0), mask)

    # Inner dark groove separating brass rim from oak fill
    in_pad = pad + outer_w * ss
    d.rounded_rectangle([in_pad - ss, in_pad - ss, W - in_pad + ss - 1, H - in_pad + ss - 1],
                        radius=max(1, R - in_pad + ss), fill=(INK[0], INK[1], INK[2], 235))

    # Core vertical gradient fill
    core = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    cd = ImageDraw.Draw(core)
    for y in range(in_pad, H - in_pad):
        t = (y - in_pad) / max(1, (H - 2 * in_pad - 1))
        c = lerp_rgb(fill_top, fill_bot, t)
        a = fill_alpha
        if top_sheen > 0 and t < 0.28:
            sh = (1.0 - t / 0.28)
            c = (min(255, int(c[0] + top_sheen * sh)),
                 min(255, int(c[1] + top_sheen * 0.85 * sh)),
                 min(255, int(c[2] + top_sheen * 0.55 * sh)))
        cd.line([(in_pad, y), (W - in_pad - 1, y)], fill=(*c, a))
    if grain > 0:
        core = add_grain(core, grain, seed)
    cmask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(cmask).rounded_rectangle([in_pad, in_pad, W - in_pad - 1, H - in_pad - 1],
                                            radius=max(1, R - in_pad), fill=255)
    img.paste(core, (0, 0), cmask)

    # Subtle inner recessed highlight hairline
    if inner_line is not None:
        il = in_pad + 3 * ss
        d.rounded_rectangle([il, il, W - il - 1, H - il - 1], radius=max(1, R - il),
                            outline=inner_line, width=ss)

    # Top bevel specular glint line
    d.line([(R, pad + ss // 2), (W - R, pad + ss // 2)], fill=(255, 240, 194, 150), width=ss)

    # Ornate corner diamond studs / clasps
    if rivets:
        off = pad + (outer_w * ss) // 2 + ss
        if corner_flourish:
            for (cx, cy, sx, sy) in [(off, off, 1, 1), (W - off - 1, off, -1, 1),
                                     (off, H - off - 1, 1, -1), (W - off - 1, H - off - 1, -1, -1)]:
                arm = 11 * ss
                # L-bracket gold corner plate
                d.polygon([
                    (cx - sx * 2, cy - sy * 2),
                    (cx + sx * arm, cy - sy * 2),
                    (cx + sx * (arm - 3 * ss), cy + sy * 4 * ss),
                    (cx + sx * 4 * ss, cy + sy * 4 * ss),
                    (cx + sx * 4 * ss, cy + sy * (arm - 3 * ss)),
                    (cx - sx * 2, cy + sy * arm),
                ], fill=(*GOLD_MID, 255), outline=(*INK, 230))
                d.ellipse([cx + sx * 1 * ss - 3 * ss, cy + sy * 1 * ss - 3 * ss,
                           cx + sx * 1 * ss + 3 * ss, cy + sy * 1 * ss + 3 * ss],
                          fill=(*GOLD_BRIGHT, 255), outline=(*GOLD_DARK, 255))
        else:
            r_sz = 2 * ss + 1
            for (cx, cy) in [(off + ss, off + ss), (W - off - ss - 1, off + ss),
                             (off + ss, H - off - ss - 1), (W - off - ss - 1, H - off - ss - 1)]:
                d.polygon([(cx, cy - r_sz), (cx + r_sz, cy), (cx, cy + r_sz), (cx - r_sz, cy)],
                          fill=(*GOLD_BRIGHT, 255), outline=(*GOLD_DARK, 255))

    return img.resize((w, h), Image.Resampling.LANCZOS)


def make_minimap_bezel(sz: int = 180) -> Image.Image:
    ss = 2
    S = sz * ss
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pad_out = 10 * ss
    # Drop shadow outer halo
    d.rounded_rectangle([pad_out - 2 * ss, pad_out - 1 * ss, S - pad_out + 2 * ss, S - pad_out + 4 * ss],
                        radius=14 * ss, fill=(6, 4, 2, 130))
    # Main beveled brass & dark-oak frame
    frame = make_bevel_9p(sz - 12, sz - 12, 10, (24, 18, 13), (10, 8, 6), 255,
                          GOLD_BRIGHT, GOLD_MID, GOLD_DARK, outer_w=4,
                          inner_line=(198, 152, 68, 110), rivets=True, corner_flourish=True,
                          top_sheen=12, grain=2, seed=42)
    img.alpha_composite(frame.resize((frame.width * ss, frame.height * ss), Image.Resampling.LANCZOS), (6 * ss, 6 * ss))
    # Cut transparent viewport interior so map renders underneath (or draw above in MinimapWidget)
    inner = 16 * ss
    cut = Image.new("L", (S, S), 255)
    ImageDraw.Draw(cut).rounded_rectangle([inner, inner, S - inner, S - inner], radius=4 * ss, fill=0)
    r, g, b, a = img.split()
    a = Image.frombytes("L", (S, S), bytes(min(av, cv) for av, cv in zip(a.tobytes(), cut.tobytes())))
    # No numpy needed — Pillow paste alpha directly!
    img = Image.merge("RGBA", (r, g, b, a))
    d = ImageDraw.Draw(img)
    # Inner dark ink lip around map cutout
    d.rounded_rectangle([inner - ss, inner - ss, S - inner + ss, S - inner + ss],
                        radius=5 * ss, outline=(*INK, 240), width=2 * ss)
    # Cardinal brass pointers (N, E, S, W)
    mid = S // 2
    # N diamond crest (slightly taller crimson-gold tip!)
    d.polygon([(mid, 1 * ss), (mid + 7 * ss, 11 * ss), (mid, 15 * ss), (mid - 7 * ss, 11 * ss)],
              fill=(*GOLD_BRIGHT, 255), outline=(*INK, 240))
    d.polygon([(mid, 4 * ss), (mid + 3 * ss, 10 * ss), (mid, 12 * ss), (mid - 3 * ss, 10 * ss)],
              fill=(196, 56, 48, 255))
    # S/E/W brass pips
    d.polygon([(mid, S - 2 * ss), (mid + 5 * ss, S - 10 * ss), (mid, S - 13 * ss), (mid - 5 * ss, S - 10 * ss)],
              fill=(*GOLD_MID, 255), outline=(*INK, 240))
    d.polygon([(2 * ss, mid), (10 * ss, mid - 5 * ss), (13 * ss, mid), (10 * ss, mid + 5 * ss)],
              fill=(*GOLD_MID, 255), outline=(*INK, 240))
    d.polygon([(S - 2 * ss, mid), (S - 10 * ss, mid - 5 * ss), (S - 13 * ss, mid), (S - 10 * ss, mid + 5 * ss)],
              fill=(*GOLD_MID, 255), outline=(*INK, 240))
    return img.resize((sz, sz), Image.Resampling.LANCZOS)


def make_divider(w: int = 256, h: int = 16) -> Image.Image:
    ss = 2
    W, H = w * ss, h * ss
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cy = H // 2
    # Fading gold line left and right
    for x in range(W):
        dist = abs(x - W // 2) / (W * 0.5)
        if dist < 0.08 or dist > 0.96:
            continue
        a = int(225 * (1.0 - max(0.0, (dist - 0.12) / 0.84) ** 1.4))
        d.line([(x, cy - ss // 2), (x, cy + ss // 2)], fill=(*GOLD_MID, a))
        d.line([(x, cy - ss), (x, cy - ss)], fill=(*GOLD_BRIGHT, int(a * 0.75)))
    # Center compass diamond jewel
    cx = W // 2
    d.polygon([(cx, cy - 6 * ss), (cx + 12 * ss, cy), (cx, cy + 6 * ss), (cx - 12 * ss, cy)],
              fill=(*GOLD_MID, 255), outline=(*INK, 230))
    d.polygon([(cx, cy - 3 * ss), (cx + 6 * ss, cy), (cx, cy + 3 * ss), (cx - 6 * ss, cy)],
              fill=(*GOLD_BRIGHT, 255))
    return img.resize((w, h), Image.Resampling.LANCZOS)


def make_portrait_ring(sz: int = 72) -> Image.Image:
    ss = 2
    S = sz * ss
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, S - 1, S - 1], radius=10 * ss, fill=(*INK, 240))
    d.rounded_rectangle([ss, ss, S - 2 * ss, S - 2 * ss], radius=9 * ss, fill=(*GOLD_MID, 255))
    d.rounded_rectangle([4 * ss, 4 * ss, S - 5 * ss, S - 5 * ss], radius=7 * ss, fill=(24, 18, 14, 255))
    d.rounded_rectangle([5 * ss, 5 * ss, S - 6 * ss, S - 6 * ss], radius=6 * ss, outline=(*GOLD_BRIGHT, 160), width=ss)
    # Corner studs
    for cx, cy in [(6 * ss, 6 * ss), (S - 7 * ss, 6 * ss), (6 * ss, S - 7 * ss), (S - 7 * ss, S - 7 * ss)]:
        d.ellipse([cx - 2 * ss, cy - 2 * ss, cx + 2 * ss, cy + 2 * ss], fill=(*GOLD_BRIGHT, 255), outline=(*GOLD_DARK, 255))
    return img.resize((sz, sz), Image.Resampling.LANCZOS)


# -----------------------------------------------------------------------------
# Full-Color Painted Miniature Fantasy Icon Renderer (192x192 -> 48x48 LANCZOS)
# -----------------------------------------------------------------------------
def render_icon(draw_fn: Callable[[ImageDraw.ImageDraw, int], None], size: int = 48) -> Image.Image:
    S = 192
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_fn(d, S)
    # Crisp soft drop outline for legibility on both dark oak and bright gold
    alpha = img.split()[3]
    halo = alpha.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(1.4))
    bg = Image.new("RGBA", (S, S), (10, 6, 4, 220))
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(bg, (0, 4), halo)
    out.alpha_composite(img)
    return out.resize((size, size), Image.Resampling.LANCZOS)


def _poly(d: ImageDraw.ImageDraw, pts, fill, outline=(24, 15, 10, 255), w=6):
    d.polygon(pts, fill=fill)
    if outline:
        d.line(pts + [pts[0]], fill=outline, width=w, joint="curve")


def draw_crown(d, S):
    _poly(d, [(28, 134), (164, 134), (170, 64), (128, 96), (96, 42), (64, 96), (22, 64)], (242, 190, 66, 255))
    d.polygon([(34, 118), (158, 118), (162, 136), (30, 136)], fill=(192, 134, 34, 255))
    d.rectangle([30, 128, 162, 146], fill=(214, 158, 44, 255), outline=(28, 16, 8, 255), width=6)
    d.ellipse([84, 30, 108, 54], fill=(255, 232, 140, 255), outline=(28, 16, 8, 255), width=5)
    d.ellipse([14, 52, 34, 72], fill=(255, 232, 140, 255), outline=(28, 16, 8, 255), width=5)
    d.ellipse([158, 52, 178, 72], fill=(255, 232, 140, 255), outline=(28, 16, 8, 255), width=5)
    for cx, col in [(62, (64, 178, 240, 255)), (96, (226, 56, 62, 255)), (130, (62, 208, 124, 255))]:
        d.ellipse([cx - 9, 128, cx + 9, 146], fill=col, outline=(28, 16, 8, 255), width=4)


def draw_empire(d, S):
    _poly(d, [(96, 20), (164, 42), (154, 122), (96, 172), (38, 122), (28, 42)], (56, 124, 208, 255))
    _poly(d, [(96, 30), (152, 48), (144, 116), (96, 158), (48, 116), (40, 48)], (42, 92, 164, 255), outline=GOLD_BRIGHT + (255,), w=9)
    # Golden vertical cross + center diamond
    d.rectangle([86, 34, 106, 156], fill=(244, 198, 86, 255))
    d.rectangle([42, 82, 150, 102], fill=(244, 198, 86, 255))
    _poly(d, [(96, 72), (118, 92), (96, 112), (74, 92)], (220, 58, 58, 255), outline=(255, 232, 152, 255), w=5)


def draw_city(d, S):
    # Stone castle keep with terracotta roof turrets
    d.rectangle([38, 86, 154, 162], fill=(178, 164, 142, 255), outline=(26, 18, 12, 255), width=6)
    d.rectangle([78, 116, 114, 162], fill=(74, 48, 30, 255), outline=(26, 18, 12, 255), width=5)
    for tx in [32, 128]:
        d.rectangle([tx, 58, tx + 32, 162], fill=(198, 184, 160, 255), outline=(26, 18, 12, 255), width=6)
        _poly(d, [(tx - 6, 62), (tx + 16, 24), (tx + 38, 62)], (196, 72, 54, 255), w=6)
    # Center turret
    d.rectangle([74, 48, 118, 92], fill=(214, 200, 174, 255), outline=(26, 18, 12, 255), width=6)
    _poly(d, [(66, 52), (96, 16), (126, 52)], (218, 166, 52, 255), w=6)
    # Warm lit windows
    for wx, wy in [(44, 80), (140, 80), (92, 64)]:
        d.rectangle([wx - 4, wy, wx + 8, wy + 14], fill=(255, 212, 92, 255))


def draw_pop(d, S):
    # Warm hooded villager trio silhouette
    for cx, cy, sc, coat in [(54, 108, 0.78, (88, 152, 96, 255)),
                             (138, 108, 0.78, (186, 114, 62, 255)),
                             (96, 98, 1.0, (226, 176, 74, 255))]:
        r = int(24 * sc)
        # Body cloak
        _poly(d, [(cx - int(34 * sc), cy + int(56 * sc)), (cx - int(22 * sc), cy + int(10 * sc)),
                  (cx + int(22 * sc), cy + int(10 * sc)), (cx + int(34 * sc), cy + int(56 * sc))], coat, w=6)
        # Head
        d.ellipse([cx - r, cy - r - int(18 * sc), cx + r, cy + r - int(18 * sc)],
                  fill=(242, 206, 168, 255), outline=(28, 18, 12, 255), width=6)
        # Tunic highlight
        d.line([(cx - int(12 * sc), cy + int(20 * sc)), (cx + int(12 * sc), cy + int(20 * sc))],
               fill=(255, 240, 198, 170), width=5)


def draw_crossed_swords(d, S):
    for side in (-1, 1):
        cx, cy = S // 2, S // 2
        # Blade
        tip = (cx + side * 66, 24)
        base = (cx - side * 34, 124)
        perp = (side * 12, 12)
        _poly(d, [tip, (tip[0] - side * 2, tip[1] + 24), (base[0] + perp[0], base[1] + perp[1]),
                  (base[0] - perp[0], base[1] - perp[1]), (tip[0] - side * 24, tip[1] + 2)],
              (218, 226, 236, 255) if side == 1 else (188, 198, 212, 255), w=6)
        # Fuller highlight
        d.line([(cx + side * 50, 42), (cx - side * 20, 112)], fill=(255, 255, 255, 200), width=4)
        # Guard
        g1 = (cx - side * 56, 102)
        g2 = (cx - side * 12, 146)
        d.line([g1, g2], fill=(224, 172, 58, 255), width=14)
        d.line([g1, g2], fill=(28, 16, 8, 255), width=4)
        # Grip + pommel
        d.line([base, (cx - side * 62, 152)], fill=(142, 48, 42, 255), width=13)
        px_c, py_c = cx - side * 64, 154
        d.ellipse([px_c - 11, py_c - 11, px_c + 11, py_c + 11], fill=(242, 190, 66, 255), outline=(28, 16, 8, 255), width=5)


def draw_gold_coin(d, S):
    d.ellipse([26, 26, 166, 166], fill=(214, 154, 38, 255), outline=(28, 16, 8, 255), width=8)
    d.ellipse([42, 42, 150, 150], fill=(248, 208, 86, 255), outline=(146, 98, 22, 255), width=6)
    _poly(d, [(96, 56), (112, 84), (138, 96), (112, 108), (96, 136), (80, 108), (54, 96), (80, 84)],
          (255, 240, 162, 255), outline=(168, 118, 28, 255), w=4)


def draw_action_bolt(d, S):
    _poly(d, [(112, 16), (48, 104), (94, 104), (78, 176), (146, 84), (100, 84)],
          (255, 214, 72, 255), outline=(42, 22, 8, 255), w=7)
    d.polygon([(104, 36), (66, 94), (98, 94)], fill=(255, 248, 192, 220))


def draw_spyglass(d, S):
    # Brass compass / spyglass ring
    d.ellipse([28, 28, 164, 164], fill=(42, 32, 22, 255), outline=(218, 168, 66, 255), width=12)
    d.ellipse([46, 46, 146, 146], fill=(54, 112, 144, 255), outline=(28, 18, 10, 255), width=6)
    d.ellipse([60, 60, 116, 116], fill=(120, 196, 224, 190))
    d.ellipse([68, 68, 92, 92], fill=(235, 250, 255, 230))
    # Crosshair
    d.line([(96, 36), (96, 62)], fill=GOLD_BRIGHT + (255,), width=7)
    d.line([(96, 130), (96, 156)], fill=GOLD_BRIGHT + (255,), width=7)
    d.line([(36, 96), (62, 96)], fill=GOLD_BRIGHT + (255,), width=7)
    d.line([(130, 96), (156, 96)], fill=GOLD_BRIGHT + (255,), width=7)


def draw_globe(d, S):
    d.ellipse([24, 24, 168, 168], fill=(44, 114, 178, 255), outline=GOLD_BRIGHT + (255,), width=9)
    # Continents
    _poly(d, [(54, 62), (98, 48), (112, 76), (82, 108), (58, 94)], (74, 174, 92, 255), outline=None)
    _poly(d, [(112, 96), (144, 88), (150, 126), (116, 146), (104, 122)], (96, 190, 98, 255), outline=None)
    d.arc([28, 28, 164, 164], 20, 160, fill=(214, 162, 54, 220), width=6)
    d.line([(96, 24), (96, 168)], fill=(255, 236, 170, 120), width=4)
    d.ellipse([44, 42, 82, 72], fill=(176, 226, 255, 95))


def draw_powers_star(d, S):
    pts = []
    for i in range(8):
        ang = -math.pi / 2 + i * math.pi / 4
        rad = 78 if i % 2 == 0 else 28
        pts.append((96 + math.cos(ang) * rad, 96 + math.sin(ang) * rad))
    _poly(d, pts, (192, 124, 250, 255), outline=(255, 224, 120, 255), w=8)
    d.ellipse([74, 74, 118, 118], fill=(255, 238, 152, 255), outline=(124, 52, 186, 255), width=5)


def draw_gear(d, S):
    for i in range(8):
        ang = i * math.pi / 4
        cx, cy = 96 + math.cos(ang) * 60, 96 + math.sin(ang) * 60
        d.ellipse([cx - 20, cy - 20, cx + 20, cy + 20], fill=(214, 166, 72, 255), outline=(28, 16, 8, 255), width=5)
    d.ellipse([42, 42, 150, 150], fill=(228, 180, 78, 255), outline=(28, 16, 8, 255), width=7)
    d.ellipse([68, 68, 124, 124], fill=(42, 30, 20, 255), outline=(132, 92, 32, 255), width=6)


def draw_pause(d, S):
    for x in [48, 108]:
        d.rounded_rectangle([x, 32, x + 36, 160], radius=10, fill=(244, 202, 98, 255), outline=(28, 16, 8, 255), width=7)


def draw_play(d, S):
    _poly(d, [(48, 28), (156, 96), (48, 164)], (244, 202, 92, 255), w=8)


def draw_close(d, S):
    d.line([(46, 46), (146, 146)], fill=(230, 82, 74, 255), width=26)
    d.line([(146, 46), (46, 146)], fill=(230, 82, 74, 255), width=26)
    d.line([(50, 50), (142, 142)], fill=(255, 160, 142, 180), width=8)


def draw_save_tome(d, S):
    d.rounded_rectangle([38, 24, 154, 168], radius=12, fill=(138, 52, 42, 255), outline=(28, 16, 8, 255), width=7)
    d.rectangle([38, 24, 62, 168], fill=(92, 30, 24, 255), outline=(28, 16, 8, 255), width=5)
    d.ellipse([86, 76, 134, 124], fill=(238, 188, 66, 255), outline=(28, 16, 8, 255), width=5)
    d.line([(68, 46), (142, 46)], fill=(242, 208, 118, 220), width=7)
    d.line([(68, 146), (142, 146)], fill=(242, 208, 118, 220), width=7)


def draw_load_scroll(d, S):
    d.rounded_rectangle([40, 32, 152, 158], radius=12, fill=(238, 218, 174, 255), outline=(42, 28, 14, 255), width=7)
    for yy in [64, 88, 112]:
        d.line([(60, yy), (132, yy)], fill=(120, 84, 48, 255), width=7)
    _poly(d, [(96, 148), (124, 122), (108, 122), (108, 96), (84, 96), (84, 122), (68, 122)],
          (58, 174, 108, 255), w=5)


def draw_update_arrow(d, S):
    d.arc([32, 32, 160, 160], 20, 300, fill=(78, 214, 142, 255), width=22)
    _poly(d, [(124, 18), (168, 52), (120, 74)], (98, 238, 162, 255), w=6)


def draw_audio(d, S, muted=False):
    _poly(d, [(32, 74), (66, 74), (108, 38), (108, 154), (66, 118), (32, 118)],
          (224, 184, 94, 255), w=7)
    if muted:
        d.line([(122, 68), (166, 124)], fill=(232, 78, 74, 255), width=16)
        d.line([(166, 68), (122, 124)], fill=(232, 78, 74, 255), width=16)
    else:
        d.arc([94, 58, 148, 134], -55, 55, fill=(104, 212, 248, 255), width=11)
        d.arc([100, 38, 174, 154], -55, 55, fill=(104, 212, 248, 255), width=11)


def draw_heart(d, S):
    _poly(d, [(96, 162), (30, 96), (26, 62), (56, 36), (86, 46), (96, 66), (106, 46), (136, 36), (166, 62), (162, 96)],
          (224, 62, 68, 255), w=7)
    d.ellipse([48, 54, 78, 80], fill=(255, 168, 170, 200))


def draw_flame(d, S):
    _poly(d, [(96, 16), (136, 70), (156, 116), (134, 164), (96, 176), (58, 164), (36, 116), (62, 74), (82, 92)],
          (246, 112, 34, 255), w=7)
    _poly(d, [(96, 62), (122, 108), (114, 154), (96, 164), (78, 154), (70, 108)],
          (255, 224, 92, 255), outline=None)


def draw_skull(d, S):
    d.ellipse([36, 26, 156, 134], fill=(228, 222, 204, 255), outline=(28, 18, 12, 255), width=7)
    d.rounded_rectangle([62, 118, 130, 164], radius=12, fill=(214, 206, 188, 255), outline=(28, 18, 12, 255), width=6)
    for ex in [68, 124]:
        d.ellipse([ex - 16, 64, ex + 16, 98], fill=(34, 18, 20, 255))
        d.ellipse([ex - 7, 74, ex + 7, 88], fill=(138, 232, 86, 255))
    _poly(d, [(96, 94), (106, 114), (86, 114)], (34, 18, 20, 255), outline=None)
    for tx in [80, 96, 112]:
        d.line([(tx, 138), (tx, 160)], fill=(34, 18, 20, 255), width=6)


def draw_sun(d, S, rays_col=(255, 212, 74, 255)):
    for i in range(8):
        ang = i * math.pi / 4
        p1 = (96 + math.cos(ang) * 52, 96 + math.sin(ang) * 52)
        p2 = (96 + math.cos(ang) * 80, 96 + math.sin(ang) * 80)
        d.line([p1, p2], fill=rays_col, width=14)
    d.ellipse([48, 48, 144, 144], fill=(255, 214, 72, 255), outline=(146, 86, 18, 255), width=7)
    d.ellipse([64, 62, 108, 102], fill=(255, 248, 186, 210))


def draw_blossom(d, S):
    for i in range(5):
        ang = -math.pi / 2 + i * 2 * math.pi / 5
        cx, cy = 96 + math.cos(ang) * 38, 96 + math.sin(ang) * 38
        d.ellipse([cx - 30, cy - 30, cx + 30, cy + 30], fill=(248, 152, 188, 255), outline=(112, 34, 64, 255), width=5)
    d.ellipse([70, 70, 122, 122], fill=(255, 224, 96, 255), outline=(142, 86, 20, 255), width=5)


def draw_autumn_leaf(d, S):
    _poly(d, [(96, 20), (118, 62), (164, 58), (132, 98), (154, 134), (104, 126), (96, 174), (88, 126), (38, 134), (60, 98), (28, 58), (74, 62)],
          (232, 118, 42, 255), w=6)
    d.line([(96, 48), (96, 168)], fill=(255, 216, 114, 210), width=6)


def draw_snowflake(d, S):
    for i in range(6):
        ang = i * math.pi / 3
        p2 = (96 + math.cos(ang) * 76, 96 + math.sin(ang) * 76)
        d.line([(96, 96), p2], fill=(138, 220, 255, 255), width=13)
        mx, my = 96 + math.cos(ang) * 46, 96 + math.sin(ang) * 46
        for da in (-0.8, 0.8):
            d.line([(mx, my), (mx + math.cos(ang + da) * 26, my + math.sin(ang + da) * 26)],
                   fill=(206, 244, 255, 255), width=9)
    d.ellipse([78, 78, 114, 114], fill=(238, 252, 255, 255))


def draw_rain(d, S):
    for rx, ry, rr in [(66, 78, 34), (104, 66, 40), (134, 84, 30)]:
        d.ellipse([rx - rr, ry - rr, rx + rr, ry + rr], fill=(144, 168, 198, 255))
    d.rectangle([60, 80, 140, 110], fill=(144, 168, 198, 255))
    for lx in [64, 98, 132]:
        d.line([(lx, 122), (lx - 14, 164)], fill=(96, 194, 250, 255), width=11)


def draw_goblet(d, S):
    _poly(d, [(48, 32), (144, 32), (128, 96), (96, 114), (64, 96)], (244, 196, 68, 255), w=7)
    d.rectangle([86, 110, 106, 148], fill=(212, 158, 42, 255), outline=(28, 16, 8, 255), width=5)
    d.rounded_rectangle([58, 144, 134, 166], radius=8, fill=(244, 196, 68, 255), outline=(28, 16, 8, 255), width=6)
    d.ellipse([66, 36, 126, 54], fill=(192, 44, 58, 255))


def draw_helm(d, S):
    d.pieslice([34, 26, 158, 146], 180, 360, fill=(196, 208, 222, 255), outline=(24, 16, 12, 255), width=7)
    d.rectangle([38, 84, 154, 144], fill=(168, 180, 196, 255), outline=(24, 16, 12, 255), width=7)
    d.rectangle([50, 96, 142, 114], fill=(26, 18, 16, 255))
    d.rectangle([88, 96, 104, 152], fill=(218, 166, 58, 255), outline=(24, 16, 12, 255), width=4)
    # Plume crest
    _poly(d, [(86, 28), (118, 14), (138, 38), (96, 46)], (216, 58, 52, 255), w=5)


def draw_dove_peace(d, S):
    _poly(d, [(96, 24), (160, 48), (150, 120), (96, 168), (42, 120), (32, 48)], (56, 164, 116, 255), w=7)
    _poly(d, [(64, 116), (96, 62), (136, 78), (114, 104), (134, 128), (96, 126)],
          (246, 244, 232, 255), outline=(26, 54, 42, 255), w=5)


def draw_trophy(d, S):
    _poly(d, [(50, 28), (142, 28), (130, 98), (96, 118), (62, 98)], (248, 204, 72, 255), w=7)
    d.arc([24, 40, 72, 92], 90, 270, fill=(218, 162, 46, 255), width=10)
    d.arc([120, 40, 168, 92], -90, 90, fill=(218, 162, 46, 255), width=10)
    d.rectangle([86, 114, 106, 142], fill=(214, 158, 44, 255))
    d.rounded_rectangle([54, 140, 138, 168], radius=6, fill=(138, 86, 36, 255), outline=(28, 16, 8, 255), width=6)


def draw_target(d, S):
    d.ellipse([24, 24, 168, 168], fill=(224, 62, 54, 255), outline=(28, 16, 10, 255), width=7)
    d.ellipse([52, 52, 140, 140], fill=(246, 236, 210, 255))
    d.ellipse([76, 76, 116, 116], fill=(224, 62, 54, 255))
    d.ellipse([88, 88, 104, 104], fill=(255, 224, 96, 255))


def draw_food(d, S):
    for dx in [-18, 0, 18]:
        d.line([(96 + dx // 2, 164), (96 + dx, 46)], fill=(196, 148, 42, 255), width=10)
        for gy in [46, 68, 90]:
            d.ellipse([96 + dx - 12, gy - 10, 96 + dx + 12, gy + 10], fill=(248, 206, 82, 255), outline=(92, 62, 16, 255), width=4)
    d.rectangle([68, 118, 124, 134], fill=(186, 66, 48, 255), outline=(28, 16, 8, 255), width=4)


def draw_wood(d, S):
    for (x1, y1, x2, y2) in [(32, 116, 148, 72), (38, 138, 158, 94)]:
        d.line([(x1, y1), (x2, y2)], fill=(142, 86, 42, 255), width=26)
        d.ellipse([x2 - 14, y2 - 14, x2 + 14, y2 + 14], fill=(214, 168, 108, 255), outline=(54, 30, 14, 255), width=4)


def draw_stone(d, S):
    _poly(d, [(32, 128), (54, 62), (108, 42), (160, 82), (154, 148), (68, 158)],
          (148, 154, 162, 255), w=7)
    _poly(d, [(54, 62), (108, 42), (122, 92), (72, 102)], (196, 202, 208, 255), outline=None)


def draw_eye(d, S):
    _poly(d, [(20, 96), (62, 50), (130, 50), (172, 96), (130, 142), (62, 142)], (244, 236, 214, 255), w=7)
    d.ellipse([66, 66, 126, 126], fill=(56, 154, 218, 255), outline=(26, 18, 12, 255), width=5)
    d.ellipse([80, 80, 112, 112], fill=(22, 18, 24, 255))
    d.ellipse([76, 74, 92, 90], fill=(255, 255, 255, 230))


def draw_border_flag(d, S):
    d.line([(50, 26), (50, 168)], fill=(178, 134, 68, 255), width=12)
    _poly(d, [(54, 32), (158, 48), (134, 80), (158, 110), (54, 108)], (218, 72, 62, 255), outline=GOLD_BRIGHT + (255,), w=6)


def draw_sunmoon(d, S):
    d.pieslice([28, 28, 164, 164], 90, 270, fill=(252, 204, 72, 255), outline=(28, 16, 8, 255), width=7)
    d.pieslice([28, 28, 164, 164], -90, 90, fill=(104, 154, 224, 255), outline=(28, 16, 8, 255), width=7)


def draw_gauge(d, S):
    d.arc([26, 36, 166, 176], 180, 360, fill=(62, 198, 128, 255), width=18)
    d.arc([26, 36, 166, 176], 280, 360, fill=(242, 188, 62, 255), width=18)
    d.line([(96, 128), (140, 68)], fill=(232, 74, 62, 255), width=12)
    d.ellipse([80, 112, 112, 144], fill=GOLD_BRIGHT + (255,), outline=(28, 16, 8, 255), width=5)


def draw_bio(d, S):
    _poly(d, [(24, 150), (76, 56), (118, 112), (140, 82), (170, 150)], (96, 176, 98, 255), w=7)
    _poly(d, [(76, 56), (92, 80), (74, 88), (62, 78)], (242, 248, 252, 255), outline=None)


# -----------------------------------------------------------------------------
# 10 Distinct Painted Weapon Icons
# -----------------------------------------------------------------------------
def draw_wpn_sword(d, S):
    _poly(d, [(154, 24), (168, 38), (82, 128), (64, 110)], (224, 232, 242, 255), w=6)
    d.line([(148, 42), (82, 110)], fill=(255, 255, 255, 220), width=5)
    d.line([(46, 92), (100, 146)], fill=(236, 186, 66, 255), width=16)
    d.line([(68, 124), (32, 160)], fill=(128, 72, 34, 255), width=15)
    d.ellipse([18, 146, 46, 174], fill=(244, 198, 76, 255), outline=(28, 16, 8, 255), width=5)


def draw_wpn_spear(d, S):
    d.line([(30, 162), (132, 60)], fill=(154, 102, 48, 255), width=13)
    _poly(d, [(168, 24), (150, 74), (124, 68), (118, 42)], (218, 228, 238, 255), w=6)
    _poly(d, [(126, 68), (112, 106), (96, 82)], (218, 56, 52, 255), outline=None)


def draw_wpn_axe(d, S):
    # Bearded crescent steel battleaxe head
    d.line([(36, 164), (138, 42)], fill=(142, 88, 42, 255), width=15)
    d.line([(122, 60), (144, 34)], fill=(214, 224, 234, 255), width=10)
    _poly(d, [(106, 44), (154, 32), (170, 74), (156, 118), (118, 128), (124, 92), (108, 74)],
          (208, 218, 230, 255), w=6)
    # Cutout beard inner crescent + bright edge glint
    _poly(d, [(112, 72), (126, 92), (114, 112), (96, 90)], (22, 16, 12, 255), outline=None)
    d.arc([114, 36, 166, 122], -65, 85, fill=(255, 255, 255, 235), width=7)
    d.ellipse([116, 56, 130, 70], fill=(236, 186, 68, 255), outline=(28, 16, 8, 255), width=3)


def draw_wpn_hammer(d, S):
    # Heavy rectangular dwarven warhammer with gold collar bands
    d.line([(38, 164), (128, 66)], fill=(142, 88, 42, 255), width=15)
    # Angled hammer head block
    _poly(d, [(74, 58), (120, 18), (174, 72), (128, 112)], (152, 164, 178, 255), w=7)
    _poly(d, [(74, 58), (120, 18), (144, 42), (98, 82)], (210, 220, 232, 255), outline=None)
    d.line([(86, 46), (138, 98)], fill=(238, 186, 64, 255), width=10)
    d.line([(106, 28), (158, 80)], fill=(238, 186, 64, 255), width=10)


def draw_wpn_bow(d, S):
    d.arc([28, 24, 152, 168], -70, 70, fill=(168, 108, 48, 255), width=16)
    d.line([(114, 34), (114, 158)], fill=(238, 232, 214, 255), width=5)
    d.line([(40, 96), (164, 96)], fill=(214, 182, 128, 255), width=8)
    _poly(d, [(174, 96), (146, 80), (146, 112)], (218, 228, 238, 255), w=4)
    _poly(d, [(32, 96), (52, 82), (52, 110)], (220, 68, 56, 255), outline=None)


def draw_wpn_crossbow(d, S):
    d.line([(36, 146), (148, 52)], fill=(128, 78, 38, 255), width=18)
    d.arc([58, 22, 172, 134], 150, 310, fill=(198, 208, 220, 255), width=14)
    d.line([(68, 72), (126, 128)], fill=(238, 232, 214, 255), width=5)
    d.line([(86, 104), (160, 42)], fill=(242, 198, 72, 255), width=8)
    _poly(d, [(172, 32), (142, 40), (156, 58)], (242, 246, 252, 255), w=4)


def draw_wpn_dagger(d, S):
    for dx, dy in [(-18, -12), (24, 18)]:
        _poly(d, [(132 + dx, 36 + dy), (140 + dx, 68 + dy), (88 + dx, 118 + dy), (70 + dx, 100 + dy)],
              (196, 228, 238, 255), w=5)
        d.line([(56 + dx, 92 + dy), (94 + dx, 130 + dy)], fill=(214, 172, 66, 255), width=11)
        d.line([(72 + dx, 114 + dy), (48 + dx, 138 + dy)], fill=(58, 128, 92, 255), width=12)


def draw_wpn_staff(d, S):
    d.line([(44, 168), (126, 62)], fill=(126, 78, 38, 255), width=14)
    _poly(d, [(118, 42), (154, 24), (162, 62), (132, 76)], (218, 168, 54, 255), w=5)
    d.ellipse([108, 22, 164, 78], fill=(255, 118, 36, 255), outline=(255, 228, 112, 255), width=6)
    d.ellipse([122, 34, 146, 58], fill=(255, 244, 176, 255))


def draw_wpn_halberd(d, S):
    d.line([(34, 166), (138, 54)], fill=(118, 86, 58, 255), width=13)
    _poly(d, [(168, 20), (146, 66), (126, 54)], (152, 228, 255, 255), w=5)
    _poly(d, [(126, 54), (164, 74), (158, 118), (114, 92)], (118, 208, 248, 255), w=5)
    _poly(d, [(114, 66), (82, 46), (102, 40)], (188, 242, 255, 255), w=4)


def draw_wpn_claws(d, S):
    for i, off in enumerate([-26, 0, 26]):
        pts = [(48 + off, 148 - abs(off) // 3), (84 + off, 76 - abs(off) // 3),
               (138 + off // 2, 34 + i * 10), (106 + off, 94), (72 + off, 152)]
        _poly(d, pts, (128, 232, 74, 255) if i != 1 else (164, 248, 92, 255), outline=(28, 48, 18, 255), w=5)


def build_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Rich beveled 9-patch textures & accents
    frames = {
        "frame_panel_9p.png": make_bevel_9p(
            96, 96, 12, OAK_TOP, OAK_BOT, 242, GOLD_BRIGHT, GOLD_MID, GOLD_DARK,
            outer_w=3, inner_line=(218, 172, 74, 68), rivets=True, corner_flourish=True, top_sheen=20, grain=4, seed=1
        ),
        "frame_ribbon_9p.png": make_bevel_9p(
            96, 56, 10, (42, 30, 22), (20, 15, 11), 240, GOLD_BRIGHT, GOLD_MID, GOLD_DARK,
            outer_w=3, inner_line=(228, 182, 78, 56), rivets=True, corner_flourish=False, top_sheen=26, grain=3, seed=2
        ),
        "frame_subcard_9p.png": make_bevel_9p(
            64, 64, 8, (24, 18, 14), (16, 12, 9), 236, (168, 130, 68), BRONZE_MID, BRONZE_DARK,
            outer_w=2, inner_line=None, rivets=False, top_sheen=8, grain=3, seed=3
        ),
        "btn_brass_9p.png": make_bevel_9p(
            64, 48, 8, (54, 38, 26), (28, 20, 14), 248, (194, 152, 76), BRONZE_MID, BRONZE_DARK,
            outer_w=2, inner_line=(255, 228, 160, 42), rivets=False, top_sheen=22, grain=3, seed=4
        ),
        "btn_brass_hover_9p.png": make_bevel_9p(
            64, 48, 8, (76, 54, 34), (40, 28, 18), 250, GOLD_BRIGHT, GOLD_MID, BRONZE_MID,
            outer_w=2, inner_line=(255, 232, 168, 85), rivets=False, top_sheen=30, grain=2, seed=5
        ),
        "btn_royal_gold_9p.png": make_bevel_9p(
            64, 48, 8, (242, 198, 88), (176, 122, 34), 255, (255, 240, 178), (226, 172, 62), (118, 76, 18),
            outer_w=2, inner_line=(255, 246, 204, 120), rivets=False, top_sheen=34, grain=2, seed=6
        ),
        "btn_pressed_9p.png": make_bevel_9p(
            64, 48, 8, (22, 16, 12), (38, 28, 20), 250, BRONZE_MID, BRONZE_DARK, (56, 38, 20),
            outer_w=2, inner_line=None, rivets=False, top_sheen=0, grain=3, seed=7
        ),
        "btn_tab_active_9p.png": make_bevel_9p(
            64, 48, 8, (96, 62, 26), (54, 34, 16), 252, GOLD_BRIGHT, GOLD_MID, GOLD_DARK,
            outer_w=2, inner_line=(255, 224, 128, 80), rivets=False, top_sheen=26, grain=2, seed=8
        ),
        "event_scroll_9p.png": make_bevel_9p(
            64, 48, 8, (36, 27, 20), (22, 16, 12), 238, (186, 144, 72), BRONZE_MID, BRONZE_DARK,
            outer_w=2, inner_line=None, rivets=False, top_sheen=14, grain=3, seed=9
        ),
        "bezel_minimap.png": make_minimap_bezel(180),
        "divider_ornate.png": make_divider(256, 16),
        "portrait_ring.png": make_portrait_ring(72),
    }
    for name, im in frames.items():
        im.save(OUT_DIR / name)

    # 2. Full-color painted miniature fantasy HUD icons
    icons = {
        "ic_crown.png": draw_crown,
        "ic_empire.png": draw_empire,
        "ic_city.png": draw_city,
        "ic_pop.png": draw_pop,
        "ic_war.png": draw_crossed_swords,
        "ic_gold.png": draw_gold_coin,
        "ic_action.png": draw_action_bolt,
        "ic_camera.png": draw_spyglass,
        "ic_realms.png": draw_globe,
        "ic_powers.png": draw_powers_star,
        "ic_menu.png": draw_gear,
        "ic_pause.png": draw_pause,
        "ic_play.png": draw_play,
        "ic_close.png": draw_close,
        "ic_save.png": draw_save_tome,
        "ic_load.png": draw_load_scroll,
        "ic_update.png": draw_update_arrow,
        "ic_audio_on.png": lambda d, S: draw_audio(d, S, False),
        "ic_audio_off.png": lambda d, S: draw_audio(d, S, True),
        "ic_heart.png": draw_heart,
        "ic_flame.png": draw_flame,
        "ic_skull.png": draw_skull,
        "ic_season_spring.png": draw_blossom,
        "ic_season_summer.png": draw_sun,
        "ic_season_autumn.png": draw_autumn_leaf,
        "ic_season_winter.png": draw_snowflake,
        "ic_weather_clear.png": draw_sun,
        "ic_weather_rain.png": draw_rain,
        "ic_weather_snow.png": draw_snowflake,
        "ic_feast.png": draw_goblet,
        "ic_recruit.png": draw_helm,
        "ic_peace.png": draw_dove_peace,
        "ic_bless.png": draw_sun,
        "ic_chaos.png": draw_flame,
        "ic_sky.png": draw_rain,
        "ic_trophy.png": draw_trophy,
        "ic_target.png": draw_target,
        "ic_food.png": draw_food,
        "ic_wood.png": draw_wood,
        "ic_stone.png": draw_stone,
        "ic_eye.png": draw_eye,
        "ic_border.png": draw_border_flag,
        "ic_sunmoon.png": draw_sunmoon,
        "ic_gauge.png": draw_gauge,
        "ic_bio.png": draw_bio,
    }
    rendered_icons: dict[str, Image.Image] = {}
    for name, fn in icons.items():
        im = render_icon(fn, 48)
        im.save(OUT_DIR / name)
        rendered_icons[name] = im

    # 3. 10 Distinct Painted Weapon Icons
    weapons = {
        "wpn_sword.png": draw_wpn_sword,
        "wpn_spear.png": draw_wpn_spear,
        "wpn_axe.png": draw_wpn_axe,
        "wpn_hammer.png": draw_wpn_hammer,
        "wpn_bow.png": draw_wpn_bow,
        "wpn_crossbow.png": draw_wpn_crossbow,
        "wpn_dagger.png": draw_wpn_dagger,
        "wpn_staff.png": draw_wpn_staff,
        "wpn_halberd.png": draw_wpn_halberd,
        "wpn_claws.png": draw_wpn_claws,
    }
    rendered_wpns: dict[str, Image.Image] = {}
    for name, fn in weapons.items():
        im = render_icon(fn, 48)
        im.save(OUT_DIR / name)
        rendered_wpns[name] = im

    print(f"Saved {len(frames)} frames, {len(icons)} icons, {len(weapons)} weapon icons -> {OUT_DIR}")

    # 4. Contact Sheet: audit_v14_weapons_icons.png
    sheet = Image.new("RGBA", (1120, 560), (20, 15, 11, 255))
    sd = ImageDraw.Draw(sheet)
    try:
        f_hdr = ImageFont.truetype(str(FONT_DISPLAY), 22)
        f_lbl = ImageFont.truetype(str(FONT_BODY), 13)
    except Exception:
        f_hdr = ImageFont.load_default()
        f_lbl = ImageFont.load_default()
    sd.text((28, 18), "LIVING REALMS v14.0.0 — ROYAL CARTOGRAPHER WEAPONS & ICONS", fill=GOLD_BRIGHT, font=f_hdr)
    sd.text((28, 56), "10 Weapon Archetypes:", fill=VELLUM_TXT, font=f_lbl)
    x0, y0 = 28, 82
    for idx, (nm, im) in enumerate(rendered_wpns.items()):
        bx = x0 + idx * 106
        tile = frames["frame_subcard_9p.png"].resize((96, 86), Image.Resampling.LANCZOS)
        sheet.alpha_composite(tile, (bx, y0))
        sheet.alpha_composite(im, (bx + 24, y0 + 10))
        lbl = nm.replace("wpn_", "").replace(".png", "").capitalize()
        tw = sd.textlength(lbl, font=f_lbl)
        sd.text((bx + (96 - tw) / 2, y0 + 62), lbl, fill=GOLD_BRIGHT, font=f_lbl)

    sd.text((28, 190), "Full-Color Painted HUD Icons:", fill=VELLUM_TXT, font=f_lbl)
    ic_list = list(rendered_icons.items())
    for idx, (nm, im) in enumerate(ic_list):
        col = idx % 13
        row = idx // 13
        bx = 28 + col * 82
        by = 216 + row * 78
        tile = frames["frame_subcard_9p.png"].resize((74, 70), Image.Resampling.LANCZOS)
        sheet.alpha_composite(tile, (bx, by))
        sheet.alpha_composite(im.resize((40, 40), Image.Resampling.LANCZOS), (bx + 17, by + 6))
        lbl = nm.replace("ic_", "").replace(".png", "").replace("season_", "").replace("weather_", "")[:9]
        tw = sd.textlength(lbl, font=f_lbl)
        sd.text((bx + (74 - tw) / 2, by + 48), lbl, fill=MUTED_TXT, font=f_lbl)

    sheet.save(ART_DIR / "audit_v14_weapons_icons.png")

    # 5. Full 1280x720 HUD Mockup over real splash_bg.png
    render_hud_mockup(frames, rendered_icons, rendered_wpns)


def _nine_slice(img: Image.Image, target_w: int, target_h: int, m: int) -> Image.Image:
    w, h = img.size
    out = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    # corners
    out.paste(img.crop((0, 0, m, m)), (0, 0))
    out.paste(img.crop((w - m, 0, w, m)), (target_w - m, 0))
    out.paste(img.crop((0, h - m, m, h)), (0, target_h - m))
    out.paste(img.crop((w - m, h - m, w, h)), (target_w - m, target_h - m))
    # edges
    ew = max(1, target_w - 2 * m)
    eh = max(1, target_h - 2 * m)
    out.paste(img.crop((m, 0, w - m, m)).resize((ew, m), Image.Resampling.BILINEAR), (m, 0))
    out.paste(img.crop((m, h - m, w - m, h)).resize((ew, m), Image.Resampling.BILINEAR), (m, target_h - m))
    out.paste(img.crop((0, m, m, h - m)).resize((m, eh), Image.Resampling.BILINEAR), (0, m))
    out.paste(img.crop((w - m, m, w, h - m)).resize((m, eh), Image.Resampling.BILINEAR), (target_w - m, m))
    # center
    out.paste(img.crop((m, m, w - m, h - m)).resize((ew, eh), Image.Resampling.BILINEAR), (m, m))
    return out


def render_hud_mockup(frames, icons, wpns) -> None:
    if SPLASH_PATH.exists():
        bg = Image.open(SPLASH_PATH).convert("RGBA").resize((1280, 720), Image.Resampling.LANCZOS)
    else:
        bg = Image.new("RGBA", (1280, 720), (34, 48, 36, 255))
    d = ImageDraw.Draw(bg)

    try:
        f_title = ImageFont.truetype(str(FONT_DISPLAY), 16)
        f_hdr = ImageFont.truetype(str(FONT_DISPLAY), 14)
        f_sm_disp = ImageFont.truetype(str(FONT_DISPLAY), 12)
        f_num = ImageFont.truetype(str(FONT_BODY), 13)
        f_sm = ImageFont.truetype(str(FONT_BODY), 11)
        f_xs = ImageFont.truetype(str(FONT_BODY), 10)
    except Exception:
        f_title = f_hdr = f_sm_disp = f_num = f_sm = f_xs = ImageFont.load_default()

    # 1. Top-Left Royal Realm Ribbon (12, 10, 444x62)
    rib = _nine_slice(frames["frame_ribbon_9p.png"], 432, 62, 14)
    bg.alpha_composite(rib, (12, 10))
    bg.alpha_composite(icons["ic_crown.png"].resize((22, 22), Image.Resampling.LANCZOS), (26, 19))
    d.text((54, 21), "AGE OF EMPIRES", fill=GOLD_BRIGHT, font=f_hdr)
    date_tile = _nine_slice(frames["frame_subcard_9p.png"], 136, 24, 8)
    bg.alpha_composite(date_tile, (292, 18))
    bg.alpha_composite(icons["ic_season_spring.png"].resize((16, 16), Image.Resampling.LANCZOS), (300, 22))
    bg.alpha_composite(icons["ic_weather_clear.png"].resize((15, 15), Image.Resampling.LANCZOS), (319, 22))
    d.text((340, 23), "Y24 · Spring", fill=VELLUM_TXT, font=f_sm)

    stat_items = [
        ("ic_empire.png", "12", (248, 212, 122)),
        ("ic_city.png", "38", VELLUM_TXT),
        ("ic_pop.png", "1,642", (128, 228, 168)),
        ("ic_war.png", "4", (246, 114, 108)),
    ]
    for i, (ik, txt, col) in enumerate(stat_items):
        sx = 26 + i * 102
        bg.alpha_composite(icons[ik].resize((18, 18), Image.Resampling.LANCZOS), (sx, 45))
        d.text((sx + 23, 46), txt, fill=col, font=f_num)

    # 2. Top-Center Brass Chronometer Speed Control (514, 12, 252x50)
    spd_bg = _nine_slice(frames["frame_ribbon_9p.png"], 256, 52, 14)
    bg.alpha_composite(spd_bg, (512, 10))
    for i, lbl in enumerate(["||", "1×", "2×", "4×", "8×"]):
        bx = 524 + i * 47
        active = (i == 2)
        btn = _nine_slice(frames["btn_royal_gold_9p.png" if active else "btn_brass_9p.png"], 43, 36, 10)
        bg.alpha_composite(btn, (bx, 18))
        if i == 0:
            bg.alpha_composite(icons["ic_pause.png"].resize((16, 16), Image.Resampling.LANCZOS), (bx + 13, 28))
        else:
            tw = d.textlength(lbl, font=f_num)
            d.text((bx + (43 - tw) / 2, 28), lbl, fill=(32, 20, 8) if active else VELLUM_TXT, font=f_num)

    # 3. Top-Right Royal Action Bar (900, 10, 368x56)
    tr_bg = _nine_slice(frames["frame_ribbon_9p.png"], 368, 56, 14)
    bg.alpha_composite(tr_bg, (900, 10))
    tr_items = [
        ("ic_action.png", "Action", True),
        ("ic_camera.png", "Cam", False),
        ("ic_realms.png", "Realms", False),
        ("ic_powers.png", "Powers", False),
        ("ic_menu.png", "Menu", False),
    ]
    for i, (ik, lbl, act) in enumerate(tr_items):
        bx = 910 + i * 70
        btn = _nine_slice(frames["btn_royal_gold_9p.png" if act else "btn_brass_9p.png"], 66, 42, 10)
        bg.alpha_composite(btn, (bx, 17))
        bg.alpha_composite(icons[ik].resize((18, 18), Image.Resampling.LANCZOS), (bx + 24, 21))
        tw = d.textlength(lbl, font=f_xs)
        d.text((bx + (66 - tw) / 2, 41), lbl, fill=(32, 20, 8) if act else VELLUM_TXT, font=f_xs)

    # 4. Redesigned Character Inspector Card (12, 82, 316x390)
    card = _nine_slice(frames["frame_panel_9p.png"], 320, 396, 20)
    bg.alpha_composite(card, (12, 82))
    # Portrait frame + weapon badge
    bg.alpha_composite(frames["portrait_ring.png"].resize((54, 54), Image.Resampling.LANCZOS), (28, 98))
    bg.alpha_composite(icons["ic_recruit.png"].resize((38, 38), Image.Resampling.LANCZOS), (36, 106))
    d.text((92, 98), "ALDRIC IRONFOOT", fill=GOLD_BRIGHT, font=f_title)
    d.text((92, 118), "Captain · Sunward Crown", fill=MUTED_TXT, font=f_sm)
    # Weapon chip
    wchip = _nine_slice(frames["frame_subcard_9p.png"], 200, 22, 8)
    bg.alpha_composite(wchip, (92, 136))
    bg.alpha_composite(wpns["wpn_halberd.png"].resize((18, 18), Image.Resampling.LANCZOS), (97, 138))
    d.text((120, 140), "Runed Frost Halberd", fill=(166, 226, 255), font=f_xs)

    # Live Goal Banner
    goal_bar = _nine_slice(frames["btn_tab_active_9p.png"], 288, 28, 10)
    bg.alpha_composite(goal_bar, (28, 166))
    bg.alpha_composite(icons["ic_target.png"].resize((18, 18), Image.Resampling.LANCZOS), (36, 171))
    d.text((60, 173), "GOAL: RAID · Crimson Keep", fill=GOLD_BRIGHT, font=f_sm)

    # Dual enamel bars (HP & Morale)
    for bi, (lbl, val_txt, pct, col) in enumerate([
        ("HP", "184 / 210", 0.88, (74, 206, 126)),
        ("Morale", "92%", 0.92, (242, 194, 72)),
    ]):
        by = 204 + bi * 24
        d.text((30, by), lbl, fill=MUTED_TXT, font=f_xs)
        tw = d.textlength(val_txt, font=f_xs)
        d.text((314 - tw, by), val_txt, fill=VELLUM_TXT, font=f_xs)
        d.rounded_rectangle([30, by + 13, 314, by + 20], radius=3, fill=(14, 10, 8, 240), outline=(92, 70, 38, 200))
        d.rounded_rectangle([31, by + 14, 31 + int(282 * pct), by + 19], radius=2, fill=col)

    # 5 RPG Stat Medallions
    stats = [("STR", "18", (242, 134, 102)), ("AGI", "14", (128, 226, 168)),
             ("INT", "11", (134, 198, 250)), ("VIT", "17", (246, 204, 102)),
             ("MOR", "92", (218, 164, 248))]
    for i, (sl, sv, sc) in enumerate(stats):
        sx = 28 + i * 58
        st = _nine_slice(frames["frame_subcard_9p.png"], 54, 42, 8)
        bg.alpha_composite(st, (sx, 258))
        tw = d.textlength(sl, font=f_xs)
        d.text((sx + (54 - tw) / 2, 263), sl, fill=MUTED_TXT, font=f_xs)
        tw2 = d.textlength(sv, font=f_num)
        d.text((sx + (54 - tw2) / 2, 278), sv, fill=sc, font=f_num)

    # Divider + Details
    bg.alpha_composite(frames["divider_ornate.png"].resize((280, 12), Image.Resampling.LANCZOS), (32, 306))
    d.text((32, 322), "Ambition: Slay the Apex Alpha", fill=GOLD_BRIGHT, font=f_xs)
    d.text((32, 338), "Nemesis: Grok Bonecrusher (Orcs)", fill=(246, 128, 118), font=f_xs)
    d.text((32, 354), "Traits: Veteran · Stalwart · Swift", fill=VELLUM_TXT, font=f_xs)
    d.text((32, 370), "Deeds: • Crushed Gorak at Ford  • 6 Kills", fill=MUTED_TXT, font=f_xs)

    # Action Buttons
    for i, (ik, lbl) in enumerate([("ic_bless.png", "Bless"), ("ic_crown.png", "Crown"), ("ic_war.png", "War"), ("ic_flame.png", "Meteor")]):
        bx = 28 + i * 73
        btn = _nine_slice(frames["btn_brass_9p.png"], 69, 36, 9)
        bg.alpha_composite(btn, (bx, 392))
        bg.alpha_composite(icons[ik].resize((15, 15), Image.Resampling.LANCZOS), (bx + 27, 395))
        tw = d.textlength(lbl, font=f_xs)
        d.text((bx + (69 - tw) / 2, 412), lbl, fill=VELLUM_TXT, font=f_xs)

    fbtn = _nine_slice(frames["btn_royal_gold_9p.png"], 204, 34, 10)
    bg.alpha_composite(fbtn, (28, 434))
    tw = d.textlength("Follow Unit", font=f_sm)
    d.text((28 + (204 - tw) / 2, 444), "Follow Unit", fill=(32, 20, 8), font=f_sm)
    cbtn = _nine_slice(frames["btn_brass_9p.png"], 80, 34, 10)
    bg.alpha_composite(cbtn, (236, 434))
    tw = d.textlength("Close", font=f_sm)
    d.text((236 + (80 - tw) / 2, 444), "Close", fill=VELLUM_TXT, font=f_sm)

    # 5. Bottom-Left Brass Compass Minimap + Wood/Brass Lens Tabs
    # Simulated mini map inside cutout
    d.rectangle([28, 506, 174, 652], fill=(24, 68, 96, 255))
    d.polygon([(52, 548), (112, 520), (156, 560), (144, 626), (76, 636), (44, 594)], fill=(66, 128, 72, 255))
    d.polygon([(70, 560), (116, 542), (132, 588), (82, 598)], fill=(214, 168, 86, 190))
    d.rectangle([82, 564, 118, 590], outline=(255, 244, 202, 240), width=2)
    bg.alpha_composite(frames["bezel_minimap.png"].resize((176, 176), Image.Resampling.LANCZOS), (12, 492))

    lens_bg = _nine_slice(frames["frame_subcard_9p.png"], 176, 36, 8)
    bg.alpha_composite(lens_bg, (12, 672))
    for i, (ik, lbl, act) in enumerate([("ic_empire.png", "Pol", True), ("ic_bio.png", "Bio", False), ("ic_war.png", "War", False)]):
        bx = 16 + i * 57
        b = _nine_slice(frames["btn_royal_gold_9p.png" if act else "btn_brass_9p.png"], 54, 28, 8)
        bg.alpha_composite(b, (bx, 676))
        bg.alpha_composite(icons[ik].resize((14, 14), Image.Resampling.LANCZOS), (bx + 6, 683))
        d.text((bx + 24, 683), lbl, fill=(32, 20, 8) if act else VELLUM_TXT, font=f_xs)

    # 6. Bottom-Center Powers Dock
    pdock = _nine_slice(frames["frame_panel_9p.png"], 560, 144, 18)
    bg.alpha_composite(pdock, (360, 564))
    for i, (ik, lbl, act) in enumerate([("ic_sky.png", "Sky", True), ("ic_bless.png", "Bless", False), ("ic_chaos.png", "Chaos", False)]):
        bx = 378 + i * 162
        tbtn = _nine_slice(frames["btn_tab_active_9p.png" if act else "btn_brass_9p.png"], 156, 32, 9)
        bg.alpha_composite(tbtn, (bx, 580))
        bg.alpha_composite(icons[ik].resize((16, 16), Image.Resampling.LANCZOS), (bx + 42, 588))
        d.text((bx + 64, 589), lbl, fill=GOLD_BRIGHT if act else VELLUM_TXT, font=f_sm)
    c_x = _nine_slice(frames["btn_brass_9p.png"], 34, 32, 8)
    bg.alpha_composite(c_x, (868, 580))
    bg.alpha_composite(icons["ic_close.png"].resize((16, 16), Image.Resampling.LANCZOS), (877, 588))

    pwr_cards = [
        ("ic_flame.png", "Meteor", "AoE Fire", True),
        ("ic_action.png", "Bolt", "Strike", False),
        ("ic_war.png", "Quake", "Shake", False),
        ("ic_sky.png", "Storm", "Tempest", False),
        ("ic_chaos.png", "Tornado", "Vortex", False),
    ]
    for i, (ik, lbl, hint, act) in enumerate(pwr_cards):
        px = 378 + i * 105
        pb = _nine_slice(frames["btn_royal_gold_9p.png" if act else "btn_brass_9p.png"], 99, 72, 10)
        bg.alpha_composite(pb, (px, 620))
        bg.alpha_composite(icons[ik].resize((26, 26), Image.Resampling.LANCZOS), (px + 36, 628))
        tw = d.textlength(lbl, font=f_sm)
        d.text((px + (99 - tw) / 2, 657), lbl, fill=(32, 20, 8) if act else VELLUM_TXT, font=f_sm)
        tw2 = d.textlength(hint, font=f_xs)
        d.text((px + (99 - tw2) / 2, 672), hint, fill=(64, 42, 16) if act else MUTED_TXT, font=f_xs)

    # 7. Bottom-Right Chronicle Scroll Banners
    events = [
        ("ic_war.png", "Siege of Highspire began", (226, 68, 62), 255),
        ("ic_trophy.png", "Aldric ascended to Captain!", GOLD_MID, 215),
        ("ic_city.png", "Oakvale grew to Citadel", (72, 198, 128), 175),
    ]
    for i, (ik, txt, acc, alpha) in enumerate(events):
        ey = 564 + i * 48
        ev = _nine_slice(frames["event_scroll_9p.png"], 326, 40, 10)
        # Apply left accent crest stripe
        ed = ImageDraw.Draw(ev)
        ed.rounded_rectangle([4, 6, 10, 34], radius=2, fill=(*acc, 255))
        ev.alpha_composite(icons[ik].resize((20, 20), Image.Resampling.LANCZOS), (18, 10))
        ed.text((46, 13), txt, fill=VELLUM_TXT, font=f_sm)
        if alpha < 255:
            r, g, b, a = ev.split()
            a = a.point(lambda v: int(v * (alpha / 255.0)))
            ev = Image.merge("RGBA", (r, g, b, a))
        bg.alpha_composite(ev, (942, ey))

    bg.convert("RGB").save(ART_DIR / "audit_v14_hud_mockup.png")
    print("Saved HUD mockup ->", ART_DIR / "audit_v14_hud_mockup.png")


if __name__ == "__main__":
    build_all()
