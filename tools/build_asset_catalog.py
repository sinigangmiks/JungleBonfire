#!/usr/bin/env python3
"""
Phase 1 Read-Only Unified Asset Catalog & Contact Sheet Generator for Living Realms.
Scans:
  - jungle-bonfire/assets/
  - C:\\Users\\Neian\\Downloads\\MyApps\\asset_vault\\
  - C:\\Users\\Neian\\Downloads\\New Assets\\ (extracts archives to temp folder & cleans up!)

Outputs ONLY inside tools/asset_catalog/ (outside assets/ so APK size is untouched):
  - tools/asset_catalog/catalog.json
  - tools/asset_catalog/sheets/world_npcs.png
  - tools/asset_catalog/sheets/world_buildings_docks_ships.png
  - tools/asset_catalog/sheets/world_nature_cliffs.png
  - tools/asset_catalog/sheets/arena_fighters.png
  - tools/asset_catalog/sheets/ui_icons_vfx.png
"""
from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[1]
ASSET_VAULT = Path(r"C:\Users\Neian\Downloads\MyApps\asset_vault")
NEW_ASSETS = Path(r"C:\Users\Neian\Downloads\New Assets")
OUT_DIR = REPO / "tools" / "asset_catalog"
SHEETS_DIR = OUT_DIR / "sheets"

IMG_EXTS = {".png", ".webp", ".jpg", ".jpeg", ".bmp"}
SKIP_DIRS = {"__MACOSX", ".git", ".godot", "PSD", "ASEPRITE", "AI", "EPS", "Tiled", "Tiled_files"}
ARCHIVE_EXTS = {".zip", ".rar", ".7z"}


def md5_file(path: Path) -> str:
    h = hashlib.md5()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def avg_palette_temp(im: Image.Image) -> str:
    sm = im.convert("RGBA").resize((32, 32), Image.NEAREST)
    arr = np.array(sm, dtype=np.float32)
    mask = arr[:, :, 3] >= 64
    if not mask.any():
        return "neutral"
    r = float(arr[:, :, 0][mask].mean())
    b = float(arr[:, :, 2][mask].mean())
    diff = r - b
    if diff >= 14.0:
        return "warm"
    if diff <= -14.0:
        return "cool"
    return "neutral"


def has_glow_or_shadow_bleed(im: Image.Image) -> bool:
    arr = np.array(im.convert("RGBA"))
    a = arr[:, :, 3]
    total_vis = int(np.sum(a >= 12))
    if total_vis == 0:
        return False
    semi = int(np.sum((a >= 12) & (a < 180)))
    return (semi / float(total_vis)) >= 0.14


def classify_asset(rel_lower: str, root_tag: str, w: int, h: int) -> tuple[str, str]:
    p = rel_lower
    # Category
    if any(k in p for k in ["splash_bg", "loading", "title_art"]):
        cat = "loading_art"
    elif any(k in p for k in ["icon_192", "icon_adaptive", "app_icon"]) or p.endswith("/icon.png"):
        cat = "app_icon"
    elif any(k in p for k in ["v157_vfx", "vfx", "fire effect", "explosion", "fxpack", "magickarrow", "projectile", "bullet", "mini fires", "blood", "shader cylinder", "effect and fx", "/fx/"]):
        cat = "vfx"
    elif any(k in p for k in ["ui_frames", "frame_", "panel_9p", "pill_9p", "parchment", "border", "button", "bubble emotes", "hud_"]):
        cat = "ui_frame"
    elif any(k in p for k in ["rpg_icon", "rpg item", "kyrise", "ic_", "/ui/", "portrait", "emblem_crest", "pwr_"]):
        cat = "icon_ui"
    elif any(k in p for k in ["shipwreck", "boat", "ship", "pirate", "raft", "caravel", "sail"]):
        cat = "ship_wreck"
    elif any(k in p for k in ["dock", "pier", "marina", "harbor", "port", "jetty"]):
        cat = "dock_marina"
    elif any(k in p for k in ["banner", "armorial", "flag", "flying-colors", "seal", "crest"]):
        cat = "banner_prop"
    elif any(k in p for k in ["villager", "npc", "tradefolk", "minifolks", "lively_npc", "citizen", "soldier", "chibi"]):
        cat = "villager_npc"
    elif any(k in p for k in ["monster", "slime", "mimic", "bat", "imp", "demon", "cthulu", "golem", "undead", "executioner", "boar", "deer", "fox", "grouse", "hare", "elk", "animal", "hunt", "farm"]):
        cat = "monster_boss"
    elif any(k in p for k in ["knight", "warrior", "king", "martial", "hero", "wizard", "huntress", "archer", "ranger", "monk", "priestess", "hashashin", "bladekeeper", "arena", "swordman", "fl_warrior", "gladiator", "adventurer"]):
        cat = "gladiator"
    elif any(k in p for k in ["building", "house", "cottage", "hut", "castle", "fortress", "keep", "tower", "mill", "guild", "market", "church", "bakery", "blacksmith", "tavern", "observatory", "village", "ruin", "bridge", "wonder"]):
        cat = "building"
    elif any(k in p for k in ["tree", "flora", "plant", "forest", "bush", "flower", "leaf", "autumn", "crop", "wheat", "grass_prop", "blight"]):
        cat = "tree_flora"
    elif any(k in p for k in ["rock", "stone", "cliff", "mountain", "volcano", "hill", "boulder", "caldera"]):
        cat = "rock_cliff"
    elif any(k in p for k in ["tile", "terrain", "biome", "ocean", "water", "summer_plains", "overworld", "road", "path", "ground", "sand", "snow"]):
        cat = "terrain_tile"
    elif any(k in p for k in ["food", "item", "weapon", "wpn_"]):
        cat = "icon_ui"
    else:
        cat = "building" if max(w, h) >= 32 else "icon_ui"

    # Camera angle
    if cat in ("loading_art", "app_icon"):
        angle = "illustration"
    elif cat in ("ui_frame", "icon_ui"):
        angle = "ui"
    elif cat == "vfx":
        angle = "vfx"
    elif any(k in p for k in ["v15_arena", "v154_fighters", "v1531_crowd", "gothicvania", "rfcastle", "pointclair", "elementals_", "huntress 2", "wizard pack", "mecha-stone", "undead executioner", "monster_creatures", "free_cthulu", "assets3", "fl_warrior", "gandalfhardcore", "free pixel art forest", "free pixel art hill", "plataformer", "darkforest", "minifolksvillagers", "free-villagers"]):
        angle = "side_view"
    elif any(k in p for k in ["top-down", "topdown", "top_down", "overworld", "summer_plains", "tiny-top-down", "tiny world", "lively_npc", "tradefolk", "craftpix", "fortress-top-down", "boss-arena-topdown", "hakon-frostwatch"]):
        angle = "oblique_3_4" if cat in ("building", "villager_npc", "tree_flora", "rock_cliff") else "top_down"
    elif cat in ("building", "tree_flora", "rock_cliff", "dock_marina", "ship_wreck"):
        angle = "oblique_3_4"
    elif cat == "terrain_tile":
        angle = "top_down"
    elif cat in ("gladiator", "monster_boss") and ("arena" in p or root_tag == "new_assets"):
        angle = "side_view"
    elif cat == "villager_npc":
        angle = "oblique_3_4"
    else:
        angle = "unknown"

    return cat, angle


def extract_loading_palette() -> dict[str, Any]:
    sp_path = REPO / "assets" / "branding" / "splash_bg.png"
    im = Image.open(sp_path).convert("RGB").resize((256, 144), Image.BILINEAR)
    q = im.quantize(colors=24, method=Image.MEDIANCUT)
    pal = q.getpalette()
    counts = Counter(q.getdata())
    swatches = []
    for idx, cnt in counts.most_common(24):
        r, g, b = pal[idx * 3], pal[idx * 3 + 1], pal[idx * 3 + 2]
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        swatches.append({
            "hex": f"#{r:02X}{g:02X}{b:02X}",
            "rgb": [r, g, b],
            "lum": round(lum, 1),
            "pct": round(cnt * 100.0 / (256 * 144), 2),
        })

    # Bucket semantic UI tones from splash palette
    def pick_closest(target: tuple[int, int, int]) -> dict[str, Any]:
        return min(swatches, key=lambda s: sum((s["rgb"][i] - target[i]) ** 2 for i in range(3)))

    return {
        "source": "assets/branding/splash_bg.png",
        "size": list(Image.open(sp_path).size),
        "dominant_swatches": swatches[:12],
        "ui_roles": {
            "obsidian": pick_closest((18, 16, 14)),
            "dark_stone": pick_closest((62, 56, 50)),
            "warm_stone": pick_closest((120, 106, 88)),
            "warm_brass": pick_closest((176, 132, 62)),
            "lantern_gold": pick_closest((242, 194, 88)),
        },
    }


def extract_new_assets_archives(tmp_root: Path) -> list[str]:
    notes: list[str] = []
    if not NEW_ASSETS.exists():
        return notes
    for item in sorted(NEW_ASSETS.iterdir()):
        if item.is_file() and item.suffix.lower() in ARCHIVE_EXTS:
            dest = tmp_root / item.stem
            dest.mkdir(parents=True, exist_ok=True)
            # Use Windows built-in tar.exe for zip/rar/7z; fallback zipfile for .zip
            ok = False
            if item.suffix.lower() == ".zip":
                import zipfile
                try:
                    with zipfile.ZipFile(item, "r") as zf:
                        zf.extractall(dest)
                    ok = True
                except Exception as e:
                    notes.append(f"zip_fail:{item.name}:{e}")
            else:
                try:
                    res = subprocess.run(
                        ["tar", "-xf", str(item), "-C", str(dest)],
                        capture_output=True, text=True, timeout=60,
                    )
                    if res.returncode == 0 and any(dest.rglob("*")):
                        ok = True
                    else:
                        notes.append(f"tar_skip:{item.name}:rc={res.returncode}:{res.stderr.strip()[:120]}")
                except Exception as e:
                    notes.append(f"tar_err:{item.name}:{e}")
            if ok:
                notes.append(f"extracted:{item.name}")
    return notes


def scan_root(root: Path, root_tag: str, seen_md5: dict[str, str], entries: list[dict[str, Any]], pack_agg: dict[str, dict[str, Any]]) -> None:
    if not root.exists():
        return
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        dp = Path(dirpath)
        for fn in sorted(filenames):
            ext = Path(fn).suffix.lower()
            if ext not in IMG_EXTS:
                continue
            fp = dp / fn
            try:
                rel = fp.relative_to(root).as_posix()
            except Exception:
                continue
            # Skip huge raw audio bundle covers etc.
            rel_low = rel.lower()
            if "sonniss" in rel_low or "music pack" in rel_low:
                continue

            try:
                digest = md5_file(fp)
                with Image.open(fp) as im:
                    w, h = im.size
                    temp = avg_palette_temp(im)
                    bleed = has_glow_or_shadow_bleed(im)
            except Exception:
                continue

            if root_tag == "repo_assets":
                if any(k in rel_low for k in ["v15_arena/", "arena_kitbash/"]):
                    status = "active_arena"
                else:
                    status = "active_world"
            else:
                status = "duplicate" if digest in seen_md5 else "unused"

            dup_of = seen_md5.get(digest)
            if digest not in seen_md5:
                seen_md5[digest] = f"{root_tag}:{rel}"

            cat, angle = classify_asset(rel_low, root_tag, w, h)
            parts = rel.split("/")
            pack_key = f"{root_tag}/" + ("/".join(parts[:2]) if root_tag == "asset_vault" and len(parts) >= 2 else parts[0])

            # Frame estimate for horizontal strips
            total_frames = max(1, w // h) if (w >= h * 2 and h <= 256 and w % h == 0) else 1
            entry = {
                "source_path": f"{root_tag}:{rel}",
                "abs_path": str(fp),
                "pack": pack_key,
                "status": status,
                "duplicate_of": dup_of if status == "duplicate" else None,
                "md5": digest,
                "camera_angle": angle,
                "category": cat,
                "frame_size": [w // total_frames if total_frames > 1 else w, h],
                "sheet_size": [w, h],
                "clip_names": [Path(fn).stem],
                "total_frames": total_frames,
                "avg_palette_temp": temp,
                "has_glow_or_shadow_bleed": bleed,
            }
            entries.append(entry)

            pa = pack_agg.setdefault(pack_key, {
                "pack": pack_key,
                "root": root_tag,
                "files": 0,
                "duplicates": 0,
                "categories": Counter(),
                "angles": Counter(),
                "temps": Counter(),
                "statuses": Counter(),
                "bleed_count": 0,
                "sample_paths": [],
                "sample_sizes": [],
            })
            pa["files"] += 1
            if status == "duplicate":
                pa["duplicates"] += 1
            pa["categories"][cat] += 1
            pa["angles"][angle] += 1
            pa["temps"][temp] += 1
            pa["statuses"][status] += 1
            if bleed:
                pa["bleed_count"] += 1
            if len(pa["sample_paths"]) < 3:
                pa["sample_paths"].append(str(fp))
                pa["sample_sizes"].append([w, h])


def make_contact_sheet(title: str, items: list[tuple[str, str]], out_path: Path, cell_w: int = 160, cell_h: int = 140, cols: int = 10) -> None:
    if not items:
        return
    items = items[: cols * 10]
    rows = (len(items) + cols - 1) // cols
    pad = 16
    hdr = 42
    im_out = Image.new("RGBA", (pad * 2 + cols * cell_w, pad * 2 + hdr + rows * cell_h), (20, 16, 14, 255))
    dr = ImageDraw.Draw(im_out)
    try:
        fh = ImageFont.truetype("arial.ttf", 20)
        fl = ImageFont.truetype("arial.ttf", 10)
    except Exception:
        fh = ImageFont.load_default()
        fl = fh
    dr.text((pad, 10), f"{title} ({len(items)} items)", fill=(246, 214, 128, 255), font=fh)

    for i, (label, path_str) in enumerate(items):
        r = i // cols
        c = i % cols
        x = pad + c * cell_w
        y = pad + hdr + r * cell_h
        dr.rectangle([x + 2, y + 2, x + cell_w - 2, y + cell_h - 2], fill=(32, 26, 22, 255), outline=(68, 54, 40, 255))
        try:
            sp = Image.open(path_str).convert("RGBA")
            # If wide horizontal strip, crop first frame for thumbnail clarity
            if sp.width >= sp.height * 2.2 and sp.height <= 256:
                fw = min(sp.width, max(sp.height, sp.width // max(2, sp.width // sp.height)))
                sp = sp.crop((0, 0, fw, sp.height))
            max_tw = cell_w - 16
            max_th = cell_h - 34
            scale = min(max_tw / max(1, sp.width), max_th / max(1, sp.height))
            if scale > 1.0:
                scale = min(4.0, float(max(1, int(scale))))
            tw = max(1, int(round(sp.width * scale)))
            th = max(1, int(round(sp.height * scale)))
            sp = sp.resize((tw, th), Image.NEAREST if sp.height <= 128 else Image.BILINEAR)
            tx = x + (cell_w - tw) // 2
            ty = y + 8 + (max_th - th) // 2
            im_out.alpha_composite(sp, (tx, ty))
        except Exception:
            pass
        dr.text((x + 6, y + cell_h - 22), label[:24], fill=(214, 202, 180, 255), font=fl)

    im_out.save(out_path)
    print(f"Wrote {out_path} ({im_out.size[0]}x{im_out.size[1]})")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    SHEETS_DIR.mkdir(parents=True, exist_ok=True)

    palette = extract_loading_palette()

    seen_md5: dict[str, str] = {}
    entries: list[dict[str, Any]] = []
    pack_agg: dict[str, dict[str, Any]] = {}

    tmp_root = Path(tempfile.mkdtemp(prefix="lr_new_assets_"))
    archive_notes: list[str] = []
    try:
        # Scan active repo assets FIRST so external matches are flagged as duplicates!
        scan_root(REPO / "assets", "repo_assets", seen_md5, entries, pack_agg)
        scan_root(ASSET_VAULT, "asset_vault", seen_md5, entries, pack_agg)
        archive_notes = extract_new_assets_archives(tmp_root)
        # Also copy loose PNGs in NEW_ASSETS root into tmp_root scan via direct scan
        scan_root(NEW_ASSETS, "new_assets", seen_md5, entries, pack_agg)
        scan_root(tmp_root, "new_assets_zip", seen_md5, entries, pack_agg)

        # Build grouped contact sheets while tmp_root still exists!
        def pick_items(cats: set[str], limit: int = 80, prefer_angles: set[str] | None = None) -> list[tuple[str, str]]:
            out: list[tuple[str, str]] = []
            seen_lbl = set()
            # Prefer repo_assets first, then unique non-duplicate external samples
            ranked = sorted(entries, key=lambda e: (0 if e["status"].startswith("active") else (1 if e["status"] == "unused" else 2), e["source_path"]))
            for e in ranked:
                if e["category"] not in cats:
                    continue
                if e["status"] == "duplicate":
                    continue
                if prefer_angles and e["camera_angle"] not in prefer_angles:
                    continue
                lbl = Path(e["abs_path"]).stem
                key = (e["pack"], lbl)
                if key in seen_lbl:
                    continue
                seen_lbl.add(key)
                tag = "[A]" if e["status"].startswith("active") else "[U]"
                out.append((f"{tag} {lbl}", e["abs_path"]))
                if len(out) >= limit:
                    break
            return out

        make_contact_sheet("World NPCs & Villagers", pick_items({"villager_npc"}, 80), SHEETS_DIR / "world_npcs.png")
        make_contact_sheet("Buildings, Docks & Ships", pick_items({"building", "dock_marina", "ship_wreck"}, 90), SHEETS_DIR / "world_buildings_docks_ships.png")
        make_contact_sheet("Nature, Trees, Rocks & Cliffs", pick_items({"tree_flora", "rock_cliff"}, 80), SHEETS_DIR / "world_nature_cliffs.png")
        make_contact_sheet("Arena Fighters & Monsters", pick_items({"gladiator", "monster_boss"}, 90, {"side_view"}), SHEETS_DIR / "arena_fighters.png")
        make_contact_sheet("UI Frames, Icons, Banners & VFX", pick_items({"ui_frame", "icon_ui", "banner_prop", "vfx"}, 90), SHEETS_DIR / "ui_icons_vfx.png")
    finally:
        shutil.rmtree(tmp_root, ignore_errors=True)

    # Build pack summary JSON
    packs_summary = []
    for k, pa in sorted(pack_agg.items()):
        packs_summary.append({
            "pack": pa["pack"],
            "root": pa["root"],
            "files": pa["files"],
            "duplicates": pa["duplicates"],
            "dominant_category": pa["categories"].most_common(1)[0][0] if pa["categories"] else "unknown",
            "dominant_angle": pa["angles"].most_common(1)[0][0] if pa["angles"] else "unknown",
            "dominant_temp": pa["temps"].most_common(1)[0][0] if pa["temps"] else "neutral",
            "statuses": dict(pa["statuses"]),
            "bleed_count": pa["bleed_count"],
            "sample_sizes": pa["sample_sizes"],
        })

    # Strip abs_path (may point to cleaned temp dir) before persisting
    clean_entries = []
    for e in entries:
        ce = {k: v for k, v in e.items() if k != "abs_path"}
        clean_entries.append(ce)

    by_status = Counter(e["status"] for e in clean_entries)
    by_angle = Counter(e["camera_angle"] for e in clean_entries)
    by_category = Counter(e["category"] for e in clean_entries)

    ui_packs = [p for p in packs_summary if p["dominant_category"] in ("ui_frame", "icon_ui")]

    catalog = {
        "summary": {
            "total_images_scanned": len(clean_entries),
            "by_status": dict(by_status),
            "by_camera_angle": dict(by_angle),
            "by_category": dict(by_category),
            "total_packs": len(packs_summary),
            "archive_notes": archive_notes,
        },
        "loading_screen_palette": palette,
        "ui_icon_packs": ui_packs,
        "packs": packs_summary,
        "entries": clean_entries,
    }

    out_json = OUT_DIR / "catalog.json"
    out_json.write_text(json.dumps(catalog, indent=2), encoding="utf-8")
    print(f"Wrote {out_json} ({len(clean_entries)} entries across {len(packs_summary)} packs)")
    print("SUMMARY STATUS:", dict(by_status))
    print("SUMMARY ANGLES:", dict(by_angle))
    print("SUMMARY CATS:", dict(by_category))
    print("UI PACKS:", len(ui_packs))
    print("ARCHIVE NOTES:", archive_notes)
    print("LOADING PALETTE ROLES:", json.dumps(palette["ui_roles"], indent=2))


if __name__ == "__main__":
    main()
