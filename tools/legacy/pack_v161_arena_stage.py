#!/usr/bin/env python3
"""
Living Realms v16.1.0 - Pixel-Art Coliseum Stage Layer Packer.

Converts the generated golden-hour pixel-art sandstone Coliseum arena image into 4 crisp,
palette-harmonized, camera-pan-padded (760px wide) lossless PNG layers aligned cleanly with
v160_arena_backdrop.png, CrowdCanvas (Z_CROWD=20), piers/gates (Z_PARAPET=30), and the
walkable sand ellipse (OVAL_CX=320, OVAL_CY=266, OVAL_RX=248, OVAL_RY=54):

  assets/arena_kitbash/v161_arena_bowl.png     (760x160, Z_WALL=10)
  assets/arena_kitbash/v161_arena_parapet.png  (760x170, Z_PARAPET=30)
  assets/arena_kitbash/v161_arena_floor.png    (760x220, Z_SAND=40)
  assets/arena_kitbash/v161_arena_banners.png  (192x96,  4-frame cloth base + tintable dye mask)

Also outputs a visual proof PNG into the scratch folder so seam alignment can be verified.
"""
from __future__ import annotations

import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance

REPO = Path(__file__).resolve().parents[1]
OUT_DIR = REPO / "assets" / "arena_kitbash"
SRC_GEN = Path(r"C:\Users\Neian\.gemini\antigravity\brain\31995d07-cced-4210-9a9a-c4dccaef61ac\sandstone_coliseum_arena_bg_1798716822917.jpg")
SRC_BG = OUT_DIR / "v160_arena_backdrop.png"
PROOF_PATH = Path(r"C:\Users\Neian\.gemini\antigravity\brain\31995d07-cced-4210-9a9a-c4dccaef61ac\scratch\v161_stage_composite_proof.png")

STAGE_W = 640
CANVAS_W = 760
PAD_X = (CANVAS_W - STAGE_W) // 2  # 60px each side for camera shake/pan

# Exact vertical placement mapping generated (640x360) -> live stage coords:
# y_stage = Y_OFF + y_gen * Y_SCALE
Y_OFF = 94.0
Y_SCALE = 0.72
SRC_H_SCALED = int(round(360 * Y_SCALE))  # 259


def pad_horizontal_mirror(im: Image.Image, pad_x: int = PAD_X) -> Image.Image:
    """Extend left/right edges seamlessly via darkened horizontal mirror for camera pan/shake."""
    w, h = im.size
    out = Image.new("RGBA", (w + pad_x * 2, h), (0, 0, 0, 0))
    out.paste(im, (pad_x, 0))
    left_strip = im.crop((0, 0, pad_x, h)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    right_strip = im.crop((w - pad_x, 0, w, h)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    # Subtle darkening on pan-edge wings so they stay calmly inside the vignette
    left_strip = ImageEnhance.Brightness(left_strip).enhance(0.90)
    right_strip = ImageEnhance.Brightness(right_strip).enhance(0.90)
    out.paste(left_strip, (0, 0))
    out.paste(right_strip, (pad_x + w, 0))
    return out


def parapet_lip_y_stage(sx: float) -> float:
    """Upper curved edge of the stone parapet wall separating Z_CROWD from Z_PARAPET."""
    nx = (sx - 320.0) / 320.0
    # Matches the generated curved parapet lip: ~157 at center, sweeping gently down to ~186 at edges
    base_y = 158.0 + 30.0 * (nx * nx)
    # Slight upward lift over the 4 masonry pier caps so pier tops stay cleanly in Z_PARAPET
    for px, lift in ((104.0, 14.0), (240.0, 11.0), (400.0, 11.0), (536.0, 14.0)):
        if abs(sx - px) < 19.0:
            base_y -= lift
    return base_y


def sand_outer_ellipse(sx: float) -> tuple[float, float]:
    """Top and bottom Y of the upper stone curb outer rim in stage coordinates."""
    cx, cy, rx, ry = 320.0, 269.0, 262.0, 62.0
    dx = (sx - cx) / rx
    if abs(dx) >= 1.0:
        return cy, cy
    dy = ry * math.sqrt(1.0 - dx * dx)
    return cy - dy, cy + dy


def warm_harmonize_to_backdrop(im: Image.Image) -> Image.Image:
    """Subtly warm & compress contrast/saturation of the sandstone bowl/floor to match v160_arena_backdrop."""
    rgb = im.convert("RGB")
    rgb = ImageEnhance.Color(rgb).enhance(0.88)
    rgb = ImageEnhance.Contrast(rgb).enhance(0.96)
    px = rgb.load()
    w, h = rgb.size
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            # Nudge tiny warm golden-hour tint to match v160_arena_backdrop (146,107,73) vs (135,99,67)
            px[x, y] = (
                min(255, int(round(r * 1.05))),
                min(255, int(round(g * 1.04))),
                min(255, int(round(b * 1.02))),
            )
    return rgb.convert("RGBA")


def build_banners_sheet() -> Image.Image:
    """
    Build 192x96 RGBA hanging banner sheet:
      - 4 frames of swaying pleated swallowtail cloth, each 32x48px.
      - Top row (y=0..47): shaded gold-embroidered cloth base + dark #1A1410 outline + neutral folds.
      - Bottom row (y=48..95): pure white tintable dye mask preserving cloth-fold luminance so empire
        colors modulate realistically like dyed woven fabric (zero flat neon polygons!).
      - Extra slot x=128..191: wrought-iron & sandstone brazier bowl icon (base + fire glow rim).
    """
    fw, fh = 32, 48
    sheet = Image.new("RGBA", (192, 96), (0, 0, 0, 0))
    outline = (0x1A, 0x14, 0x10, 255)
    gold_hi = (0xF2, 0xD2, 0x8B, 255)
    gold_mid = (0xC8, 0x9B, 0x4B, 255)
    gold_sh = (0x7A, 0x58, 0x26, 255)

    for fi in range(4):
        ox = fi * fw
        phase = fi * (math.pi * 0.5)
        b_im = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
        m_im = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
        bp = b_im.load()
        mp = m_im.load()

        for y in range(2, fh - 4):
            t = (y - 2) / float(fh - 7)
            sway = math.sin(phase + t * 2.4) * (1.8 * t * t)
            half_w = 11.5 - t * 0.6
            cx = 16.0 + sway
            notch_depth = 10.0
            for x in range(fw):
                dx = x - cx
                adx = abs(dx)
                if adx > half_w + 1.0:
                    continue
                # Swallowtail bottom cutout
                bot_limit = (fh - 5) - max(0.0, (1.0 - adx / max(1.0, half_w)) * notch_depth)
                if y > bot_limit:
                    continue
                is_edge_x = adx >= half_w - 0.1
                is_edge_y = (y <= 3) or (y >= bot_limit - 1.1)
                is_trim = (not is_edge_x and not is_edge_y) and ((adx >= half_w - 2.0) or (y == 4) or (y >= bot_limit - 2.8))

                # Soft vertical cloth pleats/folds
                pleat = 0.80 + 0.20 * math.sin(dx * 0.92 + phase * 0.7)
                v_shade = (1.05 - t * 0.26) * pleat
                v_shade = max(0.45, min(1.08, v_shade))

                if is_edge_x or is_edge_y:
                    bp[x, y] = outline
                elif y <= 5:
                    # Top crossbar sleeve shadow
                    bp[x, y] = (0x54, 0x3D, 0x22, 255)
                elif is_trim:
                    if pleat > 0.90:
                        bp[x, y] = gold_hi
                    elif pleat > 0.74:
                        bp[x, y] = gold_mid
                    else:
                        bp[x, y] = gold_sh
                else:
                    # Neutral warm-grey shaded fabric base (allows clean dye mask overlay)
                    shade_u = int(round(max(22, min(128, 72 * v_shade))))
                    bp[x, y] = (shade_u, int(shade_u * 0.95), int(shade_u * 0.88), 255)
                    # Dye mask carries smooth luminance so tinted empire colors keep woven folds
                    lum_m = int(round(max(115, min(255, 222 * v_shade))))
                    mp[x, y] = (lum_m, lum_m, lum_m, 238)

        # Horizontal hammered-brass crossbar at top of banner
        for x in range(2, fw - 2):
            bp[x, 1] = outline
            bp[x, 2] = gold_hi if x % 2 == 0 else gold_mid
            bp[x, 3] = gold_sh
            bp[x, 4] = outline
        for fx in (2, fw - 3):
            bp[fx, 2] = gold_hi
            bp[fx, 3] = gold_mid

        # Subtle small gold fringe tassels at swallowtail tips
        for tip_side in (-1.0, 1.0):
            sway_end = math.sin(phase + 2.4) * 1.8
            tx = int(round(16.0 + sway_end + tip_side * 10.5))
            if 0 <= tx < fw:
                for ty in range(fh - 5, fh - 1):
                    if bp[tx, ty][3] == 0:
                        bp[tx, ty] = gold_mid if ty % 2 == 0 else gold_sh

        sheet.alpha_composite(b_im, (ox, 0))
        sheet.alpha_composite(m_im, (ox, fh))

    # Draw a crisp wrought-iron brazier bowl & sandstone pedestal at x=128..159, y=0..47
    bd = ImageDraw.Draw(sheet)
    bx = 144
    # Pedestal shaft
    bd.rectangle([bx - 6, 28, bx + 6, 44], fill=(0x1A, 0x14, 0x10, 255))
    bd.rectangle([bx - 5, 29, bx + 5, 43], fill=(0x6B, 0x50, 0x38, 255))
    bd.rectangle([bx - 5, 29, bx - 1, 43], fill=(0x8A, 0x6A, 0x48, 255))
    bd.rectangle([bx - 8, 42, bx + 8, 46], fill=(0x1A, 0x14, 0x10, 255))
    bd.rectangle([bx - 7, 43, bx + 7, 45], fill=(0x56, 0x40, 0x2C, 255))
    # Iron cauldron bowl
    bd.polygon([(bx - 12, 18), (bx + 12, 18), (bx + 8, 28), (bx - 8, 28)], fill=(0x1A, 0x14, 0x10, 255))
    bd.polygon([(bx - 10, 19), (bx + 10, 19), (bx + 7, 26), (bx - 7, 26)], fill=(0x34, 0x2A, 0x24, 255))
    bd.line([(bx - 10, 20), (bx + 10, 20)], fill=(0x6A, 0x56, 0x44, 255))
    bd.line([(bx - 7, 22), (bx + 7, 22)], fill=(0xC8, 0x9B, 0x4B, 255))
    # Glowing ember bed inside bowl
    bd.rectangle([bx - 8, 17, bx + 8, 19], fill=(0xD6, 0x5A, 0x1C, 255))
    bd.rectangle([bx - 5, 17, bx + 5, 18], fill=(0xFF, 0xB8, 0x44, 255))

    return sheet


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    raw = Image.open(SRC_GEN).convert("RGB")
    # First downsample crisply to 640 x SRC_H_SCALED using LANCZOS, then slightly quantize noise
    scaled = raw.resize((STAGE_W, SRC_H_SCALED), Image.Resampling.LANCZOS)
    scaled = warm_harmonize_to_backdrop(scaled)

    # Full-height 640x400 canvas at stage coordinates y=0..399 (for pan/shake margins)
    full = Image.new("RGBA", (STAGE_W, 380), (0, 0, 0, 0))
    full.paste(scaled, (0, int(round(Y_OFF))))
    # Extend bottom stone apron seamlessly down to y=380 by darkening the bottom edge row
    bot_row_src = scaled.crop((0, SRC_H_SCALED - 14, STAGE_W, SRC_H_SCALED))
    bot_ext = bot_row_src.resize((STAGE_W, 30), Image.Resampling.NEAREST)
    bot_ext = ImageEnhance.Brightness(bot_ext).enhance(0.62)
    full.paste(bot_ext, (0, int(round(Y_OFF)) + SRC_H_SCALED - 2))

    # 1) v161_arena_bowl.png (stage y=88..218 -> 760x130)
    bowl_top, bowl_h = 88, 130
    bowl_crop = full.crop((0, bowl_top, STAGE_W, bowl_top + bowl_h)).copy()
    bp = bowl_crop.load()
    for ly in range(bowl_h):
        sy = bowl_top + ly
        # Atmospheric depth fade on upper tiers + seamless top join below colonnade
        depth_t = max(0.0, min(1.0, (sy - 94.0) / 70.0))
        shade = 0.78 + 0.22 * depth_t
        for sx in range(STAGE_W):
            lip = parapet_lip_y_stage(float(sx))
            r, g, b, a = bp[sx, ly]
            if a == 0:
                continue
            if sy < 98:
                bp[sx, ly] = (0, 0, 0, 0)
            elif sy > lip + 18.0:
                bp[sx, ly] = (0, 0, 0, 0)
            else:
                alpha_top = 255
                if sy < 107:
                    alpha_top = int(round(255.0 * (sy - 98.0) / 9.0))
                # Soft cool-warm dusk atmospheric compression on upper spectator rows
                nr = int(round(r * shade))
                ng = int(round(g * (shade * 0.99)))
                nb = int(round(b * (shade * 0.98)))
                bp[sx, ly] = (nr, ng, nb, min(a, alpha_top))
    bowl_out = pad_horizontal_mirror(bowl_crop)
    bowl_path = OUT_DIR / "v161_arena_bowl.png"
    bowl_out.save(bowl_path, optimize=True)

    # 2) v161_arena_parapet.png (stage y=132..282 -> 760x150)
    par_top, par_h = 132, 150
    par_crop = full.crop((0, par_top, STAGE_W, par_top + par_h)).copy()
    pp = par_crop.load()
    for ly in range(par_h):
        sy = par_top + ly
        for sx in range(STAGE_W):
            lip = parapet_lip_y_stage(float(sx))
            s_top, _s_bot = sand_outer_ellipse(float(sx))
            r, g, b, a = pp[sx, ly]
            if a == 0 or sy < lip - 2.0 or sy > s_top + 6.0:
                pp[sx, ly] = (0, 0, 0, 0)
            elif sy < lip:
                fa = int(round(255.0 * max(0.0, (sy - (lip - 2.0)) / 2.0)))
                pp[sx, ly] = (r, g, b, fa)
    par_out = pad_horizontal_mirror(par_crop)
    par_path = OUT_DIR / "v161_arena_parapet.png"
    par_out.save(par_path, optimize=True)

    # 3) v161_arena_floor.png (stage y=196..376 -> 760x180)
    fl_top, fl_h = 196, 180
    fl_crop = full.crop((0, fl_top, STAGE_W, fl_top + fl_h)).copy()
    fp = fl_crop.load()
    for ly in range(fl_h):
        sy = fl_top + ly
        for sx in range(STAGE_W):
            s_top, _s_bot = sand_outer_ellipse(float(sx))
            r, g, b, a = fp[sx, ly]
            if a == 0 or sy < s_top - 3.0:
                fp[sx, ly] = (0, 0, 0, 0)
                continue
            # Calm down sand brightness/contrast gently in center & darken lower stone apron for HUD clarity
            dx = (sx - 320.0) / 252.0
            dy = (sy - 268.0) / 60.0
            dist = math.sqrt(dx * dx + dy * dy)
            warm_pool = max(0.0, 1.0 - dist * 0.85) * 0.06
            edge_ao = 1.0 - max(0.0, (dist - 0.72) * 0.24)
            bot_fade = 1.0
            if sy > 332:
                bot_fade = max(0.42, 1.0 - (sy - 332.0) / 68.0)
            m = edge_ao * bot_fade
            nr = max(0, min(255, int(round(r * (m + warm_pool * 1.15)))))
            ng = max(0, min(255, int(round(g * (m + warm_pool * 0.92)))))
            nb = max(0, min(255, int(round(b * (m + warm_pool * 0.55)))))
            fa = a
            if sy < s_top:
                fa = int(round(255.0 * max(0.0, (sy - (s_top - 3.0)) / 3.0)))
            fp[sx, ly] = (nr, ng, nb, min(a, fa))
    fl_out = pad_horizontal_mirror(fl_crop)
    fl_path = OUT_DIR / "v161_arena_floor.png"
    fl_out.save(fl_path, optimize=True)

    # 4) v161_arena_banners.png (192x96)
    ban_out = build_banners_sheet()
    ban_path = OUT_DIR / "v161_arena_banners.png"
    ban_out.save(ban_path, optimize=True)

    # Write composite proof image (with v160_arena_backdrop + live stage layers + alignment markers)
    proof = Image.new("RGBA", (STAGE_W, 360), (28, 18, 13, 255))
    bg = Image.open(SRC_BG).convert("RGBA")
    # Add tiny dark-stone grounding trim between backdrop and bowl top so join feels architectural
    bg_sc = bg.resize((760, int(round(300 * 0.48))), Image.Resampling.NEAREST)
    proof.alpha_composite(bg_sc, (-60, 38 - bg_sc.height // 2))
    proof.alpha_composite(bowl_out.crop((PAD_X, 0, PAD_X + STAGE_W, bowl_h)), (0, bowl_top))
    proof.alpha_composite(par_out.crop((PAD_X, 0, PAD_X + STAGE_W, par_h)), (0, par_top))
    proof.alpha_composite(fl_out.crop((PAD_X, 0, PAD_X + STAGE_W, fl_h)), (0, fl_top))
    # Overlay sample banner frames & brazier + walkable ellipse guide (dashed cyan)
    pd = ImageDraw.Draw(proof)
    b0 = ban_out.crop((0, 0, 32, 48))
    m0 = ban_out.crop((0, 48, 32, 96))
    for i, (px, py, col) in enumerate(((105, 169, (230, 185, 70)), (242, 158, (230, 185, 70)), (398, 158, (60, 185, 130)), (535, 169, (60, 185, 130)))):
        dyed = Image.new("RGBA", m0.size, col + (255,))
        dyed.putalpha(m0.split()[3])
        proof.alpha_composite(b0, (px - 16, py))
        proof.alpha_composite(dyed, (px - 16, py))
    braz = ban_out.crop((128, 0, 160, 48))
    for bx, by in ((22, 188), (74, 192), (566, 192), (618, 188)):
        proof.alpha_composite(braz, (bx - 16, by))
    # Draw walkable fighter ellipse (320, 266, rx=248, ry=54)
    pd.ellipse([320 - 248, 266 - 54, 320 + 248, 266 + 54], outline=(80, 255, 255, 160), width=1)
    PROOF_PATH.parent.mkdir(parents=True, exist_ok=True)
    proof.save(PROOF_PATH)

    for p in (bowl_path, par_path, fl_path, ban_path):
        im_chk = Image.open(p)
        print(f"Wrote {p.name}: {im_chk.size} ({p.stat().st_size:,} bytes)")
    print(f"Wrote proof: {PROOF_PATH}")


if __name__ == "__main__":
    main()
