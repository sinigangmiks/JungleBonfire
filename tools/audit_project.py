#!/usr/bin/env python3
"""Living Realms reusable static project auditor.

Scans all active .gd, .tscn, .tres, .gdshader, project.godot, and export_presets.cfg
files inside jungle-bonfire/ (never modifying anything) and checks:
  1. Direct res://, preload(), load(), and ext_resource references.
  2. Dynamic asset registries in AssetAtlas.gd, WorldGen.gd, WorldObserverRenderer.gd,
     WorldSim.gd, WorldSimMain.gd, PixelTheme.gd, AudioSystem.gd, and ArtFactory.gd
     (PROP_FILES, OCEAN_FILES, RUIN_FILES, EXTRA_PROP_FILES, BIOME_TEX_FILES,
      GLOW_FILES, POWER_TEX_FILES, UI_ICON_FILES, V9_BUILDING_FILES,
      BUILDING_POOL_BY_RACE, POWER_IDS, BRIDGE_STYLES/DIRS, cit_*, v10_*, v11_*,
      farm/*, branding/*, bridges/*, ui/*, ui_frames/*, fx/*, wonders/*, rocks/*,
      blight/*, races/*, enemies/*, animals/*, tiles/*, npcs/*, audio/*, fonts/*).
  3. class_name uniqueness and dangling references to removed legacy classes.
  4. Scene (.tscn) integrity: format=3, load_steps count, ext_resource paths,
     and NodePath ($... / get_node()) validation against paired scripts.
  5. Forbidden rendering/runtime tokens and GLES3 shader balance/safety.
  6. Version sync across project.godot, export_presets.cfg, GameConstants.gd,
     WorldSimMain.tscn, plus SaveManager SAVE_SCHEMA_VERSION readout.
  7. Project hygiene (__pycache__ / *.pyc) and optional unused-PNG report.

Usage:
  python tools/audit_project.py
  python tools/audit_project.py --report-unused
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path
from typing import Dict, List, Set, Tuple

ROOT = Path(__file__).resolve().parent.parent

ACTIVE_ROOT_FILES = [
    "project.godot",
    "export_presets.cfg",
    "default_env.tres",
]

ACTIVE_EXPLICIT_FILES = [
    "src/autoload/GameConstants.gd",
    "src/autoload/GameProportions.gd",
    "src/autoload/SaveManager.gd",
    "src/autoload/Updater.gd",
    "src/autoload/SimManager.gd",
    "src/autoload/ArtFactory.gd",
    "src/autoload/DebugHUD.gd",
    "src/systems/AudioSystem.gd",
    "src/ui/PixelTheme.gd",
    "src/ui/UITheme.gd",
    "src/ui/ColiseumModal.gd",
    "src/ui/UpdateModal.gd",
    "src/ui/UpdateModal.tscn",
]

KNOWN_LEGACY_CLASSES = {
    "JungleBuilding",
    "JungleEnemy",
    "EntityPool",
    "JungleExpedition",
    "JungleGridMap",
    "JungleVillager",
    "CombatSystem",
    "EconomySystem",
    "ObjectiveSystem",
    "SpawnSystem",
    "TimeLightSystem",
    "GameHUD",
    "InspectorSheet",
    "ShiftSheet",
    "ThemeFactory",
    "WorldRenderer",
}

ASSET_DIRS_OF_INTEREST = [
    "animals",
    "audio",
    "blight",
    "branding",
    "bridges",
    "buildings",
    "enemies",
    "farm",
    "fonts",
    "fx",
    "npcs",
    "ocean",
    "props",
    "races",
    "rocks",
    "ruins",
    "shaders",
    "sheets",
    "tiles",
    "trees",
    "ui",
    "ui_frames",
    "v15_arena",
    "v15_macro",
    "wonders",
]

FORBIDDEN_GLOBAL_TOKENS = [
    "PointLight2D",
    "GPUParticles2D",
    "hint_screen_texture",
    "SCREEN_TEXTURE",
    "npc01_sheet",
]

FORBIDDEN_SHADER_TOKENS = [
    "hint_screen_texture",
    "SCREEN_TEXTURE",
    "textureLod",
]

SCENE_SCRIPT_PAIRS = [
    ("src/world/WorldSimMain.tscn", "src/world/WorldSimMain.gd"),
    ("src/ui/UpdateModal.tscn", "src/ui/UpdateModal.gd"),
]


def rel_posix(p: Path) -> str:
    return p.relative_to(ROOT).as_posix()


def read_text(p: Path) -> str:
    return p.read_text(encoding="utf-8", errors="replace")


def strip_gd_comment(line: str) -> str:
    """Strip # comments outside string literals."""
    in_s = False
    in_d = False
    esc = False
    for idx, ch in enumerate(line):
        if esc:
            esc = False
            continue
        if ch == "\\":
            esc = True
            continue
        if ch == "'" and not in_d:
            in_s = not in_s
        elif ch == '"' and not in_s:
            in_d = not in_d
        elif ch == "#" and not in_s and not in_d:
            return line[:idx]
    return line


def strip_c_comments(text: str) -> str:
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//.*", "", text)
    return text


def res_exists(res_path: str) -> bool:
    if not res_path.startswith("res://"):
        return True
    sub = res_path[len("res://"):].strip()
    if not sub:
        return True
    return (ROOT / sub).exists()


def discover_active_files() -> List[Path]:
    found: List[Path] = []
    seen: Set[str] = set()

    def add(p: Path) -> None:
        if p.is_file():
            key = rel_posix(p)
            if key not in seen:
                seen.add(key)
                found.append(p)

    for rp in ACTIVE_ROOT_FILES + ACTIVE_EXPLICIT_FILES:
        add(ROOT / rp)

    for sub in ["src/world", "assets/shaders"]:
        dp = ROOT / sub
        if dp.is_dir():
            for p in sorted(dp.rglob("*")):
                if p.suffix in {".gd", ".tscn", ".tres", ".gdshader"}:
                    add(p)

    # Also pick up any autoload/core/systems/ui files that still exist (when checking before deletion)
    return found


def discover_all_src_files() -> List[Path]:
    out: List[Path] = []
    src = ROOT / "src"
    if src.is_dir():
        for p in sorted(src.rglob("*")):
            if p.is_file() and p.suffix in {".gd", ".tscn", ".tres"}:
                out.append(p)
    return out


def extract_gd_const_block(text: str, const_name: str) -> str:
    m = re.search(rf"const\s+{re.escape(const_name)}\b[^=\n]*:?\s*=\s*([\[{{])", text)
    if not m:
        return ""
    opener = m.group(1)
    closer = "]" if opener == "[" else "}"
    start = m.end() - 1
    depth = 0
    in_str = False
    esc = False
    for i in range(start, len(text)):
        ch = text[i]
        if esc:
            esc = False
            continue
        if ch == "\\" and in_str:
            esc = True
            continue
        if ch == '"':
            in_str = not in_str
            continue
        if in_str:
            continue
        if ch == opener:
            depth += 1
        elif ch == closer:
            depth -= 1
            if depth == 0:
                return text[start:i + 1]
    return ""


def parse_string_literals(block: str) -> List[str]:
    cleaned_lines = [strip_gd_comment(ln) for ln in block.splitlines()]
    return re.findall(r'"([^"]+)"', "\n".join(cleaned_lines))


def check_res_refs(active_files: List[Path], errors: List[str], warnings: List[str]) -> Set[str]:
    """Validate direct res:// references and return set of referenced repo-relative paths."""
    referenced: Set[str] = set()
    res_pat = re.compile(r'res://([^"\'\s\)\],;}]+)')
    preload_pat = re.compile(r'\b(?:preload|load)\s*\(\s*"(res://[^"]+)"\s*\)')

    for p in active_files:
        rp = rel_posix(p)
        text = read_text(p)
        lines = text.splitlines()
        for ln_no, raw in enumerate(lines, 1):
            if p.suffix == ".gd":
                code = strip_gd_comment(raw)
            elif p.suffix == ".gdshader":
                code = re.sub(r"//.*", "", raw)
            elif p.name == "project.godot" or p.suffix == ".cfg":
                code = raw if not raw.lstrip().startswith(";") else ""
            else:
                code = raw

            for m in res_pat.finditer(code):
                sub = m.group(1)
                # Ignore format string templates or directory prefixes ending with '/'
                if "%" in sub or "{" in sub or sub.endswith("/"):
                    continue
                # Strip trailing punctuation edge cases
                sub_clean = sub.rstrip(".,:")
                target = ROOT / sub_clean
                if not target.exists():
                    errors.append(f"[res:// missing] {rp}:{ln_no} -> res://{sub_clean}")
                else:
                    referenced.add(sub_clean.replace("\\", "/"))

            if p.suffix == ".gd":
                for pm in preload_pat.finditer(code):
                    rpath = pm.group(1)
                    if "%" not in rpath and not rpath.endswith("/"):
                        sub_clean = rpath[len("res://"):]
                        if not (ROOT / sub_clean).exists():
                            errors.append(f"[preload/load missing] {rp}:{ln_no} -> {rpath}")
                        else:
                            referenced.add(sub_clean)

    # Specifically validate key project.godot entries
    pg = ROOT / "project.godot"
    if pg.exists():
        ptxt = read_text(pg)
        for key in ["config/icon", "run/main_scene", "boot_splash/image", "environment/defaults/default_environment"]:
            km = re.search(rf'{re.escape(key)}="res://([^"]+)"', ptxt)
            if km:
                sub = km.group(1)
                if not (ROOT / sub).exists():
                    errors.append(f"[project.godot missing] {key} -> res://{sub}")
                else:
                    referenced.add(sub)
        for am in re.finditer(r'^\s*\w+="?\*?res://([^"\n]+)"?', ptxt, re.M):
            sub = am.group(1)
            if not (ROOT / sub).exists():
                errors.append(f"[autoload missing] project.godot -> res://{sub}")
            else:
                referenced.add(sub)

    return referenced


def collect_asset_atlas_refs(errors: List[str], warnings: List[str]) -> Tuple[Set[str], Dict[str, int]]:
    """Expand all AssetAtlas.gd registries, dynamic animation specs, FX strips, and World* building/road/farm pools."""
    referenced: Set[str] = set()
    stats: Dict[str, int] = {}

    def record(rel_asset: str, label: str, required: bool = True) -> None:
        rel_asset = rel_asset.lstrip("/")
        if not rel_asset.startswith("assets/"):
            full_rel = "assets/" + rel_asset
        else:
            full_rel = rel_asset
        p = ROOT / full_rel
        if p.exists():
            referenced.add(full_rel)
        elif required:
            errors.append(f"[asset missing:{label}] res://{full_rel}")
        else:
            warnings.append(f"[optional asset missing:{label}] res://{full_rel}")

    atlas_path = ROOT / "src/world/AssetAtlas.gd"
    if atlas_path.exists():
        atxt = read_text(atlas_path)

        # 1. Dict/Array registries
        for cname in [
            "PROP_FILES",
            "OCEAN_FILES",
            "RUIN_FILES",
            "EXTRA_PROP_FILES",
            "GLOW_FILES",
            "POWER_TEX_FILES",
            "BIOME_TEX_FILES",
            "UI_ICON_FILES",
        ]:
            blk = extract_gd_const_block(atxt, cname)
            vals: List[str] = []
            if blk.startswith("{"):
                for vm in re.finditer(r':\s*"([^"]+)"', "\n".join(strip_gd_comment(l) for l in blk.splitlines())):
                    vals.append(vm.group(1))
            elif blk.startswith("["):
                vals = parse_string_literals(blk)
            stats[cname] = len(vals)
            for v in vals:
                record(v, cname)

        # V9_BUILDING_FILES live in assets/buildings/
        v9_blk = extract_gd_const_block(atxt, "V9_BUILDING_FILES")
        v9_vals = parse_string_literals(v9_blk)
        stats["V9_BUILDING_FILES"] = len(v9_vals)
        for fn in v9_vals:
            record("buildings/" + fn, "V9_BUILDING_FILES")

        # POWER_IDS -> assets/ui_frames/pwr_<id>.png
        pids = parse_string_literals(extract_gd_const_block(atxt, "POWER_IDS"))
        stats["POWER_IDS"] = len(pids)
        for pid in pids:
            record(f"ui_frames/pwr_{pid}.png", "POWER_IDS")

        # BRIDGE_STYLES x BRIDGE_DIRS -> assets/bridges/<style>_<dir>.png
        bstyles = parse_string_literals(extract_gd_const_block(atxt, "BRIDGE_STYLES"))
        bdirs = parse_string_literals(extract_gd_const_block(atxt, "BRIDGE_DIRS"))
        stats["BRIDGES"] = len(bstyles) * len(bdirs)
        for bs in bstyles:
            for bd in bdirs:
                record(f"bridges/{bs}_{bd}.png", "BRIDGES")

        # Roads: v9_road0..4.png (+ fallback road%d_fill.png), v11_road_atlas.png if referenced
        for i in range(5):
            v9r = f"assets/tiles/roads/v9_road{i}.png"
            legacy_r = f"assets/tiles/roads/road{i}_fill.png"
            if (ROOT / v9r).exists():
                referenced.add(v9r)
            elif (ROOT / legacy_r).exists():
                referenced.add(legacy_r)
            else:
                errors.append(f"[asset missing:roads] neither res://{v9r} nor res://{legacy_r} exists")
        for tile_rel in ["tiles/cobble_fill.png", "tiles/slate_fill.png", "tiles/ruin_fill.png"]:
            record(tile_rel, "tiles")

        # Tufts 0..5
        for i in range(6):
            record(f"tiles/details/tuft_{i}.png", "tufts")

        # Rocks rock1..8 _{big,med}.png (keep _sm checked separately in ArtFactory)
        for idx in range(1, 9):
            for tag in ["big", "med"]:
                record(f"rocks/rock{idx}_{tag}.png", "rocks", required=True)

        # npcs/rpg_npcs.png
        if '"npcs/rpg_npcs.png"' in atxt:
            record("npcs/rpg_npcs.png", "rpg_npcs")

        # Leaders, champs, cultists, orcs, vamps, slimes
        for r_i in range(4):
            record(f"races/leader_r{r_i}.png", "leaders")
            for act in ["walk", "idle", "atk"]:
                record(f"races/champ_r{r_i}_{act}.png", "champs")
        for c_i in range(2, 7):
            for act in ["walk", "idle", "pray"]:
                record(f"races/cultist{c_i}_{act}.png", "cultists")
        for o_i in range(1, 4):
            for act in ["idle", "walk", "attack"]:
                record(f"races/orc{o_i}_{act}.png", "orcs")
        for v_i in range(1, 4):
            for act in ["idle", "walk", "attack"]:
                record(f"races/vamp{v_i}_{act}.png", "vamps")
        for s_i in range(1, 4):
            for act in ["idle", "walk", "attack"]:
                record(f"enemies/slime{s_i}_{act}.png", "slimes")

        # Hakon & variants
        for hk in ["hakon", "hakon_ember"]:
            for act in ["idle", "walk", "atk"]:
                record(f"races/{hk}_{act}.png", "hakon")

        # Swordsman levels 1..3
        for sw_i in range(1, 4):
            for act in ["idle", "walk", "attack"]:
                record(f"races/swordsman_lvl{sw_i}_{act}.png", "swordsman")

        # Palette-edited race & enemy variants
        for orc_v in ["orc_blood", "orc_ash"]:
            for act in ["idle", "walk", "atk"]:
                record(f"races/{orc_v}_{act}.png", "orc_var")
        for vamp_v in ["vamp_gold", "vamp_frost"]:
            for act in ["idle", "walk", "atk"]:
                record(f"races/{vamp_v}_{act}.png", "vamp_var")
        for cv in ["cult_blight", "cult_ember"]:
            for act in ["idle", "walk", "pray"]:
                record(f"races/{cv}_{act}.png", "cult_var")
        for chv in ["champ_chaos", "champ_dawn"]:
            for act in ["idle", "walk", "atk"]:
                record(f"races/{chv}_{act}.png", "champ_var")
        for slv in ["slime_magma", "slime_void"]:
            for act in ["idle", "walk", "atk"]:
                record(f"enemies/{slv}_{act}.png", "slime_var")

        # assets2 TopDownSoldiers
        for a2_id in [
            "a2_vanguard_gold", "a2_vanguard_iron", "a2_vanguard_blood", "a2_vanguard_void",
            "a2_armored_sylvan", "a2_armored_iron", "a2_armored_crimson",
            "a2_rifle_ash", "a2_rifle_gold",
            "a2_classic_scout", "a2_classic_blight",
        ]:
            for act in ["idle", "walk", "atk"]:
                record(f"races/{a2_id}_{act}.png", "a2_soldiers")

        # v10 citizens: cit_{hum,syl,irn}_{0..5}_{idle,walk}.png
        cit_count = 0
        for fam in ["hum", "syl", "irn"]:
            for ci in range(6):
                for act in ["idle", "walk"]:
                    record(f"races/cit_{fam}_{ci}_{act}.png", "cit_*")
                    cit_count += 1
        stats["cit_*"] = cit_count

        # v10 mutants & bosses
        mut_count = 0
        for mid in ["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape", "apex_alpha"]:
            for act in ["idle", "walk", "atk"]:
                record(f"enemies/v10_{mid}_{act}.png", "v10_mutants")
                mut_count += 1
        stats["v10_mutants"] = mut_count

        # v10 wildlife
        wild_count = 0
        for wid, mv_tag in [
            ("boar", "run"), ("ember_boar", "run"),
            ("deer", "run"), ("white_elk", "run"), ("golden_deer", "run"),
            ("fox", "run"), ("arctic_fox", "run"), ("desert_fox", "run"),
            ("hare", "run"), ("snow_hare", "run"),
            ("grouse", "flight"), ("sand_grouse", "flight"), ("raven_grouse", "flight"),
        ]:
            for act in ["idle", "walk", mv_tag]:
                record(f"animals/v10_{wid}_{act}.png", "v10_wildlife")
                wild_count += 1
        stats["v10_wildlife"] = wild_count

        # Farm animals
        farm_animals = ["bull", "calf", "sheep", "lamb", "piglet", "rooster", "turkey", "chick"]
        for fa in farm_animals:
            record(f"farm/{fa}.png", "farm/*")
        stats["farm/*"] = len(farm_animals)

        # FX strips (parse dynamically from _load_fx_strips)
        fx_hits = re.findall(r'\["([^"]+)",\s*"((?:fx|wonders)/[^"]+\.png)"', atxt)
        stats["fx_strips"] = len(fx_hits)
        for _key, rel in fx_hits:
            record(rel, "fx_strips")

        # Also catch any literal v11_*.png / v10_*.png / v9_*.png paths with '/' inside AssetAtlas.gd
        for m in re.finditer(r'"([a-z0-9_]+/[a-z0-9_/]*v(?:9|10|11)_[a-z0-9_]+\.png)"', atxt):
            record(m.group(1), "AssetAtlas_v9_11_literal")

        # v15.0.0 V15_MACRO_FILES registry
        v15_blk = extract_gd_const_block(atxt, "V15_MACRO_FILES")
        v15_entries = re.findall(r'"([^"]+)"\s*:\s*"([^"]+)"', "\n".join(strip_gd_comment(l) for l in v15_blk.splitlines()))
        stats["V15_MACRO_FILES"] = len(v15_entries)
        v15_filenames: Set[str] = set()
        for _mkey, mfn in v15_entries:
            v15_filenames.add(mfn)
            record(f"v15_macro/{mfn}", "V15_MACRO_FILES")
        macro_dir = ROOT / "assets" / "v15_macro"
        if macro_dir.is_dir():
            for fp in sorted(macro_dir.glob("*.png")):
                if fp.name not in v15_filenames:
                    warnings.append(f"[v15_macro orphan] assets/v15_macro/{fp.name} not registered in AssetAtlas.V15_MACRO_FILES")
        elif v15_entries:
            errors.append("[v15_macro missing] assets/v15_macro directory does not exist")

        # v15.0.0 V15_ARENA manifest.json integrity & 8 MB budget check
        arena_dir = ROOT / "assets" / "v15_arena"
        manifest_path = arena_dir / "manifest.json"
        if arena_dir.is_dir():
            arena_files = [f for f in arena_dir.rglob("*") if f.is_file()]
            arena_bytes = sum(f.stat().st_size for f in arena_files)
            arena_mb = arena_bytes / (1024.0 * 1024.0)
            stats["v15_arena_KB"] = int(round(arena_bytes / 1024.0))
            if arena_bytes > 8 * 1024 * 1024:
                warnings.append(f"[v15_arena budget] assets/v15_arena/ is {arena_mb:.2f} MB (exceeds 8 MB cap)")
            if not manifest_path.is_file():
                errors.append("[v15_arena manifest missing] res://assets/v15_arena/manifest.json")
            else:
                try:
                    manifest_data = json.loads(read_text(manifest_path))
                except Exception as exc:
                    errors.append(f"[v15_arena manifest invalid JSON] {exc}")
                    manifest_data = {}
                if not isinstance(manifest_data, dict):
                    errors.append("[v15_arena manifest schema] root JSON value must be an object")
                    manifest_data = {}
                stats["v15_arena_fighters"] = len(manifest_data)
                referenced_arena: Set[str] = set()
                for fid, entry in manifest_data.items():
                    if not isinstance(entry, dict):
                        errors.append(f"[v15_arena manifest] fighter '{fid}' entry must be an object")
                        continue
                    fw = entry.get("frame_w", 0)
                    fh = entry.get("frame_h", 0)
                    if not isinstance(fw, int) or fw <= 0 or not isinstance(fh, int) or fh <= 0:
                        errors.append(f"[v15_arena manifest] fighter '{fid}' has invalid frame_w/frame_h ({fw}x{fh})")
                    port_fn = str(entry.get("portrait", ""))
                    if not port_fn:
                        errors.append(f"[v15_arena manifest] fighter '{fid}' missing portrait filename")
                    else:
                        referenced_arena.add(port_fn)
                        record(f"v15_arena/{port_fn}", f"v15_arena:{fid}:portrait")
                    clips = entry.get("clips", {})
                    if not isinstance(clips, dict) or not clips:
                        errors.append(f"[v15_arena manifest] fighter '{fid}' missing clips dict")
                        continue
                    for cname, cmeta in clips.items():
                        if not isinstance(cmeta, dict):
                            errors.append(f"[v15_arena manifest] fighter '{fid}' clip '{cname}' must be an object")
                            continue
                        cfn = str(cmeta.get("file", ""))
                        cfr = cmeta.get("frames", 0)
                        cfps = cmeta.get("fps", 0)
                        cloop = cmeta.get("loop", None)
                        if not cfn:
                            errors.append(f"[v15_arena manifest] fighter '{fid}' clip '{cname}' missing file")
                        else:
                            referenced_arena.add(cfn)
                            record(f"v15_arena/{cfn}", f"v15_arena:{fid}:{cname}")
                        if not isinstance(cfr, int) or cfr <= 0:
                            errors.append(f"[v15_arena manifest] fighter '{fid}' clip '{cname}' invalid frames={cfr!r}")
                        if not isinstance(cfps, (int, float)) or cfps <= 0:
                            errors.append(f"[v15_arena manifest] fighter '{fid}' clip '{cname}' invalid fps={cfps!r}")
                        if not isinstance(cloop, bool):
                            errors.append(f"[v15_arena manifest] fighter '{fid}' clip '{cname}' loop must be boolean")
                for fp in sorted(arena_dir.glob("*.png")):
                    if fp.name not in referenced_arena:
                        warnings.append(f"[v15_arena orphan] assets/v15_arena/{fp.name} not referenced in manifest.json")
        elif "V15_ARENA_MANIFEST_PATH" in atxt:
            errors.append("[v15_arena missing] assets/v15_arena directory does not exist")

        # Check V15_MACRO_FILES dead keys (keys not referenced by literal name in other src/world/*.gd scripts)
        if v15_entries:
            other_gd_texts: List[str] = []
            for gd_p in sorted((ROOT / "src").rglob("*.gd")):
                if gd_p.resolve() == atlas_path.resolve():
                    continue
                other_gd_texts.append(read_text(gd_p))
            combined_other = "\n".join(other_gd_texts)
            dead_v15_keys = [mkey for mkey, _mfn in v15_entries if f'"{mkey}"' not in combined_other]
            # Also handle dynamic "tree_sep_%d" or "dog_" usage so we don't spam false positives
            if '"tree_sep_"' in combined_other or '"tree_sep_%' in combined_other:
                dead_v15_keys = [k for k in dead_v15_keys if not k.startswith("tree_sep_")]
            if '"dog_"' in combined_other or '"dog_%' in combined_other:
                dead_v15_keys = [k for k in dead_v15_keys if not k.startswith("dog_")]
            stats["V15_MACRO_dead_keys"] = len(dead_v15_keys)
            if dead_v15_keys:
                warnings.append(
                    f"[v15_macro unreferenced keys] {len(dead_v15_keys)} key(s) in V15_MACRO_FILES not yet referenced outside AssetAtlas.gd: "
                    + ", ".join(dead_v15_keys[:10])
                    + ("..." if len(dead_v15_keys) > 10 else "")
                )

    # 2. Scan src/world/*.gd for BUILDING_POOL_BY_RACE, v11_*, v10_*, ui_frames/*, etc.
    world_dir = ROOT / "src/world"
    if world_dir.is_dir():
        for wp in sorted(world_dir.glob("*.gd")):
            wtxt = read_text(wp)
            wname = wp.name

            # BUILDING_POOL_BY_RACE and BUILDING_POOL_BY_ARCH (accept atlas keys from v170_civ_buildings.json)
            v170_bld_keys: Set[str] = set()
            v170_bj = ROOT / "assets/buildings/v170_civ_buildings.json"
            if v170_bj.is_file():
                try:
                    v170_bld_keys = set(json.loads(read_text(v170_bj)).get("entries", {}).keys())
                except Exception:
                    v170_bld_keys = set()
            bpool = extract_gd_const_block(wtxt, "BUILDING_POOL_BY_RACE")
            if bpool:
                bfiles = [s for s in parse_string_literals(bpool) if s.endswith(".png")]
                stats["BUILDING_POOL_BY_RACE"] = len(set(bfiles))
                for bf in sorted(set(bfiles)):
                    if bf[:-4] not in v170_bld_keys:
                        record("buildings/" + bf, f"{wname}:BUILDING_POOL_BY_RACE")
            apool = extract_gd_const_block(wtxt, "BUILDING_POOL_BY_ARCH")
            if apool:
                afiles = [s for s in parse_string_literals(apool) if s.endswith(".png")]
                stats["BUILDING_POOL_BY_ARCH"] = len(set(afiles))
                for af in sorted(set(afiles)):
                    if af[:-4] not in v170_bld_keys:
                        record("buildings/" + af, f"{wname}:BUILDING_POOL_BY_ARCH")

            # Any direct "*.png" inside world scripts that points to buildings/ui_frames/etc.
            for raw in wtxt.splitlines():
                code = strip_gd_comment(raw)
                # get_ui_frame_tex("foo.png")
                for um in re.finditer(r'get_ui_frame_tex\s*\(\s*"([^"]+)"\s*\)', code):
                    record("ui_frames/" + um.group(1), f"{wname}:ui_frame_tex")
                # get_ui_frame_icon("foo") -> ui_frames/ic_foo.png
                for im in re.finditer(r'get_ui_frame_icon\s*\(\s*"([^"]+)"\s*\)', code):
                    iname = im.group(1)
                    if not iname.startswith("ic_"):
                        iname = "ic_" + iname
                    if not iname.endswith(".png"):
                        iname += ".png"
                    record("ui_frames/" + iname, f"{wname}:ui_frame_icon")
                # get_building_tex("foo.png")
                for bm in re.finditer(r'get_building_tex\s*\(\s*"([^"]+\.png)"\s*\)', code):
                    record("buildings/" + bm.group(1), f"{wname}:building_tex")
                # _load_tex("...") / _load_img("...") with concrete relative path
                for lm in re.finditer(r'_load_(?:tex|img)\s*\(\s*"([^"]+\.(?:png|ogg|wav|mp3|ttf|otf))"\s*\)', code):
                    rel = lm.group(1)
                    if "%" not in rel:
                        record(rel, f"{wname}:_load")
                # Any quoted path containing '/' and v9_/v10_/v11_ ending in .png
                for vm in re.finditer(r'"((?:tiles|props|buildings|trees|fx|races|enemies|animals)/[^"]*v(?:9|10|11)_[^"]*\.png)"', code):
                    rel = vm.group(1)
                    if "%" not in rel:
                        record(rel, f"{wname}:versioned_png")
                # pwr_<id>.png templates
                if '"pwr_"' in code and '".png"' in code:
                    for pid in parse_string_literals(extract_gd_const_block(read_text(atlas_path), "POWER_IDS")) if atlas_path.exists() else []:
                        record(f"ui_frames/pwr_{pid}.png", f"{wname}:pwr_icon")

    # 3. Also scan PixelTheme.gd for ui_frames/*.png literal refs
    pt_path = ROOT / "src/ui/PixelTheme.gd"
    if pt_path.exists():
        ptxt = read_text(pt_path)
        for raw in ptxt.splitlines():
            code = strip_gd_comment(raw)
            for m in re.finditer(r'_make_9p_or_flat\s*\(\s*"([^"]+\.png)"', code):
                record("ui_frames/" + m.group(1), "PixelTheme:9p")
            for m in re.finditer(r'get_ui_frame_tex\s*\(\s*"([^"]+\.png)"', code):
                record("ui_frames/" + m.group(1), "PixelTheme:tex")

    # 4. Track curated assets/fonts/ and assets/audio/ (dead keys, unused files, v15.2.0 10 MB cap)
    font_audio_refs, fa_stats = check_fonts_and_audio(errors, warnings)
    referenced |= font_audio_refs
    stats.update(fa_stats)

    # Record branding count
    bp = ROOT / "assets/branding"
    if bp.is_dir():
        stats["assets/branding"] = sum(1 for f in bp.rglob("*") if f.is_file())

    return referenced, stats


LEGACY_FONT_AUDIO_FILES = {
    "assets/fonts/Cinzel-Variable.ttf",
    "assets/fonts/Inter-Variable.ttf",
    "assets/audio/jungle_day.wav",
    "assets/audio/jungle_night.wav",
    "assets/audio/rain_loop.wav",
}


def check_fonts_and_audio(errors: List[str], warnings: List[str]) -> Tuple[Set[str], Dict[str, int]]:
    referenced: Set[str] = set()
    stats: Dict[str, int] = {}

    # Scan src/ text for font and SFX key references
    src_texts: List[str] = []
    for sp in sorted((ROOT / "src").rglob("*")):
        if sp.is_file() and sp.suffix in {".gd", ".tscn", ".tres"}:
            src_texts.append(read_text(sp))
    all_src_text = "\n".join(src_texts)

    # 1. PixelTheme.gd font constants
    pt_path = ROOT / "src/ui/PixelTheme.gd"
    if pt_path.exists():
        ptxt = read_text(pt_path)
        for fm in re.finditer(r'const\s+(PATH_FONT_\w+)\s*:\s*String\s*=\s*"res://([^"]+)"', ptxt):
            cname, rel_p = fm.group(1), fm.group(2)
            if (ROOT / rel_p).is_file():
                referenced.add(rel_p)
            else:
                errors.append(f"[font missing:{cname}] res://{rel_p}")

    # Also detect direct font references across src/ (e.g. ColiseumArena.gd -> Cinzel-Variable.ttf)
    for fm in re.finditer(r'res://(assets/fonts/[^"\'\s\)]+)', all_src_text):
        rel_p = fm.group(1)
        if (ROOT / rel_p).is_file():
            referenced.add(rel_p)
        else:
            errors.append(f"[font missing] res://{rel_p}")

    # 2. AudioSystem.gd music, ambience, SFX_MANIFEST, SFX_ALIASES
    as_path = ROOT / "src/systems/AudioSystem.gd"
    manifest_keys: Set[str] = set()
    if as_path.exists():
        atxt = read_text(as_path)
        for am in re.finditer(r'const\s+(PATH_(?:MUSIC|AMB)_\w+)\s*:\s*String\s*=\s*"res://([^"]+)"', atxt):
            cname, rel_p = am.group(1), am.group(2)
            if (ROOT / rel_p).is_file():
                referenced.add(rel_p)
            else:
                errors.append(f"[audio missing:{cname}] res://{rel_p}")

        sfx_blk = extract_gd_const_block(atxt, "SFX_MANIFEST")
        sfx_entries = re.findall(r'"([^"]+)"\s*:\s*\[([^\]]*)\]', "\n".join(strip_gd_comment(l) for l in sfx_blk.splitlines()), re.S)
        stats["SFX_MANIFEST_keys"] = len(sfx_entries)
        for skey, sbody in sfx_entries:
            manifest_keys.add(skey)
            spaths = re.findall(r'"res://([^"]+)"', sbody)
            if not spaths:
                errors.append(f"[audio dead key] AudioSystem.SFX_MANIFEST['{skey}'] has empty path list")
            for sp in spaths:
                if (ROOT / sp).is_file():
                    referenced.add(sp)
                else:
                    errors.append(f"[audio missing:{skey}] res://{sp}")

        alias_blk = extract_gd_const_block(atxt, "SFX_ALIASES")
        alias_entries = re.findall(r'"([^"]+)"\s*:\s*"([^"]+)"', "\n".join(strip_gd_comment(l) for l in alias_blk.splitlines()))
        stats["SFX_ALIASES"] = len(alias_entries)
        alias_targets: Set[str] = set()
        for akey, atgt in alias_entries:
            alias_targets.add(atgt)
            if atgt not in manifest_keys and atgt != "coliseum_victory":
                errors.append(f"[audio dead alias] AudioSystem.SFX_ALIASES['{akey}'] -> '{atgt}' not in SFX_MANIFEST")

        # Check SFX_MANIFEST keys unreferenced anywhere outside AudioSystem.gd (including via aliases)
        other_src_parts: List[str] = []
        for sp in sorted((ROOT / "src").rglob("*")):
            if sp.is_file() and sp.suffix in {".gd", ".tscn", ".tres"} and sp.resolve() != as_path.resolve():
                other_src_parts.append(read_text(sp))
        other_src = "\n".join(other_src_parts)
        unused_sfx_keys: List[str] = []
        for skey in sorted(manifest_keys):
            if f'"{skey}"' in other_src:
                continue
            aliased_used = any(atgt == skey and f'"{akey}"' in other_src for akey, atgt in alias_entries)
            if not aliased_used:
                unused_sfx_keys.append(skey)
        stats["SFX_MANIFEST_unused_keys"] = len(unused_sfx_keys)
        if unused_sfx_keys:
            warnings.append(
                f"[audio unreferenced keys] {len(unused_sfx_keys)} key(s) in SFX_MANIFEST not referenced outside AudioSystem.gd: "
                + ", ".join(unused_sfx_keys)
            )

    # 3. Disk inventory & v15.2.0 10 MB budget check for assets/fonts/ + assets/audio/
    media_exts = {".ttf", ".otf", ".woff", ".woff2", ".ogg", ".wav", ".mp3"}
    new_count = 0
    new_bytes = 0
    legacy_bytes = 0
    total_media_bytes = 0
    total_all_bytes = 0
    unused_media: List[str] = []

    for sub in ["assets/fonts", "assets/audio"]:
        dp = ROOT / sub
        if not dp.is_dir():
            continue
        file_cnt = 0
        for f in sorted(dp.rglob("*")):
            if not f.is_file():
                continue
            file_cnt += 1
            sz = f.stat().st_size
            total_all_bytes += sz
            if f.suffix.lower() not in media_exts:
                continue
            rp = rel_posix(f)
            total_media_bytes += sz
            if rp in LEGACY_FONT_AUDIO_FILES:
                legacy_bytes += sz
            else:
                new_count += 1
                new_bytes += sz
            if rp not in referenced:
                unused_media.append(f"{rp} ({sz / 1024:.1f} KB)")
        stats[sub] = file_cnt

    stats["v15_2_new_media_files"] = new_count
    stats["v15_2_new_media_KB"] = int(round(new_bytes / 1024.0))
    stats["legacy_font_audio_KB"] = int(round(legacy_bytes / 1024.0))
    stats["font_audio_media_total_KB"] = int(round(total_media_bytes / 1024.0))
    stats["font_audio_all_total_KB"] = int(round(total_all_bytes / 1024.0))

    if new_bytes > 10 * 1024 * 1024:
        errors.append(
            f"[v15.2.0 budget exceeded] {new_count} new font+audio files total {new_bytes / (1024.0 * 1024.0):.2f} MB (> 10.00 MB cap)"
        )
    if unused_media:
        warnings.append(
            f"[unused font/audio] {len(unused_media)} unreferenced media file(s): " + ", ".join(unused_media)
        )

    return referenced, stats


def check_class_names(active_files: List[Path], errors: List[str], warnings: List[str]) -> Dict[str, str]:
    declared: Dict[str, str] = {}
    all_src = discover_all_src_files()
    all_declared: Dict[str, List[str]] = {}

    for p in all_src:
        if p.suffix != ".gd":
            continue
        txt = read_text(p)
        m = re.search(r"^\s*class_name\s+(\w+)", txt, re.M)
        if m:
            cn = m.group(1)
            all_declared.setdefault(cn, []).append(rel_posix(p))

    for p in active_files:
        if p.suffix != ".gd":
            continue
        txt = read_text(p)
        m = re.search(r"^\s*class_name\s+(\w+)", txt, re.M)
        if m:
            cn = m.group(1)
            rp = rel_posix(p)
            if cn in declared and declared[cn] != rp:
                errors.append(f"[duplicate class_name] {cn}: {declared[cn]} and {rp}")
            declared[cn] = rp

    # Check active files for references to legacy classes not declared in active set
    active_set = {rel_posix(p) for p in active_files}
    legacy_missing = KNOWN_LEGACY_CLASSES - set(declared.keys())
    # Also include any class declared outside active files
    for cn, paths in all_declared.items():
        if cn not in declared:
            legacy_missing.add(cn)

    for p in active_files:
        rp = rel_posix(p)
        if p.suffix not in {".gd", ".tscn", ".tres"}:
            continue
        txt = read_text(p)
        for ln_no, raw in enumerate(txt.splitlines(), 1):
            if p.suffix == ".gd":
                code = strip_gd_comment(raw)
                # Remove string literals before class_name check (except preload handled elsewhere)
                code_no_str = re.sub(r'"(?:\\.|[^"\\])*"', '""', code)
                for cn in sorted(legacy_missing):
                    if re.search(rf"\b{re.escape(cn)}\b", code_no_str):
                        # Ignore scene node paths like $WorldCanvas/WorldRenderer
                        if cn == "WorldRenderer" and ("$WorldCanvas/WorldRenderer" in code or "WorldRenderer" in re.findall(r"\$[A-Za-z0-9_/]+", code)):
                            continue
                        if cn == "WorldRenderer" and re.search(r"WorldCanvas/WorldRenderer", code):
                            continue
                        # Allow dynamic lookup string if inside quotes (already stripped)
                        errors.append(f"[dangling class_name] {rp}:{ln_no} references removed/inactive class '{cn}'")
            elif p.suffix == ".tscn":
                # In tscn, only flag script= references or explicit class/type="LegacyClass"
                for cn in sorted(legacy_missing):
                    if re.search(rf'\btype="{re.escape(cn)}"', raw):
                        errors.append(f"[dangling scene type] {rp}:{ln_no} type=\"{cn}\"")

    # Also check legacy files still existing on disk (informational warning)
    leftover_legacy = sorted(rel_posix(p) for p in all_src if rel_posix(p) not in active_set)
    if leftover_legacy:
        warnings.append(f"[legacy src present] {len(leftover_legacy)} non-active file(s) still in src/: {', '.join(leftover_legacy[:8])}{'...' if len(leftover_legacy) > 8 else ''}")

    return declared


def parse_tscn_nodes(tscn_text: str) -> Tuple[Set[str], int, int, int, str]:
    """Return (node_paths_from_root, load_steps, ext_count, sub_count, header_fmt)."""
    header_m = re.search(r"\[gd_scene([^\]]*)\]", tscn_text)
    header = header_m.group(1) if header_m else ""
    ls_m = re.search(r"load_steps=(\d+)", header)
    fmt_m = re.search(r"format=(\d+)", header)
    load_steps = int(ls_m.group(1)) if ls_m else -1
    fmt = fmt_m.group(1) if fmt_m else ""

    ext_count = len(re.findall(r"^\[ext_resource\b", tscn_text, re.M))
    sub_count = len(re.findall(r"^\[sub_resource\b", tscn_text, re.M))

    nodes: Set[str] = set()
    root_name = ""
    for nm in re.finditer(r'^\[node\s+([^\]]+)\]', tscn_text, re.M):
        attrs = nm.group(1)
        name_m = re.search(r'name="([^"]+)"', attrs)
        parent_m = re.search(r'parent="([^"]+)"', attrs)
        if not name_m:
            continue
        name = name_m.group(1)
        if not parent_m:
            root_name = name
            nodes.add(".")
        else:
            parent = parent_m.group(1)
            if parent == ".":
                nodes.add(name)
            else:
                nodes.add(f"{parent}/{name}")
    return nodes, load_steps, ext_count, sub_count, fmt


def check_scenes_and_nodepaths(errors: List[str], warnings: List[str]) -> Dict[str, int]:
    stats: Dict[str, int] = {}
    for tscn_rel, gd_rel in SCENE_SCRIPT_PAIRS:
        tp = ROOT / tscn_rel
        gp = ROOT / gd_rel
        if not tp.exists():
            errors.append(f"[scene missing] {tscn_rel}")
            continue
        ttxt = read_text(tp)
        nodes, load_steps, ext_c, sub_c, fmt = parse_tscn_nodes(ttxt)
        if fmt != "3":
            errors.append(f"[scene format] {tscn_rel} format={fmt!r} (expected '3')")
        expected_ls = ext_c + sub_c + 1
        if load_steps != expected_ls:
            errors.append(f"[load_steps mismatch] {tscn_rel} load_steps={load_steps}, expected {expected_ls} (ext={ext_c} + sub={sub_c} + 1)")

        if gp.exists():
            gtxt = read_text(gp)
            checked = 0
            for ln_no, raw in enumerate(gtxt.splitlines(), 1):
                code = strip_gd_comment(raw)
                for m in re.finditer(r'\$([A-Za-z0-9_]+(?:/[A-Za-z0-9_]+)*)', code):
                    np = m.group(1)
                    checked += 1
                    if np not in nodes:
                        errors.append(f"[bad NodePath] {gd_rel}:{ln_no} -> ${np} not in {tscn_rel}")
                for m in re.finditer(r'(?<![\w.])get_node(?:_or_null)?\s*\(\s*"([^"]+)"\s*\)', code):
                    np = m.group(1)
                    if np.startswith("/root/") or np.startswith(".."):
                        continue
                    checked += 1
                    if np not in nodes:
                        errors.append(f"[bad get_node] {gd_rel}:{ln_no} -> {np} not in {tscn_rel}")
            stats[f"nodepaths:{tscn_rel}"] = checked
    return stats


def check_forbidden_and_shaders(active_files: List[Path], errors: List[str], warnings: List[str]) -> None:
    for p in active_files:
        rp = rel_posix(p)
        txt = read_text(p)

        if p.suffix == ".gdshader":
            clean = strip_c_comments(txt)
            for tok in FORBIDDEN_SHADER_TOKENS:
                if tok in clean:
                    errors.append(f"[forbidden shader token] {rp} contains '{tok}'")
            if clean.count("{") != clean.count("}"):
                errors.append(f"[shader braces] {rp} unbalanced {{}} ({clean.count('{')} vs {clean.count('}')})")
            if clean.count("(") != clean.count(")"):
                errors.append(f"[shader parens] {rp} unbalanced () ({clean.count('(')} vs {clean.count(')')})")
            continue

        if p.suffix == ".gd":
            seen_funcs: Dict[str, int] = {}
            for ln_no, raw in enumerate(txt.splitlines(), 1):
                code = strip_gd_comment(raw)
                for tok in FORBIDDEN_GLOBAL_TOKENS:
                    if tok in code:
                        errors.append(f"[forbidden token] {rp}:{ln_no} contains '{tok}'")
                # Runtime instantiate() / queue_free() in src/world/*
                if rp.startswith("src/world/"):
                    if ".instantiate(" in code:
                        errors.append(f"[runtime instantiate] {rp}:{ln_no}: {code.strip()}")
                    if ".queue_free(" in code:
                        if rp == "src/world/WorldSimMain.gd":
                            warnings.append(f"[ui queue_free] {rp}:{ln_no}: {code.strip()}")
                        else:
                            errors.append(f"[runtime queue_free] {rp}:{ln_no}: {code.strip()}")
                # Duplicate func definitions
                fm = re.match(r"^(?:static\s+)?func\s+(\w+)\s*\(", code)
                if fm:
                    fn = fm.group(1)
                    if fn in seen_funcs:
                        errors.append(f"[duplicate func] {rp}:{ln_no} '{fn}' (first at line {seen_funcs[fn]})")
                    else:
                        seen_funcs[fn] = ln_no
                # Placeholder ellipsis outside strings
                no_str = re.sub(r'"(?:\\.|[^"\\])*"', '""', code)
                if "..." in no_str:
                    errors.append(f"[placeholder ellipsis] {rp}:{ln_no}: {code.strip()}")

        if p.name == "default_env.tres":
            if re.search(r"glow_enabled\s*=\s*true", txt, re.I):
                errors.append("[forbidden env] default_env.tres has glow_enabled=true")
            if re.search(r"ssr_enabled\s*=\s*true", txt, re.I):
                errors.append("[forbidden env] default_env.tres has ssr_enabled=true")

    # project.godot guardrails
    pg = ROOT / "project.godot"
    if pg.exists():
        ptxt = read_text(pg)
        required_settings = [
            ('renderer/rendering_method="gl_compatibility"', "gl_compatibility"),
            ('renderer/rendering_method.mobile="gl_compatibility"', "mobile gl_compatibility"),
            ("viewport/hdr_2d=false", "hdr_2d=false"),
            ("2d/snap/snap_2d_transforms_to_pixel=true", "snap transforms"),
            ("2d/snap/snap_2d_vertices_to_pixel=true", "snap vertices"),
            ("textures/canvas_textures/default_texture_filter=0", "nearest filter"),
            ("textures/vram_compression/import_etc2_astc=true", "etc2_astc"),
        ]
        for snippet, label in required_settings:
            if snippet not in ptxt:
                errors.append(f"[project.godot guardrail] missing {label} ({snippet})")


def check_version_sync(errors: List[str], warnings: List[str]) -> Dict[str, str]:
    versions: Dict[str, str] = {}

    pg = ROOT / "project.godot"
    if pg.exists():
        txt = read_text(pg)
        m = re.search(r'config/version="([^"]+)"', txt)
        if m:
            versions["project.godot:config/version"] = m.group(1)
        fm = re.search(r"run/max_fps=(\d+)", txt)
        if fm:
            versions["project.godot:run/max_fps"] = fm.group(1)

    ep = ROOT / "export_presets.cfg"
    if ep.exists():
        txt = read_text(ep)
        m_name = re.search(r'version/name="([^"]+)"', txt)
        m_code = re.search(r"version/code=(\d+)", txt)
        if m_name:
            versions["export_presets.cfg:version/name"] = m_name.group(1)
        if m_code:
            versions["export_presets.cfg:version/code"] = m_code.group(1)

    gc = ROOT / "src/autoload/GameConstants.gd"
    if gc.exists():
        txt = read_text(gc)
        m = re.search(r'const\s+APP_VERSION\s*:\s*String\s*=\s*"([^"]+)"', txt)
        if m:
            versions["GameConstants.gd:APP_VERSION"] = m.group(1)

    sm = ROOT / "src/autoload/SaveManager.gd"
    if sm.exists():
        txt = read_text(sm)
        m = re.search(r"const\s+SAVE_SCHEMA_VERSION\s*:\s*int\s*=\s*(\d+)", txt)
        if m:
            versions["SaveManager.gd:SAVE_SCHEMA_VERSION"] = m.group(1)

    wm = ROOT / "src/world/WorldSimMain.tscn"
    if wm.exists():
        txt = read_text(wm)
        vm = re.findall(r'text="[^"]*\bv(\d+\.\d+\.\d+)\b[^"]*"', txt)
        if vm:
            versions["WorldSimMain.tscn:version_labels"] = ",".join(sorted(set(vm)))

    # Compare semver strings
    core_vers = {
        k: v for k, v in versions.items()
        if k in {
            "project.godot:config/version",
            "export_presets.cfg:version/name",
            "GameConstants.gd:APP_VERSION",
        }
    }
    if len(set(core_vers.values())) > 1:
        errors.append(f"[version mismatch] {core_vers}")
    elif core_vers:
        target_ver = next(iter(core_vers.values()))
        # Check WorldSimMain.tscn label version(s) match
        lbl_vers = versions.get("WorldSimMain.tscn:version_labels", "")
        if lbl_vers and any(v != target_ver for v in lbl_vers.split(",")):
            errors.append(f"[scene version mismatch] WorldSimMain.tscn has {lbl_vers}, expected {target_ver}")
        # Check version/code == major*10000 + minor*100 + patch (matches CI release-android.yml)
        parts = target_ver.split(".")
        if len(parts) == 3 and all(p.isdigit() for p in parts) and "export_presets.cfg:version/code" in versions:
            expected_code = str(int(parts[0]) * 10000 + int(parts[1]) * 100 + int(parts[2]))
            actual_code = versions["export_presets.cfg:version/code"]
            if actual_code != expected_code:
                warnings.append(f"[version/code check] export_presets.cfg has {actual_code}, formula yields {expected_code}")

    return versions


def check_hygiene(warnings: List[str]) -> List[str]:
    bad: List[str] = []
    for p in ROOT.rglob("*"):
        if ".git" in p.parts or ".godot" in p.parts:
            continue
        if p.name == "__pycache__" or p.suffix == ".pyc":
            bad.append(rel_posix(p))
    if bad:
        warnings.append(f"[pycache] {len(bad)} bytecode item(s): {', '.join(bad[:10])}")
    return bad


def find_unreferenced_pngs(referenced: Set[str]) -> List[Tuple[str, int]]:
    """Conservative report of PNGs under assets/ not matched by direct refs or AssetAtlas registries."""
    unused: List[Tuple[str, int]] = []
    assets_root = ROOT / "assets"
    if not assets_root.is_dir():
        return unused
    # Keep entire icon/branding/versioned dirs conservatively protected unless explicitly analyzed
    for p in sorted(assets_root.rglob("*.png")):
        rp = rel_posix(p)
        if rp in referenced:
            continue
        unused.append((rp, p.stat().st_size))
    return unused


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit Living Realms Godot project integrity.")
    parser.add_argument("--report-unused", action="store_true", help="List PNGs not covered by static/registry scan.")
    args = parser.parse_args()

    errors: List[str] = []
    warnings: List[str] = []

    active_files = discover_active_files()
    direct_refs = check_res_refs(active_files, errors, warnings)
    atlas_refs, atlas_stats = collect_asset_atlas_refs(errors, warnings)
    all_refs = direct_refs | atlas_refs

    declared_classes = check_class_names(active_files, errors, warnings)
    scene_stats = check_scenes_and_nodepaths(errors, warnings)
    check_forbidden_and_shaders(active_files, errors, warnings)
    versions = check_version_sync(errors, warnings)
    pycache_items = check_hygiene(warnings)

    print("=== Living Realms Project Audit ===")
    print(f"Root: {ROOT}")
    print(f"Active files scanned: {len(active_files)}")
    print(f"Active class_name declarations ({len(declared_classes)}): {', '.join(sorted(declared_classes.keys()))}")
    print(f"Direct res:// refs verified: {len(direct_refs)} | Total tracked asset paths: {len(all_refs)}")
    print("Asset registry counts:", ", ".join(f"{k}={v}" for k, v in sorted(atlas_stats.items())))
    if scene_stats:
        print("NodePaths checked:", ", ".join(f"{k}={v}" for k, v in sorted(scene_stats.items())))
    print("Versions:", ", ".join(f"{k}={v}" for k, v in sorted(versions.items())))
    print(f"Bytecode items (__pycache__/*.pyc): {len(pycache_items)}")

    if args.report_unused:
        unused = find_unreferenced_pngs(all_refs)
        tot_b = sum(sz for _, sz in unused)
        print(f"\n--- Unreferenced PNG candidates ({len(unused)} files, {tot_b / 1024:.1f} KB) ---")
        for rp, sz in unused:
            print(f"  {sz:8d}  {rp}")

    if warnings:
        print(f"\nWARNINGS ({len(warnings)}):")
        for w in warnings:
            print(f"  ! {w}")

    if errors:
        print(f"\nERRORS ({len(errors)}):")
        for e in errors:
            print(f"  X {e}")
        print(f"\nAUDIT RESULT: FAIL ({len(errors)} errors, {len(warnings)} warnings)")
        return 1

    print(f"\nAUDIT RESULT: PASS (0 errors, {len(warnings)} warnings)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
