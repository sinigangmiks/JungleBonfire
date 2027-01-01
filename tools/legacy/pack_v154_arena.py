#!/usr/bin/env python3
"""Living Realms v15.4.0 — Offline Coliseum Sprite, Banner & Prop Atlas Packer.

Reads extracted packs from a staging folder (never mutating New Assets) and packs:
  1. assets/arena_kitbash/v154_fighters_0.png .. v154_fighters_N.png (<= 2048x2048 each)
     + assets/arena_kitbash/v154_fighters.json
     - 10 new fighters + spirit_wisp summon
     - Standardized right-facing direction
     - Bottom-center feet anchored at exact (frame_w // 2, frame_h - 2)
     - 2px padding/extrusion between strips to prevent bleeding
  2. assets/arena_kitbash/v154_banners_props.png (<= 1024x1024)
     + assets/arena_kitbash/v154_banners_props.json
     - 6 waving flag strips + 1 neutral tintable grayscale waving strip
     - 6 crisp 28x28 heraldic crest emblems (rasterized composite only, no raw SVGs)
     - Wing props: torch (4f), camp_fire (5f), chest (4f)
"""
from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Dict, List, Tuple
import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "assets" / "arena_kitbash"
PAD = 2
MAX_PAGE = 2048


def _sample_list(items: list, max_count: int) -> list:
    if len(items) <= max_count:
        return items
    idxs = [round(i * (len(items) - 1) / (max_count - 1)) for i in range(max_count)]
    return [items[i] for i in idxs]


def _sorted_pngs(folder: Path) -> List[Path]:
    import re
    def key(p: Path):
        nums = [int(x) for x in re.findall(r"\d+", p.stem)]
        return (nums[-1] if nums else 0, p.name)
    return sorted([p for p in folder.glob("*.png") if not p.name.startswith("._")], key=key)


def _load_frames_from_dir(folder: Path, max_frames: int) -> List[Image.Image]:
    files = _sorted_pngs(folder)
    files = _sample_list(files, max_frames)
    return [Image.open(p).convert("RGBA") for p in files]


def _load_grid_frames(path: Path, cell_w: int, cell_h: int, coords: List[Tuple[int, int]], max_frames: int) -> List[Image.Image]:
    sheet = Image.open(path).convert("RGBA")
    coords = _sample_list(coords, max_frames)
    out = []
    for (r, c) in coords:
        crop = sheet.crop((c * cell_w, r * cell_h, (c + 1) * cell_w, (r + 1) * cell_h))
        if crop.getbbox() is not None:
            out.append(crop)
    return out


def _normalize_fighter(
    fid: str,
    clips: Dict[str, List[Image.Image]],
    fps_map: Dict[str, float],
    max_w: int = 128,
    max_h: int = 92,
) -> Tuple[Dict[str, List[Image.Image]], int, int, Image.Image, Dict[str, float]]:
    """Anchor every frame so idle bottom-center feet sit at exact (cell_w // 2, cell_h - 2)."""
    idle_frames = clips.get("idle", [])
    if not idle_frames:
        raise ValueError(f"{fid}: missing idle frames")

    # Compute idle foot anchor (bottom-y and horizontal center of lower half)
    ref = idle_frames[0]
    arr = np.array(ref)
    alpha = arr[:, :, 3] > 10
    ys, xs = np.where(alpha)
    if len(ys) == 0:
        raise ValueError(f"{fid}: empty idle frame")
    foot_y = int(ys.max())
    lower_mask = ys >= (foot_y - max(6, int((ys.max() - ys.min()) * 0.35)))
    foot_x = int(round(np.median(xs[lower_mask]))) if lower_mask.any() else int(round(np.mean(xs)))

    # Union bbox across all clips relative to foot anchor
    min_dx, max_dx, min_dy, max_dy = 0, 0, 0, 0
    for cname, frames in clips.items():
        for im in frames:
            bb = im.getbbox()
            if bb is None:
                continue
            min_dx = min(min_dx, bb[0] - foot_x)
            max_dx = max(max_dx, bb[2] - foot_x)
            min_dy = min(min_dy, bb[1] - foot_y)
            max_dy = max(max_dy, bb[3] - foot_y)

    half_w = min(max_w // 2 - 2, max(16, abs(min_dx) + 2, abs(max_dx) + 2))
    needed_h = min(max_h - 4, max(24, abs(min_dy) + 4))
    cell_w = int(half_w * 2)
    cell_h = int(needed_h + 4)  # bottom 2px margin -> feet at (cell_w // 2, cell_h - 2)
    target_fx = cell_w // 2
    target_fy = cell_h - 2

    norm_clips: Dict[str, List[Image.Image]] = {}
    for cname, frames in clips.items():
        nlist: List[Image.Image] = []
        for im in frames:
            canvas = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
            dx = target_fx - foot_x
            dy = target_fy - foot_y
            canvas.alpha_composite(im, (dx, dy)) if (dx >= 0 and dy >= 0) else canvas.paste(im, (dx, dy), im)
            nlist.append(canvas)
        if nlist:
            norm_clips[cname] = nlist

    # Build crisp 48x48 portrait cropped from head/torso of idle frame 0
    ref_n = norm_clips["idle"][0]
    rbb = ref_n.getbbox()
    if rbb is None:
        port = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    else:
        pw = max(16, rbb[2] - rbb[0])
        ph = max(16, rbb[3] - rbb[1])
        side = max(pw, min(ph, int(pw * 1.35)))
        cx = (rbb[0] + rbb[2]) // 2
        cy = rbb[1] + min(ph // 2, side // 2)
        crop = ref_n.crop((cx - side // 2, cy - side // 2, cx + side // 2, cy + side // 2))
        port = crop.resize((48, 48), Image.NEAREST)

    return norm_clips, cell_w, cell_h, port, fps_map


def _paste_with_extrude(atlas: Image.Image, strip: Image.Image, x: int, y: int) -> None:
    atlas.paste(strip, (x, y))
    w, h = strip.size
    # 1px edge extrusion to avoid filtering bleed
    if x > 0:
        atlas.paste(strip.crop((0, 0, 1, h)), (x - 1, y))
    if x + w < atlas.size[0]:
        atlas.paste(strip.crop((w - 1, 0, w, h)), (x + w, y))
    if y > 0:
        atlas.paste(strip.crop((0, 0, w, 1)), (x, y - 1))
    if y + h < atlas.size[1]:
        atlas.paste(strip.crop((0, h - 1, w, h)), (x, y + h))


def _shelf_pack_pages(items: List[Tuple[str, Image.Image]], max_dim: int = MAX_PAGE) -> Tuple[List[Image.Image], Dict[str, dict]]:
    """Shelf-pack strips into as few <= 2048x2048 atlas pages as possible."""
    # Sort tallest first for tight packing
    sorted_items = sorted(items, key=lambda kv: (-kv[1].size[1], -kv[1].size[0]))
    pages_data: List[dict] = []
    meta: Dict[str, dict] = {}

    for key, im in sorted_items:
        w, h = im.size
        if w + PAD * 2 > max_dim or h + PAD * 2 > max_dim:
            raise ValueError(f"Strip {key} ({w}x{h}) exceeds max atlas dim {max_dim}")
        placed = False
        for pi, pg in enumerate(pages_data):
            x, y, row_h = pg["x"], pg["y"], pg["row_h"]
            if x + w + PAD * 2 > max_dim:
                x = PAD
                y += row_h + PAD * 2
                row_h = 0
            if y + h + PAD * 2 <= max_dim:
                pg["items"].append((key, im, x, y))
                pg["x"] = x + w + PAD * 2
                pg["y"] = y
                pg["row_h"] = max(row_h, h)
                pg["max_w"] = max(pg["max_w"], x + w + PAD)
                pg["max_h"] = max(pg["max_h"], y + h + PAD)
                meta[key] = {"page": pi, "x": x, "y": y, "w": w, "h": h}
                placed = True
                break
        if not placed:
            pg = {
                "x": PAD + w + PAD * 2,
                "y": PAD,
                "row_h": h,
                "max_w": PAD + w + PAD,
                "max_h": PAD + h + PAD,
                "items": [(key, im, PAD, PAD)],
            }
            pi = len(pages_data)
            pages_data.append(pg)
            meta[key] = {"page": pi, "x": PAD, "y": PAD, "w": w, "h": h}

    pages: List[Image.Image] = []
    for pg in pages_data:
        pw = min(max_dim, pg["max_w"] + PAD)
        ph = min(max_dim, pg["max_h"] + PAD)
        canvas = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        for key, im, x, y in pg["items"]:
            _paste_with_extrude(canvas, im, x, y)
        pages.append(canvas)
    return pages, meta


def _strip_from_frames(frames: List[Image.Image]) -> Image.Image:
    cw, ch = frames[0].size
    strip = Image.new("RGBA", (cw * len(frames), ch), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        strip.paste(fr, (i * cw, 0))
    return strip


def _to_grayscale_tintable(im: Image.Image) -> Image.Image:
    arr = np.array(im).astype(np.float32)
    lum = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    # Lift midtones gently while keeping dark outlines crisp
    lum = np.where(lum > 48.0, np.clip(lum * 1.18 + 26.0, 0, 255), lum)
    out = arr.copy()
    out[:, :, 0] = lum
    out[:, :, 1] = lum
    out[:, :, 2] = lum
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: python tools/pack_v154_arena.py <extracted_new_assets_dir>")
        return 1
    ext = Path(sys.argv[1])
    if not ext.exists():
        print(f"ERROR: staging dir not found: {ext}")
        return 1
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    # Clean old v154 outputs if re-running
    for old in OUT_DIR.glob("v154_*.png"):
        old.unlink()
    for old in OUT_DIR.glob("v154_*.json"):
        old.unlink()

    # --- 1. Pack 10 new fighters + spirit_wisp summon ---
    fighter_defs = [
        ("fire_knight", {
            "idle": _load_frames_from_dir(ext / "Elementals_fire_knight_FREE_v1.1/Elementals_fire_knight_FREE_v1.1/png/fire_knight/01_idle", 6),
            "run": _load_frames_from_dir(ext / "Elementals_fire_knight_FREE_v1.1/Elementals_fire_knight_FREE_v1.1/png/fire_knight/02_run", 6),
            "attack1": _load_frames_from_dir(ext / "Elementals_fire_knight_FREE_v1.1/Elementals_fire_knight_FREE_v1.1/png/fire_knight/05_1_atk", 7),
            "attack2": _load_frames_from_dir(ext / "Elementals_fire_knight_FREE_v1.1/Elementals_fire_knight_FREE_v1.1/png/fire_knight/08_sp_atk", 8),
            "hit": _load_frames_from_dir(ext / "Elementals_fire_knight_FREE_v1.1/Elementals_fire_knight_FREE_v1.1/png/fire_knight/10_take_hit", 4),
            "death": _load_frames_from_dir(ext / "Elementals_fire_knight_FREE_v1.1/Elementals_fire_knight_FREE_v1.1/png/fire_knight/11_death", 7),
        }, {"idle": 8, "run": 11, "attack1": 13, "attack2": 13, "hit": 10, "death": 9}),

        ("ground_monk", {
            "idle": _load_frames_from_dir(ext / "Elementals_ground_monk_FREE_v1.3.1/Elementals_ground_monk_FREE_v1.3/png/idle", 6),
            "run": _load_frames_from_dir(ext / "Elementals_ground_monk_FREE_v1.3.1/Elementals_ground_monk_FREE_v1.3/png/run", 6),
            "attack1": _load_frames_from_dir(ext / "Elementals_ground_monk_FREE_v1.3.1/Elementals_ground_monk_FREE_v1.3/png/1_atk", 6),
            "attack2": _load_frames_from_dir(ext / "Elementals_ground_monk_FREE_v1.3.1/Elementals_ground_monk_FREE_v1.3/png/2_atk", 7),
            "hit": _load_frames_from_dir(ext / "Elementals_ground_monk_FREE_v1.3.1/Elementals_ground_monk_FREE_v1.3/png/take_hit", 4),
            "death": _load_frames_from_dir(ext / "Elementals_ground_monk_FREE_v1.3.1/Elementals_ground_monk_FREE_v1.3/png/death", 7),
        }, {"idle": 8, "run": 11, "attack1": 12, "attack2": 13, "hit": 10, "death": 9}),

        ("water_priestess", {
            "idle": _load_frames_from_dir(ext / "Elementals_water_priestess_FREE_v1.1/Elementals_water_priestess_FREE_v1.1/png/01_idle", 6),
            "run": _load_frames_from_dir(ext / "Elementals_water_priestess_FREE_v1.1/Elementals_water_priestess_FREE_v1.1/png/02_walk", 6),
            "attack1": _load_frames_from_dir(ext / "Elementals_water_priestess_FREE_v1.1/Elementals_water_priestess_FREE_v1.1/png/07_1_atk", 6),
            "attack2": _load_frames_from_dir(ext / "Elementals_water_priestess_FREE_v1.1/Elementals_water_priestess_FREE_v1.1/png/11_heal", 7),
            "hit": _load_frames_from_dir(ext / "Elementals_water_priestess_FREE_v1.1/Elementals_water_priestess_FREE_v1.1/png/13_take_hit", 4),
            "death": _load_frames_from_dir(ext / "Elementals_water_priestess_FREE_v1.1/Elementals_water_priestess_FREE_v1.1/png/14_death", 7),
        }, {"idle": 8, "run": 10, "attack1": 12, "attack2": 12, "hit": 10, "death": 9}),

        ("wind_hashashin", {
            "idle": _load_frames_from_dir(ext / "elementals_wind_hashashin_FREE_v1.1/elementals_wind_hashashin_FREE_v1.1/PNG/idle", 6),
            "run": _load_frames_from_dir(ext / "elementals_wind_hashashin_FREE_v1.1/elementals_wind_hashashin_FREE_v1.1/PNG/run", 6),
            "attack1": _load_frames_from_dir(ext / "elementals_wind_hashashin_FREE_v1.1/elementals_wind_hashashin_FREE_v1.1/PNG/1_atk", 6),
            "attack2": _load_frames_from_dir(ext / "elementals_wind_hashashin_FREE_v1.1/elementals_wind_hashashin_FREE_v1.1/PNG/2_atk", 7),
            "hit": _load_frames_from_dir(ext / "elementals_wind_hashashin_FREE_v1.1/elementals_wind_hashashin_FREE_v1.1/PNG/take_hit", 4),
            "death": _load_frames_from_dir(ext / "elementals_wind_hashashin_FREE_v1.1/elementals_wind_hashashin_FREE_v1.1/PNG/death", 7),
        }, {"idle": 9, "run": 12, "attack1": 14, "attack2": 14, "hit": 10, "death": 10}),

        ("metal_bladekeeper", {
            "idle": _load_frames_from_dir(ext / "Elementals_metal_bladekeeper_FREE_v1.1/Elementals_metal_bladekeeper_FREE_v1.1/PNG animations/01_idle", 6),
            "run": _load_frames_from_dir(ext / "Elementals_metal_bladekeeper_FREE_v1.1/Elementals_metal_bladekeeper_FREE_v1.1/PNG animations/02_run", 6),
            "attack1": _load_frames_from_dir(ext / "Elementals_metal_bladekeeper_FREE_v1.1/Elementals_metal_bladekeeper_FREE_v1.1/PNG animations/07_1_atk", 6),
            "attack2": _load_frames_from_dir(ext / "Elementals_metal_bladekeeper_FREE_v1.1/Elementals_metal_bladekeeper_FREE_v1.1/PNG animations/06_trap_cast", 7),
            "hit": _load_frames_from_dir(ext / "Elementals_metal_bladekeeper_FREE_v1.1/Elementals_metal_bladekeeper_FREE_v1.1/PNG animations/12_take_hit", 4),
            "death": _load_frames_from_dir(ext / "Elementals_metal_bladekeeper_FREE_v1.1/Elementals_metal_bladekeeper_FREE_v1.1/PNG animations/13_death", 7),
        }, {"idle": 8, "run": 11, "attack1": 13, "attack2": 12, "hit": 10, "death": 9}),

        ("crystal_mauler", {
            "idle": _load_frames_from_dir(ext / "Elementals_Crystal_Mauler_Free_v1.0/Elementals_Crystal_Mauler_Free_v1.0/animations/PNG/idle", 6),
            "run": _load_frames_from_dir(ext / "Elementals_Crystal_Mauler_Free_v1.0/Elementals_Crystal_Mauler_Free_v1.0/animations/PNG/run", 6),
            "attack1": _load_frames_from_dir(ext / "Elementals_Crystal_Mauler_Free_v1.0/Elementals_Crystal_Mauler_Free_v1.0/animations/PNG/1_atk", 6),
            "attack2": _load_frames_from_dir(ext / "Elementals_Crystal_Mauler_Free_v1.0/Elementals_Crystal_Mauler_Free_v1.0/animations/PNG/sp_atk", 8),
            "hit": _load_frames_from_dir(ext / "Elementals_Crystal_Mauler_Free_v1.0/Elementals_Crystal_Mauler_Free_v1.0/animations/PNG/take_hit", 4),
            "death": _load_frames_from_dir(ext / "Elementals_Crystal_Mauler_Free_v1.0/Elementals_Crystal_Mauler_Free_v1.0/animations/PNG/death", 7),
        }, {"idle": 7, "run": 9, "attack1": 11, "attack2": 12, "hit": 10, "death": 8}),

        ("leaf_ranger", {
            "idle": _load_frames_from_dir(ext / "Elementals_Leaf_ranger_Free_v1.0/Elementals_Leaf_ranger_Free_v1.0/animations/PNG/idle", 6),
            "run": _load_frames_from_dir(ext / "Elementals_Leaf_ranger_Free_v1.0/Elementals_Leaf_ranger_Free_v1.0/animations/PNG/run", 6),
            "attack1": _load_frames_from_dir(ext / "Elementals_Leaf_ranger_Free_v1.0/Elementals_Leaf_ranger_Free_v1.0/animations/PNG/1_atk", 6),
            "attack2": _load_frames_from_dir(ext / "Elementals_Leaf_ranger_Free_v1.0/Elementals_Leaf_ranger_Free_v1.0/animations/PNG/sp_atk", 7),
            "hit": _load_frames_from_dir(ext / "Elementals_Leaf_ranger_Free_v1.0/Elementals_Leaf_ranger_Free_v1.0/animations/PNG/take_hit", 4),
            "death": _load_frames_from_dir(ext / "Elementals_Leaf_ranger_Free_v1.0/Elementals_Leaf_ranger_Free_v1.0/animations/PNG/death", 7),
        }, {"idle": 8, "run": 11, "attack1": 13, "attack2": 12, "hit": 10, "death": 9}),

        ("cthulu", {
            "idle": _load_frames_from_dir(ext / "free_cthulu_v1/free_cthulu/animations/PNG/idle", 6),
            "run": _load_frames_from_dir(ext / "free_cthulu_v1/free_cthulu/animations/PNG/walk", 6),
            "attack1": _load_frames_from_dir(ext / "free_cthulu_v1/free_cthulu/animations/PNG/1atk", 6),
            "attack2": _load_frames_from_dir(ext / "free_cthulu_v1/free_cthulu/animations/PNG/2atk", 7),
            "hit": _load_frames_from_dir(ext / "free_cthulu_v1/free_cthulu/animations/PNG/hurt", 4),
            "death": _load_frames_from_dir(ext / "free_cthulu_v1/free_cthulu/animations/PNG/death", 7),
        }, {"idle": 7, "run": 8, "attack1": 10, "attack2": 11, "hit": 9, "death": 8}),

        ("mecha_golem", {
            "idle": _load_grid_frames(ext / "Mecha-stone Golem 0.1/Mecha-stone Golem 0.1/PNG sheet/Character_sheet.png", 100, 100, [(0, c) for c in range(4)], 4),
            "run": _load_grid_frames(ext / "Mecha-stone Golem 0.1/Mecha-stone Golem 0.1/PNG sheet/Character_sheet.png", 100, 100, [(1, c) for c in range(8)], 6),
            "attack1": _load_grid_frames(ext / "Mecha-stone Golem 0.1/Mecha-stone Golem 0.1/PNG sheet/Character_sheet.png", 100, 100, [(4, c) for c in range(7)], 6),
            "attack2": _load_grid_frames(ext / "Mecha-stone Golem 0.1/Mecha-stone Golem 0.1/PNG sheet/Character_sheet.png", 100, 100, [(5, c) for c in range(7)], 7),
            "hit": _load_grid_frames(ext / "Mecha-stone Golem 0.1/Mecha-stone Golem 0.1/PNG sheet/Character_sheet.png", 100, 100, [(3, c) for c in range(4)], 4),
            "death": _load_grid_frames(ext / "Mecha-stone Golem 0.1/Mecha-stone Golem 0.1/PNG sheet/Character_sheet.png", 100, 100, [(7, c) for c in range(10)], 7),
        }, {"idle": 6, "run": 8, "attack1": 10, "attack2": 10, "hit": 9, "death": 8}),

        ("undead_exec", {
            "idle": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/idle.png", 100, 100, [(0, c) for c in range(4)], 4),
            "run": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/idle2.png", 100, 100, [(0, c) for c in range(4)] + [(1, c) for c in range(4)], 6),
            "attack1": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/attacking.png", 100, 100, [(0, c) for c in range(6)], 6),
            "attack2": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/summon.png", 100, 100, [(0, c) for c in range(4)] + [(1, 0)], 5),
            "hit": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/idle.png", 100, 100, [(0, 1), (0, 2)], 2),
            "death": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/death.png", 100, 100, [(0, c) for c in range(10)] + [(1, c) for c in range(8)], 7),
        }, {"idle": 6, "run": 8, "attack1": 11, "attack2": 10, "hit": 10, "death": 8}),

        ("spirit_wisp", {
            "idle": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/summonIdle.png", 50, 50, [(0, c) for c in range(4)], 4),
            "run": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/summonIdle.png", 50, 50, [(0, c) for c in range(4)], 4),
            "attack1": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/summonIdle.png", 50, 50, [(0, c) for c in range(4)], 4),
            "hit": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/summonAppear.png", 50, 50, [(0, c) for c in range(3)], 3),
            "death": _load_grid_frames(ext / "Undead executioner/Undead executioner puppet/png/summonDeath.png", 50, 50, [(0, c) for c in range(3)], 3),
        }, {"idle": 8, "run": 10, "attack1": 10, "hit": 10, "death": 9}),
    ]

    strips_to_pack: List[Tuple[str, Image.Image]] = []
    fighters_meta: Dict[str, dict] = {}
    for fid, clips, fps_map in fighter_defs:
        max_w, max_h = (152, 104) if fid in ("cthulu", "mecha_golem", "undead_exec") else (120, 80)
        norm_clips, cw, ch, port, fpm = _normalize_fighter(fid, clips, fps_map, max_w=max_w, max_h=max_h)
        f_entry = {
            "cell_w": cw,
            "cell_h": ch,
            "foot_x": cw // 2,
            "foot_y": ch - 2,
            "clips": {},
            "portrait_key": f"{fid}_portrait",
        }
        strips_to_pack.append((f"{fid}_portrait", port))
        for cname, flist in norm_clips.items():
            skey = f"{fid}_{cname}"
            strip = _strip_from_frames(flist)
            strips_to_pack.append((skey, strip))
            f_entry["clips"][cname] = {
                "key": skey,
                "frames": len(flist),
                "fps": fpm.get(cname, 10),
            }
        fighters_meta[fid] = f_entry

    pages, strip_rects = _shelf_pack_pages(strips_to_pack, MAX_PAGE)
    page_files: List[str] = []
    for pi, pg_im in enumerate(pages):
        fname = f"v154_fighters_{pi}.png"
        pg_im.save(OUT_DIR / fname, optimize=True)
        sz = (OUT_DIR / fname).stat().st_size
        page_files.append(fname)
        print(f"PACKED {fname}: {pg_im.size[0]}x{pg_im.size[1]} ({sz / 1024:.1f} KB)")

    out_json = {
        "pages": page_files,
        "page_sizes": [list(p.size) for p in pages],
        "rects": strip_rects,
        "fighters": fighters_meta,
    }
    (OUT_DIR / "v154_fighters.json").write_text(json.dumps(out_json, indent=2), encoding="utf-8")

    # --- 2. Pack animated banners, heraldic crests & fortress wing props ---
    bp_items: List[Tuple[str, Image.Image]] = []
    bp_clips: Dict[str, dict] = {}
    fc_dir = ext / "flying-colors-free-sample/flying-colors-free-sample/animated"
    for idx, fn in enumerate(["flag_001_strip.png", "flag_002_strip.png", "flag_003_strip.png", "flag_004_strip.png", "flag_005_strip.png", "flag_006_strip.png"]):
        im = Image.open(fc_dir / fn).convert("RGBA")
        key = f"flag_{idx}"
        bp_items.append((key, im))
        bp_clips[key] = {"frames": im.size[0] // 32, "cw": 32, "ch": 32, "fps": 11}
        if idx == 0:
            # Neutral tintable grayscale waving banner strip for ANY empire color!
            bp_items.append(("flag_tintable", _to_grayscale_tintable(im)))
            bp_clips["flag_tintable"] = {"frames": im.size[0] // 32, "cw": 32, "ch": 32, "fps": 11}
        if idx == 2:
            bp_items.append(("swallowtail_tintable", _to_grayscale_tintable(im)))
            bp_clips["swallowtail_tintable"] = {"frames": im.size[0] // 32, "cw": 32, "ch": 32, "fps": 11}

    # 6 original procedural heraldic crests (28x28) — zero third-party Armorial files
    import regen_procedural_crests
    crest_keys: List[str] = []
    for ci in range(6):
        ck = f"crest_{ci}"
        bp_items.append((ck, regen_procedural_crests._make_crest(ci)))
        crest_keys.append(ck)

    # Fortress wing props (torch, camp_fire, chest)
    ft_dir = ext / "Free-Medieval-Fortress-Top-Down-Pixel-Minigame-Kit/Tileset"
    for key, fname, cw, ch, fps in [
        ("wing_torch", "Torch.png", 16, 16, 9),
        ("wing_fire", "Fire.png", 32, 32, 10),
        ("wing_chest", "Chest.png", 32, 32, 6),
    ]:
        pim = Image.open(ft_dir / fname).convert("RGBA")
        bp_items.append((key, pim))
        bp_clips[key] = {"frames": max(1, pim.size[0] // cw), "cw": cw, "ch": ch, "fps": fps}

    bp_pages, bp_rects = _shelf_pack_pages(bp_items, 1024)
    bp_im = bp_pages[0]
    bp_name = "v154_banners_props.png"
    bp_im.save(OUT_DIR / bp_name, optimize=True)
    print(f"PACKED {bp_name}: {bp_im.size[0]}x{bp_im.size[1]} ({(OUT_DIR / bp_name).stat().st_size / 1024:.1f} KB)")
    (OUT_DIR / "v154_banners_props.json").write_text(
        json.dumps({
            "size": list(bp_im.size),
            "rects": bp_rects,
            "clips": bp_clips,
            "crests": crest_keys,
        }, indent=2),
        encoding="utf-8",
    )
    print(f"SUCCESS: {len(fighters_meta)} fighters + {len(bp_items)} banner/crest/prop items packed!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
