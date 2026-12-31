class_name AssetAtlas
extends RefCounted

## Living Realms v15.0.0 — Unified Real Pixel-Art Asset Atlas & Animation Registry.
## Loads all staged macro PNG assets ONCE on boot (TEXTURE_FILTER_NEAREST) with verified
## grid bounds and ETC2 decompress()+RGBA8 safety. v15_arena side-view Coliseum sheets
## and portraits are lazy-loaded strictly on demand. Zero per-frame allocations!

var _baked: bool = false
var _bld_cache: Dictionary = {}        # filename -> Texture2D
var _road_atlas_tex: Texture2D = null  # v11 64x160 5-row seamless road ribbon atlas
var _tree_cache: Dictionary = {}       # int prop_id -> Texture2D
var _tree_img_cache: Dictionary = {}   # int prop_id -> Image (atlas stamps!)
var _rock_cache: Array[Texture2D] = []
var _ocean_cache: Dictionary = {}      # key -> Texture2D
var _ruin_cache: Dictionary = {}       # key -> Texture2D
var _extra_prop_cache: Dictionary = {} # key -> Texture2D
var _glow_cache: Dictionary = {}       # kind -> Texture2D (128x128 smooth radial)
var _biome_tex_imgs: Dictionary = {}   # key -> 32x32 RGBA8 Image
var _power_tex_cache: Dictionary = {}  # key -> Texture2D (fx/powers/*.png)
var _power_icon_cache: Dictionary = {} # power_id -> Texture2D (ui_frames/pwr_*.png)
var _bridge_cache: Dictionary = {}     # "style_dir" -> Texture2D
var _tile_imgs: Dictionary = {}       # key -> 8x8 Image
var _tuft_imgs: Array[Image] = []     # tuft_0..5 micro-detail stamps
var _npc_texs: Array[AtlasTexture] = [] # 64 unique 32x32 RPG villagers (8x8)
var _leader_texs: Dictionary = {}     # int race -> Texture2D
var _ui_icons: Dictionary = {}        # key -> Texture2D
var _anims: Dictionary = {}           # key -> {rows, fps, size, is_farm, row_count}
var _fx_strips: Dictionary = {}       # key -> Array[AtlasTexture]
var _banner_cache: Dictionary = {}    # int key -> ImageTexture
var _v15_macro_cache: Dictionary = {} # key -> Texture2D (assets/v15_macro/)
var _arena_manifest_loaded: bool = false
var _arena_manifest: Dictionary = {}
var _arena_portrait_cache: Dictionary = {} # fighter_id -> Texture2D
var _arena_clip_cache: Dictionary = {}     # "fighter_id:clip" -> Texture2D
var _arena_frame_cache: Dictionary = {}    # "fighter_id:clip:frame" -> AtlasTexture (preserved across Arena exits!)
var _v160_arena_backdrop_tex: Texture2D = null
var _v161_arena_bowl_tex: Texture2D = null
var _v161_arena_parapet_tex: Texture2D = null
var _v161_arena_floor_tex: Texture2D = null
var _v161_arena_banners_tex: Texture2D = null
var _v153_village_tex: Texture2D = null
var _v153_village_pools: Dictionary = {"residential": [], "workshop": [], "civic": [], "ruin": []}
var _v153_wildlife_tex: Texture2D = null
var _v153_rocks_tex: Texture2D = null
var _v1531_stage_tex: Texture2D = null
var _v1531_stage_entries: Dictionary = {}
var _v1531_crowd_tex: Texture2D = null
var _v1531_crowd_meta: Dictionary = {}
var _v1531_vfx_tex: Texture2D = null
var _v1531_vfx_meta: Dictionary = {}
var _v1531_icons_tex: Texture2D = null
var _v1531_icons_cache: Dictionary = {}
var _v154_fighter_pages: Array[Texture2D] = []
var _v154_fighter_meta: Dictionary = {}
var _v163_fighter_pages: Array[Texture2D] = []
var _v163_fighter_meta: Dictionary = {}
var _v164_fighter_pages: Array[Texture2D] = []
var _v164_fighter_meta: Dictionary = {}
var _v164_vfx_tex: Texture2D = null
var _v164_vfx_meta: Dictionary = {}
var _v164_vfx_clips_cache: Dictionary = {}
var _v164_world_npc_tex: Texture2D = null
var _v164_world_npc_meta: Dictionary = {}
var _v164_world_npc_roles: Array[String] = []
var _v164_world_npc_frame_cache: Dictionary = {}
var _v154_banners_tex: Texture2D = null
var _v154_banners_meta: Dictionary = {}
var _v154_crest_cache: Dictionary = {}
var _v157_vfx_tex: Texture2D = null
var _v157_vfx_meta: Dictionary = {}
var _v157_vfx_clips_cache: Dictionary = {}
var _v159_efk_loaded: bool = false
var _v159_efk_tex: Texture2D = null
var _v159_efk_meta: Dictionary = {}
var _v159_efk_frames_cache: Dictionary = {} # clip_name -> Array[AtlasTexture]
const _EMPTY_VFX_FRAMES: Array = []

var crown_tex: ImageTexture = null
var swords_tex: ImageTexture = null
var shield_tex: ImageTexture = null
var caravan_tex: ImageTexture = null
var white_tex: ImageTexture = null

# Curated prop IDs baked/shared between WorldGen.gd and WorldObserverRenderer.gd
const PROP_FILES := {
	1: "trees/jungle_tree1.png",
	2: "trees/jungle_tree2.png",
	3: "trees/moss_tree1.png",
	4: "trees/moss_tree2.png",
	5: "trees/fruit_tree1.png",
	6: "trees/flower_tree1.png",
	7: "trees/palm_tree1.png",
	8: "trees/palm_tree3.png",
	9: "trees/pine_tree1.png",
	10: "trees/pine_tree2.png",
	11: "trees/snow_tree1.png",
	12: "trees/snow_pine1.png",
	13: "trees/burned_tree1.png",
	14: "trees/burned_tree2.png",
	15: "trees/willow1.png",
	16: "trees/luminous_tree1.png",
	17: "trees/mushroom_red1.png",
	18: "trees/mushroom_beige1.png",
	19: "trees/alien_tree1.png",
	20: "trees/curved_tree1.png",
	21: "trees/swirling_tree1.png",
	22: "trees/white_tree1.png",
	23: "trees/light_tree1.png",
	24: "trees/stump1.png",
	25: "trees/mega_tree.png",
	26: "trees/idol_dragon.png",
	27: "trees/idol_deer.png",
	28: "trees/idol_human.png",
	29: "trees/idol_wolf.png",
	30: "trees/living_gazebo1.png",
	31: "trees/ent_man.png",
	32: "trees/ent_woman.png",
	33: "blight/eye_plant.png",
	34: "blight/jaws_plant.png",
	35: "blight/many_eyes.png",
	36: "blight/meat_flower.png",
	37: "blight/pustules.png",
	38: "blight/tentacle_plant.png",
	39: "blight/blight_ruin.png",
	40: "blight/blight_rock.png",
	41: "blight/bones.png",
	42: "blight/spike_plant.png",
	43: "trees/palm_tree2.png",
	44: "trees/palm_tree4.png",
	45: "trees/jungle_tree3.png",
	46: "trees/moss_tree3.png",
	47: "trees/fruit_tree2.png",
	48: "trees/flower_tree2.png",
	49: "trees/luminous_tree2.png",
	50: "trees/willow2.png",
	51: "trees/ow_tree_oak.png",
	52: "trees/ow_tree_birch.png",
	53: "trees/ow_paid_green.png",
	54: "trees/ow_paid_apple.png",
	55: "trees/ow_summer_tall.png",
	56: "trees/ow_summer_broad.png",
	57: "trees/ow_summer_lush.png",
	58: "trees/ow_summer_med1.png",
	59: "trees/ow_summer_med2.png",
	60: "trees/a2_tree1.png",
	61: "trees/a2_tree2.png",
	62: "trees/a2_tree3.png",
	63: "trees/a2_tree_autumn.png",
	64: "trees/a2_tree_blight.png",
	65: "trees/v9_frost_pine1.png",
	66: "trees/v9_frost_pine2.png",
	67: "trees/v9_acacia.png",
	68: "trees/v9_saguaro.png",
	69: "trees/v9_oasis_palm.png",
	70: "trees/v9_sakura_tree1.png",
	71: "trees/v9_sakura_tree2.png",
	72: "trees/v9_obsidian_spire.png",
	73: "trees/v9_canyon_spire.png",
	74: "trees/v9_volcano_vent.png",
	75: "trees/v10_volcano_1.png",
	76: "trees/v10_volcano_2.png",
	# v13.0.0 Biome-matched natural decor props (77..99; 100+ reserved for rocks!)
	77: "props/v13_flower_red.png",
	78: "props/v13_flower_yellow.png",
	79: "props/v13_flower_blue.png",
	80: "props/v13_flower_white.png",
	81: "props/v13_flower_pink.png",
	82: "props/v13_tall_grass.png",
	83: "props/v13_fern.png",
	84: "props/v13_reeds.png",
	85: "props/v13_lily_pad.png",
	86: "props/v13_pebbles.png",
	87: "props/v13_mossy_boulder.png",
	88: "props/v13_fallen_log.png",
	89: "props/v13_driftwood.png",
	90: "props/v13_shells.png",
	91: "props/v13_starfish.png",
	92: "props/v13_dry_shrub.png",
	93: "props/v13_tumbleweed.png",
	94: "props/v13_cactus_sm.png",
	95: "props/v13_snow_clump.png",
	96: "props/v13_frozen_shrub.png",
	97: "props/v13_ash_cinder.png",
	98: "props/v13_glow_shrooms.png",
	99: "props/v13_berry_bush.png",
}

const OCEAN_FILES := {
	"shipwreck": "ocean/shipwreck.png",
	"boat": "ocean/boat.png",
	"dragon_bones": "ocean/dragon_bones.png",
	"fish_bones": "ocean/fish_bones.png",
	"mermaid_house": "ocean/mermaid_house.png",
	"reef1": "ocean/reef1.png",
	"reef2": "ocean/reef2.png",
	"reef3": "ocean/reef3.png",
	"coral_pink": "ocean/coral_pink.png",
	"coral_violet": "ocean/coral_violet.png",
	"coral_blue": "ocean/coral_blue.png",
	"coral_red": "ocean/coral_red.png",
	"starfish1": "ocean/starfish1.png",
	"starfish2": "ocean/starfish2.png",
	"anchor": "ocean/anchor.png",
	"crab": "ocean/crab.png",
	"shell_pearl": "ocean/shell_pearl.png",
	"shell_large": "ocean/shell_large.png",
	"turtle_shell": "ocean/turtle_shell.png",
	"statue1": "ocean/statue1.png",
	"statue2": "ocean/statue2.png",
}

const RUIN_FILES := {
	"arch1": "ruins/arch1.png",
	"arch2": "ruins/arch2.png",
	"pillar1": "ruins/pillar1.png",
	"statue_marble": "ruins/statue_marble.png",
	"blue_gray_1": "ruins/blue_gray_1.png",
	"blue_gray_2": "ruins/blue_gray_2.png",
	"blue_gray_3": "ruins/blue_gray_3.png",
	"brown_gray_1": "ruins/brown_gray_1.png",
	"brown_gray_2": "ruins/brown_gray_2.png",
	"brown_gray_3": "ruins/brown_gray_3.png",
	"brown_1": "ruins/brown_1.png",
	"brown_2": "ruins/brown_2.png",
	"brown_3": "ruins/brown_3.png",
	"sand_1": "ruins/sand_1.png",
	"sand_2": "ruins/sand_2.png",
	"sand_3": "ruins/sand_3.png",
	"snow_1": "ruins/snow_1.png",
	"snow_2": "ruins/snow_2.png",
	"snow_3": "ruins/snow_3.png",
	"water_1": "ruins/water_1.png",
	"water_2": "ruins/water_2.png",
	"water_3": "ruins/water_3.png",
	"white_1": "ruins/white_1.png",
	"white_2": "ruins/white_2.png",
	"white_3": "ruins/white_3.png",
	"yellow_1": "ruins/yellow_1.png",
	"yellow_2": "ruins/yellow_2.png",
	"yellow_3": "ruins/yellow_3.png",
}

const EXTRA_PROP_FILES := {
	"dragon_skull_big": "props/dragon_skull_big.png",
	"dragon_skull_med": "props/dragon_skull_med.png",
	"dragon_skull_sm": "props/dragon_skull_sm.png",
	"dragon_skull_axe_big": "props/dragon_skull_axe_big.png",
	"dragon_skull_axe_med": "props/dragon_skull_axe_med.png",
	"dragon_skull_axe_sm": "props/dragon_skull_axe_sm.png",
	"dragon_skull_gold_big": "props/dragon_skull_gold_big.png",
	"dragon_skull_gold_med": "props/dragon_skull_gold_med.png",
	"dragon_skull_gold_sm": "props/dragon_skull_gold_sm.png",
	"barrel_a": "props/barrel_a.png",
	"barrel_b": "props/barrel_b.png",
	"statue_knight_a": "props/statue_knight_a.png",
	"statue_knight_b": "props/statue_knight_b.png",
	"statue_knight_c": "props/statue_knight_c.png",
	"banner_red_tall": "props/banner_red_tall.png",
	"banner_blue_tall": "props/banner_blue_tall.png",
	"banner_red_round": "props/banner_red_round.png",
	"banner_blue_round": "props/banner_blue_round.png",
	"banner_red_sm": "props/banner_red_sm.png",
	"banner_blue_sm": "props/banner_blue_sm.png",
	"banner_red_sm_low": "props/banner_red_sm_low.png",
	"banner_blue_sm_low": "props/banner_blue_sm_low.png",
	"ow_bush1": "props/ow_bush1.png",
	"ow_bush2": "props/ow_bush2.png",
	"ow_cactus": "props/ow_cactus.png",
	"ow_dry_grass": "props/ow_dry_grass.png",
	"ow_flowers": "props/ow_flowers.png",
	"ow_pebbles": "props/ow_pebbles.png",
	"ow_shrub": "props/ow_shrub.png",
	"ow_stone_small": "props/ow_stone_small.png",
	"ow_paid_bush": "props/ow_paid_bush.png",
	"ow_paid_berry_bush": "props/ow_paid_berry_bush.png",
	"ow_paid_stump": "props/ow_paid_stump.png",
	"ow_paid_branch": "props/ow_paid_branch.png",
	"ow_plant_sprout": "props/ow_plant_sprout.png",
	"ow_plant_flower_gold": "props/ow_plant_flower_gold.png",
	"ow_plant_flower_violet": "props/ow_plant_flower_violet.png",
	"ow_log": "props/ow_log.png",
	"ow_stump": "props/ow_stump.png",
	"ow_signpost": "props/ow_signpost.png",
	"ow_campfire": "props/ow_campfire.png",
	"ow_tent": "props/ow_tent.png",
	"a2_bush1": "props/a2_bush1.png",
	"a2_bush2": "props/a2_bush2.png",
	"a2_plant4": "props/a2_plant4.png",
	"a2_sign1": "props/a2_sign1.png",
	"a2_sign2": "props/a2_sign2.png",
	"a2_lantern": "props/a2_lantern.png",
	"v11_farm_fence": "props/v11_farm_fence.png",
	"v11_farm_hay": "props/v11_farm_hay.png",
	"v11_farm_scarecrow": "props/v11_farm_scarecrow.png",
	"v13_wild_wheat": "props/v13_wild_wheat.png",
}

const GLOW_FILES := {
	"amber": "fx/glow_amber.png",
	"violet": "fx/glow_violet.png",
	"emerald": "fx/glow_emerald.png",
	"crimson": "fx/glow_crimson.png",
}

const POWER_TEX_FILES := {
	"fx_shockwave_ring": "fx/powers/fx_shockwave_ring.png",
	"decal_crater": "fx/powers/decal_crater.png",
	"decal_fissure": "fx/powers/decal_fissure.png",
	"decal_blight_pool": "fx/powers/decal_blight_pool.png",
	"decal_rune_gold": "fx/powers/decal_rune_gold.png",
	"reticle_ring": "fx/powers/reticle_ring.png",
}

const POWER_IDS: Array[String] = [
	"meteor_shower", "lightning", "quake", "storm",
	"golden_age", "bloom", "spawn_champion", "raise_city",
	"blight_seed", "apex_raid", "spark_war", "spawn_herd",
]

# Safe icon fallbacks for v11.1.0 god powers reusing verified existing PNGs (zero missing res:// refs).
const POWER_ICON_FALLBACKS := {
	"tornado": "ui/ic_storm.png",
	"festival": "ui_frames/ic_star.png",
	"erupt": "ui/ic_flame_red.png",
}

const BIOME_TEX_FILES := {
	"grass_a": "tiles/biomes/grass_a.png",
	"grass_b": "tiles/biomes/grass_b.png",
	"forest": "tiles/biomes/forest.png",
	"desert": "tiles/biomes/desert.png",
	"water": "tiles/biomes/water.png",
	"sand_fine": "tiles/biomes/sand_fine.png",
	"sand_dune": "tiles/biomes/sand_dune.png",
	"sand_terra": "tiles/biomes/sand_terra.png",
	"dirt_loam": "tiles/biomes/dirt_loam.png",
	"dirt_peat": "tiles/biomes/dirt_peat.png",
	"stone_granite": "tiles/biomes/stone_granite.png",
	"stone_slabs": "tiles/biomes/stone_slabs.png",
	"brick_warm": "tiles/biomes/brick_warm.png",
	"wood_planks": "tiles/biomes/wood_planks.png",
	"water_caustic": "tiles/biomes/water_caustic.png",
	"ground_grass_tex": "tiles/biomes/ground_grass_tex.png",
	"v9_tundra": "tiles/biomes/v9_tundra.png",
	"v9_savanna": "tiles/biomes/v9_savanna.png",
	"v9_badlands": "tiles/biomes/v9_badlands.png",
	"v9_blossom": "tiles/biomes/v9_blossom.png",
	"v9_oasis_grass": "tiles/biomes/v9_oasis_grass.png",
	"v9_volcanic_ash": "tiles/biomes/v9_volcanic_ash.png",
	"v9_lava": "tiles/biomes/v9_lava.png",
	"v162_snow_rock": "tiles/biomes/v162_snow_rock.png",
	"v11_farm_soil": "tiles/biomes/v11_farm_soil.png",
	"v11_farm_wheat": "tiles/biomes/v11_farm_wheat.png",
	"v11_farm_greens": "tiles/biomes/v11_farm_greens.png",
}

const V9_BUILDING_FILES: Array[String] = [
	# Humans (6)
	"v9_hum_keep.png", "v9_hum_cathedral.png", "v9_hum_windmill.png",
	"v9_hum_manor.png", "v9_hum_watchtower.png", "v9_hum_market.png",
	# Sylvan (6)
	"v9_syl_great_tree.png", "v9_syl_leaf_hut.png", "v9_syl_canopy_tower.png",
	"v9_syl_conservatory.png", "v9_syl_root_shrine.png", "v9_syl_grove_hall.png",
	# Ashveil (6)
	"v9_ash_blood_spire.png", "v9_ash_mausoleum.png", "v9_ash_belfry.png",
	"v9_ash_observatory.png", "v9_ash_velvet_manor.png", "v9_ash_lantern_gate.png",
	# Ironkin (6)
	"v9_irn_citadel.png", "v9_irn_foundry.png", "v9_irn_stone_hall.png",
	"v9_irn_clocktower.png", "v9_irn_bastion.png", "v9_irn_smelter.png",
	# Sporeborn/Blight (6)
	"v9_blt_spore_hive.png", "v9_blt_bulb_dome.png", "v9_blt_chitin_spire.png",
	"v9_blt_pustule_nest.png", "v9_blt_acid_pit.png", "v9_blt_mycel_gate.png",
	# Orcs (6)
	"v9_orc_warhall.png", "v9_orc_skull_tent.png", "v9_orc_longhouse.png",
	"v9_orc_bone_forge.png", "v9_orc_palisade_tower.png", "v9_orc_war_pit.png",
	# Biome overrides (8)
	"v9_bio_tundra_lodge.png", "v9_bio_tundra_hall.png",
	"v9_bio_desert_adobe.png", "v9_bio_desert_bazaar.png",
	"v9_bio_volc_shrine.png", "v9_bio_volc_forge.png",
	"v9_bio_sakura_pagoda.png", "v9_bio_sakura_teahouse.png",
]

const BRIDGE_STYLES: Array[String] = ["wood", "stone", "rope", "blight"]
const BRIDGE_DIRS: Array[String] = ["h", "v"]

const UI_ICON_FILES := {
	"fire": "ui/ic_fire.png",
	"flame": "ui/ic_flame_red.png",
	"ember": "ui/ic_ember.png",
	"ice": "ui/ic_ice.png",
	"storm": "ui/ic_storm.png",
	"skull": "ui/ic_skull.png",
	"crown": "ui/ic_crown.png",
	"gold": "ui/ic_gold.png",
	"scroll": "ui/ic_scroll.png",
	"magic": "ui/ic_magic.png",
	"lock": "ui/ic_lock.png",
	"potion_purple": "ui/ic_potion_purple.png",
	"potion_red": "ui/ic_potion_red.png",
	"feather": "ui/ic_feather.png",
	"shield": "ui/ic_shield.png",
	"chat": "ui/ic_chat.png",
	"orb_blue": "ui/ic_orb_blue.png",
	"orb_green": "ui/ic_orb_green.png",
	"axe": "ui/ic_axe.png",
}

# v15.0.0 Perspective-Safe Dual-Scale ASSETS3 Registries
const V15_MACRO_DIR: String = "res://assets/v15_macro/"
const V15_ARENA_DIR: String = "res://assets/v15_arena/"
const V15_ARENA_MANIFEST_PATH: String = "res://assets/v15_arena/manifest.json"

const V15_MACRO_FILES := {
	"tree_autumn_strip": "tree_autumn_strip.png",
	"portal_strip": "portal_strip.png",
	"dog_golden": "dog_golden.png",
	"dog_akita": "dog_akita.png",
	"dog_dane": "dog_dane.png",
	"dog_schnauzer": "dog_schnauzer.png",
	"dog_bernard": "dog_bernard.png",
	"dog_husky": "dog_husky.png",
	"tree_sep_0": "tree_sep_0.png",
	"tree_sep_1": "tree_sep_1.png",
	"tree_sep_2": "tree_sep_2.png",
	"tree_sep_3": "tree_sep_3.png",
	"tree_sep_4": "tree_sep_4.png",
	"tree_sep_5": "tree_sep_5.png",
	"tree_sep_6": "tree_sep_6.png",
	"tree_sep_7": "tree_sep_7.png",
	"tree_sep_8": "tree_sep_8.png",
	"tree_sep_9": "tree_sep_9.png",
}


func bake_all() -> void:
	if _baked:
		return
	_baked = true
	var wp := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	wp.fill(Color.WHITE)
	white_tex = ImageTexture.create_from_image(wp)

	_bake_badges()
	_load_tiles()
	_road_atlas_tex = _load_tex("tiles/roads/v11_road_atlas.png")
	_load_biome_textures()
	_load_tufts()
	_load_bridges()
	_load_props()
	_load_rocks()
	_load_ocean()
	_load_ruins()
	_load_extra_props()
	_load_glows()
	_load_power_assets()
	_load_ui_icons()
	_load_rpg_npcs()
	_load_animations()
	_load_fx_strips()
	_load_v15_macro()
	_prewarm_v9_buildings()
	_load_v153_atlases()
	_load_v1531_atlases()


func _load_tex(rel: String) -> Texture2D:
	var full: String = "res://assets/" + rel
	if ResourceLoader.exists(full):
		return load(full) as Texture2D
	return null


func _ensure_rgba8(im: Image) -> Image:
	if im == null or im.is_empty():
		return null
	var copy: Image = im.duplicate() as Image
	if copy == null or copy.is_empty():
		return null
	if copy.is_compressed():
		var err: Error = copy.decompress()
		if err != OK or copy.is_compressed():
			return null
	if copy.get_format() != Image.FORMAT_RGBA8:
		copy.convert(Image.FORMAT_RGBA8)
	return copy


func _load_img(rel: String) -> Image:
	var tex: Texture2D = _load_tex(rel)
	if tex != null:
		return _ensure_rgba8(tex.get_image())
	return null


func _load_tiles() -> void:
	# 5 feathered narrow race road tiles (v9_road0..4.png with fallback to legacy road%d_fill.png)
	# 0=Ashveil, 1=Sylvan, 2=Ironkin, 3=Blight/Orcs/Ruins, 4=Humans
	for i in range(5):
		var rim: Image = _load_img("tiles/roads/v9_road%d.png" % i)
		if rim == null:
			rim = _load_img("tiles/roads/road%d_fill.png" % i)
		if rim != null:
			if rim.get_width() != 8 or rim.get_height() != 8:
				rim.resize(8, 8, Image.INTERPOLATE_NEAREST)
			_tile_imgs["road%d" % i] = rim

	for pair: Array in [
		["cobble", "tiles/cobble_fill.png"],
		["slate", "tiles/slate_fill.png"],
		["ruin", "tiles/ruin_fill.png"],
	]:
		var im: Image = _load_img(str(pair[1]))
		if im != null:
			im.resize(8, 8, Image.INTERPOLATE_NEAREST)
			_tile_imgs[str(pair[0])] = im


func _prewarm_v9_buildings() -> void:
	for fn: String in V9_BUILDING_FILES:
		get_building_tex(fn)


func _load_biome_textures() -> void:
	_biome_tex_imgs.clear()
	for key_var in BIOME_TEX_FILES.keys():
		var key: String = str(key_var)
		var im: Image = _load_img(str(BIOME_TEX_FILES[key_var]))
		if im != null:
			_biome_tex_imgs[key] = im


func _load_glows() -> void:
	_glow_cache.clear()
	for key_var in GLOW_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(GLOW_FILES[key_var]))
		if t != null:
			_glow_cache[key] = t


func _load_power_assets() -> void:
	_power_tex_cache.clear()
	for key_var in POWER_TEX_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(POWER_TEX_FILES[key_var]))
		if t != null:
			_power_tex_cache[key] = t
	_power_icon_cache.clear()
	for pid: String in POWER_IDS:
		var it: Texture2D = _load_tex("ui_frames/pwr_%s.png" % pid)
		if it != null:
			_power_icon_cache[pid] = it
	for fb_key_var in POWER_ICON_FALLBACKS.keys():
		var fb_key: String = str(fb_key_var)
		if not _power_icon_cache.has(fb_key):
			var ft: Texture2D = _load_tex(str(POWER_ICON_FALLBACKS[fb_key_var]))
			if ft != null:
				_power_icon_cache[fb_key] = ft


func _load_tufts() -> void:
	_tuft_imgs.clear()
	for i in range(6):
		var im: Image = _load_img("tiles/details/tuft_%d.png" % i)
		if im != null:
			var maxd: int = maxi(im.get_width(), im.get_height())
			if maxd > 8:
				var nw: int = maxi(2, int(round(float(im.get_width()) * 8.0 / float(maxd))))
				var nh: int = maxi(2, int(round(float(im.get_height()) * 8.0 / float(maxd))))
				im.resize(nw, nh, Image.INTERPOLATE_NEAREST)
			_tuft_imgs.append(im)


func _load_bridges() -> void:
	_bridge_cache.clear()
	for style: String in BRIDGE_STYLES:
		for d: String in BRIDGE_DIRS:
			var key: String = "%s_%s" % [style, d]
			var t: Texture2D = _load_tex("bridges/%s.png" % key)
			if t != null:
				_bridge_cache[key] = t


func _load_props() -> void:
	for pid_var in PROP_FILES.keys():
		var pid: int = int(pid_var)
		var rel: String = str(PROP_FILES[pid_var])
		var tex: Texture2D = _load_tex(rel)
		if tex != null:
			_tree_cache[pid] = tex
			var s_im: Image = _ensure_rgba8(tex.get_image())
			if s_im != null:
				var stamp_sz: int = 22 if (pid == 25 or pid == 26) else (16 if pid <= 16 or (pid >= 27 and pid <= 32) or pid >= 43 else 13)
				var w: int = s_im.get_width()
				var h: int = s_im.get_height()
				var maxd: int = maxi(w, h)
				if maxd > stamp_sz:
					var nw: int = maxi(4, int(round(float(w) * float(stamp_sz) / float(maxd))))
					var nh: int = maxi(4, int(round(float(h) * float(stamp_sz) / float(maxd))))
					s_im.resize(nw, nh, Image.INTERPOLATE_NEAREST)
				_tree_img_cache[pid] = s_im


func _load_rocks() -> void:
	for idx in range(1, 9):
		for tag: String in ["big", "med"]:
			var t: Texture2D = _load_tex("rocks/rock%d_%s.png" % [idx, tag])
			if t != null:
				_rock_cache.append(t)


func _load_ocean() -> void:
	for key_var in OCEAN_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(OCEAN_FILES[key_var]))
		if t != null:
			_ocean_cache[key] = t


func _load_ruins() -> void:
	for key_var in RUIN_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(RUIN_FILES[key_var]))
		if t != null:
			_ruin_cache[key] = t


func _load_extra_props() -> void:
	for key_var in EXTRA_PROP_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(EXTRA_PROP_FILES[key_var]))
		if t != null:
			_extra_prop_cache[key] = t


func _load_ui_icons() -> void:
	for key_var in UI_ICON_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(UI_ICON_FILES[key_var]))
		if t != null:
			_ui_icons[key] = t


func _load_v15_macro() -> void:
	_v15_macro_cache.clear()
	for key_var in V15_MACRO_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex("v15_macro/" + str(V15_MACRO_FILES[key_var]))
		if t != null:
			_v15_macro_cache[key] = t


func _load_rpg_npcs() -> void:
	_npc_texs.clear()
	var tex: Texture2D = _load_tex("npcs/rpg_npcs.png")
	if tex == null:
		return
	# Verified 256x256 -> 8x8 @ 32x32 (64 unique non-empty villagers!)
	const CW: int = 32
	const CH: int = 32
	var tw: int = tex.get_width()
	var th: int = tex.get_height()
	for r in range(8):
		if (r + 1) * CH > th:
			break
		for c in range(8):
			if (c + 1) * CW > tw:
				break
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(float(c * CW), float(r * CH), float(CW), float(CH))
			at.filter_clip = true
			_npc_texs.append(at)


func _load_animations() -> void:
	# dir_mode: 0 = (D,L,R,U) leader/champ/cult; 1 = (U,D,L,R) farm; 2 = (D,U,L,R) orc/vamp/slime
	# Faction leaders leader_r0..3.png (verified 192x128 -> 6x4 @ 32x32)
	for r_i in range(4):
		var key: String = "leader_r%d" % r_i
		_reg_anim(key, "races/leader_r%d.png" % r_i, 6, 4, 32, 32, 7.0, [6, 6, 6, 6], 0)
		if _anims.has(key):
			var rows: Array = (_anims[key] as Dictionary)["rows"]
			if not rows.is_empty() and not (rows[0] as Array).is_empty():
				_leader_texs[r_i] = (rows[0] as Array)[0] as Texture2D

	# Armored race champions champ_r0..3 (verified 64x64; Idle row 3 has 4 frames!)
	for r_i in range(4):
		_reg_anim("champ_r%d_walk" % r_i, "races/champ_r%d_walk.png" % r_i, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 0)
		_reg_anim("champ_r%d_idle" % r_i, "races/champ_r%d_idle.png" % r_i, 12, 4, 64, 64, 6.0, [12, 12, 12, 4], 0)
		_reg_anim("champ_r%d_atk" % r_i, "races/champ_r%d_atk.png" % r_i, 8, 4, 64, 64, 12.0, [8, 8, 8, 8], 0)

	# Ashveil Cultists 2..6 ONLY (verified clean, zero baked shadow disc; Idle row 3 has 6 frames!)
	for c_i in range(2, 7):
		_reg_anim("cult%d_walk" % c_i, "races/cultist%d_walk.png" % c_i, 6, 4, 32, 32, 7.0, [6, 6, 6, 6], 0)
		_reg_anim("cult%d_idle" % c_i, "races/cultist%d_idle.png" % c_i, 12, 4, 32, 32, 5.0, [12, 12, 12, 6], 0)
		_reg_anim("cult%d_pray" % c_i, "races/cultist%d_pray.png" % c_i, 12, 4, 32, 32, 6.0, [12, 12, 12, 12], 0)

	# v5.0.0 Orcs 1..3 (64x64, dir_mode=2 -> 0=D, 1=U, 2=L, 3=R; cols 4/6/8)
	for o_i in range(1, 4):
		_reg_anim("orc%d_idle" % o_i, "races/orc%d_idle.png" % o_i, 4, 4, 64, 64, 6.0, [4, 4, 4, 4], 2)
		_reg_anim("orc%d_walk" % o_i, "races/orc%d_walk.png" % o_i, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 2)
		_reg_anim("orc%d_atk" % o_i, "races/orc%d_attack.png" % o_i, 8, 4, 64, 64, 12.0, [8, 8, 8, 8], 2)

	# v5.0.0 Vampires 1..3 (64x64, dir_mode=2 -> 0=D, 1=U, 2=L, 3=R; cols 4/6/12)
	for v_i in range(1, 4):
		_reg_anim("vamp%d_idle" % v_i, "races/vamp%d_idle.png" % v_i, 4, 4, 64, 64, 6.0, [4, 4, 4, 4], 2)
		_reg_anim("vamp%d_walk" % v_i, "races/vamp%d_walk.png" % v_i, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 2)
		_reg_anim("vamp%d_atk" % v_i, "races/vamp%d_attack.png" % v_i, 12, 4, 64, 64, 14.0, [12, 12, 12, 12], 2)

	# v5.0.0 Slimes 1..3 (64x64, dir_mode=2 -> 0=D, 1=U, 2=L, 3=R; atk cols [10, 11, 9])
	var slime_atk_cols: Array[int] = [10, 11, 9]
	for s_i in range(1, 4):
		var ac: int = slime_atk_cols[s_i - 1]
		_reg_anim("slime%d_idle" % s_i, "enemies/slime%d_idle.png" % s_i, 6, 4, 64, 64, 6.0, [6, 6, 6, 6], 2)
		_reg_anim("slime%d_walk" % s_i, "enemies/slime%d_walk.png" % s_i, 8, 4, 64, 64, 8.0, [8, 8, 8, 8], 2)
		_reg_anim("slime%d_atk" % s_i, "enemies/slime%d_attack.png" % s_i, ac, 4, 64, 64, 13.0, [ac, ac, ac, ac], 2)

	# v6.0.0 Hakon Frostwatch hero (56x56, dir_mode=2 -> 0=D, 1=U, 2=L, 3=R; cols 1/4/3)
	_reg_anim("hakon_idle", "races/hakon_idle.png", 1, 4, 56, 56, 4.0, [1, 1, 1, 1], 2)
	_reg_anim("hakon_walk", "races/hakon_walk.png", 4, 4, 56, 56, 7.0, [4, 4, 4, 4], 2)
	_reg_anim("hakon_atk", "races/hakon_atk.png", 3, 4, 56, 56, 11.0, [3, 3, 3, 3], 2)

	# v7.3.0 Previously unused swordsman tiers (sw1..3, 64x64, dir_mode=0, idle row 3 has 4 frames)
	for sw_i in range(1, 4):
		_reg_anim("sw%d_idle" % sw_i, "races/swordsman_lvl%d_idle.png" % sw_i, 12, 4, 64, 64, 6.0, [12, 12, 12, 4], 0)
		_reg_anim("sw%d_walk" % sw_i, "races/swordsman_lvl%d_walk.png" % sw_i, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 0)
		_reg_anim("sw%d_atk" % sw_i, "races/swordsman_lvl%d_attack.png" % sw_i, 8, 4, 64, 64, 12.0, [8, 8, 8, 8], 0)

	# v7.3.0 Chaotic-world palette-edited variants (exact source sheet geometry!)
	for orc_v: String in ["orc_blood", "orc_ash"]:
		_reg_anim("%s_idle" % orc_v, "races/%s_idle.png" % orc_v, 4, 4, 64, 64, 6.0, [4, 4, 4, 4], 2)
		_reg_anim("%s_walk" % orc_v, "races/%s_walk.png" % orc_v, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 2)
		_reg_anim("%s_atk" % orc_v, "races/%s_atk.png" % orc_v, 8, 4, 64, 64, 12.0, [8, 8, 8, 8], 2)
	for vamp_v: String in ["vamp_gold", "vamp_frost"]:
		_reg_anim("%s_idle" % vamp_v, "races/%s_idle.png" % vamp_v, 4, 4, 64, 64, 6.0, [4, 4, 4, 4], 2)
		_reg_anim("%s_walk" % vamp_v, "races/%s_walk.png" % vamp_v, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 2)
		_reg_anim("%s_atk" % vamp_v, "races/%s_atk.png" % vamp_v, 12, 4, 64, 64, 14.0, [12, 12, 12, 12], 2)
	_reg_anim("hakon_ember_idle", "races/hakon_ember_idle.png", 1, 4, 56, 56, 4.0, [1, 1, 1, 1], 2)
	_reg_anim("hakon_ember_walk", "races/hakon_ember_walk.png", 4, 4, 56, 56, 7.0, [4, 4, 4, 4], 2)
	_reg_anim("hakon_ember_atk", "races/hakon_ember_atk.png", 3, 4, 56, 56, 11.0, [3, 3, 3, 3], 2)
	for cv: String in ["cult_blight", "cult_ember"]:
		_reg_anim("%s_idle" % cv, "races/%s_idle.png" % cv, 12, 4, 32, 32, 5.0, [12, 12, 12, 6], 0)
		_reg_anim("%s_walk" % cv, "races/%s_walk.png" % cv, 6, 4, 32, 32, 7.0, [6, 6, 6, 6], 0)
		_reg_anim("%s_pray" % cv, "races/%s_pray.png" % cv, 12, 4, 32, 32, 6.0, [12, 12, 12, 12], 0)
	for chv: String in ["champ_chaos", "champ_dawn"]:
		_reg_anim("%s_idle" % chv, "races/%s_idle.png" % chv, 12, 4, 64, 64, 6.0, [12, 12, 12, 4], 0)
		_reg_anim("%s_walk" % chv, "races/%s_walk.png" % chv, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 0)
		_reg_anim("%s_atk" % chv, "races/%s_atk.png" % chv, 8, 4, 64, 64, 12.0, [8, 8, 8, 8], 0)
	_reg_anim("slime_magma_idle", "enemies/slime_magma_idle.png", 6, 4, 64, 64, 6.0, [6, 6, 6, 6], 2)
	_reg_anim("slime_magma_walk", "enemies/slime_magma_walk.png", 8, 4, 64, 64, 8.0, [8, 8, 8, 8], 2)
	_reg_anim("slime_magma_atk", "enemies/slime_magma_atk.png", 9, 4, 64, 64, 13.0, [9, 9, 9, 9], 2)
	_reg_anim("slime_void_idle", "enemies/slime_void_idle.png", 6, 4, 64, 64, 6.0, [6, 6, 6, 6], 2)
	_reg_anim("slime_void_walk", "enemies/slime_void_walk.png", 8, 4, 64, 64, 8.0, [8, 8, 8, 8], 2)
	_reg_anim("slime_void_atk", "enemies/slime_void_atk.png", 11, 4, 64, 64, 13.0, [11, 11, 11, 11], 2)

	# v7.3.0 assets2 TopDownSoldiers chaotic-fantasy regiments (64x64, dir_mode=2 -> 0=D,1=U,2=L,3=R; cols 4/8/4)
	for a2_id: String in [
		"a2_vanguard_gold", "a2_vanguard_iron", "a2_vanguard_blood", "a2_vanguard_void",
		"a2_armored_sylvan", "a2_armored_iron", "a2_armored_crimson",
		"a2_rifle_ash", "a2_rifle_gold",
		"a2_classic_scout", "a2_classic_blight",
	]:
		_reg_anim("%s_idle" % a2_id, "races/%s_idle.png" % a2_id, 4, 4, 64, 64, 6.0, [4, 4, 4, 4], 2)
		_reg_anim("%s_walk" % a2_id, "races/%s_walk.png" % a2_id, 8, 4, 64, 64, 10.0, [8, 8, 8, 8], 2)
		_reg_anim("%s_atk" % a2_id, "races/%s_atk.png" % a2_id, 4, 4, 64, 64, 12.0, [4, 4, 4, 4], 2)

	# v10.0.0 18 Dressed Animated Citizens (cit_{hum,syl,irn}_{0..5}, 64x64, dir_mode=0, idle row 3 = 4!)
	for fam: String in ["hum", "syl", "irn"]:
		for ci in range(6):
			var cid: String = "cit_%s_%d" % [fam, ci]
			_reg_anim("%s_idle" % cid, "races/%s_idle.png" % cid, 12, 4, 64, 64, 6.0, [12, 12, 12, 4], 0)
			_reg_anim("%s_walk" % cid, "races/%s_walk.png" % cid, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], 0)

	# v10.0.0 5 Animated Mutants / Bosses (dir_mode=2: 0=D, 1=U, 2=L, 3=R, uniform rows)
	for mspec: Array in [
		["spore_boar", 32, 4, 6, 5],
		["stalker_jaguar", 32, 4, 6, 6],
		["acid_spitter", 64, 6, 8, 9],
		["armored_ape", 64, 4, 6, 8],
		["apex_alpha", 64, 4, 6, 12],
	]:
		var mid: String = str(mspec[0])
		var msz: int = int(mspec[1])
		var c_id: int = int(mspec[2])
		var c_wk: int = int(mspec[3])
		var c_at: int = int(mspec[4])
		_reg_anim("%s_idle" % mid, "enemies/v10_%s_idle.png" % mid, c_id, 4, msz, msz, 6.0, [c_id, c_id, c_id, c_id], 2)
		_reg_anim("%s_walk" % mid, "enemies/v10_%s_walk.png" % mid, c_wk, 4, msz, msz, 8.0, [c_wk, c_wk, c_wk, c_wk], 2)
		_reg_anim("%s_atk" % mid, "enemies/v10_%s_atk.png" % mid, c_at, 4, msz, msz, 12.0, [c_at, c_at, c_at, c_at], 2)

	# v10.0.0 13 Animated Biome Wildlife (32x32, dir_mode=2: 0=D, 1=U, 2=L, 3=R, uniform rows)
	for wspec: Array in [
		["boar", 4, 6, 5, "run"],
		["ember_boar", 4, 6, 5, "run"],
		["deer", 4, 6, 6, "run"],
		["white_elk", 4, 6, 6, "run"],
		["golden_deer", 4, 6, 6, "run"],
		["fox", 4, 6, 6, "run"],
		["arctic_fox", 4, 6, 6, "run"],
		["desert_fox", 4, 6, 6, "run"],
		["hare", 4, 5, 6, "run"],
		["snow_hare", 4, 5, 6, "run"],
		["grouse", 4, 6, 6, "flight"],
		["sand_grouse", 4, 6, 6, "flight"],
		["raven_grouse", 4, 6, 6, "flight"],
	]:
		var wid: String = str(wspec[0])
		var wc_id: int = int(wspec[1])
		var wc_wk: int = int(wspec[2])
		var wc_mv: int = int(wspec[3])
		var mv_tag: String = str(wspec[4])
		_reg_anim("%s_idle" % wid, "animals/v10_%s_idle.png" % wid, wc_id, 4, 32, 32, 6.0, [wc_id, wc_id, wc_id, wc_id], 2)
		_reg_anim("%s_walk" % wid, "animals/v10_%s_walk.png" % wid, wc_wk, 4, 32, 32, 8.0, [wc_wk, wc_wk, wc_wk, wc_wk], 2)
		_reg_anim("%s_%s" % [wid, mv_tag], "animals/v10_%s_%s.png" % [wid, mv_tag], wc_mv, 4, 32, 32, 10.0, [wc_mv, wc_mv, wc_mv, wc_mv], 2)
		if mv_tag == "flight" and _anims.has("%s_flight" % wid):
			_anims["%s_run" % wid] = _anims["%s_flight" % wid]

	# Farm animals (verified: 6x8 grid, dir_mode=1 -> rows 0=Up, 1=Down, 2=Left, 3=Right!)
	_reg_anim("farm_bull", "farm/bull.png", 6, 4, 64, 64, 5.0, [6, 6, 6, 6], 1)
	_reg_anim("farm_calf", "farm/calf.png", 6, 4, 64, 64, 5.5, [6, 6, 6, 6], 1)
	_reg_anim("farm_sheep", "farm/sheep.png", 6, 4, 32, 32, 5.0, [6, 6, 6, 6], 1)
	_reg_anim("farm_lamb", "farm/lamb.png", 6, 4, 32, 32, 5.5, [6, 6, 6, 6], 1)
	_reg_anim("farm_piglet", "farm/piglet.png", 6, 4, 32, 32, 6.0, [6, 6, 6, 6], 1)
	_reg_anim("farm_rooster", "farm/rooster.png", 6, 4, 32, 32, 6.5, [6, 6, 6, 6], 1)
	_reg_anim("farm_turkey", "farm/turkey.png", 6, 4, 32, 32, 5.5, [6, 6, 6, 6], 1)
	_reg_anim("farm_chick", "farm/chick.png", 6, 4, 16, 16, 6.5, [6, 6, 6, 6], 1)


func _reg_anim(key: String, rel: String, cols: int, rows: int, cw: int, ch: int, fps: float, row_counts: Array, dir_mode: int) -> void:
	var tex: Texture2D = _load_tex(rel)
	if tex == null or cw <= 0 or ch <= 0:
		return
	var tw: int = tex.get_width()
	var th: int = tex.get_height()
	var r_arr: Array = []
	for r in range(rows):
		if (r + 1) * ch > th:
			break
		var cmax: int = int(row_counts[r]) if r < row_counts.size() else cols
		var f_arr: Array = []
		for c in range(cmax):
			if (c + 1) * cw > tw:
				break
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(float(c * cw), float(r * ch), float(cw), float(ch))
			at.filter_clip = true
			f_arr.append(at)
		r_arr.append(f_arr)
	if r_arr.is_empty():
		return
	_anims[key] = {"rows": r_arr, "fps": fps, "size": cw, "dir_mode": dir_mode, "row_count": r_arr.size()}


func _load_fx_strips() -> void:
	for spec: Array in [
		["fire", "fx/brazier_fire_strip.png", 12, 36, 36],
		["fire_alt", "fx/fire_alt_strip.png", 5, 16, 32],
		["water_anim", "fx/water_anim_strip.png", 6, 32, 32],
		["smoke", "fx/smoke_strip.png", 6, 32, 32],
		["siege_fire", "fx/siege_fire_strip.png", 6, 32, 56],
		["ghost", "fx/ghost_strip.png", 16, 48, 64],
		["bird", "fx/bird_strip.png", 7, 24, 24],
		["cat", "fx/cat_strip.png", 6, 24, 24],
		["cursed_tree1", "wonders/cursed_tree1_strip.png", 6, 104, 128],
		["cursed_tree2", "wonders/cursed_tree2_strip.png", 6, 80, 96],
		["cursed_tree3", "wonders/cursed_tree3_strip.png", 6, 64, 64],
		["throne_lord1", "wonders/throne_lord1_strip.png", 6, 80, 112],
		["throne_lord2", "wonders/throne_lord2_strip.png", 6, 96, 112],
		["throne_lord3", "wonders/throne_lord3_strip.png", 6, 48, 80],
		["fx_meteor", "fx/powers/fx_meteor_strip.png", 6, 48, 48],
		["fx_explosion", "fx/powers/fx_explosion_strip.png", 8, 64, 64],
		["fx_lightning", "fx/powers/fx_lightning_strip.png", 5, 48, 144],
		["fx_sunbeam", "fx/powers/fx_sunbeam_strip.png", 6, 64, 128],
		["fx_bloom", "fx/powers/fx_bloom_strip.png", 6, 64, 64],
		["fx_spore", "fx/powers/fx_spore_strip.png", 6, 64, 64],
		["fx_portal", "fx/powers/fx_portal_strip.png", 6, 64, 64],
		["volcano_lava", "fx/v9_lava_strip.png", 4, 32, 32],
		["v10_caldera_lava", "fx/v10_caldera_lava_strip.png", 4, 32, 32],
	]:
		_reg_fx_strip(str(spec[0]), str(spec[1]), int(spec[2]), int(spec[3]), int(spec[4]))


func _reg_fx_strip(key: String, rel: String, cnt: int, cw: int, ch: int) -> void:
	var tex: Texture2D = _load_tex(rel)
	if tex == null or cw <= 0 or ch <= 0 or ch > tex.get_height():
		return
	var tw: int = tex.get_width()
	var frames: Array[AtlasTexture] = []
	for i in range(cnt):
		if (i + 1) * cw > tw:
			break
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(float(i * cw), 0.0, float(cw), float(ch))
		at.filter_clip = true
		frames.append(at)
	if not frames.is_empty():
		_fx_strips[key] = frames


func _bake_badges() -> void:
	var oc := Color(0.06, 0.05, 0.08, 1.0)
	# Crisp golden crown (12x10)
	var cr := Image.create(12, 10, false, Image.FORMAT_RGBA8)
	cr.fill(Color(0, 0, 0, 0))
	for x in range(2, 10):
		cr.set_pixel(x, 5, Color(0.98, 0.78, 0.16))
		cr.set_pixel(x, 6, Color(0.92, 0.68, 0.12))
		cr.set_pixel(x, 7, Color(0.76, 0.50, 0.08))
	for px in [2, 3, 5, 6, 8, 9]:
		cr.set_pixel(px, 3, Color(1.0, 0.90, 0.34))
		cr.set_pixel(px, 4, Color(1.0, 0.82, 0.24))
	cr.set_pixel(5, 2, Color(1.0, 0.95, 0.54))
	cr.set_pixel(6, 2, Color(1.0, 0.95, 0.54))
	cr.set_pixel(5, 6, Color(0.96, 0.22, 0.26))
	crown_tex = ImageTexture.create_from_image(_outline_img(cr, oc))

	# Siege crossed swords (14x14)
	var sw := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	sw.fill(Color(0, 0, 0, 0))
	for i in range(9):
		sw.set_pixel(2 + i, 2 + i, Color(0.92, 0.96, 1.0))
		sw.set_pixel(11 - i, 2 + i, Color(0.92, 0.96, 1.0))
	for dx in range(3):
		sw.set_pixel(2 + dx, 9, Color(0.92, 0.66, 0.20))
		sw.set_pixel(9 + dx, 9, Color(0.92, 0.66, 0.20))
	sw.set_pixel(6, 6, Color(1.0, 0.28, 0.22))
	sw.set_pixel(7, 6, Color(1.0, 0.28, 0.22))
	swords_tex = ImageTexture.create_from_image(_outline_img(sw, oc))

	# Trade caravan covered wagon (14x10)
	var cv := Image.create(14, 10, false, Image.FORMAT_RGBA8)
	cv.fill(Color(0, 0, 0, 0))
	for y in range(2, 6):
		for x in range(3, 11):
			cv.set_pixel(x, y, Color(0.94, 0.89, 0.74) if y < 5 else Color(0.76, 0.68, 0.52))
	for x in range(2, 12):
		cv.set_pixel(x, 6, Color(0.56, 0.36, 0.18))
	cv.set_pixel(4, 7, Color(0.28, 0.20, 0.12))
	cv.set_pixel(9, 7, Color(0.28, 0.20, 0.12))
	caravan_tex = ImageTexture.create_from_image(_outline_img(cv, oc))


func _outline_img(im: Image, oc: Color) -> Image:
	var w: int = im.get_width()
	var h: int = im.get_height()
	var out: Image = im.duplicate() as Image
	for y in range(h):
		for x in range(w):
			if im.get_pixel(x, y).a > 0.2:
				continue
			if (x > 0 and im.get_pixel(x - 1, y).a > 0.4) or \
			   (x + 1 < w and im.get_pixel(x + 1, y).a > 0.4) or \
			   (y > 0 and im.get_pixel(x, y - 1).a > 0.4) or \
			   (y + 1 < h and im.get_pixel(x, y + 1).a > 0.4):
				out.set_pixel(x, y, oc)
	return out


# --- Public Accessors ---

func get_tile_image(key: String) -> Image:
	if _tile_imgs.has(key):
		return _tile_imgs[key] as Image
	return null


func get_road_atlas_tex() -> Texture2D:
	return _road_atlas_tex


func get_road_image(road_kind: int) -> Image:
	# road_kind 1..5 -> road0..road4 (Ashveil, Sylvan, Ironkin, Blight/Ruins, Humans)
	var rk: String = "road%d" % clampi(road_kind - 1, 0, 4)
	if _tile_imgs.has(rk):
		return _tile_imgs[rk] as Image
	if road_kind == 4 and _tile_imgs.has("ruin"):
		return _tile_imgs["ruin"] as Image
	if road_kind == 3 and _tile_imgs.has("slate"):
		return _tile_imgs["slate"] as Image
	if _tile_imgs.has("cobble"):
		return _tile_imgs["cobble"] as Image
	return null


func get_tuft_count() -> int:
	return _tuft_imgs.size()


func get_tuft_image(idx: int) -> Image:
	if _tuft_imgs.is_empty():
		return null
	return _tuft_imgs[posmod(idx, _tuft_imgs.size())]


func get_bridge_tex(style: String, dir: String) -> Texture2D:
	var key: String = "%s_%s" % [style, dir]
	if _bridge_cache.has(key):
		return _bridge_cache[key] as Texture2D
	var fb: String = "wood_%s" % ("v" if dir == "v" else "h")
	if _bridge_cache.has(fb):
		return _bridge_cache[fb] as Texture2D
	return null


func get_ruin_tex(key: String) -> Texture2D:
	if _ruin_cache.has(key):
		return _ruin_cache[key] as Texture2D
	return null


func get_extra_prop_tex(key: String) -> Texture2D:
	if _extra_prop_cache.has(key):
		return _extra_prop_cache[key] as Texture2D
	return null


func get_glow_tex(kind: String) -> Texture2D:
	if _glow_cache.has(kind):
		return _glow_cache[kind] as Texture2D
	return null


func get_biome_tex_image(key: String) -> Image:
	if _biome_tex_imgs.has(key):
		return _biome_tex_imgs[key] as Image
	return null


func get_power_tex(key: String) -> Texture2D:
	if _power_tex_cache.has(key):
		return _power_tex_cache[key] as Texture2D
	return null


func get_power_icon(power_id: String) -> Texture2D:
	if _power_icon_cache.has(power_id):
		return _power_icon_cache[power_id] as Texture2D
	if POWER_ICON_FALLBACKS.has(power_id):
		var fb_tex: Texture2D = _load_tex(str(POWER_ICON_FALLBACKS[power_id]))
		if fb_tex != null:
			_power_icon_cache[power_id] = fb_tex
			return fb_tex
	return null


func get_rpg_npc_tex(idx: int) -> Texture2D:
	if _npc_texs.is_empty():
		return null
	return _npc_texs[posmod(idx, _npc_texs.size())]


func get_leader_tex(race: int) -> Texture2D:
	if _leader_texs.has(race):
		return _leader_texs[race] as Texture2D
	return null


func get_prop_tex(pid: int) -> Texture2D:
	if _tree_cache.has(pid):
		return _tree_cache[pid] as Texture2D
	return null


func get_volcano_tex(variant: int) -> Texture2D:
	return get_prop_tex(75 if (variant & 1) == 0 else 76)


func get_prop_stamp(pid: int) -> Image:
	if _tree_img_cache.has(pid):
		return _tree_img_cache[pid] as Image
	return null


func get_rock_tex(idx: int) -> Texture2D:
	if _rock_cache.is_empty():
		return null
	return _rock_cache[posmod(idx, _rock_cache.size())]


func get_ocean_tex(key: String) -> Texture2D:
	if _ocean_cache.has(key):
		return _ocean_cache[key] as Texture2D
	if _ruin_cache.has(key):
		return _ruin_cache[key] as Texture2D
	return null


func get_building_tex(filename: String) -> Texture2D:
	if filename.is_empty():
		return null
	if _bld_cache.has(filename):
		return _bld_cache[filename] as Texture2D
	var t: Texture2D = _load_tex("buildings/" + filename)
	if t != null:
		_bld_cache[filename] = t
	return t


func get_ui_icon(key: String) -> Texture2D:
	if _ui_icons.has(key):
		return _ui_icons[key] as Texture2D
	return null


func get_fx_frame(kind: String, time_s: float, fps: float, offset_idx: int) -> Texture2D:
	if not _fx_strips.has(kind):
		return null
	var arr: Array = _fx_strips[kind]
	if arr.is_empty():
		return null
	var idx: int = posmod(int(floor(time_s * fps + float(offset_idx))), arr.size())
	return arr[idx] as Texture2D


func get_anim_frame(key: String, facing: Vector2, time_s: float, seed_id: int) -> Texture2D:
	if not _anims.has(key):
		return null
	var an: Dictionary = _anims[key]
	var rows: Array = an["rows"]
	var rc: int = int(an["row_count"])
	var dir_mode: int = int(an["dir_mode"])
	var r: int = 0
	if rc >= 4:
		if dir_mode == 1:
			# Farm pack verified: 0=Up, 1=Down, 2=Left, 3=Right
			if absf(facing.x) >= absf(facing.y):
				r = 3 if facing.x >= 0.0 else 2
			else:
				r = 1 if facing.y >= 0.0 else 0
		elif dir_mode == 2:
			# v5 Orc/Vamp/Slime verified: 0=Down, 1=Up, 2=Left, 3=Right
			if absf(facing.x) >= absf(facing.y):
				r = 3 if facing.x >= 0.0 else 2
			else:
				r = 0 if facing.y >= 0.0 else 1
		else:
			# Leader/Champion/Cultist verified: 0=Down, 1=Left, 2=Right, 3=Up
			if absf(facing.x) >= absf(facing.y):
				r = 2 if facing.x >= 0.0 else 1
			else:
				r = 0 if facing.y >= 0.0 else 3
	if rows.is_empty():
		return null
	var frames: Array = rows[clampi(r, 0, rows.size() - 1)]
	if frames.is_empty():
		return null
	var fps: float = float(an["fps"])
	var fi: int = posmod(int(floor(time_s * fps + float(seed_id) * 0.7)), frames.size())
	return frames[fi] as Texture2D


func clear_banner_cache() -> void:
	_banner_cache.clear()


func get_banner_tex(kid: int, col: Color) -> ImageTexture:
	if _banner_cache.has(kid):
		var cached: Dictionary = _banner_cache[kid]
		if (cached["col"] as Color).is_equal_approx(col):
			return cached["tex"] as ImageTexture
	if _banner_cache.size() >= 128:
		var oldest_k: Variant = _banner_cache.keys()[0]
		_banner_cache.erase(oldest_k)
	# Crisp 24x28 medieval pleated gonfalon banner with burnished-gold crossbar & umber outline
	var im := Image.create(24, 28, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var umber := Color(0.141, 0.102, 0.075, 1.0)
	var gold := Color(0.902, 0.745, 0.416, 1.0)
	var bronze := Color(0.553, 0.427, 0.247, 1.0)
	var iron := Color(0.28, 0.26, 0.25, 1.0)
	# Wrought-iron crossbar + gold end finials
	for x in range(3, 21):
		im.set_pixel(x, 3, iron.lightened(0.15))
		im.set_pixel(x, 4, iron)
	im.set_pixel(2, 3, gold); im.set_pixel(2, 4, bronze)
	im.set_pixel(21, 3, gold); im.set_pixel(21, 4, bronze)
	# Gold hanging ring straps
	for sx in [6, 17]:
		im.set_pixel(sx, 2, bronze)
		im.set_pixel(sx, 5, gold)
	# Pleated swallowtail cloth body
	var pat: int = posmod(kid, 4)
	var accent: Color = col.lerp(gold, 0.65)
	var dark_c: Color = col.darkened(0.32)
	var hi_c: Color = col.lightened(0.18)
	for y in range(5, 25):
		var notch_cut: int = maxi(0, (y - 18) * 1) if y >= 19 else 0
		for x in range(5, 19):
			if absf(float(x) - 11.5) < float(notch_cut):
				continue
			# Vertical pleat shading
			var pleat: float = sin(float(x - 5) * 1.05)
			var c: Color = hi_c if pleat > 0.45 else (dark_c if pleat < -0.45 else col)
			# Burnished gold border along edges & swallowtail notch
			var is_border: bool = (x == 5 or x == 18 or y == 5)
			if y >= 18 and absf(absf(float(x) - 11.5) - float(maxi(0, y - 18))) <= 1.1:
				is_border = true
			if is_border:
				c = gold if pleat >= 0.0 else bronze
			else:
				# Crisp heraldic device centered cleanly inside the gonfalon
				var dx: float = absf(float(x) - 11.5)
				var dy: float = absf(float(y) - 12.5)
				if pat == 0 and dx + dy <= 2.8:
					c = accent
				elif pat == 1 and (dx <= 1.0 and dy <= 3.6 or dy <= 1.0 and dx <= 3.2):
					c = accent
				elif pat == 2 and dy <= 1.1:
					c = accent
				elif pat == 3 and dx <= 1.3 and y >= 7 and y <= 17:
					c = accent
			im.set_pixel(x, y, c)
	# Tiny burnished-gold bottom tassels
	for tx in [5, 18]:
		im.set_pixel(tx, 25, bronze)
		im.set_pixel(tx, 26, gold)
	var tex: ImageTexture = ImageTexture.create_from_image(_outline_img(im, umber))
	_banner_cache[kid] = {"col": col, "tex": tex}
	return tex


# --- v15.0.0 Macro & Lazy Coliseum Arena Accessors ---

func get_v15_macro_tex(key: String) -> Texture2D:
	if _v15_macro_cache.has(key):
		return _v15_macro_cache[key] as Texture2D
	if V15_MACRO_FILES.has(key):
		var t: Texture2D = _load_tex("v15_macro/" + str(V15_MACRO_FILES[key]))
		if t != null:
			_v15_macro_cache[key] = t
			return t
	return null


func has_v15_macro(key: String) -> bool:
	if _v15_macro_cache.has(key):
		return true
	if not V15_MACRO_FILES.has(key):
		return false
	return ResourceLoader.exists(V15_MACRO_DIR + str(V15_MACRO_FILES[key]))


func get_arena_manifest() -> Dictionary:
	if _arena_manifest_loaded:
		return _arena_manifest
	_arena_manifest_loaded = true
	_arena_manifest = {}
	if not FileAccess.file_exists(V15_ARENA_MANIFEST_PATH):
		return _arena_manifest
	var f: FileAccess = FileAccess.open(V15_ARENA_MANIFEST_PATH, FileAccess.READ)
	if f == null:
		return _arena_manifest
	var raw: String = f.get_as_text()
	f.close()
	var parser := JSON.new()
	var err: Error = parser.parse(raw)
	if err == OK and parser.data is Dictionary:
		_arena_manifest = parser.data as Dictionary
	# Merge v15.4.0 packed fighter atlas entries seamlessly into _arena_manifest
	if _v154_fighter_meta.is_empty():
		_load_v154_atlases()
	var f_rects: Dictionary = _v154_fighter_meta.get("rects", {}) as Dictionary
	var f_entries: Dictionary = _v154_fighter_meta.get("fighters", {}) as Dictionary
	for fk_var in f_entries.keys():
		var fid: String = str(fk_var)
		var fd: Dictionary = f_entries[fk_var] as Dictionary
		var src_clips: Dictionary = fd.get("clips", {}) as Dictionary
		var out_clips: Dictionary = {}
		for ck_var in src_clips.keys():
			var cname: String = str(ck_var)
			var cd: Dictionary = src_clips[ck_var] as Dictionary
			var skey: String = str(cd.get("key", ""))
			var r_d: Dictionary = f_rects.get(skey, {}) as Dictionary
			out_clips[cname] = {
				"packed_key": skey,
				"page": int(r_d.get("page", 0)),
				"x": float(r_d.get("x", 0)),
				"y": float(r_d.get("y", 0)),
				"w": float(r_d.get("w", 0)),
				"h": float(r_d.get("h", 0)),
				"frames": int(cd.get("frames", 1)),
				"fps": float(cd.get("fps", 10.0)),
			}
		_arena_manifest[fid] = {
			"packed_v154": true,
			"cell_w": int(fd.get("cell_w", 64)),
			"cell_h": int(fd.get("cell_h", 64)),
			"foot_x": int(fd.get("foot_x", 32)),
			"foot_y": int(fd.get("foot_y", 62)),
			"portrait_key": str(fd.get("portrait_key", "")),
			"clips": out_clips,
		}
	# Merge v16.3.0 diverse race fighter atlas entries seamlessly into _arena_manifest
	if _v163_fighter_meta.is_empty():
		_load_v163_atlases()
	var f163_rects: Dictionary = _v163_fighter_meta.get("rects", {}) as Dictionary
	var f163_entries: Dictionary = _v163_fighter_meta.get("fighters", {}) as Dictionary
	for fk163_var in f163_entries.keys():
		var fid163: String = str(fk163_var)
		var fd163: Dictionary = f163_entries[fk163_var] as Dictionary
		var src_clips163: Dictionary = fd163.get("clips", {}) as Dictionary
		var out_clips163: Dictionary = {}
		for ck163_var in src_clips163.keys():
			var cname163: String = str(ck163_var)
			var cd163: Dictionary = src_clips163[ck163_var] as Dictionary
			var skey163: String = str(cd163.get("key", ""))
			var r_d163: Dictionary = f163_rects.get(skey163, {}) as Dictionary
			out_clips163[cname163] = {
				"packed_key": skey163,
				"page": int(r_d163.get("page", 0)),
				"x": float(r_d163.get("x", 0)),
				"y": float(r_d163.get("y", 0)),
				"w": float(r_d163.get("w", 0)),
				"h": float(r_d163.get("h", 0)),
				"frames": int(cd163.get("frames", 1)),
				"fps": float(cd163.get("fps", 10.0)),
			}
		_arena_manifest[fid163] = {
			"packed_v163": true,
			"cell_w": int(fd163.get("cell_w", 96)),
			"cell_h": int(fd163.get("cell_h", 76)),
			"foot_x": int(fd163.get("foot_x", 48)),
			"foot_y": int(fd163.get("foot_y", 74)),
			"portrait_key": str(fd163.get("portrait_key", "")),
			"clips": out_clips163,
		}
	# Merge v16.4.0 expanded animated fighter atlas entries seamlessly into _arena_manifest
	if _v164_fighter_meta.is_empty():
		_load_v164_atlases()
	var f164_rects: Dictionary = _v164_fighter_meta.get("rects", {}) as Dictionary
	var f164_entries: Dictionary = _v164_fighter_meta.get("fighters", {}) as Dictionary
	for fk164_var in f164_entries.keys():
		var fid164: String = str(fk164_var)
		var fd164: Dictionary = f164_entries[fk164_var] as Dictionary
		var src_clips164: Dictionary = fd164.get("clips", {}) as Dictionary
		var out_clips164: Dictionary = {}
		for ck164_var in src_clips164.keys():
			var cname164: String = str(ck164_var)
			var cd164: Dictionary = src_clips164[ck164_var] as Dictionary
			var skey164: String = str(cd164.get("key", ""))
			var r_d164: Dictionary = f164_rects.get(skey164, {}) as Dictionary
			out_clips164[cname164] = {
				"packed_key": skey164,
				"page": int(r_d164.get("page", 0)),
				"x": float(r_d164.get("x", 0)),
				"y": float(r_d164.get("y", 0)),
				"w": float(r_d164.get("w", 0)),
				"h": float(r_d164.get("h", 0)),
				"frames": int(cd164.get("frames", 1)),
				"fps": float(cd164.get("fps", 10.0)),
			}
		_arena_manifest[fid164] = {
			"packed_v164": true,
			"cell_w": int(fd164.get("cell_w", 80)),
			"cell_h": int(fd164.get("cell_h", 72)),
			"foot_x": int(fd164.get("foot_x", 40)),
			"foot_y": int(fd164.get("foot_y", 70)),
			"portrait_key": str(fd164.get("portrait_key", "")),
			"clips": out_clips164,
		}
	return _arena_manifest


func get_arena_portrait_tex(fighter_id: String) -> Texture2D:
	if fighter_id.is_empty():
		return null
	if _arena_portrait_cache.has(fighter_id):
		return _arena_portrait_cache[fighter_id] as Texture2D
	var manifest: Dictionary = get_arena_manifest()
	if not manifest.has(fighter_id):
		return null
	var entry_var: Variant = manifest[fighter_id]
	if not (entry_var is Dictionary):
		return null
	var entry: Dictionary = entry_var as Dictionary
	if bool(entry.get("packed_v154", false)) or bool(entry.get("packed_v163", false)) or bool(entry.get("packed_v164", false)):
		var is_164: bool = bool(entry.get("packed_v164", false))
		var is_163: bool = bool(entry.get("packed_v163", false))
		var pkey: String = str(entry.get("portrait_key", ""))
		var f_meta: Dictionary = _v164_fighter_meta if is_164 else (_v163_fighter_meta if is_163 else _v154_fighter_meta)
		var f_rects: Dictionary = f_meta.get("rects", {}) as Dictionary
		if f_rects.has(pkey):
			var rd: Dictionary = f_rects[pkey] as Dictionary
			var p_idx: int = int(rd.get("page", 0))
			var pg_tex: Texture2D = get_v164_fighter_page_tex(p_idx) if is_164 else (get_v163_fighter_page_tex(p_idx) if is_163 else get_v154_fighter_page_tex(p_idx))
			if pg_tex != null:
				var at := AtlasTexture.new()
				at.atlas = pg_tex
				at.region = Rect2(float(rd["x"]), float(rd["y"]), float(rd["w"]), float(rd["h"]))
				at.filter_clip = true
				_arena_portrait_cache[fighter_id] = at
				return at
		return null
	var port_file: String = str(entry.get("portrait", ""))
	if port_file.is_empty():
		return null
	var full: String = V15_ARENA_DIR + port_file
	if not ResourceLoader.exists(full):
		return null
	var tex: Texture2D = load(full) as Texture2D
	if tex != null:
		_arena_portrait_cache[fighter_id] = tex
	return tex


func get_arena_clip_tex(fighter_id: String, clip_name: String) -> Texture2D:
	if fighter_id.is_empty() or clip_name.is_empty():
		return null
	var ckey: String = "%s:%s" % [fighter_id, clip_name]
	if _arena_clip_cache.has(ckey):
		return _arena_clip_cache[ckey] as Texture2D
	var manifest: Dictionary = get_arena_manifest()
	if not manifest.has(fighter_id):
		return null
	var entry_var: Variant = manifest[fighter_id]
	if not (entry_var is Dictionary):
		return null
	var entry: Dictionary = entry_var as Dictionary
	var clips_var: Variant = entry.get("clips", null)
	if not (clips_var is Dictionary):
		return null
	var clips: Dictionary = clips_var as Dictionary
	if not clips.has(clip_name):
		return null
	var clip_var: Variant = clips[clip_name]
	if not (clip_var is Dictionary):
		return null
	var clip_d: Dictionary = clip_var as Dictionary
	if bool(entry.get("packed_v154", false)) or bool(entry.get("packed_v163", false)) or bool(entry.get("packed_v164", false)):
		var is_164_c: bool = bool(entry.get("packed_v164", false))
		var is_163_c: bool = bool(entry.get("packed_v163", false))
		var c_pidx: int = int(clip_d.get("page", 0))
		var pg_tex: Texture2D = get_v164_fighter_page_tex(c_pidx) if is_164_c else (get_v163_fighter_page_tex(c_pidx) if is_163_c else get_v154_fighter_page_tex(c_pidx))
		if pg_tex != null and float(clip_d.get("w", 0)) > 0.0:
			var at := AtlasTexture.new()
			at.atlas = pg_tex
			at.region = Rect2(float(clip_d["x"]), float(clip_d["y"]), float(clip_d["w"]), float(clip_d["h"]))
			at.filter_clip = true
			_arena_clip_cache[ckey] = at
			return at
		return null
	var clip_file: String = str(clip_d.get("file", ""))
	if clip_file.is_empty():
		return null
	var full: String = V15_ARENA_DIR + clip_file
	if not ResourceLoader.exists(full):
		return null
	var tex: Texture2D = load(full) as Texture2D
	if tex != null:
		_arena_clip_cache[ckey] = tex
	return tex


func get_arena_anim_frame(fighter_id: String, clip_name: String, time_s: float, seed_id: int = 0) -> Texture2D:
	if fighter_id.is_empty():
		return null
	var manifest: Dictionary = get_arena_manifest()
	if not manifest.has(fighter_id):
		return null
	var entry_var: Variant = manifest[fighter_id]
	if not (entry_var is Dictionary):
		return null
	var entry: Dictionary = entry_var as Dictionary
	var clips_var: Variant = entry.get("clips", null)
	if not (clips_var is Dictionary):
		return null
	var clips: Dictionary = clips_var as Dictionary

	# Normalize common world animation names to Arena clip names
	var resolved_clip: String = clip_name
	if resolved_clip == "walk":
		resolved_clip = "run"
	elif resolved_clip == "attack":
		resolved_clip = "attack1"
	if not clips.has(resolved_clip):
		if resolved_clip == "attack2" and clips.has("attack1"):
			resolved_clip = "attack1"
		elif clips.has("idle"):
			resolved_clip = "idle"
		elif not clips.is_empty():
			resolved_clip = str(clips.keys()[0])
		else:
			return null

	var clip_var: Variant = clips[resolved_clip]
	if not (clip_var is Dictionary):
		return null
	var clip_d: Dictionary = clip_var as Dictionary
	var frame_count: int = maxi(1, int(clip_d.get("frames", 1)))
	var fps: float = maxf(2.0, float(clip_d.get("fps", 10.0)))
	var phase_off: float = float(posmod(seed_id * 37, 100)) * 0.017
	var f_idx: int = posmod(int(floor((time_s + phase_off) * fps)), frame_count)
	var fkey: String = "%s:%s:%d" % [fighter_id, resolved_clip, f_idx]
	if _arena_frame_cache.has(fkey):
		return _arena_frame_cache[fkey] as Texture2D

	# Slice single frame cleanly from v154/v163 packed sheet or v15_arena horizontal strip
	if bool(entry.get("packed_v154", false)) or bool(entry.get("packed_v163", false)) or bool(entry.get("packed_v164", false)):
		var is_164_f: bool = bool(entry.get("packed_v164", false))
		var is_163_f: bool = bool(entry.get("packed_v163", false))
		var f_pidx: int = int(clip_d.get("page", 0))
		var pg_tex: Texture2D = get_v164_fighter_page_tex(f_pidx) if is_164_f else (get_v163_fighter_page_tex(f_pidx) if is_163_f else get_v154_fighter_page_tex(f_pidx))
		var cw_p: float = float(entry.get("cell_w", 64))
		var ch_p: float = float(entry.get("cell_h", 64))
		var clip_w: float = float(clip_d.get("w", 0.0))
		var clip_h: float = float(clip_d.get("h", ch_p))
		if pg_tex == null or clip_w <= 0.0:
			return null
		var step_w: float = cw_p if cw_p > 0.0 else (clip_w / float(frame_count))
		var fx: float = float(clip_d["x"]) + float(f_idx) * step_w
		var fy: float = float(clip_d["y"])
		var at := AtlasTexture.new()
		at.atlas = pg_tex
		at.region = Rect2(fx, fy, step_w, clip_h)
		at.filter_clip = true
		_arena_frame_cache[fkey] = at
		return at

	var strip_tex: Texture2D = get_arena_clip_tex(fighter_id, resolved_clip)
	if strip_tex == null:
		return null
	var fw: float = float(entry.get("frame_w", 0.0))
	var fh: float = float(entry.get("frame_h", 0.0))
	if fw <= 0.0:
		fw = float(strip_tex.get_width()) / float(frame_count)
	if fh <= 0.0:
		fh = float(strip_tex.get_height())
	var at2 := AtlasTexture.new()
	at2.atlas = strip_tex
	at2.region = Rect2(float(f_idx) * fw, 0.0, fw, fh)
	at2.filter_clip = true
	_arena_frame_cache[fkey] = at2
	return at2


func get_v160_arena_backdrop_tex() -> Texture2D:
	if _v160_arena_backdrop_tex == null:
		_v160_arena_backdrop_tex = _load_tex("arena_kitbash/v160_arena_backdrop.png")
	return _v160_arena_backdrop_tex


func get_v161_arena_bowl_tex() -> Texture2D:
	if _v161_arena_bowl_tex == null:
		_v161_arena_bowl_tex = _load_tex("arena_kitbash/v161_arena_bowl.png")
	return _v161_arena_bowl_tex


func get_v161_arena_parapet_tex() -> Texture2D:
	if _v161_arena_parapet_tex == null:
		_v161_arena_parapet_tex = _load_tex("arena_kitbash/v161_arena_parapet.png")
	return _v161_arena_parapet_tex


func get_v161_arena_floor_tex() -> Texture2D:
	if _v161_arena_floor_tex == null:
		_v161_arena_floor_tex = _load_tex("arena_kitbash/v161_arena_floor.png")
	return _v161_arena_floor_tex


func get_v161_arena_banners_tex() -> Texture2D:
	if _v161_arena_banners_tex == null:
		_v161_arena_banners_tex = _load_tex("arena_kitbash/v161_arena_banners.png")
	return _v161_arena_banners_tex


func _load_v153_atlases() -> void:
	# 1) Packed v15.3.0 village buildings atlas (33 unique buildings, 2px extrusion)
	var v_tex: Texture2D = _load_tex("buildings/v153_village_atlas.png")
	if v_tex != null and FileAccess.file_exists("res://assets/buildings/v153_village_atlas.json"):
		_v153_village_tex = v_tex
		var v_data: Dictionary = _read_json_dict("res://assets/buildings/v153_village_atlas.json")
		var entries: Dictionary = v_data.get("entries", {}) as Dictionary
		for k_var in entries.keys():
			var key: String = str(k_var)
			var ed: Dictionary = entries[k_var] as Dictionary
			var at := AtlasTexture.new()
			at.atlas = v_tex
			at.region = Rect2(float(ed["x"]), float(ed["y"]), float(ed["w"]), float(ed["h"]))
			at.filter_clip = true
			_bld_cache[key + ".png"] = at
			_bld_cache[key] = at
		var pools_var: Variant = v_data.get("pools", null)
		if pools_var is Dictionary:
			var pd: Dictionary = pools_var as Dictionary
			for cat in ["residential", "workshop", "civic", "ruin"]:
				var arr: Array[String] = []
				var raw_a: Variant = pd.get(cat, [])
				if raw_a is Array:
					for item in (raw_a as Array):
						arr.append(str(item) + ".png")
				_v153_village_pools[cat] = arr

	# 2) Packed v15.3.0 wildlife action strips (Idle/Attack/Death/Hurt, 2px extrusion)
	var w_tex: Texture2D = _load_tex("animals/v153_wildlife_actions.png")
	if w_tex != null and FileAccess.file_exists("res://assets/animals/v153_wildlife_actions.json"):
		_v153_wildlife_tex = w_tex
		var w_data: Dictionary = _read_json_dict("res://assets/animals/v153_wildlife_actions.json")
		var w_entries: Dictionary = w_data.get("entries", {}) as Dictionary
		for wk_var in w_entries.keys():
			var wkey: String = str(wk_var)
			var wed: Dictionary = w_entries[wk_var] as Dictionary
			var wx0: float = float(wed["x"])
			var wy0: float = float(wed["y"])
			var w_cols: int = maxi(1, int(wed.get("cols", 4)))
			var w_rows: int = maxi(1, int(wed.get("rows", 4)))
			var cw: float = float(wed.get("cw", 32))
			var ch: float = float(wed.get("ch", 32))
			var rows_arr: Array = []
			for r in range(w_rows):
				var f_arr: Array = []
				for c in range(w_cols):
					var fat := AtlasTexture.new()
					fat.atlas = w_tex
					fat.region = Rect2(wx0 + float(c) * cw, wy0 + float(r) * ch, cw, ch)
					fat.filter_clip = true
					f_arr.append(fat)
				rows_arr.append(f_arr)
			_anims[wkey] = {
				"rows": rows_arr,
				"fps": 6.0 if wkey.ends_with("_idle") else 9.0,
				"size": int(cw),
				"row_count": w_rows,
				"dir_mode": 2,
			}

	# 3) Packed v15.3.0 rock variants strip (22 unique rocks, 2px extrusion)
	var r_tex: Texture2D = _load_tex("rocks/v153_rocks_strip.png")
	if r_tex != null and FileAccess.file_exists("res://assets/rocks/v153_rocks_strip.json"):
		_v153_rocks_tex = r_tex
		var r_data: Dictionary = _read_json_dict("res://assets/rocks/v153_rocks_strip.json")
		var r_entries: Variant = r_data.get("entries", [])
		if r_entries is Array:
			for red_var in (r_entries as Array):
				var red: Dictionary = red_var as Dictionary
				var rat := AtlasTexture.new()
				rat.atlas = r_tex
				rat.region = Rect2(float(red["x"]), float(red["y"]), float(red["w"]), float(red["h"]))
				rat.filter_clip = true
				_rock_cache.append(rat)


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var raw: String = f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(raw) == OK and parser.data is Dictionary:
		return parser.data as Dictionary
	return {}


func get_v153_building_pool(category: String) -> Array[String]:
	var out: Array[String] = []
	if _v153_village_pools.has(category):
		for item in (_v153_village_pools[category] as Array):
			out.append(str(item))
	return out


func _load_v1531_atlases() -> void:
	# 1) Coliseum kitbash stage atlas
	var st_tex: Texture2D = _load_tex("arena_kitbash/v1531_stage_atlas.png")
	if st_tex != null and FileAccess.file_exists("res://assets/arena_kitbash/v1531_stage_atlas.json"):
		_v1531_stage_tex = st_tex
		var sd: Dictionary = _read_json_dict("res://assets/arena_kitbash/v1531_stage_atlas.json")
		_v1531_stage_entries = sd.get("entries", {}) as Dictionary

	# 2) MinifolksVillagers2 crowd atlas (neutralized blue tunics + tint mask)
	var cr_tex: Texture2D = _load_tex("arena_kitbash/v1531_crowd_atlas.png")
	if cr_tex != null and FileAccess.file_exists("res://assets/arena_kitbash/v1531_crowd_atlas.json"):
		_v1531_crowd_tex = cr_tex
		_v1531_crowd_meta = _read_json_dict("res://assets/arena_kitbash/v1531_crowd_atlas.json")

	# 3) Arena VFX atlas (Mini Fires, Pixel VFX Essentials, MagickArrow, subtle blood)
	var vx_tex: Texture2D = _load_tex("arena_kitbash/v1531_arena_vfx.png")
	if vx_tex != null and FileAccess.file_exists("res://assets/arena_kitbash/v1531_arena_vfx.json"):
		_v1531_vfx_tex = vx_tex
		_v1531_vfx_meta = _read_json_dict("res://assets/arena_kitbash/v1531_arena_vfx.json")

	# 4) Packed 16x16 RPG UI icons atlas
	var ic_tex: Texture2D = _load_tex("ui/v1531_rpg_icons.png")
	if ic_tex != null and FileAccess.file_exists("res://assets/ui/v1531_rpg_icons.json"):
		_v1531_icons_tex = ic_tex
		var idata: Dictionary = _read_json_dict("res://assets/ui/v1531_rpg_icons.json")
		var ientries: Dictionary = idata.get("entries", {}) as Dictionary
		for ik_var in ientries.keys():
			var ikey: String = str(ik_var)
			var ied: Dictionary = ientries[ik_var] as Dictionary
			var iat := AtlasTexture.new()
			iat.atlas = ic_tex
			iat.region = Rect2(float(ied["x"]), float(ied["y"]), float(ied["w"]), float(ied["h"]))
			iat.filter_clip = true
			_v1531_icons_cache[ikey] = iat
			if not _ui_icons.has(ikey):
				_ui_icons[ikey] = iat

	_load_v154_atlases()


func _load_v154_atlases() -> void:
	if _v154_fighter_pages.is_empty() and FileAccess.file_exists("res://assets/arena_kitbash/v154_fighters.json"):
		var fd: Dictionary = _read_json_dict("res://assets/arena_kitbash/v154_fighters.json")
		_v154_fighter_meta = fd
		var pages_arr: Array = fd.get("pages", []) as Array
		for pg_v in pages_arr:
			var pg_name: String = str(pg_v)
			var pg_tex: Texture2D = _load_tex("arena_kitbash/" + pg_name)
			_v154_fighter_pages.append(pg_tex)
	if _v154_banners_tex == null and FileAccess.file_exists("res://assets/arena_kitbash/v154_banners_props.json"):
		_v154_banners_tex = _load_tex("arena_kitbash/v154_banners_props.png")
		_v154_banners_meta = _read_json_dict("res://assets/arena_kitbash/v154_banners_props.json")
	if _v157_vfx_tex == null and FileAccess.file_exists("res://assets/arena_kitbash/v157_vfx_atlas.json"):
		_v157_vfx_tex = _load_tex("arena_kitbash/v157_vfx_atlas.png")
		_v157_vfx_meta = _read_json_dict("res://assets/arena_kitbash/v157_vfx_atlas.json")
		_v157_vfx_clips_cache.clear()
		if _v157_vfx_tex != null:
			var vclips: Dictionary = _v157_vfx_meta.get("clips", {}) as Dictionary
			for vk in vclips.keys():
				var cd: Dictionary = vclips[vk] as Dictionary
				var vat := AtlasTexture.new()
				vat.atlas = _v157_vfx_tex
				vat.region = Rect2(float(cd["x"]), float(cd["y"]), float(cd["w"]), float(cd["h"]))
				vat.filter_clip = true
				_v157_vfx_clips_cache[str(vk)] = vat
	_load_v163_atlases()
	_load_v164_atlases()
	_load_v159_effekseer_vfx()


func _load_v163_atlases() -> void:
	if _v163_fighter_pages.is_empty() and FileAccess.file_exists("res://assets/arena_kitbash/v163_fighters.json"):
		var fd: Dictionary = _read_json_dict("res://assets/arena_kitbash/v163_fighters.json")
		_v163_fighter_meta = fd
		var pages_arr: Array = fd.get("pages", []) as Array
		for pg_v in pages_arr:
			var pg_name: String = str(pg_v)
			var pg_tex: Texture2D = _load_tex("arena_kitbash/" + pg_name)
			_v163_fighter_pages.append(pg_tex)


func get_v163_fighter_page_tex(page_idx: int) -> Texture2D:
	if _v163_fighter_pages.is_empty():
		_load_v163_atlases()
	if page_idx >= 0 and page_idx < _v163_fighter_pages.size():
		return _v163_fighter_pages[page_idx]
	return null


func _load_v164_atlases() -> void:
	if _v164_fighter_pages.is_empty() and FileAccess.file_exists("res://assets/arena_kitbash/v164_fighters.json"):
		var fd: Dictionary = _read_json_dict("res://assets/arena_kitbash/v164_fighters.json")
		_v164_fighter_meta = fd
		var pages_arr: Array = fd.get("pages", []) as Array
		for pg_v in pages_arr:
			_v164_fighter_pages.append(_load_tex("arena_kitbash/" + str(pg_v)))
	if _v164_vfx_tex == null and FileAccess.file_exists("res://assets/arena_kitbash/v164_vfx_supp.json"):
		_v164_vfx_tex = _load_tex("arena_kitbash/v164_vfx_supp.png")
		_v164_vfx_meta = _read_json_dict("res://assets/arena_kitbash/v164_vfx_supp.json")
		_v164_vfx_clips_cache.clear()
		if _v164_vfx_tex != null:
			var vclips: Dictionary = _v164_vfx_meta.get("clips", {}) as Dictionary
			for vk in vclips.keys():
				var cd: Dictionary = vclips[vk] as Dictionary
				var vat := AtlasTexture.new()
				vat.atlas = _v164_vfx_tex
				vat.region = Rect2(float(cd["x"]), float(cd["y"]), float(cd["w"]), float(cd["h"]))
				vat.filter_clip = true
				_v164_vfx_clips_cache[str(vk)] = vat
	if _v164_world_npc_tex == null and FileAccess.file_exists("res://assets/world/v164_world_npcs.json"):
		_v164_world_npc_tex = _load_tex("world/v164_world_npcs.png")
		_v164_world_npc_meta = _read_json_dict("res://assets/world/v164_world_npcs.json")
		_v164_world_npc_roles.clear()
		var rlist: Variant = _v164_world_npc_meta.get("roles", [])
		if rlist is Array:
			for rv in (rlist as Array):
				_v164_world_npc_roles.append(str(rv))
		_v164_world_npc_frame_cache.clear()


func get_v164_fighter_page_tex(page_idx: int) -> Texture2D:
	if _v164_fighter_pages.is_empty():
		_load_v164_atlases()
	if page_idx >= 0 and page_idx < _v164_fighter_pages.size():
		return _v164_fighter_pages[page_idx]
	return null


func get_v164_vfx_tex() -> Texture2D:
	if _v164_vfx_tex == null:
		_load_v164_atlases()
	return _v164_vfx_tex


func get_v164_vfx_meta() -> Dictionary:
	if _v164_vfx_meta.is_empty():
		_load_v164_atlases()
	return _v164_vfx_meta


func get_v164_vfx_clip_tex(clip_key: String) -> Texture2D:
	if _v164_vfx_tex == null:
		_load_v164_atlases()
	return _v164_vfx_clips_cache.get(clip_key, null) as Texture2D


func get_v164_vfx_clip_info(clip_key: String) -> Dictionary:
	var clips: Dictionary = get_v164_vfx_meta().get("clips", {}) as Dictionary
	return clips.get(clip_key, {}) as Dictionary


func get_v164_world_npc_roles() -> Array[String]:
	if _v164_world_npc_roles.is_empty():
		_load_v164_atlases()
	return _v164_world_npc_roles


func get_world_npc_frame(role_name: String, is_walking: bool, time_s: float, seed_id: int = 0) -> Texture2D:
	if _v164_world_npc_tex == null:
		_load_v164_atlases()
	if _v164_world_npc_tex == null or _v164_world_npc_meta.is_empty():
		return null
	var skins: Dictionary = _v164_world_npc_meta.get("skins", {}) as Dictionary
	if not skins.has(role_name):
		return null
	var sd: Dictionary = skins[role_name] as Dictionary
	var cw: float = float(sd.get("cw", 32.0))
	var ch: float = float(sd.get("ch", 32.0))
	var fcount: int = maxi(1, int(sd.get("walk_frames", 6) if is_walking else sd.get("idle_frames", 4)))
	var foff: int = int(sd.get("walk_offset", 4)) if is_walking else 0
	var fps: float = 8.5 if is_walking else 4.2
	var phase_off: float = float(posmod(seed_id * 31, 100)) * 0.023
	var f_idx: int = posmod(int(floor((time_s + phase_off) * fps)), fcount)
	var ckey: String = "%s:%d:%d" % [role_name, 1 if is_walking else 0, f_idx]
	if _v164_world_npc_frame_cache.has(ckey):
		return _v164_world_npc_frame_cache[ckey] as Texture2D
	var at := AtlasTexture.new()
	at.atlas = _v164_world_npc_tex
	at.region = Rect2(float(sd.get("x", 0)) + float(foff + f_idx) * cw, float(sd.get("y", 0)), cw, ch)
	at.filter_clip = true
	_v164_world_npc_frame_cache[ckey] = at
	return at


func _load_v159_effekseer_vfx() -> void:
	if _v159_efk_loaded:
		return
	_v159_efk_loaded = true
	_v159_efk_frames_cache.clear()
	if not FileAccess.file_exists("res://assets/fx/v159_effekseer_vfx.json"):
		return
	_v159_efk_tex = _load_tex("fx/v159_effekseer_vfx.png")
	if _v159_efk_tex == null:
		return
	_v159_efk_meta = _read_json_dict("res://assets/fx/v159_effekseer_vfx.json")
	var clips: Dictionary = _v159_efk_meta.get("clips", {}) as Dictionary
	for ck_var in clips.keys():
		var ckey: String = str(ck_var)
		var cd: Dictionary = clips[ck_var] as Dictionary
		var frames_arr: Array = []
		var rects_var: Variant = cd.get("frames_rects", null)
		if rects_var is Array and not (rects_var as Array).is_empty():
			for rv in (rects_var as Array):
				var rd: Dictionary = rv as Dictionary
				var at := AtlasTexture.new()
				at.atlas = _v159_efk_tex
				at.region = Rect2(float(rd["x"]), float(rd["y"]), float(rd["w"]), float(rd["h"]))
				at.filter_clip = true
				frames_arr.append(at)
		else:
			var fcount: int = maxi(0, int(cd.get("frames", 0)))
			var cw: float = float(cd.get("cw", 48))
			var ch: float = float(cd.get("ch", 48))
			var pad: float = float(cd.get("pad", 2))
			var x0: float = float(cd.get("x", 0))
			var y0: float = float(cd.get("y", 0))
			for fi in range(fcount):
				var at := AtlasTexture.new()
				at.atlas = _v159_efk_tex
				at.region = Rect2(x0 + float(fi) * (cw + pad), y0, cw, ch)
				at.filter_clip = true
				frames_arr.append(at)
		if not frames_arr.is_empty():
			_v159_efk_frames_cache[ckey] = frames_arr


func has_effekseer_vfx(clip_name: String) -> bool:
	if not _v159_efk_loaded:
		_load_v159_effekseer_vfx()
	return _v159_efk_frames_cache.has(clip_name)


func get_effekseer_vfx_frames(clip_name: String) -> Array:
	if not _v159_efk_loaded:
		_load_v159_effekseer_vfx()
	if _v159_efk_frames_cache.has(clip_name):
		return _v159_efk_frames_cache[clip_name] as Array
	return _EMPTY_VFX_FRAMES


func get_v154_fighter_page_tex(page_idx: int) -> Texture2D:
	if _v154_fighter_pages.is_empty():
		_load_v154_atlases()
	if page_idx >= 0 and page_idx < _v154_fighter_pages.size():
		return _v154_fighter_pages[page_idx]
	return null


func get_v154_fighter_meta() -> Dictionary:
	if _v154_fighter_meta.is_empty():
		_load_v154_atlases()
	return _v154_fighter_meta


func get_v154_banners_tex() -> Texture2D:
	if _v154_banners_tex == null:
		_load_v154_atlases()
	return _v154_banners_tex


func get_v154_banners_meta() -> Dictionary:
	if _v154_banners_meta.is_empty():
		_load_v154_atlases()
	return _v154_banners_meta


func get_v154_banner_rect(key: String) -> Rect2:
	var rects: Dictionary = get_v154_banners_meta().get("rects", {}) as Dictionary
	if not rects.has(key):
		return Rect2()
	var d: Dictionary = rects[key] as Dictionary
	return Rect2(float(d["x"]), float(d["y"]), float(d["w"]), float(d["h"]))


func get_v154_crest_tex(crest_idx: int) -> Texture2D:
	var tex: Texture2D = get_v154_banners_tex()
	if tex == null:
		return null
	var crests: Array = get_v154_banners_meta().get("crests", []) as Array
	if crests.is_empty():
		return null
	var ci: int = posmod(crest_idx, crests.size())
	if _v154_crest_cache.has(ci):
		return _v154_crest_cache[ci] as Texture2D
	var key: String = str(crests[ci])
	var r: Rect2 = get_v154_banner_rect(key)
	if r.size.x <= 1.0:
		return null
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = r
	at.filter_clip = true
	_v154_crest_cache[ci] = at
	return at


func get_v1531_stage_tex() -> Texture2D:
	return _v1531_stage_tex


func get_v1531_stage_rect(key: String) -> Rect2:
	if not _v1531_stage_entries.has(key):
		return Rect2()
	var d: Dictionary = _v1531_stage_entries[key] as Dictionary
	return Rect2(float(d["x"]), float(d["y"]), float(d["w"]), float(d["h"]))


func get_v1531_crowd_tex() -> Texture2D:
	if _v1531_crowd_tex == null:
		_load_v1531_atlases()
	return _v1531_crowd_tex


func get_v1531_crowd_meta() -> Dictionary:
	if _v1531_crowd_meta.is_empty():
		_load_v1531_atlases()
	return _v1531_crowd_meta


func get_v1531_vfx_tex() -> Texture2D:
	return _v1531_vfx_tex


func get_v1531_vfx_meta() -> Dictionary:
	return _v1531_vfx_meta


func get_v157_vfx_tex() -> Texture2D:
	if _v157_vfx_tex == null:
		_load_v154_atlases()
	return _v157_vfx_tex


func get_v157_vfx_meta() -> Dictionary:
	if _v157_vfx_meta.is_empty():
		_load_v154_atlases()
	return _v157_vfx_meta


func get_v157_vfx_clip_tex(clip_key: String) -> Texture2D:
	if _v157_vfx_tex == null:
		_load_v154_atlases()
	return _v157_vfx_clips_cache.get(clip_key, null) as Texture2D


func get_v157_vfx_clip_info(clip_key: String) -> Dictionary:
	var clips: Dictionary = get_v157_vfx_meta().get("clips", {}) as Dictionary
	return clips.get(clip_key, {}) as Dictionary


func get_rpg_icon(key: String) -> Texture2D:
	if _v1531_icons_cache.has(key):
		return _v1531_icons_cache[key] as Texture2D
	return null


func get_archetype_icon(arch_id: String) -> Texture2D:
	var icon_key: String = "sword"
	match arch_id.to_lower():
		"arcanist":
			icon_key = "staff"
		"marksman":
			icon_key = "bow"
		"berserker":
			icon_key = "axe"
		"cleric_knight", "support_mage":
			icon_key = "large_full_flask"
		"shadow_lurker", "tiny_swarman":
			return PixelTheme.get_hud_icon("dagger")
		"warden":
			icon_key = "wooden_shield"
		"tank_mage":
			icon_key = "iron_armor"
		"melee_mage", "spellblade":
			icon_key = "sword"
		"trap_controller":
			icon_key = "nails"
		"necro_summoner":
			icon_key = "torch"
	return get_rpg_icon(icon_key)


func get_chronicle_rpg_icon(icon_key: String) -> Texture2D:
	match icon_key.to_lower():
		"book", "chronicle", "era", "age":
			return get_rpg_icon("book")
		"relic", "treasure", "loot":
			return get_rpg_icon("key")
		"sword", "war", "battle":
			return get_rpg_icon("sword")
		"bow", "raid":
			return get_rpg_icon("bow")
		"shield", "defense", "alliance", "peace":
			return get_rpg_icon("wooden_shield")
		"armor", "iron", "forge":
			return get_rpg_icon("iron_armor")
		"helm", "king", "leader", "hero":
			return get_rpg_icon("iron_helmet")
		"mine", "ore", "quarry":
			return get_rpg_icon("pickaxe")
		"build", "city", "wonder":
			return get_rpg_icon("hammer")
		"food", "feast", "harvest":
			return get_rpg_icon("raw_steak")
		"wood", "lumber", "forest":
			return get_rpg_icon("log")
		"magic", "spell", "curse":
			return get_rpg_icon("staff")
		"fire", "flame", "eruption", "plague":
			return get_rpg_icon("torch")
		"axe":
			return get_rpg_icon("axe")
		_:
			return get_rpg_icon(icon_key)


func release_arena_cache() -> void:
	_arena_portrait_cache.clear()
	_arena_clip_cache.clear()
	# Intentionally preserve _arena_frame_cache so world heroes/kings/bosses stay rendered after exiting Coliseum.
