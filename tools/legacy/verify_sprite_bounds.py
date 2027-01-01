#!/usr/bin/env python3
"""
Phase 1 Read-Only 4-Box Sprite Verifier for Living Realms (v15.7.0 baseline).
Measures ALL 32 active Arena fighters (21 in assets/v15_arena/ + 11 in assets/arena_kitbash/v154_fighters_0.png)
using 4 decoupled bounding boxes:
  1. core_body_rect  (resting idle frame 0: dense solid alpha>=180 torso-to-foot silhouette,
                      filtering out low-alpha underglow halos & sparse weapon/cape outliers)
  2. foot_anchor     (bottom-center of solid leg/foot pixels across ALL clips -> max vertical foot drift)
  3. weapon_reach_x  (horizontal attack extension past core body center from attack1/attack2 clips)
  4. full_clip_rect  (union crop bounds across all clips, alpha>=16)

Outputs:
  - tools/asset_catalog/fighter_bounds_report.json
  - tools/asset_catalog/fighter_lineup_proof.png
"""
from __future__ import annotations

import json
import os
import re
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[1]
OUT_DIR = REPO / "tools" / "asset_catalog"
V15_DIR = REPO / "assets" / "v15_arena"
KB_DIR = REPO / "assets" / "arena_kitbash"
GP_PATH = REPO / "src" / "autoload" / "GameProportions.gd"


def parse_game_proportions() -> tuple[dict[str, dict[str, float]], dict[str, list[Any]]]:
    text = GP_PATH.read_text(encoding="utf-8")
    tiers: dict[str, dict[str, float]] = {}
    for m in re.finditer(
        r'"(\w+)":\s*\{"min_h":\s*([0-9.]+),\s*"target_h":\s*([0-9.]+),\s*"max_h":\s*([0-9.]+),\s*"ratio":\s*([0-9.]+),\s*"crystal_r":\s*([0-9.]+)\}',
        text,
    ):
        tiers[m.group(1)] = {
            "min_h": float(m.group(2)),
            "target_h": float(m.group(3)),
            "max_h": float(m.group(4)),
            "ratio": float(m.group(5)),
            "crystal_r": float(m.group(6)),
        }
    bounds: dict[str, list[Any]] = {}
    for m in re.finditer(
        r'"([a-z0-9_]+)":\s*\[\s*([0-9.]+),\s*([0-9.]+),\s*([0-9.]+),\s*([0-9.]+),\s*([0-9.]+),\s*(true|false),\s*"(\w+)"\s*\]',
        text,
    ):
        bounds[m.group(1)] = [
            float(m.group(2)),
            float(m.group(3)),
            float(m.group(4)),
            float(m.group(5)),
            float(m.group(6)),
            m.group(7) == "true",
            m.group(8),
        ]
    return tiers, bounds


def bbox_alpha(arr: np.ndarray, thr: int) -> tuple[int, int, int, int] | None:
    ys, xs = np.where(arr[:, :, 3] >= thr)
    if xs.size == 0:
        return None
    return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)


def compute_core_body_rect(frame_rgba: Image.Image) -> tuple[tuple[int, int, int, int], dict[str, Any]]:
    """
    Filters out:
      - soft underglow halos (alpha < 180)
      - sparse peripheral cape tips / staff blades / floating particles
        by finding the largest dense contiguous column band (column solid count >= max(2, 16% of peak col))
        and trimming ultra-sparse top/bottom rows (< max(2, 12% of median solid row width)).
    Also detects underglow bleed count (pixels with 12 <= alpha < 180).
    """
    arr = np.array(frame_rgba.convert("RGBA"))
    h, w = arr.shape[:2]
    alpha = arr[:, :, 3]

    glow_px = int(np.sum((alpha >= 12) & (alpha < 180)))
    solid = alpha >= 180
    solid_px = int(np.sum(solid))
    if solid_px < 10:
        solid = alpha >= 64
        solid_px = int(np.sum(solid))
    if solid_px == 0:
        return (0, 0, w, h), {"glow_px": 0, "solid_px": 0, "glow_ratio": 0.0, "raw_solid_rect": [0, 0, w, h]}

    raw_b = bbox_alpha(arr, 16)
    raw_solid_b = bbox_alpha(arr, 180) or raw_b or (0, 0, w, h)

    # Column density filter -> keeps main body columns, strips detached staff/arrow/halo outliers
    col_counts = solid.sum(axis=0)
    peak_col = int(col_counts.max())
    col_thr = max(2, int(round(peak_col * 0.18)))
    dense_cols = col_counts >= col_thr

    # Find the contiguous horizontal segment with the highest total solid mass
    best_x0, best_x1, best_mass = raw_solid_b[0], raw_solid_b[2], -1
    in_seg = False
    seg_x0 = 0
    for x in range(w + 1):
        flag = bool(dense_cols[x]) if x < w else False
        if flag and not in_seg:
            seg_x0 = x
            in_seg = True
        elif not flag and in_seg:
            mass = int(col_counts[seg_x0:x].sum())
            if mass > best_mass:
                best_mass = mass
                best_x0, best_x1 = seg_x0, x
            in_seg = False

    # Include adjacent solid shoulder/boot pixels that are attached (within 2px and count >= 2)
    while best_x0 > 0 and col_counts[best_x0 - 1] >= max(2, int(round(peak_col * 0.08))):
        best_x0 -= 1
    while best_x1 < w and col_counts[best_x1] >= max(2, int(round(peak_col * 0.08))):
        best_x1 += 1

    # Row density filter inside the core X band -> trims single-pixel floating halo/crown tips or wisps
    sub = solid[:, best_x0:best_x1]
    row_counts = sub.sum(axis=1)
    nz_rows = row_counts[row_counts > 0]
    med_row = float(np.median(nz_rows)) if nz_rows.size else 1.0
    row_thr = max(2, int(round(med_row * 0.14)))
    dense_rows = np.where(row_counts >= row_thr)[0]
    if dense_rows.size > 0:
        y0 = int(dense_rows.min())
        y1 = int(dense_rows.max()) + 1
    else:
        ys_s = np.where(sub)[0]
        y0, y1 = int(ys_s.min()), int(ys_s.max()) + 1

    # Check bottom-most attached solid foot pixels (avoid cutting slim legs!)
    peak_row = int(row_counts.max()) if row_counts.size else 1
    while y1 < h and row_counts[y1] >= 2:
        y1 += 1
    # Only drop isolated top speck if gap above main body
    if y0 > 0 and row_counts[y0 - 1] >= 2 and row_counts[y0 - 1] >= int(round(peak_row * 0.10)):
        y0 -= 1

    glow_ratio = glow_px / float(max(1, solid_px + glow_px))
    return (best_x0, y0, best_x1, y1), {
        "glow_px": glow_px,
        "solid_px": solid_px,
        "glow_ratio": round(glow_ratio, 3),
        "raw_alpha16_rect": list(raw_b) if raw_b else [0, 0, w, h],
        "raw_solid_rect": list(raw_solid_b),
    }


def extract_frames(strip: Image.Image, n_frames: int) -> list[Image.Image]:
    sw, sh = strip.size
    n = max(1, n_frames)
    fw = sw // n
    frames = []
    for i in range(n):
        frames.append(strip.crop((i * fw, 0, (i + 1) * fw, sh)).convert("RGBA"))
    return frames


def load_all_fighters() -> list[dict[str, Any]]:
    fighters: list[dict[str, Any]] = []

    # 1. v15_arena (21 fighters)
    v15_manifest = json.loads((V15_DIR / "manifest.json").read_text(encoding="utf-8"))
    for fid, info in sorted(v15_manifest.items()):
        clips_frames: dict[str, list[Image.Image]] = {}
        for cname, cinfo in info.get("clips", {}).items():
            fp = V15_DIR / cinfo["file"]
            if fp.exists():
                im = Image.open(fp).convert("RGBA")
                clips_frames[cname] = extract_frames(im, int(cinfo.get("frames", 1)))
        fighters.append({
            "id": fid,
            "source": "v15_arena",
            "cell_w": int(info.get("frame_w", 0)),
            "cell_h": int(info.get("frame_h", 0)),
            "clips": clips_frames,
        })

    # 2. v154_fighters (11 fighters)
    kb_meta = json.loads((KB_DIR / "v154_fighters.json").read_text(encoding="utf-8"))
    pages = [Image.open(KB_DIR / p).convert("RGBA") for p in kb_meta["pages"]]
    rects = kb_meta["rects"]
    for fid, info in sorted(kb_meta["fighters"].items()):
        clips_frames = {}
        for cname, cinfo in info.get("clips", {}).items():
            rk = cinfo["key"]
            if rk not in rects:
                continue
            r = rects[rk]
            pg = pages[int(r["page"])]
            strip = pg.crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"]))
            clips_frames[cname] = extract_frames(strip, int(cinfo.get("frames", 1)))
        fighters.append({
            "id": fid,
            "source": "v154_fighters",
            "cell_w": int(info.get("cell_w", 0)),
            "cell_h": int(info.get("cell_h", 0)),
            "clips": clips_frames,
        })

    return fighters


def analyze_fighter(f: dict[str, Any], tiers: dict[str, dict[str, float]], gp_bounds: dict[str, list[Any]]) -> dict[str, Any]:
    fid = f["id"]
    clips: dict[str, list[Image.Image]] = f["clips"]
    idle0 = clips["idle"][0] if "idle" in clips and clips["idle"] else next(iter(clips.values()))[0]
    cw, ch = idle0.size

    # Box 1: core_body_rect (resting idle frame 0)
    core, core_meta = compute_core_body_rect(idle0)
    core_w = core[2] - core[0]
    core_h = core[3] - core[1]
    core_cx = (core[0] + core[2]) * 0.5
    core_foot_y = float(core[3])

    # Box 2: foot_anchor across ALL clips (solid leg/foot bottom y per frame, ignore empty/death collapse)
    clip_foot_ys: dict[str, list[int]] = {}
    all_foot_ys_live: list[int] = []
    foot_xs_idle: list[float] = []
    # Box 4: full_clip_rect union (alpha >= 16)
    ux0, uy0, ux1, uy1 = cw, ch, 0, 0
    # Box 3: weapon_reach_x from attack clips (alpha >= 120)
    max_reach_right = 0.0
    max_reach_left = 0.0

    for cname, flist in clips.items():
        fy_list: list[int] = []
        for idx, fr in enumerate(flist):
            arr = np.array(fr)
            b16 = bbox_alpha(arr, 16)
            if b16 is not None:
                ux0 = min(ux0, b16[0])
                uy0 = min(uy0, b16[1])
                ux1 = max(ux1, b16[2])
                uy1 = max(uy1, b16[3])
            b180 = bbox_alpha(arr, 180)
            if b180 is not None:
                fy_list.append(b180[3])
                if cname in ("idle", "run", "attack1", "attack2", "hit"):
                    all_foot_ys_live.append(b180[3])
                if cname == "idle":
                    ys, xs = np.where((arr[:, :, 3] >= 180) & (np.arange(ch)[:, None] >= max(0, b180[3] - 4)))
                    if xs.size:
                        foot_xs_idle.append(float(xs.mean()))
            if cname in ("attack1", "attack2"):
                b120 = bbox_alpha(arr, 120)
                if b120 is not None:
                    max_reach_right = max(max_reach_right, b120[2] - core_cx)
                    max_reach_left = max(max_reach_left, core_cx - b120[0])
        if fy_list:
            clip_foot_ys[cname] = fy_list

    if ux1 <= ux0:
        ux0, uy0, ux1, uy1 = 0, 0, cw, ch

    idle_foot_x = float(np.mean(foot_xs_idle)) if foot_xs_idle else core_cx
    if all_foot_ys_live:
        foot_min_y = int(min(all_foot_ys_live))
        foot_max_y = int(max(all_foot_ys_live))
        foot_drift_px = foot_max_y - foot_min_y
        foot_drift_vs_idle = max(abs(y - int(round(core_foot_y))) for y in all_foot_ys_live)
    else:
        foot_min_y = foot_max_y = int(core_foot_y)
        foot_drift_px = 0
        foot_drift_vs_idle = 0

    # GameProportions comparison
    gp = gp_bounds.get(fid, [cw * 0.5, core_foot_y, core_w, core_h, 0.0, False, "medium"])
    old_cx, old_foot_y, old_w, old_h, hover_y, is_ranged, tier_id = gp
    target_h = tiers[tier_id]["target_h"]
    crystal_r = tiers[tier_id]["crystal_r"]

    old_scale = target_h / max(8.0, old_h)
    old_ren_w = old_w * old_scale
    old_ren_h = old_h * old_scale
    old_ring_r = max(9.0, min(28.0, old_ren_w * 0.36))

    new_scale = target_h / max(8.0, float(core_h))
    new_ren_w = core_w * new_scale
    new_ren_h = core_h * new_scale
    # Proposed ground_ring_r derived from core body foot/torso width (tighter, ignores giant halos/capes)
    new_ring_r = max(8.5, min(24.0, new_ren_w * 0.38))
    ratio_raw_vs_core = round(old_h / max(1.0, float(core_h)), 3)

    weapon_reach_raw = max(max_reach_right, max_reach_left)
    weapon_reach_scaled = weapon_reach_raw * new_scale

    raw_idle_16 = core_meta["raw_alpha16_rect"]
    raw_idle_h16 = raw_idle_16[3] - raw_idle_16[1]
    raw_idle_w16 = raw_idle_16[2] - raw_idle_16[0]

    return {
        "id": fid,
        "source": f["source"],
        "tier_id": tier_id,
        "hover_y": hover_y,
        "is_ranged": is_ranged,
        "cell_size": [cw, ch],
        "target_h": target_h,
        "crystal_r": crystal_r,
        "core_body_rect": list(core),
        "core_w": core_w,
        "core_h": core_h,
        "raw_idle_alpha16_wh": [raw_idle_w16, raw_idle_h16],
        "glow_px": core_meta["glow_px"],
        "glow_ratio": core_meta["glow_ratio"],
        "foot_anchor": {
            "x": round(idle_foot_x, 1),
            "idle_y": round(core_foot_y, 1),
            "live_min_y": foot_min_y,
            "live_max_y": foot_max_y,
            "max_vertical_drift_px": foot_drift_px,
            "max_drift_vs_idle_px": foot_drift_vs_idle,
            "per_clip_max_y": {k: max(v) for k, v in clip_foot_ys.items()},
        },
        "weapon_reach_x": {
            "raw_right_px": round(max_reach_right, 1),
            "raw_left_px": round(max_reach_left, 1),
            "raw_max_px": round(weapon_reach_raw, 1),
            "scaled_at_core_px": round(weapon_reach_scaled, 1),
        },
        "full_clip_rect": [ux0, uy0, ux1, uy1],
        "old_gp": {
            "vis_w": old_w,
            "vis_h": old_h,
            "foot_y": old_foot_y,
            "scale_s": round(old_scale, 3),
            "rendered_w": round(old_ren_w, 1),
            "rendered_h": round(old_ren_h, 1),
            "ground_ring_r": round(old_ring_r, 1),
        },
        "proposed_core": {
            "scale_s": round(new_scale, 3),
            "rendered_w": round(new_ren_w, 1),
            "rendered_h": round(new_ren_h, 1),
            "core_rendered_h_if_old_scale": round(core_h * old_scale, 1),
            "ground_ring_r": round(new_ring_r, 1),
            "raw_vs_core_h_ratio": ratio_raw_vs_core,
            "crystal_y_offset": round(new_ren_h + hover_y + 7.0 + crystal_r, 1),
        },
        "_idle0": idle0,
    }


def render_lineup_proof(results: list[dict[str, Any]]) -> None:
    tier_order = {"swarm": 0, "small": 1, "medium": 2, "large": 3, "colossus": 4}
    ordered = sorted(results, key=lambda r: (tier_order.get(r["tier_id"], 2), r["id"]))

    scale_view = 2.0  # 2x crisp pixel zoom for easy phone/desktop inspection
    per_row = 11
    cell_w = 186
    cell_h = 260
    pad = 24
    rows = (len(ordered) + per_row - 1) // per_row
    img_w = pad * 2 + per_row * cell_w
    img_h = pad * 2 + 64 + rows * cell_h

    canvas = Image.new("RGBA", (img_w, img_h), (18, 14, 12, 255))
    draw = ImageDraw.Draw(canvas)
    try:
        font_hdr = ImageFont.truetype("arial.ttf", 22)
        font_lbl = ImageFont.truetype("arial.ttf", 12)
        font_sm = ImageFont.truetype("arial.ttf", 10)
    except Exception:
        font_hdr = ImageFont.load_default()
        font_lbl = font_hdr
        font_sm = font_hdr

    draw.text((pad, 14), "Living Realms — 32 Active Arena Fighters 4-Box Core-Body Lineup Proof (2x Logical Scale)", fill=(248, 219, 133, 255), font=font_hdr)
    # Legend
    lx = pad
    ly = 44
    for col, txt in [
        ((0, 220, 255, 255), "core_body_rect"),
        ((255, 225, 80, 255), "head_y"),
        ((255, 80, 220, 255), "overhead crystal center"),
        ((255, 140, 50, 255), "ground_ring_r width"),
        ((120, 230, 120, 255), "shared baseline"),
    ]:
        draw.rectangle([lx, ly + 2, lx + 10, ly + 12], fill=col)
        draw.text((lx + 14, ly), txt, fill=(220, 212, 196, 255), font=font_lbl)
        lx += 165

    for i, r in enumerate(ordered):
        row = i // per_row
        col = i % per_row
        ox = pad + col * cell_w
        oy = pad + 64 + row * cell_h
        base_y = oy + 196
        cx_slot = ox + cell_w // 2

        # subtle card backdrop
        draw.rectangle([ox + 4, oy + 4, ox + cell_w - 4, oy + cell_h - 4], fill=(28, 22, 18, 255), outline=(66, 52, 38, 255))
        # shared baseline
        draw.line([ox + 8, base_y, ox + cell_w - 8, base_y], fill=(120, 230, 120, 180), width=1)

        # Tier color badge strip
        tcol = {
            "swarm": (160, 120, 240, 255),
            "small": (90, 200, 140, 255),
            "medium": (235, 185, 80, 255),
            "large": (240, 120, 70, 255),
            "colossus": (235, 70, 70, 255),
        }[r["tier_id"]]
        draw.rectangle([ox + 6, oy + 6, ox + cell_w - 6, oy + 10], fill=tcol)

        # Scale idle0 by proposed core scale * scale_view (NEAREST for crisp pixels)
        sc_tot = r["proposed_core"]["scale_s"] * scale_view
        idle0: Image.Image = r["_idle0"]
        nw = max(1, int(round(idle0.width * sc_tot)))
        nh = max(1, int(round(idle0.height * sc_tot)))
        sp = idle0.resize((nw, nh), Image.NEAREST)

        core = r["core_body_rect"]
        core_cx = (core[0] + core[2]) * 0.5
        core_foot_y = float(core[3])
        hover_px = r["hover_y"] * scale_view

        px = int(round(cx_slot - core_cx * sc_tot))
        py = int(round(base_y - hover_px - core_foot_y * sc_tot))
        canvas.alpha_composite(sp, (px, py))

        # Guide 1: ground_ring_r width at baseline
        gr_r = r["proposed_core"]["ground_ring_r"] * scale_view
        draw.ellipse([cx_slot - gr_r, base_y - gr_r * 0.36, cx_slot + gr_r, base_y + gr_r * 0.36], outline=(255, 140, 50, 230), width=2)

        # Guide 2: core_body_rect (cyan)
        bx0 = px + core[0] * sc_tot
        by0 = py + core[1] * sc_tot
        bx1 = px + core[2] * sc_tot
        by1 = py + core[3] * sc_tot
        draw.rectangle([bx0, by0, bx1, by1], outline=(0, 220, 255, 220), width=1)

        # Guide 3: head_y (yellow tick)
        draw.line([bx0 - 8, by0, bx1 + 8, by0], fill=(255, 225, 80, 240), width=1)

        # Guide 4: overhead crystal center (magenta diamond)
        cry_y = base_y - r["proposed_core"]["crystal_y_offset"] * scale_view
        cr = r["crystal_r"] * scale_view
        draw.polygon(
            [(cx_slot, cry_y - cr), (cx_slot + cr * 0.8, cry_y), (cx_slot, cry_y + cr), (cx_slot - cr * 0.8, cry_y)],
            fill=(255, 80, 220, 235),
            outline=(255, 255, 255, 220),
        )

        # Labels
        draw.text((ox + 10, oy + 206), f"{r['id']}", fill=(246, 236, 212, 255), font=font_lbl)
        draw.text(
            (ox + 10, oy + 222),
            f"{r['tier_id']} | core {r['core_w']}x{r['core_h']} | old_h {int(r['old_gp']['vis_h'])}",
            fill=(196, 182, 158, 255),
            font=font_sm,
        )
        draw.text(
            (ox + 10, oy + 236),
            f"drift {r['foot_anchor']['max_vertical_drift_px']}px | ring {r['old_gp']['ground_ring_r']}->{r['proposed_core']['ground_ring_r']}",
            fill=(255, 196, 128, 255) if r["foot_anchor"]["max_vertical_drift_px"] >= 8 else (168, 196, 168, 255),
            font=font_sm,
        )

    out_png = OUT_DIR / "fighter_lineup_proof.png"
    canvas.save(out_png)
    print(f"Wrote {out_png} ({canvas.size[0]}x{canvas.size[1]})")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    tiers, gp_bounds = parse_game_proportions()
    fighters = load_all_fighters()
    results = [analyze_fighter(f, tiers, gp_bounds) for f in fighters]

    render_lineup_proof(results)

    # Strip non-serializable _idle0 image before saving JSON
    json_rows = []
    for r in results:
        jr = {k: v for k, v in r.items() if k != "_idle0"}
        json_rows.append(jr)

    out_json = OUT_DIR / "fighter_bounds_report.json"
    out_json.write_text(json.dumps({"count": len(json_rows), "fighters": json_rows}, indent=2), encoding="utf-8")
    print(f"Wrote {out_json} ({len(json_rows)} fighters)")

    # Print key outlier summaries
    print("\n=== KEY NAMED OUTLIERS ===")
    for name in ["evil_wizard_2", "fire_knight", "crystal_mauler", "mecha_golem", "cthulu"]:
        row = next((x for x in json_rows if x["id"] == name), None)
        if row:
            print(
                f"  {name:18s} tier={row['tier_id']:8s} "
                f"old_wh={int(row['old_gp']['vis_w'])}x{int(row['old_gp']['vis_h'])} "
                f"core_wh={row['core_w']}x{row['core_h']} "
                f"ratio={row['proposed_core']['raw_vs_core_h_ratio']:.2f} "
                f"old_core_ren_h={row['proposed_core']['core_rendered_h_if_old_scale']:.1f}->{row['target_h']:.1f} "
                f"ring={row['old_gp']['ground_ring_r']}->{row['proposed_core']['ground_ring_r']} "
                f"glow={row['glow_ratio']:.2f} drift={row['foot_anchor']['max_vertical_drift_px']}px "
                f"reach={row['weapon_reach_x']['raw_max_px']}px"
            )

    print("\n=== TOP 8 RAW-VS-CORE HEIGHT DISCREPANCIES ===")
    for row in sorted(json_rows, key=lambda x: abs(x["proposed_core"]["raw_vs_core_h_ratio"] - 1.0), reverse=True)[:8]:
        print(
            f"  {row['id']:18s} old_h={int(row['old_gp']['vis_h']):3d} core_h={row['core_h']:3d} "
            f"ratio={row['proposed_core']['raw_vs_core_h_ratio']:.2f} "
            f"glow={row['glow_ratio']:.2f} ring={row['old_gp']['ground_ring_r']}->{row['proposed_core']['ground_ring_r']}"
        )

    print("\n=== TOP 8 FOOT-DRIFT OUTLIERS (ACROSS ALL LIVE CLIPS) ===")
    for row in sorted(json_rows, key=lambda x: x["foot_anchor"]["max_vertical_drift_px"], reverse=True)[:8]:
        fa = row["foot_anchor"]
        print(
            f"  {row['id']:18s} drift={fa['max_vertical_drift_px']:2d}px "
            f"(min_y={fa['live_min_y']}, max_y={fa['live_max_y']}, idle_y={fa['idle_y']}, vs_idle={fa['max_drift_vs_idle_px']}px)"
        )

    print("\n=== TOP 8 GLOW / SOFT-ALPHA HALO OUTLIERS ===")
    for row in sorted(json_rows, key=lambda x: x["glow_ratio"], reverse=True)[:8]:
        print(
            f"  {row['id']:18s} glow_ratio={row['glow_ratio']:.3f} glow_px={row['glow_px']} raw16={row['raw_idle_alpha16_wh']} core={[row['core_w'], row['core_h']]}"
        )


if __name__ == "__main__":
    main()
