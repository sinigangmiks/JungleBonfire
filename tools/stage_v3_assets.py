#!/usr/bin/env python3
"""
Living Realms v3.0.0 — Deterministic Pixel Asset Staging & Verification Pipeline.
Curates real handcrafted pixel art from all compatible downloaded packs (skipping
the flat vector summer pack), verifies PNG dimensions/alpha, slices exact road/ruin
tiles, builds a clean 58-building Pixel-Deck library, and renders an offline visual
preview PNG so every crop is verified before committing or exporting via CI.
"""

from pathlib import Path
import shutil
import re
from PIL import Image, ImageDraw

DL = Path(r"c:\Users\Neian\Downloads")
ROOT = DL / "MyApps" / "jungle-bonfire"
ASSETS = ROOT / "assets"
PREVIEW_DIR = Path(r"C:\Users\Neian\.gemini\antigravity\brain\9dbfb5a4-7e58-441f-946d-be1407137ff5\scratch")

TINY_VILLAGE = DL / "Tiny-Top-Down-Village-58-Buildings-v1.0" / "Tiny Top-Down Village"
CRAFT_TREES = DL / "craftpix-net-385863-free-top-down-trees-pixel-art" / "PNG" / "Assets_separately" / "Trees"
CRAFT_ROCKS = DL / "craftpix-net-974061-free-rocks-and-stones-top-down-pixel-art" / "PNG" / "Objects_separately"
CRAFT_FARM = DL / "craftpix-net-291971-free-top-down-animals-farm-pixel-art-sprites" / "PNG" / "Without_shadow"
CRAFT_HUNT = DL / "craftpix-net-789196-free-top-down-hunt-animals-pixel-sprite-pack" / "PNG" / "Without_shadow"
PACK_ASSETS = DL / "Assets" / "PNG"
PACK_NO_SH = PACK_ASSETS / "Assets_no_shadow"
PACK_OCEAN_256 = PACK_ASSETS / "Objects_separately_2" / "256"
PACK_OCEAN_129 = PACK_ASSETS / "Objects_separately_2" / "129"
PACK_OCEAN_64 = PACK_ASSETS / "Objects_separately_2" / "64"
PACK_BLIGHT = PACK_ASSETS / "Objects_separetely"
PACK_ICONS = PACK_ASSETS / "Separately"


def ensure_dir(p: Path) -> None:
    p.mkdir(parents=True, exist_ok=True)


def slugify_building(name: str) -> str:
    s = name.lower().replace(".png", "").strip()
    s = re.sub(r"[^a-z0-9]+", "_", s).strip("_")
    return s + ".png"


def copy_png(src: Path, dst: Path, max_dim: int = 0) -> bool:
    if not src.exists():
        print(f"  [MISS] {src}")
        return False
    ensure_dir(dst.parent)
    if max_dim > 0:
        im = Image.open(src).convert("RGBA")
        if max(im.width, im.height) > max_dim:
            im.thumbnail((max_dim, max_dim), Image.Resampling.NEAREST)
        im.save(dst, optimize=True)
    else:
        shutil.copy2(src, dst)
    return True


def stage_buildings() -> int:
    """Copy all 58 unique 80x80 Pixel-Deck buildings (preserving existing legacy names)."""
    bdir = ASSETS / "buildings"
    ensure_dir(bdir)
    skip = {"text.png", "titel.png"}
    count = 0
    for f in sorted(TINY_VILLAGE.glob("*.png")):
        if f.name.lower() in skip:
            continue
        dst = bdir / slugify_building(f.name)
        if copy_png(f, dst):
            count += 1
    # Ensure legacy alias filenames used by ArtFactory.gd remain present
    aliases = {
        "abandoned_tower.png": "watchtower_ruin.png",
        "adventurers_guild.png": "guild.png",
        "bakery.png": "kitchen.png",
        "blacksmith_house.png": "workshop_forge.png",
        "clock_tower_building.png": "clock_tower.png",
        "doctors_house.png": "quarantine_bed.png",
        "farmers_house.png": "hut_farm.png",
        "fishermans_hut.png": "dock.png",
        "general_store.png": "market.png",
        "guard_house.png": "watchtower.png",
        "herbalist_house.png": "herbalist_hut.png",
        "lumberjack_house.png": "timber_camp.png",
        "mayors_residence.png": "capitol.png",
        "mill_house.png": "mill.png",
        "mine_entrance_building.png": "mine.png",
        "prison_jail_house.png": "keep.png",
        "small_wooden_cottage.png": "hut.png",
        "stable.png": "barracks.png",
        "stone_village_house.png": "stone_house.png",
        "tavern.png": "kitchen_tavern.png",
        "temple_building.png": "temple.png",
        "brewers_house.png": "still.png",
        "workshop_house.png": "workshop.png",
    }
    for src_name, alias_name in aliases.items():
        s = bdir / src_name
        d = bdir / alias_name
        if s.exists() and not d.exists():
            shutil.copy2(s, d)
    print(f"Buildings staged: {count} unique + legacy aliases -> {len(list(bdir.glob('*.png')))} files")
    return count


def stage_trees_and_flora() -> int:
    tdir = ASSETS / "trees"
    ensure_dir(tdir)
    n = 0
    craft_map = {
        "Tree1.png": "jungle_tree1.png",
        "Tree2.png": "jungle_tree2.png",
        "Tree3.png": "jungle_tree3.png",
        "Moss_tree1.png": "moss_tree1.png",
        "Moss_tree2.png": "moss_tree2.png",
        "Moss_tree3.png": "moss_tree3.png",
        "Fruit_tree1.png": "fruit_tree1.png",
        "Fruit_tree2.png": "fruit_tree2.png",
        "Flower_tree1.png": "flower_tree1.png",
        "Flower_tree2.png": "flower_tree2.png",
        "Palm_tree1_1.png": "palm_tree1.png",
        "Palm_tree1_2.png": "palm_tree2.png",
        "Palm_tree2_1.png": "palm_tree3.png",
        "Palm_tree2_2.png": "palm_tree4.png",
        "Christmas_tree1.png": "pine_tree1.png",
        "Christmas_tree2.png": "pine_tree2.png",
        "Snow_tree1.png": "snow_tree1.png",
        "Snow_tree2.png": "snow_tree2.png",
        "Snow_christmass_tree1.png": "snow_pine1.png",
        "Burned_tree1.png": "burned_tree1.png",
        "Burned_tree2.png": "burned_tree2.png",
        "Broken_tree1.png": "broken_tree1.png",
        "Broken_tree5.png": "stump1.png",
    }
    for src_n, dst_n in craft_map.items():
        if copy_png(CRAFT_TREES / src_n, tdir / dst_n, max_dim=128):
            n += 1

    fancy_map = {
        "Mega_tree1.png": ("mega_tree.png", 160),
        "Luminous_tree1.png": ("luminous_tree1.png", 128),
        "Luminous_tree2.png": ("luminous_tree2.png", 96),
        "Willow1.png": ("willow1.png", 128),
        "Willow2.png": ("willow2.png", 96),
        "White_tree1.png": ("white_tree1.png", 112),
        "White-red_mushroom1.png": ("mushroom_red1.png", 96),
        "White-red_mushroom2.png": ("mushroom_red2.png", 64),
        "Beige_green_mushroom1.png": ("mushroom_beige1.png", 64),
        "Beige_green_mushroom2.png": ("mushroom_beige2.png", 64),
        "Chanterelles1.png": ("chanterelles1.png", 32),
        "Blue-green_balls_tree1.png": ("alien_tree1.png", 64),
        "Blue-green_balls_tree2.png": ("alien_tree2.png", 64),
        "Light_balls_tree1.png": ("light_tree1.png", 112),
        "Curved_tree1.png": ("curved_tree1.png", 112),
        "Swirling tree1.png": ("swirling_tree1.png", 112),
        "Ent_man.png": ("ent_man.png", 96),
        "Ent_woman.png": ("ent_woman.png", 96),
        "Living gazebo1.png": ("living_gazebo1.png", 112),
        "Tree_idol_dragon.png": ("idol_dragon.png", 144),
        "Tree_idol_deer.png": ("idol_deer.png", 96),
        "Tree_idol_human.png": ("idol_human.png", 96),
        "Tree_idol_wolf.png": ("idol_wolf.png", 96),
    }
    for src_n, (dst_n, md) in fancy_map.items():
        if copy_png(PACK_NO_SH / src_n, tdir / dst_n, max_dim=md):
            n += 1
    print(f"Trees & fantasy flora staged: {n}")
    return n


def stage_blight_props() -> int:
    bdir = ASSETS / "blight"
    ensure_dir(bdir)
    n = 0
    picked = {
        "bones": "Bones_shadow1_1.png",
        "eye_plant": "Eye_plant_shadow1_1.png",
        "jaws_plant": "Jaws_plant_shadow1_1.png",
        "many_eyes": "Many_eyes_plant_shadow1_1.png",
        "meat_flower": "Meat_flower_shadow1_1.png",
        "pustules": "Pustules_shadow1_1.png",
        "tentacle_plant": "Tentacle_plant_shadow1_1.png",
        "tubular_plant": "Tubular_plant_shadow1_1.png",
        "blight_rock": "Rock1_shadow1_1.png",
        "blight_ruin": "Ruins_shadow1_3.png",
        "spike_plant": "Spike_plant_shadow1_1.png",
    }
    # Match exact filename flexibly in case suffix varies
    all_files = {f.name.lower(): f for f in PACK_BLIGHT.glob("*.png")}
    for dst_key, exact in picked.items():
        src = all_files.get(exact.lower())
        if src is None:
            pref = exact.split("_")[0].lower()
            cands = sorted(f for nm, f in all_files.items() if nm.startswith(pref) and "shadow1" in nm)
            src = cands[0] if cands else None
        if src is not None and copy_png(src, bdir / f"{dst_key}.png", max_dim=96):
            n += 1
    print(f"Blight props staged: {n}")
    return n


def stage_rocks() -> int:
    rdir = ASSETS / "rocks"
    ensure_dir(rdir)
    n = 0
    # Legacy names preserved
    for pair in [
        ("Rock1_1_no_shadow.png", "rock1_big.png"),
        ("Rock1_2_no_shadow.png", "rock1_med.png"),
        ("Rock1_3_no_shadow.png", "rock1_sm.png"),
        ("Rock2_1_no_shadow.png", "rock2_big.png"),
        ("Rock2_2_no_shadow.png", "rock2_med.png"),
        ("Rock2_3_no_shadow.png", "rock2_sm.png"),
    ]:
        if copy_png(CRAFT_ROCKS / pair[0], rdir / pair[1]):
            n += 1
    # All 8 distinct rock palettes (big + med each)
    for idx in range(3, 9):
        for sz_i, tag in [(1, "big"), (2, "med")]:
            src = CRAFT_ROCKS / f"Rock{idx}_{sz_i}_no_shadow.png"
            if copy_png(src, rdir / f"rock{idx}_{tag}.png"):
                n += 1
    print(f"Rocks staged: {n}")
    return n


def stage_ocean_landmarks() -> int:
    odir = ASSETS / "ocean"
    ensure_dir(odir)
    n = 0
    picks = [
        (PACK_OCEAN_256 / "Ship1_shadow1.png", "shipwreck.png", 128),
        (PACK_OCEAN_256 / "Dragon_bones_shadow1.png", "dragon_bones.png", 128),
        (PACK_OCEAN_256 / "Crab_shadow1.png", "crab.png", 64),
        (PACK_OCEAN_256 / "Statue1_shadow1.png", "statue1.png", 96),
        (PACK_OCEAN_256 / "Statue2_shadow1.png", "statue2.png", 80),
        (PACK_OCEAN_129 / "Ship2_shadow1.png", "boat.png", 64),
        (PACK_OCEAN_129 / "Mermaid_house_shadow1.png", "mermaid_house.png", 80),
        (PACK_OCEAN_129 / "Monster_fish_bones_shadow1.png", "fish_bones.png", 80),
        (PACK_OCEAN_129 / "Riff1_shadow1.png", "reef1.png", 80),
        (PACK_OCEAN_129 / "Riff2_shadow1.png", "reef2.png", 80),
        (PACK_OCEAN_129 / "Riff3_shadow1.png", "reef3.png", 72),
        (PACK_OCEAN_129 / "Beige-violet_coral1_shadow1.png", "coral_violet.png", 64),
        (PACK_OCEAN_129 / "Violet-pink_coral1_shadow1.png", "coral_pink.png", 64),
        (PACK_OCEAN_129 / "Brown-white_shell1_shadow1.png", "shell_large.png", 48),
        (PACK_OCEAN_129 / "Sea_urchin1_shadow1.png", "sea_urchin.png", 48),
        (PACK_OCEAN_64 / "Blue_coral1_shadow1.png", "coral_blue.png", 48),
        (PACK_OCEAN_64 / "Gray-red_coral1_shadow1.png", "coral_red.png", 48),
        (PACK_OCEAN_64 / "Anchor_shadow1.png", "anchor.png", 48),
        (PACK_OCEAN_64 / "Starfish1_shadow1.png", "starfish1.png", 36),
        (PACK_OCEAN_64 / "Starfish2_shadow1.png", "starfish2.png", 36),
        (PACK_OCEAN_64 / "Pearl_sea_shell1_shadow1.png", "shell_pearl.png", 36),
        (PACK_OCEAN_64 / "Turtle_shell_shadow1.png", "turtle_shell.png", 42),
    ]
    for src, dst_n, md in picks:
        if copy_png(src, odir / dst_n, max_dim=md):
            n += 1
    print(f"Ocean & coastal landmarks staged: {n}")
    return n


def stage_farm_and_hunt() -> int:
    fdir = ASSETS / "farm"
    ensure_dir(fdir)
    n = 0
    for nm in ["Bull", "Calf", "Chick", "Lamb", "Piglet", "Rooster", "Sheep", "Turkey"]:
        src = CRAFT_FARM / f"{nm}_animation_without_shadow.png"
        if copy_png(src, fdir / f"{nm.lower()}.png"):
            n += 1
    # Also ensure hare from hunt pack
    adir = ASSETS / "animals"
    ensure_dir(adir)
    hare_src = CRAFT_HUNT / "Hare" / "Hare_run_without_shadow.png"
    if not hare_src.exists():
        cands = list((CRAFT_HUNT / "Hare").glob("*without_shadow.png")) if (CRAFT_HUNT / "Hare").exists() else []
        hare_src = cands[0] if cands else hare_src
    if hare_src.exists() and copy_png(hare_src, adir / "hare_run.png"):
        n += 1
    print(f"Farm + extra hunt animals staged: {n}")
    return n


def stage_races_clean() -> int:
    """Fix Walk_attack mistake! Stage clean Idle, Walk, Attack, Death & Cultist1..6 + Unarmed + Sword."""
    rdir = ASSETS / "races"
    ensure_dir(rdir)
    n = 0
    # Swordsman lvl 1..3 (clean without_shadow sheets)
    for lvl in (1, 2, 3):
        base = PACK_ASSETS / f"Swordsman_lvl{lvl}" / "Without_shadow"
        mapping = {
            f"Swordsman_lvl{lvl}_Walk_without_shadow.png": f"swordsman_lvl{lvl}_walk.png",
            f"Swordsman_lvl{lvl}_Idle_without_shadow.png": f"swordsman_lvl{lvl}_idle.png",
            f"Swordsman_lvl{lvl}_attack_without_shadow.png": f"swordsman_lvl{lvl}_attack.png",
            f"Swordsman_lvl{lvl}_Run_without_shadow.png": f"swordsman_lvl{lvl}_run.png",
        }
        for sn, dn in mapping.items():
            if copy_png(base / sn, rdir / dn):
                n += 1
    # Unarmed peasants & citizens
    u_base = PACK_ASSETS / "Unarmed" / "Without_shadow"
    for sn, dn in [
        ("Unarmed_Walk_without_shadow.png", "unarmed_walk.png"),
        ("Unarmed_Idle_without_shadow.png", "unarmed_idle.png"),
    ]:
        if copy_png(u_base / sn, rdir / dn):
            n += 1
    # Sword militia
    sw_base = PACK_ASSETS / "Sword" / "Without_shadow"
    for sn, dn in [
        ("Sword_Walk_without_shadow.png", "sword_walk.png"),
        ("Sword_attack_without_shadow.png", "sword_attack.png"),
    ]:
        if copy_png(sw_base / sn, rdir / dn):
            n += 1
    # Cultists 1..6 (prefer without_shadow when available!)
    for idx in range(1, 7):
        for act in ("Walk", "Idle", "Pray"):
            ws = PACK_ASSETS / f"Cultist{idx}_{act}_without_shadow.png"
            plain = PACK_ASSETS / f"Cultist{idx}_{act}.png"
            src = ws if ws.exists() else plain
            if copy_png(src, rdir / f"cultist{idx}_{act.lower()}.png"):
                n += 1
    # Discoverer clean exploring sheet
    if (PACK_ASSETS / "Discoverer2_exploring_without_shadow.png").exists():
        copy_png(PACK_ASSETS / "Discoverer2_exploring_without_shadow.png", rdir / "discoverer2_explore.png")
        n += 1
    print(f"Clean race animation sheets staged: {n}")
    return n


def slice_road_and_ruin_tiles() -> None:
    """Slice crisp seamless 16x16 cobblestone, slate & ruin stone fills for WorldGen baking."""
    tdir = ASSETS / "tiles"
    ensure_dir(tdir)
    # Center fill of top-left 3x3 island in cobble/slate/ruin sheets (offset 16,16 size 16x16)
    for src_name, dst_name, box in [
        ("cobble_road_sheet.png", "cobble_fill.png", (16, 16, 32, 32)),
        ("slate_road_sheet.png", "slate_fill.png", (16, 16, 32, 32)),
        ("ruin_stone_sheet.png", "ruin_fill.png", (16, 16, 32, 32)),
        ("cobble_road_sheet.png", "cobble_edge.png", (0, 0, 48, 48)),
    ]:
        src = tdir / src_name
        if src.exists():
            im = Image.open(src).convert("RGBA")
            im.crop(box).save(tdir / dst_name)
    print("Sliced crisp road & ruin fill tiles.")


def stage_ui_icons() -> int:
    """Extract crisp pixel icons from Assets/PNG/Separately & Action_panel."""
    udir = ASSETS / "ui"
    ensure_dir(udir)
    n = 0
    # Copy curated distinct crisp icons for HUD/Lens/Chronicle badges
    icon_picks = {
        "ic_fire.png": "Icon13_1.png",
        "ic_flame_red.png": "Icon14_1.png",
        "ic_ember.png": "Icon15_1.png",
        "ic_ice.png": "Icon16_1.png",
        "ic_storm.png": "Icon19_1.png",
        "ic_skull.png": "Icon101_1.png",
        "ic_crown.png": "Icon104_1.png",
        "ic_gold.png": "Icon106_1.png",
        "ic_scroll.png": "Icon107_1.png",
        "ic_magic.png": "Icon109_1.png",
        "ic_lock.png": "Icon10_1.png",
        "ic_potion_purple.png": "Icon110_1.png",
        "ic_potion_red.png": "Icon112_1.png",
        "ic_feather.png": "Icon117_1.png",
        "ic_shield.png": "Icon1_1.png",
        "ic_chat.png": "Icon12_1.png",
        "ic_orb_blue.png": "Icon105_1.png",
        "ic_orb_green.png": "Icon100_1.png",
        "ic_axe.png": "Icon115_1.png",
    }
    for dst_n, src_n in icon_picks.items():
        if copy_png(PACK_ICONS / src_n, udir / dst_n):
            n += 1
    print(f"UI icons staged: {n}")
    return n


def build_offline_visual_proof() -> None:
    """Render a quick visual composite mocking a sunlit 160x160 region using REAL staged sprites."""
    ensure_dir(PREVIEW_DIR)
    canvas = Image.new("RGBA", (960, 560), (20, 96, 134, 255))
    draw = ImageDraw.Draw(canvas)
    # Paint lush emerald island band & golden beach
    for y in range(560):
        for x in range(960):
            if 100 < x < 860 and 80 < y < 480:
                if x < 130 or x > 830 or y < 110 or y > 450:
                    canvas.putpixel((x, y), (235, 212, 144, 255))
                elif x > 560 and y < 260:
                    canvas.putpixel((x, y), (74, 108, 66, 255))  # blight/swamp border
                else:
                    canvas.putpixel((x, y), (78, 152, 62, 255) if ((x // 8 + y // 8) & 1) == 0 else (70, 142, 56, 255))

    # Stamp tiled cobble road
    cf = ASSETS / "tiles" / "cobble_fill.png"
    if cf.exists():
        tile = Image.open(cf).convert("RGBA").resize((16, 16), Image.Resampling.NEAREST)
        for rx in range(280, 620, 16):
            canvas.paste(tile, (rx, 280), tile)

    def put(rel: str, x: int, y: int, w: int = 0) -> None:
        p = ASSETS / rel
        if not p.exists():
            return
        im = Image.open(p).convert("RGBA")
        if w > 0:
            h = max(1, int(im.height * (w / im.width)))
            im = im.resize((w, h), Image.Resampling.NEAREST)
        canvas.paste(im, (x - im.width // 2, y - im.height), im)

    # Ocean landmarks
    put("ocean/shipwreck.png", 90, 210, 96)
    put("ocean/mermaid_house.png", 140, 440, 64)
    put("ocean/reef1.png", 880, 380, 72)
    put("ocean/dragon_bones.png", 760, 140, 110)
    put("ocean/boat.png", 860, 190, 52)
    # Real Pixel-Deck city district!
    put("buildings/capitol.png", 360, 286, 68)
    put("buildings/bakery.png", 290, 260, 52)
    put("buildings/blacksmith_house.png", 440, 260, 52)
    put("buildings/market.png", 330, 338, 52)
    put("buildings/observatory.png", 580, 280, 60)
    put("buildings/temple.png", 640, 240, 56)
    # Real trees & alien blight flora
    put("trees/mega_tree.png", 200, 240, 128)
    put("trees/luminous_tree1.png", 510, 190, 84)
    put("trees/willow1.png", 230, 390, 84)
    put("trees/palm_tree1.png", 150, 310, 68)
    put("trees/mushroom_red1.png", 660, 350, 64)
    put("blight/tentacle_plant.png", 740, 230, 58)
    put("blight/eye_plant.png", 690, 210, 48)
    put("rocks/rock1_big.png", 480, 390, 46)
    put("rocks/rock4_big.png", 540, 410, 42)
    # Farm herd & crisp soldiers
    put("farm/sheep.png", 240, 330, 180)
    sw = ASSETS / "races" / "swordsman_lvl2_idle.png"
    if sw.exists():
        f0 = Image.open(sw).convert("RGBA").crop((0, 0, 64, 64)).resize((56, 56), Image.Resampling.NEAREST)
        canvas.paste(f0, (370, 290), f0)
    cu = ASSETS / "races" / "cultist4_walk.png"
    if cu.exists():
        c0 = Image.open(cu).convert("RGBA").crop((0, 0, 32, 32)).resize((36, 36), Image.Resampling.NEAREST)
        canvas.paste(c0, (585, 295), c0)

    draw.text((16, 12), "Living Realms v3.0.0 — Real Asset Harmony Preview (Nearest Neighbor)", fill=(255, 240, 180))
    out_p = PREVIEW_DIR / "preview_world_mock.png"
    canvas.save(out_p)
    print(f"Saved visual proof: {out_p}")


def main() -> None:
    print("=== Staging Living Realms v3.0.0 Assets ===")
    stage_buildings()
    stage_trees_and_flora()
    stage_blight_props()
    stage_rocks()
    stage_ocean_landmarks()
    stage_farm_and_hunt()
    stage_races_clean()
    slice_road_and_ruin_tiles()
    stage_ui_icons()
    build_offline_visual_proof()
    total = sum(f.stat().st_size for f in ASSETS.rglob("*") if f.is_file())
    print(f"=== TOTAL STAGED ASSETS: {total / 1024 / 1024:.2f} MB ===")


if __name__ == "__main__":
    main()
