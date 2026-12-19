"""
Living Realms v9.0.0 — Races, Realms & Frontiers Asset Forge.

Generates 67 hand-crafted, palette-locked, silhouette-distinct 3/4 top-down pixel-art PNGs:
  - 36 race buildings   (assets/buildings/v9_{hum,syl,ash,irn,blt,orc}_*.png; 64x64, centerpieces 72x72)
  -  8 biome buildings  (assets/buildings/v9_bio_*.png; 64x64)
  -  7 biome swatches   (assets/tiles/biomes/v9_*.png; 32x32 toroidal seamless RGBA8)
  -  5 feathered roads  (assets/tiles/roads/v9_road{0..4}.png; 8x8 RGBA8)
  - 10 biome flora/props(assets/trees/v9_*.png; 32x32..48x48 RGBA8)
  -  1 lava anim strip  (assets/fx/v9_lava_strip.png; 128x32 = 4x32x32 RGBA8)

And two high-contrast labeled contact sheets in:
  C:\\Users\\Neian\\.gemini\\antigravity\\brain\\9dbfb5a4-7e58-441f-946d-be1407137ff5\\
  - audit_v9_buildings.png
  - audit_v9_biomes_props.png
"""

from __future__ import annotations

import hashlib
import math
from pathlib import Path
from typing import Callable, Dict, List, Sequence, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(r"c:\Users\Neian\Downloads\MyApps\jungle-bonfire")
ASSETS_OUT = REPO_ROOT / "assets"
BLD_OUT = ASSETS_OUT / "buildings"
TREE_OUT = ASSETS_OUT / "trees"
BIOME_OUT = ASSETS_OUT / "tiles" / "biomes"
ROAD_OUT = ASSETS_OUT / "tiles" / "roads"
FX_OUT = ASSETS_OUT / "fx"
AUDIT_OUT = Path(r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5")

RGBA = Tuple[int, int, int, int]
OUTLINE: RGBA = (26, 20, 16, 255)  # #1A1410 locked contour


def C(r: int, g: int, b: int, a: int = 255) -> RGBA:
    return (max(0, min(255, int(r))), max(0, min(255, int(g))), max(0, min(255, int(b))), max(0, min(255, int(a))))


def hx(s: str, a: int = 255) -> RGBA:
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def lerp_c(c0: RGBA, c1: RGBA, t: float) -> RGBA:
    t = max(0.0, min(1.0, t))
    return C(
        c0[0] + (c1[0] - c0[0]) * t,
        c0[1] + (c1[1] - c0[1]) * t,
        c0[2] + (c1[2] - c0[2]) * t,
        c0[3] + (c1[3] - c0[3]) * t,
    )


def shade(c: RGBA, f: float) -> RGBA:
    return C(c[0] * f, c[1] * f, c[2] * f, c[3])


def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


# ---------------------------------------------------------------------------
# Color Ramps (dark -> mid -> light -> highlight) — NW key light, SE shade
# ---------------------------------------------------------------------------
STONE_WARM = [hx("#544A42"), hx("#7A6E62"), hx("#A69888"), hx("#C8BAA8")]
STONE_COOL = [hx("#3D424D"), hx("#5A616E"), hx("#7D8594"), hx("#A8B0BE")]
STONE_DARK = [hx("#282430"), hx("#3C3648"), hx("#554D66"), hx("#756B8A")]
STONE_SNOW = [hx("#6B7D92"), hx("#8EA2B8"), hx("#B8CADB"), hx("#E4EFF8")]
STONE_SAND = [hx("#8A6440"), hx("#B58958"), hx("#D6AE78"), hx("#ECD09E")]
OBSIDIAN = [hx("#1D1924"), hx("#2E2838"), hx("#443C52"), hx("#685E7A")]
IRON_STEEL = [hx("#2A313B"), hx("#455060"), hx("#6B788C"), hx("#9BA8BC")]
BRONZE = [hx("#5C3D22"), hx("#8E6134"), hx("#BF8D4C"), hx("#E8BC74")]
GOLD = [hx("#7E561C"), hx("#B8842E"), hx("#E8B84E"), hx("#FFF0A4")]

WOOD_OAK = [hx("#422C1D"), hx("#66452E"), hx("#8B603E"), hx("#AE7E54")]
WOOD_DARK = [hx("#2A1D16"), hx("#402D22"), hx("#5A4030"), hx("#7A5942")]
WOOD_BARK = [hx("#33251B"), hx("#4F3A2A"), hx("#6E523C"), hx("#8E6D50")]

ROOF_TERRA = [hx("#6D2D22"), hx("#9C412E"), hx("#C85D3E"), hx("#E2845A")]
ROOF_SLATE = [hx("#2D3648"), hx("#43506A"), hx("#5F7192"), hx("#8698B8")]
ROOF_CRIMSON = [hx("#4D1824"), hx("#7A2432"), hx("#AD3644"), hx("#D45A62")]
ROOF_HIDE = [hx("#542B22"), hx("#7E4030"), hx("#A65B42"), hx("#CA7D5E")]
ROOF_JADE = [hx("#1F3F38"), hx("#306054"), hx("#488272"), hx("#6CA892")]
ROOF_SAKURATILE = [hx("#3B2B38"), hx("#5A3E52"), hx("#7E566E"), hx("#A87C94")]
PLASTER_CREAM = [hx("#9E907C"), hx("#C4B69E"), hx("#DED2BC"), hx("#F2EADA")]

LEAF_EMERALD = [hx("#1E4228"), hx("#2E663A"), hx("#488E4E"), hx("#76BE68")]
LEAF_MOSS = [hx("#294024"), hx("#3E6234"), hx("#5C8648"), hx("#84AE62")]
LEAF_SAKURA = [hx("#9C4A6E"), hx("#CE7298"), hx("#EE9EBE"), hx("#FFD2E2")]
LEAF_FROST = [hx("#2A4954"), hx("#3E6E78"), hx("#649CA4"), hx("#DCEBF4")]
LEAF_SAVANNA = [hx("#3A4824"), hx("#586E34"), hx("#7A9242"), hx("#A6B65C")]
LEAF_PALM = [hx("#204A2A"), hx("#34723C"), hx("#529C50"), hx("#80C466")]

BLIGHT_CAP = [hx("#3F1E54"), hx("#6E328E"), hx("#9E4AC4"), hx("#CE7EE8")]
BLIGHT_GILL = [hx("#8A7B8E"), hx("#B6A6B8"), hx("#DDD0DA"), hx("#F4ECF0")]
BLIGHT_LIME = [hx("#366824"), hx("#62A832"), hx("#9AE04A"), hx("#D8FF88")]
BONE = [hx("#786C5C"), hx("#A89A84"), hx("#D4C8B2"), hx("#F2EAD8")]

FIRE_GLOW = [hx("#8E241C"), hx("#D44E26"), hx("#F49830"), hx("#FFE890")]
CYAN_MAGIC = [hx("#1C5878"), hx("#3496BC"), hx("#68D2EC"), hx("#E2FBFF")]
VIOLET_GLOW = [hx("#481F78"), hx("#7E42B8"), hx("#B874EC"), hx("#F0D0FF")]
COBALT = [hx("#1F3F78"), hx("#2E64B4"), hx("#4E92E0"), hx("#8CC2FA")]
CRIMSON = [hx("#661A20"), hx("#A6282E"), hx("#D9423A"), hx("#F27868")]
CANYON = [hx("#6E3224"), hx("#9C4C32"), hx("#C86E48"), hx("#E6986A")]
TURQUOISE = [hx("#1A5A60"), hx("#2B8A90"), hx("#4ABCB8"), hx("#8AE0D8")]


# ---------------------------------------------------------------------------
# Crisp Pixel-Art Material & Architectural Primitives
# ---------------------------------------------------------------------------
def add_outline(im: Image.Image, col: RGBA = OUTLINE, thr: int = 128) -> Image.Image:
    arr = np.array(im.convert("RGBA"))
    al = arr[:, :, 3] >= thr
    nbr = np.zeros_like(al)
    nbr[1:, :] |= al[:-1, :]
    nbr[:-1, :] |= al[1:, :]
    nbr[:, 1:] |= al[:, :-1]
    nbr[:, :-1] |= al[:, 1:]
    out = arr.copy()
    out[nbr & (~al)] = col
    return Image.fromarray(out, "RGBA")


def paint_stone_rect(
    arr: np.ndarray,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    ramp: Sequence[RGBA],
    seed: int = 1,
    brick_h: int = 4,
    brick_w: int = 7,
    shade_x: float = 0.0,
) -> None:
    """Running-bond masonry wall with mortar seams, brick variation, and NW->SE lighting."""
    h, w, _ = arr.shape
    x0c, x1c = max(0, x0), min(w, x1)
    y0c, y1c = max(0, y0), min(h, y1)
    span_x = max(1, x1 - x0)
    for y in range(y0c, y1c):
        row = (y - y0) // brick_h
        ry = (y - y0) % brick_h
        x_off = (brick_w // 2) if (row % 2 == 1) else 0
        for x in range(x0c, x1c):
            col_i = ((x - x0) + x_off) // brick_w
            rx = ((x - x0) + x_off) % brick_w
            # Deterministic hash per brick
            hv = ((row * 37 + col_i * 91 + seed * 17) & 0xFF) / 255.0
            nx = (x - x0) / float(span_x)
            # NW key light: left bricks slightly brighter, right bricks darker
            bias = (0.5 - nx) * shade_x
            if ry == brick_h - 1 or rx == brick_w - 1:
                c = shade(ramp[0], 0.80)
            elif ry == 0 and hv > 0.35:
                c = ramp[min(3, 2 + (1 if hv > 0.75 and bias >= -0.05 else 0))]
            else:
                idx = 1 if (hv + bias) < 0.42 else (2 if (hv + bias) < 0.82 else 3)
                c = ramp[idx]
            # Subtle vertical darkening near eave top
            if y - y0 == 0:
                c = shade(c, 0.70)
            elif y - y0 == 1:
                c = shade(c, 0.86)
            # Dark stone footing line at very bottom
            if y == y1 - 1:
                c = shade(ramp[0], 0.74)
            arr[y, x] = c


def paint_timber_rect(
    arr: np.ndarray,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    ramp: Sequence[RGBA],
    seed: int = 1,
    vertical: bool = True,
    half_timber: bool = False,
    beam_col: RGBA | None = None,
    shade_x: float = 0.20,
) -> None:
    """Wood planks or Tudor half-timber plaster framing with eave shadow."""
    h, w, _ = arr.shape
    span_x = max(1, x1 - x0)
    bcol = beam_col if beam_col else WOOD_DARK[0]
    for y in range(max(0, y0), min(h, y1)):
        for x in range(max(0, x0), min(w, x1)):
            lx, ly = x - x0, y - y0
            nx = lx / float(span_x)
            bias = (0.5 - nx) * shade_x
            if half_timber:
                on_beam = (
                    lx < 2
                    or x >= x1 - 2
                    or ly < 2
                    or y >= y1 - 2
                    or abs(lx - span_x // 2) <= 1
                )
                if on_beam:
                    c = bcol if (lx == 0 or y == y1 - 1) else WOOD_DARK[1]
                else:
                    hv = ((lx * 13 + ly * 29 + seed * 7) & 31) / 31.0
                    c = ramp[2] if (hv + bias) > 0.4 else ramp[1]
                    if ly == 2:
                        c = shade(c, 0.76)
            elif vertical:
                plank = lx // 3
                px = lx % 3
                hv = ((plank * 53 + seed * 19) & 31) / 31.0
                if px == 2:
                    c = shade(ramp[0], 0.78)
                elif px == 0 and hv > 0.45:
                    c = ramp[2] if bias >= -0.05 else ramp[1]
                else:
                    c = ramp[1] if (hv + bias) < 0.55 else ramp[2]
                if (ly + plank * 5) % 11 == 0 and px < 2:
                    c = shade(c, 0.85)
            else:
                plank = ly // 3
                py = ly % 3
                hv = ((plank * 41 + seed * 13) & 31) / 31.0
                c = shade(ramp[0], 0.78) if py == 2 else (ramp[2] if (hv + bias) > 0.55 else ramp[1])
            if ly == 0 and not half_timber:
                c = shade(c, 0.68)
            arr[y, x] = c


def paint_roof_trap(
    arr: np.ndarray,
    cx: float,
    y0: int,
    y1: int,
    w_top: float,
    w_bot: float,
    ramp: Sequence[RGBA],
    trim_col: RGBA | None = None,
    seed: int = 1,
    shingle_h: int = 3,
    shingle_w: int = 5,
    curve: float = 0.0,
) -> None:
    """3/4 trapezoid / pitched / pagoda-curved shingle roof with NW key light & eave trim."""
    h, w, _ = arr.shape
    span_y = max(1, y1 - y0)
    tcol = trim_col if trim_col else ramp[3]
    for y in range(max(0, y0), min(h, y1)):
        v = (y - y0) / float(max(1, span_y - 1))
        # optional concave pagoda curve
        vc = v + curve * v * (v - 1.0)
        hw = (w_top + (w_bot - w_top) * vc) * 0.5
        xl = int(round(cx - hw))
        xr = int(round(cx + hw))
        row = (y - y0) // shingle_h
        ry = (y - y0) % shingle_h
        x_off = (shingle_w // 2) if (row % 2 == 1) else 0
        for x in range(max(0, xl), min(w, xr + 1)):
            nx = (x - (cx - hw)) / max(1.0, hw * 2.0)
            hv = ((row * 31 + ((x + x_off) // shingle_w) * 73 + seed * 11) & 31) / 31.0
            rx = (x + x_off) % shingle_w
            if y == y0:
                c = tcol
            elif y == y1 - 1:
                c = shade(ramp[0], 0.72)
            elif x <= xl + 1:
                c = ramp[3] if v < 0.85 else ramp[2]
            elif x >= xr - 1:
                c = ramp[0]
            else:
                if ry == shingle_h - 1 or (rx == shingle_w - 1 and ry > 0):
                    c = ramp[0]
                elif ry == 0:
                    c = ramp[3] if (nx < 0.45 and hv > 0.35) else ramp[2]
                else:
                    c = ramp[2] if (nx < 0.42 and hv > 0.25) else (ramp[1] if nx < 0.76 else ramp[0])
            arr[y, x] = c


def paint_cone_roof(
    arr: np.ndarray,
    cx: float,
    y_tip: int,
    y_base: int,
    r_base: float,
    ramp: Sequence[RGBA],
    seed: int = 1,
    curve_pow: float = 0.88,
) -> None:
    """Conical wizard/turret shingle spire with NW lit side and rounded bottom lip."""
    h, w, _ = arr.shape
    span_y = max(1, y_base - y_tip)
    for y in range(max(0, y_tip), min(h, y_base + 2)):
        v = min(1.0, (y - y_tip) / float(span_y))
        hw = r_base * (v ** curve_pow)
        xl = int(round(cx - hw))
        xr = int(round(cx + hw))
        row = (y - y_tip) // 3
        ry = (y - y_tip) % 3
        for x in range(max(0, xl), min(w, xr + 1)):
            nx = (x - cx) / max(1.0, hw)  # -1..+1
            hv = ((row * 29 + (x // 4) * 53 + seed * 7) & 31) / 31.0
            if y >= y_base:
                c = shade(ramp[0], 0.75)
            elif ry == 2 and hw > 3:
                c = ramp[0]
            elif nx < -0.25:
                c = ramp[3] if (ry == 0 or hv > 0.4) else ramp[2]
            elif nx < 0.32:
                c = ramp[2] if (ry == 0 and hv > 0.3) else ramp[1]
            else:
                c = ramp[0]
            arr[y, x] = c


def paint_dome(
    arr: np.ndarray,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    ramp: Sequence[RGBA],
    rib_cols: int = 0,
    top_only: bool = True,
) -> None:
    """Shaded 3/4 dome with optional vertical seams/ribs and NW specular lobe."""
    h, w, _ = arr.shape
    for y in range(max(0, int(cy - ry)), min(h, int(cy + (2 if top_only else ry + 1)))):
        dy = (y - cy) / max(1.0, ry)
        for x in range(max(0, int(cx - rx)), min(w, int(cx + rx + 1))):
            dx = (x - cx) / max(1.0, rx)
            if dx * dx + dy * dy > 1.0:
                continue
            # Specular NW vector
            ndotl = (-dx * 0.62 - dy * 0.68 + 0.38 * math.sqrt(max(0.0, 1.0 - dx * dx - dy * dy)))
            if ndotl > 0.78:
                c = ramp[3]
            elif ndotl > 0.34:
                c = ramp[2]
            elif ndotl > -0.10:
                c = ramp[1]
            else:
                c = ramp[0]
            if rib_cols > 0:
                span = max(1e-3, math.sqrt(max(0.0, 1.0 - dy * dy)))
                ang_x = abs(dx / span)
                for ri in range(1, rib_cols):
                    if abs(ang_x - (ri / float(rib_cols))) < 0.06:
                        c = shade(c, 0.72)
                        break
            arr[y, x] = c


def paint_cylinder(
    arr: np.ndarray,
    cx: float,
    y0: int,
    y1: int,
    r: float,
    ramp: Sequence[RGBA],
    seed: int = 1,
    brick_h: int = 4,
) -> None:
    """Rounded tower shaft with curved ashlar masonry courses & NW->SE wrap shading."""
    h, w, _ = arr.shape
    for y in range(max(0, y0), min(h, y1)):
        row = (y - y0) // brick_h
        ry = (y - y0) % brick_h
        for x in range(max(0, int(cx - r)), min(w, int(cx + r + 1))):
            nx = (x - cx) / max(1.0, r)
            if abs(nx) > 1.0:
                continue
            hv = ((row * 31 + ((x + (row % 2) * 3) // 6) * 67 + seed * 13) & 31) / 31.0
            if ry == brick_h - 1 or (y == y0):
                c = shade(ramp[0], 0.75)
            elif ((x + (row % 2) * 3) % 6 == 5) and abs(nx) < 0.88:
                c = shade(ramp[0], 0.82)
            elif nx < -0.32:
                c = ramp[3] if hv > 0.35 else ramp[2]
            elif nx < 0.30:
                c = ramp[2] if hv > 0.45 else ramp[1]
            else:
                c = ramp[0]
            arr[y, x] = c


def draw_door(
    d: ImageDraw.ImageDraw,
    cx: int,
    y_bot: int,
    w: int,
    h: int,
    wood: RGBA,
    frame: RGBA,
    arched: bool = True,
    glow: RGBA | None = None,
) -> None:
    x0 = cx - w // 2
    x1 = x0 + w - 1
    y0 = y_bot - h + 1
    # Outer arch/frame
    if arched:
        d.rectangle([x0 - 1, y0 + w // 2 - 1, x1 + 1, y_bot], fill=frame)
        d.ellipse([x0 - 1, y0 - 1, x1 + 1, y0 + w + 1], fill=frame)
        inner = glow if glow else wood
        d.rectangle([x0, y0 + w // 2, x1, y_bot], fill=inner)
        d.ellipse([x0, y0, x1, y0 + w], fill=inner)
    else:
        d.rectangle([x0 - 1, y0 - 1, x1 + 1, y_bot], fill=frame)
        d.rectangle([x0, y0, x1, y_bot], fill=glow if glow else wood)
    if not glow:
        # Door planks + iron hinge bar + handle stud
        for px in range(x0 + 2, x1, 2):
            d.line([(px, y0 + 2), (px, y_bot)], fill=shade(wood, 0.72), width=1)
        d.line([(x0 + 1, y_bot - h // 3), (x1 - 1, y_bot - h // 3)], fill=OUTLINE, width=1)
        d.point((x1 - 2, y_bot - h // 2), fill=GOLD[2])


def draw_window(
    d: ImageDraw.ImageDraw,
    x: int,
    y: int,
    w: int,
    h: int,
    frame: RGBA,
    glass: RGBA,
    mullion: bool = True,
) -> None:
    d.rectangle([x - 1, y - 1, x + w, y + h], fill=frame)
    d.rectangle([x, y, x + w - 1, y + h - 1], fill=glass)
    d.point((x, y), fill=lerp_c(glass, (255, 255, 240, 255), 0.55))
    if mullion and w >= 3 and h >= 4:
        d.line([(x + w // 2, y), (x + w // 2, y + h - 1)], fill=frame, width=1)
        d.line([(x, y + h // 2), (x + w - 1, y + h // 2)], fill=frame, width=1)


def draw_battlements(
    d: ImageDraw.ImageDraw,
    x0: int,
    x1: int,
    y_bot: int,
    mw: int,
    mh: int,
    ramp: Sequence[RGBA],
) -> None:
    x = x0
    while x + mw <= x1:
        d.rectangle([x, y_bot - mh + 1, x + mw - 1, y_bot], fill=ramp[2])
        d.line([(x, y_bot - mh + 1), (x + mw - 1, y_bot - mh + 1)], fill=ramp[3], width=1)
        d.line([(x + mw - 1, y_bot - mh + 1), (x + mw - 1, y_bot)], fill=ramp[0], width=1)
        x += mw + 2


def draw_banner(
    d: ImageDraw.ImageDraw,
    cx: int,
    y0: int,
    bw: int,
    bh: int,
    ramp: Sequence[RGBA],
    emblem_col: RGBA | None = None,
) -> None:
    x0 = cx - bw // 2
    x1 = x0 + bw - 1
    d.line([(x0 - 1, y0), (x1 + 1, y0)], fill=GOLD[2], width=1)
    d.rectangle([x0, y0 + 1, x1, y0 + bh - 2], fill=ramp[1])
    d.line([(x0, y0 + 1), (x0, y0 + bh - 2)], fill=ramp[2], width=1)
    d.line([(x1, y0 + 1), (x1, y0 + bh - 2)], fill=ramp[0], width=1)
    # Swallowtail tip
    d.polygon([(x0, y0 + bh - 2), (x0, y0 + bh + 1), (cx, y0 + bh - 1)], fill=ramp[1])
    d.polygon([(x1, y0 + bh - 2), (x1, y0 + bh + 1), (cx, y0 + bh - 1)], fill=ramp[0])
    if emblem_col:
        d.rectangle([cx - 1, y0 + bh // 3, cx + 1, y0 + bh // 3 + 2], fill=emblem_col)


def draw_foliage_puff(
    im: Image.Image,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    ramp: Sequence[RGBA],
    seed: int = 1,
    accents: Sequence[RGBA] | None = None,
) -> None:
    """Clustered pixel-art leafy foliage mass with NW highlights & SE shadow pockets."""
    arr = np.array(im)
    h, w, _ = arr.shape
    rng = np.random.default_rng(seed)
    blobs = [(0.0, 0.0, 0.72)]
    for k in range(7):
        ang = k * (2.0 * math.pi / 7.0) + rng.uniform(-0.25, 0.25)
        blobs.append((math.cos(ang) * 0.48, math.sin(ang) * 0.46, rng.uniform(0.42, 0.56)))
    # Sort bottom-to-top? No, draw dark base then lit upper-left leaf clusters!
    for pass_i in range(3):
        for bi, (bx, by, br) in enumerate(blobs):
            px = cx + bx * rx
            py = cy + by * ry
            prx = rx * br * (1.0 - pass_i * 0.16)
            pry = ry * br * (1.0 - pass_i * 0.16)
            if pass_i == 0:
                col = ramp[0]
                oy_s = 1.5
                ox_s = 1.0
            elif pass_i == 1:
                col = ramp[1] if (bx + by) > 0.15 else ramp[2]
                oy_s = 0.0
                ox_s = 0.0
            else:
                if bx > 0.28 and by > 0.15:
                    continue
                col = ramp[3] if (bx + by) < -0.15 else ramp[2]
                oy_s = -1.2
                ox_s = -1.0
            for y in range(max(0, int(py + oy_s - pry)), min(h, int(py + oy_s + pry + 1))):
                dy = (y - (py + oy_s)) / max(1.0, pry)
                for x in range(max(0, int(px + ox_s - prx)), min(w, int(px + ox_s + prx + 1))):
                    dx = (x - (px + ox_s)) / max(1.0, prx)
                    if dx * dx + dy * dy <= 1.0:
                        # Subtle dithered leaf edge texture
                        n = ((x * 37 + y * 59 + seed * 13 + bi * 7) & 15) / 15.0
                        if pass_i == 2 and n < 0.25:
                            continue
                        arr[y, x] = col
    if accents:
        for _ in range(int(rx * ry / 18) + 4):
            ang = rng.uniform(0, 2 * math.pi)
            rr = math.sqrt(rng.uniform(0, 0.78))
            fx = int(cx + math.cos(ang) * rx * rr)
            fy = int(cy + math.sin(ang) * ry * rr)
            if 1 <= fx < w - 1 and 1 <= fy < h - 1 and arr[fy, fx, 3] > 200:
                ac = accents[int(rng.integers(0, len(accents)))]
                arr[fy, fx] = ac
                if rng.random() < 0.45:
                    arr[fy, fx + 1] = ac
    im.paste(Image.fromarray(arr, "RGBA"))


def draw_foundation(d: ImageDraw.ImageDraw, x0: int, x1: int, y_bot: int, col: RGBA = STONE_WARM[0]) -> None:
    d.rectangle([x0, y_bot - 1, x1, y_bot], fill=col)
    d.line([(x0 + 1, y_bot - 1), (x1 - 1, y_bot - 1)], fill=shade(col, 1.32), width=1)


def finalize(im: Image.Image) -> Image.Image:
    return add_outline(im, OUTLINE, 150)


# ---------------------------------------------------------------------------
# 1. HUMANS (6): keep (72x72), cathedral, windmill, manor, watchtower, market
# ---------------------------------------------------------------------------
def bld_hum_keep() -> Image.Image:
    im = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
    arr = np.array(im)
    # Central elevated keep hall
    paint_stone_rect(arr, 18, 22, 54, 65, STONE_WARM, seed=11, shade_x=0.22)
    paint_roof_trap(arr, 36, 12, 24, 24, 42, ROOF_SLATE, trim_col=GOLD[2], seed=12)
    # Curtain wings + corner turrets
    paint_stone_rect(arr, 8, 34, 22, 66, STONE_WARM, seed=13, shade_x=0.15)
    paint_stone_rect(arr, 50, 34, 64, 66, STONE_WARM, seed=14, shade_x=0.28)
    paint_cone_roof(arr, 15, 16, 34, 9.5, ROOF_CRIMSON, seed=15)
    paint_cone_roof(arr, 57, 16, 34, 9.5, ROOF_CRIMSON, seed=16)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    draw_battlements(d, 20, 52, 37, 4, 4, STONE_WARM)
    # Grand arched gatehouse portcullis
    draw_door(d, 36, 65, 12, 16, WOOD_DARK[0], STONE_WARM[3], arched=True)
    for gx in range(32, 41, 2):
        d.line([(gx, 52), (gx, 64)], fill=IRON_STEEL[2], width=1)
    for gy in range(54, 64, 3):
        d.line([(31, gy), (41, gy)], fill=IRON_STEEL[1], width=1)
    # Royal golden crest & banners
    d.polygon([(33, 44), (33, 39), (35, 41), (36, 38), (37, 41), (39, 39), (39, 44)], fill=GOLD[2])
    draw_banner(d, 15, 38, 6, 12, CRIMSON, GOLD[2])
    draw_banner(d, 57, 38, 6, 12, CRIMSON, GOLD[2])
    # Warm windows
    draw_window(d, 25, 27, 4, 6, STONE_WARM[0], FIRE_GLOW[3])
    draw_window(d, 43, 27, 4, 6, STONE_WARM[0], FIRE_GLOW[3])
    draw_window(d, 13, 54, 3, 5, STONE_WARM[0], FIRE_GLOW[2])
    draw_window(d, 56, 54, 3, 5, STONE_WARM[0], FIRE_GLOW[2])
    # Gold spire tips
    for tx in (15, 57):
        d.rectangle([tx - 1, 13, tx + 1, 16], fill=GOLD[2])
    d.line([(36, 6), (36, 12)], fill=GOLD[2], width=1)
    d.polygon([(36, 6), (43, 8), (36, 10)], fill=CRIMSON[2])
    draw_foundation(d, 7, 65, 66, STONE_WARM[0])
    return finalize(im)


def bld_hum_cathedral() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Side aisles
    paint_stone_rect(arr, 10, 36, 54, 59, STONE_WARM, seed=21, shade_x=0.20)
    paint_roof_trap(arr, 32, 30, 38, 36, 48, ROOF_SLATE, seed=22)
    # Tall nave facade
    paint_stone_rect(arr, 20, 22, 44, 59, STONE_WARM, seed=23, shade_x=0.18)
    paint_roof_trap(arr, 32, 16, 26, 16, 28, ROOF_SLATE, trim_col=GOLD[2], seed=24)
    # Central soaring bell spire
    paint_cone_roof(arr, 32, 6, 22, 7.5, ROOF_SLATE, seed=25, curve_pow=0.95)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Golden cross finial
    d.line([(32, 2), (32, 8)], fill=GOLD[2], width=2)
    d.line([(29, 4), (35, 4)], fill=GOLD[3], width=1)
    # Glowing stained-glass rose window
    d.ellipse([27, 29, 37, 39], fill=GOLD[1], outline=STONE_WARM[0])
    d.ellipse([28, 30, 36, 38], fill=CYAN_MAGIC[1])
    d.ellipse([30, 32, 34, 36], fill=FIRE_GLOW[3])
    d.point((32, 34), fill=CRIMSON[2])
    # Lancet stained windows
    for wx in (14, 47):
        draw_window(d, wx, 43, 3, 9, STONE_WARM[0], CYAN_MAGIC[2], mullion=False)
        d.rectangle([wx, 45, wx + 2, 48], fill=GOLD[2])
    draw_door(d, 32, 59, 8, 12, WOOD_OAK[1], STONE_WARM[3], arched=True)
    # Buttress pilasters
    for bx in (19, 43):
        d.rectangle([bx, 28, bx + 2, 59], fill=STONE_WARM[3])
    draw_foundation(d, 9, 55, 59, STONE_WARM[0])
    return finalize(im)


def bld_hum_windmill() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Tapered stone base + plaster cylinder
    for y in range(22, 59):
        v = (y - 22) / 37.0
        r = 8.5 + v * 6.0
        row = (y - 22) // 4
        for x in range(int(32 - r), int(32 + r + 1)):
            nx = (x - 32.0) / max(1.0, r)
            ramp = STONE_WARM if y > 44 else PLASTER_CREAM
            if y > 44 and ((y - 22) % 4 == 3 or (x + (row % 2) * 3) % 6 == 5):
                arr[y, x] = ramp[0]
            elif nx < -0.25:
                arr[y, x] = ramp[3]
            elif nx < 0.35:
                arr[y, x] = ramp[2]
            else:
                arr[y, x] = ramp[0]
    paint_cone_roof(arr, 32, 10, 23, 10.0, ROOF_TERRA, seed=31, curve_pow=0.80)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Timber door + warm upper window
    draw_door(d, 32, 59, 7, 10, WOOD_OAK[1], STONE_WARM[0], arched=True)
    draw_window(d, 30, 36, 4, 4, WOOD_DARK[0], FIRE_GLOW[3], mullion=False)
    # Giant diagonal X windmill lattice sails centered at (32, 26)
    hx_c, hy_c = 32, 26
    for ang_d in (38, 128, 218, 308):
        ang = math.radians(ang_d)
        px, py = math.cos(ang), math.sin(ang)
        nx_v, ny_v = -py, px
        # Spar beam
        ex, ey = hx_c + px * 23, hy_c + py * 23
        d.line([(hx_c, hy_c), (ex, ey)], fill=WOOD_DARK[1], width=2)
        # Cream canvas sail blade along one side of spar
        s_pts = [
            (hx_c + px * 6, hy_c + py * 6),
            (hx_c + px * 22, hy_c + py * 22),
            (hx_c + px * 22 + nx_v * 6.5, hy_c + py * 22 + ny_v * 6.5),
            (hx_c + px * 6 + nx_v * 5.2, hy_c + py * 6 + ny_v * 5.2),
        ]
        d.polygon(s_pts, fill=PLASTER_CREAM[2], outline=WOOD_OAK[0])
        for u in (0.35, 0.65):
            ax = hx_c + px * (6 + 16 * u)
            ay = hy_c + py * (6 + 16 * u)
            d.line([(ax, ay), (ax + nx_v * 5.8, ay + ny_v * 5.8)], fill=WOOD_OAK[1], width=1)
    d.ellipse([hx_c - 3, hy_c - 3, hx_c + 3, hy_c + 3], fill=WOOD_DARK[0], outline=GOLD[2])
    draw_foundation(d, 17, 47, 59, STONE_WARM[0])
    return finalize(im)


def bld_hum_manor() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Main Tudor plaster upper + stone base
    paint_stone_rect(arr, 10, 44, 54, 58, STONE_WARM, seed=41, shade_x=0.18)
    paint_timber_rect(arr, 10, 30, 54, 44, PLASTER_CREAM, seed=42, half_timber=True)
    paint_roof_trap(arr, 32, 16, 32, 34, 50, ROOF_TERRA, trim_col=ROOF_TERRA[3], seed=43)
    # Front projecting wing
    paint_timber_rect(arr, 16, 36, 36, 58, PLASTER_CREAM, seed=44, half_timber=True)
    paint_roof_trap(arr, 26, 22, 37, 10, 26, ROOF_TERRA, seed=45)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Brick chimney w/ puff
    d.rectangle([44, 10, 49, 24], fill=ROOF_TERRA[1], outline=OUTLINE)
    d.rectangle([43, 9, 50, 11], fill=STONE_WARM[2])
    # Dormer window
    draw_window(d, 41, 21, 5, 5, WOOD_DARK[0], FIRE_GLOW[3])
    d.polygon([(39, 21), (43, 17), (48, 21)], fill=ROOF_TERRA[2])
    # Windows & porch door
    draw_door(d, 26, 58, 7, 10, WOOD_OAK[1], STONE_WARM[0], arched=True)
    draw_window(d, 23, 39, 6, 5, WOOD_DARK[0], FIRE_GLOW[3])
    draw_window(d, 40, 34, 5, 6, WOOD_DARK[0], FIRE_GLOW[3])
    draw_window(d, 40, 47, 6, 6, WOOD_DARK[0], FIRE_GLOW[2])
    # Flowerbox under front wing
    d.rectangle([40, 54, 50, 57], fill=LEAF_EMERALD[2])
    for fx, fc in ((42, CRIMSON[2]), (45, GOLD[2]), (48, hx("#F28CA8"))):
        d.point((fx, 54), fill=fc)
    draw_foundation(d, 9, 55, 58, STONE_WARM[0])
    return finalize(im)


def bld_hum_watchtower() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 21, 22, 43, 59, STONE_WARM, seed=51, shade_x=0.25)
    # Overhanging timber hoarding gallery
    paint_timber_rect(arr, 17, 17, 47, 24, WOOD_OAK, seed=52, vertical=True)
    paint_roof_trap(arr, 32, 6, 19, 10, 34, ROOF_SLATE, trim_col=GOLD[2], seed=53)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Corbel brackets beneath hoarding
    for bx in range(19, 46, 5):
        d.rectangle([bx, 24, bx + 1, 26], fill=WOOD_DARK[0])
    # Arrow slits + warm hanging lantern
    for sy in (31, 41):
        d.rectangle([31, sy, 32, sy + 5], fill=OUTLINE)
    draw_window(d, 22, 19, 3, 3, WOOD_DARK[0], FIRE_GLOW[3], mullion=False)
    draw_window(d, 39, 19, 3, 3, WOOD_DARK[0], FIRE_GLOW[3], mullion=False)
    # Shield emblem + arched oak door
    d.polygon([(32, 34), (36, 36), (35, 40), (32, 42), (29, 40), (28, 36)], fill=COBALT[1], outline=GOLD[2])
    draw_door(d, 32, 59, 7, 10, WOOD_OAK[0], STONE_WARM[3], arched=True)
    # Side wall banner
    draw_banner(d, 15, 29, 5, 11, COBALT, GOLD[2])
    d.line([(32, 3), (32, 6)], fill=GOLD[2], width=1)
    d.polygon([(32, 3), (38, 4), (32, 6)], fill=CRIMSON[2])
    draw_foundation(d, 19, 45, 59, STONE_WARM[0])
    return finalize(im)


def bld_hum_market() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Recessed stone market hall back wall
    paint_stone_rect(arr, 10, 32, 54, 57, STONE_WARM, seed=61, shade_x=0.14)
    paint_roof_trap(arr, 32, 14, 28, 38, 52, ROOF_TERRA, trim_col=GOLD[2], seed=62)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Dark interior shadowed bays
    d.rectangle([13, 36, 30, 56], fill=shade(WOOD_DARK[0], 0.85))
    d.rectangle([34, 36, 51, 56], fill=shade(WOOD_DARK[0], 0.85))
    # Support timber pillars
    for px in (11, 31, 51):
        d.rectangle([px, 28, px + 2, 57], fill=WOOD_OAK[1])
    # Striped awnings (crimson/cream left, cobalt/cream right)
    for sx in range(8, 32):
        stripe = ((sx - 8) // 3) % 2 == 0
        c1 = CRIMSON[2] if stripe else PLASTER_CREAM[3]
        d.line([(sx, 28), (sx, 36)], fill=c1, width=1)
        d.point((sx, 37), fill=shade(c1, 0.72))
    for sx in range(32, 56):
        stripe = ((sx - 32) // 3) % 2 == 0
        c2 = COBALT[2] if stripe else PLASTER_CREAM[3]
        d.line([(sx, 28), (sx, 36)], fill=c2, width=1)
        d.point((sx, 37), fill=shade(c2, 0.72))
    # Crates, barrels & produce baskets on stalls
    d.rectangle([14, 48, 28, 55], fill=WOOD_OAK[2], outline=WOOD_DARK[0])
    d.rectangle([16, 44, 21, 48], fill=ROOF_TERRA[3])  # apples/bread
    d.rectangle([22, 45, 27, 48], fill=GOLD[2])        # grain/cheese
    d.rectangle([36, 48, 50, 55], fill=WOOD_OAK[2], outline=WOOD_DARK[0])
    d.ellipse([37, 43, 43, 49], fill=COBALT[2])        # cloth bolts
    d.rectangle([44, 44, 49, 49], fill=LEAF_EMERALD[2])
    # Hanging guild gold coin sign
    d.ellipse([29, 20, 35, 26], fill=GOLD[2], outline=OUTLINE)
    draw_foundation(d, 9, 55, 57, STONE_WARM[0])
    return finalize(im)


# ---------------------------------------------------------------------------
# 2. SYLVAN (6): great_tree (72x72), leaf_hut, canopy_tower, conservatory, root_shrine, grove_hall
# ---------------------------------------------------------------------------
def bld_syl_great_tree() -> Image.Image:
    im = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Massive gnarled buttress trunk & sprawling roots
    d.polygon([(14, 68), (22, 50), (26, 28), (46, 28), (50, 50), (58, 68)], fill=WOOD_BARK[1])
    d.polygon([(26, 28), (34, 28), (31, 67), (16, 67)], fill=WOOD_BARK[2])
    d.polygon([(40, 28), (46, 28), (56, 67), (43, 67)], fill=WOOD_BARK[0])
    # Bark ridges
    for bx in (26, 31, 38, 44):
        d.line([(bx, 34), (bx + (bx - 36) // 4, 63)], fill=WOOD_BARK[0], width=1)
    # Glowing carved leaf-arch doorway
    draw_door(d, 36, 65, 11, 14, WOOD_DARK[0], LEAF_EMERALD[3], arched=True, glow=FIRE_GLOW[3])
    # Balcony ring halfway up trunk + hanging golden lanterns
    d.rectangle([18, 44, 54, 47], fill=WOOD_OAK[2], outline=WOOD_DARK[0])
    for lx in (20, 51):
        d.rectangle([lx, 48, lx + 2, 51], fill=GOLD[3])
    # Triple-tiered towering lush emerald canopy crown!
    draw_foliage_puff(im, 20, 31, 14, 10, LEAF_EMERALD, seed=101, accents=(GOLD[3],))
    draw_foliage_puff(im, 52, 31, 14, 10, LEAF_EMERALD, seed=102, accents=(LEAF_EMERALD[3],))
    draw_foliage_puff(im, 36, 22, 22, 14, LEAF_EMERALD, seed=103, accents=(GOLD[3], LEAF_EMERALD[3]))
    draw_foliage_puff(im, 36, 12, 13, 9, LEAF_MOSS, seed=104, accents=(GOLD[3],))
    # Tiny glowing window inside crown
    d = ImageDraw.Draw(im)
    draw_window(d, 34, 34, 4, 5, WOOD_BARK[0], FIRE_GLOW[3], mullion=False)
    d.rectangle([28, 66, 44, 68], fill=LEAF_MOSS[2])
    return finalize(im)


def bld_syl_leaf_hut() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Rounded woody bark wall nestled on moss
    d.ellipse([14, 36, 50, 60], fill=WOOD_BARK[1])
    d.pieslice([14, 36, 50, 60], start=90, end=270, fill=WOOD_BARK[2])
    d.rectangle([14, 52, 50, 58], fill=WOOD_BARK[1])
    # Cozy round glowing doorway + leaf-rimmed window
    d.ellipse([26, 44, 38, 58], fill=LEAF_MOSS[2])
    d.ellipse([28, 46, 36, 57], fill=WOOD_OAK[2], outline=WOOD_DARK[0])
    d.ellipse([19, 46, 25, 52], fill=FIRE_GLOW[3], outline=WOOD_DARK[0])
    # Huge leafy moss-shingled dome roof!
    draw_foliage_puff(im, 32, 31, 20, 15, LEAF_EMERALD, seed=111, accents=(GOLD[3], hx("#F4B2C2")))
    d = ImageDraw.Draw(im)
    # Small moss chimney + warm lantern
    d.rectangle([42, 16, 46, 25], fill=STONE_WARM[1], outline=OUTLINE)
    d.rectangle([41, 49, 43, 52], fill=GOLD[3])
    draw_foundation(d, 13, 51, 58, LEAF_MOSS[0])
    return finalize(im)


def bld_syl_canopy_tower() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Slender twisting wood tower + vine spiral
    paint_cylinder(arr, 32, 24, 59, 8.0, WOOD_BARK, seed=121, brick_h=6)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Vine wrapping trunk
    for y in range(28, 56):
        vx = int(32 + math.sin(y * 0.35) * 6.5)
        d.rectangle([vx, y, vx + 1, y + 1], fill=LEAF_EMERALD[2])
    # Elevated timber lookout deck
    d.rectangle([17, 22, 47, 27], fill=WOOD_OAK[2], outline=WOOD_DARK[0])
    for px in range(18, 47, 4):
        d.line([(px, 19), (px, 23)], fill=WOOD_OAK[3], width=1)
    # Pointed woven leaf spire roof
    arr = np.array(im)
    paint_cone_roof(arr, 32, 6, 21, 14.5, LEAF_EMERALD, seed=122, curve_pow=0.92)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    d.ellipse([30, 3, 34, 7], fill=CYAN_MAGIC[2])
    draw_door(d, 32, 59, 6, 9, WOOD_DARK[0], LEAF_MOSS[2], arched=True, glow=FIRE_GLOW[2])
    draw_window(d, 30, 34, 4, 4, WOOD_DARK[0], FIRE_GLOW[3], mullion=False)
    d.rectangle([16, 27, 18, 30], fill=GOLD[3])
    d.rectangle([46, 27, 48, 30], fill=GOLD[3])
    draw_foundation(d, 22, 42, 59, LEAF_MOSS[0])
    return finalize(im)


def bld_syl_conservatory() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Stone dwarf-wall greenhouse base
    paint_stone_rect(arr, 10, 44, 54, 58, STONE_WARM, seed=131, shade_x=0.14)
    # Glowing turquoise glass dome!
    paint_dome(arr, 32, 42, 20, 22, CYAN_MAGIC, rib_cols=4, top_only=True)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Visible lush plants glowing inside glass
    d.ellipse([18, 30, 30, 43], fill=LEAF_EMERALD[2])
    d.ellipse([32, 28, 46, 43], fill=LEAF_EMERALD[1])
    d.point((24, 32), fill=hx("#FF9EC0"))
    d.point((38, 31), fill=GOLD[3])
    # Bronze framework ribs + collar
    d.arc([12, 20, 52, 62], start=180, end=360, fill=BRONZE[2], width=2)
    d.line([(32, 18), (32, 44)], fill=BRONZE[2], width=2)
    d.line([(21, 24), (17, 44)], fill=BRONZE[1], width=1)
    d.line([(43, 24), (47, 44)], fill=BRONZE[1], width=1)
    d.rectangle([10, 42, 54, 44], fill=BRONZE[2])
    # Finial cupola + arched glass door
    d.ellipse([29, 15, 35, 20], fill=GOLD[2])
    draw_door(d, 32, 58, 8, 12, CYAN_MAGIC[1], BRONZE[2], arched=True, glow=CYAN_MAGIC[2])
    draw_foundation(d, 9, 55, 58, LEAF_MOSS[0])
    return finalize(im)


def bld_syl_root_shrine() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Sacred glowing spring basin
    d.ellipse([12, 44, 52, 60], fill=STONE_WARM[1], outline=STONE_WARM[0])
    d.ellipse([16, 47, 48, 57], fill=CYAN_MAGIC[1])
    d.ellipse([22, 49, 42, 55], fill=CYAN_MAGIC[2])
    d.ellipse([27, 50, 35, 53], fill=CYAN_MAGIC[3])
    # Twin soaring crescent bark arches
    d.arc([14, 12, 50, 52], start=145, end=395, fill=WOOD_BARK[1], width=6)
    d.arc([15, 13, 49, 51], start=150, end=275, fill=WOOD_BARK[2], width=3)
    # Floating luminous rune crystal inside arch
    d.polygon([(32, 22), (37, 30), (32, 39), (27, 30)], fill=CYAN_MAGIC[2], outline=CYAN_MAGIC[3])
    d.polygon([(32, 25), (34, 30), (32, 35), (30, 30)], fill=hx("#FFFFFF"))
    # Crown foliage sprigs
    draw_foliage_puff(im, 20, 22, 7, 6, LEAF_EMERALD, seed=141, accents=(GOLD[3],))
    draw_foliage_puff(im, 44, 22, 7, 6, LEAF_EMERALD, seed=142, accents=(LEAF_SAKURA[2],))
    return finalize(im)


def bld_syl_grove_hall() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_timber_rect(arr, 10, 34, 54, 58, WOOD_OAK, seed=151, vertical=True)
    paint_roof_trap(arr, 32, 16, 36, 38, 54, LEAF_MOSS, trim_col=WOOD_BARK[2], seed=152, curve=-0.22)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Curved mossy gable + elk antlers over door!
    d.line([(24, 30), (32, 20), (40, 30)], fill=WOOD_BARK[3], width=2)
    d.line([(32, 37), (26, 33), (23, 30)], fill=BONE[2], width=1)
    d.line([(32, 37), (38, 33), (41, 30)], fill=BONE[2], width=1)
    d.point((25, 31), fill=BONE[3])
    d.point((39, 31), fill=BONE[3])
    draw_door(d, 32, 58, 9, 13, WOOD_DARK[0], LEAF_MOSS[2], arched=True, glow=FIRE_GLOW[3])
    for wx in (15, 43):
        draw_window(d, wx, 42, 6, 6, WOOD_BARK[0], FIRE_GLOW[3])
    draw_foundation(d, 9, 55, 58, LEAF_MOSS[0])
    return finalize(im)


# ---------------------------------------------------------------------------
# 3. ASHVEIL (6): blood_spire (72x72), mausoleum, belfry, observatory, velvet_manor, lantern_gate
# ---------------------------------------------------------------------------
def bld_ash_blood_spire() -> Image.Image:
    im = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
    arr = np.array(im)
    # Lower gothic base + flanking lancet turrets
    paint_stone_rect(arr, 14, 42, 58, 67, STONE_DARK, seed=201, shade_x=0.25)
    paint_stone_rect(arr, 24, 22, 48, 67, STONE_DARK, seed=202, shade_x=0.25)
    paint_cone_roof(arr, 36, 4, 24, 11.0, ROOF_CRIMSON, seed=203, curve_pow=0.95)
    paint_cone_roof(arr, 16, 22, 42, 6.5, OBSIDIAN, seed=204, curve_pow=0.95)
    paint_cone_roof(arr, 56, 22, 42, 6.5, OBSIDIAN, seed=205, curve_pow=0.95)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Glowing crimson-violet blood-rose window!
    d.ellipse([29, 29, 43, 43], fill=OBSIDIAN[0], outline=STONE_DARK[3])
    d.ellipse([31, 31, 41, 41], fill=CRIMSON[1])
    d.ellipse([33, 33, 39, 39], fill=VIOLET_GLOW[2])
    d.point((36, 36), fill=hx("#FFF0F4"))
    # Arched iron gate + hanging crimson pennants
    draw_door(d, 36, 67, 10, 15, OBSIDIAN[0], CRIMSON[1], arched=True, glow=CRIMSON[2])
    draw_banner(d, 20, 46, 5, 11, CRIMSON, VIOLET_GLOW[2])
    draw_banner(d, 52, 46, 5, 11, CRIMSON, VIOLET_GLOW[2])
    for wx in (15, 55):
        draw_window(d, wx, 48, 2, 6, OBSIDIAN[0], VIOLET_GLOW[2], mullion=False)
    # Wrought-iron finials
    d.line([(36, 1), (36, 5)], fill=STONE_DARK[3], width=1)
    d.point((36, 1), fill=CRIMSON[3])
    draw_foundation(d, 13, 59, 67, OBSIDIAN[0])
    return finalize(im)


def bld_ash_mausoleum() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 12, 32, 52, 58, STONE_DARK, seed=211, shade_x=0.22)
    paint_roof_trap(arr, 32, 20, 32, 2, 46, OBSIDIAN, trim_col=STONE_DARK[3], seed=212)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Classical pediment skull medallion
    d.ellipse([29, 24, 35, 30], fill=BONE[2], outline=OUTLINE)
    d.point((31, 27), fill=CRIMSON[2])
    d.point((33, 27), fill=CRIMSON[2])
    # Pillared dark iron gate
    for px in (15, 22, 41, 48):
        d.rectangle([px, 34, px + 2, 57], fill=STONE_DARK[3])
    draw_door(d, 32, 58, 12, 16, OBSIDIAN[0], STONE_DARK[3], arched=True)
    for gx in range(28, 37, 2):
        d.line([(gx, 45), (gx, 57)], fill=IRON_STEEL[2], width=1)
    # Twin glowing violet braziers flanking entrance
    for bx in (20, 44):
        d.rectangle([bx - 2, 51, bx + 2, 57], fill=OBSIDIAN[1])
        d.ellipse([bx - 2, 47, bx + 2, 52], fill=VIOLET_GLOW[2])
        d.point((bx, 48), fill=VIOLET_GLOW[3])
    draw_foundation(d, 10, 54, 58, OBSIDIAN[0])
    return finalize(im)


def bld_ash_belfry() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 22, 32, 42, 59, STONE_DARK, seed=221, shade_x=0.26)
    paint_cone_roof(arr, 32, 4, 21, 9.5, ROOF_CRIMSON, seed=222, curve_pow=0.95)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Open arched belfry room + hanging bronze bell
    d.rectangle([22, 20, 42, 32], fill=STONE_DARK[2])
    d.rectangle([26, 22, 38, 31], fill=OBSIDIAN[0])
    d.polygon([(29, 29), (30, 24), (34, 24), (35, 29)], fill=BRONZE[2], outline=OUTLINE)
    d.point((32, 30), fill=GOLD[3])
    # Gargoyle eaves + vertical lancet
    d.line([(20, 21), (22, 23)], fill=STONE_DARK[3], width=2)
    d.line([(44, 21), (42, 23)], fill=STONE_DARK[3], width=2)
    draw_window(d, 30, 36, 4, 7, OBSIDIAN[0], VIOLET_GLOW[2], mullion=False)
    draw_door(d, 32, 59, 7, 10, OBSIDIAN[0], STONE_DARK[3], arched=True)
    draw_foundation(d, 20, 44, 59, OBSIDIAN[0])
    return finalize(im)


def bld_ash_observatory() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_cylinder(arr, 32, 30, 59, 13.0, STONE_DARK, seed=231, brick_h=4)
    paint_dome(arr, 32, 30, 14.5, 16.0, OBSIDIAN, rib_cols=3, top_only=True)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Rotating dome slit glowing violet starlight + brass telescope!
    d.polygon([(31, 15), (39, 17), (41, 29), (33, 29)], fill=VIOLET_GLOW[1])
    d.line([(36, 23), (50, 13)], fill=BRONZE[2], width=4)
    d.line([(36, 23), (50, 13)], fill=GOLD[2], width=2)
    d.ellipse([48, 11, 52, 15], fill=CYAN_MAGIC[3])
    # Brass dome rim + lit arched windows
    d.rectangle([17, 29, 47, 31], fill=BRONZE[2])
    draw_window(d, 24, 38, 4, 6, OBSIDIAN[0], VIOLET_GLOW[2])
    draw_window(d, 36, 38, 4, 6, OBSIDIAN[0], VIOLET_GLOW[2])
    draw_door(d, 32, 59, 7, 10, OBSIDIAN[0], BRONZE[2], arched=True)
    draw_foundation(d, 18, 46, 59, OBSIDIAN[0])
    return finalize(im)


def bld_ash_velvet_manor() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 10, 32, 54, 58, STONE_DARK, seed=241, shade_x=0.22)
    paint_roof_trap(arr, 32, 16, 32, 36, 50, ROOF_CRIMSON, trim_col=IRON_STEEL[3], seed=242)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Twin gothic gable dormers
    for dx in (21, 43):
        d.polygon([(dx - 6, 31), (dx, 17), (dx + 6, 31)], fill=STONE_DARK[2], outline=OUTLINE)
        draw_window(d, dx - 2, 23, 4, 5, OBSIDIAN[0], VIOLET_GLOW[2], mullion=False)
    # Tall iron chimneys
    for cx_c in (15, 49):
        d.rectangle([cx_c - 2, 8, cx_c + 2, 20], fill=OBSIDIAN[1], outline=OUTLINE)
    # Glowing crimson-amber lower windows & grand doorway
    for wx in (15, 44):
        draw_window(d, wx, 40, 5, 7, OBSIDIAN[0], FIRE_GLOW[3])
    draw_door(d, 32, 58, 9, 13, OBSIDIAN[0], CRIMSON[2], arched=True)
    # Low wrought-iron fence tips
    for fx in range(10, 55, 4):
        d.line([(fx, 53), (fx, 58)], fill=IRON_STEEL[1], width=1)
    draw_foundation(d, 9, 55, 58, OBSIDIAN[0])
    return finalize(im)


def bld_ash_lantern_gate() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 11, 18, 23, 59, OBSIDIAN, seed=251, shade_x=0.22)
    paint_stone_rect(arr, 41, 18, 53, 59, OBSIDIAN, seed=252, shade_x=0.22)
    # Arch lintel spanning between twin pillars
    paint_stone_rect(arr, 18, 16, 46, 26, STONE_DARK, seed=253)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Glowing crimson-violet portal void under iron bars
    d.rectangle([23, 27, 41, 58], fill=VIOLET_GLOW[0])
    d.ellipse([23, 24, 41, 40], fill=VIOLET_GLOW[1])
    for gx in range(25, 40, 3):
        d.line([(gx, 26), (gx, 58)], fill=IRON_STEEL[2], width=1)
    d.line([(23, 38), (41, 38)], fill=IRON_STEEL[1], width=1)
    # Pointed obsidian caps & hanging glowing crimson lanterns!
    for px in (17, 47):
        d.polygon([(px - 6, 18), (px, 6), (px + 6, 18)], fill=ROOF_CRIMSON[1], outline=OUTLINE)
        d.line([(px, 34), (px + (5 if px < 32 else -5), 34)], fill=IRON_STEEL[2], width=1)
        lx = px + (5 if px < 32 else -5)
        d.rectangle([lx - 2, 35, lx + 2, 41], fill=CRIMSON[2], outline=GOLD[2])
        d.point((lx, 38), fill=FIRE_GLOW[3])
    draw_foundation(d, 10, 54, 59, OBSIDIAN[0])
    return finalize(im)


# ---------------------------------------------------------------------------
# 4. IRONKIN (6): citadel (72x72), foundry, stone_hall, clocktower, bastion, smelter
# ---------------------------------------------------------------------------
def bld_irn_citadel() -> Image.Image:
    im = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
    arr = np.array(im)
    # Heavy stepped ziggurat fortress
    paint_stone_rect(arr, 8, 38, 64, 67, STONE_COOL, seed=301, shade_x=0.24)
    paint_stone_rect(arr, 16, 22, 56, 40, STONE_COOL, seed=302, shade_x=0.24)
    paint_stone_rect(arr, 26, 12, 46, 24, IRON_STEEL, seed=303, shade_x=0.22)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    draw_battlements(d, 9, 63, 40, 5, 4, IRON_STEEL)
    draw_battlements(d, 17, 55, 24, 4, 4, IRON_STEEL)
    # Twin smoking industrial stacks
    for sx in (28, 42):
        d.rectangle([sx - 2, 4, sx + 2, 13], fill=IRON_STEEL[1], outline=OUTLINE)
        d.line([(sx - 2, 5), (sx + 2, 5)], fill=FIRE_GLOW[2], width=1)
    # Colossal bronze-framed dwarven gate + glowing amber forge crest
    d.rectangle([28, 46, 44, 66], fill=BRONZE[1], outline=BRONZE[3])
    draw_door(d, 36, 66, 10, 14, IRON_STEEL[0], BRONZE[2], arched=False, glow=FIRE_GLOW[2])
    # Anvil relief emblem
    d.rectangle([32, 30, 40, 33], fill=BRONZE[3])
    d.rectangle([34, 33, 38, 36], fill=BRONZE[2])
    # Cobalt banners
    draw_banner(d, 15, 46, 6, 12, COBALT, BRONZE[3])
    draw_banner(d, 57, 46, 6, 12, COBALT, BRONZE[3])
    draw_window(d, 21, 28, 5, 5, IRON_STEEL[0], FIRE_GLOW[3])
    draw_window(d, 46, 28, 5, 5, IRON_STEEL[0], FIRE_GLOW[3])
    draw_foundation(d, 7, 65, 67, IRON_STEEL[0])
    return finalize(im)


def bld_irn_foundry() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 10, 30, 54, 58, STONE_COOL, seed=311, shade_x=0.22)
    paint_roof_trap(arr, 32, 20, 31, 44, 48, IRON_STEEL, trim_col=BRONZE[2], seed=312)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Giant industrial smokestack glowing molten at top
    d.rectangle([42, 6, 51, 25], fill=IRON_STEEL[1], outline=OUTLINE)
    d.rectangle([41, 5, 52, 8], fill=BRONZE[2])
    d.line([(43, 6), (50, 6)], fill=FIRE_GLOW[3], width=1)
    # Huge open glowing furnace bay!
    d.rectangle([16, 40, 38, 58], fill=BRONZE[1], outline=OUTLINE)
    d.rectangle([18, 42, 36, 57], fill=FIRE_GLOW[1])
    d.rectangle([20, 46, 34, 57], fill=FIRE_GLOW[2])
    d.rectangle([23, 50, 31, 57], fill=FIRE_GLOW[3])
    # Riveted steel anvil outside
    d.rectangle([42, 51, 50, 54], fill=IRON_STEEL[3])
    d.rectangle([44, 54, 48, 58], fill=IRON_STEEL[1])
    # Gear emblem on upper wall
    d.ellipse([21, 24, 29, 32], fill=BRONZE[2], outline=OUTLINE)
    d.ellipse([24, 27, 26, 29], fill=IRON_STEEL[0])
    draw_foundation(d, 9, 55, 58, IRON_STEEL[0])
    return finalize(im)


def bld_irn_stone_hall() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 10, 32, 54, 58, STONE_COOL, seed=321, shade_x=0.20)
    paint_roof_trap(arr, 32, 18, 33, 36, 52, BRONZE, trim_col=BRONZE[3], seed=322)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Heavy carved dwarven colonnade pillars
    for px in (13, 22, 39, 48):
        d.rectangle([px, 34, px + 3, 57], fill=STONE_COOL[3], outline=STONE_COOL[0])
    draw_door(d, 32, 58, 10, 14, BRONZE[1], STONE_COOL[3], arched=False, glow=FIRE_GLOW[2])
    draw_banner(d, 19, 36, 5, 11, COBALT, BRONZE[3])
    draw_banner(d, 45, 36, 5, 11, COBALT, BRONZE[3])
    draw_foundation(d, 9, 55, 58, IRON_STEEL[0])
    return finalize(im)


def bld_irn_clocktower() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 20, 20, 44, 59, STONE_COOL, seed=331, shade_x=0.24)
    paint_cone_roof(arr, 32, 5, 20, 12.0, ROOF_JADE, seed=332, curve_pow=0.90)  # oxidized copper patina!
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Giant ivory & brass clock face!
    d.ellipse([24, 24, 40, 40], fill=BRONZE[2], outline=OUTLINE)
    d.ellipse([26, 26, 38, 38], fill=PLASTER_CREAM[3])
    d.line([(32, 32), (32, 27)], fill=OUTLINE, width=1)
    d.line([(32, 32), (36, 34)], fill=OUTLINE, width=1)
    d.point((32, 32), fill=CRIMSON[2])
    # Riveted bronze trim band + arched steel door
    d.rectangle([19, 43, 45, 45], fill=BRONZE[2])
    draw_door(d, 32, 59, 8, 11, IRON_STEEL[1], BRONZE[2], arched=True)
    d.line([(32, 2), (32, 6)], fill=GOLD[2], width=1)
    draw_foundation(d, 18, 46, 59, IRON_STEEL[0])
    return finalize(im)


def bld_irn_bastion() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 13, 28, 51, 58, IRON_STEEL, seed=341, shade_x=0.25)
    # Sloped upper armored parapet
    paint_roof_trap(arr, 32, 20, 29, 32, 42, STONE_COOL, trim_col=IRON_STEEL[3], seed=342)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    draw_battlements(d, 15, 49, 21, 5, 4, IRON_STEEL)
    # Dark cannon/gun embrasures + riveted steel collar
    d.rectangle([12, 40, 52, 43], fill=BRONZE[1])
    for ex in (18, 30, 42):
        d.rectangle([ex, 32, ex + 4, 37], fill=OUTLINE)
        d.point((ex + 1, 34), fill=FIRE_GLOW[2])
    draw_door(d, 32, 58, 9, 11, IRON_STEEL[0], BRONZE[2], arched=False)
    # Cobalt flag pole
    d.line([(46, 8), (46, 20)], fill=IRON_STEEL[3], width=1)
    d.polygon([(46, 8), (55, 11), (46, 14)], fill=COBALT[2])
    draw_foundation(d, 12, 52, 58, IRON_STEEL[0])
    return finalize(im)


def bld_irn_smelter() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_dome(arr, 30, 50, 17, 22, IRON_STEEL, rib_cols=3, top_only=True)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    d.rectangle([13, 49, 47, 58], fill=STONE_COOL[1], outline=OUTLINE)
    # Tall iron chimney + copper elbow pipe
    d.rectangle([26, 8, 34, 30], fill=IRON_STEEL[2], outline=OUTLINE)
    d.rectangle([24, 7, 36, 10], fill=BRONZE[2])
    d.line([(42, 34), (50, 34), (50, 54)], fill=BRONZE[2], width=4)
    # Glowing molten slag trough!
    d.rectangle([18, 52, 42, 57], fill=STONE_COOL[0])
    d.rectangle([20, 53, 40, 56], fill=FIRE_GLOW[2])
    d.line([(23, 54), (37, 54)], fill=FIRE_GLOW[3], width=1)
    # Furnace eye grate
    d.ellipse([24, 36, 36, 46], fill=FIRE_GLOW[1], outline=BRONZE[2])
    d.ellipse([27, 39, 33, 44], fill=FIRE_GLOW[3])
    draw_foundation(d, 12, 52, 58, IRON_STEEL[0])
    return finalize(im)


# ---------------------------------------------------------------------------
# 5. SPOREBORN / BLIGHT (6): spore_hive (72x72), bulb_dome, chitin_spire, pustule_nest, acid_pit, mycel_gate
# ---------------------------------------------------------------------------
def bld_blt_spore_hive() -> Image.Image:
    im = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Sprawling purple mycelium base & pulsing stalk
    d.polygon([(12, 66), (22, 40), (30, 14), (42, 14), (50, 40), (60, 66)], fill=BLIGHT_CAP[0])
    d.polygon([(20, 66), (27, 38), (33, 14), (39, 14), (45, 38), (52, 66)], fill=BLIGHT_CAP[1])
    # Triple layered jagged fungal umbrella caps
    for (cy, rx, ry, col) in ((44, 24, 9, BLIGHT_CAP[1]), (29, 19, 8, BLIGHT_CAP[2]), (16, 12, 7, BLIGHT_CAP[3])):
        d.ellipse([36 - rx, cy - ry, 36 + rx, cy + ry], fill=col, outline=BLIGHT_CAP[0])
        d.ellipse([36 - rx + 3, cy - ry + 1, 36 + rx - 6, cy + ry - 4], fill=shade(col, 1.18))
    # Glowing lime pustules & spots
    for (px, py, pr) in ((20, 43, 3), (48, 42, 3.5), (27, 28, 3), (44, 27, 2.5), (34, 15, 2.5), (16, 56, 3.5), (55, 57, 3)):
        d.ellipse([px - pr, py - pr, px + pr, py + pr], fill=BLIGHT_LIME[2], outline=BLIGHT_LIME[0])
        d.point((px - 1, py - 1), fill=BLIGHT_LIME[3])
    # Dripping slime tendril maw entrance
    draw_door(d, 36, 66, 12, 14, BLIGHT_CAP[0], BLIGHT_LIME[2], arched=True, glow=BLIGHT_LIME[1])
    d.point((36, 60), fill=BLIGHT_LIME[3])
    return finalize(im)


def bld_blt_bulb_dome() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Pale gill mushroom stalk
    d.rectangle([20, 36, 44, 58], fill=BLIGHT_GILL[2])
    d.rectangle([34, 36, 44, 58], fill=BLIGHT_GILL[1])
    for gx in range(22, 43, 4):
        d.line([(gx, 36), (gx, 56)], fill=BLIGHT_GILL[0], width=1)
    # Giant spotted bulbous magenta toadstool cap!
    d.ellipse([8, 12, 56, 42], fill=BLIGHT_CAP[1])
    d.pieslice([8, 12, 56, 42], start=170, end=330, fill=BLIGHT_CAP[2])
    d.ellipse([14, 14, 42, 30], fill=BLIGHT_CAP[3])
    # Glowing lime spots
    for sx, sy, sr in ((18, 26, 3), (28, 19, 3.5), (42, 23, 3.2), (34, 31, 2.5), (47, 31, 2.2)):
        d.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=BLIGHT_LIME[2])
        d.point((sx - 1, sy - 1), fill=BLIGHT_LIME[3])
    draw_door(d, 32, 58, 9, 11, BLIGHT_CAP[0], BLIGHT_GILL[0], arched=True, glow=BLIGHT_LIME[1])
    return finalize(im)


def bld_blt_chitin_spire() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Curved segmented scorpion-horn chitin spire!
    for s in range(10):
        u = s / 9.0
        cy = 56 - u * 44
        cx = 30 + math.sin(u * 2.2) * 5.0
        hw = 15.0 * (1.0 - u * 0.78)
        col = BLIGHT_CAP[0] if s % 2 == 0 else BLIGHT_CAP[2]
        d.ellipse([cx - hw, cy - 5, cx + hw, cy + 5], fill=col)
        if s < 8:
            # Glowing lime energy seam crack between chitin rings!
            d.line([(cx - hw * 0.65, cy + 2), (cx + hw * 0.65, cy + 2)], fill=BLIGHT_LIME[2], width=1)
    # Side thorns
    d.polygon([(20, 42), (10, 34), (18, 48)], fill=BLIGHT_CAP[1])
    d.polygon([(42, 34), (54, 24), (44, 42)], fill=BLIGHT_CAP[0])
    d.ellipse([30, 8, 36, 14], fill=BLIGHT_LIME[3])
    return finalize(im)


def bld_blt_pustule_nest() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Sprawling dark mycelium mat
    d.ellipse([10, 38, 54, 58], fill=BLIGHT_CAP[0])
    # Cluster of bulbous glowing lime & violet egg sacs
    sacs = [
        (20, 42, 9, BLIGHT_CAP[2]),
        (44, 44, 8, BLIGHT_CAP[1]),
        (32, 36, 11, BLIGHT_LIME[1]),
        (26, 48, 7, BLIGHT_LIME[2]),
        (39, 49, 6, BLIGHT_CAP[3]),
    ]
    for sx, sy, sr, col in sacs:
        d.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=col, outline=BLIGHT_CAP[0])
        d.ellipse([sx - sr // 2, sy - sr // 2, sx, sy], fill=lerp_c(col, (255, 255, 235, 255), 0.55))
    return finalize(im)


def bld_blt_acid_pit() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Cratered chitin rim
    d.ellipse([10, 28, 54, 56], fill=BLIGHT_CAP[1], outline=BLIGHT_CAP[0])
    # Bubbling neon-lime acid caldera
    d.ellipse([15, 32, 49, 51], fill=BLIGHT_LIME[0])
    d.ellipse([17, 34, 47, 49], fill=BLIGHT_LIME[2])
    # Rising toxic bubbles
    for bx, by, br in ((25, 41, 3), (36, 43, 4), (32, 36, 2.5), (41, 39, 2)):
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=BLIGHT_LIME[3], outline=BLIGHT_LIME[1])
    # Curved bone ribs arching across pool rim!
    d.arc([12, 16, 36, 44], start=170, end=310, fill=BONE[2], width=3)
    d.arc([28, 16, 52, 44], start=230, end=370, fill=BONE[1], width=3)
    return finalize(im)


def bld_blt_mycel_gate() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Twin twisted purple fungal arch ribs
    d.arc([12, 12, 52, 58], start=165, end=375, fill=BLIGHT_CAP[1], width=9)
    d.arc([14, 14, 50, 56], start=175, end=275, fill=BLIGHT_CAP[2], width=4)
    # Pale bone spikes protruding along crest
    for sx, sy, tx, ty in ((18, 22, 10, 12), (32, 12, 32, 4), (46, 22, 54, 12)):
        d.polygon([(sx - 2, sy), (tx, ty), (sx + 2, sy)], fill=BONE[2])
    # Hanging glowing spore sacs under arch
    for lx in (24, 32, 40):
        d.line([(lx, 22), (lx, 30)], fill=BLIGHT_CAP[0], width=1)
        d.ellipse([lx - 2, 29, lx + 2, 34], fill=BLIGHT_LIME[2])
    # Swirling toxic portal mist base
    d.rectangle([22, 44, 42, 58], fill=BLIGHT_LIME[0])
    d.ellipse([23, 38, 41, 56], fill=BLIGHT_LIME[1])
    d.ellipse([27, 42, 37, 52], fill=BLIGHT_LIME[2])
    return finalize(im)


# ---------------------------------------------------------------------------
# 6. ORCS (6): warhall (72x72), skull_tent, longhouse, bone_forge, palisade_tower, war_pit
# ---------------------------------------------------------------------------
def bld_orc_warhall() -> Image.Image:
    im = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
    arr = np.array(im)
    # Rugged dark timber hall
    paint_timber_rect(arr, 14, 36, 58, 66, WOOD_DARK, seed=501, vertical=True)
    # Steep jagged crimson hide war-roof
    paint_roof_trap(arr, 36, 16, 38, 34, 56, ROOF_HIDE, trim_col=BONE[2], seed=502)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Sharpened palisade stake wings
    for sx in (8, 11, 59, 62):
        d.polygon([(sx, 66), (sx + 1, 44), (sx + 3, 66)], fill=WOOD_OAK[1])
    # Giant curved ivory mammoth tusks flanking entrance!
    d.polygon([(14, 62), (10, 44), (16, 36), (19, 44), (20, 62)], fill=BONE[2], outline=OUTLINE)
    d.polygon([(58, 62), (62, 44), (56, 36), (53, 44), (52, 62)], fill=BONE[1], outline=OUTLINE)
    # Horned skull crest above gate
    d.ellipse([30, 20, 42, 31], fill=BONE[3], outline=OUTLINE)
    d.line([(29, 23), (22, 13)], fill=BONE[2], width=3)
    d.line([(43, 23), (50, 13)], fill=BONE[2], width=3)
    d.point((33, 26), fill=FIRE_GLOW[2])
    d.point((39, 26), fill=FIRE_GLOW[2])
    # Roaring side war-braziers + wide timber gate
    for bx in (22, 50):
        d.rectangle([bx - 2, 58, bx + 2, 65], fill=IRON_STEEL[1])
        d.ellipse([bx - 3, 52, bx + 3, 59], fill=FIRE_GLOW[2])
        d.point((bx, 54), fill=FIRE_GLOW[3])
    draw_door(d, 36, 66, 12, 16, WOOD_OAK[0], IRON_STEEL[2], arched=True, glow=FIRE_GLOW[1])
    draw_foundation(d, 8, 64, 66, WOOD_DARK[0])
    return finalize(im)


def bld_orc_skull_tent() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_cone_roof(arr, 32, 14, 57, 21.0, ROOF_HIDE, seed=511, curve_pow=0.92)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Protruding crossed lashed tent poles at top
    d.line([(22, 7), (36, 20)], fill=WOOD_OAK[2], width=2)
    d.line([(42, 7), (28, 20)], fill=WOOD_OAK[1], width=2)
    # Horizontal stitched rawhide seam
    d.line([(16, 40), (48, 40)], fill=BONE[1], width=1)
    for sx in range(18, 48, 5):
        d.line([(sx, 39), (sx, 41)], fill=BONE[2], width=1)
    # Horned skull emblem at peak + crimson entrance flap
    d.ellipse([28, 12, 36, 19], fill=BONE[3])
    d.line([(27, 14), (22, 8)], fill=BONE[2], width=2)
    d.line([(37, 14), (42, 8)], fill=BONE[2], width=2)
    d.polygon([(25, 57), (32, 41), (39, 57)], fill=hx("#1A1312"), outline=CRIMSON[2])
    draw_foundation(d, 11, 53, 57, WOOD_DARK[0])
    return finalize(im)


def bld_orc_longhouse() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_timber_rect(arr, 10, 34, 54, 57, WOOD_DARK, seed=521, vertical=False)
    paint_roof_trap(arr, 32, 20, 36, 42, 54, ROOF_HIDE, trim_col=WOOD_OAK[2], seed=522)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Crossed axe gable poles
    for gx in (14, 50):
        d.line([(gx - 3, 14), (gx + 3, 22)], fill=WOOD_OAK[2], width=2)
    # Hanging iron war shields on wall
    for sx in (18, 46):
        d.ellipse([sx - 4, 42, sx + 4, 50], fill=IRON_STEEL[2], outline=CRIMSON[2])
        d.point((sx, 46), fill=GOLD[2])
    draw_door(d, 32, 57, 9, 13, WOOD_OAK[1], IRON_STEEL[2], arched=True)
    # Brazier
    d.rectangle([50, 52, 54, 57], fill=IRON_STEEL[1])
    d.ellipse([50, 47, 54, 52], fill=FIRE_GLOW[2])
    draw_foundation(d, 9, 55, 57, WOOD_DARK[0])
    return finalize(im)


def bld_orc_bone_forge() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_roof_trap(arr, 32, 20, 32, 34, 50, ROOF_HIDE, trim_col=BONE[2], seed=531)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Open spiked timber shelter posts
    for px in (12, 49):
        d.rectangle([px, 31, px + 3, 58], fill=WOOD_OAK[1])
    # Blazing open fire pit furnace
    d.ellipse([20, 42, 44, 58], fill=STONE_COOL[0], outline=OUTLINE)
    d.ellipse([23, 45, 41, 55], fill=FIRE_GLOW[1])
    d.ellipse([26, 47, 38, 53], fill=FIRE_GLOW[2])
    d.ellipse([29, 48, 35, 52], fill=FIRE_GLOW[3])
    # Giant curved bone rib overhang
    d.arc([16, 10, 48, 36], start=180, end=360, fill=BONE[2], width=3)
    draw_foundation(d, 11, 53, 58, WOOD_DARK[0])
    return finalize(im)


def bld_orc_palisade_tower() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Sharpened angled timber support legs
    d.line([(20, 58), (26, 26)], fill=WOOD_OAK[1], width=4)
    d.line([(44, 58), (38, 26)], fill=WOOD_OAK[0], width=4)
    d.line([(24, 46), (40, 36)], fill=WOOD_OAK[2], width=2)
    d.line([(40, 46), (24, 36)], fill=WOOD_OAK[1], width=2)
    # Crude crow's-nest palisade box
    d.rectangle([16, 20, 48, 30], fill=WOOD_DARK[2], outline=OUTLINE)
    for sx in range(17, 48, 4):
        d.polygon([(sx, 20), (sx + 1, 13), (sx + 3, 20)], fill=WOOD_OAK[2])
    # Tall ragged crimson war banner + skull pole
    d.line([(46, 5), (46, 20)], fill=WOOD_OAK[1], width=2)
    draw_banner(d, 50, 7, 7, 13, CRIMSON, BONE[3])
    d.ellipse([17, 9, 22, 14], fill=BONE[3])
    # Lower spiked barricade base
    for bx in range(14, 51, 5):
        d.polygon([(bx, 58), (bx + 2, 48), (bx + 4, 58)], fill=WOOD_OAK[1])
    return finalize(im)


def bld_orc_war_pit() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Circular sunken sand fighting arena
    d.ellipse([8, 24, 56, 58], fill=WOOD_DARK[1], outline=OUTLINE)
    d.ellipse([13, 28, 51, 54], fill=STONE_SAND[1])
    d.ellipse([17, 32, 47, 50], fill=STONE_SAND[0])
    # Red war paint battle ring center
    d.ellipse([26, 37, 38, 45], outline=CRIMSON[1], width=2)
    # Ring of sharpened wooden palisade stakes around rim!
    for k in range(14):
        ang = k * (2.0 * math.pi / 14.0)
        sx = int(32 + math.cos(ang) * 23)
        sy = int(41 + math.sin(ang) * 16)
        if sy > 48:
            continue  # leave gate gap front
        d.polygon([(sx - 2, sy + 2), (sx, sy - 6), (sx + 2, sy + 2)], fill=WOOD_OAK[2] if sx < 32 else WOOD_OAK[1])
    # Skull trophy posts at front entrance
    for gx in (24, 40):
        d.ellipse([gx - 2, 45, gx + 2, 50], fill=BONE[3])
    return finalize(im)


# ---------------------------------------------------------------------------
# 7. 8 BIOME-SPECIFIC BUILDINGS (64x64 RGBA8)
# ---------------------------------------------------------------------------
def bld_bio_tundra_lodge() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_timber_rect(arr, 14, 38, 50, 58, WOOD_DARK, seed=601, vertical=False)
    # Steep A-frame Nordic roof buried in thick crisp snow!
    paint_roof_trap(arr, 32, 12, 40, 6, 48, STONE_SNOW, trim_col=STONE_SNOW[3], seed=602)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Dripping icicles on eaves
    for ix in range(12, 53, 5):
        d.line([(ix, 40), (ix, 43 + (ix % 2))], fill=CYAN_MAGIC[3], width=1)
    draw_door(d, 32, 58, 8, 12, WOOD_OAK[1], STONE_SNOW[2], arched=True)
    draw_window(d, 19, 44, 5, 5, WOOD_DARK[0], FIRE_GLOW[3])
    draw_window(d, 40, 44, 5, 5, WOOD_DARK[0], FIRE_GLOW[3])
    draw_foundation(d, 12, 52, 58, STONE_SNOW[0])
    return finalize(im)


def bld_bio_tundra_hall() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_timber_rect(arr, 10, 34, 54, 58, WOOD_OAK, seed=611, vertical=True)
    paint_roof_trap(arr, 32, 18, 35, 38, 54, STONE_SNOW, trim_col=CYAN_MAGIC[2], seed=612, curve=-0.18)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Dragon-prow Nordic roof finials!
    d.line([(13, 19), (8, 11)], fill=WOOD_OAK[3], width=2)
    d.line([(51, 19), (56, 11)], fill=WOOD_OAK[2], width=2)
    draw_door(d, 32, 58, 10, 14, WOOD_DARK[0], CYAN_MAGIC[2], arched=True, glow=FIRE_GLOW[3])
    for wx in (15, 43):
        draw_window(d, wx, 42, 6, 6, WOOD_DARK[0], FIRE_GLOW[3])
    draw_foundation(d, 9, 55, 58, STONE_SNOW[0])
    return finalize(im)


def bld_bio_desert_adobe() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 12, 30, 52, 58, STONE_SAND, seed=621, brick_h=6, brick_w=10, shade_x=0.22)
    paint_stone_rect(arr, 16, 18, 38, 32, STONE_SAND, seed=622, brick_h=5, brick_w=9, shade_x=0.20)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Protruding cedar roof beam ends
    for bx in range(14, 51, 5):
        d.rectangle([bx, 31, bx + 1, 33], fill=WOOD_OAK[0])
    draw_battlements(d, 13, 51, 31, 4, 3, STONE_SAND)
    draw_door(d, 32, 58, 9, 13, WOOD_OAK[0], STONE_SAND[3], arched=True)
    # Terracotta amphora vase
    d.ellipse([44, 50, 49, 58], fill=ROOF_TERRA[2])
    draw_window(d, 22, 23, 4, 4, WOOD_OAK[0], OBSIDIAN[0], mullion=False)
    draw_foundation(d, 11, 53, 58, STONE_SAND[0])
    return finalize(im)


def bld_bio_desert_bazaar() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 10, 34, 54, 58, STONE_SAND, seed=631, shade_x=0.18)
    paint_dome(arr, 32, 34, 17, 19, TURQUOISE, rib_cols=3, top_only=True)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Golden crescent spire atop dome
    d.line([(32, 10), (32, 16)], fill=GOLD[2], width=2)
    d.arc([29, 7, 35, 13], start=40, end=270, fill=GOLD[3], width=1)
    # Shaded arcade arches + spice stalls & woven carpet
    for ax in (15, 28, 41):
        draw_door(d, ax + 4, 57, 8, 12, OBSIDIAN[0], STONE_SAND[3], arched=True)
    d.rectangle([24, 55, 40, 58], fill=CRIMSON[2])
    draw_foundation(d, 9, 55, 58, STONE_SAND[0])
    return finalize(im)


def bld_bio_volc_shrine() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Stepped black basalt altar pyramid
    paint_stone_rect(arr, 10, 44, 54, 58, OBSIDIAN, seed=641)
    paint_stone_rect(arr, 16, 30, 48, 46, OBSIDIAN, seed=642)
    paint_stone_rect(arr, 24, 14, 40, 32, OBSIDIAN, seed=643)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Glowing molten lava channels cascading down center steps!
    d.rectangle([30, 18, 34, 57], fill=FIRE_GLOW[1])
    d.line([(32, 19), (32, 57)], fill=FIRE_GLOW[3], width=2)
    # Twin lava braziers
    for bx in (15, 49):
        d.ellipse([bx - 3, 38, bx + 3, 44], fill=FIRE_GLOW[2])
        d.point((bx, 40), fill=FIRE_GLOW[3])
    d.polygon([(32, 6), (37, 13), (27, 13)], fill=FIRE_GLOW[2], outline=OUTLINE)
    draw_foundation(d, 9, 55, 58, OBSIDIAN[0])
    return finalize(im)


def bld_bio_volc_forge() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    paint_stone_rect(arr, 10, 30, 54, 58, OBSIDIAN, seed=651, shade_x=0.22)
    paint_roof_trap(arr, 32, 20, 31, 38, 48, IRON_STEEL, trim_col=FIRE_GLOW[2], seed=652)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    d.rectangle([42, 7, 50, 26], fill=OBSIDIAN[1], outline=OUTLINE)
    # Incandescent magma chute pouring into crucible!
    d.rectangle([16, 40, 38, 57], fill=FIRE_GLOW[1], outline=IRON_STEEL[2])
    d.rectangle([20, 44, 34, 56], fill=FIRE_GLOW[2])
    d.rectangle([24, 48, 30, 56], fill=FIRE_GLOW[3])
    draw_foundation(d, 9, 55, 58, OBSIDIAN[0])
    return finalize(im)


def bld_bio_sakura_pagoda() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # 3-tiered curved Japanese pagoda!
    paint_timber_rect(arr, 18, 44, 46, 58, PLASTER_CREAM, seed=661, half_timber=True, beam_col=CRIMSON[0])
    paint_roof_trap(arr, 32, 34, 45, 28, 52, ROOF_SAKURATILE, trim_col=CRIMSON[2], seed=662, curve=-0.30)
    paint_timber_rect(arr, 21, 27, 43, 36, PLASTER_CREAM, seed=663, half_timber=True, beam_col=CRIMSON[0])
    paint_roof_trap(arr, 32, 18, 28, 20, 42, ROOF_SAKURATILE, trim_col=CRIMSON[2], seed=664, curve=-0.30)
    paint_timber_rect(arr, 25, 13, 39, 20, PLASTER_CREAM, seed=665, half_timber=True, beam_col=CRIMSON[0])
    paint_roof_trap(arr, 32, 6, 14, 10, 32, ROOF_SAKURATILE, trim_col=GOLD[2], seed=666, curve=-0.28)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    d.line([(32, 2), (32, 7)], fill=GOLD[2], width=2)
    draw_door(d, 32, 58, 8, 10, WOOD_DARK[0], CRIMSON[2], arched=False, glow=FIRE_GLOW[3])
    # Drifting sakura blossom specks
    for px, py in ((10, 40), (52, 24), (14, 22), (55, 42)):
        d.rectangle([px, py, px + 1, py + 1], fill=LEAF_SAKURA[2])
    draw_foundation(d, 16, 48, 58, STONE_WARM[0])
    return finalize(im)


def bld_bio_sakura_teahouse() -> Image.Image:
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    arr = np.array(im)
    # Warm glowing shoji screen pavilion!
    paint_timber_rect(arr, 12, 34, 52, 56, PLASTER_CREAM, seed=671, half_timber=True, beam_col=WOOD_DARK[0])
    paint_roof_trap(arr, 32, 18, 36, 26, 54, ROOF_JADE, trim_col=GOLD[2], seed=672, curve=-0.26)
    im = Image.fromarray(arr, "RGBA")
    d = ImageDraw.Draw(im)
    # Glowing amber shoji paper panels + red lacquered veranda railing
    for sx in (16, 28, 40):
        draw_window(d, sx, 38, 8, 12, WOOD_DARK[0], FIRE_GLOW[3], mullion=True)
    d.rectangle([10, 52, 54, 54], fill=CRIMSON[2])
    d.rectangle([10, 54, 54, 58], fill=WOOD_OAK[1])
    # Overhanging pink sakura branch upper-right!
    draw_foliage_puff(im, 49, 26, 9, 7, LEAF_SAKURA, seed=673, accents=(LEAF_SAKURA[3],))
    return finalize(im)


# ---------------------------------------------------------------------------
# 8. 7 Seamless Tileable 32x32 Biome Swatches (toroidal periodic!)
# ---------------------------------------------------------------------------
def _toroidal_noise(sz: int, seed: int, freq: int = 4) -> np.ndarray:
    """Perfectly tileable 32x32 periodic trigonometric value noise (zero seams!)."""
    rng = np.random.default_rng(seed)
    grid = rng.random((freq, freq))
    yy, xx = np.mgrid[0:sz, 0:sz]
    fy = (yy / float(sz)) * freq
    fx = (xx / float(sz)) * freq
    y0 = np.floor(fy).astype(int) % freq
    x0 = np.floor(fx).astype(int) % freq
    y1 = (y0 + 1) % freq
    x1 = (x0 + 1) % freq
    ty = fy - np.floor(fy)
    tx = fx - np.floor(fx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    tx = tx * tx * (3.0 - 2.0 * tx)
    n00 = grid[y0, x0]
    n10 = grid[y0, x1]
    n01 = grid[y1, x0]
    n11 = grid[y1, x1]
    return (n00 + (n10 - n00) * tx) + ((n01 + (n11 - n01) * tx) - (n00 + (n10 - n00) * tx)) * ty


def make_biome_swatches() -> Dict[str, Image.Image]:
    sz = 32
    sw: Dict[str, Image.Image] = {}
    yy, xx = np.mgrid[0:sz, 0:sz]

    def build_swatch(ramp: Sequence[RGBA], seed: int, f1: int = 4, f2: int = 8, extra_fn=None) -> Image.Image:
        n = 0.58 * _toroidal_noise(sz, seed, f1) + 0.28 * _toroidal_noise(sz, seed + 7, f2) + 0.14 * _toroidal_noise(sz, seed + 19, 16)
        arr = np.zeros((sz, sz, 4), dtype=np.uint8)
        for y in range(sz):
            for x in range(sz):
                v = max(0.0, min(1.0, float(n[y, x])))
                # Smooth tonal interpolation between ramp stops (eliminates blobby contours at zoom-out!)
                pos = v * (len(ramp) - 1)
                i0 = min(len(ramp) - 2, int(pos))
                c = lerp_c(ramp[i0], ramp[i0 + 1], pos - i0)
                arr[y, x] = c
        if extra_fn:
            extra_fn(arr, n, xx, yy)
        return Image.fromarray(arr, "RGBA")

    # Tundra: frosted blue-grey lichen + snow drifts
    sw["v9_tundra"] = build_swatch(
        [hx("#5C6A68"), hx("#768680"), hx("#9BA9A4"), hx("#D6E2EC")], seed=701, f1=4, f2=8
    )
    # Savanna: warm golden-ochre grass streaks
    def ex_sav(arr, n, xx, yy):
        for i in range(18):
            bx = (i * 11 + 3) % sz
            by = (i * 7 + 5) % sz
            arr[by, bx] = hx("#C6B268")
            arr[(by - 1) % sz, (bx + 1) % sz] = hx("#DFCC7A")
    sw["v9_savanna"] = build_swatch(
        [hx("#6C7638"), hx("#8A9044"), hx("#A6A452"), hx("#C8BA68")], seed=702, f1=4, f2=8, extra_fn=ex_sav
    )
    # Badlands: undulating domain-warped red-ochre eroded strata (zero straight horizontal bars!)
    def ex_bad(arr, n, xx, yy):
        warp = _toroidal_noise(sz, 731, 2) * 1.6 + _toroidal_noise(sz, 733, 4) * 0.9
        grain = _toroidal_noise(sz, 737, 8)
        for y in range(sz):
            for x in range(sz):
                ang = (2.0 * math.pi * y / sz) * 2.0 + float(warp[y, x]) * 3.4 + math.sin(2.0 * math.pi * x / sz) * 0.9
                band = math.sin(ang)
                delta = int(round(band * 13.0 + (float(grain[y, x]) - 0.5) * 16.0))
                arr[y, x, 0] = max(0, min(255, int(arr[y, x, 0]) + delta))
                arr[y, x, 1] = max(0, min(255, int(arr[y, x, 1]) + int(delta * 0.68)))
                arr[y, x, 2] = max(0, min(255, int(arr[y, x, 2]) + int(delta * 0.45)))
    sw["v9_badlands"] = build_swatch(
        [hx("#82422F"), hx("#A4583B"), hx("#C0704C"), hx("#D88E64")], seed=703, f1=4, f2=8, extra_fn=ex_bad
    )
    # Blossom grove: lush spring turf + scattered pink & ivory sakura petals!
    def ex_bls(arr, n, xx, yy):
        rng = np.random.default_rng(704)
        for _ in range(34):
            px, py = int(rng.integers(0, sz)), int(rng.integers(0, sz))
            arr[py, px] = hx("#F6B4CA") if rng.random() < 0.7 else hx("#FFE4EC")
    sw["v9_blossom"] = build_swatch(
        [hx("#4A7A4A"), hx("#5E9258"), hx("#76AA68"), hx("#96C27E")], seed=704, f1=4, f2=8, extra_fn=ex_bls
    )
    # Oasis grass: vivid emerald-teal palm turf
    sw["v9_oasis_grass"] = build_swatch(
        [hx("#2C6E48"), hx("#3C8A58"), hx("#52AA68"), hx("#7AC87C")], seed=705, f1=4, f2=8
    )
    # Volcanic ash: charcoal basalt soot + cinder flecks
    def ex_ash(arr, n, xx, yy):
        rng = np.random.default_rng(706)
        for _ in range(14):
            px, py = int(rng.integers(0, sz)), int(rng.integers(0, sz))
            arr[py, px] = hx("#B85028") if rng.random() < 0.4 else hx("#646068")
    sw["v9_volcanic_ash"] = build_swatch(
        [hx("#242026"), hx("#343038"), hx("#48424C"), hx("#5E5862")], seed=706, f1=4, f2=8, extra_fn=ex_ash
    )
    # Lava: organic non-periodic-looking molten basalt crust with wandering magma pools (zero lattice/dots!)
    def make_lava_frame(phase: float) -> Image.Image:
        # Blend 4 rotated/shifted toroidal value-noise octaves -> irregular wandering magma rivers & pools
        n_a = _toroidal_noise(sz, 743, 2)
        n_b = np.roll(np.roll(_toroidal_noise(sz, 751, 3), 11, axis=0), 7, axis=1)
        n_c = np.roll(np.roll(_toroidal_noise(sz, 757, 5), 17, axis=0), 19, axis=1)
        n_d = _toroidal_noise(sz, 761, 8)
        # Warped magma field (organic crust + bright molten streams, zero bright polka-dot grid)
        base_m = 0.34 * n_a + 0.28 * n_b + 0.24 * n_c + 0.14 * n_d
        ridge = 1.0 - np.abs(n_b * 2.0 - 1.0)
        field = np.clip(base_m * 0.72 + ridge * 0.38, 0.0, 1.0)
        # Keep rich molten glow across ~40% of surface with warm ember veins & dark basalt crust
        arr = np.zeros((sz, sz, 4), dtype=np.uint8)
        stops = [
            (0.00, hx("#2B1F22")),
            (0.38, hx("#432928")),
            (0.52, hx("#962618")),
            (0.64, hx("#DC4C20")),
            (0.76, hx("#F89A2C")),
            (0.90, hx("#FFE67C")),
            (1.00, hx("#FFF6BE")),
        ]
        for y in range(sz):
            for x in range(sz):
                t = max(0.0, min(1.0, float(field[y, x])))
                c = stops[-1][1]
                for si in range(len(stops) - 1):
                    t0, c0 = stops[si]
                    t1, c1 = stops[si + 1]
                    if t <= t1:
                        c = lerp_c(c0, c1, (t - t0) / max(1e-6, t1 - t0))
                        break
                arr[y, x] = c
        return Image.fromarray(arr, "RGBA")

    sw["v9_lava"] = make_lava_frame(0.0)
    return sw


def make_lava_strip() -> Image.Image:
    """128x32 (4 x 32x32) animated seamless magma strip."""
    sz = 32
    strip = Image.new("RGBA", (sz * 4, sz), (0, 0, 0, 0))
    n1 = _toroidal_noise(sz, 707, 4)
    n2_base = _toroidal_noise(sz, 713, 6)
    for fi in range(4):
        sh = fi * 8
        n2 = np.roll(np.roll(n2_base, sh, axis=1), sh // 2, axis=0)
        vein = np.abs(n1 - n2)
        arr = np.zeros((sz, sz, 4), dtype=np.uint8)
        pulse = 0.015 * math.sin(fi * math.pi * 0.5)
        for y in range(sz):
            for x in range(sz):
                v = float(vein[y, x]) - pulse
                if v < 0.08:
                    arr[y, x] = hx("#FFF09C")
                elif v < 0.16:
                    arr[y, x] = hx("#FFA832")
                elif v < 0.25:
                    arr[y, x] = hx("#E04A22")
                elif v < 0.34:
                    arr[y, x] = hx("#962418")
                else:
                    arr[y, x] = hx("#2C2224") if ((x + y + fi) % 3 == 0) else hx("#3D2E30")
        strip.alpha_composite(Image.fromarray(arr, "RGBA"), (fi * sz, 0))
    return strip


# ---------------------------------------------------------------------------
# 9. 5 Feathered Narrow 8x8 Road Textures
# ---------------------------------------------------------------------------
def make_feathered_roads() -> Dict[str, Image.Image]:
    specs = [
        ("v9_road0", [hx("#2A2634"), hx("#423C52"), hx("#625A76")]),  # Ashveil obsidian flagstone
        ("v9_road1", [hx("#485838"), hx("#6E7A50"), hx("#96A06E")]),  # Sylvan mossy root/stepping-stone
        ("v9_road2", [hx("#48505C"), hx("#767C86"), hx("#B89056")]),  # Ironkin granite/bronze
        ("v9_road3", [hx("#463228"), hx("#6A4B36"), hx("#8A6548")]),  # Blight/Orc/Ruin dirt war-track
        ("v9_road4", [hx("#786652"), hx("#AA9476"), hx("#D4C09E")]),  # Humans warm cobble
    ]
    out: Dict[str, Image.Image] = {}
    for nm, ramp in specs:
        arr = np.zeros((8, 8, 4), dtype=np.uint8)
        for y in range(8):
            for x in range(8):
                dx = (x - 3.5) / 3.8
                dy = (y - 3.5) / 3.8
                dist = math.sqrt(dx * dx + dy * dy)
                if dist > 1.05:
                    continue
                alpha = 240 if dist < 0.62 else int(240 * max(0.0, (1.05 - dist) / 0.43))
                hv = (x * 7 + y * 13) % 5
                col = ramp[0] if hv == 0 else (ramp[2] if hv == 4 else ramp[1])
                arr[y, x] = (col[0], col[1], col[2], alpha)
        out[nm] = Image.fromarray(arr, "RGBA")
    return out


# ---------------------------------------------------------------------------
# 10. 10 Biome Flora & Landmark Props (assets/trees/v9_*.png)
# ---------------------------------------------------------------------------
def make_flora_props() -> Dict[str, Image.Image]:
    out: Dict[str, Image.Image] = {}

    # v9_frost_pine1 (36x48): tall layered snowy pine
    im = Image.new("RGBA", (36, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([16, 36, 20, 46], fill=WOOD_BARK[1])
    for ty, hw in ((28, 13), (20, 11), (12, 8), (4, 5)):
        d.polygon([(18 - hw, ty + 11), (18, ty), (18 + hw, ty + 11)], fill=LEAF_FROST[1])
        d.polygon([(18 - hw + 2, ty + 9), (18, ty), (18 + 2, ty + 9)], fill=LEAF_FROST[2])
        # Crisp snow cap draped over upper NW boughs
        d.polygon([(18 - hw + 3, ty + 6), (18, ty), (18 + hw // 2, ty + 5)], fill=LEAF_FROST[3])
    out["v9_frost_pine1"] = finalize(im)

    # v9_frost_pine2 (32x44): compact crooked frosted spruce
    im = Image.new("RGBA", (32, 44), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle([14, 34, 18, 42], fill=WOOD_BARK[0])
    for ty, hw in ((26, 11), (17, 9), (9, 6)):
        d.polygon([(16 - hw, ty + 10), (16, ty), (16 + hw, ty + 10)], fill=LEAF_FROST[0])
        d.polygon([(16 - hw + 2, ty + 6), (16, ty), (16 + hw // 2 + 1, ty + 5)], fill=LEAF_FROST[3])
    out["v9_frost_pine2"] = finalize(im)

    # v9_acacia (48x44): iconic flat-topped savanna umbrella acacia!
    im = Image.new("RGBA", (48, 44), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.line([(23, 41), (22, 26), (13, 17)], fill=WOOD_BARK[1], width=3)
    d.line([(23, 28), (34, 18)], fill=WOOD_BARK[0], width=3)
    d.line([(23, 24), (25, 16)], fill=WOOD_BARK[2], width=2)
    draw_foliage_puff(im, 24, 13, 20, 7, LEAF_SAVANNA, seed=801)
    out["v9_acacia"] = finalize(im)

    # v9_saguaro (32x40): ribbed desert saguaro cactus w/ bloom
    im = Image.new("RGBA", (32, 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([12, 8, 19, 38], radius=3, fill=LEAF_EMERALD[1])
    d.line([(14, 10), (14, 36)], fill=LEAF_EMERALD[2], width=2)
    d.line([(18, 12), (18, 36)], fill=LEAF_EMERALD[0], width=1)
    # Left arm
    d.rounded_rectangle([5, 16, 12, 25], radius=2, fill=LEAF_EMERALD[1])
    d.rectangle([5, 12, 9, 21], fill=LEAF_EMERALD[2])
    # Right arm
    d.rounded_rectangle([19, 20, 26, 28], radius=2, fill=LEAF_EMERALD[0])
    d.rectangle([22, 15, 26, 24], fill=LEAF_EMERALD[1])
    # Desert flower cap
    d.ellipse([13, 5, 18, 9], fill=ROOF_TERRA[3])
    d.point((15, 7), fill=GOLD[3])
    out["v9_saguaro"] = finalize(im)

    # v9_oasis_palm (44x48): leaning lush date palm
    im = Image.new("RGBA", (44, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # Leaning segmented palm trunk
    pts = [(20, 45), (21, 36), (23, 28), (24, 20), (23, 14)]
    for i in range(len(pts) - 1):
        d.line([pts[i], pts[i + 1]], fill=WOOD_OAK[1] if i % 2 == 0 else WOOD_OAK[2], width=5 - i // 2)
    # Arching lush palm fronds radiating from crown (23, 14)
    for ang_d in (-165, -135, -90, -45, -15, 15, 165):
        ang = math.radians(ang_d)
        px, py = 23 + math.cos(ang) * 16, 14 + math.sin(ang) * 11 + (3 if abs(ang_d) > 120 or ang_d > 0 else 0)
        mx, my = 23 + math.cos(ang) * 9, 14 + math.sin(ang) * 9 - 2
        d.line([(23, 14), (mx, my), (px, py)], fill=LEAF_PALM[2] if ang_d < 0 else LEAF_PALM[1], width=3)
        d.line([(23, 13), (mx, my - 1)], fill=LEAF_PALM[3], width=1)
    # Tiny golden dates cluster
    for dx in (21, 25):
        d.ellipse([dx - 1, 15, dx + 1, 18], fill=ROOF_TERRA[2])
    out["v9_oasis_palm"] = finalize(im)

    # v9_sakura_tree1 (46x48): broad lush cherry blossom tree
    im = Image.new("RGBA", (46, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(19, 45), (21, 28), (25, 28), (27, 45)], fill=WOOD_BARK[1])
    d.line([(22, 30), (14, 22)], fill=WOOD_BARK[0], width=3)
    d.line([(24, 30), (32, 22)], fill=WOOD_BARK[0], width=3)
    draw_foliage_puff(im, 23, 18, 19, 13, LEAF_SAKURA, seed=811, accents=(LEAF_SAKURA[3], hx("#FFFFFF")))
    out["v9_sakura_tree1"] = finalize(im)

    # v9_sakura_tree2 (40x44): graceful weeping sakura w/ falling petal wisps
    im = Image.new("RGBA", (40, 44), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(17, 41), (19, 25), (22, 25), (24, 41)], fill=WOOD_BARK[1])
    draw_foliage_puff(im, 20, 16, 15, 11, LEAF_SAKURA, seed=812, accents=(LEAF_SAKURA[3],))
    d = ImageDraw.Draw(im)
    # Hanging weeping blossom strands + drifting petals
    for sx in (9, 14, 26, 31):
        d.line([(sx, 20), (sx + (1 if sx < 20 else -1), 30)], fill=LEAF_SAKURA[2], width=2)
    for px, py in ((6, 33), (12, 37), (30, 35), (34, 29)):
        d.point((px, py), fill=LEAF_SAKURA[3])
    out["v9_sakura_tree2"] = finalize(im)

    # v9_obsidian_spire (32x48): sharp faceted glassy volcanic crystal spike
    im = Image.new("RGBA", (32, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(10, 45), (16, 5), (22, 45)], fill=OBSIDIAN[1])
    d.polygon([(10, 45), (16, 5), (16, 45)], fill=OBSIDIAN[3])
    d.polygon([(5, 45), (9, 23), (13, 45)], fill=OBSIDIAN[2])
    d.polygon([(20, 45), (24, 27), (27, 45)], fill=OBSIDIAN[0])
    # Glowing magma fracture at base
    d.line([(12, 41), (16, 37), (20, 42)], fill=FIRE_GLOW[2], width=2)
    d.point((16, 37), fill=FIRE_GLOW[3])
    out["v9_obsidian_spire"] = finalize(im)

    # v9_canyon_spire (36x48): stratified red-ochre desert mesa hoodoo
    im = Image.new("RGBA", (36, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    layers = [
        (10, 26, 40, 45, CANYON[0]),
        (12, 24, 34, 40, CANYON[1]),
        (14, 22, 28, 34, CANYON[2]),
        (13, 23, 22, 28, CANYON[1]),
        (10, 26, 15, 22, CANYON[2]),
        (8, 28, 9, 15, CANYON[3]),
    ]
    for x0, x1, y0, y1, col in layers:
        d.rectangle([x0, y0, x1, y1], fill=col)
        d.line([(x0, y0), (x1 - 2, y0)], fill=shade(col, 1.15), width=1)
        d.line([(x1 - 2, y0), (x1, y1)], fill=shade(col, 0.72), width=2)
    out["v9_canyon_spire"] = finalize(im)

    # v9_volcano_vent (36x32): jagged dark basalt fumarole mound glowing lava rim
    im = Image.new("RGBA", (36, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(4, 29), (12, 13), (24, 13), (32, 29)], fill=OBSIDIAN[1])
    d.polygon([(4, 29), (12, 13), (18, 29)], fill=OBSIDIAN[2])
    d.ellipse([11, 10, 25, 17], fill=FIRE_GLOW[1])
    d.ellipse([14, 12, 22, 15], fill=FIRE_GLOW[3])
    # Tiny floating ash puffs rising
    d.ellipse([15, 4, 21, 9], fill=(86, 78, 84, 200))
    d.ellipse([19, 1, 24, 5], fill=(116, 108, 114, 165))
    out["v9_volcano_vent"] = finalize(im)

    return out


# ---------------------------------------------------------------------------
# Contact Sheets (Audit Proofs)
# ---------------------------------------------------------------------------
def render_audit_buildings(blds: Dict[str, Image.Image]) -> Path:
    W, H = 1480, 960
    canvas = Image.new("RGBA", (W, H), (28, 30, 34, 255))
    d = ImageDraw.Draw(canvas)
    try:
        f_cin = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Cinzel-Variable.ttf"), 18)
        f_int = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Inter-Variable.ttf"), 11)
    except Exception:
        f_cin = ImageFont.load_default()
        f_int = ImageFont.load_default()

    d.rectangle([0, 0, W, 42], fill=(18, 16, 20, 255))
    d.text((18, 11), "LIVING REALMS v9.0.0 — 44 RACE & BIOME BUILDINGS AUDIT (36 RACE + 8 BIOME)", font=f_cin, fill=GOLD[2])

    rows: List[Tuple[str, Tuple[int, int, int, int], List[str]]] = [
        ("HUMANS", (54, 68, 52, 255), ["v9_hum_keep", "v9_hum_cathedral", "v9_hum_windmill", "v9_hum_manor", "v9_hum_watchtower", "v9_hum_market"]),
        ("SYLVAN", (40, 62, 46, 255), ["v9_syl_great_tree", "v9_syl_leaf_hut", "v9_syl_canopy_tower", "v9_syl_conservatory", "v9_syl_root_shrine", "v9_syl_grove_hall"]),
        ("ASHVEIL", (44, 36, 52, 255), ["v9_ash_blood_spire", "v9_ash_mausoleum", "v9_ash_belfry", "v9_ash_observatory", "v9_ash_velvet_manor", "v9_ash_lantern_gate"]),
        ("IRONKIN", (44, 52, 62, 255), ["v9_irn_citadel", "v9_irn_foundry", "v9_irn_stone_hall", "v9_irn_clocktower", "v9_irn_bastion", "v9_irn_smelter"]),
        ("BLIGHT", (48, 42, 54, 255), ["v9_blt_spore_hive", "v9_blt_bulb_dome", "v9_blt_chitin_spire", "v9_blt_pustule_nest", "v9_blt_acid_pit", "v9_blt_mycel_gate"]),
        ("ORCS", (62, 48, 40, 255), ["v9_orc_warhall", "v9_orc_skull_tent", "v9_orc_longhouse", "v9_orc_bone_forge", "v9_orc_palisade_tower", "v9_orc_war_pit"]),
        ("BIOMES", (52, 56, 58, 255), ["v9_bio_tundra_lodge", "v9_bio_tundra_hall", "v9_bio_desert_adobe", "v9_bio_desert_bazaar", "v9_bio_volc_shrine", "v9_bio_volc_forge", "v9_bio_sakura_pagoda", "v9_bio_sakura_teahouse"]),
    ]

    for ri, (label, bgc, keys) in enumerate(rows):
        y = 54 + ri * 128
        d.rectangle([14, y, W - 14, y + 118], fill=bgc, outline=(96, 84, 62, 255))
        d.text((22, y + 48), label, font=f_int, fill=GOLD[3])
        step = 158 if len(keys) == 8 else 198
        for ci, k in enumerate(keys):
            im = blds[k]
            bx = 104 + ci * step
            # Subtle grass/ground footing pad
            d.rectangle([bx - 4, y + 84, bx + 84, y + 96], fill=shade(bgc, 0.80))
            disp = im  # 1:1 native crisp pixels!
            canvas.alpha_composite(disp, (bx + 40 - disp.width // 2, y + 92 - disp.height))
            d.text((bx - 2, y + 98), k.replace("v9_", ""), font=f_int, fill=(238, 234, 224, 255))

    out = AUDIT_OUT / "audit_v9_buildings.png"
    canvas.save(out)
    print(f"[Proof] Saved {out}")
    return out


def render_audit_biomes_props(
    swatches: Dict[str, Image.Image],
    roads: Dict[str, Image.Image],
    props: Dict[str, Image.Image],
    lava_strip: Image.Image,
) -> Path:
    W, H = 1360, 740
    canvas = Image.new("RGBA", (W, H), (28, 32, 38, 255))
    d = ImageDraw.Draw(canvas)
    try:
        f_cin = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Cinzel-Variable.ttf"), 18)
        f_int = ImageFont.truetype(str(ASSETS_OUT / "fonts" / "Inter-Variable.ttf"), 12)
    except Exception:
        f_cin = ImageFont.load_default()
        f_int = ImageFont.load_default()

    d.rectangle([0, 0, W, 42], fill=(18, 16, 20, 255))
    d.text((18, 11), "LIVING REALMS v9.0.0 — 7 BIOME SWATCHES, 5 ROADS, 10 FLORA PROPS & LAVA STRIP", font=f_cin, fill=GOLD[2])

    # 1. 7 seamless biome swatches (tiled 3x3 = 96x96 to PROVE zero seams!)
    d.text((18, 56), "7 Seamless Tileable Biome Swatches (32x32, shown tiled 3x3 = 96x96)", font=f_int, fill=GOLD[3])
    for i, (k, im) in enumerate(swatches.items()):
        bx = 18 + i * 188
        for ty in range(3):
            for tx in range(3):
                canvas.alpha_composite(im, (bx + tx * 32, 82 + ty * 32))
        d.rectangle([bx - 1, 81, bx + 96, 178], outline=(104, 92, 68, 255))
        d.text((bx, 184), k, font=f_int, fill=(232, 236, 232, 255))

    # 2. Animated 4-frame lava strip (2x scaled + seamless check)
    d.text((18, 224), "assets/fx/v9_lava_strip.png (128x32 = 4x32x32, shown 2x)", font=f_int, fill=GOLD[3])
    d.rectangle([18, 248, 300, 326], fill=(24, 18, 20, 255), outline=(120, 76, 48, 255))
    for fi in range(4):
        fr = lava_strip.crop((fi * 32, 0, (fi + 1) * 32, 32)).resize((64, 64), Image.NEAREST)
        canvas.alpha_composite(fr, (24 + fi * 68, 254))

    # 3. 5 Feathered narrow 8x8 roads (over lush grass & savanna!)
    d.text((370, 224), "5 Feathered Narrow Roads (8x8 alpha-feathered, shown 6x over biome grass)", font=f_int, fill=GOLD[3])
    grass_bg = swatches["v9_oasis_grass"].resize((64, 64), Image.NEAREST)
    for i, (k, im) in enumerate(roads.items()):
        bx = 370 + i * 194
        canvas.alpha_composite(grass_bg, (bx, 254))
        canvas.alpha_composite(im.resize((48, 48), Image.NEAREST), (bx + 8, 262))
        d.rectangle([bx - 1, 253, bx + 64, 318], outline=(104, 92, 68, 255))
        # Also show simulated cross-path connected arms!
        d.rectangle([bx + 76, 254, bx + 140, 318], fill=(78, 122, 66, 255))
        canvas.alpha_composite(im.resize((24, 24), Image.NEAREST), (bx + 96, 274))
        canvas.alpha_composite(im.resize((24, 24), Image.NEAREST), (bx + 72, 274))
        canvas.alpha_composite(im.resize((24, 24), Image.NEAREST), (bx + 120, 274))
        d.text((bx, 324), k, font=f_int, fill=(232, 236, 232, 255))

    # 4. 10 Biome Flora & Landmark Props (shown 2x and native 1x!)
    d.text((18, 368), "10 Biome Flora & Landmark Props (assets/trees/v9_*.png, shown 2x above native 1x)", font=f_int, fill=GOLD[3])
    d.rectangle([18, 394, W - 18, 718], fill=(56, 72, 58, 255), outline=(104, 92, 68, 255))
    for i, (k, im) in enumerate(props.items()):
        bx = 34 + (i % 10) * 130
        disp2 = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        canvas.alpha_composite(disp2, (bx + 46 - disp2.width // 2, 560 - disp2.height))
        canvas.alpha_composite(im, (bx + 46 - im.width // 2, 650 - im.height))
        d.text((bx + 2, 668), k.replace("v9_", ""), font=f_int, fill=(238, 240, 230, 255))
        d.text((bx + 14, 686), f"{im.width}x{im.height}", font=f_int, fill=(196, 212, 198, 255))

    out = AUDIT_OUT / "audit_v9_biomes_props.png"
    canvas.save(out)
    print(f"[Proof] Saved {out}")
    return out


def main() -> None:
    for d in (BLD_OUT, TREE_OUT, BIOME_OUT, ROAD_OUT, FX_OUT, AUDIT_OUT):
        ensure_dir(d)

    created: List[Path] = []
    blds: Dict[str, Image.Image] = {}
    bld_specs: List[Tuple[str, Callable[[], Image.Image]]] = [
        # Humans (6)
        ("v9_hum_keep", bld_hum_keep),
        ("v9_hum_cathedral", bld_hum_cathedral),
        ("v9_hum_windmill", bld_hum_windmill),
        ("v9_hum_manor", bld_hum_manor),
        ("v9_hum_watchtower", bld_hum_watchtower),
        ("v9_hum_market", bld_hum_market),
        # Sylvan (6)
        ("v9_syl_great_tree", bld_syl_great_tree),
        ("v9_syl_leaf_hut", bld_syl_leaf_hut),
        ("v9_syl_canopy_tower", bld_syl_canopy_tower),
        ("v9_syl_conservatory", bld_syl_conservatory),
        ("v9_syl_root_shrine", bld_syl_root_shrine),
        ("v9_syl_grove_hall", bld_syl_grove_hall),
        # Ashveil (6)
        ("v9_ash_blood_spire", bld_ash_blood_spire),
        ("v9_ash_mausoleum", bld_ash_mausoleum),
        ("v9_ash_belfry", bld_ash_belfry),
        ("v9_ash_observatory", bld_ash_observatory),
        ("v9_ash_velvet_manor", bld_ash_velvet_manor),
        ("v9_ash_lantern_gate", bld_ash_lantern_gate),
        # Ironkin (6)
        ("v9_irn_citadel", bld_irn_citadel),
        ("v9_irn_foundry", bld_irn_foundry),
        ("v9_irn_stone_hall", bld_irn_stone_hall),
        ("v9_irn_clocktower", bld_irn_clocktower),
        ("v9_irn_bastion", bld_irn_bastion),
        ("v9_irn_smelter", bld_irn_smelter),
        # Blight (6)
        ("v9_blt_spore_hive", bld_blt_spore_hive),
        ("v9_blt_bulb_dome", bld_blt_bulb_dome),
        ("v9_blt_chitin_spire", bld_blt_chitin_spire),
        ("v9_blt_pustule_nest", bld_blt_pustule_nest),
        ("v9_blt_acid_pit", bld_blt_acid_pit),
        ("v9_blt_mycel_gate", bld_blt_mycel_gate),
        # Orcs (6)
        ("v9_orc_warhall", bld_orc_warhall),
        ("v9_orc_skull_tent", bld_orc_skull_tent),
        ("v9_orc_longhouse", bld_orc_longhouse),
        ("v9_orc_bone_forge", bld_orc_bone_forge),
        ("v9_orc_palisade_tower", bld_orc_palisade_tower),
        ("v9_orc_war_pit", bld_orc_war_pit),
        # Biomes (8)
        ("v9_bio_tundra_lodge", bld_bio_tundra_lodge),
        ("v9_bio_tundra_hall", bld_bio_tundra_hall),
        ("v9_bio_desert_adobe", bld_bio_desert_adobe),
        ("v9_bio_desert_bazaar", bld_bio_desert_bazaar),
        ("v9_bio_volc_shrine", bld_bio_volc_shrine),
        ("v9_bio_volc_forge", bld_bio_volc_forge),
        ("v9_bio_sakura_pagoda", bld_bio_sakura_pagoda),
        ("v9_bio_sakura_teahouse", bld_bio_sakura_teahouse),
    ]

    hashes = set()
    print(f"[Buildings ({len(bld_specs)})]")
    for nm, fn in bld_specs:
        im = fn().convert("RGBA")
        dst = BLD_OUT / f"{nm}.png"
        im.save(dst)
        h = hashlib.sha256(dst.read_bytes()).hexdigest()
        assert h not in hashes, f"Duplicate sprite hash detected for {nm}!"
        hashes.add(h)
        created.append(dst)
        blds[nm] = im

    print("[Biome Swatches (7 x 32x32)]")
    swatches = make_biome_swatches()
    for nm, im in swatches.items():
        dst = BIOME_OUT / f"{nm}.png"
        im.save(dst)
        created.append(dst)
        print(f"  tiles/biomes/{dst.name}: {im.size[0]}x{im.size[1]}")

    print("[Feathered Roads (5 x 8x8)]")
    roads = make_feathered_roads()
    for nm, im in roads.items():
        dst = ROAD_OUT / f"{nm}.png"
        im.save(dst)
        created.append(dst)
        print(f"  tiles/roads/{dst.name}: {im.size[0]}x{im.size[1]}")

    print("[Flora & Landmark Props (10)]")
    props = make_flora_props()
    for nm, im in props.items():
        dst = TREE_OUT / f"{nm}.png"
        im.save(dst)
        created.append(dst)
        print(f"  trees/{dst.name}: {im.size[0]}x{im.size[1]}")

    lava_strip = make_lava_strip()
    l_dst = FX_OUT / "v9_lava_strip.png"
    lava_strip.save(l_dst)
    created.append(l_dst)
    print(f"[Lava Strip] fx/{l_dst.name}: {lava_strip.size[0]}x{lava_strip.size[1]} (4x32x32)")

    render_audit_buildings(blds)
    render_audit_biomes_props(swatches, roads, props, lava_strip)

    tot_b = sum(p.stat().st_size for p in created)
    print(f"\nTOTAL v9.0.0 STAGED: {len(created)} PNGs (0 duplicates!), {tot_b / 1024.0:.1f} KB ({tot_b / (1024*1024):.3f} MB)")


if __name__ == "__main__":
    main()
