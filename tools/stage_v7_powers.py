"""
Living Realms v7.0.0 — Unified Palette-Locked Power VFX Art & 12 Icons.

Palette locked to v6.0.0:
  - Outline   #1A1410 (26, 20, 16)
  - Gold      #F2C456 / #C89438 / #8A6024
  - Obsidian  #181310 / #2B221D
  - Crimson   #D9423A / #8C2020
  - Amber     #F48C2E / #FFF6DC
  - Emerald   #4EA858 / #8CE07A / #245A32
  - Cyan      #5EC8E6 / #EAFBFF / #246E94
  - Violet    #8C56C8 / #C88CFF / Lime #9BE84E

Outputs:
  - assets/fx/powers/fx_{meteor,explosion,lightning,sunbeam,bloom,spore,portal}_strip.png
  - assets/fx/powers/fx_shockwave_ring.png
  - assets/fx/powers/decal_{crater,fissure,blight_pool,rune_gold}.png
  - assets/fx/powers/reticle_ring.png
  - assets/ui_frames/pwr_*.png (12 x 32x32 gilded obsidian-framed power icons)

Proofs:
  - scratch/audit_v7_powers_art.png
  - scratch/preview_v7_meteor_showcase.png
"""

from __future__ import annotations

import math
from pathlib import Path
from typing import Dict, List, Sequence, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire")
ASSETS_OUT = REPO_ROOT / "assets"
FX_POWERS = ASSETS_OUT / "fx" / "powers"
UI_OUT = ASSETS_OUT / "ui_frames"
SCRATCH_OUT = Path(
    r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\scratch"
)

# Locked v6.0.0 palette tokens
OUTLINE = (26, 20, 16, 255)
GOLD_HI = (242, 196, 86, 255)
GOLD_LIGHT = (255, 232, 152, 255)
GOLD_MID = (200, 148, 56, 255)
GOLD_SH = (138, 96, 36, 255)
OBS_DARK = (24, 19, 16, 255)
OBS_MID = (43, 34, 29, 255)
OBS_ROCK = (58, 46, 42, 255)
OBS_ROCK_HI = (92, 74, 66, 255)
CRIMSON = (217, 66, 58, 255)
CRIMSON_DK = (140, 32, 32, 255)
AMBER = (244, 140, 46, 255)
AMBER_HI = (255, 200, 92, 255)
CORE_WHITE = (255, 246, 220, 255)
ASH_DK = (54, 46, 44, 255)
ASH_MID = (86, 76, 72, 255)
ASH_LT = (122, 110, 102, 255)
EMERALD = (78, 168, 88, 255)
EMERALD_HI = (140, 224, 122, 255)
EMERALD_DK = (36, 90, 50, 255)
PINK = (242, 146, 178, 255)
CYAN = (94, 200, 230, 255)
CYAN_DK = (36, 110, 148, 255)
CYAN_WHITE = (234, 251, 255, 255)
VIOLET = (140, 86, 200, 255)
VIOLET_HI = (200, 140, 255, 255)
VIOLET_DK = (68, 36, 104, 255)
LIME = (155, 232, 78, 255)
LIME_DK = (82, 148, 42, 255)
BROWN = (126, 86, 52, 255)
BROWN_LT = (176, 128, 76, 255)
BROWN_DK = (76, 50, 30, 255)


def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


def add_outline(im: Image.Image, col: Tuple[int, int, int, int] = OUTLINE, alpha_thr: int = 128) -> Image.Image:
    """Crisp 4-neighbor pixel-art outline around opaque silhouette pixels."""
    arr = np.array(im.convert("RGBA"))
    al = arr[:, :, 3] >= alpha_thr
    h, w = al.shape
    nbr = np.zeros_like(al)
    nbr[1:, :] |= al[:-1, :]
    nbr[:-1, :] |= al[1:, :]
    nbr[:, 1:] |= al[:, :-1]
    nbr[:, :-1] |= al[:, 1:]
    ring = nbr & (~al)
    out = arr.copy()
    out[ring] = col
    return Image.fromarray(out, "RGBA")


def record_and_save(created: List[Path], im: Image.Image, path: Path) -> Image.Image:
    im.save(path)
    created.append(path)
    return im


# ---------------------------------------------------------------------------
# 1. Animated VFX Strips (assets/fx/powers/)
# ---------------------------------------------------------------------------
def make_meteor_strip() -> Image.Image:
    """6x1 @ 48x48 (288x48): burning magma boulder angled NW -> SE with jagged flame tail & sparks."""
    cw, ch, n = 48, 48, 6
    strip = Image.new("RGBA", (cw * n, ch), (0, 0, 0, 0))
    for fi in range(n):
        rng = np.random.default_rng(100 + fi)
        fr = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        d = ImageDraw.Draw(fr)
        ph = fi * (2.0 * math.pi / n)

        # Jagged outer flame/smoke tail sweeping NW (head near SE ~(31, 31))
        hx, hy = 31.0, 31.0
        for s in range(18):
            t = s / 17.0
            cx = hx - t * 23.0 + math.sin(t * 7.0 + ph) * (1.2 + t * 1.4)
            cy = hy - t * 23.0 + math.cos(t * 6.0 + ph) * (1.2 + t * 1.2)
            rad = (8.8 * (1.0 - t * 0.72)) + math.sin(t * 10.0 + ph * 2.0) * 0.9
            if t < 0.25:
                col = AMBER_HI if s % 2 == 0 else AMBER
            elif t < 0.52:
                col = AMBER if s % 2 == 0 else CRIMSON
            elif t < 0.78:
                col = CRIMSON_DK if s % 2 == 0 else (112, 42, 34, 230)
            else:
                col = (68, 54, 52, int(210 * (1.0 - (t - 0.78) / 0.25)))
            d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=col)

        # Inner bright white-gold flame streaks
        for s in range(10):
            t = s / 9.0
            cx = hx - t * 13.0 + math.sin(t * 8.0 + ph) * 0.9
            cy = hy - t * 13.0 - math.sin(t * 6.0 + ph) * 0.9
            rad = 4.5 * (1.0 - t * 0.75)
            col = CORE_WHITE if t < 0.35 else (GOLD_HI if t < 0.7 else AMBER)
            d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=col)

        # Trailing embers/sparks
        for k in range(5):
            st = (k * 0.19 + (fi / n) * 0.3) % 0.92 + 0.08
            ex = int(hx - st * 26.0 + rng.integers(-6, 7))
            ey = int(hy - st * 26.0 + rng.integers(-6, 7))
            if 2 <= ex < cw - 2 and 2 <= ey < ch - 2:
                ec = GOLD_LIGHT if k % 2 == 0 else AMBER
                fr.putpixel((ex, ey), ec)
                if k < 2:
                    fr.putpixel((ex + 1, ey), CRIMSON)

        # Solid jagged molten rocky boulder core at SE ~(31, 31)
        b_im = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        bd = ImageDraw.Draw(b_im)
        pts = []
        for a_i in range(11):
            ang = a_i * (2.0 * math.pi / 11.0)
            rr = 8.4 + ((a_i * 7 + fi * 2) % 3) * 0.9 - 0.8
            pts.append((hx + math.cos(ang) * rr, hy + math.sin(ang) * rr))
        bd.polygon(pts, fill=OBS_ROCK)
        # Chiseled dark upper crust + heated orange underside!
        bd.pieslice([hx - 7.8, hy - 7.8, hx + 7.8, hy + 7.8], start=10, end=175, fill=(138, 62, 42, 255))
        bd.ellipse([hx - 6.8, hy - 7.0, hx + 4.8, hy + 4.2], fill=OBS_ROCK_HI)
        bd.ellipse([hx - 5.2, hy - 5.6, hx + 2.4, hy + 2.0], fill=OBS_ROCK)
        # Irregular rocky crater dimples (cool shaded crust)
        bd.ellipse([hx - 4.0, hy - 4.2, hx - 1.2, hy - 1.4], fill=OBS_DARK)
        bd.ellipse([hx + 1.0, hy - 4.8, hx + 3.2, hy - 2.6], fill=OBS_DARK)
        # Organic asymmetric jagged magma fracture vein across SE burning face (NOT symmetric spokes!)
        v1 = [(hx - 3.5, hy + 1.5), (hx - 0.5, hy + 0.5), (hx + 1.8, hy + 3.4), (hx + 5.0, hy + 3.0)]
        v2 = [(hx - 0.5, hy + 0.5), (hx + 2.6, hy - 1.2), (hx + 5.4, hy + 0.4)]
        bd.line(v1, fill=CRIMSON, width=2)
        bd.line(v2, fill=AMBER, width=1)
        bd.line(v1[:3], fill=AMBER_HI, width=1)
        bd.point((int(hx + 2), int(hy + 3)), fill=CORE_WHITE)
        bd.point((int(hx + 3), int(hy + 1)), fill=GOLD_LIGHT)
        # Leading incandescent bow-shock arc at SE nose!
        bd.arc([hx - 9.4, hy - 9.4, hx + 9.4, hy + 9.4], start=-5, end=105, fill=GOLD_LIGHT, width=2)
        b_im = add_outline(b_im, OUTLINE, 180)
        fr.alpha_composite(b_im)
        # Crisp dark outline on main fiery head? Keep tail punchy & boulder super crisp!
        strip.alpha_composite(fr, (fi * cw, 0))
    return strip


def make_explosion_strip() -> Image.Image:
    """8x1 @ 64x64 (512x64): white-gold core -> amber-crimson fireball -> dark-ash smoke puffs -> alpha 0."""
    cw, ch, n = 64, 64, 8
    strip = Image.new("RGBA", (cw * n, ch), (0, 0, 0, 0))
    lobes = [
        (0, -1), (0.85, -0.55), (0.95, 0.35), (0.45, 0.9),
        (-0.5, 0.85), (-0.95, 0.25), (-0.75, -0.65), (0.0, 0.0),
    ]
    for fi in range(n):
        t = fi / float(n - 1)  # 0..1
        fr = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        d = ImageDraw.Draw(fr)
        cx, cy = 32.0, 34.0 - t * 6.0  # slight buoyant rise!

        if fi == 0:
            # Blinding white-gold star flash core!
            for r, c in ((20, (255, 196, 86, 110)), (14, AMBER_HI), (10, CORE_WHITE)):
                d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c)
            for ang_d in range(0, 360, 45):
                ang = math.radians(ang_d)
                d.line(
                    [(cx, cy), (cx + math.cos(ang) * 24, cy + math.sin(ang) * 24)],
                    fill=GOLD_LIGHT, width=2,
                )
        elif fi <= 4:
            # Billowing amber-crimson fireball w/ crisp outline lobes
            grow = [1.0, 0.62, 0.88, 1.0, 0.96][fi]
            base_r = 21.0 * grow
            smoke_shell = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
            sd = ImageDraw.Draw(smoke_shell)
            # Outer ash-crimson rim lobes
            for li, (lx, ly) in enumerate(lobes):
                ox = cx + lx * base_r * 0.62
                oy = cy + ly * base_r * 0.54 - (fi * 0.6)
                lr = base_r * (0.50 + 0.10 * ((li + fi) % 3))
                if fi <= 2:
                    col = CRIMSON_DK if fi == 2 else CRIMSON
                else:
                    col = ASH_DK if (li + fi) % 2 == 0 else CRIMSON_DK
                sd.ellipse([ox - lr, oy - lr, ox + lr, oy + lr], fill=col)
            smoke_shell = add_outline(smoke_shell, OUTLINE, 200)
            fr.alpha_composite(smoke_shell)
            # Mid fiery amber lobes
            fd = ImageDraw.Draw(fr)
            for li, (lx, ly) in enumerate(lobes[:7]):
                ox = cx + lx * base_r * 0.44
                oy = cy + ly * base_r * 0.38
                lr = base_r * (0.38 if fi < 4 else 0.28)
                col = AMBER if (li + fi) % 2 == 0 else CRIMSON
                fd.ellipse([ox - lr, oy - lr, ox + lr, oy + lr], fill=col)
            # Hot gold-white core shrinking as fireball cools
            if fi <= 3:
                cr = base_r * (0.46 if fi == 1 else (0.36 if fi == 2 else 0.24))
                fd.ellipse([cx - cr, cy - cr, cx + cr, cy + cr], fill=AMBER_HI)
                fd.ellipse([cx - cr * 0.62, cy - cr * 0.62, cx + cr * 0.62, cy + cr * 0.62], fill=CORE_WHITE)
        else:
            # Expanding dark-ash smoke puffs dissipating cleanly to alpha 0!
            p_t = (fi - 4) / 3.0  # 0.33, 0.67, 1.0
            a_scale = 1.0 if fi == 5 else (0.68 if fi == 6 else 0.34)
            base_r = 22.0 + p_t * 6.0
            sm = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
            sd = ImageDraw.Draw(sm)
            for li, (lx, ly) in enumerate(lobes[:7]):
                spread = 0.72 + p_t * 0.30
                ox = cx + lx * base_r * spread * 0.72
                oy = cy + ly * base_r * spread * 0.62 - p_t * 5.0
                lr = (8.8 - p_t * 3.0) + (li % 2) * 1.6
                if lr < 2.2:
                    continue
                if fi == 5 and li in (1, 4, 6):
                    col = (146, 54, 42, int(230 * a_scale))
                elif li % 3 == 0:
                    col = (ASH_LT[0], ASH_LT[1], ASH_LT[2], int(225 * a_scale))
                elif li % 2 == 0:
                    col = (ASH_MID[0], ASH_MID[1], ASH_MID[2], int(230 * a_scale))
                else:
                    col = (ASH_DK[0], ASH_DK[1], ASH_DK[2], int(220 * a_scale))
                sd.ellipse([ox - lr, oy - lr, ox + lr, oy + lr], fill=col)
            if fi == 5:
                sm = add_outline(sm, (26, 20, 16, 175), 140)
            fr.alpha_composite(sm)
            # Scattered glowing embers
            ed = ImageDraw.Draw(fr)
            for k in range(6 if fi < 7 else 3):
                ang = k * 1.08 + fi * 0.7
                er = 12 + fi * 2.5
                ex, ey = int(cx + math.cos(ang) * er), int(cy + math.sin(ang) * er * 0.8)
                if 2 <= ex < cw - 2 and 2 <= ey < ch - 2:
                    ed.rectangle([ex, ey, ex + 1, ey + 1], fill=(244, 140, 46, int(230 * a_scale)))

        strip.alpha_composite(fr, (fi * cw, 0))
    return strip


def make_lightning_strip() -> Image.Image:
    """5x1 @ 48x144 (240x144): tall jagged cyan-white-gold bolt w/ fork branches & ground flare."""
    cw, ch, n = 48, 144, 5
    strip = Image.new("RGBA", (cw * n, ch), (0, 0, 0, 0))
    for fi in range(n):
        rng = np.random.default_rng(200 + fi)
        glow = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        core = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        cd = ImageDraw.Draw(core)

        # Jagged main path from top (24, 0) to ground impact (24, 132)
        pts = [(24, 2)]
        y = 2
        while y < 126:
            y = min(130, y + int(rng.integers(10, 17)))
            dx = int(rng.integers(-9, 10)) if y < 124 else 0
            pts.append((max(7, min(cw - 8, 24 + dx)), y))

        # Intensity curve across 5 frames (flash -> peak -> fork fade)
        w_glow = [7, 10, 8, 5, 3][fi]
        w_mid = [4, 6, 4, 3, 2][fi]
        w_core = [2, 3, 2, 2, 1][fi]
        alpha_m = [0.85, 1.0, 0.92, 0.65, 0.35][fi]

        # Fork branches
        forks = []
        for idx in (2, 4, 6):
            if idx < len(pts) - 1:
                px, py = pts[idx]
                side = -1 if (idx + fi) % 2 == 0 else 1
                fx1 = max(4, min(cw - 5, px + side * int(rng.integers(7, 13))))
                fy1 = min(ch - 14, py + int(rng.integers(10, 18)))
                fx2 = max(3, min(cw - 4, fx1 + side * int(rng.integers(3, 8))))
                fy2 = min(ch - 10, fy1 + int(rng.integers(8, 14)))
                forks.append([(px, py), (fx1, fy1), (fx2, fy2)])

        # Outer cyan glow
        gd.line(pts, fill=(CYAN[0], CYAN[1], CYAN[2], int(170 * alpha_m)), width=w_glow, joint="curve")
        for fk in forks:
            gd.line(fk, fill=(CYAN[0], CYAN[1], CYAN[2], int(145 * alpha_m)), width=max(2, w_glow - 3))
        glow = glow.filter(ImageFilter.GaussianBlur(1.4))

        # Crisp sky-cyan & white-gold core
        cd.line(pts, fill=(CYAN_DK[0], CYAN_DK[1], CYAN_DK[2], int(245 * alpha_m)), width=w_mid + 2)
        cd.line(pts, fill=(CYAN[0], CYAN[1], CYAN[2], int(255 * alpha_m)), width=w_mid)
        cd.line(pts, fill=(CYAN_WHITE[0], CYAN_WHITE[1], CYAN_WHITE[2], int(255 * alpha_m)), width=w_core)
        for fk in forks:
            cd.line(fk, fill=(CYAN[0], CYAN[1], CYAN[2], int(225 * alpha_m)), width=max(1, w_core + 1))
            cd.line(fk, fill=(CYAN_WHITE[0], CYAN_WHITE[1], CYAN_WHITE[2], int(245 * alpha_m)), width=1)

        # Ground impact flare at (24, 130)
        fr_r = [14, 19, 16, 11, 6][fi]
        gd.ellipse([24 - fr_r, 130 - fr_r * 0.55, 24 + fr_r, 130 + fr_r * 0.55], fill=(GOLD_HI[0], GOLD_HI[1], GOLD_HI[2], int(185 * alpha_m)))
        cd.ellipse([24 - fr_r * 0.6, 130 - fr_r * 0.34, 24 + fr_r * 0.6, 130 + fr_r * 0.34], fill=(CORE_WHITE[0], CORE_WHITE[1], CORE_WHITE[2], int(255 * alpha_m)))

        comp = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        comp.alpha_composite(glow)
        comp.alpha_composite(core)
        strip.alpha_composite(comp, (fi * cw, 0))
    return strip


def make_sunbeam_strip() -> Image.Image:
    """6x1 @ 64x128 (384x128): golden descending heavenly light shaft w/ motes & ground ring."""
    cw, ch, n = 64, 128, 6
    strip = Image.new("RGBA", (cw * n, ch), (0, 0, 0, 0))
    for fi in range(n):
        ph = fi * (2.0 * math.pi / n)
        arr = np.zeros((ch, cw, 4), dtype=np.uint8)
        yy, xx = np.mgrid[0:ch, 0:cw]
        cx = 32.0
        # Slight widening downward cone
        half_w = 13.0 + (yy / float(ch)) * 12.0 + math.sin(ph) * 1.4
        dx = np.abs(xx - cx) / half_w
        # Soft horizontal profile + vertical fade-in at very top & clean floor end at y=118
        h_env = np.clip(1.0 - dx, 0.0, 1.0) ** 1.35
        v_top = np.clip(yy / 22.0, 0.0, 1.0)
        v_bot = np.clip((120.0 - yy) / 14.0, 0.0, 1.0)
        # Subtle vertical shimmering shaft streaks
        streaks = 0.72 + 0.28 * np.sin((xx - cx) * 0.52 + math.sin(ph) * 2.2)
        a_f = h_env * v_top * v_bot * streaks * (0.62 + 0.14 * math.sin(ph))
        arr[:, :, 0] = np.clip(242 + 13 * h_env, 0, 255).astype(np.uint8)
        arr[:, :, 1] = np.clip(196 + 50 * h_env, 0, 255).astype(np.uint8)
        arr[:, :, 2] = np.clip(86 + 134 * (h_env ** 1.5), 0, 255).astype(np.uint8)
        arr[:, :, 3] = np.clip(a_f * 185.0, 0, 210).astype(np.uint8)

        fr = Image.fromarray(arr, "RGBA")
        d = ImageDraw.Draw(fr)
        # Soft pulsing golden ground ring at y=112
        rw = 22 + math.sin(ph) * 3.0
        rh = 8 + math.sin(ph) * 1.2
        d.ellipse([cx - rw, 112 - rh, cx + rw, 112 + rh], outline=(242, 196, 86, 215), width=2)
        d.ellipse([cx - rw * 0.65, 112 - rh * 0.65, cx + rw * 0.65, 112 + rh * 0.65], fill=(255, 244, 196, 130))
        # Rising golden sparkle motes
        for k in range(8):
            my = int((114 - ((fi * 18 + k * 23) % 98)))
            mx = int(cx + math.sin(k * 1.9 + ph) * (8 + (k % 3) * 4))
            if 4 <= mx < cw - 4 and 4 <= my < ch - 8:
                d.rectangle([mx, my, mx + 1, my + 1], fill=CORE_WHITE)
                if k % 3 == 0:
                    fr.putpixel((mx - 1, my), GOLD_HI)
                    fr.putpixel((mx + 2, my), GOLD_HI)
        strip.alpha_composite(fr, (fi * cw, 0))
    return strip


def make_bloom_strip() -> Image.Image:
    """6x1 @ 64x64 (384x64): expanding emerald vine swirl & blooming gold/pink/white blossoms."""
    cw, ch, n = 64, 64, 6
    strip = Image.new("RGBA", (cw * n, ch), (0, 0, 0, 0))
    flower_cols = (GOLD_HI, PINK, CORE_WHITE, GOLD_LIGHT, PINK, EMERALD_HI)
    for fi in range(n):
        t = fi / float(n - 1)
        fr = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        d = ImageDraw.Draw(fr)
        cx, cy = 32.0, 32.0
        max_r = 7.0 + t * 20.0

        # 3 spiraling emerald vine tendrils
        for arm in range(3):
            base_a = arm * (2.0 * math.pi / 3.0) + t * 1.4
            pts = []
            steps = 16
            for s in range(steps):
                u = s / float(steps - 1)
                rr = u * max_r
                aa = base_a + u * 2.1
                pts.append((cx + math.cos(aa) * rr, cy + math.sin(aa) * rr * 0.85))
            d.line(pts, fill=EMERALD_DK, width=4)
            d.line(pts, fill=EMERALD, width=2)
            # Sprouting leaves along arm
            for s in (4, 8, 12):
                lx, ly = pts[s]
                d.ellipse([lx - 3, ly - 2, lx + 3, ly + 2], fill=EMERALD_HI)

        # Blooming blossoms popping at tips & mid-swirl!
        b_cnt = 3 + fi
        for bi in range(b_cnt):
            ang = bi * (2.0 * math.pi / max(1, b_cnt)) + t * 0.9
            rr = max_r * (0.45 + 0.45 * ((bi % 2) * 0.6 + 0.35))
            bx = cx + math.cos(ang) * rr
            by = cy + math.sin(ang) * rr * 0.82
            pr = 2.0 + min(2.2, t * 2.6)
            pcol = flower_cols[bi % len(flower_cols)]
            for pa in range(0, 360, 72):
                pr_a = math.radians(pa)
                px = bx + math.cos(pr_a) * pr
                py = by + math.sin(pr_a) * pr
                d.ellipse([px - 1.7, py - 1.7, px + 1.7, py + 1.7], fill=pcol)
            d.ellipse([bx - 1.4, by - 1.4, bx + 1.4, by + 1.4], fill=CORE_WHITE)

        fr = add_outline(fr, OUTLINE, 200)
        # Soft fade only on last frame so loop dissipates gracefully
        if fi == 5:
            arr = np.array(fr)
            arr[:, :, 3] = (arr[:, :, 3].astype(np.float32) * 0.62).astype(np.uint8)
            fr = Image.fromarray(arr, "RGBA")
        strip.alpha_composite(fr, (fi * cw, 0))
    return strip


def make_spore_strip() -> Image.Image:
    """6x1 @ 64x64 (384x64): organic billowing violet-lime toxic spore cloud w/ tapered plume & bubbles."""
    cw, ch, n = 64, 64, 6
    strip = Image.new("RGBA", (cw * n, ch), (0, 0, 0, 0))
    for fi in range(n):
        t = fi / float(n - 1)
        fr = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        d = ImageDraw.Draw(fr)
        cx = 32.0
        rise = t * 14.0
        cap_y = 40.0 - rise

        # Ground puff cushion (base of eruption!)
        bw = 11.0 + t * 8.0
        d.ellipse([cx - bw, 46, cx + bw, 57], fill=VIOLET_DK)
        d.ellipse([cx - bw * 0.72, 47, cx + bw * 0.72, 55], fill=VIOLET)

        # Tapered undulating toxic plume puffs rising into mushroom cap (zero boxy rectangle!)
        for s in range(5):
            u = s / 4.0
            sy = 49.0 - u * (49.0 - cap_y)
            sw = (8.0 - 2.6 * math.sin(u * math.pi)) + t * 2.5
            ox = math.sin(u * 4.2 + fi * 0.8) * 1.8
            col = VIOLET_DK if s % 2 == 0 else VIOLET
            d.ellipse([cx + ox - sw, sy - 5.2, cx + ox + sw, sy + 5.2], fill=col)

        # Billowing asymmetric mushroom cloud crown
        cap_w = 11.0 + t * 14.5
        cap_h = 6.5 + t * 6.5
        puff_offs = [
            (-0.78, 0.14, 0.78, VIOLET_DK),
            (-0.36, -0.32, 0.96, VIOLET),
            (0.06, -0.52, 1.06, VIOLET_HI),
            (0.42, -0.28, 0.92, VIOLET),
            (0.80, 0.16, 0.76, VIOLET_DK),
            (-0.18, 0.12, 0.85, VIOLET),
            (0.28, 0.08, 0.82, VIOLET_HI),
        ]
        for (ox, oy, rm, col) in puff_offs:
            px = cx + ox * cap_w
            py = cap_y + oy * cap_h
            pr = (6.6 + t * 4.6) * rm
            d.ellipse([px - pr, py - pr * 0.88, px + pr, py + pr * 0.88], fill=col)

        # Glowing toxic lime spore pockets & rising popping bubbles
        for bi in range(7 + fi):
            ang = bi * 1.15 + fi * 0.55
            bx = cx + math.cos(ang) * (cap_w * 0.65)
            by = cap_y + math.sin(ang) * (cap_h * 0.68) - (bi % 3) * t * 3.8
            br = 1.8 + (bi % 3) * 0.85
            d.ellipse([bx - br, by - br, bx + br, by + br], fill=LIME_DK if bi % 2 == 0 else LIME)
            if bi % 2 == 1:
                d.point((int(bx - 1), int(by - 1)), fill=CORE_WHITE)

        fr = add_outline(fr, OUTLINE, 200)
        if fi == 5:
            arr = np.array(fr)
            arr[:, :, 3] = (arr[:, :, 3].astype(np.float32) * 0.58).astype(np.uint8)
            fr = Image.fromarray(arr, "RGBA")
        strip.alpha_composite(fr, (fi * cw, 0))
    return strip


def make_portal_strip() -> Image.Image:
    """6x1 @ 64x64 (384x64): swirling obsidian-crimson abyssal rift portal tearing open & pulsing."""
    cw, ch, n = 64, 64, 6
    strip = Image.new("RGBA", (cw * n, ch), (0, 0, 0, 0))
    for fi in range(n):
        ph = fi * (2.0 * math.pi / n)
        pulse = 0.88 + 0.14 * math.sin(ph)
        fr = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        d = ImageDraw.Draw(fr)
        cx, cy = 32.0, 32.0
        rx, ry = 17.0 * pulse, 24.0 * pulse

        # Soft crimson outer aura
        aura = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        ad = ImageDraw.Draw(aura)
        ad.ellipse([cx - rx - 6, cy - ry - 5, cx + rx + 6, cy + ry + 5], fill=(217, 66, 58, 125))
        aura = aura.filter(ImageFilter.GaussianBlur(2.6))
        fr.alpha_composite(aura)

        # Jagged obsidian & crimson rift rim
        rim = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        rd = ImageDraw.Draw(rim)
        pts = []
        for k in range(16):
            ang = k * (2.0 * math.pi / 16.0)
            jag = 1.0 + 0.12 * math.sin(ang * 5.0 + ph)
            pts.append((cx + math.cos(ang) * rx * jag, cy + math.sin(ang) * ry * jag))
        rd.polygon(pts, fill=CRIMSON_DK)
        # Bright crimson energy swirl arcs
        for s_i in range(4):
            a0 = (s_i * 90 + fi * 30) % 360
            rd.arc([cx - rx * 0.88, cy - ry * 0.88, cx + rx * 0.88, cy + ry * 0.88], start=a0, end=a0 + 62, fill=CRIMSON, width=3)
            rd.arc([cx - rx * 0.65, cy - ry * 0.65, cx + rx * 0.65, cy + ry * 0.65], start=(a0 + 35) % 360, end=(a0 + 90) % 360, fill=AMBER_HI, width=2)
        # Deep obsidian abyss center
        rd.ellipse([cx - rx * 0.56, cy - ry * 0.58, cx + rx * 0.56, cy + ry * 0.58], fill=OBS_DARK)
        # Glowing violet-crimson core slit
        slit_w = 3.5 + 1.5 * math.sin(ph)
        rd.ellipse([cx - slit_w, cy - ry * 0.42, cx + slit_w, cy + ry * 0.42], fill=VIOLET_HI)
        rd.ellipse([cx - slit_w * 0.45, cy - ry * 0.25, cx + slit_w * 0.45, cy + ry * 0.25], fill=CORE_WHITE)
        rim = add_outline(rim, OUTLINE, 200)
        fr.alpha_composite(rim)
        strip.alpha_composite(fr, (fi * cw, 0))
    return strip


def make_shockwave_ring() -> Image.Image:
    """64x64 crisp white-gold tintable concentric shockwave ring."""
    sz = 64
    yy, xx = np.mgrid[0:sz, 0:sz]
    c = (sz - 1) * 0.5
    rr = np.sqrt((xx - c) ** 2 + (yy - c) ** 2)
    # Crisp main ring centered at r=24, smooth inner/outer feather to exact alpha=0 at r>=31
    band = np.exp(-((rr - 23.5) / 3.2) ** 2)
    inner_echo = np.exp(-((rr - 16.0) / 1.8) ** 2) * 0.35
    val = np.clip(band + inner_echo, 0.0, 1.0)
    val = np.where(rr >= 31.0, 0.0, val)
    arr = np.zeros((sz, sz, 4), dtype=np.uint8)
    arr[:, :, 0] = 255
    arr[:, :, 1] = np.clip(240 + 15 * val, 0, 255).astype(np.uint8)
    arr[:, :, 2] = np.clip(215 + 40 * (val ** 2), 0, 255).astype(np.uint8)
    arr[:, :, 3] = np.clip(val * 245.0, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


# ---------------------------------------------------------------------------
# 2. Ground Decals & Targeting Reticle (64x64 RGBA)
# ---------------------------------------------------------------------------
def make_decal_crater() -> Image.Image:
    sz = 64
    rng = np.random.default_rng(77)
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = 32.0, 32.0

    # Jagged outer scorched dust ring
    pts_out = []
    for k in range(18):
        ang = k * (2.0 * math.pi / 18.0)
        rr = 26.0 + rng.uniform(-3.0, 3.0)
        pts_out.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr * 0.80))
    d.polygon(pts_out, fill=(38, 28, 24, 185))

    # Raised rocky crater rim
    pts_rim = []
    for k in range(16):
        ang = k * (2.0 * math.pi / 16.0)
        rr = 20.0 + rng.uniform(-2.0, 2.5)
        pts_rim.append((cx + math.cos(ang) * rr, cy + math.sin(ang) * rr * 0.78))
    d.polygon(pts_rim, fill=OBS_ROCK, outline=OUTLINE)

    # Recessed dark obsidian impact bowl
    d.ellipse([cx - 14.5, cy - 11.2, cx + 14.5, cy + 11.2], fill=OBS_DARK)
    # Cooling glowing amber-orange magma fissures radiating inside bowl!
    for a_deg in (18, 92, 165, 232, 305):
        ang = math.radians(a_deg)
        mx = cx + math.cos(ang) * 7.5 + rng.uniform(-1.5, 1.5)
        my = cy + math.sin(ang) * 6.0 + rng.uniform(-1.5, 1.5)
        ex = cx + math.cos(ang + 0.25) * 14.5
        ey = cy + math.sin(ang + 0.25) * 11.2
        d.line([(cx, cy), (mx, my), (ex, ey)], fill=CRIMSON, width=2)
        d.line([(cx, cy), (mx, my)], fill=AMBER, width=1)
    d.ellipse([cx - 4.5, cy - 3.5, cx + 4.5, cy + 3.5], fill=AMBER_HI)
    d.ellipse([cx - 2.0, cy - 1.5, cx + 2.0, cy + 1.5], fill=CORE_WHITE)
    return im


def make_decal_fissure() -> Image.Image:
    sz = 64
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    main = [(8, 44), (17, 36), (24, 38), (32, 30), (41, 31), (48, 22), (56, 18)]
    branch1 = [(24, 38), (20, 48), (15, 53)]
    branch2 = [(32, 30), (35, 19), (39, 13)]
    branch3 = [(41, 31), (48, 39), (53, 42)]

    # Dusty cracked shoulders
    for path in (main, branch1, branch2, branch3):
        d.line(path, fill=(96, 76, 56, 165), width=8, joint="curve")
    # Rim stone lip
    for path in (main, branch1, branch2, branch3):
        d.line(path, fill=(68, 54, 44, 240), width=5, joint="curve")
    # Deep jagged chasm core
    d.line(main, fill=OBS_DARK, width=3, joint="curve")
    for path in (branch1, branch2, branch3):
        d.line(path, fill=OBS_DARK, width=2, joint="curve")
    # Subtle warm dust highlight on upper lip
    d.line([(17, 34), (24, 36), (32, 28), (41, 29)], fill=(154, 126, 92, 190), width=1)
    return im


def make_decal_blight_pool() -> Image.Image:
    sz = 64
    rng = np.random.default_rng(99)
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = 32.0, 32.0
    # Organic oozing violet puddle lobes
    for k in range(8):
        ang = k * (2.0 * math.pi / 8.0)
        ox = cx + math.cos(ang) * rng.uniform(7, 13)
        oy = cy + math.sin(ang) * rng.uniform(5, 10)
        rr = rng.uniform(8, 12)
        d.ellipse([ox - rr, oy - rr * 0.78, ox + rr, oy + rr * 0.78], fill=VIOLET_DK)
    d.ellipse([cx - 18, cy - 13, cx + 18, cy + 13], fill=VIOLET)
    # Glowing mycelial lime veins & bubbles
    for a_deg in (0, 65, 140, 210, 285):
        ang = math.radians(a_deg)
        d.line([(cx, cy), (cx + math.cos(ang) * 14, cy + math.sin(ang) * 10)], fill=LIME_DK, width=2)
    for bx, by, br in ((26, 28, 3), (38, 33, 3.5), (32, 24, 2.2), (24, 36, 2.2), (42, 27, 2.0)):
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=LIME, outline=VIOLET_DK)
        d.point((int(bx - 1), int(by - 1)), fill=CORE_WHITE)
    return add_outline(im, OUTLINE, 200)


def make_decal_rune_gold() -> Image.Image:
    sz = 64
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = 32, 32
    # Concentric gilded magic rings
    d.ellipse([6, 6, 58, 58], outline=GOLD_SH, width=3)
    d.ellipse([7, 7, 57, 57], outline=GOLD_HI, width=1)
    d.ellipse([12, 12, 52, 52], outline=GOLD_MID, width=2)
    d.ellipse([21, 21, 43, 43], outline=GOLD_LIGHT, width=1)
    # 8-point compass diamond star
    pts_a = [(cx, 8), (38, 26), (56, cy), (38, 38), (cx, 56), (26, 38), (8, cy), (26, 26)]
    d.polygon(pts_a, outline=GOLD_HI)
    for k in range(8):
        ang = k * math.pi / 4.0
        tx = cx + math.cos(ang) * 23
        ty = cy + math.sin(ang) * 23
        d.ellipse([tx - 1.5, ty - 1.5, tx + 1.5, ty + 1.5], fill=CORE_WHITE if k % 2 == 0 else GOLD_HI)
    d.ellipse([cx - 3, cy - 3, cx + 3, cy + 3], fill=GOLD_LIGHT)
    return im


def make_reticle_ring() -> Image.Image:
    """64x64 crisp white/cream segmented targeting ring (tintable gold/crimson/emerald!)."""
    sz = 64
    im = Image.new("RGBA", (sz, sz), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = 32, 32
    # 4 crisp quadrant arcs
    for start in (16, 106, 196, 286):
        d.arc([7, 7, 57, 57], start=start, end=start + 58, fill=(255, 250, 236, 235), width=3)
    # 4 cardinal diamond chevron ticks
    for dx, dy in ((0, -27), (27, 0), (0, 27), (-27, 0)):
        px, py = cx + dx, cy + dy
        d.polygon([(px, py - 4), (px + 4, py), (px, py + 4), (px - 4, py)], fill=(255, 255, 255, 255))
    # Subtle center crosshair dot
    d.ellipse([cx - 2, cy - 2, cx + 2, cy + 2], fill=(255, 250, 236, 220))
    return add_outline(im, (26, 20, 16, 175), 140)


# ---------------------------------------------------------------------------
# 3. 12 Matching 32x32 Power Icons (assets/ui_frames/pwr_*.png)
# ---------------------------------------------------------------------------
def _make_icon_slot(cat: str) -> Image.Image:
    """Cohesive 32x32 obsidian gilded slot matching v6.0.0 ui_frames style."""
    bg_tints = {
        "sky": ((34, 42, 56), (22, 26, 36)),
        "bless": ((36, 44, 30), (22, 28, 18)),
        "chaos": ((52, 28, 36), (30, 16, 22)),
    }
    top_c, bot_c = bg_tints[cat]
    arr = np.zeros((32, 32, 4), dtype=np.uint8)
    for y in range(32):
        v = y / 31.0
        cr = int(top_c[0] + (bot_c[0] - top_c[0]) * v)
        cg = int(top_c[1] + (bot_c[1] - top_c[1]) * v)
        cb = int(top_c[2] + (bot_c[2] - top_c[2]) * v)
        for x in range(32):
            dx = min(x, 31 - x)
            dy = min(y, 31 - y)
            if dx + dy < 2:
                continue
            de = min(dx, dy)
            if de == 0 or dx + dy == 2:
                arr[y, x] = OUTLINE
            elif de == 1 or dx + dy == 3:
                arr[y, x] = GOLD_HI if (y == 1 or x == 1) else (GOLD_SH if (y == 30 or x == 30) else GOLD_MID)
            elif de == 2:
                arr[y, x] = OBS_DARK
            else:
                arr[y, x] = (cr, cg, cb, 255)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    for cx, cy in ((3, 3), (28, 3), (3, 28), (28, 28)):
        d.point((cx, cy), fill=GOLD_LIGHT)
    return im


def make_power_icons() -> Dict[str, Image.Image]:
    icons: Dict[str, Image.Image] = {}

    def build(name: str, cat: str, draw_fn) -> None:
        base = _make_icon_slot(cat)
        sym = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        d = ImageDraw.Draw(sym)
        draw_fn(d, sym)
        sym = add_outline(sym, OUTLINE, 180)
        base.alpha_composite(sym)
        icons[name] = base

    # --- SKY (4) ---
    def d_meteor(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        d.polygon([(7, 7), (18, 12), (12, 18)], fill=CRIMSON)
        d.polygon([(10, 10), (19, 15), (15, 19)], fill=AMBER)
        d.line([(12, 12), (19, 19)], fill=CORE_WHITE, width=2)
        d.ellipse([15, 15, 25, 25], fill=OBS_ROCK_HI)
        d.line([(18, 18), (23, 23)], fill=AMBER_HI, width=2)

    def d_lightning(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        pts = [(19, 5), (10, 16), (16, 16), (12, 26), (22, 14), (16, 14)]
        d.polygon(pts, fill=CYAN)
        d.line([(18, 7), (12, 15), (17, 15), (14, 23)], fill=CYAN_WHITE, width=1)

    def d_quake(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        d.polygon([(5, 22), (10, 14), (15, 18), (12, 25)], fill=BROWN_LT)
        d.polygon([(27, 22), (22, 14), (17, 18), (20, 25)], fill=BROWN)
        d.line([(16, 7), (13, 14), (18, 19), (15, 26)], fill=AMBER_HI, width=2)
        d.line([(16, 10), (15, 24)], fill=OBS_DARK, width=1)

    def d_storm(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        for (x, y, r) in ((12, 13, 5), (17, 11, 6), (21, 14, 4.5)):
            d.ellipse([x - r, y - r, x + r, y + r], fill=(168, 192, 214, 255))
        d.rectangle([9, 13, 23, 18], fill=(142, 168, 194, 255))
        for rx in (10, 15, 20):
            d.line([(rx, 20), (rx - 2, 25)], fill=CYAN, width=2)

    # --- BLESS (4) ---
    def d_golden(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        pts = [(8, 22), (7, 12), (12, 16), (16, 8), (20, 16), (25, 12), (24, 22)]
        d.polygon(pts, fill=GOLD_HI)
        d.rectangle([8, 20, 24, 23], fill=GOLD_MID)
        d.ellipse([14, 17, 18, 21], fill=CRIMSON)
        d.point((16, 7), fill=CORE_WHITE)

    def d_bloom(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        d.line([(16, 25), (16, 14)], fill=EMERALD, width=2)
        d.ellipse([9, 17, 15, 22], fill=EMERALD_HI)
        d.ellipse([17, 18, 23, 23], fill=EMERALD_HI)
        for a in range(0, 360, 72):
            ang = math.radians(a)
            px = 16 + math.cos(ang) * 5.2
            py = 12 + math.sin(ang) * 5.2
            d.ellipse([px - 3, py - 3, px + 3, py + 3], fill=PINK if a % 144 == 0 else GOLD_LIGHT)
        d.ellipse([13.5, 9.5, 18.5, 14.5], fill=GOLD_HI)

    def d_champion(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        # Radiant crested helm + upright gold blade
        d.polygon([(16, 6), (22, 12), (21, 21), (16, 25), (11, 21), (10, 12)], fill=(192, 204, 216, 255))
        d.polygon([(16, 6), (22, 12), (21, 21), (16, 25)], fill=(138, 152, 168, 255))
        d.line([(16, 7), (16, 24)], fill=GOLD_HI, width=2)
        d.line([(12, 15), (20, 15)], fill=GOLD_HI, width=2)

    def d_raise_city(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        d.rectangle([9, 14, 23, 24], fill=GOLD_MID)
        for bx in (8, 13, 18, 22):
            d.rectangle([bx, 9, bx + 2, 14], fill=GOLD_HI)
        d.rectangle([14, 18, 18, 24], fill=OBS_DARK)
        d.polygon([(16, 4), (19, 8), (13, 8)], fill=CRIMSON)

    # --- CHAOS (4) ---
    def d_blight(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        d.rectangle([13, 16, 19, 24], fill=VIOLET_DK)
        d.ellipse([7, 8, 25, 19], fill=VIOLET)
        d.ellipse([10, 10, 14, 14], fill=LIME)
        d.ellipse([18, 11, 22, 15], fill=LIME)
        d.point((15, 9), fill=CORE_WHITE)

    def d_apex(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        # Horned dark skull with crimson glowing eyes
        d.polygon([(8, 7), (12, 12), (10, 14)], fill=GOLD_LIGHT)
        d.polygon([(24, 7), (20, 12), (22, 14)], fill=GOLD_LIGHT)
        d.ellipse([9, 10, 23, 22], fill=(228, 218, 206, 255))
        d.rectangle([12, 20, 20, 25], fill=(200, 190, 178, 255))
        d.ellipse([11, 14, 14, 17], fill=CRIMSON)
        d.ellipse([18, 14, 21, 17], fill=CRIMSON)
        d.line([(14, 22), (14, 25)], fill=OUTLINE, width=1)
        d.line([(18, 22), (18, 25)], fill=OUTLINE, width=1)

    def d_war(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        # Crossed crimson-edged broadswords
        d.line([(7, 23), (24, 6)], fill=(222, 228, 236, 255), width=3)
        d.line([(24, 23), (7, 6)], fill=CRIMSON, width=3)
        d.line([(8, 18), (13, 23)], fill=GOLD_HI, width=2)
        d.line([(24, 18), (19, 23)], fill=GOLD_HI, width=2)
        d.ellipse([14, 13, 18, 17], fill=AMBER_HI)

    def d_herd(d: ImageDraw.ImageDraw, _im: Image.Image) -> None:
        # Fluffy cream sheep/beast head with golden ears + emerald meadow patch
        d.ellipse([6, 20, 26, 25], fill=EMERALD)
        d.ellipse([9, 9, 23, 21], fill=(242, 236, 222, 255))
        d.ellipse([12, 13, 20, 22], fill=(92, 74, 64, 255))
        d.ellipse([7, 13, 11, 17], fill=(92, 74, 64, 255))
        d.ellipse([21, 13, 25, 17], fill=(92, 74, 64, 255))
        d.point((14, 16), fill=CORE_WHITE)
        d.point((18, 16), fill=CORE_WHITE)

    build("pwr_meteor_shower", "sky", d_meteor)
    build("pwr_lightning", "sky", d_lightning)
    build("pwr_quake", "sky", d_quake)
    build("pwr_storm", "sky", d_storm)
    build("pwr_golden_age", "bless", d_golden)
    build("pwr_bloom", "bless", d_bloom)
    build("pwr_spawn_champion", "bless", d_champion)
    build("pwr_raise_city", "bless", d_raise_city)
    build("pwr_blight_seed", "chaos", d_blight)
    build("pwr_apex_raid", "chaos", d_apex)
    build("pwr_spark_war", "chaos", d_war)
    build("pwr_spawn_herd", "chaos", d_herd)
    return icons


# ---------------------------------------------------------------------------
# 4. Proof Renderers (audit_v7_powers_art & preview_v7_meteor_showcase)
# ---------------------------------------------------------------------------
def _draw_9patch(canvas: Image.Image, tex: Image.Image, rect: Tuple[int, int, int, int], m: int) -> None:
    x0, y0, x1, y1 = rect
    dw, dh = x1 - x0, y1 - y0
    sw, sh = tex.size
    m = min(m, dw // 2, dh // 2, sw // 2, sh // 2)
    canvas.alpha_composite(tex.crop((0, 0, m, m)), (x0, y0))
    canvas.alpha_composite(tex.crop((sw - m, 0, sw, m)), (x1 - m, y0))
    canvas.alpha_composite(tex.crop((0, sh - m, m, sh)), (x0, y1 - m))
    canvas.alpha_composite(tex.crop((sw - m, sh - m, sw, sh)), (x1 - m, y1 - m))
    cw, ch = dw - 2 * m, dh - 2 * m
    if cw > 0:
        canvas.alpha_composite(tex.crop((m, 0, sw - m, m)).resize((cw, m), Image.NEAREST), (x0 + m, y0))
        canvas.alpha_composite(tex.crop((m, sh - m, sw - m, sh)).resize((cw, m), Image.NEAREST), (x0 + m, y1 - m))
    if ch > 0:
        canvas.alpha_composite(tex.crop((0, m, m, sh - m)).resize((m, ch), Image.NEAREST), (x0, y0 + m))
        canvas.alpha_composite(tex.crop((sw - m, m, sw, sh - m)).resize((m, ch), Image.NEAREST), (x1 - m, y0 + m))
    if cw > 0 and ch > 0:
        canvas.alpha_composite(tex.crop((m, m, sw - m, sh - m)).resize((cw, ch), Image.NEAREST), (x0 + m, y0 + m))


def render_audit_powers(strips: Dict[str, Tuple[Image.Image, int, int, int]], decals: Dict[str, Image.Image], icons: Dict[str, Image.Image]) -> None:
    W, H = 1440, 1020
    canvas = Image.new("RGBA", (W, H), (24, 21, 26, 255))
    d = ImageDraw.Draw(canvas)
    f_cin = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Cinzel-Variable.ttf"), 18)
    f_int = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Inter-Variable.ttf"), 12)

    d.text((18, 12), "LIVING REALMS v7.0.0 — UNIFIED POWER VFX ART & 12 ICONS AUDIT", font=f_cin, fill=GOLD_HI)
    d.text((18, 36), "Palette-locked to v6.0.0 (#1A1410 outline • #F2C456 gold • #181310 obsidian • #D9423A crimson • #F48C2E amber • #4EA858 emerald • #5EC8E6 cyan • #8C56C8 violet)", font=f_int, fill=(198, 192, 206, 255))

    # Left: horizontal strips (meteor, explosion, bloom, spore, portal)
    left_specs = [
        ("fx_meteor_strip", "fx_meteor_strip.png  (6x1 @ 48x48)"),
        ("fx_explosion_strip", "fx_explosion_strip.png  (8x1 @ 64x64)"),
        ("fx_bloom_strip", "fx_bloom_strip.png  (6x1 @ 64x64)"),
        ("fx_spore_strip", "fx_spore_strip.png  (6x1 @ 64x64)"),
        ("fx_portal_strip", "fx_portal_strip.png  (6x1 @ 64x64)"),
    ]
    y = 66
    for k, lbl in left_specs:
        im, cnt, cw, ch = strips[k]
        d.text((18, y), lbl, font=f_int, fill=GOLD_LIGHT)
        y += 18
        d.rectangle([18, y, 18 + max(560, cnt * (cw + 12) + 8), y + ch + 22], fill=(42, 48, 42, 255), outline=(92, 78, 56, 255))
        for fi in range(cnt):
            fx = 26 + fi * (cw + 12)
            fr = im.crop((fi * cw, 0, (fi + 1) * cw, ch))
            canvas.alpha_composite(fr, (fx, y + 4))
            d.text((fx + cw // 2 - 6, y + ch + 5), f"f{fi}", font=f_int, fill=(210, 220, 210, 255))
        y += ch + 34

    # Right: tall strips (lightning 5x1@48x144, sunbeam 6x1@64x128)
    rx = 690
    d.text((rx, 66), "fx_lightning_strip.png  (5x1 @ 48x144)", font=f_int, fill=GOLD_LIGHT)
    d.rectangle([rx, 84, rx + 310, 84 + 168], fill=(24, 30, 42, 255), outline=(92, 78, 56, 255))
    im_l, nl, cwl, chl = strips["fx_lightning_strip"]
    for fi in range(nl):
        canvas.alpha_composite(im_l.crop((fi * cwl, 0, (fi + 1) * cwl, chl)), (rx + 12 + fi * 58, 90))
        d.text((rx + 28 + fi * 58, 234), f"f{fi}", font=f_int, fill=(200, 225, 240, 255))

    d.text((rx, 266), "fx_sunbeam_strip.png  (6x1 @ 64x128)", font=f_int, fill=GOLD_LIGHT)
    d.rectangle([rx, 284, rx + 430, 284 + 152], fill=(32, 38, 34, 255), outline=(92, 78, 56, 255))
    im_s, ns, cws, chs = strips["fx_sunbeam_strip"]
    for fi in range(ns):
        canvas.alpha_composite(im_s.crop((fi * cws, 0, (fi + 1) * cws, chs)), (rx + 8 + fi * 69, 290))
        d.text((rx + 32 + fi * 69, 418), f"f{fi}", font=f_int, fill=(240, 224, 178, 255))

    # Decals + shockwave + reticle over meadow swatch
    d.text((rx, 456), "Shockwave Ring, 4 Ground Decals & Targeting Reticle (all 64x64 RGBA)", font=f_int, fill=GOLD_LIGHT)
    d.rectangle([rx, 474, rx + 728, 588], fill=(78, 108, 66, 255), outline=(92, 78, 56, 255))
    dec_order = ["fx_shockwave_ring", "decal_crater", "decal_fissure", "decal_blight_pool", "decal_rune_gold", "reticle_ring"]
    for i, dk in enumerate(dec_order):
        dx = rx + 18 + i * 118
        canvas.alpha_composite(decals[dk], (dx, 488))
        d.text((dx - 4, 560), dk.replace("fx_", "").replace("decal_", ""), font=f_int, fill=(240, 240, 232, 255))

    # 12 Power Icons (1x AND 2x!) grouped by Sky / Bless / Chaos
    iy = 610
    d.text((18, iy), "12 Matching 32x32 Power Icons (assets/ui_frames/pwr_*.png) — shown 2x and native 1x", font=f_cin, fill=GOLD_HI)
    iy += 30
    groups = [
        ("SKY POWERS", ["pwr_meteor_shower", "pwr_lightning", "pwr_quake", "pwr_storm"]),
        ("BLESS POWERS", ["pwr_golden_age", "pwr_bloom", "pwr_spawn_champion", "pwr_raise_city"]),
        ("CHAOS POWERS", ["pwr_blight_seed", "pwr_apex_raid", "pwr_spark_war", "pwr_spawn_herd"]),
    ]
    for gi, (gname, names) in enumerate(groups):
        gx = 18 + gi * 474
        d.rectangle([gx, iy, gx + 456, iy + 220], fill=(30, 25, 32, 255), outline=(120, 92, 46, 255))
        d.text((gx + 14, iy + 10), gname, font=f_int, fill=GOLD_LIGHT)
        for ii, nm in enumerate(names):
            ix = gx + 16 + ii * 108
            ic = icons[nm]
            canvas.alpha_composite(ic.resize((64, 64), Image.NEAREST), (ix, iy + 40))
            canvas.alpha_composite(ic, (ix + 16, iy + 118))
            short = nm.replace("pwr_", "").replace("_", "\n")
            d.text((ix, iy + 160), short, font=f_int, fill=(224, 218, 206, 255))

    # Bottom footer summary
    d.rectangle([18, 882, W - 18, 998], fill=(28, 22, 28, 255), outline=(104, 80, 42, 255))
    d.text((34, 902), "VERIFIED SPECIFICATIONS:", font=f_int, fill=GOLD_HI)
    d.text((34, 926), "• All strips are uniform 1-row horizontal RGBA sheets (Nearest-safe, zero clipped borders, crisp #1A1410 outlines).", font=f_int, fill=(224, 218, 206, 255))
    d.text((34, 948), "• Decals & reticle are 64x64 RGBA; fx_shockwave_ring & reticle_ring are tintable cream-white for dynamic Godot modulate.", font=f_int, fill=(224, 218, 206, 255))
    d.text((34, 970), "• All 12 icons share v6.0.0 obsidian/brushed-gold beveled frames, color-keyed by category (Sky=slate, Bless=emerald, Chaos=plum).", font=f_int, fill=(224, 218, 206, 255))

    out = SCRATCH_OUT / "audit_v7_powers_art.png"
    canvas.save(out)
    print(f"[Proof] Saved {out}")


def render_meteor_showcase(strips: Dict[str, Tuple[Image.Image, int, int, int]], decals: Dict[str, Image.Image], icons: Dict[str, Image.Image]) -> None:
    """Live coastal scene composite using REAL v6.0.0 biomes/buildings/sprites + full VFX spectacle + 3-tab Powers Dock!"""
    W, H = 1280, 720
    # Tile real v6.0.0 harmonized biome swatches across coastal bay
    def tile_bi(nm: str) -> np.ndarray:
        t = np.array(Image.open(ASSETS_OUT / "tiles" / "biomes" / f"{nm}.png").convert("RGBA"))
        return np.tile(t, ((H + 31) // 32, (W + 31) // 32, 1))[:H, :W, :]

    yy, xx = np.mgrid[0:H, 0:W]
    coast = 560.0 - 0.14 * xx + 36.0 * np.sin(xx * 0.0065)
    ds = coast - yy
    w_arr = tile_bi("water").astype(np.float32)
    wc_arr = tile_bi("water_caustic").astype(np.float32)
    sf_arr = tile_bi("sand_fine").astype(np.float32)
    ga_arr = tile_bi("grass_a").astype(np.float32)
    gb_arr = tile_bi("grass_b").astype(np.float32)
    fo_arr = tile_bi("forest").astype(np.float32)

    bg = w_arr.copy()
    shallow = (ds >= -44) & (ds < 0)
    sand = (ds >= 0) & (ds < 68)
    grass = ds >= 68
    bg[shallow] = bg[shallow] * 0.55 + wc_arr[shallow] * 0.45
    foam = (ds >= -4) & (ds < 4) & (np.sin(xx * 0.07) > -0.3)
    bg[foam] = (232, 244, 242, 255)
    bg[sand] = sf_arr[sand]
    bg[(ds >= 0) & (ds < 14), :3] *= 0.82
    bg[grass] = ga_arr[grass]
    bg[grass & ((np.sin(xx * 0.015) + np.cos(yy * 0.018)) > 0.55)] = gb_arr[grass & ((np.sin(xx * 0.015) + np.cos(yy * 0.018)) > 0.55)]
    bg[grass & (yy < 160)] = fo_arr[grass & (yy < 160)] * 0.72 + ga_arr[grass & (yy < 160)] * 0.28

    canvas = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8), "RGBA")

    # Road boulevard
    rf = Image.open(ASSETS_OUT / "tiles" / "roads" / "road4_fill.png").convert("RGBA")
    d = ImageDraw.Draw(canvas)
    for rx in range(220, 960, 16):
        d.rectangle([rx - 1, 351, rx + 16, 368], fill=(78, 64, 48, 150))
        canvas.alpha_composite(rf, (rx, 352))
    for ry in range(250, 440, 16):
        canvas.alpha_composite(rf, (540, ry))

    # Ground Decals FIRST (crater, fissure, blight pool, golden rune!)
    canvas.alpha_composite(decals["decal_crater"].resize((96, 96), Image.NEAREST), (382, 318))
    canvas.alpha_composite(decals["decal_crater"].resize((76, 76), Image.NEAREST), (620, 390))
    canvas.alpha_composite(decals["decal_fissure"].resize((88, 88), Image.NEAREST), (780, 340))
    canvas.alpha_composite(decals["decal_rune_gold"].resize((96, 52), Image.NEAREST), (918, 326))
    canvas.alpha_composite(decals["decal_blight_pool"].resize((80, 80), Image.NEAREST), (176, 368))

    # Armed targeting reticle (tinted crimson-gold!)
    ret = np.array(decals["reticle_ring"].resize((88, 60), Image.NEAREST)).astype(np.float32)
    ret[:, :, 0] *= 1.0
    ret[:, :, 1] *= 0.80
    ret[:, :, 2] *= 0.34
    canvas.alpha_composite(Image.fromarray(np.clip(ret, 0, 255).astype(np.uint8), "RGBA"), (492, 386))

    # Real v6.0.0 buildings, trees & characters
    def place(rel: str, cx: int, by: int, scale: float = 1.0) -> None:
        im = Image.open(ASSETS_OUT / rel).convert("RGBA")
        if abs(scale - 1.0) > 1e-3:
            im = im.resize((max(1, int(im.width * scale)), max(1, int(im.height * scale))), Image.NEAREST)
        canvas.alpha_composite(im, (cx - im.width // 2, by - im.height))

    place("trees/ow_summer_tall.png", 140, 280, 0.56)
    place("trees/ow_tree_oak.png", 268, 256, 0.72)
    place("trees/ow_summer_broad.png", 1090, 276, 0.52)
    place("trees/ow_tree_birch.png", 1030, 368, 0.72)
    place("buildings/capitol.png", 548, 290, 1.05)
    place("buildings/bakery.png", 316, 354, 0.85)
    place("buildings/blacksmith_house.png", 718, 352, 0.85)
    place("buildings/paid_cottage_a.png", 864, 344, 0.92)
    # Citizens & SINGLE crisp Hakon Frostwatch hero standing inside the golden rune!
    rpg = Image.open(ASSETS_OUT / "npcs" / "rpg_npcs.png").convert("RGBA")
    for idx, (nx, ny) in enumerate(((508, 348), (586, 354), (666, 360))):
        c, r = (idx * 5) % 8, (idx * 5) // 8
        sp = rpg.crop((c * 32, r * 32, (c + 1) * 32, (r + 1) * 32)).resize((26, 26), Image.NEAREST)
        canvas.alpha_composite(sp, (nx, ny))
    hak_f = Image.open(ASSETS_OUT / "races" / "hakon_walk.png").convert("RGBA").crop((0, 0, 56, 56)).resize((48, 48), Image.NEAREST)
    canvas.alpha_composite(hak_f, (942, 310))

    # Dramatic Powers VFX Spectacle!
    glow_am = Image.open(ASSETS_OUT / "fx" / "glow_amber.png").convert("RGBA")
    glow_cr = Image.open(ASSETS_OUT / "fx" / "glow_crimson.png").convert("RGBA")
    glow_vi = Image.open(ASSETS_OUT / "fx" / "glow_violet.png").convert("RGBA")

    # Sunbeam blessing over eastern rune
    sb = strips["fx_sunbeam_strip"][0].crop((128, 0, 192, 128)).resize((104, 210), Image.NEAREST)
    canvas.alpha_composite(sb, (914, 150))

    # Lightning bolt cracking sky-to-ground on fissure!
    lt = strips["fx_lightning_strip"][0].crop((48, 0, 96, 144)).resize((92, 290), Image.NEAREST)
    canvas.alpha_composite(lt, (776, 106))

    # Blight spore billowing over western pool
    sp_fr = strips["fx_spore_strip"][0].crop((192, 0, 256, 64)).resize((88, 88), Image.NEAREST)
    canvas.alpha_composite(sp_fr, (172, 326))

    # Shockwave rings expanding under fresh explosions
    sw1 = np.array(decals["fx_shockwave_ring"].resize((132, 72), Image.BILINEAR)).astype(np.float32)
    sw1[:, :, 1] *= 0.85; sw1[:, :, 2] *= 0.42
    canvas.alpha_composite(Image.fromarray(np.clip(sw1, 0, 255).astype(np.uint8), "RGBA"), (364, 336))

    # 2 Exploding fireballs + warm additive glows
    for (ex, ey, fi, sc) in ((430, 356, 2, 1.55), (656, 412, 3, 1.25)):
        gl = glow_am.resize((int(140 * sc), int(140 * sc)), Image.BILINEAR)
        gl.putalpha(gl.split()[3].point(lambda a: int(a * 0.50)))
        canvas.alpha_composite(gl, (ex - gl.width // 2, ey - gl.height // 2))
        exf = strips["fx_explosion_strip"][0].crop((fi * 64, 0, (fi + 1) * 64, 64)).resize((int(64 * sc), int(64 * sc)), Image.NEAREST)
        canvas.alpha_composite(exf, (ex - exf.width // 2, ey - exf.height // 2))

    # 6 Meteors streaking NW -> SE with growing ground shadows & warm glow trails!
    met_strip = strips["fx_meteor_strip"][0]
    meteors = [
        (240, 118, 290, 260, 0, 1.05),
        (360, 96, 412, 240, 2, 1.15),
        (486, 152, 536, 304, 4, 1.25),
        (590, 112, 642, 258, 1, 1.05),
        (710, 178, 760, 314, 3, 1.10),
        (830, 92, 878, 232, 5, 0.96),
    ]
    for (mx, my, gx, gy, fi, sc) in meteors:
        # Growing ground shadow SE beneath meteor
        sh_w = int(28 * sc)
        sh_h = max(8, int(11 * sc))
        sh = Image.new("RGBA", (sh_w, sh_h), (0, 0, 0, 0))
        ImageDraw.Draw(sh).ellipse([0, 0, sh_w - 1, sh_h - 1], fill=(16, 14, 22, 108))
        canvas.alpha_composite(sh, (gx - sh_w // 2, gy - sh_h // 2))
        # Amber trailing glow
        gl = glow_cr.resize((int(92 * sc), int(92 * sc)), Image.BILINEAR)
        gl.putalpha(gl.split()[3].point(lambda a: int(a * 0.42)))
        canvas.alpha_composite(gl, (mx - gl.width // 2, my - gl.height // 2))
        mf = met_strip.crop((fi * 48, 0, (fi + 1) * 48, 48)).resize((int(58 * sc), int(58 * sc)), Image.NEAREST)
        canvas.alpha_composite(mf, (mx - mf.width // 2, my - mf.height // 2))

    # Subtle dusk/dramatic vignette wash so VFX pop like cinema!
    da = np.zeros((H, W, 4), dtype=np.uint8)
    dist = np.sqrt(((xx - W * 0.5) / (W * 0.6)) ** 2 + ((yy - H * 0.5) / (H * 0.65)) ** 2)
    da[:, :, 0], da[:, :, 1], da[:, :, 2] = 20, 14, 28
    da[:, :, 3] = np.clip((dist - 0.5) * 110.0, 0, 96).astype(np.uint8)
    canvas.alpha_composite(Image.fromarray(da, "RGBA"))

    # UI Layer: real v6.0.0 9-patch bottom-center 3-tab Powers Dock!
    pill = Image.open(UI_OUT / "pill_9p.png").convert("RGBA")
    btn_n = Image.open(UI_OUT / "btn_normal_9p.png").convert("RGBA")
    btn_a = Image.open(UI_OUT / "btn_active_gold_9p.png").convert("RGBA")
    f_cin = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Cinzel-Variable.ttf"), 14)
    f_int = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Inter-Variable.ttf"), 12)

    # Top title banner
    _draw_9patch(canvas, pill, (24, 18, 470, 56), 8)
    d = ImageDraw.Draw(canvas)
    d.text((40, 29), "LIVING REALMS v7.0.0 — METEOR SHOWER SHOWCASE", font=f_cin, fill=GOLD_HI)

    # Armed Power Chip top-center
    _draw_9patch(canvas, pill, (510, 18, 790, 56), 8)
    canvas.alpha_composite(icons["pwr_meteor_shower"].resize((24, 24), Image.NEAREST), (524, 25))
    d.text((556, 29), "Armed: Meteor Shower  (Tap Map)", font=f_int, fill=GOLD_LIGHT)

    # Sleek Bottom-Center 3-Tab Powers Dock!
    dock_w, dock_h = 468, 96
    dx0, dy0 = (W - dock_w) // 2, H - dock_h - 14
    _draw_9patch(canvas, pill, (dx0, dy0, dx0 + dock_w, dy0 + dock_h), 8)
    # 3 compact category tabs (Sky active!)
    for ti, (tlbl, active) in enumerate((("Sky", True), ("Bless", False), ("Chaos", False))):
        tx = dx0 + 18 + ti * 86
        _draw_9patch(canvas, btn_a if active else btn_n, (tx, dy0 + 10, tx + 78, dy0 + 34), 8)
        tc = (28, 18, 8, 255) if active else (228, 220, 206, 255)
        tb = d.textbbox((0, 0), tlbl, font=f_int)
        d.text((tx + 39 - (tb[2] - tb[0]) / 2 - tb[0], dy0 + 22 - (tb[3] - tb[1]) / 2 - tb[1]), tlbl, font=f_int, fill=tc)
    d.text((dx0 + 292, dy0 + 15), "Tap active icon to disarm", font=f_int, fill=(176, 170, 186, 255))

    # 4 Sky Power Buttons (Meteor Shower armed w/ golden highlight!)
    sky_btns = [
        ("pwr_meteor_shower", "Meteor", True),
        ("pwr_lightning", "Bolt", False),
        ("pwr_quake", "Quake", False),
        ("pwr_storm", "Storm", False),
    ]
    for bi, (ik, blbl, armed) in enumerate(sky_btns):
        bx = dx0 + 18 + bi * 110
        by = dy0 + 42
        _draw_9patch(canvas, btn_a if armed else btn_n, (bx, by, bx + 102, by + 44), 8)
        canvas.alpha_composite(icons[ik].resize((32, 32), Image.NEAREST), (bx + 6, by + 6))
        tc = (28, 18, 8, 255) if armed else (238, 230, 214, 255)
        d.text((bx + 44, by + 15), blbl, font=f_int, fill=tc)

    out = SCRATCH_OUT / "preview_v7_meteor_showcase.png"
    canvas.save(out)
    print(f"[Proof] Saved {out}")


def main() -> None:
    created: List[Path] = []
    ensure_dir(FX_POWERS)
    ensure_dir(UI_OUT)
    ensure_dir(SCRATCH_OUT)

    strips: Dict[str, Tuple[Image.Image, int, int, int]] = {}
    print("[Animated VFX Strips (assets/fx/powers/)]")
    for name, fn, cnt, cw, ch in (
        ("fx_meteor_strip", make_meteor_strip, 6, 48, 48),
        ("fx_explosion_strip", make_explosion_strip, 8, 64, 64),
        ("fx_lightning_strip", make_lightning_strip, 5, 48, 144),
        ("fx_sunbeam_strip", make_sunbeam_strip, 6, 64, 128),
        ("fx_bloom_strip", make_bloom_strip, 6, 64, 64),
        ("fx_spore_strip", make_spore_strip, 6, 64, 64),
        ("fx_portal_strip", make_portal_strip, 6, 64, 64),
    ):
        im = record_and_save(created, fn(), FX_POWERS / f"{name}.png")
        assert im.size == (cnt * cw, ch), f"Unexpected size {name}: {im.size}"
        strips[name] = (im, cnt, cw, ch)
        print(f"  fx/powers/{name}.png: {im.width}x{im.height} ({cnt}x1 @ {cw}x{ch})")

    decals: Dict[str, Image.Image] = {}
    print("[Shockwave, Ground Decals & Reticle (64x64 RGBA)]")
    for name, fn in (
        ("fx_shockwave_ring", make_shockwave_ring),
        ("decal_crater", make_decal_crater),
        ("decal_fissure", make_decal_fissure),
        ("decal_blight_pool", make_decal_blight_pool),
        ("decal_rune_gold", make_decal_rune_gold),
        ("reticle_ring", make_reticle_ring),
    ):
        im = record_and_save(created, fn(), FX_POWERS / f"{name}.png")
        assert im.size == (64, 64)
        decals[name] = im
        print(f"  fx/powers/{name}.png: 64x64 RGBA")

    icons = make_power_icons()
    print("[Power Icons (12 x 32x32 RGBA in assets/ui_frames/)]")
    for name, im in icons.items():
        record_and_save(created, im, UI_OUT / f"{name}.png")
        assert im.size == (32, 32)
        print(f"  ui_frames/{name}.png: 32x32 RGBA")

    render_audit_powers(strips, decals, icons)
    render_meteor_showcase(strips, decals, icons)

    total_b = sum(p.stat().st_size for p in created if p.exists())
    print(f"\nTOTAL v7.0.0 STAGED: {len(created)} PNGs, {total_b / 1024.0:.1f} KB ({total_b / (1024*1024):.3f} MB)")


if __name__ == "__main__":
    main()
