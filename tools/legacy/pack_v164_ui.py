#!/usr/bin/env python3
"""
Living Realms v16.4.0 — Royal UI Atlas Enhancer (preserves all 45 exact rects & margins in v164_royal_ui.json).

Adds sculpted specular highlights, embossed gilded corner rivets, warm leather/stone grain,
and rich shaded emerald/amber/crimson/gold metallic bar fills onto assets/ui/v164_royal_ui.png
so ZERO containers, buttons, tabs, portrait frames, or bars look flat or solid-colored.

Run: python -B tools/pack_v164_ui.py
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parents[1]
PNG_PATH = REPO / "assets" / "ui" / "v164_royal_ui.png"
JSON_PATH = REPO / "assets" / "ui" / "v164_royal_ui.json"


def _add_micro_grain(region: Image.Image, seed: int, strength: float = 9.0, inset: int = 4) -> Image.Image:
    rng = random.Random(seed)
    out = region.copy()
    w, h = out.size
    px = out.load()
    for y in range(inset, h - inset):
        for x in range(inset, w - inset):
            r, g, b, a = px[x, y]
            if a < 40:
                continue
            # Woven subtle grain + top-left gentle lighting gradient
            gn = (rng.random() - 0.5) * strength
            diag = (1.0 - ((x / max(1.0, w - 1)) * 0.45 + (y / max(1.0, h - 1)) * 0.55)) * (strength * 0.65)
            # Subtle brushed cross-hatch
            hatch = 2.0 if ((x + y * 2) % 7 == 0) else (-1.2 if ((x * 2 - y) % 9 == 0) else 0.0)
            dv = gn + diag + hatch
            px[x, y] = (
                max(0, min(255, int(round(r + dv)))),
                max(0, min(255, int(round(g + dv * 0.90)))),
                max(0, min(255, int(round(b + dv * 0.78)))),
                a,
            )
    return out


def _draw_filigree_rivets(region: Image.Image, gold_hi: tuple[int, int, int, int], gold_dk: tuple[int, int, int, int], off: int = 5) -> Image.Image:
    out = region.copy()
    w, h = out.size
    d = ImageDraw.Draw(out)
    for cx, cy in ((off, off), (w - 1 - off, off), (off, h - 1 - off), (w - 1 - off, h - 1 - off)):
        d.rectangle([cx - 1, cy - 1, cx + 1, cy + 1], fill=gold_dk)
        d.point((cx, cy), fill=gold_hi)
        if cx > 0 and cy > 0:
            d.point((cx - 1, cy - 1), fill=(255, 242, 200, 210))
    return out


def _enhance_bar_fill(w: int, h: int, top_c, mid_c, bot_c, sheen_alpha: int = 115) -> Image.Image:
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    for y in range(h):
        ty = y / max(1.0, float(h - 1))
        if ty < 0.42:
            t = ty / 0.42
            base = tuple(int(round(top_c[i] + (mid_c[i] - top_c[i]) * t)) for i in range(3))
        else:
            t = (ty - 0.42) / 0.58
            base = tuple(int(round(mid_c[i] + (bot_c[i] - mid_c[i]) * t)) for i in range(3))
        for x in range(w):
            # Subtle brushed diagonal enamel sheen across the bar
            stripe = math.sin((x + y * 1.6) * 0.42) * 0.5 + 0.5
            boost = stripe * 14.0
            r = max(0, min(255, int(round(base[0] + boost))))
            g = max(0, min(255, int(round(base[1] + boost * 0.92))))
            b = max(0, min(255, int(round(base[2] + boost * 0.80))))
            if y == 1:
                r = min(255, int(r + (255 - r) * (sheen_alpha / 255.0)))
                g = min(255, int(g + (255 - g) * (sheen_alpha / 255.0)))
                b = min(255, int(b + (255 - b) * (sheen_alpha / 255.0)))
            elif y == h - 1:
                r = int(r * 0.55)
                g = int(g * 0.55)
                b = int(b * 0.55)
            px[x, y] = (r, g, b, 255)
    return im


def main() -> None:
    if not PNG_PATH.exists() or not JSON_PATH.exists():
        raise SystemExit("v164_royal_ui assets missing")
    atlas = Image.open(PNG_PATH).convert("RGBA")
    meta = json.loads(JSON_PATH.read_text(encoding="utf-8"))
    slices = meta["slices"]

    gold_hi = (246, 218, 146, 255)
    gold_dk = (92, 62, 24, 255)

    for idx, (key, sd) in enumerate(slices.items()):
        x, y, w, h = sd["rect"]
        crop = atlas.crop((x, y, x + w, y + h))

        if key == "hp_fill_emerald":
            crop = _enhance_bar_fill(w, h, (88, 224, 134), (44, 162, 92), (18, 88, 48), 125)
        elif key == "hp_fill_amber":
            crop = _enhance_bar_fill(w, h, (250, 206, 98), (218, 142, 42), (124, 68, 14), 125)
        elif key == "hp_fill_crimson":
            crop = _enhance_bar_fill(w, h, (242, 102, 92), (176, 44, 42), (96, 18, 20), 125)
        elif key == "fury_fill_gold":
            crop = _enhance_bar_fill(w, h, (252, 224, 128), (222, 166, 56), (132, 86, 20), 130)
        elif key == "fury_fill_blazing":
            crop = _enhance_bar_fill(w, h, (255, 246, 198), (248, 196, 66), (192, 98, 22), 165)
        elif key == "trail_fill_cream":
            crop = _enhance_bar_fill(w, h, (250, 238, 208), (226, 204, 168), (156, 132, 98), 80)
        elif key in ("modal_frame", "inset_card", "inset_card_selected", "parchment_card", "ribbon_header"):
            crop = _add_micro_grain(crop, seed=1640 + idx, strength=11.0, inset=6)
            if key in ("modal_frame", "inset_card_selected"):
                crop = _draw_filigree_rivets(crop, gold_hi, gold_dk, off=6 if key == "modal_frame" else 5)
        elif key in ("portrait_frame", "portrait_frame_gold", "god_slot_normal", "god_slot_armed", "god_slot_cooldown"):
            crop = _add_micro_grain(crop, seed=2640 + idx, strength=8.0, inset=4)
            crop = _draw_filigree_rivets(crop, gold_hi, gold_dk, off=4)
        elif key.startswith("btn_") or key.startswith("tab_") or key in ("hud_glass", "hud_strip", "hud_bezel_gold", "panel_compact"):
            crop = _add_micro_grain(crop, seed=3640 + idx, strength=9.0, inset=4)
            if key in ("hud_bezel_gold", "btn_gold_normal", "btn_gold_hover"):
                crop = _draw_filigree_rivets(crop, gold_hi, gold_dk, off=5)

        atlas.paste(crop, (x, y))

    atlas.save(PNG_PATH, optimize=True)
    print(f"Enhanced {PNG_PATH.relative_to(REPO)}: {atlas.size} ({PNG_PATH.stat().st_size // 1024} KB), {len(slices)} slices preserved")


if __name__ == "__main__":
    main()
