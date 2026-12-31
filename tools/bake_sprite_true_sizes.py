#!/usr/bin/env python3
"""Offline All-Direction True-Size Sprite Geometry Analyzer & Baker for Living Realms.

Measures:
  - ALL 63 active Arena fighters across v15_arena, v154_fighters, and reworked_fighters
    (core_body, 4-way idle/clip overhangs, anatomical head_y/foot_y/cx/torso_y,
     stance_w, 4-way attack_reach, per-clip foot offsets across all live clips).
  - ALL World assets: standalone buildings, v153_village_atlas (33 entries),
    all animated races/enemies/wildlife/farm sheets, rpg_npcs median cell,
    trees, rocks + v153_rocks_strip (22 entries), props, ruins, ocean, wonders, v15_macro.

Merges optional declarative overrides from assets/data/sprite_size_overrides.json and outputs:
  - assets/data/sprite_true_sizes.json  (runtime data, auto-included in APK via *.json filter)
  - Optional proof sheets (--proof-dir <path>):
      true_size_fighters_63.png
      true_size_world_hierarchy.png
"""
from __future__ import annotations

import argparse
import json
import math
import re
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
ASSETS = REPO_ROOT / "assets"
V15_DIR = ASSETS / "v15_arena"
KB_DIR = ASSETS / "arena_kitbash"
OVERRIDES_PATH = ASSETS / "data" / "sprite_size_overrides.json"
OUT_JSON_PATH = ASSETS / "data" / "sprite_true_sizes.json"
GP_PATH = REPO_ROOT / "src" / "autoload" / "GameProportions.gd"
DEFAULT_PROOF_DIR = Path(
    r"C:\Users\Neian\.gemini\antigravity\brain\31995d07-cced-4210-9a9a-c4dccaef61ac\scratch"
)

TIER_SPECS: dict[str, dict[str, float]] = {
    "swarm":    {"min_h": 26.0, "target_h": 28.0, "max_h": 30.0, "crystal_r": 3.0, "ring_min": 9.0,  "ring_max": 13.0},
    "small":    {"min_h": 34.0, "target_h": 36.0, "max_h": 38.0, "crystal_r": 3.6, "ring_min": 10.0, "ring_max": 15.0},
    "medium":   {"min_h": 44.0, "target_h": 46.0, "max_h": 48.0, "crystal_r": 4.2, "ring_min": 11.0, "ring_max": 17.0},
    "large":    {"min_h": 56.0, "target_h": 59.0, "max_h": 62.0, "crystal_r": 5.0, "ring_min": 15.0, "ring_max": 21.0},
    "colossus": {"min_h": 66.0, "target_h": 70.0, "max_h": 74.0, "crystal_r": 5.8, "ring_min": 19.0, "ring_max": 24.0},
}

WORLD_CLASS_SPECS: dict[str, dict[str, float]] = {
    "critter_tiny":  {"target_h": 10.0, "max_w": 16.0},
    "animal_small":  {"target_h": 12.5, "max_w": 20.0},
    "animal_med":    {"target_h": 15.5, "max_w": 24.0},
    "animal_large":  {"target_h": 17.5, "max_w": 28.0},
    "npc_citizen":   {"target_h": 15.0, "max_w": 18.0},
    "npc_soldier":   {"target_h": 17.5, "max_w": 22.0},
    "npc_hero":      {"target_h": 19.5, "max_w": 26.0},
    "npc_boss_sm":   {"target_h": 23.0, "max_w": 32.0},
    "npc_boss_md":   {"target_h": 26.0, "max_w": 36.0},
    "npc_boss_lg":   {"target_h": 29.0, "max_w": 42.0},
    "decor_tiny":    {"target_h": 11.0, "max_w": 18.0},
    "decor_med":     {"target_h": 18.0, "max_w": 28.0},
    "rock":          {"target_h": 21.0, "max_w": 32.0},
    "tree_std":      {"target_h": 40.0, "max_w": 46.0},
    "tree_great":    {"target_h": 54.0, "max_w": 62.0},
    "prop_small":    {"target_h": 18.0, "max_w": 28.0},
    "prop_med":      {"target_h": 26.0, "max_w": 38.0},
    "prop_tall":     {"target_h": 36.0, "max_w": 42.0},
    "ruin_sm":       {"target_h": 36.0, "max_w": 48.0},
    "ruin_med":      {"target_h": 48.0, "max_w": 60.0},
    "ruin_lg":       {"target_h": 60.0, "max_w": 72.0},
    "bld_hut":       {"target_h": 48.0, "max_w": 62.0},
    "bld_ruin":      {"target_h": 48.0, "max_w": 62.0},
    "bld_house":     {"target_h": 54.0, "max_w": 68.0},
    "bld_workshop":  {"target_h": 58.0, "max_w": 72.0},
    "bld_dock":      {"target_h": 50.0, "max_w": 70.0},
    "bld_manor":     {"target_h": 62.0, "max_w": 78.0},
    "bld_tower":     {"target_h": 72.0, "max_w": 62.0},
    "bld_keep":      {"target_h": 82.0, "max_w": 98.0},
    "bld_cathedral": {"target_h": 88.0, "max_w": 96.0},
    "wonder":        {"target_h": 104.0, "max_w": 112.0},
    "shipwreck":     {"target_h": 30.0, "max_w": 64.0},
    "ocean_flat":    {"target_h": 20.0, "max_w": 32.0},
    "ocean_tall":    {"target_h": 40.0, "max_w": 48.0},
    "boat":          {"target_h": 26.0, "max_w": 48.0},
    "volcano":       {"target_h": 116.0, "max_w": 136.0},
}

WORLD_ARENA_TIER_H: dict[str, float] = {
    "swarm": 13.0,
    "small": 15.5,
    "medium": 17.5,
    "large": 21.5,
    "colossus": 26.0,
}

# Fighters whose non-humanoid body shape (wide wings / floating / flat chest) should use gentler wing trimming
NON_HUMANOID_WIDE = {"slime", "mimic", "bat", "spirit_wisp", "cthulu", "mecha_golem", "magma_obsidian_giant", "mountain_stone_giant", "defense_fortress"}

# ------------------------------------------------------------------------------
# Morphological & Connected-Component Helpers (pure NumPy)
# ------------------------------------------------------------------------------

def r1(v: float) -> float:
    return round(float(v), 1)


def bbox_mask(mask: np.ndarray) -> tuple[int, int, int, int] | None:
    ys, xs = np.where(mask)
    if xs.size == 0:
        return None
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)


def _run_length_open_1d(mask: np.ndarray, min_run: int, axis: int) -> np.ndarray:
    """Keep only contiguous True runs of length >= min_run along `axis` (1=row/horiz, 0=col/vert)."""
    if min_run <= 1:
        return mask.copy()
    arr = mask if axis == 1 else mask.T
    out = np.zeros_like(arr, dtype=bool)
    h, w = arr.shape
    for r in range(h):
        row = arr[r]
        if not row.any():
            continue
        start = -1
        for c in range(w + 1):
            val = bool(row[c]) if c < w else False
            if val and start < 0:
                start = c
            elif not val and start >= 0:
                if c - start >= min_run:
                    out[r, start:c] = True
                start = -1
    return out if axis == 1 else out.T


def morph_erode_3x3(mask: np.ndarray) -> np.ndarray:
    p = np.pad(mask, 1, mode="constant", constant_values=False)
    return (
        p[:-2, :-2] & p[:-2, 1:-1] & p[:-2, 2:]
        & p[1:-1, :-2] & p[1:-1, 1:-1] & p[1:-1, 2:]
        & p[2:, :-2] & p[2:, 1:-1] & p[2:, 2:]
    )


def morph_dilate_3x3(mask: np.ndarray) -> np.ndarray:
    p = np.pad(mask, 1, mode="constant", constant_values=False)
    return (
        p[:-2, :-2] | p[:-2, 1:-1] | p[:-2, 2:]
        | p[1:-1, :-2] | p[1:-1, 1:-1] | p[1:-1, 2:]
        | p[2:, :-2] | p[2:, 1:-1] | p[2:, 2:]
    )


def largest_component(mask: np.ndarray) -> np.ndarray:
    """Return boolean mask of the largest 8-connected component (pure NumPy BFS)."""
    h, w = mask.shape
    ys, xs = np.where(mask)
    if xs.size == 0:
        return mask
    visited = np.zeros_like(mask, dtype=bool)
    best_pixels: list[tuple[int, int]] = []
    # Quick scan in row-major order over active pixels
    for sy, sx in zip(ys.tolist(), xs.tolist()):
        if visited[sy, sx]:
            continue
        stack = [(sy, sx)]
        visited[sy, sx] = True
        comp: list[tuple[int, int]] = []
        while stack:
            cy, cx = stack.pop()
            comp.append((cy, cx))
            y0 = 0 if cy == 0 else cy - 1
            y1 = h if cy + 2 > h else cy + 2
            x0 = 0 if cx == 0 else cx - 1
            x1 = w if cx + 2 > w else cx + 2
            for ny in range(y0, y1):
                for nx in range(x0, x1):
                    if mask[ny, nx] and not visited[ny, nx]:
                        visited[ny, nx] = True
                        stack.append((ny, nx))
        if len(comp) > len(best_pixels):
            best_pixels = comp
    out = np.zeros_like(mask, dtype=bool)
    for py, px in best_pixels:
        out[py, px] = True
    return out


def longest_run_row(row: np.ndarray) -> tuple[int, int, int]:
    """Return (length, x0, x1) of longest contiguous True run in 1D bool array."""
    best_len = 0
    bx0, bx1 = 0, 0
    start = -1
    w = row.shape[0]
    for x in range(w + 1):
        v = bool(row[x]) if x < w else False
        if v and start < 0:
            start = x
        elif not v and start >= 0:
            ln = x - start
            if ln > best_len:
                best_len = ln
                bx0, bx1 = start, x
            start = -1
    return best_len, bx0, bx1


def parse_gp_defaults() -> dict[str, dict[str, Any]]:
    """Read tier, hover_y, is_ranged from existing GameProportions.gd."""
    out: dict[str, dict[str, Any]] = {}
    txt = GP_PATH.read_text(encoding="utf-8")
    for m in re.finditer(
        r'"([a-z0-9_]+)":\s*\[\s*([0-9.]+),\s*([0-9.]+),\s*([0-9.]+),\s*([0-9.]+),\s*([0-9.]+),\s*(true|false),\s*"(\w+)"\s*\]',
        txt,
    ):
        out[m.group(1)] = {
            "cx": float(m.group(2)),
            "foot_y": float(m.group(3)),
            "vis_w": float(m.group(4)),
            "vis_h": float(m.group(5)),
            "hover_y": float(m.group(6)),
            "is_ranged": m.group(7) == "true",
            "tier": m.group(8),
        }
    return out


def extract_frames(strip: Image.Image, n_frames: int) -> list[Image.Image]:
    sw, sh = strip.size
    n = max(1, int(n_frames))
    fw = sw // n
    if fw <= 0:
        return [strip.convert("RGBA")]
    return [strip.crop((i * fw, 0, (i + 1) * fw, sh)).convert("RGBA") for i in range(n)]


# ------------------------------------------------------------------------------
# Arena Fighter All-Direction Core Body Analyzer
# ------------------------------------------------------------------------------

def segment_fighter_core(fid: str, idle0: Image.Image, tier: str) -> dict[str, Any]:
    arr = np.array(idle0.convert("RGBA"))
    h, w = arr.shape[:2]
    alpha = arr[:, :, 3]
    raw_b = bbox_mask(alpha >= 120) or bbox_mask(alpha >= 40) or (0, 0, w, h)
    solid = alpha >= 160
    if int(solid.sum()) < 20:
        solid = alpha >= 64
    if int(solid.sum()) == 0:
        return {
            "raw_idle": [0, 0, w, h],
            "core_body": [0, 0, w, h],
            "cx": w * 0.5,
            "foot_y": float(h),
            "head_y": 0.0,
            "stance_w": float(w),
            "idle_im": idle0,
        }

    # Stage 2: Morphological opening strips thin spear shafts, upright blades, bowstrings, halos & detached spells
    min_h_run = 3 if tier != "swarm" else 2
    min_v_run = 3 if tier != "swarm" else 2
    h_open = _run_length_open_1d(solid, min_h_run, axis=1)
    v_open = _run_length_open_1d(solid, min_v_run, axis=0)
    thick = h_open & v_open
    if int(thick.sum()) < max(24, int(solid.sum() * 0.25)):
        thick = h_open | v_open
    if int(thick.sum()) < 16:
        thick = solid.copy()

    # Keep primary connected mass (eliminates floating spell clouds/orbs detached from the body)
    core_mask = largest_component(thick)
    cm_b = bbox_mask(core_mask) or raw_b

    # Stage 3: Anatomical torso spine & wing/spear separation
    cm_h = cm_b[3] - cm_b[1]
    cm_w = cm_b[2] - cm_b[0]
    row_runs = np.zeros(h, dtype=int)
    row_cx = np.zeros(h, dtype=float)
    row_x0 = np.zeros(h, dtype=int)
    row_x1 = np.zeros(h, dtype=int)
    for y in range(cm_b[1], cm_b[3]):
        ln, rx0, rx1 = longest_run_row(core_mask[y])
        row_runs[y] = ln
        row_x0[y] = rx0
        row_x1[y] = rx1
        row_cx[y] = (rx0 + rx1) * 0.5

    # Hip/torso anchor band (35%..78% down the primary component) gives rock-steady spine X
    band_y0 = cm_b[1] + int(round(cm_h * 0.35))
    band_y1 = cm_b[1] + int(round(cm_h * 0.78))
    band_ys = [y for y in range(band_y0, min(h, band_y1 + 1)) if row_runs[y] >= 4]
    if band_ys:
        weights = np.array([row_runs[y] for y in band_ys], dtype=float)
        cxs = np.array([row_cx[y] for y in band_ys], dtype=float)
        # Weighted median X of torso band
        order = np.argsort(cxs)
        csum = np.cumsum(weights[order])
        spine_cx = float(cxs[order[np.searchsorted(csum, csum[-1] * 0.5)]])
        torso_w = float(np.percentile(weights, 70))
    else:
        spine_cx = (cm_b[0] + cm_b[2]) * 0.5
        torso_w = float(cm_w)

    # Also detect if solid mass around spine_cx is narrower than wings (e.g. valkyries, demon_fighter, spearman)
    if fid in NON_HUMANOID_WIDE:
        # For slimes, bats, wisps, golems, cthulu: keep full main thick silhouette width, only trim thin edge wisps
        body_x0 = cm_b[0]
        body_x1 = cm_b[2]
        head_y = cm_b[1]
        foot_y = cm_b[3]
        # Bat wings spread wide up top; keep true body torso/head core vertically
        if fid == "bat":
            # Measure dense central body band excluding thin upper wing tips
            sc_i = int(round(spine_cx))
            half_b = max(6, int(round(cm_w * 0.28)))
            sub = core_mask[:, max(0, sc_i - half_b):min(w, sc_i + half_b + 1)]
            sb = bbox_mask(sub)
            if sb is not None:
                head_y = sb[1]
                foot_y = sb[3]
    else:
        # Humanoid / bipedal / armored fighters: separate raised wings, overhead magic, horizontal spears & capes!
        # Find central spine X-window around torso center
        sc_x0 = max(0, int(round(spine_cx - max(5.0, torso_w * 0.36))))
        sc_x1 = min(w, int(round(spine_cx + max(5.0, torso_w * 0.36))))

        # Find actual head crown `head_y` by walking upward from the torso midpoint along the central spine column!
        # This cleanly skips:
        #   - floating overhead magic orbs/flames separated by a gap or narrow neck (evil_wizard_2)
        #   - twin raised wings with a central valley above the head (fallen_valkyrie, solar_valkyrie)
        #   - thin 1-3px upright spears/swords/plumes above the helmet (solar_valkyrie, imperial_war_general, hero_knight_1)
        mid_torso_y = min(h - 1, max(0, band_y0))
        min_head_cols = max(4, min(7, int(round(torso_w * 0.24))))
        # Special guard: inspect central column mask width using raw thick core_mask
        head_y = cm_b[1]
        # Build per-row solid count inside central spine window (for head crown detection)
        spine_win_cnt = np.zeros(h, dtype=int)
        spine_win_run = np.zeros(h, dtype=int)
        for y in range(raw_b[1], raw_b[3]):
            ln_s, _, _ = longest_run_row(core_mask[y, sc_x0:sc_x1])
            spine_win_cnt[y] = int(core_mask[y, sc_x0:sc_x1].sum())
            spine_win_run[y] = ln_s

        # Anchor inside guaranteed solid chest/torso row near mid_torso_y
        chest_y = mid_torso_y
        for dy in range(0, cm_h):
            if mid_torso_y + dy < cm_b[3] and spine_win_cnt[mid_torso_y + dy] >= min_head_cols:
                chest_y = mid_torso_y + dy
                break
            if mid_torso_y - dy >= cm_b[1] and spine_win_cnt[mid_torso_y - dy] >= min_head_cols:
                chest_y = mid_torso_y - dy
                break

        # Walk UP from chest_y to find top of the contiguous head/helmet block!
        # Allow a narrow 1-row neck pinch (>= 2px) ONLY if above it there is a solid head block (>= min_head_cols wide for >= 3 rows).
        cur_y = chest_y
        gap = 0
        while cur_y > cm_b[1]:
            ny = cur_y - 1
            if spine_win_run[ny] >= min_head_cols:
                cur_y = ny
                gap = 0
            elif spine_win_cnt[ny] >= 2 and gap < 3:
                # Peek above up to 9 rows for a genuine head block (handles slender necks, rejects spear tips!)
                above_solid_rows = 0
                for pk in range(1, 10):
                    py = ny - pk
                    if py >= cm_b[1] and spine_win_run[py] >= min_head_cols:
                        above_solid_rows += 1
                if above_solid_rows >= 3:
                    cur_y = ny
                    gap += 1
                else:
                    break
            else:
                break
        head_y = cur_y

        # Trim stray 1-2px upper crown tip if very wide gap -> otherwise include 1px helmet edge if solid
        if head_y > raw_b[1] and int(solid[head_y - 1, sc_x0:sc_x1].sum()) >= max(4, min_head_cols):
            head_y -= 1

        # Compute foot_y strictly inside leg X-band (widen for splayed stances like hero_knight_1,
        # while still ignoring thin 1-2px diagonal spear butts dangling outside boots!)
        leg_half_w = max(14.0, torso_w * 1.05)
        leg_x0 = max(raw_b[0], int(round(spine_cx - leg_half_w)))
        leg_x1 = min(raw_b[2], int(round(spine_cx + leg_half_w)))
        foot_y = cm_b[3]
        for y in range(min(h - 1, raw_b[3] - 1), max(head_y, 0), -1):
            # Look for legs/boots: either >= 3px in thick mask, or >= 5 solid boot pixels across stance
            srow = solid[y, leg_x0:leg_x1]
            trow = core_mask[y, leg_x0:leg_x1]
            if int(trow.sum()) >= 3 or int(srow.sum()) >= 5:
                foot_y = y + 1
                break
        # Include exact 1px boot sole directly under detected leg columns if missing
        while foot_y < raw_b[3] and int(solid[foot_y, leg_x0:leg_x1].sum()) >= 4:
            foot_y += 1

        # Now compute anatomical core body width within [head_y..foot_y] using dense contiguous span around spine_cx
        # so long horizontal spears (spearman_gladiator) or sweeping capes don't double core_w!
        body_x0 = int(round(spine_cx))
        body_x1 = int(round(spine_cx)) + 1
        max_body_half = max(9.0, torso_w * 0.72 + 2.0)
        bx_lo = max(raw_b[0], int(round(spine_cx - max_body_half)))
        bx_hi = min(raw_b[2], int(round(spine_cx + max_body_half)))
        sub_body = core_mask[head_y:foot_y, bx_lo:bx_hi]
        sxs = np.where(sub_body.any(axis=0))[0]
        if sxs.size:
            body_x0 = bx_lo + int(sxs.min())
            body_x1 = bx_lo + int(sxs.max()) + 1
        else:
            body_x0, body_x1 = cm_b[0], cm_b[2]

    # Guard against degenerate boxes
    body_x0 = max(0, min(w - 2, int(body_x0)))
    body_x1 = max(body_x0 + 2, min(w, int(body_x1)))
    head_y = max(0, min(h - 2, int(head_y)))
    foot_y = max(head_y + 4, min(h, int(foot_y)))

    core_h = foot_y - head_y
    core_w = body_x1 - body_x0

    # Stance width measured from solid pixels in bottom 22% of [head_y..foot_y] inside core X band
    st_y0 = max(head_y, foot_y - max(4, int(round(core_h * 0.22))))
    st_band = solid[st_y0:foot_y, body_x0:body_x1]
    st_xs = np.where(st_band.any(axis=0))[0]
    if st_xs.size:
        stance_w = float(st_xs.max() - st_xs.min() + 1)
    else:
        stance_w = float(core_w) * 0.75
    # Prefer weighted foot center X for ground anchor stability!
    if st_xs.size:
        leg_cols = st_band.sum(axis=0).astype(float)
        st_cx = body_x0 + float(np.sum(np.arange(leg_cols.size) * leg_cols) / max(1.0, float(leg_cols.sum())))
    else:
        st_cx = (body_x0 + body_x1) * 0.5

    return {
        "raw_idle": [raw_b[0], raw_b[1], raw_b[2] - raw_b[0], raw_b[3] - raw_b[1]],
        "core_body": [body_x0, head_y, core_w, core_h],
        "cx": r1(st_cx),
        "foot_y": r1(foot_y),
        "head_y": r1(head_y),
        "stance_w": r1(stance_w),
    }


def load_all_fighters() -> list[dict[str, Any]]:
    fighters: list[dict[str, Any]] = []
    # 1. v15_arena (21)
    m15 = json.loads((V15_DIR / "manifest.json").read_text(encoding="utf-8"))
    for fid, info in sorted(m15.items()):
        clips: dict[str, list[Image.Image]] = {}
        for cname, cinfo in info.get("clips", {}).items():
            fp = V15_DIR / cinfo["file"]
            if fp.exists():
                im = Image.open(fp).convert("RGBA")
                clips[cname] = extract_frames(im, int(cinfo.get("frames", 1)))
        fighters.append({"id": fid, "src": "v15", "clips": clips})

    # 2. v154_fighters (11)
    m4 = json.loads((KB_DIR / "v154_fighters.json").read_text(encoding="utf-8"))
    pgs4 = [Image.open(KB_DIR / p).convert("RGBA") for p in m4["pages"]]
    for fid, info in sorted(m4["fighters"].items()):
        clips = {}
        for cname, cinfo in info.get("clips", {}).items():
            r = m4["rects"].get(cinfo["key"])
            if not r:
                continue
            st = pgs4[int(r["page"])].crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"]))
            clips[cname] = extract_frames(st, int(cinfo.get("frames", 1)))
        fighters.append({"id": fid, "src": "v154", "clips": clips})

    # 3. reworked_fighters (31)
    mr = json.loads((KB_DIR / "reworked_fighters.json").read_text(encoding="utf-8"))
    pgsr = [Image.open(KB_DIR / p).convert("RGBA") for p in mr["pages"]]
    for fid, info in sorted(mr["fighters"].items()):
        clips = {}
        for cname, cinfo in info.get("clips", {}).items():
            r = mr["rects"].get(cinfo["key"])
            if not r:
                continue
            st = pgsr[int(r["page"])].crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"]))
            clips[cname] = extract_frames(st, int(cinfo.get("frames", 1)))
        fighters.append({"id": fid, "src": "rew", "clips": clips})

    return fighters


def analyze_fighter(f: dict[str, Any], gp_def: dict[str, dict[str, Any]], ov: dict[str, Any]) -> tuple[dict[str, Any], Image.Image]:
    fid = f["id"]
    clips: dict[str, list[Image.Image]] = f["clips"]
    idle0 = clips["idle"][0] if "idle" in clips and clips["idle"] else next(iter(clips.values()))[0]
    cw, ch = idle0.size

    gd = gp_def.get(fid, {})
    tier = str(ov.get("tier", gd.get("tier", "medium")))
    hover_y = float(ov.get("hover_y", gd.get("hover_y", 0.0)))
    is_ranged = bool(ov.get("is_ranged", gd.get("is_ranged", False)))

    seg = segment_fighter_core(fid, idle0, tier)
    raw_idle = seg["raw_idle"]  # [x, y, w, h]
    core_body = seg["core_body"]  # [x, y, w, h]
    cx = float(seg["cx"])
    foot_y = float(seg["foot_y"])
    head_y = float(seg["head_y"])
    stance_w = float(seg["stance_w"])

    # Apply explicit declarative overrides cleanly
    if "core_body" in ov:
        cb = [int(v) for v in ov["core_body"]]
        core_body = cb
        head_y = float(cb[1])
        foot_y = float(cb[1] + cb[3])
        cx = float(cb[0] + cb[2] * 0.5)
    if "head_y" in ov:
        head_y = float(ov["head_y"])
        core_body[1] = int(round(head_y))
        core_body[3] = max(4, int(round(foot_y - head_y)))
    if "foot_y" in ov:
        foot_y = float(ov["foot_y"])
        core_body[3] = max(4, int(round(foot_y - core_body[1])))
    if "cx" in ov:
        cx = float(ov["cx"])
    if "stance_w" in ov:
        stance_w = float(ov["stance_w"])

    bx0, by0, bw, bh = core_body
    bx1, by1 = bx0 + bw, by0 + bh
    rx0, ry0, rw, rh = raw_idle
    rx1, ry1 = rx0 + rw, ry0 + rh

    overhang_idle = {
        "l": r1(max(0, bx0 - rx0)),
        "r": r1(max(0, rx1 - bx1)),
        "t": r1(max(0, by0 - ry0)),
        "b": r1(max(0, ry1 - by1)),
    }

    # Stage 4: Scan all live clips for full overhang extents, directional attack reach & foot drift
    ux0, uy0, ux1, uy1 = rx0, ry0, rx1, ry1
    reach_front = 0.0
    reach_back = 0.0
    reach_up = 0.0
    reach_down = 0.0
    clip_foot_off: dict[str, float] = {}
    live_clips = ("idle", "run", "attack1", "attack2", "special", "guard", "dash", "hit")
    # Reference idle frame 0 raw bottom (for consistent relative foot offset comparison across clips!)
    idle_arr = np.array(idle0)
    idle_raw_b180 = bbox_mask(idle_arr[:, :, 3] >= 180)
    ref_raw_fy = float(idle_raw_b180[3]) if idle_raw_b180 else foot_y

    for cname in live_clips:
        flist = clips.get(cname)
        if not flist:
            continue
        deltas: list[float] = []
        for fr in flist:
            farr = np.array(fr)
            b100 = bbox_mask(farr[:, :, 3] >= 100)
            if b100 is not None:
                ux0 = min(ux0, b100[0])
                uy0 = min(uy0, b100[1])
                ux1 = max(ux1, b100[2])
                uy1 = max(uy1, b100[3])
            b180 = bbox_mask(farr[:, :, 3] >= 180)
            if b180 is not None:
                deltas.append(float(b180[3]) - ref_raw_fy)
            if cname in ("attack1", "attack2", "special"):
                b120 = bbox_mask(farr[:, :, 3] >= 120)
                if b120 is not None:
                    reach_front = max(reach_front, float(b120[2]) - cx)
                    reach_back = max(reach_back, cx - float(b120[0]))
                    reach_up = max(reach_up, foot_y - float(b120[1]))
                    reach_down = max(reach_down, float(b120[3]) - foot_y)
        if cname != "idle" and deltas:
            med_d = float(np.median(deltas))
            # Only emit offset when genuine shift exists (>= 1.5px), ignore jumps > 18px (airborne leaps)
            if 1.5 <= abs(med_d) <= 18.0:
                clip_foot_off[cname] = r1(med_d)

    overhang_clips = {
        "l": r1(max(0, bx0 - ux0)),
        "r": r1(max(0, ux1 - bx1)),
        "t": r1(max(0, by0 - uy0)),
        "b": r1(max(0, uy1 - by1)),
    }

    entry: dict[str, Any] = {
        "tier": tier,
        "cell": [cw, ch],
        "raw_idle": [rx0, ry0, rw, rh],
        "core_body": [bx0, by0, bw, bh],
        "overhang_idle": overhang_idle,
        "overhang_clips": overhang_clips,
        "anchor": {
            "cx": r1(cx),
            "foot_y": r1(foot_y),
            "head_y": r1(head_y),
            "torso_y": r1((head_y + foot_y) * 0.5),
        },
        "stance_w": r1(stance_w),
        "attack_reach": {
            "front": r1(reach_front),
            "back": r1(reach_back),
            "up": r1(reach_up),
            "down": r1(reach_down),
        },
        "hover_y": r1(hover_y),
        "is_ranged": is_ranged,
        "clip_foot_off": clip_foot_off,
        "scale_bias": float(ov.get("scale_bias", 1.0)),
        "max_env_w": float(ov.get("max_env_w", 0.0)),
        "max_env_h": float(ov.get("max_env_h", 0.0)),
    }
    return entry, idle0


# ------------------------------------------------------------------------------
# World Asset Classifier & True-Size Analyzer
# ------------------------------------------------------------------------------

def classify_building(name: str) -> str:
    n = name.lower()
    if any(k in n for k in ("_keep", "_citadel", "_great_tree", "_warhall", "_spore_hive", "town_hall", "castle")):
        return "bld_keep"
    if any(k in n for k in ("_cathedral", "church", "_blood_spire", "_clocktower", "clock_tower", "_belfry", "_observatory", "_pagoda", "temple")):
        return "bld_cathedral"
    if any(k in n for k in ("watchtower", "_canopy_tower", "_palisade_tower", "_bastion", "_windmill", "_lantern_gate", "_mycel_gate", "_chitin_spire")):
        return "bld_tower"
    if any(k in n for k in ("_manor", "mansion", "noble_house", "tavern", "_hall", "_market", "_bazaar", "_conservatory", "_foundry", "_longhouse", "school_house", "_mausoleum", "guild", "inn")):
        return "bld_manor"
    if any(k in n for k in ("blacksmith", "bakery", "workshop", "smelter", "forge", "butcher", "glassmaker", "bookbinder", "watchmaker", "cheese", "perfumer", "storage", "guard_house", "armory", "mill", "brewery", "alchem", "tailor", "carpenter", "potter", "tanner", "jewel", "stable", "barracks", "florist", "library")):
        return "bld_workshop"
    if any(k in n for k in ("dock", "harbor", "pier")):
        return "bld_dock"
    if any(k in n for k in ("ruin", "abandoned")):
        return "bld_ruin"
    if any(k in n for k in ("hut", "cottage", "tent", "lodge", "shack", "nest", "shrine", "teahouse", "adobe", "_pit", "dome", "beekeeper")):
        return "bld_hut"
    return "bld_house"


def classify_tree(name: str) -> str:
    n = name.lower()
    if "volcano" in n:
        return "volcano"
    if any(k in n for k in ("mega_tree", "ow_summer_tall", "ow_summer_broad", "ow_summer_lush", "obsidian_spire", "canyon_spire")):
        return "tree_great"
    if "volcano_vent" in n or "stump" in n or "bones" in n or "pustules" in n:
        return "prop_small"
    return "tree_std"


def classify_prop(name: str) -> str:
    n = name.lower()
    if any(k in n for k in ("flower", "tall_grass", "lily_pad", "pebbles", "shells", "starfish", "snow_clump", "ash_cinder", "sprout", "dry_grass", "ow_flowers", "ow_pebbles")):
        return "decor_tiny"
    if any(k in n for k in ("tent", "lantern", "statue_knight", "signpost")):
        return "prop_tall"
    if any(k in n for k in ("bush", "fern", "reeds", "mossy_boulder", "fallen_log", "driftwood", "dry_shrub", "tumbleweed", "cactus", "frozen_shrub", "glow_shrooms", "berry_bush", "wheat", "scarecrow", "hay", "fence")):
        return "decor_med"
    return "prop_med"


def classify_ocean(name: str) -> str:
    n = name.lower()
    if "shipwreck" in n:
        return "shipwreck"
    if "boat" in n:
        return "boat"
    if any(k in n for k in ("mermaid_house", "dragon_bones", "statue")):
        return "ocean_tall"
    return "ocean_flat"


def classify_ruin(name: str) -> str:
    n = name.lower()
    if n.endswith("_1.png"):
        return "ruin_lg"
    if n.endswith("_2.png"):
        return "ruin_med"
    if any(k in n for k in ("arch", "statue_marble")):
        return "ruin_med"
    return "ruin_sm"


def measure_world_frame(
    im: Image.Image, cls_id: str, ov: dict[str, Any], is_entity: bool = False
) -> dict[str, Any]:
    arr = np.array(im.convert("RGBA"))
    h, w = arr.shape[:2]
    alpha = arr[:, :, 3]
    vis_b = bbox_mask(alpha >= 64) or bbox_mask(alpha >= 16) or (0, 0, w, h)
    vx0, vy0, vx1, vy1 = vis_b
    vw = vx1 - vx0
    vh = vy1 - vy0

    # For entities (citizens/soldiers/animals), strip 1-pixel stray halos if solid exists
    solid = alpha >= 160
    if int(solid.sum()) < 8:
        solid = alpha >= 64
    core_b = bbox_mask(solid) or vis_b
    cx0, cy0, cx1, cy1 = core_b
    cw_core = cx1 - cx0
    ch_core = cy1 - cy0

    # Ground contact anchor: bottom of solid pixels, X centered on bottom 28% footprint!
    bot_y0 = max(cy0, cy1 - max(3, int(round(ch_core * 0.28))))
    bot_band = solid[bot_y0:cy1, cx0:cx1]
    bxs = np.where(bot_band.any(axis=0))[0]
    if bxs.size:
        fp_w = float(bxs.max() - bxs.min() + 1)
        col_w = bot_band.sum(axis=0).astype(float)
        anc_x = cx0 + float(np.sum(np.arange(col_w.size) * col_w) / max(1.0, float(col_w.sum())))
    else:
        fp_w = float(cw_core) * 0.80
        anc_x = (cx0 + cx1) * 0.5
    # Keep building horizontal anchor close to structure center unless severely asymmetric
    if cls_id.startswith("bld_"):
        anc_x = (cx0 + cx1) * 0.5
    anc_y = float(cy1 if is_entity else vy1)
    top_y = float(cy0 if is_entity else vy0)

    cls_final = str(ov.get("class", cls_id))
    scale_bias = float(ov.get("scale_bias", 1.0))

    return {
        "cell": [w, h],
        "vis": [vx0, vy0, vw, vh],
        "core": [cx0, cy0, cw_core, ch_core],
        "pad": {"l": vx0, "r": w - vx1, "t": vy0, "b": h - vy1},
        "anchor": {"x": r1(anc_x), "y": r1(anc_y), "top_y": r1(top_y)},
        "footprint_w": r1(fp_w),
        "class": cls_final,
        "scale_bias": scale_bias,
    }


def collect_world_assets(world_ov: dict[str, Any]) -> tuple[dict[str, dict[str, Any]], dict[str, Image.Image]]:
    out: dict[str, dict[str, Any]] = {}
    samples: dict[str, Image.Image] = {}

    def add_entry(key: str, im: Image.Image, cls_id: str, is_entity: bool = False) -> None:
        out[key] = measure_world_frame(im, cls_id, world_ov.get(key, {}), is_entity=is_entity)
        samples[key] = im

    # 1. Standalone buildings
    for p in sorted((ASSETS / "buildings").glob("*.png")):
        if p.name == "v153_village_atlas.png" or p.name.startswith("v170_civ_buildings_"):
            continue
        im = Image.open(p).convert("RGBA")
        add_entry(f"buildings/{p.name}", im, classify_building(p.name))

    # 1b. v170 12-Civilization buildings atlas (84 structures)
    v170_bj = ASSETS / "buildings" / "v170_civ_buildings.json"
    if v170_bj.exists():
        bj = json.loads(v170_bj.read_text(encoding="utf-8"))
        bpages = [Image.open(ASSETS / "buildings" / pn).convert("RGBA") for pn in bj.get("pages", [])]
        for k, r in sorted(bj.get("entries", {}).items()):
            pg = bpages[int(r.get("page", 0))]
            crop = pg.crop((int(r["x"]), int(r["y"]), int(r["x"]) + int(r["w"]), int(r["y"]) + int(r["h"])))
            add_entry(f"v170_bld/{k}", crop, str(r.get("class", classify_building(k))))

    # 1c. v170 world props/naval/bridges/wonders/trees atlas
    v170_wj = ASSETS / "world" / "v170_world_props.json"
    v170_wp = ASSETS / "world" / "v170_world_props.png"
    if v170_wj.exists() and v170_wp.exists():
        wj = json.loads(v170_wj.read_text(encoding="utf-8"))
        wim = Image.open(v170_wp).convert("RGBA")
        for k, r in sorted(wj.get("entries", {}).items()):
            crop = wim.crop((int(r["x"]), int(r["y"]), int(r["x"]) + int(r["w"]), int(r["y"]) + int(r["h"])))
            add_entry(f"v170_prop/{k}", crop, str(r.get("class", "prop_med")))

    # 2. v153_village_atlas (33 entries)
    vj_path = ASSETS / "buildings" / "v153_village_atlas.json"
    vp_path = ASSETS / "buildings" / "v153_village_atlas.png"
    if vj_path.exists() and vp_path.exists():
        vj = json.loads(vj_path.read_text(encoding="utf-8"))
        vim = Image.open(vp_path).convert("RGBA")
        for k, r in sorted(vj.get("entries", {}).items()):
            crop = vim.crop((int(r["x"]), int(r["y"]), int(r["x"]) + int(r["w"]), int(r["y"]) + int(r["h"])))
            cls_id = classify_building(k)
            add_entry(f"v153_bld/{k}", crop, cls_id)

    # 3. Animated races, enemies, wildlife, farm animals (exact cell sizes from AssetAtlas._load_animations!)
    anim_specs: list[tuple[str, str, int, int, str]] = []
    # Leaders (32x32)
    for i in range(4):
        anim_specs.append((f"races/leader_r{i}", f"races/leader_r{i}.png", 32, 32, "npc_hero"))
    # Champions & swordsmen (64x64)
    for i in range(4):
        anim_specs.append((f"races/champ_r{i}", f"races/champ_r{i}_idle.png", 64, 64, "npc_soldier"))
    for cv in ("champ_chaos", "champ_dawn"):
        anim_specs.append((f"races/{cv}", f"races/{cv}_idle.png", 64, 64, "npc_soldier"))
    for i in range(1, 4):
        anim_specs.append((f"races/sw{i}", f"races/swordsman_lvl{i}_idle.png", 64, 64, "npc_soldier"))
    # Cultists (32x32)
    for i in range(2, 7):
        anim_specs.append((f"races/cult{i}", f"races/cultist{i}_idle.png", 32, 32, "npc_citizen"))
    for cv in ("cult_blight", "cult_ember"):
        anim_specs.append((f"races/{cv}", f"races/{cv}_idle.png", 32, 32, "npc_citizen"))
    # Orcs (64x64)
    for i in range(1, 4):
        anim_specs.append((f"races/orc{i}", f"races/orc{i}_idle.png", 64, 64, "npc_hero" if i == 3 else "npc_soldier"))
    for ov_n in ("orc_blood", "orc_ash"):
        anim_specs.append((f"races/{ov_n}", f"races/{ov_n}_idle.png", 64, 64, "npc_soldier"))
    # Vampires (64x64)
    for i in range(1, 4):
        anim_specs.append((f"races/vamp{i}", f"races/vamp{i}_idle.png", 64, 64, "npc_hero" if i == 3 else "npc_soldier"))
    for vv in ("vamp_gold", "vamp_frost"):
        anim_specs.append((f"races/{vv}", f"races/{vv}_idle.png", 64, 64, "npc_soldier"))
    # Slimes (64x64)
    for i in range(1, 4):
        anim_specs.append((f"enemies/slime{i}", f"enemies/slime{i}_idle.png", 64, 64, "npc_citizen" if i == 1 else "animal_large"))
    for sv in ("slime_magma", "slime_void"):
        anim_specs.append((f"enemies/{sv}", f"enemies/{sv}_idle.png", 64, 64, "animal_large"))
    # Hakon (56x56)
    for hk in ("hakon", "hakon_ember"):
        anim_specs.append((f"races/{hk}", f"races/{hk}_idle.png", 56, 56, "npc_hero"))
    # A2 regiments (64x64)
    for a2 in (
        "a2_vanguard_gold", "a2_vanguard_iron", "a2_vanguard_blood", "a2_vanguard_void",
        "a2_armored_sylvan", "a2_armored_iron", "a2_armored_crimson",
        "a2_rifle_ash", "a2_rifle_gold", "a2_classic_scout", "a2_classic_blight",
    ):
        anim_specs.append((f"races/{a2}", f"races/{a2}_idle.png", 64, 64, "npc_soldier"))
    # Dressed citizens (64x64)
    for fam in ("hum", "syl", "irn"):
        for ci in range(6):
            anim_specs.append((f"races/cit_{fam}_{ci}", f"races/cit_{fam}_{ci}_idle.png", 64, 64, "npc_citizen"))
    # Mutants & bosses
    for mid, msz, mcls in (
        ("spore_boar", 32, "animal_large"),
        ("stalker_jaguar", 32, "animal_large"),
        ("acid_spitter", 64, "npc_boss_sm"),
        ("armored_ape", 64, "npc_boss_md"),
        ("apex_alpha", 64, "npc_boss_lg"),
    ):
        anim_specs.append((f"enemies/{mid}", f"enemies/v10_{mid}_idle.png", msz, msz, mcls))
    # Wildlife (32x32)
    for wid, wcls in (
        ("boar", "animal_med"), ("ember_boar", "animal_med"),
        ("deer", "animal_med"), ("white_elk", "animal_med"), ("golden_deer", "animal_med"),
        ("fox", "animal_small"), ("arctic_fox", "animal_small"), ("desert_fox", "animal_small"),
        ("hare", "critter_tiny"), ("snow_hare", "critter_tiny"),
        ("grouse", "critter_tiny"), ("sand_grouse", "critter_tiny"), ("raven_grouse", "critter_tiny"),
    ):
        anim_specs.append((f"animals/{wid}", f"animals/v10_{wid}_idle.png", 32, 32, wcls))
    # Farm animals
    for fid_m, frel, fsz, fcls in (
        ("farm_bull", "farm/bull.png", 64, "animal_large"),
        ("farm_calf", "farm/calf.png", 64, "animal_med"),
        ("farm_sheep", "farm/sheep.png", 32, "animal_small"),
        ("farm_lamb", "farm/lamb.png", 32, "animal_small"),
        ("farm_piglet", "farm/piglet.png", 32, "animal_small"),
        ("farm_rooster", "farm/rooster.png", 32, "critter_tiny"),
        ("farm_turkey", "farm/turkey.png", 32, "animal_small"),
        ("farm_chick", "farm/chick.png", 16, "critter_tiny"),
    ):
        anim_specs.append((f"farm/{fid_m}", frel, fsz, fsz, fcls))

    for key, rel, cw, ch, cls_id in anim_specs:
        fp = ASSETS / rel
        if fp.exists():
            im = Image.open(fp).convert("RGBA").crop((0, 0, cw, ch))
            add_entry(key, im, cls_id, is_entity=True)

    # rpg_npcs median representative (cell 0,0)
    npc_p = ASSETS / "npcs" / "rpg_npcs.png"
    if npc_p.exists():
        npc_im = Image.open(npc_p).convert("RGBA").crop((0, 0, 32, 32))
        add_entry("npcs/rpg_npcs", npc_im, "npc_citizen", is_entity=True)

    # 4. Trees
    for p in sorted((ASSETS / "trees").glob("*.png")):
        add_entry(f"trees/{p.name}", Image.open(p).convert("RGBA"), classify_tree(p.name))

    # 5. Rocks (standalone rock1..8 big/med matching AssetAtlas._rock_cache indices 0..15 + v153 16..37)
    r_idx = 0
    for idx in range(1, 9):
        for tag in ("big", "med"):
            rp = ASSETS / "rocks" / f"rock{idx}_{tag}.png"
            if rp.exists():
                im = Image.open(rp).convert("RGBA")
                add_entry(f"rocks/{rp.name}", im, "rock")
                add_entry(f"rock_idx/{r_idx}", im, "rock")
                r_idx += 1
    rj_path = ASSETS / "rocks" / "v153_rocks_strip.json"
    rp_strip = ASSETS / "rocks" / "v153_rocks_strip.png"
    if rj_path.exists() and rp_strip.exists():
        rj = json.loads(rj_path.read_text(encoding="utf-8"))
        rim = Image.open(rp_strip).convert("RGBA")
        for red in rj.get("entries", []):
            crop = rim.crop((int(red["x"]), int(red["y"]), int(red["x"]) + int(red["w"]), int(red["y"]) + int(red["h"])))
            add_entry(f"rock_idx/{r_idx}", crop, "rock")
            r_idx += 1

    # 6. Props
    for p in sorted((ASSETS / "props").glob("*.png")):
        add_entry(f"props/{p.name}", Image.open(p).convert("RGBA"), classify_prop(p.name))

    # 7. Ruins
    for p in sorted((ASSETS / "ruins").glob("*.png")):
        add_entry(f"ruins/{p.name}", Image.open(p).convert("RGBA"), classify_ruin(p.name))

    # 8. Ocean
    for p in sorted((ASSETS / "ocean").glob("*.png")):
        add_entry(f"ocean/{p.name}", Image.open(p).convert("RGBA"), classify_ocean(p.name))

    # 9. Wonders (frame 0 of strip)
    wonder_specs = [
        ("cursed_tree1", "cursed_tree1_strip.png", 104, 128),
        ("cursed_tree2", "cursed_tree2_strip.png", 80, 96),
        ("cursed_tree3", "cursed_tree3_strip.png", 64, 64),
        ("throne_lord1", "throne_lord1_strip.png", 80, 112),
        ("throne_lord2", "throne_lord2_strip.png", 96, 112),
        ("throne_lord3", "throne_lord3_strip.png", 48, 80),
    ]
    for wkey, wfile, fw, fh in wonder_specs:
        wp = ASSETS / "wonders" / wfile
        if wp.exists():
            im = Image.open(wp).convert("RGBA").crop((0, 0, fw, fh))
            add_entry(f"wonders/{wkey}", im, "wonder")

    # 10. v15_macro (dogs frame 0, autumn tree frame 0, tree_sep_0..9)
    for p in sorted((ASSETS / "v15_macro").glob("*.png")):
        im = Image.open(p).convert("RGBA")
        key = p.stem
        if key.startswith("dog_"):
            fh = im.height
            add_entry(f"v15_macro/{key}", im.crop((0, 0, min(im.width, fh), fh)), "animal_small", is_entity=True)
        elif key == "tree_autumn_strip":
            fh = im.height
            add_entry(f"v15_macro/{key}", im.crop((0, 0, min(im.width, fh), fh)), "tree_std")
        elif key.startswith("tree_sep_"):
            add_entry(f"v15_macro/{key}", im, "tree_std")

    # 11. FX cats & birds (frame 0)
    cat_p = ASSETS / "fx" / "cat_strip.png"
    if cat_p.exists():
        add_entry("fx/cat", Image.open(cat_p).convert("RGBA").crop((0, 0, 24, 24)), "critter_tiny", is_entity=True)

    return out, samples


# ------------------------------------------------------------------------------
# Visual Proof Sheet Generators (EXACT mirror of GameProportions math!)
# ------------------------------------------------------------------------------

def _compute_fighter_draw_metrics(entry: dict[str, Any]) -> dict[str, float]:
    tier = entry["tier"]
    ts = TIER_SPECS[tier]
    cb = entry["core_body"]
    ri = entry["raw_idle"]
    core_w, core_h = max(6.0, float(cb[2])), max(8.0, float(cb[3]))
    raw_w, raw_h = max(6.0, float(ri[2])), max(8.0, float(ri[3]))
    anc = entry["anchor"]
    sc = (ts["target_h"] * float(entry.get("scale_bias", 1.0))) / core_h
    max_ew = float(entry.get("max_env_w", 0.0))
    max_eh = float(entry.get("max_env_h", 0.0))
    env_h_cap = max_eh if max_eh > 0.0 else 145.0
    env_w_cap = max_ew if max_ew > 0.0 else 165.0
    sc_cap = sc
    if raw_h * sc > env_h_cap:
        sc_cap = min(sc_cap, env_h_cap / raw_h)
    if raw_w * sc > env_w_cap:
        sc_cap = min(sc_cap, env_w_cap / raw_w)
    min_sc = ts["min_h"] / core_h
    sc = max(min_sc, sc_cap) if sc_cap < sc else sc
    ren_h = core_h * sc
    ren_w = core_w * sc
    gr_r = max(ts["ring_min"], min(ts["ring_max"], float(entry["stance_w"]) * sc * 0.56))
    gap = 7.0 + (1.5 if tier == "colossus" else (0.0 if tier == "medium" else (-1.0 if tier == "swarm" else 0.5)))
    head_above_foot = max(ren_h, (float(anc["foot_y"]) - float(anc["head_y"])) * sc)
    cry_off = head_above_foot + float(entry["hover_y"]) + gap + ts["crystal_r"]
    return {
        "sc": sc,
        "ren_w": ren_w,
        "ren_h": ren_h,
        "gr_r": gr_r,
        "cry_off": cry_off,
        "cry_r": ts["crystal_r"],
    }


def _compute_world_draw_scale(entry: dict[str, Any]) -> float:
    cs = WORLD_CLASS_SPECS.get(entry["class"], {"target_h": 24.0, "max_w": 40.0})
    cb = entry["core"]
    vis = entry["vis"]
    ch = max(4.0, float(cb[3] if entry["class"].startswith(("npc_", "animal_", "critter_")) else vis[3]))
    vw = max(4.0, float(vis[2]))
    vh = max(4.0, float(vis[3]))
    sc = (cs["target_h"] * float(entry.get("scale_bias", 1.0))) / ch
    if vw * sc > cs["max_w"]:
        sc = min(sc, cs["max_w"] / vw)
    # Soft height cap 1.18x target_h
    if vh * sc > cs["target_h"] * 1.18:
        sc = min(sc, (cs["target_h"] * 1.18) / vh)
    return max(0.16, min(2.4, sc))


def render_fighters_proof(fighters_json: dict[str, dict[str, Any]], fighter_imgs: dict[str, Image.Image], out_path: Path) -> None:
    tier_order = {"swarm": 0, "small": 1, "medium": 2, "large": 3, "colossus": 4}
    ordered = sorted(fighters_json.keys(), key=lambda k: (tier_order.get(fighters_json[k]["tier"], 2), k))
    sv = 2.0
    per_row = 9
    cw_card, ch_card = 230, 278
    pad = 24
    rows = (len(ordered) + per_row - 1) // per_row
    canvas = Image.new("RGBA", (pad * 2 + per_row * cw_card, pad * 2 + 72 + rows * ch_card), (18, 15, 12, 255))
    draw = ImageDraw.Draw(canvas)
    try:
        fh = ImageFont.truetype("arial.ttf", 24)
        fl = ImageFont.truetype("arial.ttf", 12)
        fs = ImageFont.truetype("arial.ttf", 10)
    except Exception:
        fh = fl = fs = ImageFont.load_default()

    draw.text((pad, 14), f"Living Realms — ALL {len(ordered)} Arena Fighters True-Size Core-Body Proof (2x Logical Scale)", fill=(248, 219, 133, 255), font=fh)
    lx = pad
    for col, txt in [
        ((0, 225, 255, 255), "core_body"),
        ((255, 180, 50, 255), "raw_idle overhang"),
        ((255, 235, 80, 255), "head_y"),
        ((255, 80, 220, 255), "overhead crystal"),
        ((120, 235, 120, 255), "baseline"),
    ]:
        draw.rectangle([lx, 50, lx + 10, 60], fill=col)
        draw.text((lx + 14, 48), txt, fill=(225, 215, 198, 255), font=fl)
        lx += 160

    tcols = {"swarm": (160, 120, 240, 255), "small": (90, 200, 140, 255), "medium": (235, 185, 80, 255), "large": (240, 120, 70, 255), "colossus": (235, 70, 70, 255)}

    for idx, fid in enumerate(ordered):
        e = fighters_json[fid]
        m = _compute_fighter_draw_metrics(e)
        r_i, c_i = divmod(idx, per_row)
        ox = pad + c_i * cw_card
        oy = pad + 72 + r_i * ch_card
        base_y = oy + 206
        cx_slot = ox + cw_card // 2

        draw.rectangle([ox + 4, oy + 4, ox + cw_card - 4, oy + ch_card - 4], fill=(28, 23, 19, 255), outline=(66, 54, 40, 255))
        draw.rectangle([ox + 6, oy + 6, ox + cw_card - 6, oy + 10], fill=tcols.get(e["tier"], (220, 180, 80, 255)))
        draw.line([ox + 8, base_y, ox + cw_card - 8, base_y], fill=(120, 235, 120, 180), width=1)

        im = fighter_imgs[fid]
        sc_tot = m["sc"] * sv
        nw, nh = max(1, int(round(im.width * sc_tot))), max(1, int(round(im.height * sc_tot)))
        sp = im.resize((nw, nh), Image.Resampling.NEAREST)
        anc = e["anchor"]
        px = int(round(cx_slot - float(anc["cx"]) * sc_tot))
        py = int(round(base_y - float(e["hover_y"]) * sv - float(anc["foot_y"]) * sc_tot))
        canvas.alpha_composite(sp, (px, py))

        # Ground ring
        gr = m["gr_r"] * sv
        draw.ellipse([cx_slot - gr, base_y - gr * 0.36, cx_slot + gr, base_y + gr * 0.36], outline=(255, 140, 50, 220), width=2)

        # Raw idle overhang box (amber)
        ri = e["raw_idle"]
        draw.rectangle([px + ri[0] * sc_tot, py + ri[1] * sc_tot, px + (ri[0] + ri[2]) * sc_tot, py + (ri[1] + ri[3]) * sc_tot], outline=(255, 180, 50, 150), width=1)

        # Core body box (cyan)
        cb = e["core_body"]
        bx0, by0 = px + cb[0] * sc_tot, py + cb[1] * sc_tot
        bx1, by1 = px + (cb[0] + cb[2]) * sc_tot, py + (cb[1] + cb[3]) * sc_tot
        draw.rectangle([bx0, by0, bx1, by1], outline=(0, 225, 255, 235), width=1)

        # Head line (yellow)
        hy = py + float(anc["head_y"]) * sc_tot
        draw.line([bx0 - 10, hy, bx1 + 10, hy], fill=(255, 235, 80, 240), width=1)

        # Crystal center (magenta diamond)
        cry_y = base_y - m["cry_off"] * sv
        cr = m["cry_r"] * sv
        draw.polygon([(cx_slot, cry_y - cr), (cx_slot + cr * 0.8, cry_y), (cx_slot, cry_y + cr), (cx_slot - cr * 0.8, cry_y)], fill=(255, 80, 220, 235), outline=(255, 255, 255, 220))

        # Text
        draw.text((ox + 10, oy + 216), fid, fill=(246, 236, 212, 255), font=fl)
        draw.text((ox + 10, oy + 233), f"{e['tier']} | core {cb[2]}x{cb[3]} | raw {ri[2]}x{ri[3]}", fill=(196, 182, 158, 255), font=fs)
        draw.text((ox + 10, oy + 247), f"sc={m['sc']:.2f} ren_h={m['ren_h']:.1f} oh_t={int(e['overhang_idle']['t'])} oh_r={int(e['overhang_idle']['r'])}", fill=(162, 224, 178, 255), font=fs)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)
    print(f"WROTE {out_path} ({canvas.size[0]}x{canvas.size[1]})")


def render_world_hierarchy_proof(
    world_json: dict[str, dict[str, Any]],
    world_imgs: dict[str, Image.Image],
    fighters_json: dict[str, dict[str, Any]],
    fighter_imgs: dict[str, Image.Image],
    out_path: Path,
) -> None:
    lineup: list[tuple[str, str, Image.Image, dict[str, Any], float, bool]] = []

    def push_world(label: str, key: str) -> None:
        if key not in world_json:
            return
        e = world_json[key]
        sc = _compute_world_draw_scale(e)
        lineup.append((label, e["class"], world_imgs[key], e, sc, False))

    def push_arena_in_world(label: str, fid: str, is_king: bool = False, is_boss: bool = False) -> None:
        if fid not in fighters_json:
            return
        e = fighters_json[fid]
        tgt = WORLD_ARENA_TIER_H[e["tier"]]
        if is_king:
            tgt *= 1.12
        if is_boss:
            tgt *= 1.18
        sc = max(0.22, min(1.35, tgt / max(8.0, float(e["core_body"][3]))))
        lineup.append((label, f"wa:{e['tier']}", fighter_imgs[fid], e, sc, True))

    push_world("chick", "farm/farm_chick")
    push_world("cat", "fx/cat")
    push_world("dog", "v15_macro/dog_golden")
    push_world("sheep", "farm/farm_sheep")
    push_world("deer", "animals/deer")
    push_world("bull", "farm/farm_bull")
    push_world("cit_hum", "races/cit_hum_0")
    push_world("rpg_npc", "npcs/rpg_npcs")
    push_world("soldier", "races/a2_vanguard_gold")
    push_world("orc1", "races/orc1")
    push_world("hakon", "races/hakon")
    push_arena_in_world("w_sol_valk", "solar_valkyrie")
    push_arena_in_world("w_fal_valk", "fallen_valkyrie")
    push_arena_in_world("w_knight", "hero_knight_1")
    push_arena_in_world("w_king", "medieval_king_1", is_king=True)
    push_arena_in_world("w_golem", "mecha_golem", is_boss=True)
    push_world("apex", "enemies/apex_alpha")
    push_world("rock1", "v170_prop/prop_mossy_boulder")
    push_world("oak", "v170_prop/tree_oak")
    push_world("palm", "v170_prop/tree_palm")
    push_world("hut", "v170_bld/v170_syl_leaf_hut")
    push_world("house", "v170_bld/v170_hum_market")
    push_world("workshop", "v170_bld/v170_irn_foundry")
    push_world("manor", "v170_bld/v170_hum_manor")
    push_world("tower", "v170_bld/v170_hum_watchtower")
    push_world("hum_keep", "v170_bld/v170_hum_keep")
    push_world("sho_ten", "v170_bld/v170_sho_tenshu")
    push_world("valk_cit", "v170_bld/v170_valk_citadel")
    push_world("nec_zig", "v170_bld/v170_nec_ziggurat")
    push_world("dem_cit", "v170_bld/v170_dem_citadel")
    push_world("tide_pal", "v170_bld/v170_tide_palace")
    push_world("w_tree", "v170_prop/wonder_world_tree")
    push_world("volcano", "v170_prop/volcano_1")

    sv = 2.0
    per_row = 8
    slot_w, slot_h = 225, 250
    pad = 24
    rows = (len(lineup) + per_row - 1) // per_row
    canvas = Image.new("RGBA", (pad * 2 + per_row * slot_w, pad * 2 + 64 + rows * slot_h), (24, 28, 22, 255))
    draw = ImageDraw.Draw(canvas)
    try:
        fh = ImageFont.truetype("arial.ttf", 22)
        fl = ImageFont.truetype("arial.ttf", 12)
        fs = ImageFont.truetype("arial.ttf", 10)
    except Exception:
        fh = fl = fs = ImageFont.load_default()
    draw.text((pad, 14), "Living Realms — World Diorama True-Size Hierarchy Proof (2x Zoom, Shared Ground Baseline)", fill=(248, 219, 133, 255), font=fh)
    draw.text((pad, 42), "Entities (10-30px)  <  Rocks/Trees (21-56px)  <  Huts/Houses (40-48px)  <  Workshops/Manors (52-60px)  <  Towers/Keeps/Cathedrals (68-84px)", fill=(196, 224, 184, 255), font=fl)

    for idx, (label, cls_id, im, e, sc, is_af) in enumerate(lineup):
        r_i, c_i = divmod(idx, per_row)
        ox = pad + c_i * slot_w
        oy = pad + 64 + r_i * slot_h
        base_y = oy + 196
        cx_slot = ox + slot_w // 2

        draw.rectangle([ox + 4, oy + 4, ox + slot_w - 4, oy + slot_h - 4], fill=(34, 40, 30, 255), outline=(74, 82, 62, 255))
        draw.line([ox + 8, base_y, ox + slot_w - 8, base_y], fill=(128, 225, 118, 200), width=1)
        # 15px citizen ref tick on left edge & 48px house ref tick on right edge
        draw.line([ox + 8, base_y - 15 * sv, ox + 16, base_y - 15 * sv], fill=(120, 200, 255, 160), width=1)
        draw.line([ox + slot_w - 16, base_y - 48 * sv, ox + slot_w - 8, base_y - 48 * sv], fill=(255, 200, 90, 140), width=1)

        sc_tot = sc * sv
        nw, nh = max(1, int(round(im.width * sc_tot))), max(1, int(round(im.height * sc_tot)))
        sp = im.resize((nw, nh), Image.Resampling.NEAREST)
        if is_af:
            anc_x, anc_y = float(e["anchor"]["cx"]), float(e["anchor"]["foot_y"])
            ren_h = float(e["core_body"][3]) * sc
            ren_w = float(e["core_body"][2]) * sc
        else:
            anc_x, anc_y = float(e["anchor"]["x"]), float(e["anchor"]["y"])
            vis = e["vis"]
            ren_h = float(vis[3]) * sc
            ren_w = float(vis[2]) * sc
        px = int(round(cx_slot - anc_x * sc_tot))
        py = int(round(base_y - anc_y * sc_tot))
        canvas.alpha_composite(sp, (px, py))

        draw.text((ox + 10, oy + 206), f"{label} ({cls_id})", fill=(246, 238, 220, 255), font=fl)
        draw.text((ox + 10, oy + 224), f"sc={sc:.2f}  vis={ren_w:.1f}x{ren_h:.1f}px", fill=(198, 212, 182, 255), font=fs)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)
    print(f"WROTE {out_path} ({canvas.size[0]}x{canvas.size[1]})")


def main() -> None:
    parser = argparse.ArgumentParser(description="Bake all-direction true-size sprite metrics JSON & optional proof sheets.")
    parser.add_argument("--proof-dir", type=str, default=str(DEFAULT_PROOF_DIR), help="Directory for PNG proof contact sheets (empty to skip)")
    args = parser.parse_args()

    overrides = json.loads(OVERRIDES_PATH.read_text(encoding="utf-8")) if OVERRIDES_PATH.exists() else {}
    f_ov: dict[str, Any] = overrides.get("fighters", {})
    w_ov: dict[str, Any] = overrides.get("world", {})

    gp_def = parse_gp_defaults()
    fighters = load_all_fighters()
    fighters_json: dict[str, dict[str, Any]] = {}
    fighter_imgs: dict[str, Image.Image] = {}
    for f in fighters:
        fid = f["id"]
        entry, im0 = analyze_fighter(f, gp_def, f_ov.get(fid, {}))
        fighters_json[fid] = entry
        fighter_imgs[fid] = im0

    world_json, world_imgs = collect_world_assets(w_ov)

    payload = {
        "version": 1,
        "fighters": fighters_json,
        "world": world_json,
    }
    OUT_JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON_PATH.write_text(json.dumps(payload, separators=(",", ":")), encoding="utf-8")
    sz_kb = OUT_JSON_PATH.stat().st_size / 1024.0
    print(f"WROTE {OUT_JSON_PATH}: {len(fighters_json)} fighters, {len(world_json)} world entries ({sz_kb:.1f} KB)")

    # Print key comparison report
    print("\n=== KEY ARENA FIGHTERS (BEFORE raw_h -> AFTER core_h) ===")
    for fid in ("solar_valkyrie", "fallen_valkyrie", "evil_wizard_2", "wizard", "imperial_war_general", "spearman_gladiator", "paladin", "hero_knight_1", "medieval_king_1", "bat", "spirit_wisp", "mecha_golem", "cthulu"):
        if fid not in fighters_json:
            continue
        e = fighters_json[fid]
        m = _compute_fighter_draw_metrics(e)
        ri, cb, oh = e["raw_idle"], e["core_body"], e["overhang_idle"]
        print(f"  {fid:22s} {e['tier']:8s} raw={ri[2]:2d}x{ri[3]:<2d} core={cb[2]:2d}x{cb[3]:<2d} oh(L,R,T,B)=({int(oh['l'])},{int(oh['r'])},{int(oh['t'])},{int(oh['b'])}) sc={m['sc']:.2f} cry={m['cry_off']:.1f} clip_off={e['clip_foot_off']}")

    print("\n=== KEY WORLD ASSETS (TRUE VISIBLE HEIGHT) ===")
    for key in ("farm/farm_bull", "animals/deer", "races/cit_hum_0", "races/a2_vanguard_gold", "races/hakon", "buildings/hut.png", "buildings/small_wooden_cottage.png", "buildings/paid_cottage_a.png", "v153_bld/noble_house", "buildings/watchtower.png", "buildings/v9_syl_canopy_tower.png", "buildings/v9_hum_keep.png", "buildings/v9_irn_citadel.png", "buildings/v9_hum_cathedral.png"):
        if key not in world_json:
            continue
        e = world_json[key]
        sc = _compute_world_draw_scale(e)
        vis = e["vis"]
        print(f"  {key:34s} {e['class']:14s} vis={vis[2]:2d}x{vis[3]:<2d} -> ren={vis[2]*sc:4.1f}x{vis[3]*sc:4.1f}px sc={sc:.2f}")

    if args.proof_dir:
        pdir = Path(args.proof_dir)
        render_fighters_proof(fighters_json, fighter_imgs, pdir / "true_size_fighters_63.png")
        render_world_hierarchy_proof(world_json, world_imgs, fighters_json, fighter_imgs, pdir / "true_size_world_hierarchy.png")


if __name__ == "__main__":
    main()
