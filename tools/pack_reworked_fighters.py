#!/usr/bin/env python3
"""Reusable offline packer for reworked fighter & signature VFX packs (Living Realms).

Accepts one or more source directories (`--src`), each containing `manifest.json`:
  - `fighters`: packs all grounded fighter clips (`Idle`, `Run`, `Attack_1`,
    `Attack_2`, `Special`, `Guard`, `Dash`, `Hit`, `Death`) at 0.5x scale with
    premultiplied-alpha Lanczos + crisp alpha cleanup into:
      assets/arena_kitbash/reworked_fighters_0.png .. _N.png (<= 2048x2048)
      assets/arena_kitbash/reworked_fighters.json
  - `vfx` (optional): packs all signature VFX clips at 0.5x scale with
    premultiplied-alpha Lanczos preserving smooth translucent alpha into:
      assets/arena_kitbash/reworked_vfx_0.png .. _N.png (<= 2048x2048)
      assets/arena_kitbash/reworked_vfx.json
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Dict, List, Tuple

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "assets" / "arena_kitbash"
DEFAULT_SRCS = [
    Path(r"C:\Users\Neian\Downloads\reworked_fighters_packed"),
    Path(r"C:\Users\Neian\Downloads\new_fighters_and_vfx_packed"),
    Path(r"C:\Users\Neian\Downloads\branched_and_new_fighters_packed"),
]
PAD = 2
MAX_PAGE = 2048
SCALE = 0.5

CLIP_MAP: List[Tuple[str, str, bool, float]] = [
    ("Idle", "idle", True, 8.0),
    ("Run", "run", True, 10.0),
    ("Attack_1", "attack1", False, 12.0),
    ("Attack_2", "attack2", False, 12.0),
    ("Special", "special", False, 11.0),
    ("Guard", "guard", False, 10.0),
    ("Dash", "dash", False, 14.0),
    ("Hit", "hit", False, 10.0),
    ("Death", "death", False, 8.0),
]

TIER_TARGET_H: Dict[str, float] = {
    "swarm": 28.0,
    "small": 36.0,
    "medium": 46.0,
    "large": 59.0,
    "colossus": 70.0,
}


def _downsample_premul_lanczos(im: Image.Image, scale: float, crisp_alpha: bool = True) -> Image.Image:
    """Premultiplied-alpha Lanczos downsample.

    crisp_alpha=True applies gentle thresholding (<28->0, >210->255) for fighters.
    crisp_alpha=False preserves smooth translucent alpha (<4->0 dust cleanup only) for VFX.
    """
    arr = np.array(im.convert("RGBA"), dtype=np.float32)
    h, w, _ = arr.shape
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))

    alpha = arr[:, :, 3:4] / 255.0
    rgb_pre = arr[:, :, :3] * alpha
    pre = np.concatenate([rgb_pre, arr[:, :, 3:4]], axis=2)

    pre_im = Image.fromarray(np.clip(np.round(pre), 0, 255).astype(np.uint8), mode="RGBA")
    resized = np.array(pre_im.resize((nw, nh), Image.Resampling.LANCZOS), dtype=np.float32)

    out_a = resized[:, :, 3]
    out_rgb = np.zeros_like(resized[:, :, :3])
    nz = out_a > 1.0
    out_rgb[nz] = resized[:, :, :3][nz] / (out_a[nz, None] / 255.0)

    clean_a = out_a.copy()
    if crisp_alpha:
        clean_a[clean_a < 28.0] = 0.0
        clean_a[clean_a > 210.0] = 255.0
    else:
        clean_a[clean_a < 4.0] = 0.0
    out_rgb[clean_a <= 0.0] = 0.0

    out = np.concatenate(
        [np.clip(np.round(out_rgb), 0, 255), np.clip(np.round(clean_a), 0, 255)[:, :, None]],
        axis=2,
    ).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def _even_ceil(v: int) -> int:
    return v if (v % 2 == 0) else (v + 1)


def _paste_with_extrude(atlas: Image.Image, strip: Image.Image, x: int, y: int) -> None:
    atlas.paste(strip, (x, y))
    w, h = strip.size
    if x > 0:
        atlas.paste(strip.crop((0, 0, 1, h)), (x - 1, y))
    if x + w < atlas.size[0]:
        atlas.paste(strip.crop((w - 1, 0, w, h)), (x + w, y))
    if y > 0:
        atlas.paste(strip.crop((0, 0, w, 1)), (x, y - 1))
    if y + h < atlas.size[1]:
        atlas.paste(strip.crop((0, h - 1, w, h)), (x, y + h))


def _shelf_pack_pages(
    items: List[Tuple[str, Image.Image]], max_dim: int = MAX_PAGE
) -> Tuple[List[Image.Image], Dict[str, dict]]:
    sorted_items = sorted(items, key=lambda kv: (-kv[1].size[1], -kv[1].size[0], kv[0]))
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


def _measure_dense_idle(im: Image.Image, core_hint: Tuple[int, int, int, int]) -> Tuple[int, int, int, int]:
    arr = np.array(im.convert("RGBA"))
    alpha = arr[:, :, 3] >= 128
    ys, xs = np.where(alpha)
    if len(ys) == 0:
        return (core_hint[2], core_hint[3], im.size[1] - 2, max(0, im.size[1] - 2 - core_hint[3]))
    return (int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1), int(ys.max()), int(ys.min()))


def _build_portrait(idle0: Image.Image, core_rect_scaled: Tuple[int, int, int, int]) -> Image.Image:
    cx0, cy0, cw0, ch0 = core_rect_scaled
    w_im, h_im = idle0.size
    side = max(24, int(round(max(cw0 * 1.05, ch0 * 0.64))))
    side = min(side, min(w_im, h_im))
    pcx = cx0 + cw0 * 0.5
    pcy = cy0 + ch0 * 0.34
    x0 = int(round(pcx - side * 0.5))
    y0 = int(round(pcy - side * 0.5))
    x0 = max(0, min(w_im - side, x0))
    y0 = max(0, min(h_im - side, y0))
    crop = idle0.crop((x0, y0, x0 + side, y0 + side))
    return crop.resize((48, 48), Image.Resampling.NEAREST)


def pack_fighters(src_dirs: List[Path], out_dir: Path) -> None:
    for old_pg in out_dir.glob("reworked_fighters_*.png"):
        old_pg.unlink()

    pack_items: List[Tuple[str, Image.Image]] = []
    fighters_meta: Dict[str, dict] = {}
    proportions: Dict[str, dict] = {}
    seen_fids: Dict[str, Path] = {}

    for src_dir in src_dirs:
        manifest_path = src_dir / "manifest.json"
        if not manifest_path.exists():
            raise FileNotFoundError(f"Missing manifest: {manifest_path}")
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        f_map: Dict[str, dict] = manifest.get("fighters", {})
        for fid in sorted(f_map.keys()):
            if fid in seen_fids:
                raise ValueError(f"Duplicate fighter id {fid} in {seen_fids[fid]} and {src_dir}")
            seen_fids[fid] = src_dir
            fentry = f_map[fid]
            meta_path = src_dir / fentry["metadata"]
            fmeta = json.loads(meta_path.read_text(encoding="utf-8"))
            raw_cw, raw_ch = fmeta["strip_cell_size"]
            src_fx = float(fmeta["foot_anchor_x"])
            src_fy = float(fmeta["foot_anchor_y"])
            tier = str(fmeta.get("tier", "medium")).lower()
            core_raw = fmeta["core_body_rect"]
            base_ring_r_raw = float(fmeta.get("base_ring_r", 38.0))
            clips_src: Dict[str, dict] = fmeta["clips"]

            ds_fx = int(round(src_fx * SCALE))
            ds_fy = int(round(src_fy * SCALE))

            ds_clips: Dict[str, Tuple[List[Image.Image], float, bool]] = {}
            min_dx, max_dx, min_dy, max_dy = 0, 0, 0, 0
            for src_cname, dst_cname, default_loop, default_fps in CLIP_MAP:
                if src_cname not in clips_src:
                    continue
                cd = clips_src[src_cname]
                strip_path = meta_path.parent / cd["strip_file"]
                strip_im = Image.open(strip_path).convert("RGBA")
                fcount = int(cd["frame_count"])
                fps = float(cd.get("fps", default_fps))
                loop = bool(cd.get("loop", default_loop))
                frames: List[Image.Image] = []
                for fi in range(fcount):
                    fr = strip_im.crop((fi * raw_cw, 0, (fi + 1) * raw_cw, raw_ch))
                    ds = _downsample_premul_lanczos(fr, SCALE, crisp_alpha=True)
                    bb = ds.getbbox()
                    if bb is not None:
                        min_dx = min(min_dx, bb[0] - ds_fx)
                        max_dx = max(max_dx, bb[2] - ds_fx)
                        min_dy = min(min_dy, bb[1] - ds_fy)
                        max_dy = max(max_dy, bb[3] - ds_fy)
                    frames.append(ds)
                if frames:
                    ds_clips[dst_cname] = (frames, fps, loop)

            if "idle" not in ds_clips:
                raise ValueError(f"{fid}: missing Idle clip")

            half_w = max(24, abs(min_dx) + 2, abs(max_dx) + 2)
            cell_w = _even_ceil(half_w * 2)
            bottom_pad = max(2, max_dy + 1)
            needed_h = abs(min_dy) + 2 + bottom_pad
            cell_h = _even_ceil(max(36, needed_h))
            target_fx = cell_w // 2
            target_fy = cell_h - 2 if max_dy <= 1 else (cell_h - bottom_pad)
            if cell_w > 192 or cell_h > 128:
                print(
                    f"WARNING {fid}: cell {cell_w}x{cell_h} exceeds soft 192x128 target "
                    f"(dx={min_dx}..{max_dx}, dy={min_dy}..{max_dy})"
                )

            norm_clips_meta: Dict[str, dict] = {}
            idle0_norm: Image.Image | None = None
            for dst_cname, (frames, fps, loop) in ds_clips.items():
                nframes: List[Image.Image] = []
                for fr in frames:
                    canvas = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
                    dx = target_fx - ds_fx
                    dy = target_fy - ds_fy
                    canvas.paste(fr, (dx, dy), fr)
                    nframes.append(canvas)
                if dst_cname == "idle":
                    idle0_norm = nframes[0]
                strip = _strip_from_frames(nframes)
                skey = f"{fid}_{dst_cname}"
                pack_items.append((skey, strip))
                norm_clips_meta[dst_cname] = {
                    "key": skey,
                    "frames": len(nframes),
                    "fps": fps,
                    "loop": loop,
                }

            assert idle0_norm is not None
            off_x = target_fx - ds_fx
            off_y = target_fy - ds_fy
            core_sx = int(round(core_raw[0] * SCALE)) + off_x
            core_sy = int(round(core_raw[1] * SCALE)) + off_y
            core_sw = int(round(core_raw[2] * SCALE))
            core_sh = int(round(core_raw[3] * SCALE))
            vis_w_raw, vis_h_raw, foot_y_px, min_y_px = _measure_dense_idle(
                idle0_norm, (core_sx, core_sy, core_sw, core_sh)
            )

            port = _build_portrait(idle0_norm, (core_sx, core_sy, core_sw, core_sh))
            pkey = f"{fid}_portrait"
            pack_items.append((pkey, port))

            core_h_orig = float(core_raw[3])
            target_h = TIER_TARGET_H.get(tier, 46.0)
            stance_ring_r = round(max(11.0, min(21.0, base_ring_r_raw * (target_h / max(1.0, core_h_orig)))), 1)

            fighters_meta[fid] = {
                "tier": tier,
                "cell_w": cell_w,
                "cell_h": cell_h,
                "foot_x": target_fx,
                "foot_y": target_fy,
                "portrait_key": pkey,
                "clips": norm_clips_meta,
            }
            proportions[fid] = {
                "tier": tier,
                "cx": float(target_fx),
                "foot_y": float(target_fy),
                "core_vis_w": float(core_sw),
                "core_vis_h": float(core_sh),
                "full_idle_w": float(vis_w_raw),
                "full_idle_h": float(vis_h_raw),
                "idle_foot_px": float(foot_y_px),
                "idle_min_y_px": float(min_y_px),
                "frame_h": float(cell_h),
                "stance_ring_r": stance_ring_r,
                "weapon_reach_x": int(round(float(fmeta.get("weapon_reach_x", 100)) * SCALE)),
                "max_dy_below_foot": max_dy,
            }

    pages, rects = _shelf_pack_pages(pack_items, MAX_PAGE)
    page_names: List[str] = []
    page_sizes: List[List[int]] = []
    total_kb = 0.0
    for pi, pg in enumerate(pages):
        pname = f"reworked_fighters_{pi}.png"
        ppath = out_dir / pname
        pg.save(ppath, optimize=True)
        sz_kb = ppath.stat().st_size / 1024.0
        total_kb += sz_kb
        print(f"SAVED {pname}: {pg.size[0]}x{pg.size[1]} ({sz_kb:.1f} KB)")
        page_names.append(pname)
        page_sizes.append([pg.size[0], pg.size[1]])

    out_json = {
        "pages": page_names,
        "page_sizes": page_sizes,
        "rects": rects,
        "fighters": fighters_meta,
        "proportions": proportions,
    }
    jpath = out_dir / "reworked_fighters.json"
    jpath.write_text(json.dumps(out_json, indent=2), encoding="utf-8")
    print(f"SAVED {jpath.name} ({jpath.stat().st_size / 1024.0:.1f} KB) | {len(fighters_meta)} fighters | {len(pages)} page(s) | {total_kb:.1f} KB total")

    print("\n--- GameProportions Table (copy exact measured values) ---")
    for fid in sorted(proportions.keys()):
        p = proportions[fid]
        print(
            f'"{fid}": [{p["cx"]:.1f}, {p["foot_y"]:.1f}, {p["core_vis_w"]:.1f}, {p["core_vis_h"]:.1f}, '
            f'0.0, false, "{p["tier"]}"]  # frame_h={p["frame_h"]:.1f} ring_r={p["stance_ring_r"]:.1f} '
            f'idle_trim={p["full_idle_w"]:.0f}x{p["full_idle_h"]:.0f} max_dy={p["max_dy_below_foot"]} '
            f'idle_foot_px={p["idle_foot_px"]:.0f}'
        )


def pack_vfx(src_dirs: List[Path], out_dir: Path) -> None:
    for old_pg in out_dir.glob("reworked_vfx_*.png"):
        old_pg.unlink()

    pack_items: List[Tuple[str, Image.Image]] = []
    clip_info_tmp: Dict[str, dict] = {}
    collisions: List[str] = []

    for src_dir in src_dirs:
        manifest_path = src_dir / "manifest.json"
        if not manifest_path.exists():
            continue
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        vfx_map: Dict[str, dict] = manifest.get("vfx", {})
        if not vfx_map:
            continue
        for vid in sorted(vfx_map.keys()):
            ventry = vfx_map[vid]
            vmeta_path = src_dir / ventry["metadata"]
            vmeta = json.loads(vmeta_path.read_text(encoding="utf-8"))
            owner = str(vmeta.get("owner_fighter", ventry.get("owner_fighter", "")))
            clips_src: Dict[str, dict] = vmeta.get("clips", {})
            for cname in sorted(clips_src.keys()):
                cd = clips_src[cname]
                key = f"rw_{cname.lower()}"
                if key in clip_info_tmp:
                    collisions.append(f"{key} ({clip_info_tmp[key]['owner']} vs {owner})")
                    key = f"rw_{owner}_{cname.lower()}"
                strip_path = vmeta_path.parent / cd["strip_file"]
                strip_im = Image.open(strip_path).convert("RGBA")
                fcount = max(1, int(cd.get("frame_count", 1)))
                raw_w, raw_h = strip_im.size
                raw_cw = raw_w // fcount
                raw_ch = raw_h
                fps = float(cd.get("fps", 12.0))
                loop = bool(cd.get("loop", False))

                frames: List[Image.Image] = []
                for fi in range(fcount):
                    fr = strip_im.crop((fi * raw_cw, 0, (fi + 1) * raw_cw, raw_ch))
                    ds = _downsample_premul_lanczos(fr, SCALE, crisp_alpha=False)
                    frames.append(ds)
                cw, ch = frames[0].size
                out_strip = _strip_from_frames(frames)
                pack_items.append((key, out_strip))
                clip_info_tmp[key] = {
                    "owner": owner,
                    "cw": cw,
                    "ch": ch,
                    "frames": fcount,
                    "fps": fps,
                    "loop": loop,
                }

    if not pack_items:
        print("\nNo VFX packs found in source directories.")
        return

    if collisions:
        print(f"\nWARNING VFX key collisions disambiguated: {collisions}")

    pages, rects = _shelf_pack_pages(pack_items, MAX_PAGE)
    page_names: List[str] = []
    page_sizes: List[List[int]] = []
    total_kb = 0.0
    for pi, pg in enumerate(pages):
        pname = f"reworked_vfx_{pi}.png"
        ppath = out_dir / pname
        pg.save(ppath, optimize=True)
        sz_kb = ppath.stat().st_size / 1024.0
        total_kb += sz_kb
        print(f"SAVED {pname}: {pg.size[0]}x{pg.size[1]} ({sz_kb:.1f} KB)")
        page_names.append(pname)
        page_sizes.append([pg.size[0], pg.size[1]])

    clips_out: Dict[str, dict] = {}
    for key in sorted(clip_info_tmp.keys()):
        ci = clip_info_tmp[key]
        rd = rects[key]
        clips_out[key] = {
            "owner": ci["owner"],
            "page": rd["page"],
            "x": rd["x"],
            "y": rd["y"],
            "w": rd["w"],
            "h": rd["h"],
            "cw": ci["cw"],
            "ch": ci["ch"],
            "frames": ci["frames"],
            "fps": ci["fps"],
            "loop": ci["loop"],
        }

    out_json = {
        "pages": page_names,
        "page_sizes": page_sizes,
        "clips": clips_out,
    }
    jpath = out_dir / "reworked_vfx.json"
    jpath.write_text(json.dumps(out_json, indent=2), encoding="utf-8")
    print(f"SAVED {jpath.name} ({jpath.stat().st_size / 1024.0:.1f} KB) | {len(clips_out)} VFX clips | {len(pages)} page(s) | {total_kb:.1f} KB total")


def main() -> None:
    ap = argparse.ArgumentParser(description="Pack reworked fighter & VFX strips into <= 2048x2048 atlas pages.")
    ap.add_argument("--src", nargs="+", type=Path, default=DEFAULT_SRCS, help="One or more source directories with manifest.json")
    ap.add_argument("--out", type=Path, default=OUT_DIR, help="Output assets/arena_kitbash directory")
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    pack_fighters(args.src, args.out)
    pack_vfx(args.src, args.out)


if __name__ == "__main__":
    main()
