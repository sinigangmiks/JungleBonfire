#!/usr/bin/env python3
"""Living Realms v15.4.0 — Procedural 28x28 Heraldic Crest Generator & Banner Atlas Patcher.

Replaces the 6 crest slots in assets/arena_kitbash/v154_banners_props.png with
100% original procedural pixel heraldry (no external third-party files, safe for public repos):
  crest_0: Golden Sunburst Shield
  crest_1: Crimson Chevron Shield
  crest_2: Azure Crossed Heater
  crest_3: Emerald Star Escutcheon
  crest_4: Ivory Battlement Tower
  crest_5: Royal Crown Lozenge
"""
from __future__ import annotations

import json
from pathlib import Path
from PIL import Image, ImageDraw

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "arena_kitbash"
OUT_PNG = OUT_DIR / "v154_banners_props.png"
OUT_JSON = OUT_DIR / "v154_banners_props.json"

INK = (26, 20, 16, 255)
GOLD = (242, 198, 72, 255)
IVORY = (242, 232, 204, 255)


def _shield_mask(draw: ImageDraw.ImageDraw, bg: tuple[int, int, int, int], rim: tuple[int, int, int, int] = GOLD) -> None:
    pts = [(4, 3), (23, 3), (23, 15), (14, 25), (4, 15)]
    draw.polygon(pts, fill=rim, outline=INK)
    inner = [(6, 5), (21, 5), (21, 14), (14, 22), (6, 14)]
    draw.polygon(inner, fill=bg)


def _make_crest(idx: int) -> Image.Image:
    im = Image.new("RGBA", (28, 28), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if idx == 0:  # Golden Sunburst
        _shield_mask(d, (52, 34, 24, 255), GOLD)
        for ray in [((14, 6), (14, 19)), ((8, 12), (20, 12)), ((10, 8), (18, 16)), ((18, 8), (10, 16))]:
            d.line(ray, fill=GOLD, width=1)
        d.ellipse((10, 9, 17, 16), fill=GOLD, outline=INK)
    elif idx == 1:  # Crimson Chevron
        _shield_mask(d, (132, 32, 28, 255), GOLD)
        d.polygon([(7, 14), (14, 7), (20, 14), (20, 17), (14, 11), (7, 17)], fill=IVORY, outline=INK)
    elif idx == 2:  # Azure Crossed Heater
        _shield_mask(d, (32, 68, 128, 255), IVORY)
        d.rectangle((12, 6, 15, 20), fill=GOLD)
        d.rectangle((7, 11, 20, 14), fill=GOLD)
    elif idx == 3:  # Emerald Star
        _shield_mask(d, (34, 92, 56, 255), GOLD)
        d.polygon([(14, 6), (16, 11), (20, 12), (16, 14), (14, 19), (12, 14), (8, 12), (12, 11)], fill=GOLD, outline=INK)
    elif idx == 4:  # Ivory Battlement Tower
        _shield_mask(d, (46, 52, 66, 255), IVORY)
        d.rectangle((10, 10, 17, 19), fill=IVORY, outline=INK)
        for mx in [9, 12, 15]:
            d.rectangle((mx, 7, mx + 2, 10), fill=IVORY, outline=INK)
        d.rectangle((13, 15, 14, 19), fill=INK)
    else:  # Royal Crown Lozenge
        _shield_mask(d, (96, 36, 112, 255), GOLD)
        d.polygon([(8, 17), (8, 10), (11, 13), (14, 8), (17, 13), (20, 10), (20, 17)], fill=GOLD, outline=INK)
    return im


def main() -> int:
    atlas = Image.open(OUT_PNG).convert("RGBA")
    meta = json.loads(OUT_JSON.read_text(encoding="utf-8"))
    rects = meta["rects"]
    for i in range(6):
        key = f"crest_{i}"
        r = rects[key]
        x, y, w, h = int(r["x"]), int(r["y"]), int(r["w"]), int(r["h"])
        # Clear previous slot + 1px extrusion border
        atlas.paste(Image.new("RGBA", (w + 2, h + 2), (0, 0, 0, 0)), (max(0, x - 1), max(0, y - 1)))
        cim = _make_crest(i)
        if cim.size != (w, h):
            cim = cim.resize((w, h), Image.NEAREST)
        atlas.paste(cim, (x, y))
    atlas.save(OUT_PNG, optimize=True)
    print(f"UPDATED {OUT_PNG.name}: {atlas.size[0]}x{atlas.size[1]} ({OUT_PNG.stat().st_size / 1024:.1f} KB) with 6 original procedural crests.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
