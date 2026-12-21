#!/usr/bin/env python3
"""
Living Realms v15.3.0 Asset Curation & Atlas Packer.
- Prunes 16 exact unreferenced duplicate PNGs (+ .import) inside assets/buildings/.
- Harmonizes 1px #1A1410 outlines on 4 low-outline buildings (church, mansion, noble_house, school_house).
- Packs 33 unique unreferenced buildings into assets/buildings/v153_village_atlas.png (+ JSON)
  with 2px border extrusion + padding between cells, then removes the 33 loose unreferenced PNGs.
  (abandoned_house, abandoned_house_2 are tagged strictly as "ruin" pool, never active town lots.)
- Packs non-duplicate Without_shadow Idle/Attack/Death/Hurt strips from craftpix-net-789196
  into assets/animals/v153_wildlife_actions.png (+ JSON) with 2px border extrusion.
- Packs 22 non-duplicate no_shadow rock variants from craftpix-net-974061
  into assets/rocks/v153_rocks_strip.png (+ JSON) with 2px border extrusion.
"""

from __future__ import annotations

import glob
import hashlib
import json
import math
import os
from PIL import Image

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SHORTLIST = os.path.abspath(os.path.join(REPO, "..", "asset_vault", "01_shortlist"))
BLD_DIR = os.path.join(REPO, "assets", "buildings")
ANIM_DIR = os.path.join(REPO, "assets", "animals")
ROCK_DIR = os.path.join(REPO, "assets", "rocks")

OUTLINE_COL = (0x1A, 0x14, 0x10, 255)
PAD = 2

OUTLINE_POLISH = {
    "church.png",
    "mansion.png",
    "noble_house.png",
    "school_house.png",
}

RUIN_ONLY = {
    "abandoned_house.png",
    "abandoned_house_2.png",
}

# Verified exact duplicates where the partner file IS kept (and referenced or canonical).
SAFE_UNREF_DUPLICATES = [
    ("abandoned_tower.png", "watchtower_ruin.png"),
    ("stable.png", "barracks.png"),
    ("brewers_house.png", "still.png"),
    ("capitol.png", "mayors_residence.png"),
    ("clock_tower.png", "clock_tower_building.png"),
    ("doctors_house.png", "quarantine_bed.png"),
    ("farmers_house.png", "hut_farm.png"),
    ("fishermans_hut.png", "dock.png"),
    ("general_store.png", "market.png"),
    ("herbalist_house.png", "herbalist_hut.png"),
    ("lumberjack_house.png", "timber_camp.png"),
    ("mill_house.png", "mill.png"),
    ("mine_entrance_building.png", "mine.png"),
    ("prison_jail_house.png", "keep.png"),
    ("stone_village_house.png", "stone_house.png"),
    ("temple.png", "temple_building.png"),
]

# Deterministic category tags for active town/workshop pools
WORKSHOP_BUILDINGS = {
    "beekeepers_hut", "bookbinders_house", "butcher_shop", "carpenters_house",
    "cheese_makers_house", "florists_house", "glassmakers_house", "jewelers_house",
    "mine", "painters_house", "perfumers_house", "potters_house", "scribes_house",
    "tailors_house", "toy_makers_house", "watchmakers_house",
}
CIVIC_BUILDINGS = {
    "barracks", "church", "fortune_tellers_tent", "library", "mansion",
    "mapmakers_house", "merchant_house", "musicians_house", "noble_house",
    "orphanage", "post_house", "school_house", "thieves_hideout",
}
RESIDENTIAL_BUILDINGS = {"stone_house", "town_house"}


def md5_file(path: str) -> str:
    h = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def collect_src_text() -> str:
    parts = []
    for ext in ("*.gd", "*.tscn"):
        for p in glob.glob(os.path.join(REPO, "src", "**", ext), recursive=True):
            with open(p, "r", encoding="utf-8", errors="ignore") as f:
                parts.append(f.read())
    return "\n".join(parts)


def apply_dark_outline(im: Image.Image, col: tuple[int, int, int, int] = OUTLINE_COL) -> Image.Image:
    """Add crisp 1px dark outline on transparent neighbors of opaque pixels."""
    rgba = im.convert("RGBA")
    w, h = rgba.size
    src = rgba.load()
    out = rgba.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] > 20:
                continue
            has_opaque = False
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] > 100:
                    has_opaque = True
                    break
            if has_opaque:
                dst[x, y] = col
    return out


def blit_extruded(atlas: Image.Image, tile: Image.Image, dst_x: int, dst_y: int, pad: int = PAD) -> None:
    """Paste tile at (dst_x, dst_y) and extrude 1..pad px borders into padding to prevent zoom bleeding."""
    tw, th = tile.size
    atlas.paste(tile, (dst_x, dst_y))
    # Top & bottom edge extrusion
    top = tile.crop((0, 0, tw, 1))
    bot = tile.crop((0, th - 1, tw, th))
    for p in range(1, pad + 1):
        atlas.paste(top, (dst_x, dst_y - p))
        atlas.paste(bot, (dst_x, dst_y + th - 1 + p))
    # Left & right edge extrusion (including corners)
    left = atlas.crop((dst_x, dst_y - pad, dst_x + 1, dst_y + th + pad))
    right = atlas.crop((dst_x + tw - 1, dst_y - pad, dst_x + tw, dst_y + th + pad))
    for p in range(1, pad + 1):
        atlas.paste(left, (dst_x - p, dst_y - pad))
        atlas.paste(right, (dst_x + tw - 1 + p, dst_y - pad))


def remove_with_import(path: str) -> None:
    if os.path.isfile(path):
        os.remove(path)
    imp = path + ".import"
    if os.path.isfile(imp):
        os.remove(imp)


def main() -> None:
    src_text = collect_src_text()
    stats = {}

    # ------------------------------------------------------------------
    # 1. Verify & remove 16 exact unreferenced duplicate building PNGs
    # ------------------------------------------------------------------
    removed_dups = []
    for rm_name, keep_name in SAFE_UNREF_DUPLICATES:
        rm_path = os.path.join(BLD_DIR, rm_name)
        keep_path = os.path.join(BLD_DIR, keep_name)
        assert os.path.isfile(keep_path), f"Keep file missing: {keep_name}"
        if rm_name in src_text:
            raise RuntimeError(f"Refusing to delete referenced file: {rm_name}")
        if os.path.isfile(rm_path):
            assert md5_file(rm_path) == md5_file(keep_path), f"Hash mismatch: {rm_name} vs {keep_name}"
            remove_with_import(rm_path)
            removed_dups.append(rm_name)
    stats["removed_duplicate_buildings"] = len(removed_dups)
    print(f"[1] Removed {len(removed_dups)} exact unreferenced duplicate buildings.")

    # ------------------------------------------------------------------
    # 2. Pack 33 unique unreferenced buildings -> v153_village_atlas.png
    # ------------------------------------------------------------------
    remaining_blds = sorted(glob.glob(os.path.join(BLD_DIR, "*.png")))
    unref_unique = [
        p for p in remaining_blds
        if os.path.basename(p) not in src_text
        and not os.path.basename(p).startswith("v153_")
    ]
    assert len(unref_unique) > 0, "No unique unreferenced buildings found"
    cell_w, cell_h = 80, 80
    stride_w = cell_w + PAD * 2
    stride_h = cell_h + PAD * 2
    cols = 6
    rows = math.ceil(len(unref_unique) / cols)
    v_atlas = Image.new("RGBA", (cols * stride_w, rows * stride_h), (0, 0, 0, 0))
    v_meta: dict[str, object] = {
        "cell_size": [cell_w, cell_h],
        "pad": PAD,
        "entries": {},
        "pools": {"residential": [], "workshop": [], "civic": [], "ruin": []},
    }
    packed_files = []
    for idx, p in enumerate(unref_unique):
        bn = os.path.basename(p)
        key = os.path.splitext(bn)[0]
        im = Image.open(p).convert("RGBA")
        # Trim padding, bottom-center align inside 80x80 cell
        bbox = im.getbbox()
        if bbox:
            cropped = im.crop(bbox)
            if bn in OUTLINE_POLISH:
                cropped = apply_dark_outline(cropped)
            canvas = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
            cw, ch = cropped.size
            if cw > cell_w or ch > cell_h:
                scale = min(cell_w / cw, cell_h / ch)
                cropped = cropped.resize((max(1, int(cw * scale)), max(1, int(ch * scale))), Image.NEAREST)
                cw, ch = cropped.size
            ox = (cell_w - cw) // 2
            oy = cell_h - ch
            canvas.paste(cropped, (ox, oy))
        else:
            canvas = im.resize((cell_w, cell_h), Image.NEAREST)

        gx = idx % cols
        gy = idx // cols
        dx = gx * stride_w + PAD
        dy = gy * stride_h + PAD
        blit_extruded(v_atlas, canvas, dx, dy, PAD)

        if bn in RUIN_ONLY:
            cat = "ruin"
        elif key in WORKSHOP_BUILDINGS:
            cat = "workshop"
        elif key in CIVIC_BUILDINGS:
            cat = "civic"
        else:
            cat = "residential"
        v_meta["entries"][key] = {  # type: ignore[index]
            "x": dx, "y": dy, "w": cell_w, "h": cell_h,
            "category": cat, "polished_outline": (bn in OUTLINE_POLISH),
        }
        v_meta["pools"][cat].append(key)  # type: ignore[index]
        packed_files.append(p)

    v_atlas_path = os.path.join(BLD_DIR, "v153_village_atlas.png")
    v_meta_path = os.path.join(BLD_DIR, "v153_village_atlas.json")
    v_atlas.save(v_atlas_path, optimize=True)
    with open(v_meta_path, "w", encoding="utf-8") as f:
        json.dump(v_meta, f, indent=2)
    for p in packed_files:
        remove_with_import(p)
    v_bytes = os.path.getsize(v_atlas_path)
    print(f"[2] Packed {len(packed_files)} buildings -> v153_village_atlas.png {v_atlas.size} ({v_bytes/1024:.1f} KB) and pruned loose copies.")
    stats["village_atlas_count"] = len(packed_files)
    stats["village_atlas_size"] = v_atlas.size
    stats["village_atlas_KB"] = round(v_bytes / 1024.0, 1)

    # ------------------------------------------------------------------
    # 3. Pack hunt-animal action strips (Without_shadow: Idle/Attack/Death/Hurt)
    # ------------------------------------------------------------------
    hunt_root = os.path.join(
        SHORTLIST,
        "craftpix-net-789196-free-top-down-hunt-animals-pixel-sprite-pack",
        "PNG",
        "Without_shadow",
    )
    repo_hashes = {
        md5_file(p): p
        for p in glob.glob(os.path.join(REPO, "assets", "**", "*.png"), recursive=True)
    }
    wanted_actions = ("_idle.png", "_attack.png", "_death.png", "_hurt.png")
    species_map = {
        "Black_grouse": "grouse",
        "Boar": "boar",
        "Deer": "deer",
        "Fox": "fox",
        "Hare": "hare",
    }
    anim_items: list[tuple[str, str, str, Image.Image, int]] = []
    for folder, sp_key in sorted(species_map.items()):
        fdir = os.path.join(hunt_root, folder)
        for p in sorted(glob.glob(os.path.join(fdir, "*.png"))):
            bn_lc = os.path.basename(p).lower()
            if not any(bn_lc.endswith(suf) for suf in wanted_actions):
                continue
            if md5_file(p) in repo_hashes:
                continue
            act = bn_lc.replace(folder.lower() + "_", "").replace(".png", "")
            im = Image.open(p).convert("RGBA")
            w, h = im.size
            # Frame cell size is 32x32 in craftpix hunt pack (4 rows = 4 dirs)
            cols_f = max(1, w // 32)
            anim_items.append((f"{sp_key}_{act}", sp_key, act, im, cols_f))

    max_w = max(it[3].size[0] for it in anim_items)
    cur_y = PAD
    wa_w = max_w + PAD * 2
    wa_h = sum(it[3].size[1] + PAD * 2 for it in anim_items)
    wa_atlas = Image.new("RGBA", (wa_w, wa_h), (0, 0, 0, 0))
    wa_meta: dict[str, object] = {"pad": PAD, "frame_size": [32, 32], "rows": 4, "entries": {}}
    for key, sp_key, act, im, cols_f in anim_items:
        w, h = im.size
        blit_extruded(wa_atlas, im, PAD, cur_y, PAD)
        wa_meta["entries"][key] = {  # type: ignore[index]
            "species": sp_key, "action": act,
            "x": PAD, "y": cur_y, "w": w, "h": h,
            "cols": cols_f, "rows": 4, "cw": 32, "ch": 32,
        }
        cur_y += h + PAD * 2

    wa_path = os.path.join(ANIM_DIR, "v153_wildlife_actions.png")
    wa_json = os.path.join(ANIM_DIR, "v153_wildlife_actions.json")
    wa_atlas.save(wa_path, optimize=True)
    with open(wa_json, "w", encoding="utf-8") as f:
        json.dump(wa_meta, f, indent=2)
    wa_bytes = os.path.getsize(wa_path)
    print(f"[3] Packed {len(anim_items)} wildlife action strips -> v153_wildlife_actions.png {wa_atlas.size} ({wa_bytes/1024:.1f} KB).")
    stats["wildlife_strips"] = len(anim_items)
    stats["wildlife_atlas_size"] = wa_atlas.size
    stats["wildlife_atlas_KB"] = round(wa_bytes / 1024.0, 1)

    # ------------------------------------------------------------------
    # 4. Pack 22 non-duplicate no_shadow rocks -> v153_rocks_strip.png
    # ------------------------------------------------------------------
    rock_root = os.path.join(
        SHORTLIST,
        "craftpix-net-974061-free-rocks-and-stones-top-down-pixel-art",
        "PNG",
        "Objects_separately",
    )
    rock_items: list[tuple[str, Image.Image]] = []
    for p in sorted(glob.glob(os.path.join(rock_root, "*_no_shadow.png"))):
        if md5_file(p) in repo_hashes:
            continue
        bn = os.path.basename(p).replace("_no_shadow.png", "").lower()
        im = Image.open(p).convert("RGBA")
        # Normalize cleanly bottom-center inside 32x32 cell
        canvas = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
        bbox = im.getbbox()
        if bbox:
            cr = im.crop(bbox)
            cw, ch = cr.size
            if cw > 32 or ch > 32:
                sc = min(32 / cw, 32 / ch)
                cr = cr.resize((max(1, int(cw * sc)), max(1, int(ch * sc))), Image.NEAREST)
                cw, ch = cr.size
            canvas.paste(cr, ((32 - cw) // 2, 32 - ch))
        rock_items.append((bn, canvas))

    rcell = 32
    rstride = rcell + PAD * 2
    r_atlas = Image.new("RGBA", (len(rock_items) * rstride, rstride), (0, 0, 0, 0))
    r_meta: dict[str, object] = {"cell_size": [rcell, rcell], "pad": PAD, "entries": []}
    for i, (rkey, rim) in enumerate(rock_items):
        dx = i * rstride + PAD
        dy = PAD
        blit_extruded(r_atlas, rim, dx, dy, PAD)
        r_meta["entries"].append({"key": rkey, "x": dx, "y": dy, "w": rcell, "h": rcell})  # type: ignore[index]

    r_path = os.path.join(ROCK_DIR, "v153_rocks_strip.png")
    r_json = os.path.join(ROCK_DIR, "v153_rocks_strip.json")
    r_atlas.save(r_path, optimize=True)
    with open(r_json, "w", encoding="utf-8") as f:
        json.dump(r_meta, f, indent=2)
    r_bytes = os.path.getsize(r_path)
    print(f"[4] Packed {len(rock_items)} rock variants -> v153_rocks_strip.png {r_atlas.size} ({r_bytes/1024:.1f} KB).")
    stats["rock_variants"] = len(rock_items)
    stats["rock_atlas_size"] = r_atlas.size
    stats["rock_atlas_KB"] = round(r_bytes / 1024.0, 1)

    print("\nSUMMARY:", json.dumps(stats, indent=2))


if __name__ == "__main__":
    main()
