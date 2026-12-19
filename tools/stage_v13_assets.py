"""Living Realms v13.0.0 asset stager:
  python tools/stage_v13_assets.py --mode icons
  python tools/stage_v13_assets.py --mode decor
  python tools/stage_v13_assets.py --mode all

Outputs:
- assets/ui/hud/hud_<name>.png (55 supersampled 256->64 RGBA8 white line icons)
- assets/props/v13_<name>.png  (24 natural world decor props, 16-32px RGBA8)
- audit_v13_hud_icons.png & audit_v13_decor.png in the brain artifact dir
"""

import argparse
import math
import os
from typing import Callable, List, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFont

BASE = r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire"
HUD_DIR = os.path.join(BASE, "assets", "ui", "hud")
PROP_DIR = os.path.join(BASE, "assets", "props")
ART_DIR = r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5"

S = 256  # Supersample resolution (downsampled 4x with Lanczos to 64x64)
SW = 15  # ~3.75px final stroke at 64x64
SW_THIN = 12
WHT = (255, 255, 255, 255)


# ---------------------------------------------------------------------------
# Rounded-cap vector helpers on 256x256 transparent RGBA canvas
# ---------------------------------------------------------------------------
def _cap(d: ImageDraw.ImageDraw, x: float, y: float, r: float, fill=WHT) -> None:
    d.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def ln(d: ImageDraw.ImageDraw, x0: float, y0: float, x1: float, y1: float, w: int = SW, fill=WHT) -> None:
    d.line([(x0, y0), (x1, y1)], fill=fill, width=w)
    r = w * 0.5
    _cap(d, x0, y0, r, fill)
    _cap(d, x1, y1, r, fill)


def poly(d: ImageDraw.ImageDraw, pts: List[Tuple[float, float]], closed: bool = False, w: int = SW, fill=WHT) -> None:
    n = len(pts)
    for i in range(n if closed else n - 1):
        p0 = pts[i]
        p1 = pts[(i + 1) % n]
        ln(d, p0[0], p0[1], p1[0], p1[1], w=w, fill=fill)


def ring(d: ImageDraw.ImageDraw, cx: float, cy: float, rx: float, ry: float = -1, w: int = SW, fill=WHT) -> None:
    if ry < 0:
        ry = rx
    d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=fill, width=w)


def arc_pts(cx: float, cy: float, rx: float, ry: float, a0_deg: float, a1_deg: float, steps: int = 24) -> List[Tuple[float, float]]:
    pts = []
    for i in range(steps + 1):
        t = i / steps
        a = math.radians(a0_deg + (a1_deg - a0_deg) * t)
        pts.append((cx + math.cos(a) * rx, cy + math.sin(a) * ry))
    return pts


def draw_text_centered(d: ImageDraw.ImageDraw, text: str, cx: float, cy: float, size: int) -> None:
    try:
        font = ImageFont.truetype(os.path.join(BASE, "assets", "fonts", "Inter.ttf"), size)
    except Exception:
        try:
            font = ImageFont.truetype(r"C:\Windows\Fonts\segoeuib.ttf", size)
        except Exception:
            font = ImageFont.load_default()
    bb = d.textbbox((0, 0), text, font=font)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    d.text((cx - tw * 0.5 - bb[0], cy - th * 0.5 - bb[1]), text, fill=WHT, font=font)


# ---------------------------------------------------------------------------
# 55 Crisp White Rounded-Stroke HUD Icons (256 -> 64 Lanczos)
# ---------------------------------------------------------------------------
def _ic_empire(d):  # Crown
    poly(d, [(44, 180), (38, 86), (88, 128), (128, 62), (168, 128), (218, 86), (212, 180)], closed=True, w=SW)
    ln(d, 48, 204, 208, 204, w=SW)
    _cap(d, 128, 56, 11)
    _cap(d, 38, 80, 9)
    _cap(d, 218, 80, 9)


def _ic_city(d):  # Castle keep / towers
    poly(d, [(44, 212), (44, 108), (74, 108), (74, 130), (96, 130), (96, 72), (160, 72), (160, 130), (182, 130), (182, 108), (212, 108), (212, 212)], closed=True, w=SW)
    poly(d, [(110, 212), (110, 166), (146, 166), (146, 212)], closed=False, w=SW_THIN)
    ln(d, 108, 48, 108, 72, w=SW_THIN)
    ln(d, 128, 48, 128, 72, w=SW_THIN)
    ln(d, 148, 48, 148, 72, w=SW_THIN)


def _ic_pop(d):  # Two villagers
    ring(d, 104, 86, 30, w=SW)
    poly(d, arc_pts(104, 206, 56, 62, 190, 350, 20), closed=False, w=SW)
    ring(d, 174, 96, 23, w=SW_THIN)
    poly(d, arc_pts(174, 204, 42, 50, 250, 345, 14), closed=False, w=SW_THIN)


def _ic_war(d):  # Crossed swords
    ln(d, 50, 204, 194, 60, w=SW)
    ln(d, 176, 48, 208, 48, w=SW_THIN)
    ln(d, 208, 48, 208, 80, w=SW_THIN)
    ln(d, 58, 154, 102, 198, w=SW_THIN)
    ln(d, 206, 204, 62, 60, w=SW)
    ln(d, 80, 48, 48, 48, w=SW_THIN)
    ln(d, 48, 48, 48, 80, w=SW_THIN)
    ln(d, 198, 154, 154, 198, w=SW_THIN)


def _ic_action(d):  # Bolt / hotspot flare
    d.polygon([(146, 34), (60, 144), (124, 144), (108, 222), (196, 112), (132, 112)], fill=WHT)


def _ic_camera(d):  # Camera lens
    d.rounded_rectangle([36, 76, 220, 200], radius=24, outline=WHT, width=SW)
    poly(d, [(86, 76), (102, 48), (154, 48), (170, 76)], closed=False, w=SW)
    ring(d, 128, 138, 34, w=SW)
    _cap(d, 186, 104, 8)


def _ic_realms(d):  # Globe / meridians
    ring(d, 128, 128, 84, w=SW)
    ring(d, 128, 128, 40, 84, w=SW_THIN)
    ln(d, 48, 104, 208, 104, w=SW_THIN)
    ln(d, 48, 152, 208, 152, w=SW_THIN)


def _ic_powers(d):  # Four-point magic sparkle
    d.polygon([(128, 30), (152, 104), (226, 128), (152, 152), (128, 226), (104, 152), (30, 128), (104, 104)], fill=WHT)
    _cap(d, 196, 62, 11)
    _cap(d, 60, 196, 9)


def _ic_menu(d):  # Hamburger menu
    ln(d, 52, 74, 204, 74, w=SW)
    ln(d, 52, 128, 204, 128, w=SW)
    ln(d, 52, 182, 204, 182, w=SW)


def _ic_pause(d):  # Pause bars
    d.rounded_rectangle([72, 56, 110, 200], radius=14, fill=WHT)
    d.rounded_rectangle([146, 56, 184, 200], radius=14, fill=WHT)


def _ic_speed1(d):  # Single play triangle
    d.polygon([(84, 58), (84, 198), (198, 128)], fill=WHT)


def _ic_speed2(d):  # Double fast-forward
    d.polygon([(48, 66), (48, 190), (132, 128)], fill=WHT)
    d.polygon([(128, 66), (128, 190), (212, 128)], fill=WHT)


def _ic_speed4(d):  # "4x" bold badge
    draw_text_centered(d, "4×", 128, 128, 132)


def _ic_speed8(d):  # "8x" bold badge
    draw_text_centered(d, "8×", 128, 128, 132)


def _ic_spring(d):  # Blossom / sprout
    ln(d, 128, 206, 128, 108, w=SW)
    poly(d, arc_pts(88, 116, 44, 34, 180, 360, 14) + arc_pts(88, 116, 44, 34, 0, 180, 14), closed=True, w=SW_THIN)
    poly(d, arc_pts(168, 96, 40, 30, 180, 360, 14) + arc_pts(168, 96, 40, 30, 0, 180, 14), closed=True, w=SW_THIN)


def _ic_summer(d):  # Bright sun
    ring(d, 128, 128, 42, w=SW)
    for k in range(8):
        a = k * math.pi / 4.0
        ln(d, 128 + math.cos(a) * 66, 128 + math.sin(a) * 66, 128 + math.cos(a) * 90, 128 + math.sin(a) * 90, w=SW)


def _ic_autumn(d):  # Leaf
    poly(d, [(64, 192), (76, 104), (156, 54), (202, 54), (192, 112), (144, 178)], closed=True, w=SW)
    ln(d, 50, 206, 168, 88, w=SW_THIN)
    ln(d, 112, 144, 152, 140, w=SW_THIN)


def _ic_winter(d):  # Snowflake
    for k in range(3):
        a = k * math.pi / 3.0
        dx, dy = math.cos(a) * 86, math.sin(a) * 86
        ln(d, 128 - dx, 128 - dy, 128 + dx, 128 + dy, w=SW_THIN)
    for k in range(6):
        a = k * math.pi / 3.0
        bx, by = 128 + math.cos(a) * 56, 128 + math.sin(a) * 56
        for da in (-0.6, 0.6):
            ln(d, bx, by, bx + math.cos(a + da) * 26, by + math.sin(a + da) * 26, w=10)


def _cloud_shape(d, cy_off=0):
    pts = [(66, 156 + cy_off), (188, 156 + cy_off)]
    poly(d, pts, closed=False, w=SW)
    poly(d, arc_pts(74, 126 + cy_off, 32, 32, 95, 290, 14), closed=False, w=SW)
    poly(d, arc_pts(126, 98 + cy_off, 46, 44, 190, 350, 16), closed=False, w=SW)
    poly(d, arc_pts(182, 128 + cy_off, 28, 28, 260, 445, 14), closed=False, w=SW)


def _ic_weather_clear(d):
    ring(d, 128, 128, 48, w=SW)
    for k in range(8):
        a = k * math.pi / 4.0
        ln(d, 128 + math.cos(a) * 72, 128 + math.sin(a) * 72, 128 + math.cos(a) * 88, 128 + math.sin(a) * 88, w=SW_THIN)


def _ic_weather_rain(d):
    _cloud_shape(d, -12)
    for x in (82, 128, 174):
        ln(d, x, 168, x - 14, 210, w=SW_THIN)


def _ic_weather_snow(d):
    _cloud_shape(d, -14)
    for x, y in ((80, 182), (128, 194), (176, 182), (104, 214), (152, 214)):
        _cap(d, x, y, 10)


def _ic_chronicle(d):  # Scroll / document
    d.rounded_rectangle([54, 42, 202, 214], radius=22, outline=WHT, width=SW)
    ln(d, 88, 92, 168, 92, w=SW_THIN)
    ln(d, 88, 130, 168, 130, w=SW_THIN)
    ln(d, 88, 168, 140, 168, w=SW_THIN)


def _ic_close(d):  # X
    ln(d, 64, 64, 192, 192, w=SW)
    ln(d, 192, 64, 64, 192, w=SW)


def _ic_follow(d):  # Crosshair target
    ring(d, 128, 128, 66, w=SW)
    _cap(d, 128, 128, 18)
    ln(d, 128, 34, 128, 66, w=SW_THIN)
    ln(d, 128, 190, 128, 222, w=SW_THIN)
    ln(d, 34, 128, 66, 128, w=SW_THIN)
    ln(d, 190, 128, 222, 128, w=SW_THIN)


def _ic_feast(d):  # Goblet / chalice
    poly(d, [(72, 56), (184, 56), (172, 124), (128, 148), (84, 124)], closed=True, w=SW)
    ln(d, 128, 148, 128, 204, w=SW)
    ln(d, 88, 204, 168, 204, w=SW)
    ln(d, 92, 90, 164, 90, w=SW_THIN)


def _ic_recruit(d):  # Shield + plus
    poly(d, [(128, 40), (202, 68), (192, 148), (128, 214), (64, 148), (54, 68)], closed=True, w=SW)
    ln(d, 128, 92, 128, 158, w=SW_THIN)
    ln(d, 96, 125, 160, 125, w=SW_THIN)


def _ic_bless(d):  # Halo / radiant star
    ring(d, 128, 70, 52, 18, w=SW)
    poly(d, [(128, 108), (144, 150), (190, 156), (154, 182), (164, 220), (128, 196), (92, 220), (102, 182), (66, 156), (112, 150)], closed=True, w=SW_THIN)


def _ic_peace(d):  # Olive / peace sign
    ring(d, 128, 128, 82, w=SW)
    ln(d, 128, 46, 128, 210, w=SW)
    ln(d, 128, 134, 72, 184, w=SW_THIN)
    ln(d, 128, 134, 184, 184, w=SW_THIN)


def _ic_milestone(d):  # Trophy cup
    poly(d, [(72, 54), (184, 54), (174, 128), (128, 158), (82, 128)], closed=True, w=SW)
    poly(d, arc_pts(64, 86, 26, 28, 100, 260, 12), closed=False, w=SW_THIN)
    poly(d, arc_pts(192, 86, 26, 28, -80, 80, 12), closed=False, w=SW_THIN)
    ln(d, 128, 158, 128, 200, w=SW)
    ln(d, 86, 202, 170, 202, w=SW)


def _ic_sky(d):  # Cloud
    _cloud_shape(d, 10)


def _ic_heart(d):  # Heart
    pts = []
    for i in range(60):
        t = (i / 60.0) * math.tau
        x = 16 * (math.sin(t) ** 3)
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((128 + x * 5.2, 120 - y * 5.2))
    d.polygon(pts, fill=WHT)


def _ic_chaos(d):  # Flame
    pts = [
        (128, 34), (156, 78), (178, 104), (190, 146), (172, 194), (128, 218),
        (84, 194), (66, 146), (78, 108), (102, 88), (106, 114), (128, 76)
    ]
    poly(d, pts, closed=True, w=SW)
    poly(d, [(128, 134), (146, 162), (128, 190), (110, 162)], closed=True, w=SW_THIN)


def _ic_save(d):  # Floppy disk
    d.rounded_rectangle([46, 46, 210, 210], radius=22, outline=WHT, width=SW)
    d.rounded_rectangle([82, 46, 174, 106], radius=8, outline=WHT, width=SW_THIN)
    d.rounded_rectangle([80, 140, 176, 210], radius=10, outline=WHT, width=SW_THIN)


def _ic_load(d):  # Folder with arrow
    poly(d, [(40, 74), (102, 74), (120, 96), (216, 96), (216, 198), (40, 198)], closed=True, w=SW)
    ln(d, 128, 120, 128, 176, w=SW_THIN)
    poly(d, [(106, 146), (128, 120), (150, 146)], closed=False, w=SW_THIN)


def _ic_world_new(d):  # Sparkle globe / refresh
    poly(d, arc_pts(128, 128, 76, 76, -35, 290, 28), closed=False, w=SW)
    poly(d, [(186, 52), (194, 88), (158, 92)], closed=False, w=SW_THIN)
    ln(d, 128, 96, 128, 160, w=SW_THIN)
    ln(d, 96, 128, 160, 128, w=SW_THIN)


def _ic_audio_on(d):  # Speaker + waves
    poly(d, [(46, 102), (86, 102), (132, 60), (132, 196), (86, 154), (46, 154)], closed=True, w=SW)
    poly(d, arc_pts(136, 128, 38, 44, -50, 50, 14), closed=False, w=SW_THIN)
    poly(d, arc_pts(136, 128, 68, 78, -55, 55, 16), closed=False, w=SW_THIN)


def _ic_audio_off(d):  # Speaker + mute X
    poly(d, [(46, 102), (86, 102), (132, 60), (132, 196), (86, 154), (46, 154)], closed=True, w=SW)
    ln(d, 164, 104, 212, 152, w=SW_THIN)
    ln(d, 212, 104, 164, 152, w=SW_THIN)


def _ic_perf(d):  # Speedometer gauge
    poly(d, arc_pts(128, 154, 84, 84, 175, 365, 24), closed=False, w=SW)
    ln(d, 128, 154, 174, 96, w=SW)
    _cap(d, 128, 154, 16)
    ln(d, 64, 186, 192, 186, w=SW_THIN)


def _ic_update(d):  # Download arrow into tray
    ln(d, 128, 44, 128, 152, w=SW)
    poly(d, [(86, 114), (128, 158), (170, 114)], closed=False, w=SW)
    poly(d, [(50, 168), (50, 206), (206, 206), (206, 168)], closed=False, w=SW)


def _ic_labels(d):  # Tag
    poly(d, [(48, 126), (128, 46), (208, 46), (208, 126), (128, 206)], closed=True, w=SW)
    _cap(d, 168, 86, 12)


def _ic_daynight(d):  # Crescent moon
    d.ellipse([54, 48, 202, 196], fill=WHT)
    d.ellipse([96, 36, 224, 164], fill=(0, 0, 0, 0))


def _ic_borders(d):  # Dashed boundary box
    for x in (48, 112, 176):
        ln(d, x, 48, x + 32, 48, w=SW)
        ln(d, x, 208, x + 32, 208, w=SW)
    for y in (48, 112, 176):
        ln(d, 48, y, 48, y + 32, w=SW)
        ln(d, 208, y, 208, y + 32, w=SW)


def _ic_continue(d):  # Play inside ring
    ring(d, 128, 128, 84, w=SW)
    d.polygon([(106, 86), (106, 170), (174, 128)], fill=WHT)


def _ic_enter(d):  # Arrow into door
    poly(d, [(126, 48), (206, 48), (206, 208), (126, 208)], closed=False, w=SW)
    ln(d, 46, 128, 152, 128, w=SW)
    poly(d, [(116, 90), (154, 128), (116, 166)], closed=False, w=SW)


def _ic_lens_pol(d):  # Divided flag / territory
    ln(d, 64, 46, 64, 212, w=SW)
    poly(d, [(64, 54), (194, 54), (168, 98), (194, 142), (64, 142)], closed=True, w=SW)


def _ic_lens_bio(d):  # Mountain + pine
    poly(d, [(38, 198), (104, 78), (146, 148), (176, 108), (218, 198)], closed=True, w=SW)


def _ic_lens_war(d):  # Crossed spear / sharp burst
    d.polygon([(128, 42), (148, 98), (208, 82), (168, 128), (208, 174), (148, 158), (128, 214), (108, 158), (48, 174), (88, 128), (48, 82), (108, 98)], fill=WHT)


def _ic_hp(d):  # Rounded thick cross (health)
    d.rounded_rectangle([102, 46, 154, 210], radius=16, fill=WHT)
    d.rounded_rectangle([46, 102, 210, 154], radius=16, fill=WHT)


def _ic_stability(d):  # Balance scale
    ln(d, 128, 50, 128, 204, w=SW)
    ln(d, 60, 74, 196, 74, w=SW)
    ln(d, 86, 204, 170, 204, w=SW)
    poly(d, [(60, 74), (40, 134), (80, 134)], closed=True, w=SW_THIN)
    poly(d, [(196, 74), (176, 134), (216, 134)], closed=True, w=SW_THIN)


def _ic_gold(d):  # Stacked coin
    ring(d, 128, 128, 80, w=SW)
    draw_text_centered(d, "G", 128, 128, 112)


def _ic_food(d):  # Wheat ear
    ln(d, 128, 212, 128, 60, w=SW_THIN)
    for y in (84, 120, 156):
        ln(d, 128, y, 86, y - 24, w=SW_THIN)
        ln(d, 128, y, 170, y - 24, w=SW_THIN)
    _cap(d, 128, 54, 12)


def _ic_dot(d):
    _cap(d, 128, 128, 54)


def _ic_chevron(d):
    poly(d, [(86, 62), (166, 128), (86, 194)], closed=False, w=SW + 4)


def _ic_check(d):
    poly(d, [(54, 132), (104, 184), (204, 72)], closed=False, w=SW + 4)


def _ic_lock(d):
    d.rounded_rectangle([62, 112, 194, 210], radius=22, outline=WHT, width=SW)
    poly(d, arc_pts(128, 110, 42, 52, 180, 360, 20), closed=False, w=SW)
    _cap(d, 128, 156, 14)


HUD_ICONS: List[Tuple[str, Callable]] = [
    ("empire", _ic_empire),
    ("city", _ic_city),
    ("pop", _ic_pop),
    ("war", _ic_war),
    ("action", _ic_action),
    ("camera", _ic_camera),
    ("realms", _ic_realms),
    ("powers", _ic_powers),
    ("menu", _ic_menu),
    ("pause", _ic_pause),
    ("speed1", _ic_speed1),
    ("speed2", _ic_speed2),
    ("speed4", _ic_speed4),
    ("speed8", _ic_speed8),
    ("season_spring", _ic_spring),
    ("season_summer", _ic_summer),
    ("season_autumn", _ic_autumn),
    ("season_winter", _ic_winter),
    ("weather_clear", _ic_weather_clear),
    ("weather_rain", _ic_weather_rain),
    ("weather_snow", _ic_weather_snow),
    ("chronicle", _ic_chronicle),
    ("close", _ic_close),
    ("follow", _ic_follow),
    ("feast", _ic_feast),
    ("recruit", _ic_recruit),
    ("bless", _ic_bless),
    ("peace", _ic_peace),
    ("milestone", _ic_milestone),
    ("sky", _ic_sky),
    ("heart", _ic_heart),
    ("chaos", _ic_chaos),
    ("save", _ic_save),
    ("load", _ic_load),
    ("world_new", _ic_world_new),
    ("audio_on", _ic_audio_on),
    ("audio_off", _ic_audio_off),
    ("perf", _ic_perf),
    ("update", _ic_update),
    ("labels", _ic_labels),
    ("daynight", _ic_daynight),
    ("borders", _ic_borders),
    ("continue", _ic_continue),
    ("enter", _ic_enter),
    ("lens_pol", _ic_lens_pol),
    ("lens_bio", _ic_lens_bio),
    ("lens_war", _ic_lens_war),
    ("hp", _ic_hp),
    ("stability", _ic_stability),
    ("gold", _ic_gold),
    ("food", _ic_food),
    ("dot", _ic_dot),
    ("chevron", _ic_chevron),
    ("check", _ic_check),
    ("lock", _ic_lock),
]


def stage_hud_icons() -> List[str]:
    os.makedirs(HUD_DIR, exist_ok=True)
    saved = []
    imgs = []
    for name, fn in HUD_ICONS:
        im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        fn(d)
        sm = im.resize((64, 64), Image.Resampling.LANCZOS)
        out = os.path.join(HUD_DIR, f"hud_{name}.png")
        sm.save(out, format="PNG", optimize=True)
        saved.append(f"hud_{name}.png")
        imgs.append((name, sm))

    # Render audit_v13_hud_icons.png (white glyphs on dark glass + tinted row)
    cols = 11
    rows = math.ceil(len(imgs) / cols)
    cw, ch = 104, 88
    pad = 24
    W = cols * cw + pad * 2
    H = rows * ch + pad * 2 + 120
    canvas = Image.new("RGBA", (W, H), (14, 16, 20, 255))
    cd = ImageDraw.Draw(canvas)
    try:
        f_t = ImageFont.truetype(r"C:\Windows\Fonts\segoeuib.ttf", 18)
        f_sm = ImageFont.truetype(r"C:\Windows\Fonts\consola.ttf", 10)
    except Exception:
        f_t = f_sm = ImageFont.load_default()
    cd.text((pad, 14), f"Living Realms v13.0.0 - HUD Line Icons ({len(imgs)} x 64x64 RGBA, 256->64 Lanczos)", fill=(232, 184, 74, 255), font=f_t)
    for i, (name, sm) in enumerate(imgs):
        r, c = divmod(i, cols)
        x = pad + c * cw
        y = pad + 34 + r * ch
        cd.rounded_rectangle([x + 4, y + 4, x + cw - 4, y + ch - 18], radius=10, fill=(24, 28, 36, 235), outline=(255, 255, 255, 26), width=1)
        canvas.alpha_composite(sm.resize((44, 44), Image.Resampling.LANCZOS), (x + (cw - 44) // 2, y + 12))
        lbl = name if len(name) <= 13 else name[:12] + "…"
        bb = cd.textbbox((0, 0), lbl, font=f_sm)
        cd.text((x + (cw - (bb[2] - bb[0])) // 2, y + ch - 15), lbl, fill=(195, 202, 214, 255), font=f_sm)

    # Tinted preview row at bottom
    ty = pad + 38 + rows * ch + 12
    cd.text((pad, ty - 18), "Semantic tint preview (gold, emerald, amber, crimson, sky, slate):", fill=(180, 190, 206, 255), font=f_sm)
    tint_demo = [
        ("empire", (232, 184, 74)),
        ("city", (120, 210, 146)),
        ("pop", (120, 190, 245)),
        ("war", (235, 92, 92)),
        ("action", (246, 196, 86)),
        ("bless", (245, 224, 140)),
        ("chaos", (245, 118, 64)),
        ("sky", (130, 200, 250)),
        ("season_spring", (132, 216, 128)),
        ("season_winter", (180, 224, 255)),
        ("milestone", (238, 194, 88)),
    ]
    icon_map = dict(imgs)
    for i, (nm, rgb) in enumerate(tint_demo):
        x = pad + i * cw
        src = np.array(icon_map[nm].resize((40, 40), Image.Resampling.LANCZOS))
        src[:, :, 0] = rgb[0]
        src[:, :, 1] = rgb[1]
        src[:, :, 2] = rgb[2]
        cd.rounded_rectangle([x + 12, ty + 2, x + cw - 12, ty + 54], radius=12, fill=(22, 26, 34, 240), outline=(rgb[0], rgb[1], rgb[2], 90), width=1)
        canvas.alpha_composite(Image.fromarray(src, "RGBA"), (x + (cw - 40) // 2, ty + 8))

    out_audit = os.path.join(ART_DIR, "audit_v13_hud_icons.png")
    canvas.save(out_audit)
    print(f"HUD ICONS READY: {len(saved)} -> {HUD_DIR}")
    print(f"Audit: {out_audit} ({canvas.size})")
    return saved


# ---------------------------------------------------------------------------
# 24 Small Natural World Decor Props (16-32px RGBA8, #1A1410 soft outline)
# ---------------------------------------------------------------------------
INK = (26, 20, 16, 235)


def _hx(s: str, a: int = 255) -> Tuple[int, int, int, int]:
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def _outline(arr: np.ndarray, ink=INK) -> np.ndarray:
    out = arr.copy()
    h, w, _ = out.shape
    op = arr[:, :, 3] > 140
    for y in range(h):
        for x in range(w):
            if arr[y, x, 3] <= 20:
                if (
                    (y > 0 and op[y - 1, x])
                    or (y + 1 < h and op[y + 1, x])
                    or (x > 0 and op[y, x - 1])
                    or (x + 1 < w and op[y, x + 1])
                ):
                    out[y, x] = ink
    return out


def _make_canvas(w: int, h: int) -> np.ndarray:
    return np.zeros((h, w, 4), dtype=np.uint8)


def _set(a: np.ndarray, x: int, y: int, c) -> None:
    if 0 <= y < a.shape[0] and 0 <= x < a.shape[1]:
        a[y, x] = c


def _shadow(a: np.ndarray, cx: float, cy: float, rx: float, ry: float, al: int = 70) -> None:
    h, w, _ = a.shape
    for y in range(h):
        for x in range(w):
            if a[y, x, 3] == 0 and ((x - cx) / max(0.5, rx)) ** 2 + ((y - cy) / max(0.5, ry)) ** 2 <= 1.0:
                a[y, x] = (18, 14, 12, al)


def _flower_clump(c_dk, c_md, c_hi, c_ctr) -> np.ndarray:
    a = _make_canvas(18, 16)
    g_d, g_m, g_h = _hx("#2E5A27"), _hx("#4C8636"), _hx("#74AE4B")
    for x, y, c in [(4,11,g_d),(5,10,g_m),(6,11,g_h),(8,12,g_d),(9,11,g_m),(10,12,g_m),(12,11,g_d),(13,10,g_h),(7,9,g_m),(11,9,g_m),(5,12,g_d),(13,12,g_d)]:
        _set(a, x, y, c)
    for bx, by in [(6, 7), (11, 6), (9, 9)]:
        _set(a, bx, by, c_ctr)
        for dx, dy, cc in [(-1,0,c_md),(1,0,c_md),(0,-1,c_hi),(0,1,c_dk)]:
            _set(a, bx + dx, by + dy, cc)
    a = _outline(a)
    _shadow(a, 9, 13.5, 5.5, 1.4, 60)
    return a


def _tall_grass() -> np.ndarray:
    a = _make_canvas(18, 18)
    g0, g1, g2, g3 = _hx("#284D24"), _hx("#447B32"), _hx("#68A644"), _hx("#96C95E")
    blades = [(4, 14, 5, -1), (6, 14, 7, 0), (8, 14, 9, -1), (10, 14, 8, 1), (12, 14, 6, 0), (14, 14, 5, 1)]
    for bx, by, h_len, lean in blades:
        for s in range(h_len):
            px = bx + (lean if s >= 3 else 0)
            c = g0 if s == 0 else (g1 if s < 3 else (g2 if s < h_len - 1 else g3))
            _set(a, px, by - s, c)
    a = _outline(a)
    _shadow(a, 9, 15.5, 5.5, 1.3, 60)
    return a


def _fern() -> np.ndarray:
    a = _make_canvas(22, 18)
    g0, g1, g2, g3 = _hx("#1E4422"), _hx("#346E2F"), _hx("#589A3F"), _hx("#82C058")
    for dx, dy in [(-1,0),(-2,-1),(-3,-2),(-4,-2),(-5,-1),(-6,0),(1,0),(2,-1),(3,-2),(4,-2),(5,-1),(6,0),(0,-1),(0,-2),(0,-3),(0,-4),(0,-5),(-1,-4),(1,-4)]:
        d = abs(dx) + abs(dy)
        c = g0 if d <= 1 else (g1 if d <= 3 else (g2 if d <= 5 else g3))
        _set(a, 11 + dx, 12 + dy, c)
        if abs(dx) >= 2 and dy <= -1:
            _set(a, 11 + dx, 13 + dy, g1)
    _set(a, 11, 13, g0)
    _set(a, 10, 13, g0)
    _set(a, 12, 13, g0)
    a = _outline(a)
    _shadow(a, 11, 14.5, 6.5, 1.6, 65)
    return a


def _reeds() -> np.ndarray:
    a = _make_canvas(20, 26)
    g0, g1, g2 = _hx("#2E5929"), _hx("#4E873B"), _hx("#7BB052")
    b0, b1 = _hx("#4A2B18"), _hx("#7B4A26")
    for bx, h_len, head in [(5, 14, True), (8, 17, False), (11, 19, True), (14, 15, True), (16, 11, False)]:
        for s in range(h_len):
            _set(a, bx, 22 - s, g0 if s < 3 else (g1 if s < 10 else g2))
        if head:
            for s in range(4):
                _set(a, bx, 22 - h_len - s + 3, b1 if s in (1, 2) else b0)
                if bx + 1 < 20:
                    _set(a, bx + 1, 22 - h_len - s + 3, b0)
    a = _outline(a)
    _shadow(a, 10.5, 23, 6.5, 1.5, 60)
    return a


def _lily_pad() -> np.ndarray:
    a = _make_canvas(20, 16)
    g0, g1, g2, g3 = _hx("#24522E"), _hx("#3C7E3B"), _hx("#64AA52"), _hx("#92CE70")
    for y in range(4, 13):
        for x in range(3, 17):
            d = ((x - 10) / 6.5) ** 2 + ((y - 8.5) / 4.0) ** 2
            if d <= 1.0 and not (x >= 11 and abs(y - 8.5) <= 0.7):
                c = g3 if (y <= 6 and x <= 10) else (g2 if y <= 8 else (g1 if d < 0.72 else g0))
                _set(a, x, y, c)
    # tiny pink lotus bud
    for dx, dy, cc in [(0,0,_hx("#F8E592")),(-1,0,_hx("#E996B8")),(1,0,_hx("#E996B8")),(0,-1,_hx("#F6C2D4"))]:
        _set(a, 7 + dx, 6 + dy, cc)
    return _outline(a, (18, 36, 26, 210))


def _pebbles() -> np.ndarray:
    a = _make_canvas(18, 14)
    s0, s1, s2 = _hx("#58585C"), _hx("#88888C"), _hx("#B8B4AC")
    for cx, cy, rx, ry in [(5, 8, 2.6, 2.0), (11, 9, 3.0, 2.2), (10, 5, 2.0, 1.5)]:
        for y in range(14):
            for x in range(18):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    _set(a, x, y, s2 if y < cy else (s1 if x <= cx else s0))
    a = _outline(a)
    _shadow(a, 9, 11.5, 6.0, 1.3, 58)
    return a


def _mossy_boulder() -> np.ndarray:
    a = _make_canvas(26, 22)
    s0, s1, s2, s3 = _hx("#45484F"), _hx("#686C74"), _hx("#8D9299"), _hx("#B4B6B2")
    m0, m1, m2 = _hx("#2E5C27"), _hx("#4D8834"), _hx("#7DB64C")
    for y in range(4, 18):
        for x in range(4, 22):
            d = ((x - 13) / 8.5) ** 2 + ((y - 11.5) / 6.2) ** 2
            if d <= 1.0:
                if y < 8.5 and x < 16:
                    c = m2 if (x + y) % 3 == 0 else (m1 if y < 7.5 else m0)
                elif y < 10.5:
                    c = s3 if x < 12 else s2
                elif y < 14.5:
                    c = s2 if x < 10 else (s1 if x < 17 else s0)
                else:
                    c = s0
                _set(a, x, y, c)
    a = _outline(a)
    _shadow(a, 13, 18.5, 8.8, 2.1, 78)
    return a


def _log_prop(base_cols) -> np.ndarray:
    a = _make_canvas(28, 16)
    d0, d1, d2, ring_c = base_cols
    for x in range(4, 23):
        for y in range(6, 12):
            _set(a, x, y, d2 if y == 6 else (d1 if y in (7, 8) else d0))
            if y == 9 and x % 4 == 0:
                _set(a, x, y, d0)
    # cut end face on left
    for y in range(6, 12):
        for x in range(3, 6):
            if ((x - 4.0) / 1.8) ** 2 + ((y - 8.5) / 2.8) ** 2 <= 1.0:
                _set(a, x, y, ring_c if (x == 4 and y in (8, 9)) else d2)
    a = _outline(a)
    _shadow(a, 13.5, 13, 10.0, 1.5, 70)
    return a


def _shells() -> np.ndarray:
    a = _make_canvas(18, 14)
    p0, p1, p2 = _hx("#C99E86"), _hx("#ECCBB4"), _hx("#FFF0E2")
    for x in range(4, 11):
        for y in range(4, 10):
            d = ((x - 7.5) / 3.4) ** 2 + ((y - 7.5) / 2.6) ** 2
            if d <= 1.0:
                _set(a, x, y, p2 if (y <= 6 and (x % 2 == 0)) else (p1 if y <= 7 else p0))
    # spiral shell on right
    for x, y, c in [(12,8,p0),(13,8,p1),(14,8,p2),(13,7,p1),(14,7,p0),(12,9,p0),(13,9,p1),(15,8,p1)]:
        _set(a, x, y, c)
    return _outline(a, (72, 48, 36, 220))


def _starfish() -> np.ndarray:
    a = _make_canvas(18, 18)
    r0, r1, r2 = _hx("#9E352A"), _hx("#D85B3C"), _hx("#F49364")
    for k in range(5):
        ang = math.radians(-90 + k * 72)
        for s in range(0, 7):
            x = int(round(9 + math.cos(ang) * s))
            y = int(round(9 + math.sin(ang) * s))
            _set(a, x, y, r2 if s <= 1 else (r1 if s <= 4 else r0))
            if s <= 3:
                _set(a, x + (1 if s < 2 else 0), y, r1 if s <= 2 else r0)
    _set(a, 9, 9, _hx("#FAD196"))
    a = _outline(a, (62, 22, 18, 225))
    _shadow(a, 9, 13.5, 4.8, 1.4, 52)
    return a


def _dry_shrub() -> np.ndarray:
    a = _make_canvas(22, 18)
    c0, c1, c2 = _hx("#5B4526"), _hx("#8E6E3B"), _hx("#BFA05E")
    for bx, by, dx, dy in [(11,14,-5,-7),(11,14,-2,-9),(11,14,1,-10),(11,14,4,-8),(11,14,6,-5),(11,14,-7,-4)]:
        for s in range(8):
            t = s / 7.0
            _set(a, int(round(bx + dx * t)), int(round(by + dy * t)), c0 if s < 2 else (c1 if s < 5 else c2))
    a = _outline(a)
    _shadow(a, 11, 15.5, 6.2, 1.4, 58)
    return a


def _tumbleweed() -> np.ndarray:
    a = _make_canvas(20, 18)
    c0, c1, c2 = _hx("#6B4E2A"), _hx("#A27B43"), _hx("#CCA866")
    for y in range(4, 15):
        for x in range(4, 16):
            d = ((x - 10) / 5.4) ** 2 + ((y - 9.5) / 5.0) ** 2
            if 0.25 <= d <= 1.0 and ((x * 3 + y * 5) % 4 != 0):
                _set(a, x, y, c2 if y < 8 else (c1 if d < 0.8 else c0))
    a = _outline(a)
    _shadow(a, 10, 15.5, 5.2, 1.4, 62)
    return a


def _small_cactus() -> np.ndarray:
    a = _make_canvas(18, 22)
    g0, g1, g2, fl = _hx("#234E29"), _hx("#3C7D3A"), _hx("#68AD52"), _hx("#E96D88")
    for y in range(5, 19):
        for x in (7, 8, 9, 10):
            _set(a, x, y, g2 if x == 8 else (g1 if x in (7, 9) else g0))
    for x in (4, 5, 6):
        _set(a, x, 11, g1)
        _set(a, x, 12, g0)
    for y in (8, 9, 10, 11):
        _set(a, 4, y, g2 if y == 8 else g1)
    for x in (11, 12, 13):
        _set(a, x, 10, g1)
        _set(a, x, 11, g0)
    for y in (7, 8, 9, 10):
        _set(a, 13, y, g1 if y < 9 else g0)
    _set(a, 8, 4, fl)
    _set(a, 9, 4, _hx("#FAD196"))
    a = _outline(a)
    _shadow(a, 9, 19.5, 5.0, 1.4, 68)
    return a


def _snow_clump() -> np.ndarray:
    a = _make_canvas(22, 16)
    s0, s1, s2 = _hx("#8BA4BC"), _hx("#C7DAEA"), _hx("#F4FAFF")
    for cx, cy, rx, ry in [(7, 9, 4.2, 3.0), (14, 9.5, 4.6, 3.2), (11, 7, 4.2, 3.0)]:
        for y in range(16):
            for x in range(22):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                    _set(a, x, y, s2 if y < cy else (s1 if y < cy + 1.5 else s0))
    a = _outline(a, (54, 68, 86, 200))
    _shadow(a, 11, 13.5, 7.5, 1.5, 48)
    return a


def _frozen_shrub() -> np.ndarray:
    a = _make_canvas(22, 20)
    c0, c1, c2, sn = _hx("#284654"), _hx("#467080"), _hx("#7BA6B6"), _hx("#ECF6FF")
    for y in range(5, 16):
        for x in range(4, 18):
            d = ((x - 11) / 6.2) ** 2 + ((y - 10.5) / 5.0) ** 2
            if d <= 1.0:
                if y < 8.5 and (x + y) % 2 == 0:
                    c = sn
                elif y < 10:
                    c = c2
                elif y < 13:
                    c = c1
                else:
                    c = c0
                _set(a, x, y, c)
    _set(a, 10, 16, _hx("#4E3C32"))
    _set(a, 11, 16, _hx("#362820"))
    a = _outline(a, (22, 28, 36, 225))
    _shadow(a, 11, 17.5, 6.2, 1.5, 62)
    return a


def _ash_cinder() -> np.ndarray:
    a = _make_canvas(24, 18)
    b0, b1, b2, em0, em1 = _hx("#262228"), _hx("#3E3842"), _hx("#5D5562"), _hx("#D94A22"), _hx("#F8A438")
    for y in range(5, 15):
        for x in range(4, 20):
            d = ((x - 12) / 7.2) ** 2 + ((y - 10.5) / 4.6) ** 2
            if d <= 1.0:
                c = b2 if y < 8 else (b1 if y < 12 else b0)
                if (x, y) in ((9, 10), (10, 11), (11, 11), (14, 9), (15, 10)):
                    c = em1 if (x + y) % 2 == 0 else em0
                _set(a, x, y, c)
    a = _outline(a)
    _shadow(a, 12, 15.5, 7.6, 1.6, 75)
    return a


def _glow_shrooms() -> np.ndarray:
    a = _make_canvas(22, 22)
    st0, st1 = _hx("#6A688A"), _hx("#9A98C4")
    c0, c1, c2 = _hx("#3E2E8C"), _hx("#6874E8"), _hx("#8DF4FF")
    for cx, cy, cw, sh in [(8, 11, 3.6, 7), (14, 13, 2.8, 5)]:
        for s in range(sh):
            _set(a, cx, cy + s, st1 if s < 2 else st0)
        for y in range(int(cy - 3), int(cy + 1)):
            for x in range(int(cx - cw), int(cx + cw + 1)):
                d = ((x - cx) / cw) ** 2 + ((y - cy) / 3.0) ** 2
                if d <= 1.0:
                    _set(a, x, y, c2 if (x == cx and y <= cy - 1) else (c1 if y < cy else c0))
    _set(a, 7, 10, c2)
    _set(a, 15, 12, c2)
    a = _outline(a, (18, 14, 34, 235))
    _shadow(a, 11, 18.5, 6.2, 1.5, 72)
    return a


def _berry_bush() -> np.ndarray:
    a = _make_canvas(24, 20)
    g0, g1, g2 = _hx("#1E4422"), _hx("#366E2E"), _hx("#62A244")
    b0, b1 = _hx("#8A1E32"), _hx("#E04258")
    for y in range(4, 16):
        for x in range(4, 20):
            d = ((x - 12) / 7.2) ** 2 + ((y - 10) / 5.4) ** 2
            if d <= 1.0:
                _set(a, x, y, g2 if y < 8 else (g1 if y < 12.5 else g0))
    for bx, by in [(8, 9), (12, 7), (15, 10), (10, 12), (16, 13)]:
        _set(a, bx, by, b1)
        _set(a, bx, by + 1, b0)
    a = _outline(a)
    _shadow(a, 12, 17, 7.6, 1.8, 72)
    return a


def _wild_wheat() -> np.ndarray:
    a = _make_canvas(20, 22)
    w0, w1, w2, w3 = _hx("#7A531E"), _hx("#B8872F"), _hx("#E0B84C"), _hx("#F8E592")
    for bx, h_len, lean in [(5, 12, -1), (8, 15, 0), (11, 16, 1), (14, 13, 1), (16, 10, 2)]:
        for s in range(h_len):
            px = bx + (lean if s >= 6 else 0)
            c = w0 if s < 3 else (w1 if s < h_len - 4 else (w2 if s < h_len - 1 else w3))
            _set(a, px, 19 - s, c)
    a = _outline(a)
    _shadow(a, 10.5, 20, 6.2, 1.4, 60)
    return a


def _wild_vines() -> np.ndarray:
    a = _make_canvas(22, 18)
    g0, g1, g2, fl = _hx("#234E24"), _hx("#3F7D34"), _hx("#6FB24B"), _hx("#E27AB0")
    for i in range(16):
        x = 3 + i
        y = int(round(9 + math.sin(i * 0.55) * 3.0))
        _set(a, x, y, g1)
        if i % 3 == 0:
            _set(a, x, y - 1, g2)
            _set(a, x, y + 1, g0)
        if i in (5, 12):
            _set(a, x, y - 2, fl)
    return _outline(a)


DECOR_SPECS: List[Tuple[str, Callable[[], np.ndarray]]] = [
    ("flower_red", lambda: _flower_clump(_hx("#8F222C"), _hx("#D63E44"), _hx("#F47870"), _hx("#F8DF72"))),
    ("flower_yellow", lambda: _flower_clump(_hx("#9E741E"), _hx("#E2B436"), _hx("#FAE274"), _hx("#7A4A1C"))),
    ("flower_blue", lambda: _flower_clump(_hx("#2A488C"), _hx("#4C7ED8"), _hx("#8EC2FA"), _hx("#FFF0A0"))),
    ("flower_white", lambda: _flower_clump(_hx("#9EA4B4"), _hx("#DAE0EC"), _hx("#FFFFFF"), _hx("#F4C84E"))),
    ("flower_pink", lambda: _flower_clump(_hx("#9C3A68"), _hx("#DE6CA2"), _hx("#F8AACD"), _hx("#F8E592"))),
    ("tall_grass", _tall_grass),
    ("fern", _fern),
    ("reeds", _reeds),
    ("lily_pad", _lily_pad),
    ("pebbles", _pebbles),
    ("mossy_boulder", _mossy_boulder),
    ("fallen_log", lambda: _log_prop((_hx("#442C1B"), _hx("#6E4A2E"), _hx("#946840"), _hx("#C99E6B")))),
    ("driftwood", lambda: _log_prop((_hx("#625C54"), _hx("#8F887E"), _hx("#BEB6AA"), _hx("#DED7CC")))),
    ("shells", _shells),
    ("starfish", _starfish),
    ("dry_shrub", _dry_shrub),
    ("tumbleweed", _tumbleweed),
    ("cactus_sm", _small_cactus),
    ("snow_clump", _snow_clump),
    ("frozen_shrub", _frozen_shrub),
    ("ash_cinder", _ash_cinder),
    ("glow_shrooms", _glow_shrooms),
    ("berry_bush", _berry_bush),
    ("wild_wheat", _wild_wheat),
    ("wild_vines", _wild_vines),
][:24]  # Exact 24 natural props


def stage_decor() -> List[str]:
    os.makedirs(PROP_DIR, exist_ok=True)
    names = []
    items = []
    for name, fn in DECOR_SPECS:
        arr = fn()
        im = Image.fromarray(arr, "RGBA")
        out = os.path.join(PROP_DIR, f"v13_{name}.png")
        im.save(out, format="PNG", optimize=True)
        names.append(f"v13_{name}.png")
        items.append((name, im))

    # Render audit_v13_decor.png on biome-appropriate ground patches at 3x zoom
    cols = 6
    rows = math.ceil(len(items) / cols)
    cw, ch = 144, 114
    pad = 24
    W = cols * cw + pad * 2
    H = rows * ch + pad * 2 + 44
    canvas = Image.new("RGBA", (W, H), (22, 24, 28, 255))
    cd = ImageDraw.Draw(canvas)
    try:
        f_t = ImageFont.truetype(r"C:\Windows\Fonts\segoeuib.ttf", 18)
        f_sm = ImageFont.truetype(r"C:\Windows\Fonts\consola.ttf", 11)
    except Exception:
        f_t = f_sm = ImageFont.load_default()
    cd.text((pad, 14), f"Living Realms v13.0.0 - Natural World Decor Props ({len(items)} x 16-32px RGBA, 3x zoom)", fill=(232, 184, 74, 255), font=f_t)

    def bg_for(nm: str) -> Tuple[int, int, int, int]:
        if nm in ("shells", "starfish", "driftwood"):
            return (198, 174, 122, 255)
        if nm in ("lily_pad", "reeds"):
            return (54, 118, 142, 255)
        if nm in ("dry_shrub", "tumbleweed", "cactus_sm"):
            return (188, 162, 108, 255)
        if nm in ("snow_clump", "frozen_shrub"):
            return (206, 222, 236, 255)
        if nm in ("ash_cinder",):
            return (64, 58, 62, 255)
        if nm in ("glow_shrooms",):
            return (46, 38, 64, 255)
        return (88, 134, 68, 255)

    for i, (nm, im) in enumerate(items):
        r, c = divmod(i, cols)
        x = pad + c * cw
        y = pad + 34 + r * ch
        cd.rounded_rectangle([x + 6, y + 6, x + cw - 6, y + ch - 20], radius=10, fill=bg_for(nm), outline=(255, 255, 255, 36), width=1)
        up = im.resize((im.width * 3, im.height * 3), Image.NEAREST)
        canvas.alpha_composite(up, (x + (cw - up.width) // 2, y + 6 + (ch - 26 - up.height) // 2))
        lbl = f"v13_{nm} ({im.width}x{im.height})"
        if len(lbl) > 21:
            lbl = f"{nm} ({im.width}x{im.height})"
        bb = cd.textbbox((0, 0), lbl, font=f_sm)
        cd.text((x + (cw - (bb[2] - bb[0])) // 2, y + ch - 16), lbl, fill=(214, 220, 228, 255), font=f_sm)

    out_audit = os.path.join(ART_DIR, "audit_v13_decor.png")
    canvas.save(out_audit)
    print(f"WORLD DECOR READY: {len(names)} ids {', '.join(names)}")
    print(f"Audit: {out_audit} ({canvas.size})")
    return names


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["icons", "decor", "all"], default="all")
    args = ap.parse_args()
    os.makedirs(ART_DIR, exist_ok=True)
    if args.mode in ("icons", "all"):
        stage_hud_icons()
    if args.mode in ("decor", "all"):
        stage_decor()


if __name__ == "__main__":
    main()
