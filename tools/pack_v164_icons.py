#!/usr/bin/env python3
"""
Living Realms v16.4.0 — High-Craft Android APK Icon & Adaptive Icon Packer.

Processes the bespoke painterly crest emblem:
  living_realms_app_icon_crest_v2_1798730462144.jpg
into:
  - assets/branding/icon_adaptive_fg.png (432x432 RGBA, ~64% / 276px inside Android safe zone)
  - assets/branding/icon_adaptive_bg.png (432x432 RGBA, textured obsidian + warm hearth glow + subtle ticks)
  - assets/branding/icon_192.png         (192x192 RGBA, crisp composite + beveled gold rim)
  - icon.png                             (512x512 RGBA, full-res composite + beveled gold rim)

Run: python -B tools/pack_v164_icons.py
"""
from __future__ import annotations

import collections
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

REPO = Path(__file__).resolve().parents[1]
SRC_CREST = Path(
    r"C:\Users\Neian\.gemini\antigravity\brain\31995d07-cced-4210-9a9a-c4dccaef61ac"
    r"\living_realms_app_icon_crest_v2_1798730462144.jpg"
)
OUT_FG = REPO / "assets" / "branding" / "icon_adaptive_fg.png"
OUT_BG = REPO / "assets" / "branding" / "icon_adaptive_bg.png"
OUT_192 = REPO / "assets" / "branding" / "icon_192.png"
OUT_512 = REPO / "icon.png"


def extract_crest_rgba(src_path: Path) -> Image.Image:
    im = Image.open(src_path).convert("RGBA")
    w, h = im.size
    px = im.load()

    # Sample background color from 4 corners
    corners = [px[4, 4], px[w - 5, 4], px[4, h - 5], px[w - 5, h - 5]]
    bg_r = sum(c[0] for c in corners) / 4.0
    bg_g = sum(c[1] for c in corners) / 4.0
    bg_b = sum(c[2] for c in corners) / 4.0

    def bg_dist(r: int, g: int, b: int) -> float:
        dr = r - bg_r
        dg = g - bg_g
        db = b - bg_b
        return math.sqrt(dr * dr + dg * dg + db * db)

    # Flood-fill from image border so dark interior iron/crimson pixels stay 100% opaque
    visited = bytearray(w * h)
    q: collections.deque[tuple[int, int]] = collections.deque()
    for x in range(w):
        for y in (0, h - 1):
            idx = y * w + x
            if not visited[idx]:
                visited[idx] = 1
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx]:
                visited[idx] = 1
                q.append((x, y))

    bg_mask = bytearray(w * h)
    tol_hard = 22.0
    while q:
        cx, cy = q.popleft()
        r, g, b, _ = px[cx, cy]
        if bg_dist(r, g, b) <= tol_hard:
            bg_mask[cy * w + cx] = 1
            if cx > 0 and not visited[cy * w + cx - 1]:
                visited[cy * w + cx - 1] = 1
                q.append((cx - 1, cy))
            if cx < w - 1 and not visited[cy * w + cx + 1]:
                visited[cy * w + cx + 1] = 1
                q.append((cx + 1, cy))
            if cy > 0 and not visited[(cy - 1) * w + cx]:
                visited[(cy - 1) * w + cx] = 1
                q.append((cx, cy - 1))
            if cy < h - 1 and not visited[(cy + 1) * w + cx]:
                visited[(cy + 1) * w + cx] = 1
                q.append((cx, cy + 1))

    # Feather 2px outer fringe cleanly
    alpha_img = Image.new("L", (w, h), 255)
    apx = alpha_img.load()
    for y in range(h):
        row = y * w
        for x in range(w):
            if bg_mask[row + x]:
                apx[x, y] = 0
            else:
                r, g, b, _ = px[x, y]
                d = bg_dist(r, g, b)
                if d < 38.0:
                    # Only soften if bordering background
                    adj_bg = False
                    for ox, oy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        nx, ny = x + ox, y + oy
                        if 0 <= nx < w and 0 <= ny < h and bg_mask[ny * w + nx]:
                            adj_bg = True
                            break
                    if adj_bg:
                        apx[x, y] = int(round(max(0.0, min(1.0, (d - tol_hard) / 16.0)) * 255.0))

    im.putalpha(alpha_img)
    bbox = alpha_img.getbbox()
    if bbox is None:
        raise SystemExit("Failed to find crest bounding box")
    cropped = im.crop(bbox)
    # Slight richness punch so it pops on small Android launcher tiles
    cropped = ImageEnhance.Contrast(cropped).enhance(1.08)
    cropped = ImageEnhance.Color(cropped).enhance(1.10)
    return cropped


def make_adaptive_bg(size: int = 432) -> Image.Image:
    rng = random.Random(16400)
    im = Image.new("RGBA", (size, size), (18, 13, 10, 255))
    px = im.load()
    half = (size - 1) * 0.5
    max_d = math.sqrt(2.0) * half

    for y in range(size):
        dy = (y - half) / half
        for x in range(size):
            dx = (x - half) / half
            d = math.sqrt(dx * dx + dy * dy)
            # Warm amber hearth radial glow behind the crest, fading to deep forged obsidian
            glow = max(0.0, 1.0 - d / 0.88)
            glow_e = glow * glow
            vign = max(0.0, min(1.0, (d / (max_d / half))))
            noise = (rng.random() - 0.5) * 6.0
            r = int(round(max(8, min(255, 22 + glow_e * 68 - vign * 10 + noise))))
            g = int(round(max(6, min(255, 16 + glow_e * 38 - vign * 8 + noise * 0.8))))
            b = int(round(max(5, min(255, 12 + glow_e * 12 - vign * 6 + noise * 0.6))))
            px[x, y] = (r, g, b, 255)

    # Subtle radial sunburst warmth + safe-zone compass ticks
    rays = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rays)
    cx = cy = size // 2
    for i in range(16):
        ang = (i / 16.0) * math.tau
        a1 = ang - 0.065
        a2 = ang + 0.065
        rr = int(size * 0.44)
        p1 = (cx + math.cos(a1) * rr, cy + math.sin(a1) * rr)
        p2 = (cx + math.cos(a2) * rr, cy + math.sin(a2) * rr)
        rd.polygon([(cx, cy), p1, p2], fill=(230, 168, 72, 16 if i % 2 == 0 else 8))
    rays = rays.filter(ImageFilter.GaussianBlur(radius=6))
    im.alpha_composite(rays)

    # Subtle embossed brass ring WELL INSIDE adaptive mask (radius 138px on 432px)
    ov = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    r_ring = int(size * 0.318)
    od.ellipse([cx - r_ring, cy - r_ring, cx + r_ring, cy + r_ring], outline=(168, 124, 58, 95), width=2)
    for k in range(12):
        ang = (k / 12.0) * math.tau
        r0 = r_ring - (7 if k % 3 == 0 else 4)
        r1 = r_ring + (7 if k % 3 == 0 else 4)
        od.line(
            [
                (cx + math.cos(ang) * r0, cy + math.sin(ang) * r0),
                (cx + math.cos(ang) * r1, cy + math.sin(ang) * r1),
            ],
            fill=(224, 178, 92, 155 if k % 3 == 0 else 95),
            width=3 if k % 3 == 0 else 2,
        )
    im.alpha_composite(ov)
    return im


def place_crest(canvas: Image.Image, crest: Image.Image, max_span: int, shadow_alpha: int = 185) -> Image.Image:
    out = canvas.copy()
    cw, ch = crest.size
    sc = float(max_span) / float(max(cw, ch))
    nw = max(1, int(round(cw * sc)))
    nh = max(1, int(round(ch * sc)))
    resized = crest.resize((nw, nh), Image.Resampling.LANCZOS)

    px_x = (out.width - nw) // 2
    px_y = (out.height - nh) // 2

    # Crisp dark drop shadow for physical emblem pop
    sh = Image.new("RGBA", out.size, (0, 0, 0, 0))
    sh_alpha = resized.getchannel("A").point(lambda a: int(a * (shadow_alpha / 255.0)))
    sh_solid = Image.new("RGBA", (nw, nh), (6, 3, 2, 255))
    sh_solid.putalpha(sh_alpha)
    sh.alpha_composite(sh_solid, (px_x, px_y + max(2, out.height // 80)))
    sh = sh.filter(ImageFilter.GaussianBlur(radius=max(3, out.height // 48)))

    out.alpha_composite(sh)
    out.alpha_composite(resized, (px_x, px_y))
    return out


def add_gold_bevel_border(im: Image.Image) -> Image.Image:
    out = im.copy()
    w, h = out.size
    bw = max(3, w // 64)
    d = ImageDraw.Draw(out)
    d.rectangle([0, 0, w - 1, h - 1], outline=(16, 11, 7, 255), width=bw)
    d.rectangle([bw, bw, w - 1 - bw, h - 1 - bw], outline=(200, 152, 74, 240), width=max(2, bw // 2))
    d.rectangle([bw + 2, bw + 2, w - 3 - bw, h - 3 - bw], outline=(242, 208, 126, 145), width=1)
    # Small ornate corner brackets
    cl = max(10, w // 12)
    gold_hi = (242, 206, 118, 255)
    for sx, sy, dx, dy in ((bw, bw, 1, 1), (w - 1 - bw, bw, -1, 1), (bw, h - 1 - bw, 1, -1), (w - 1 - bw, h - 1 - bw, -1, -1)):
        d.line([(sx, sy), (sx + dx * cl, sy)], fill=gold_hi, width=max(2, bw // 2))
        d.line([(sx, sy), (sx, sy + dy * cl)], fill=gold_hi, width=max(2, bw // 2))
    return out


def main() -> None:
    if not SRC_CREST.exists():
        raise SystemExit(f"Source crest not found: {SRC_CREST}")
    crest = extract_crest_rgba(SRC_CREST)
    print(f"Extracted crest trimmed size: {crest.size}")

    # Adaptive foreground (432x432): crest + soft drop shadow strictly inside Android 264x264 safe circle (r <= 128px)!
    fg_empty = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    fg = place_crest(fg_empty, crest, max_span=206, shadow_alpha=155)
    # Softly fade any stray shadow halo beyond r=124..130px so safe-zone circle check stays strictly clean
    fpx = fg.load()
    cx_f = cy_f = 215.5
    for yy in range(432):
        for xx in range(432):
            rr = math.hypot(xx - cx_f, yy - cy_f)
            if rr >= 130.0:
                fpx[xx, yy] = (0, 0, 0, 0)
            elif rr > 120.0:
                r0, g0, b0, a0 = fpx[xx, yy]
                k = (130.0 - rr) / 10.0
                fpx[xx, yy] = (r0, g0, b0, int(round(a0 * k)))
    OUT_FG.parent.mkdir(parents=True, exist_ok=True)
    fg.save(OUT_FG, optimize=True)

    # Adaptive background (432x432)
    bg = make_adaptive_bg(432)
    bg.save(OUT_BG, optimize=True)

    # Full-res 512x512 composite (bigger emblem ~80% for desktop/store readability!)
    full_bg = make_adaptive_bg(512)
    full_512 = add_gold_bevel_border(place_crest(full_bg, crest, max_span=404, shadow_alpha=200))
    full_512.save(OUT_512, optimize=True)

    # 192x192 Android legacy launcher icon
    icon_192 = full_512.resize((192, 192), Image.Resampling.LANCZOS)
    icon_192.save(OUT_192, optimize=True)

    for p in (OUT_FG, OUT_BG, OUT_192, OUT_512):
        print(f"Wrote {p.relative_to(REPO)}: {Image.open(p).size} ({p.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
