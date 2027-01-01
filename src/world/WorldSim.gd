class_name RealmWorldSim
extends RefCounted

const _Doctrine = preload("res://src/world/EmpireDoctrine.gd")

## Living Realms v13.0.0 — Crash-Proof Time-Sliced Simulator & Async Save/Load (768x768 @ 8px)!
## - 12 starting kingdoms, 44 v9_* buildings, 100% animated cit_*/v10_* roster
## - Real bounded 8-way A* road pathfinding (min-heap, 1600-node cap, trunk reuse 0.58,
##   Douglas-Peucker simplification + centripetal Catmull-Rom alpha=0.5, zero loops/ocean stubs)
## - Time-sliced coroutines (new_world_async, load_save_async, release_world_memory) keep
##   every frame under ~12 ms on Android; A* road bursts capped per tick.

signal chronicle_added(entry: Dictionary)
signal world_event_fx(kind: String, pos: Vector2, color: Color)
signal power_fx_triggered(payload: Dictionary)
signal sound_cue(sfx_name: String)
signal visual_fx_cue(kind: String, pos: Vector2, color: Color)
signal auto_save_requested()
signal milestone_unlocked(milestone_id: String, title: String, detail: String)
signal weather_changed(new_state: int, wind: Vector2)
signal creed_changed(kingdom_id: int, creed_id: String)
signal relic_event(kind: String, relic: Dictionary)
signal grasp_changed(active: bool, kind: String, id: int, world_pos: Vector2)
signal coliseum_resolved(result: Dictionary)
signal pre_impact_cue(kind: String, pos: Vector2, radius: float, lead_sec: float)

enum Race { HUMANS, SYLVAN, ASHVEIL, IRONKIN, BLIGHT, ORCS }
enum Relation { WAR, HOSTILE, NEUTRAL, TRUCE, TRADE, ALLIANCE }

const RACE_NAMES := {
	Race.HUMANS: "Humans",
	Race.SYLVAN: "Sylvan",
	Race.ASHVEIL: "Ashveil",
	Race.IRONKIN: "Ironkin",
	Race.BLIGHT: "Sporeborn",
	Race.ORCS: "Orcs",
}

const ARCHETYPES: Array[String] = ["Expansionist", "Mercantile", "Zealous", "Fortress", "Predator"]
const CITY_TIERS: Array[String] = ["Outpost", "Hamlet", "Village", "Town", "Citadel", "Metropolis"]
const TECH_ROMAN: Array[String] = ["I", "II", "III", "IV"]

# 12 starting kingdoms mapped to 12 DISTINCT architectural civilizations (Race enum 0..5 untouched for v7 save compat!)
const KINGDOM_PRESETS: Array[Dictionary] = [
	{"name": "Sunward Crown", "race": Race.HUMANS, "color": Color(0.96, 0.76, 0.22), "arch": "Mercantile", "arch_style": "humans"},
	{"name": "Crimson March", "race": Race.HUMANS, "color": Color(0.92, 0.28, 0.28), "arch": "Expansionist", "arch_style": "solar_valkyrie"},
	{"name": "Verdant Pact", "race": Race.SYLVAN, "color": Color(0.24, 0.86, 0.50), "arch": "Expansionist", "arch_style": "sylvan"},
	{"name": "Mossfang Circle", "race": Race.SYLVAN, "color": Color(0.18, 0.74, 0.72), "arch": "Fortress", "arch_style": "tide_coral"},
	{"name": "Ashveil Coven", "race": Race.ASHVEIL, "color": Color(0.70, 0.36, 0.96), "arch": "Zealous", "arch_style": "ashveil"},
	{"name": "Obsidian Spire", "race": Race.ASHVEIL, "color": Color(0.92, 0.34, 0.78), "arch": "Zealous", "arch_style": "shadow_shogunate"},
	{"name": "Ironclad Guild", "race": Race.IRONKIN, "color": Color(0.36, 0.68, 0.98), "arch": "Fortress", "arch_style": "ironkin"},
	{"name": "Deepforge Clan", "race": Race.IRONKIN, "color": Color(0.24, 0.50, 0.88), "arch": "Mercantile", "arch_style": "runetech"},
	{"name": "Sporeborn Hive", "race": Race.BLIGHT, "color": Color(0.50, 0.98, 0.20), "arch": "Predator", "arch_style": "sporeborn"},
	{"name": "Mycelial Maw", "race": Race.BLIGHT, "color": Color(0.36, 0.84, 0.14), "arch": "Predator", "arch_style": "necropolis"},
	{"name": "Ironjaw Horde", "race": Race.ORCS, "color": Color(0.78, 0.38, 0.16), "arch": "Expansionist", "arch_style": "orcs"},
	{"name": "Redfang Clan", "race": Race.ORCS, "color": Color(0.86, 0.22, 0.18), "arch": "Predator", "arch_style": "abyssal_demon"},
]

const ARCH_STYLES: Array[String] = [
	"humans", "solar_valkyrie", "sylvan", "tide_coral",
	"ashveil", "shadow_shogunate", "ironkin", "runetech",
	"sporeborn", "necropolis", "orcs", "abyssal_demon",
]

const BUILDING_POOL_BY_ARCH := {
	"humans": ["v170_hum_keep.png", "v170_hum_cathedral.png", "v170_hum_manor.png", "v170_hum_windmill.png", "v170_hum_watchtower.png", "v170_hum_market.png"],
	"solar_valkyrie": ["v170_valk_citadel.png", "v170_valk_sanctuary.png", "v170_valk_spire.png", "v170_valk_cloister.png", "v170_valk_belltower.png", "v170_valk_fountain.png"],
	"sylvan": ["v170_syl_great_tree.png", "v170_syl_leaf_hut.png", "v170_syl_canopy_tower.png", "v170_syl_conservatory.png", "v170_syl_root_shrine.png", "v170_syl_grove_hall.png"],
	"tide_coral": ["v170_tide_palace.png", "v170_tide_pavilion.png", "v170_tide_lighthouse.png", "v170_tide_hall.png", "v170_tide_watchtower.png", "v170_tide_gate.png"],
	"ashveil": ["v170_ash_blood_spire.png", "v170_ash_mausoleum.png", "v170_ash_belfry.png", "v170_ash_observatory.png", "v170_ash_velvet_manor.png", "v170_ash_lantern_gate.png"],
	"shadow_shogunate": ["v170_sho_tenshu.png", "v170_sho_shrine.png", "v170_sho_fortress.png", "v170_sho_dojo.png", "v170_sho_pagoda.png", "v170_sho_teahouse.png"],
	"ironkin": ["v170_irn_citadel.png", "v170_irn_foundry.png", "v170_irn_stone_hall.png", "v170_irn_clocktower.png", "v170_irn_bastion.png", "v170_irn_smelter.png"],
	"runetech": ["v170_rune_reactor.png", "v170_rune_tesla.png", "v170_rune_hangar.png", "v170_rune_dome.png", "v170_rune_steamworks.png", "v170_rune_beacon.png"],
	"sporeborn": ["v170_blt_spore_hive.png", "v170_blt_bulb_dome.png", "v170_blt_chitin_spire.png", "v170_blt_pustule_nest.png", "v170_blt_acid_pit.png", "v170_blt_mycel_gate.png"],
	"necropolis": ["v170_nec_ziggurat.png", "v170_nec_ossuary.png", "v170_nec_apothecary.png", "v170_nec_chapel.png", "v170_nec_spire.png", "v170_nec_altar.png"],
	"orcs": ["v170_orc_warhall.png", "v170_orc_skull_tent.png", "v170_orc_longhouse.png", "v170_orc_bone_forge.png", "v170_orc_palisade_tower.png", "v170_orc_war_pit.png"],
	"abyssal_demon": ["v170_dem_citadel.png", "v170_dem_hellforge.png", "v170_dem_magma_spire.png", "v170_dem_barracks.png", "v170_dem_altar.png", "v170_dem_watchtower.png"],
}

const CENTER_BUILDING_BY_ARCH := {
	"humans": "v170_hum_keep.png",
	"solar_valkyrie": "v170_valk_citadel.png",
	"sylvan": "v170_syl_great_tree.png",
	"tide_coral": "v170_tide_palace.png",
	"ashveil": "v170_ash_blood_spire.png",
	"shadow_shogunate": "v170_sho_tenshu.png",
	"ironkin": "v170_irn_citadel.png",
	"runetech": "v170_rune_reactor.png",
	"sporeborn": "v170_blt_spore_hive.png",
	"necropolis": "v170_nec_ziggurat.png",
	"orcs": "v170_orc_warhall.png",
	"abyssal_demon": "v170_dem_citadel.png",
}

const BUILDING_POOL_BY_RACE := {
	Race.HUMANS: [
		"v170_hum_cathedral.png", "v170_hum_windmill.png", "v170_hum_manor.png",
		"v170_hum_watchtower.png", "v170_hum_market.png", "v170_hum_keep.png",
	],
	Race.SYLVAN: [
		"v170_syl_leaf_hut.png", "v170_syl_canopy_tower.png", "v170_syl_conservatory.png",
		"v170_syl_root_shrine.png", "v170_syl_grove_hall.png", "v170_syl_great_tree.png",
	],
	Race.ASHVEIL: [
		"v170_ash_mausoleum.png", "v170_ash_belfry.png", "v170_ash_observatory.png",
		"v170_ash_velvet_manor.png", "v170_ash_lantern_gate.png", "v170_ash_blood_spire.png",
	],
	Race.IRONKIN: [
		"v170_irn_foundry.png", "v170_irn_stone_hall.png", "v170_irn_clocktower.png",
		"v170_irn_bastion.png", "v170_irn_smelter.png", "v170_irn_citadel.png",
	],
	Race.BLIGHT: [
		"v170_blt_bulb_dome.png", "v170_blt_chitin_spire.png", "v170_blt_pustule_nest.png",
		"v170_blt_acid_pit.png", "v170_blt_mycel_gate.png", "v170_blt_spore_hive.png",
	],
	Race.ORCS: [
		"v170_orc_skull_tent.png", "v170_orc_longhouse.png", "v170_orc_bone_forge.png",
		"v170_orc_palisade_tower.png", "v170_orc_war_pit.png", "v170_orc_warhall.png",
	],
}

const CENTER_BUILDING_BY_RACE := {
	Race.HUMANS: "v170_hum_keep.png",
	Race.SYLVAN: "v170_syl_great_tree.png",
	Race.ASHVEIL: "v170_ash_blood_spire.png",
	Race.IRONKIN: "v170_irn_citadel.png",
	Race.BLIGHT: "v170_blt_spore_hive.png",
	Race.ORCS: "v170_orc_warhall.png",
}

const BIOME_BUILDING_OVERRIDES := {
	RealmWorldGen.Biome.TUNDRA: ["v170_bio_tundra_lodge.png", "v170_bio_tundra_hall.png", "v170_bio_tundra_tower.png"],
	RealmWorldGen.Biome.SNOW_PEAK: ["v170_bio_tundra_lodge.png", "v170_bio_tundra_hall.png", "v170_bio_tundra_tower.png"],
	RealmWorldGen.Biome.DESERT: ["v170_bio_desert_adobe.png", "v170_bio_desert_bazaar.png", "v170_bio_desert_minaret.png"],
	RealmWorldGen.Biome.OASIS: ["v170_bio_desert_adobe.png", "v170_bio_desert_bazaar.png", "v170_bio_desert_minaret.png"],
	RealmWorldGen.Biome.BADLANDS: ["v170_bio_desert_adobe.png", "v170_bio_desert_bazaar.png", "v170_bio_desert_minaret.png"],
	RealmWorldGen.Biome.VOLCANIC_ASH: ["v170_bio_volc_shrine.png", "v170_bio_volc_forge.png"],
	RealmWorldGen.Biome.BLOSSOM_GROVE: ["v170_bio_sakura_pagoda.png", "v170_sho_teahouse.png"],
}

const CITY_SYLLABLES_A: Array[String] = ["Sol", "Val", "Kor", "Ash", "Syl", "Iron", "Moss", "Dawn", "Vex", "Red", "Briar", "Oakh", "Frost", "Dread", "Fern", "Gold", "Raven", "Star", "Dun", "Crest", "Grom", "Skar"]
const CITY_SYLLABLES_B: Array[String] = ["haven", "hold", "spire", "wood", "keep", "fall", "ford", "mere", "crest", "wick", "vale", "rot", "gate", "moor", "port", "reach", "watch", "holm", "bay", "peak", "maw", "crag"]
const LEADER_TITLES: Array[String] = ["Aldric", "Mireya", "Thorne", "Vael", "Orin", "Seris", "Krag", "Nyxa", "Bram", "Lyra", "Darius", "Zora", "Fen", "Morv", "Sable", "Rowan", "Grok", "Drav"]
const WAR_NOUNS: Array[String] = ["Crown", "Ford", "Spore", "Iron", "Crimson", "Ashen", "Shattered Veil", "Thorn", "Obsidian", "Dawn", "Shoal", "Tusk"]
const FARM_SPECIES: Array[String] = ["farm_sheep", "farm_lamb", "farm_bull", "farm_calf", "farm_piglet", "farm_rooster", "farm_turkey", "farm_chick"]
const WILD_SPECIES: Array[String] = ["boar", "deer", "fox", "hare", "grouse"]
const CITIZEN_KEYS_BY_RACE := {
	Race.HUMANS: ["cit_hum_0", "cit_hum_1", "cit_hum_2", "cit_hum_3", "cit_hum_4", "cit_hum_5"],
	Race.SYLVAN: ["cit_syl_0", "cit_syl_1", "cit_syl_2", "cit_syl_3", "cit_syl_4", "cit_syl_5"],
	Race.IRONKIN: ["cit_irn_0", "cit_irn_1", "cit_irn_2", "cit_irn_3", "cit_irn_4", "cit_irn_5"],
}

const RACE_FIRST_NAMES := {
	Race.HUMANS: ["Aldric", "Mireya", "Rowan", "Cedric", "Elara", "Garrick", "Tessa", "Bram", "Isolde", "Darius", "Wren", "Harlan", "Clara", "Oswin", "Sera", "Julian"],
	Race.SYLVAN: ["Elowen", "Sylva", "Faelan", "Lyra", "Thorn", "Aelindra", "Briar", "Caelum", "Fern", "Lirael", "Oaken", "Sylvi", "Vaelen", "Yarrow", "Moss", "Aerin"],
	Race.ASHVEIL: ["Vael", "Nyxa", "Morv", "Sable", "Seris", "Corvus", "Lilith", "Dorian", "Vesper", "Kaelen", "Nyx", "Carmilla", "Malakor", "Ravyn", "Orpheus", "Selene"],
	Race.IRONKIN: ["Thrain", "Hakon", "Torin", "Astrid", "Brog", "Runa", "Dvalin", "Sigrid", "Borin", "Freya", "Keld", "Gimli", "Eitri", "Hilda", "Orik", "Yrsa"],
	Race.BLIGHT: ["Mycel", "Sporek", "Rotmaw", "Gloom", "Pustul", "Vexen", "Mire", "Thallus", "Blightor", "Bolete", "Dampfang", "Chitin", "Sporesk", "Lichen", "Fungal", "Maw"],
	Race.ORCS: ["Grok", "Krag", "Urzog", "Skar", "Drav", "Morg", "Gorak", "Thok", "Vrag", "Zora", "Ruk", "Grim", "Brug", "Shag", "Korg", "Tusk"],
}

const RACE_EPITHETS := {
	Race.HUMANS: ["Dawnwatch", "Ironfoot", "Fairfield", "Oakhart", "Goldhand", "Redcloak", "Brightspear", "Millwright"],
	Race.SYLVAN: ["Mossveil", "Leafstep", "Barkskin", "Fernbrow", "Wildsong", "Rootwarden", "Dewfall", "Thornbow"],
	Race.ASHVEIL: ["Nightblood", "Duskweaver", "Paleveil", "Gravetongue", "Ashborn", "Moonshard", "Cinder", "Hexeye"],
	Race.IRONKIN: ["Deepanvil", "Stonehelm", "Frostbeard", "Runeforge", "Ironbrow", "Embervein", "Steelgrip", "Cragborn"],
	Race.BLIGHT: ["of the Rot", "Spore-Bearer", "Cap-Crowned", "Mire-Bound", "Hypha-Veined", "Blight-Touched"],
	Race.ORCS: ["Bonecrusher", "Ironjaw", "Redfang", "Skullsplitter", "Ashhide", "Warhorn", "Bloodtusk", "Grimaxe"],
}

const ANIMAL_NAMES: Array[String] = ["Bramble", "Clover", "Pip", "Barnaby", "Daisy", "Russet", "Pebble", "Willow", "Hazel", "Acorn", "Mossback", "Greyfang", "Dusk", "Thistle", "Cinder", "Midge"]
const VOCATIONS: Array[String] = ["Farmer", "Blacksmith", "Baker", "Herbalist", "Ranger", "Scribe", "Alchemist", "Scout", "Watchman", "Mystic", "Fisher", "Artisan", "Miller", "Shepherd"]
const TRAIT_POOL: Array[String] = ["GIANT", "TINY", "SWIFT", "BERSERKER", "STALWART", "BLESSED", "CURSED", "GREEDY", "WISE", "PACIFIST", "HEALER", "VETERAN"]
const TRAIT_LABELS := {
	"GIANT": "Giant",
	"TINY": "Tiny",
	"SWIFT": "Swift",
	"BERSERKER": "Berserker",
	"STALWART": "Stalwart",
	"BLESSED": "Blessed",
	"CURSED": "Cursed",
	"GREEDY": "Greedy",
	"WISE": "Wise",
	"PACIFIST": "Pacifist",
	"HEALER": "Healer",
	"VETERAN": "Veteran",
}

const MAX_KINGDOMS: int = 20
const MAX_CITIES: int = 60
const MAX_BUILDINGS: int = 440
const MAX_AGENTS: int = 520 # Hard ceiling including reserved priority hero/legend/king slots
const AGENT_CAP_COMPACT: int = 220
const AGENT_CAP_STANDARD: int = 320
const AGENT_CAP_GRAND: int = 420
const MAX_CARAVANS: int = 24
# v15.5.0 Naval Fleet caps (Android FPS-safe)
const MAX_SHIPS_PER_EMPIRE: int = 4
const MAX_SHIPS_TOTAL: int = 24
const MAX_PIRATES: int = 4
const MIN_OCEAN_REGION_SIZE: int = 36
const PIRATE_MIN_YEAR: int = 8
const MAX_BIRDS: int = 16
const MAX_GHOSTS: int = 16
const MAX_CATS: int = 18
const MAX_DOGS: int = 24
const DOG_BREEDS: Array[String] = [
	"dog_golden",
	"dog_akita",
	"dog_dane",
	"dog_schnauzer",
	"dog_bernard",
	"dog_husky",
]
const V15_MACRO_AUTUMN_TREE_KEY: String = "tree_autumn_strip"
const V15_MACRO_TREE_KEYS: Array[String] = [
	"tree_sep_0",
	"tree_sep_1",
	"tree_sep_2",
	"tree_sep_3",
	"tree_sep_4",
	"tree_sep_5",
	"tree_sep_6",
	"tree_sep_7",
	"tree_sep_8",
	"tree_sep_9",
]
const ELEV_Q_MIN: float = -0.2
const ELEV_Q_STEP: float = 0.002
const ELEV_Q_MAX_U16: int = 800

const MAX_PROJECTILES: int = 90
const MAX_TORNADOES: int = 3
const MAX_ROAD_PATHS: int = 480
const MAX_CHRONICLE: int = 60
const MAX_ROAD_ASTAR_PER_TICK: int = 1
const MAX_LOAD_ROAD_REBUILD: int = 64

const AGGRO_RANGE: float = 140.0
const AGGRO_RANGE_SQ: float = AGGRO_RANGE * AGGRO_RANGE
const HASH_CELL_PX: float = 96.0
const HASH_W: int = 64
const HASH_TOTAL: int = 4096

const ATTACK_COOLDOWN: float = 1.25
const ATTACK_LUNGE_TIME: float = 0.20
const WORLD_CENTER := Vector2(3072.0, 3072.0)

var atlas: AssetAtlas = AssetAtlas.new()
var world: RealmWorldGen = RealmWorldGen.new()
var gen: RealmWorldGen:
	get: return world
	set(v): world = v
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var weather_creed: WeatherCreedHelper = WeatherCreedHelper.new()

var year: int = 1
var month: int = 1
var season_time: float = 0.0
var weather: int = 0 # 0 clear, 1 rain, 2 snow/storm
var total_sim_time: float = 0.0
var total_wars: int = 0
var total_deaths: int = 0
var era_name: String = "Age of Dawn"

var kingdoms: Array[Dictionary] = []
var cities: Array[Dictionary] = []
var buildings: Array[Dictionary] = []
var chunk_buildings: Array = [] # size 144 (each holds Array[Dictionary] inside that chunk!)
var road_paths: Array[Dictionary] = [] # {"points": PackedVector2Array, "race_kind": int}
var road_version: int = 0
var milestones_unlocked: Dictionary = {} # mid -> {"title", "year", "detail"}
var fertility_years: Dictionary = {} # "x_y" -> int years remaining (+35% food yield!)
var farm_meta: Dictionary = {} # city_id -> {"center": Vector2i, "tiles": int, "crop_kind": int}
var agents: Array[Dictionary] = []
var caravans: Array[Dictionary] = []
var ships: Array[Dictionary] = []
var _next_ship_id: int = 0
var _next_caravan_id: int = 1
var _ship_spawn_timer: float = 5.0
var _ship_name_used: Dictionary = {}
var _naval_fx_cooldown: float = 0.0
var ghosts: Array[Dictionary] = []
var birds: Array[Dictionary] = []
var cats: Array[Dictionary] = []
var dogs: Array[Dictionary] = [] # {id, breed, pos, target, facing, city_id, state, anim_t}
var tree_accents: Array[Dictionary] = [] # {pos, key, is_autumn, biome}
var _next_dog_id: int = 0
var projectiles: Array[Dictionary] = []
var tornadoes: Array[Dictionary] = [] # {"pos", "vel", "age", "ttl", "radius", "phase"}
var relations: Dictionary = {}
var active_wars: Dictionary = {} # "min_max" -> {name, start_year, casualties, a, b}
var chronicle: Array[Dictionary] = []

# O(1) caches shared with WorldObserverRenderer
const GEAR_NAMES: Array[String] = ["Crude", "Iron", "Steel", "Runed", "Mythic"]
const CITY_SPECS: Array[String] = ["Settlement", "Port", "Foundry", "Sanctuary", "Fortress", "Market"]
const RULER_TEMPERAMENTS: Array[String] = ["Warmonger", "Builder", "Scholar", "Pious", "Merchant"]

# Living Realms v14.0.0 — 10 Distinct Weapon Archetypes & Combat Mechanics
const WEAPONS := {
	"sword": {"name": "Longsword", "range": 28.0, "cd": 1.10, "dmg_mult": 1.00, "crit": 0.14, "parry": 0.18, "cleave": 0, "kb": 6.0, "pierce": 0.0, "proj": "", "fx": "slash", "desc": "Balanced · Parry"},
	"spear": {"name": "War Spear", "range": 38.0, "cd": 1.18, "dmg_mult": 1.05, "crit": 0.16, "parry": 0.10, "cleave": 0, "kb": 12.0, "pierce": 0.18, "proj": "", "fx": "thrust", "desc": "Reach · Pierce"},
	"axe": {"name": "Battleaxe", "range": 29.0, "cd": 1.32, "dmg_mult": 1.24, "crit": 0.15, "parry": 0.06, "cleave": 2, "kb": 10.0, "pierce": 0.10, "proj": "", "fx": "cleave", "desc": "Heavy · Cleave"},
	"hammer": {"name": "Warhammer", "range": 28.0, "cd": 1.48, "dmg_mult": 1.30, "crit": 0.12, "parry": 0.05, "cleave": 1, "kb": 24.0, "pierce": 0.30, "proj": "", "fx": "crush", "desc": "Stun · Knockback"},
	"bow": {"name": "Longbow", "range": 112.0, "cd": 1.35, "dmg_mult": 0.90, "crit": 0.20, "parry": 0.02, "cleave": 0, "kb": 4.0, "pierce": 0.10, "proj": "arrow", "fx": "arrow", "desc": "Ranged · Volley"},
	"crossbow": {"name": "Arbalest", "range": 102.0, "cd": 1.55, "dmg_mult": 1.18, "crit": 0.32, "parry": 0.02, "cleave": 0, "kb": 9.0, "pierce": 0.35, "proj": "bolt", "fx": "bolt", "desc": "Ranged · Armor-Pierce"},
	"dagger": {"name": "Twin Daggers", "range": 24.0, "cd": 0.68, "dmg_mult": 0.72, "crit": 0.35, "parry": 0.12, "cleave": 0, "kb": 2.0, "pierce": 0.12, "proj": "", "fx": "flurry", "desc": "Fast · Ambush Crit"},
	"staff": {"name": "Firebrand Staff", "range": 96.0, "cd": 1.42, "dmg_mult": 1.06, "crit": 0.18, "parry": 0.04, "cleave": 2, "kb": 8.0, "pierce": 0.20, "proj": "fireball", "fx": "burn", "desc": "Ranged · Burn AoE"},
	"halberd": {"name": "Frost Halberd", "range": 42.0, "cd": 1.28, "dmg_mult": 1.15, "crit": 0.16, "parry": 0.14, "cleave": 2, "kb": 14.0, "pierce": 0.22, "proj": "", "fx": "frost", "desc": "Sweep · Slow"},
	"claws": {"name": "Blight Claws", "range": 26.0, "cd": 0.88, "dmg_mult": 0.94, "crit": 0.22, "parry": 0.08, "cleave": 1, "kb": 5.0, "pierce": 0.14, "proj": "", "fx": "poison", "desc": "Venom · Lifesteal"},
}

const WEAPON_POOL_BY_RACE := {
	Race.HUMANS: ["sword", "spear", "bow", "crossbow", "halberd", "hammer"],
	Race.SYLVAN: ["bow", "spear", "dagger", "staff", "sword"],
	Race.ASHVEIL: ["dagger", "staff", "crossbow", "halberd", "sword"],
	Race.IRONKIN: ["hammer", "axe", "halberd", "crossbow", "spear", "sword"],
	Race.BLIGHT: ["claws", "claws", "staff", "spear"],
	Race.ORCS: ["axe", "hammer", "spear", "dagger", "sword", "bow"],
}

const AMBITIONS: Array[String] = [
	"Become a Captain",
	"Slay the Apex Alpha",
	"Guard the Homeland",
	"Reach Mythic Mastery",
	"Visit a World Wonder",
	"Claim Blood Vengeance",
	"Forge an Empire",
	"Hunt Rare Beasts",
	"Lead a Siege",
	"Survive the Cataclysm",
]

const GOAL_LABELS := {
	"IDLE": "Idle",
	"PATROL": "Patrol",
	"DEFEND_CITY": "Defend",
	"MARCH_WAR": "March",
	"RAID": "Raid",
	"HUNT": "Hunt",
	"FORAGE": "Forage",
	"BUILD": "Build",
	"REST": "Rest",
	"FLEE": "Retreat",
	"ESCORT": "Escort",
	"PILGRIMAGE": "Pilgrimage",
	"VENGEANCE": "Vengeance",
	"TRADE": "Trade",
	"DUEL": "Duel",
	"FIGHT": "Fight",
	"RALLY": "Rally",
}

var kingdom_map: Dictionary = {}
var kingdom_color_map: Dictionary = {}
var kingdom_race_map: Dictionary = {}
var city_map: Dictionary = {}
var capital_pos_map: Dictionary = {}
var truce_years: Dictionary = {} # "min_max" -> years remaining

var border_image: Image = null
var border_frontier_image: Image = null
var border_dirty: bool = true
var border_version: int = 0
var diplomacy_version: int = 0

# Living Realms v15.2.0 — Granular dirty flags & hard simulation CPU budget
var hud_dirty: bool = true
var minimap_dirty: bool = true
var borders_dirty: bool:
	get: return border_dirty
	set(v): border_dirty = v
var atlas_dirty: bool = true
var diplo_dirty: bool = true

var max_sim_ms_per_frame: float = 6.5
var max_substeps_per_frame: int = 4
var last_sim_ms: float = 0.0
var last_substeps: int = 0

const _SLIDE_ANGLES_POS: Array[float] = [0.785, -0.785, 1.57, -1.57]
const _SLIDE_ANGLES_NEG: Array[float] = [-0.785, 0.785, -1.57, 1.57]

var _next_kingdom_id: int = 0
var _next_city_id: int = 0
var _next_agent_id: int = 0
var _next_bld_id: int = 0
var _diplomacy_timer: float = 0.0
var _economy_timer: float = 0.0
var _caravan_timer: float = 0.0
var _event_timer: float = 0.0
var _wildlife_timer: float = 0.0
var _siege_fx_cooldown: float = 0.0
var _road_prune_pending: bool = false
var _road_prune_cooldown: float = 0.0
var _sim_frame_accum: float = 0.0
var _rr_parity: int = 0
var _tick_parity: int = 0
var _sim_tick_counter: int = 0
var _dead_indices: Array[int] = []
var _agent_tick_cursor: int = 0
var _agent_slice_deadline_usec: int = 0
var _agent_slice_in_progress: bool = false
var _border_starve_frames: int = 0
var _last_hash_agent_count: int = -1
var _hash_dirty: bool = true
var _agent_idx_by_id: Dictionary = {}
var _hash_buckets: Array = []
var _dirty_buckets: Array[int] = []
var _border_buf: PackedByteArray = PackedByteArray()
var _border_frontier_buf: PackedByteArray = PackedByteArray()
var _border_slice_active: bool = false
var _border_slice_y: int = 0
var _border_slice_r: PackedByteArray = PackedByteArray()
var _border_slice_g: PackedByteArray = PackedByteArray()
var _border_slice_b: PackedByteArray = PackedByteArray()
var _astar_hf: PackedFloat32Array = PackedFloat32Array()
var _astar_hn: PackedInt32Array = PackedInt32Array()
var _road_keys: Dictionary = {}
var is_generating: bool = false
var _slice_t0: int = 0
var _road_astar_budget_tick: int = MAX_ROAD_ASTAR_PER_TICK


func _init() -> void:
	_hash_buckets.resize(HASH_TOTAL)
	for i in range(HASH_TOTAL):
		_hash_buckets[i] = []
	_border_slice_r.resize(256)
	_border_slice_g.resize(256)
	_border_slice_b.resize(256)
	_ensure_world_sized_buffers()


func set_world_size(preset: String) -> void:
	world.set_world_size(preset)
	_ensure_world_sized_buffers()


func get_world_size() -> String:
	return world.get_world_size()


func _ensure_world_sized_buffers() -> void:
	var tc: int = maxi(1, world.total_chunks)
	if chunk_buildings.size() != tc:
		chunk_buildings.resize(tc)
		for ci in range(tc):
			if not (chunk_buildings[ci] is Array):
				chunk_buildings[ci] = []
	var b_len: int = world.map_w * world.map_h * 4
	if _border_buf.size() != b_len:
		_border_buf.resize(b_len)
	var f_len: int = world.map_w * world.map_h
	if _border_frontier_buf.size() != f_len:
		_border_frontier_buf.resize(f_len)
	_border_slice_active = false
	_border_slice_y = 0


func _world_center() -> Vector2:
	return Vector2(float(world.world_w_px) * 0.5, float(world.world_h_px) * 0.5)


func _size_scale() -> float:
	return float(world.map_w) / 768.0


func _max_cities_for_size() -> int:
	if world.map_w <= 400:
		return 14
	if world.map_w <= 544:
		return 22
	return 36


func _max_agents_for_size() -> int:
	if world.map_w <= 400:
		return AGENT_CAP_COMPACT
	if world.map_w <= 544:
		return AGENT_CAP_STANDARD
	return AGENT_CAP_GRAND


func _is_priority_agent_spec(role: String, is_hero: bool, is_captain: bool) -> bool:
	return is_hero or is_captain or role == "king" or role == "leader" or role == "hero" or role == "captain"


func _reset_agent_cursor() -> void:
	_agent_tick_cursor = 0
	_agent_slice_in_progress = false
	_agent_slice_deadline_usec = 0
	_last_hash_agent_count = -1
	_hash_dirty = true


func _max_buildings_for_size() -> int:
	if world.map_w <= 400:
		return 180
	if world.map_w <= 544:
		return 260
	return MAX_BUILDINGS


func _max_kingdoms_for_size() -> int:
	if world.map_w <= 400:
		return 6
	if world.map_w <= 544:
		return 8
	return 10


func _starting_kingdom_presets() -> Array[Dictionary]:
	# Always represent distinct races first; compact=5, standard=6, grand=8!
	var want: int = 5 if world.map_w <= 400 else (6 if world.map_w <= 544 else 8)
	var out: Array[Dictionary] = []
	if want >= KINGDOM_PRESETS.size():
		for p: Dictionary in KINGDOM_PRESETS:
			out.append(p)
		return out
	var order: Array[int] = [0, 2, 4, 6, 8, 10, 1, 3, 5, 7, 9, 11]
	for k in range(mini(want, order.size())):
		out.append(KINGDOM_PRESETS[order[k]])
	return out


func _mark_all_dirty() -> void:
	hud_dirty = true
	minimap_dirty = true
	border_dirty = true
	atlas_dirty = true
	diplo_dirty = true


func _resolve_load_world_size(d: Dictionary, src_w: int, src_h: int = -1) -> void:
	var eff_h: int = src_h if src_h > 0 else src_w
	if src_w == 384 and eff_h == 192:
		set_world_size("compact")
	elif src_w == 512 and eff_h == 256:
		set_world_size("standard")
	elif src_w == 768 and eff_h == 384:
		set_world_size("grand")
	elif src_w >= 64 and eff_h >= 64 and src_w == eff_h:
		world.set_custom_dimensions(src_w, eff_h)
		_ensure_world_sized_buffers()
	elif d.has("world_size") and RealmWorldGen.WORLD_SIZE_PRESETS.has(str(d["world_size"]).strip_edges().to_lower()):
		set_world_size(str(d["world_size"]))
	else:
		set_world_size("standard")


func _slice_begin() -> void:
	_slice_t0 = Time.get_ticks_usec()


func _slice_yield() -> void:
	if Time.get_ticks_usec() - _slice_t0 > 9000:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		if tree != null:
			await tree.process_frame
		_slice_t0 = Time.get_ticks_usec()


func _report_progress(progress: Callable, frac: float, label: String) -> void:
	if progress.is_valid():
		progress.call(clampf(frac, 0.0, 1.0), label)


func is_ready_to_save() -> bool:
	return not is_generating and not kingdoms.is_empty() and world.owner_grid.size() == world.map_w * world.map_h


func release_world_memory() -> void:
	if world.has_method("release_memory"):
		world.release_memory()
	kingdoms.clear()
	cities.clear()
	buildings.clear()
	for ci in range(chunk_buildings.size()):
		(chunk_buildings[ci] as Array).clear()
	road_paths.clear()
	_road_keys.clear()
	milestones_unlocked.clear()
	fertility_years.clear()
	farm_meta.clear()
	agents.clear()
	caravans.clear()
	ships.clear()
	_ship_name_used.clear()
	_next_ship_id = 0
	_ship_spawn_timer = 5.0
	_naval_fx_cooldown = 0.0
	ghosts.clear()
	birds.clear()
	cats.clear()
	dogs.clear()
	tree_accents.clear()
	_next_dog_id = 0
	_next_caravan_id = 1
	projectiles.clear()
	tornadoes.clear()
	relations.clear()
	active_wars.clear()
	chronicle.clear()
	kingdom_map.clear()
	kingdom_color_map.clear()
	kingdom_race_map.clear()
	city_map.clear()
	capital_pos_map.clear()
	truce_years.clear()
	_agent_idx_by_id.clear()
	_dead_indices.clear()
	_reset_agent_cursor()
	for bi in range(_hash_buckets.size()):
		(_hash_buckets[bi] as Array).clear()
	_dirty_buckets.clear()
	_astar_hf.clear()
	_astar_hn.clear()
	weather_creed.reset()
	_sim_tick_counter = 0
	_reset_agent_cursor()
	_road_prune_pending = false
	_road_prune_cooldown = 0.0
	_sim_frame_accum = 0.0
	border_image = null
	border_frontier_image = null
	_border_frontier_buf.clear()
	_mark_all_dirty()


func new_world(seed_val: int = -1, size_preset: String = "") -> void:
	if not size_preset.is_empty():
		set_world_size(size_preset)
	prepare_world_boot()
	generate_terrain_step(seed_val)
	spawn_empires_step()
	finalize_world_step()


func new_world_async(seed_val: int = -1, progress: Callable = Callable(), size_preset: String = "") -> void:
	is_generating = true
	if not size_preset.is_empty():
		set_world_size(size_preset)
	_slice_begin()
	prepare_world_boot()
	_report_progress(progress, 0.02, "Shaping continents...")
	await _slice_yield()
	var gen_cb: Callable = func(f: float, lbl: String) -> void:
		_report_progress(progress, lerpf(0.02, 0.55, clampf(f, 0.0, 1.0)), lbl)
	if world.has_method("generate_async"):
		await world.generate_async(seed_val, gen_cb)
	else:
		world.generate(seed_val)
	_reset_sim_state()
	await _slice_yield()
	await spawn_empires_async(progress, 0.55, 0.85)
	await finalize_world_async(progress, 0.85, 1.0)
	_report_progress(progress, 1.0, "Realm ready")
	is_generating = false


func prepare_world_boot() -> void:
	atlas.bake_all()
	world.set_atlas(atlas)
	weather_creed.reset()
	_sim_tick_counter = 0
	_reset_agent_cursor()


func generate_terrain_step(seed_val: int = -1) -> void:
	world.generate(seed_val)
	_reset_sim_state()


func generate_terrain_no_bake(seed_val: int = -1) -> void:
	world.generate_no_bake(seed_val)
	_reset_sim_state()


func _reset_sim_state() -> void:
	rng.seed = world.world_seed + 42

	year = 1
	month = 1
	season_time = 0.0
	weather = 0
	total_sim_time = 0.0
	total_wars = 0
	total_deaths = 0
	era_name = "Age of Dawn"
	_next_kingdom_id = 0
	_next_city_id = 0
	_next_agent_id = 0
	_next_bld_id = 0
	_diplomacy_timer = 0.0
	_economy_timer = 0.0
	_caravan_timer = 3.0
	_event_timer = 13.0
	_wildlife_timer = 0.0
	_siege_fx_cooldown = 0.0
	_rr_parity = 0
	_tick_parity = 0
	_sim_tick_counter = 0
	weather_creed.reset()
	_dead_indices.clear()
	_reset_agent_cursor()
	for bi in range(_hash_buckets.size()):
		(_hash_buckets[bi] as Array).clear()
	_dirty_buckets.clear()
	_astar_hf.clear()
	_astar_hn.clear()

	_ensure_world_sized_buffers()
	kingdoms.clear()
	cities.clear()
	buildings.clear()
	for ci in range(chunk_buildings.size()):
		(chunk_buildings[ci] as Array).clear()
	road_paths.clear()
	road_version = 0
	_road_keys.clear()
	milestones_unlocked.clear()
	fertility_years.clear()
	farm_meta.clear()
	agents.clear()
	caravans.clear()
	ships.clear()
	_ship_name_used.clear()
	_next_ship_id = 0
	_ship_spawn_timer = 5.0
	_naval_fx_cooldown = 0.0
	ghosts.clear()
	birds.clear()
	cats.clear()
	dogs.clear()
	tree_accents.clear()
	_next_dog_id = 0
	_next_caravan_id = 1
	projectiles.clear()
	tornadoes.clear()
	relations.clear()
	active_wars.clear()
	chronicle.clear()
	kingdom_map.clear()
	kingdom_color_map.clear()
	kingdom_race_map.clear()
	city_map.clear()
	capital_pos_map.clear()
	truce_years.clear()
	_agent_idx_by_id.clear()
	diplomacy_version = 0
	_road_prune_pending = false
	_road_prune_cooldown = 0.0
	_sim_frame_accum = 0.0

	border_image = Image.create(world.map_w, world.map_h, false, Image.FORMAT_RGBA8)
	border_image.fill(Color(0, 0, 0, 0))
	border_frontier_image = Image.create(world.map_w, world.map_h, false, Image.FORMAT_L8)
	border_frontier_image.fill(Color(0, 0, 0, 1))
	_border_slice_active = false
	_border_slice_y = 0
	_mark_all_dirty()


func spawn_empires_step() -> void:
	for preset: Dictionary in _starting_kingdom_presets():
		var race: int = int(preset["race"])
		var spawn_tile: Vector2i = _find_kingdom_spawn(race)
		if spawn_tile.x < 0:
			continue
		var k: Dictionary = _create_kingdom(str(preset["name"]), race, preset["color"] as Color, str(preset["arch"]), str(preset.get("arch_style", "")))
		var kid: int = int(k["id"])
		var c: Dictionary = _create_city(kid, spawn_tile, true)
		var cid: int = int(c["id"])
		k["capital_id"] = cid
		var cap_wp: Vector2 = world.tile_to_world(spawn_tile.x, spawn_tile.y)
		capital_pos_map[kid] = cap_wp
		# Initial citizens, builders, guards, captain, hero & physical Sovereign!
		for i in range(10):
			var role: String = "soldier" if i < 3 else ("builder" if i == 3 else "citizen")
			var off := Vector2(rng.randf_range(-28.0, 28.0), rng.randf_range(-28.0, 28.0))
			_spawn_agent(kid, cid, race, role, cap_wp + off, false, i == 0)
		_spawn_agent(kid, cid, race, "hero", cap_wp + Vector2(14.0, 8.0), true, false)
		_spawn_sovereign_for_kingdom(k, cap_wp, cid)
		if race != Race.BLIGHT:
			_spawn_farm_cluster(kid, cid, spawn_tile)


func finalize_world_step() -> void:
	for i in range(kingdoms.size()):
		for j in range(i + 1, kingdoms.size()):
			var ka: Dictionary = kingdoms[i]
			var kb: Dictionary = kingdoms[j]
			var ida: int = int(ka["id"])
			var idb: int = int(kb["id"])
			if int(ka["race"]) == Race.BLIGHT or int(kb["race"]) == Race.BLIGHT:
				set_relation(ida, idb, Relation.WAR)
			elif int(ka["race"]) == int(kb["race"]):
				set_relation(ida, idb, Relation.TRADE)
			else:
				set_relation(ida, idb, Relation.NEUTRAL)

	var target_wild: int = maxi(36, int(round(76.0 * _size_scale())))
	for _w in range(target_wild):
		_spawn_wildlife()
	_init_birds()
	_init_dogs()
	_rebuild_tree_accents()

	# Connect starter allied/trade empires within highway range cleanly via A*
	for c_init: Dictionary in cities:
		_connect_city_highways(c_init, 2)

	_recount_wars()
	_rebuild_border_image()
	_mark_all_dirty()
	border_dirty = false
	_log("Year 1: %d kingdoms awaken across a vast new continent." % kingdoms.size(), Color(0.98, 0.86, 0.42), _world_center(), "crown")


func spawn_empires_async(progress: Callable = Callable(), p_lo: float = 0.55, p_hi: float = 0.85) -> void:
	var presets: Array[Dictionary] = _starting_kingdom_presets()
	var total_p: int = maxi(1, presets.size())
	var idx: int = 0
	for preset: Dictionary in presets:
		idx += 1
		var race: int = int(preset["race"])
		var spawn_tile: Vector2i = _find_kingdom_spawn(race)
		if spawn_tile.x >= 0:
			var k: Dictionary = _create_kingdom(str(preset["name"]), race, preset["color"] as Color, str(preset["arch"]), str(preset.get("arch_style", "")))
			var kid: int = int(k["id"])
			var c: Dictionary = _create_city(kid, spawn_tile, true)
			var cid: int = int(c["id"])
			k["capital_id"] = cid
			var cap_wp: Vector2 = world.tile_to_world(spawn_tile.x, spawn_tile.y)
			capital_pos_map[kid] = cap_wp
			for i in range(10):
				var role: String = "soldier" if i < 3 else ("builder" if i == 3 else "citizen")
				var off := Vector2(rng.randf_range(-28.0, 28.0), rng.randf_range(-28.0, 28.0))
				_spawn_agent(kid, cid, race, role, cap_wp + off, false, i == 0)
			_spawn_agent(kid, cid, race, "hero", cap_wp + Vector2(14.0, 8.0), true, false)
			_spawn_sovereign_for_kingdom(k, cap_wp, cid)
			if race != Race.BLIGHT:
				_spawn_farm_cluster(kid, cid, spawn_tile)
		_report_progress(progress, lerpf(p_lo, p_hi, float(idx) / float(total_p)), "Founding %s..." % str(preset["name"]))
		await _slice_yield()


func finalize_world_async(progress: Callable = Callable(), p_lo: float = 0.85, p_hi: float = 1.0) -> void:
	_report_progress(progress, p_lo, "Forging diplomacy...")
	for i in range(kingdoms.size()):
		for j in range(i + 1, kingdoms.size()):
			var ka: Dictionary = kingdoms[i]
			var kb: Dictionary = kingdoms[j]
			var ida: int = int(ka["id"])
			var idb: int = int(kb["id"])
			if int(ka["race"]) == Race.BLIGHT or int(kb["race"]) == Race.BLIGHT:
				set_relation(ida, idb, Relation.WAR)
			elif int(ka["race"]) == int(kb["race"]):
				set_relation(ida, idb, Relation.TRADE)
			else:
				set_relation(ida, idb, Relation.NEUTRAL)
	await _slice_yield()

	_report_progress(progress, lerpf(p_lo, p_hi, 0.20), "Populating wildlife...")
	var target_wild: int = maxi(36, int(round(76.0 * _size_scale())))
	for w in range(target_wild):
		_spawn_wildlife()
		if (w % 8) == 7:
			await _slice_yield()
	_init_birds()
	_init_dogs()
	_rebuild_tree_accents()

	var total_c: int = maxi(1, cities.size())
	var ci: int = 0
	for c_init: Dictionary in cities:
		ci += 1
		_connect_city_highways(c_init, 2)
		_report_progress(progress, lerpf(p_lo, p_hi, 0.35 + 0.45 * (float(ci) / float(total_c))), "Connecting trade roads...")
		await _slice_yield()

	_recount_wars()
	_report_progress(progress, lerpf(p_lo, p_hi, 0.85), "Painting borders...")
	await _rebuild_border_image_async()
	_mark_all_dirty()
	border_dirty = false
	_log("Year 1: %d kingdoms awaken across a vast new continent." % kingdoms.size(), Color(0.98, 0.86, 0.42), _world_center(), "crown")


func _init_birds() -> void:
	var max_w: float = float(world.world_w_px)
	var max_h: float = float(world.world_h_px)
	var b_margin_x: float = minf(160.0, max_w * 0.1)
	var b_margin_y: float = minf(120.0, max_h * 0.1)
	for i in range(MAX_BIRDS):
		var p := Vector2(rng.randf_range(b_margin_x, max_w - b_margin_x), rng.randf_range(b_margin_y, max_h - b_margin_y))
		var ang: float = rng.randf() * TAU
		birds.append({
			"pos": p,
			"vel": Vector2(cos(ang), sin(ang)) * rng.randf_range(30.0, 50.0),
			"id": i,
			"alt": rng.randf_range(26.0, 46.0),
		})


func _is_tile_clear_of_features(tx: int, ty: int, min_volc: float, min_wonder: float, min_bridge: float) -> bool:
	if world == null:
		return true
	if min_volc > 0.0 and not _is_safe_from_volcanoes(tx, ty, min_volc):
		return false
	var p := Vector2(float(tx), float(ty))
	if min_wonder > 0.0:
		var mw2: float = min_wonder * min_wonder
		for lm: Dictionary in world.landmarks:
			var is_big_lm: bool = bool(lm.get("is_wonder", false)) or not str(lm.get("anim_key", "")).is_empty()
			if not is_big_lm:
				continue
			var lt: Vector2i = lm.get("tile", Vector2i(-999, -999)) as Vector2i
			if p.distance_squared_to(Vector2(lt)) < mw2:
				return false
	if min_bridge > 0.0:
		var mb2: float = min_bridge * min_bridge
		for br: Dictionary in world.bridges:
			var bt: Vector2i = br.get("tile", Vector2i(-999, -999)) as Vector2i
			if p.distance_squared_to(Vector2(bt)) < mb2:
				return false
	return true


func _spawn_farm_cluster(kid: int, cid: int, center: Vector2i) -> void:
	# Proportionate 10x8 tilled farm plot (768x768 @ 8px) offset cleanly from city center + 2-3 farm animals!
	var fx: int = center.x + (12 if rng.randf() < 0.5 else -12)
	var fy: int = center.y + 10
	if not _is_tile_clear_of_features(fx, fy, 11.0, 9.0, 4.0):
		fx = center.x + (center.x - fx)
		if not _is_tile_clear_of_features(fx, fy, 11.0, 9.0, 4.0):
			fy = center.y - 10
	var tile_cnt: int = 0
	for dy in range(-4, 4):
		for dx in range(-4, 6):
			var tx: int = fx + dx
			var ty: int = fy + dy
			if _is_passable_land(tx, ty) and _is_tile_clear_of_buildings(tx, ty, 3.0) and _is_tile_clear_of_features(tx, ty, 8.0, 6.0, 2.0):
				world.set_tile_road(tx, ty, 6)
				tile_cnt += 1
	if tile_cnt > 0:
		atlas_dirty = true
		farm_meta[cid] = {
			"center": Vector2i(fx, fy),
			"tiles": tile_cnt,
			"crop_kind": posmod(cid, 3), # 0 soil, 1 wheat, 2 greens
		}
	var herd_count: int = rng.randi_range(2, 3)
	var plot_wp: Vector2 = world.tile_to_world(fx, fy)
	for _a in range(herd_count):
		if agents.size() >= MAX_AGENTS:
			break
		var sp: String = FARM_SPECIES[rng.randi() % FARM_SPECIES.size()]
		var fa: Dictionary = _spawn_agent(kid, cid, -1, "farm", plot_wp + Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-16.0, 16.0)), false, false)
		if not fa.is_empty():
			fa["species"] = sp
			fa["speed"] = 18.0
			fa["hp"] = 18.0
			fa["max_hp"] = 18.0
			fa["npc_idx"] = -1


func _find_kingdom_spawn(race: int) -> Vector2i:
	var sc: float = _size_scale()
	var margin: int = maxi(14, int(round(24.0 * sc)))
	var sep_hi: float = maxf(46.0, 84.0 * sc)
	var sep_lo: float = maxf(34.0, 64.0 * sc)
	for attempt in range(850):
		var x: int = rng.randi_range(margin, world.map_w - margin - 1)
		var y: int = rng.randi_range(margin, world.map_h - margin - 1)
		if not world.is_land(x, y):
			continue
		if not _is_tile_clear_of_features(x, y, 14.0, 12.0, 4.0):
			continue
		var b: int = world.get_biome(x, y)
		if attempt < 420:
			if race == Race.BLIGHT and b != RealmWorldGen.Biome.BLIGHT and b != RealmWorldGen.Biome.ASH_SWAMP:
				continue
			if race == Race.SYLVAN and b != RealmWorldGen.Biome.RAINFOREST and b != RealmWorldGen.Biome.GRASSLAND and b != RealmWorldGen.Biome.BLOSSOM_GROVE:
				continue
			if race == Race.IRONKIN and b != RealmWorldGen.Biome.HIGHLAND and b != RealmWorldGen.Biome.GRASSLAND and b != RealmWorldGen.Biome.VOLCANIC_ASH and b != RealmWorldGen.Biome.TUNDRA:
				continue
			if race == Race.ASHVEIL and b != RealmWorldGen.Biome.ASH_SWAMP and b != RealmWorldGen.Biome.DESERT and b != RealmWorldGen.Biome.GRASSLAND and b != RealmWorldGen.Biome.VOLCANIC_ASH and b != RealmWorldGen.Biome.BADLANDS:
				continue
			if race == Race.ORCS and b != RealmWorldGen.Biome.HIGHLAND and b != RealmWorldGen.Biome.DESERT and b != RealmWorldGen.Biome.ASH_SWAMP and b != RealmWorldGen.Biome.GRASSLAND and b != RealmWorldGen.Biome.BADLANDS and b != RealmWorldGen.Biome.SAVANNA:
				continue
			if race == Race.HUMANS and b != RealmWorldGen.Biome.GRASSLAND and b != RealmWorldGen.Biome.SAND_BEACH and b != RealmWorldGen.Biome.SAVANNA and b != RealmWorldGen.Biome.OASIS and b != RealmWorldGen.Biome.BLOSSOM_GROVE:
				continue
		var min_sep: float = sep_hi if attempt < 480 else sep_lo
		var too_close: bool = false
		for c: Dictionary in cities:
			var cp: Vector2i = c["tile"]
			if Vector2(cp).distance_to(Vector2(x, y)) < min_sep:
				too_close = true
				break
		if not too_close:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func resolve_kingdom_arch_style(k: Dictionary) -> String:
	var explicit: String = str(k.get("arch_style", ""))
	if BUILDING_POOL_BY_ARCH.has(explicit):
		return explicit
	var race: int = int(k.get("race", Race.HUMANS))
	var kid: int = int(k.get("id", 0))
	var doc_id: String = str(k.get("doctrine_id", ""))
	var pick_alt: bool = ((kid & 1) == 0) or doc_id in ["pyre_covenant", "shadow_guild", "tide_wardens", "ashen_horde"]
	match race:
		Race.HUMANS:
			return "solar_valkyrie" if pick_alt else "humans"
		Race.SYLVAN:
			return "tide_coral" if pick_alt else "sylvan"
		Race.ASHVEIL:
			return "shadow_shogunate" if pick_alt else "ashveil"
		Race.IRONKIN:
			return "runetech" if pick_alt else "ironkin"
		Race.BLIGHT:
			return "necropolis" if pick_alt else "sporeborn"
		Race.ORCS:
			return "abyssal_demon" if pick_alt else "orcs"
	return "humans"


func _create_kingdom(kname: String, race: int, col: Color, arch: String = "", arch_style: String = "") -> Dictionary:
	var kid: int = _next_kingdom_id
	_next_kingdom_id += 1
	if arch.is_empty():
		arch = ARCHETYPES[rng.randi() % ARCHETYPES.size()]
	var dyn_prefix: String = "Clan " if (race == Race.IRONKIN or race == Race.ORCS) else ("Brood " if race == Race.BLIGHT else "House ")
	var ruler_name: String = LEADER_TITLES[rng.randi() % LEADER_TITLES.size()]
	var doc_id: String = _Doctrine.roll_doctrine_for_kingdom(race, kid * 41 + int(world.world_seed) + race * 17, arch)
	var doc_def: Dictionary = _Doctrine.get_doctrine(doc_id)
	var doc_mods: Dictionary = doc_def.get("world_mods", {}) as Dictionary
	var init_stab: float = clampf(rng.randf_range(64.0, 84.0) + float(doc_mods.get("stability_bonus", 0.0)), 60.0, 90.0)
	var init_loy: float = clampf(rng.randf_range(68.0, 92.0) + float(doc_mods.get("stability_bonus", 0.0)) * 0.5, 65.0, 95.0)
	var init_mood: String = "Unified" if init_stab >= 75.0 else "Steady"
	var k: Dictionary = {
		"id": kid,
		"name": kname,
		"race": race,
		"color": col,
		"archetype": arch,
		"arch_style": arch_style,
		"doctrine_id": doc_id,
		"doctrine_name": str(doc_def["name"]),
		"leader": ruler_name,
		"sovereign_id": -1,
		"dynasty": dyn_prefix + _roll_agent_epithet(race, "hero", kid + 3),
		"ruler_age": rng.randi_range(24, 48) if race != Race.ASHVEIL else rng.randi_range(120, 320),
		"ruler_reign": 0,
		"temperament": RULER_TEMPERAMENTS[rng.randi() % RULER_TEMPERAMENTS.size()],
		"stability": init_stab,
		"loyalty": init_loy,
		"council_mood": init_mood,
		"war_exhaustion": 0.0,
		"tech": 0, # 0..3 -> I..IV
		"alive": true,
		"capital_id": -1,
		"food": 75.0,
		"wood": 65.0,
		"stone": 35.0,
		"gold": 50.0,
		"kills": 0,
		"wars_won": 0,
		"founded_year": year,
	}
	weather_creed.ensure_kingdom_defaults(k)
	k["arch_style"] = resolve_kingdom_arch_style(k)
	kingdoms.append(k)
	kingdom_map[kid] = k
	kingdom_color_map[kid] = col
	kingdom_race_map[kid] = race
	return k


func _sovereign_title_for_race(race: int) -> String:
	match race:
		Race.SYLVAN:
			return "Arch-Warden"
		Race.ASHVEIL:
			return "Dusk Sovereign"
		Race.IRONKIN:
			return "Iron Thane"
		Race.BLIGHT:
			return "Overmind"
		Race.ORCS:
			return "Warchief"
		_:
			return "High Sovereign"


func _spawn_sovereign_for_kingdom(k: Dictionary, cap_wp: Vector2, cid: int) -> Dictionary:
	if k.is_empty() or not bool(k.get("alive", true)):
		return {}
	var kid: int = int(k["id"])
	var race: int = int(k["race"])
	var sov: Dictionary = _spawn_agent(kid, cid, race, "king", cap_wp + Vector2(0.0, 10.0), true, false)
	if sov.is_empty():
		return {}
	sov["name"] = str(k.get("leader", sov.get("name", "Sovereign")))
	sov["title"] = _sovereign_title_for_race(race)
	sov["vocation"] = "Sovereign"
	sov["mood"] = "Inspired"
	sov["goal"] = "GOVERN"
	sov["goal_label"] = "Governing %s" % str(k.get("name", "Realm"))
	var deeds_arr: Array = sov.get("deeds", []) as Array
	deeds_arr.append("Crowned Ruler of %s" % str(k.get("name", "Realm")))
	k["sovereign_id"] = int(sov["id"])
	return sov


func _ensure_kingdom_sovereigns() -> void:
	var live_kings: Dictionary = {}
	for a: Dictionary in agents:
		if float(a.get("hp", 0.0)) > 0.0 and str(a.get("role", "")) == "king":
			live_kings[int(a["kingdom_id"])] = int(a["id"])
	for k: Dictionary in kingdoms:
		if not bool(k.get("alive", false)):
			continue
		weather_creed.ensure_kingdom_defaults(k)
		var kid: int = int(k["id"])
		if live_kings.has(kid):
			k["sovereign_id"] = int(live_kings[kid])
			continue
		var cap_id: int = int(k.get("capital_id", -1))
		var cap_c: Dictionary = get_city(cap_id)
		if cap_c.is_empty():
			cap_c = _find_kingdom_capital(kid)
		if not cap_c.is_empty():
			var ct: Vector2i = cap_c["tile"] as Vector2i
			_spawn_sovereign_for_kingdom(k, world.tile_to_world(ct.x, ct.y), int(cap_c["id"]))


func _pick_city_spec(tile: Vector2i, race: int, is_capital: bool) -> String:
	if is_capital:
		return "Capital"
	for dy in [-12, -6, 0, 6, 12]:
		for dx in [-12, -6, 0, 6, 12]:
			if world.in_bounds(tile.x + dx, tile.y + dy) and world.is_water(tile.x + dx, tile.y + dy):
				return "Port"
	var bm: int = world.get_biome(tile.x, tile.y)
	if race == Race.IRONKIN or bm == RealmWorldGen.Biome.HIGHLAND or bm == RealmWorldGen.Biome.VOLCANIC_ASH:
		return "Foundry"
	if bm == RealmWorldGen.Biome.BADLANDS:
		return "Fortress"
	if bm == RealmWorldGen.Biome.OASIS:
		return "Market"
	if race == Race.SYLVAN or race == Race.ASHVEIL or bm == RealmWorldGen.Biome.BLOSSOM_GROVE:
		return "Sanctuary"
	if race == Race.ORCS or race == Race.BLIGHT:
		return "Fortress"
	return "Market" if rng.randf() < 0.55 else "Fortress"


func _create_city(kingdom_id: int, tile: Vector2i, is_capital: bool) -> Dictionary:
	var cid: int = _next_city_id
	_next_city_id += 1
	var cname: String = CITY_SYLLABLES_A[rng.randi() % CITY_SYLLABLES_A.size()] + CITY_SYLLABLES_B[rng.randi() % CITY_SYLLABLES_B.size()]
	var k_for_spec: Dictionary = get_kingdom(kingdom_id)
	var k_race_s: int = int(k_for_spec.get("race", 0))
	var spec: String = _pick_city_spec(tile, k_race_s, is_capital)
	var base_hp: float = 205.0 if spec == "Fortress" else (180.0 if is_capital else 140.0)
	var c: Dictionary = {
		"id": cid,
		"kingdom_id": kingdom_id,
		"name": cname,
		"tile": tile,
		"spec": spec,
		"is_capital": is_capital,
		"tier": 0,
		"pop": 6,
		"hp": base_hp,
		"max_hp": base_hp,
		"radius": 14,
		"grow_timer": 0.0,
		"expand_timer": 0.0,
		"under_siege": false,
		"siege_timer": 0.0,
		"siege_flash": 0.0,
		"garrison_cd": 0.0,
		"muster_cd": 0.0,
	}
	cities.append(c)
	city_map[cid] = c
	_claim_disk(kingdom_id, tile.x, tile.y, 14)
	# Ring 0: Keep + clear 2-tile central plaza apron
	for pdy in range(-2, 3):
		for pdx in range(-2, 3):
			var ptx: int = tile.x + pdx
			var pty: int = tile.y + pdy
			if world.in_bounds(ptx, pty):
				world.prop_grid[pty * world.map_w + ptx] = 0
	_place_city_building(c, tile, true, "civic")
	var k: Dictionary = get_kingdom(kingdom_id)
	var rk: int = _race_road_kind(int(k["race"])) if not k.is_empty() else 5
	var bstyle: String = _race_bridge_style(int(k["race"])) if not k.is_empty() else "wood"
	# Ring 1: Coherent Civic/Market flank flanking the central plaza (4-6 tiles from Keep)
	var ring1_d: int = clampi(int(round(5.0 * _size_scale())), 4, 6)
	var ring1_offsets: Array[Vector2i] = [
		Vector2i(-ring1_d, -2),
		Vector2i(ring1_d, -2),
		Vector2i(0, ring1_d),
	]
	var placed_r1: int = 0
	for off: Vector2i in ring1_offsets:
		if placed_r1 >= 2:
			break
		var bt: Vector2i = tile + off
		if _is_passable_land(bt.x, bt.y) and _is_tile_clear_of_buildings(bt.x, bt.y, 3.5):
			var dcat: String = "civic" if placed_r1 == 0 else "residential"
			if _place_city_building(c, bt, false, dcat):
				placed_r1 += 1
				var anchor_t: Vector2i = _find_nearest_road_tile(bt, 14)
				if anchor_t.x < 0 or anchor_t == bt:
					anchor_t = tile
				_pave_road_line(anchor_t, bt, rk, bstyle)
	if is_capital:
		capital_pos_map[kingdom_id] = world.tile_to_world(tile.x, tile.y)
	hud_dirty = true
	minimap_dirty = true
	return c


func _claim_disk(kingdom_id: int, cx: int, cy: int, rad: int) -> void:
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			if dx * dx + dy * dy > rad * rad + 8:
				continue
			var tx: int = cx + dx
			var ty: int = cy + dy
			if not world.in_bounds(tx, ty) or not world.is_land(tx, ty):
				continue
			var idx: int = ty * world.map_w + tx
			if world.owner_grid[idx] == -1:
				world.owner_grid[idx] = kingdom_id
				border_dirty = true
				minimap_dirty = true


func _place_city_building(c: Dictionary, tile: Vector2i, is_center: bool, district_cat: String = "") -> bool:
	if buildings.size() >= _max_buildings_for_size() or not world.in_bounds(tile.x, tile.y):
		return false
	var k: Dictionary = get_kingdom(int(c["kingdom_id"]))
	if k.is_empty():
		return false
	var resolved_arch: String = resolve_kingdom_arch_style(k)
	if not BUILDING_POOL_BY_ARCH.has(str(k.get("arch_style", ""))):
		k["arch_style"] = resolved_arch
	var race: int = int(k["race"])
	var pool: Array = BUILDING_POOL_BY_ARCH.get(resolved_arch, BUILDING_POOL_BY_RACE.get(race, BUILDING_POOL_BY_RACE[Race.HUMANS]))
	var sprite_name: String = str(pool[posmod(tile.x * 37 + tile.y * 19 + int(c["id"]) * 11, pool.size())])
	var used_biome_override: bool = false
	var tex_ref: Texture2D = null
	if district_cat == "dock":
		sprite_name = "coastal_dock"
		tex_ref = atlas.get_ocean_tex("coastal_dock")
	elif is_center:
		sprite_name = str(CENTER_BUILDING_BY_ARCH.get(resolved_arch, CENTER_BUILDING_BY_RACE.get(race, "v170_hum_keep.png")))
	else:
		var bm: int = world.get_biome(tile.x, tile.y)
		if BIOME_BUILDING_OVERRIDES.has(bm) and rng.randf() < 0.20:
			var bpool: Array = BIOME_BUILDING_OVERRIDES[bm] as Array
			if not bpool.is_empty():
				sprite_name = str(bpool[posmod(tile.x * 29 + tile.y * 43, bpool.size())])
				used_biome_override = true
		elif district_cat == "residential" and rng.randf() < 0.08:
			sprite_name = "v170_rural_barn_well.png"
	if tex_ref == null:
		tex_ref = atlas.get_building_tex(sprite_name)
	if tex_ref == null and used_biome_override:
		var race_pick: String = str(pool[rng.randi() % pool.size()])
		var race_tex: Texture2D = atlas.get_building_tex(race_pick)
		if race_tex != null:
			sprite_name = race_pick
			tex_ref = race_tex
	if tex_ref == null:
		var fallback_name: String = str(CENTER_BUILDING_BY_RACE.get(race, "v170_hum_keep.png"))
		var fb_tex: Texture2D = atlas.get_building_tex(fallback_name)
		if fb_tex != null:
			sprite_name = fallback_name
			tex_ref = fb_tex
	var b: Dictionary = {
		"id": _next_bld_id,
		"city_id": int(c["id"]),
		"kingdom_id": int(c["kingdom_id"]),
		"tile": tile,
		"pos": world.tile_to_world(tile.x, tile.y),
		"sprite": sprite_name,
		"tex_ref": tex_ref,
		"is_center": is_center,
		"district": district_cat if not district_cat.is_empty() else ("center" if is_center else "residential"),
		"is_fire": is_center and rng.randf() < 0.85,
	}
	buildings.append(b)
	var ci: int = world.get_chunk_idx(tile.x, tile.y)
	if ci >= 0 and ci < chunk_buildings.size():
		(chunk_buildings[ci] as Array).append(b)
	_next_bld_id += 1
	# Clear prop_grid in a 1-tile apron around every placed building so foliage never clips structures!
	for ady in range(-1, 2):
		for adx in range(-1, 2):
			var ax: int = tile.x + adx
			var ay: int = tile.y + ady
			if world.in_bounds(ax, ay):
				world.prop_grid[ay * world.map_w + ax] = 0
	return true


func _pick_district_building_site(c: Dictionary, race: int) -> Dictionary:
	var cp: Vector2i = c["tile"] as Vector2i
	var cid: int = int(c["id"])
	var city_blds: Array[Vector2i] = []
	for b: Dictionary in buildings:
		if int(b["city_id"]) == cid:
			city_blds.append(b["tile"] as Vector2i)
	var b_count: int = city_blds.size()
	var d_cat: String = "civic"
	var r_min: int = 3
	var r_max: int = 6
	if b_count <= 3:
		# Ring 1: Civic / Market near the Keep plaza (3-6 tiles)
		d_cat = "civic"
		r_min = 3
		r_max = 6
	elif b_count <= 8:
		# Ring 2: Clustered Residential Hamlets (6-11 tiles)
		d_cat = "residential"
		r_min = 6
		r_max = 11
	else:
		# Ring 3: Workshops, Farms, Watchtowers & Shore Docks (10-15 tiles)
		d_cat = "workshop"
		r_min = 10
		r_max = 15
	var min_sp: float = 4.2 if d_cat == "residential" else maxf(5.0, 6.2 * _size_scale())
	for _att in range(18):
		var tx: int = 0
		var ty: int = 0
		if d_cat == "residential" and city_blds.size() >= 2 and rng.randf() < 0.65:
			# Cluster near an existing non-center building to form organic hamlets
			var anchor: Vector2i = city_blds[rng.randi_range(1, city_blds.size() - 1)]
			var ang_h: float = rng.randf() * TAU
			var dist_h: float = rng.randf_range(4.5, 6.5)
			tx = anchor.x + int(round(cos(ang_h) * dist_h))
			ty = anchor.y + int(round(sin(ang_h) * dist_h))
		else:
			var ang: float = rng.randf() * TAU
			var rad_f: float = rng.randf_range(float(r_min), float(r_max))
			tx = cp.x + int(round(cos(ang) * rad_f))
			ty = cp.y + int(round(sin(ang) * rad_f))
		if not world.in_bounds(tx, ty) or not _is_passable_land(tx, ty):
			continue
		var d_center: float = Vector2(float(tx - cp.x), float(ty - cp.y)).length()
		if d_center < float(r_min) - 0.5 or d_center > float(r_max) + 2.0:
			continue
		if not _is_tile_clear_of_buildings(tx, ty, min_sp):
			continue
		if not _is_tile_clear_of_features(tx, ty, 12.0, 9.0, 3.0):
			continue
		var idx: int = ty * world.map_w + tx
		if world.road_grid[idx] > 0:
			continue
		# Ring 3 coastal check: place a dedicated coastal_dock (max 1 per city!) facing an ocean region
		if d_cat == "workshop" and world.get_shore_mask(tx, ty) > 0:
			var has_dock: bool = false
			for bd: Dictionary in buildings:
				if int(bd["city_id"]) == cid and str(bd.get("district", "")) == "dock":
					has_dock = true
					break
			if not has_dock:
				var ocean_adj: bool = false
				for off_d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var wx_d: int = tx + off_d.x
					var wy_d: int = ty + off_d.y
					if world.is_navigable_ocean(wx_d, wy_d):
						var wr_d: int = world.get_water_region(wx_d, wy_d)
						if wr_d >= 0 and world.get_water_region_size(wr_d) >= MIN_OCEAN_REGION_SIZE:
							ocean_adj = true
							break
				if ocean_adj:
					return {"tile": Vector2i(tx, ty), "cat": "dock"}
		return {"tile": Vector2i(tx, ty), "cat": d_cat}
	var _unused_race: int = race
	return {}


func _is_tile_clear_of_buildings(tx: int, ty: int, min_dist: float) -> bool:
	var md2: float = min_dist * min_dist
	var r: int = int(ceil(min_dist))
	var cmin_x: int = maxi(0, (tx - r) / RealmWorldGen.CHUNK_TILES)
	var cmax_x: int = mini(world.chunks_x - 1, (tx + r) / RealmWorldGen.CHUNK_TILES)
	var cmin_y: int = maxi(0, (ty - r) / RealmWorldGen.CHUNK_TILES)
	var cmax_y: int = mini(world.chunks_y - 1, (ty + r) / RealmWorldGen.CHUNK_TILES)
	var pt := Vector2(float(tx), float(ty))
	for cy in range(cmin_y, cmax_y + 1):
		for cx in range(cmin_x, cmax_x + 1):
			var bucket: Array = chunk_buildings[cy * world.chunks_x + cx]
			for b_var in bucket:
				var b: Dictionary = b_var as Dictionary
				if pt.distance_squared_to(Vector2(b["tile"] as Vector2i)) < md2:
					return false
	return true


func _get_volcanoes() -> Array:
	var v_var: Variant = world.get("volcanoes")
	if v_var is Array:
		return v_var as Array
	return []


func _get_volcanoes_copy() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for vv in _get_volcanoes():
		if vv is Vector2i:
			out.append(vv as Vector2i)
	return out


func _derive_volcanoes_from_biomes() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var mw: int = world.map_w
	var mh: int = world.map_h
	if world.biomes.size() < mw * mh:
		return out
	for y in range(mh):
		var row: int = y * mw
		for x in range(mw):
			if world.biomes[row + x] != RealmWorldGen.Biome.VOLCANO_LAVA:
				continue
			var pt := Vector2(float(x), float(y))
			var merged: bool = false
			for existing: Vector2i in out:
				if pt.distance_squared_to(Vector2(existing)) <= 576.0:
					merged = true
					break
			if not merged:
				out.append(Vector2i(x, y))
	return out


func _is_passable_land(tx: int, ty: int) -> bool:
	if not world.in_bounds(tx, ty) or not world.is_land(tx, ty):
		return false
	var bm: int = world.get_biome(tx, ty)
	return bm != RealmWorldGen.Biome.MOUNTAIN and bm != RealmWorldGen.Biome.SNOW_PEAK and bm != RealmWorldGen.Biome.VOLCANO_LAVA


func _is_safe_from_volcanoes(tx: int, ty: int, min_dist: float = 12.0) -> bool:
	if not _is_passable_land(tx, ty):
		return false
	var min_d2: float = min_dist * min_dist
	var pt := Vector2(float(tx), float(ty))
	for vv in _get_volcanoes():
		if vv is Vector2i and pt.distance_squared_to(Vector2(vv as Vector2i)) < min_d2:
			return false
	return true


func _has_nearby_blight_prop(tx: int, ty: int) -> bool:
	var mw: int = world.map_w
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var nx: int = tx + dx
			var ny: int = ty + dy
			if world.in_bounds(nx, ny):
				var pid: int = world.prop_grid[ny * mw + nx]
				if pid >= 33 and pid <= 42:
					return true
	return false


func _pick_npc_idx(race: int, role: String, seed_id: int) -> int:
	# Maps Humans (0), Sylvan (1), and Ironkin (3) citizens/builders/guards onto unique 0..63 RPG NPC slots
	if race == Race.BLIGHT or race == Race.ASHVEIL or race == Race.ORCS or race < 0:
		return -1
	var h: int = absi(seed_id * 1103515245 + 12345)
	if role == "soldier":
		match race:
			Race.HUMANS:
				var hs: Array[int] = [16, 17, 18, 19, 24, 25, 32, 33]
				return hs[h % hs.size()]
			Race.SYLVAN:
				var ss: Array[int] = [20, 21, 22, 23, 28, 29, 36, 37]
				return ss[h % ss.size()]
			Race.IRONKIN:
				var is_: Array[int] = [40, 41, 42, 43, 48, 49, 56, 57]
				return is_[h % is_.size()]
	elif role == "builder":
		var bd: Array[int] = [8, 9, 10, 11, 44, 45, 52, 53]
		return bd[h % bd.size()]
	# Citizens: rich variety across all 64 unique villagers grouped subtly by race palette
	match race:
		Race.HUMANS:
			return posmod(h, 24)
		Race.SYLVAN:
			return 20 + posmod(h, 22)
		Race.IRONKIN:
			return 40 + posmod(h, 24)
	return posmod(h, 64)


func _roll_agent_name(race: int, role: String, aid: int) -> String:
	if role == "farm" or role == "wildlife":
		return ANIMAL_NAMES[posmod(aid * 13 + rng.randi() % ANIMAL_NAMES.size(), ANIMAL_NAMES.size())]
	var bank: Array = RACE_FIRST_NAMES.get(race, RACE_FIRST_NAMES[Race.HUMANS]) as Array
	return str(bank[posmod(aid * 7 + rng.randi() % bank.size(), bank.size())])


func _roll_agent_epithet(race: int, role: String, aid: int) -> String:
	if role == "farm" or role == "wildlife":
		return ""
	var bank: Array = RACE_EPITHETS.get(race, RACE_EPITHETS[Race.HUMANS]) as Array
	return str(bank[posmod(aid * 11 + rng.randi() % bank.size(), bank.size())])


func _roll_agent_traits(role: String, is_hero: bool, is_captain: bool) -> Array[String]:
	var out: Array[String] = []
	if role == "farm" or role == "wildlife":
		return out
	var want: int = 2 if (is_hero or is_captain or (role == "soldier" and rng.randf() < 0.45)) else 1
	var tries: int = 0
	while out.size() < want and tries < 14:
		tries += 1
		var tk: String = TRAIT_POOL[rng.randi() % TRAIT_POOL.size()]
		if out.has(tk):
			continue
		# Avoid contradictory or nonsensical combinations
		if (tk == "GIANT" and out.has("TINY")) or (tk == "TINY" and out.has("GIANT")):
			continue
		if (tk == "BLESSED" and out.has("CURSED")) or (tk == "CURSED" and out.has("BLESSED")):
			continue
		if tk == "PACIFIST" and (is_hero or is_captain or out.has("BERSERKER")):
			continue
		if tk == "BERSERKER" and out.has("PACIFIST"):
			continue
		out.append(tk)
	return out


func _compute_agent_tint(aid: int, traits: Array[String], role: String) -> Color:
	if role == "farm":
		var fv: float = lerpf(0.92, 1.04, float(posmod(aid * 37, 100)) / 99.0)
		return Color(minf(fv, 1.0), minf(fv * 0.99, 1.0), minf(fv * 0.97, 1.0), 1.0)
	var dr: float = lerpf(0.91, 1.05, float(posmod(aid * 29 + 3, 100)) / 99.0)
	var dg: float = lerpf(0.91, 1.04, float(posmod(aid * 53 + 11, 100)) / 99.0)
	var db: float = lerpf(0.90, 1.05, float(posmod(aid * 71 + 19, 100)) / 99.0)
	if traits.has("BLESSED"):
		dr += 0.05
		dg += 0.03
		db -= 0.04
	elif traits.has("CURSED"):
		dr -= 0.05
		dg -= 0.08
		db += 0.07
	elif traits.has("BERSERKER"):
		dr += 0.07
		dg -= 0.05
		db -= 0.05
	elif traits.has("SWIFT"):
		dr -= 0.03
		dg += 0.02
		db += 0.05
	return Color(clampf(dr, 0.80, 1.0), clampf(dg, 0.80, 1.0), clampf(db, 0.80, 1.0), 1.0)


func _hero_aura_for_race(race: int) -> String:
	if race == Race.ASHVEIL:
		return "violet"
	if race == Race.BLIGHT:
		return "emerald"
	return "amber"


func _spawn_agent(kingdom_id: int, city_id: int, race: int, role: String, wpos: Vector2, is_hero: bool, is_captain: bool = false) -> Dictionary:
	var is_prio: bool = _is_priority_agent_spec(role, is_hero, is_captain)
	if is_prio:
		if agents.size() >= MAX_AGENTS:
			return {}
	else:
		if agents.size() >= _max_agents_for_size():
			return {}
	var aid: int = _next_agent_id
	_next_agent_id += 1
	var is_king: bool = (role == "king")
	# v16.0.0 Longer readable World battles: ~1.8x-2.2x EHP on combat roles
	var max_hp: float = 285.0 if is_king else (225.0 if is_hero else (148.0 if (is_captain or role == "captain") else (108.0 if role == "soldier" else 42.0)))
	var dmg: float = 26.0 if is_king else (21.0 if is_hero else (14.5 if (is_captain or role == "captain") else (11.0 if role == "soldier" else 3.5)))
	var spd: float = 42.0 if is_king else (45.0 if is_hero else (40.0 if (is_captain or role == "captain") else (38.0 if role == "soldier" else 28.0)))
	var lvl: int = 5 if is_king else (3 if is_hero else (2 if (is_captain or role == "captain") else 1))

	# Cultural Doctrine inheritance flowing from Kingdom down to every subject!
	var doc_id: String = ""
	var k_ref: Dictionary = get_kingdom(kingdom_id)
	if not k_ref.is_empty():
		weather_creed.ensure_kingdom_defaults(k_ref)
		doc_id = str(k_ref.get("doctrine_id", ""))
	elif kingdom_id >= 0 or (role != "wildlife" and role != "farm"):
		doc_id = _Doctrine.roll_doctrine_for_kingdom(race, aid * 13 + race * 7)
	var cult_trait: Dictionary = {}
	var doc_mods: Dictionary = {}
	var cult_stat_mods: Dictionary = {}
	var cult_vocs: Array = []
	if not doc_id.is_empty() and role != "wildlife" and role != "farm":
		var doc_d: Dictionary = _Doctrine.get_doctrine(doc_id)
		doc_mods = doc_d.get("world_mods", {}) as Dictionary
		var ct_full: Dictionary = _Doctrine.get_citizen_cultural_trait(doc_id)
		cult_trait = {"id": str(ct_full["id"]), "label": str(ct_full["label"])}
		cult_stat_mods = ct_full.get("stat_mods", {}) as Dictionary
		cult_vocs = ct_full.get("vocation_bias", []) as Array
		if is_king or is_hero or is_captain or role == "soldier" or role == "captain":
			max_hp *= float(doc_mods.get("hp_mult", 1.0))
			dmg *= float(doc_mods.get("dmg_mult", 1.0))
			spd *= float(doc_mods.get("speed_mult", 1.0))
		else:
			max_hp *= float(cult_stat_mods.get("hp_mult", 1.0))
			dmg *= float(cult_stat_mods.get("dmg_mult", 1.0))
			spd *= float(cult_stat_mods.get("speed_mult", 1.0))

	var clamped_pos := Vector2(
		clampf(wpos.x, 8.0, float(world.world_w_px) - 8.0),
		clampf(wpos.y, 8.0, float(world.world_h_px) - 8.0)
	)
	var sp_id: String = _pick_agent_species(race, role, is_hero or is_king, is_captain)
	if sp_id != "swarm" and world != null:
		var st_chk: Vector2i = world.world_to_tile(clamped_pos)
		if not world.is_walkable(st_chk.x, st_chk.y):
			var snapped: Vector2 = find_nearest_land_pos(clamped_pos, 16)
			if snapped.x >= 0.0:
				clamped_pos = snapped
	var npc_idx: int = -1
	var traits: Array[String] = _roll_agent_traits(role, is_hero or is_king, is_captain)
	var sc_mult: float = 1.14 if is_king else (1.06 if is_hero else (1.02 if is_captain else lerpf(0.94, 1.06, float(posmod(aid * 41 + 7, 100)) / 99.0)))
	var aura: String = _hero_aura_for_race(race) if (is_hero or is_king) else ""
	var mood: String = "Inspired" if is_king else "Content"
	var deeds: Array[String] = []
	for tk: String in traits:
		match tk:
			"GIANT":
				max_hp *= 1.28
				dmg *= 1.18
				spd *= 0.94
				sc_mult *= 1.18
			"TINY":
				max_hp *= 0.85
				spd *= 1.18
				sc_mult *= 0.86
			"SWIFT":
				spd *= 1.25
			"BERSERKER":
				dmg *= 1.30
				max_hp *= 0.90
				if aura.is_empty():
					aura = "crimson"
				mood = "Furious"
			"STALWART":
				max_hp *= 1.35
				spd *= 0.95
			"BLESSED":
				if aura.is_empty():
					aura = "amber"
				mood = "Joyful"
			"CURSED":
				dmg *= 1.20
				max_hp *= 0.88
				if aura.is_empty():
					aura = "violet"
			"HEALER":
				if aura.is_empty():
					aura = "emerald"
			"VETERAN":
				max_hp *= 1.15
				dmg *= 1.15
				lvl = maxi(lvl, 2)
				deeds.append("Veteran of Old Borders")
	var voc: String = "Livestock" if role == "farm" else ("Wild Beast" if role == "wildlife" else ("Sovereign" if is_king else VOCATIONS[posmod(aid * 19 + race * 5, VOCATIONS.size())]))
	if (role == "citizen" or role == "builder") and not cult_vocs.is_empty() and posmod(aid * 31 + 5, 100) < 62:
		voc = str(cult_vocs[posmod(aid * 13, cult_vocs.size())])
	var title: String = _sovereign_title_for_race(race) if is_king else ("Hero" if is_hero else ("Captain" if (is_captain or role == "captain") else ("Guard" if role == "soldier" else voc)))
	var age: int = rng.randi_range(1, 6) if (role == "farm" or role == "wildlife") else (rng.randi_range(115, 420) if sp_id.begins_with("vamp") else rng.randi_range(16, 46))

	# Unified 44-Fighter World Roster assignment for Kings, Heroes, Captains, Boss Monsters & Soldiers
	var arena_fid: String = _assign_arena_fighter_id(doc_id, role, is_hero, is_captain, sp_id, aid, race)
	var q_seed: int = aid if (is_hero or is_king or is_captain or role == "hero") else 0
	var quirk_id: String = InconvenientPowers.resolve_for_fighter(arena_fid, "", q_seed) if (role != "wildlife" and role != "farm") else ""

	var a: Dictionary = {
		"id": aid,
		"kingdom_id": kingdom_id,
		"city_id": city_id,
		"race": race,
		"role": role, # king, hero, captain, soldier, builder, citizen, wildlife, farm
		"species": sp_id,
		"arena_fighter_id": arena_fid,
		"quirk_id": quirk_id,
		"doctrine_id": doc_id,
		"cultural_trait": cult_trait,
		"npc_idx": npc_idx,
		"is_hero": is_hero or is_king,
		"is_captain": is_captain or role == "captain",
		"name": _roll_agent_name(race, role, aid),
		"epithet": _roll_agent_epithet(race, role, aid),
		"title": title,
		"vocation": voc,
		"traits": traits,
		"age": age,
		"mood": mood,
		"deeds": deeds,
		"tint": _compute_agent_tint(aid, traits, role),
		"scale_mult": clampf(sc_mult, 0.80, 1.32),
		"aura": aura,
		"passive_timer": rng.randf() * 2.5,
		"anim_state": "idle", # idle | walk | attack | pray | swim
		"atk_timer": 0.0,
		"pos": clamped_pos,
		"prev_pos": clamped_pos,
		"target": clamped_pos,
		"facing": Vector2.RIGHT,
		"hp": max_hp,
		"max_hp": max_hp,
		"dmg": dmg,
		"speed": spd,
		"cooldown": 0.0,
		"combat_target_id": -1,
		"think_timer": rng.randf() * 1.6,
		"water_recover_t": 0.0,
		"tick_gen": _sim_tick_counter,
		"level": lvl,
		"xp": 0,
		"gear_tier": 3 if is_king else (2 if is_hero else (1 if (is_captain or role == "soldier" or role == "captain") else 0)),
		"kills": 0,
		"flash": 0.0,
	}
	_init_agent_rpg_brain(a, traits, role, race, is_hero or is_king, is_captain, sp_id, aid)
	a["tactical_role"] = TacticalRoleSystem.resolve_world_role(a)
	if not cult_stat_mods.is_empty():
		var st_d: Dictionary = a["stats"] as Dictionary
		st_d["str"] = clampi(int(st_d.get("str", 10)) + int(cult_stat_mods.get("str_bonus", 0)), 3, 40)
		st_d["agi"] = clampi(int(st_d.get("agi", 10)) + int(cult_stat_mods.get("agi_bonus", 0)), 3, 40)
		st_d["vit"] = clampi(int(st_d.get("vit", 10)) + int(cult_stat_mods.get("vit_bonus", 0)), 3, 40)
		st_d["int"] = clampi(int(st_d.get("int", 10)) + int(cult_stat_mods.get("wis_bonus", 0)), 3, 40)
	agents.append(a)
	return a


func _assign_arena_fighter_id(doc_id: String, role: String, is_hero: bool, is_captain: bool, sp_id: String, aid: int, race: int) -> String:
	var is_boss_sp: bool = (sp_id == "apex_alpha" or sp_id == "armored_ape")
	var sig_pool: Array[String] = []
	match posmod(race, 6):
		Race.HUMANS:
			sig_pool = ["imperial_war_general", "solar_valkyrie", "paladin", "defense_fortress", "buffer_brawler", "spearman_gladiator"]
		Race.SYLVAN:
			sig_pool = ["wind_chakra_fighter", "chrono_assassin", "healer_monk", "ice_fighter", "female_assassin", "shapeshifter"]
		Race.ASHVEIL:
			sig_pool = ["blood_moon_samurai", "lightning_chakra_swordsman", "black_knight_samurai", "cursed_sorcerer_white", "fallen_valkyrie", "dark_elf_swordsman"]
		Race.IRONKIN:
			sig_pool = ["graviton_mecha", "mountain_stone_giant", "combat_mecha", "defense_fortress", "broadsword_juggernaut", "chain_fighter"]
		Race.BLIGHT:
			sig_pool = ["necro_bone_summoner", "plague_alchemist_monk", "cursed_four_arms", "cursed_sorcerer_white", "fallen_valkyrie", "arcane_summoner"]
		Race.ORCS:
			sig_pool = ["magma_obsidian_giant", "valhalla_lightning", "broadsword_juggernaut", "dark_orc_brawler", "buffer_brawler", "demon_fighter"]
	var r_bucket: int = posmod(aid * 17 + race * 7, 100)
	if role == "king":
		if r_bucket < 50 and not sig_pool.is_empty():
			return sig_pool[posmod(aid, sig_pool.size())]
		if r_bucket < 85:
			return _Doctrine.pick_doctrine_fighter(doc_id, "king", "", aid, race)
		return ColiseumSystem.ALL_FIGHTER_IDS[posmod(aid * 11, ColiseumSystem.ALL_FIGHTER_IDS.size() - 1)]
	if is_boss_sp:
		if r_bucket < 55 and not sig_pool.is_empty():
			return sig_pool[posmod(aid, sig_pool.size())]
		return _Doctrine.pick_doctrine_fighter("blight_dominion" if doc_id.is_empty() else doc_id, "boss", "colossus", aid, race)
	if is_hero or role == "hero":
		if r_bucket < 50 and not sig_pool.is_empty():
			return sig_pool[posmod(aid, sig_pool.size())]
		if r_bucket < 85:
			return _Doctrine.pick_doctrine_fighter(doc_id, "hero", "", aid, race)
		var fid_any: String = ColiseumSystem.ALL_FIGHTER_IDS[posmod(aid * 23, ColiseumSystem.ALL_FIGHTER_IDS.size())]
		return "hero_knight_1" if fid_any == ColiseumSystem.SUMMON_FIGHTER_ID else fid_any
	if is_captain or role == "captain":
		if r_bucket < 55 and not sig_pool.is_empty():
			return sig_pool[posmod(aid, sig_pool.size())]
		return _Doctrine.pick_doctrine_fighter(doc_id, "captain", "", aid, race)
	if role == "soldier" and not sig_pool.is_empty() and posmod(aid * 13 + race, 10) < 6:
		return sig_pool[posmod(aid, sig_pool.size())]
	return ""


func _pick_weapon_for_agent(race: int, role: String, is_hero: bool, sp_id: String, seed_id: int) -> String:
	if role == "farm" or role == "wildlife":
		return "claws"
	if sp_id == "acid_spitter" or sp_id.begins_with("slime") or sp_id == "apex_alpha" or sp_id == "spore_boar" or sp_id == "stalker_jaguar":
		return "claws"
	if sp_id == "a2_rifle_ash":
		return "crossbow"
	if sp_id.begins_with("cult") or sp_id.begins_with("vamp"):
		return "staff" if (seed_id % 3 == 0) else ("dagger" if (seed_id % 2 == 0) else "halberd")
	if sp_id == "hakon" or sp_id == "hakon_ember":
		return "halberd" if is_hero else "hammer"
	var pool: Array = WEAPON_POOL_BY_RACE.get(race, ["sword", "spear", "axe", "bow"]) as Array
	if role == "citizen" or role == "builder":
		return str(["dagger", "spear", "bow", "axe", "hammer"][posmod(seed_id * 7 + race, 5)])
	if is_hero:
		var hp_pool: Array[String] = ["halberd", "staff", "sword", "hammer", "crossbow", "axe"]
		return hp_pool[posmod(seed_id * 11 + race * 3, hp_pool.size())]
	return str(pool[posmod(seed_id * 13 + race * 5, pool.size())])


func _compute_agent_stats(role: String, race: int, traits: Array, is_hero: bool, is_captain: bool, lvl: int, seed_id: int) -> Dictionary:
	var s_str: int = 8 + posmod(seed_id * 3, 4)
	var s_agi: int = 8 + posmod(seed_id * 5 + 1, 4)
	var s_int: int = 8 + posmod(seed_id * 7 + 2, 4)
	var s_vit: int = 8 + posmod(seed_id * 11 + 3, 4)
	var s_mor: int = 62 + posmod(seed_id * 17, 24)
	if race == Race.ORCS:
		s_str += 3; s_vit += 2; s_int -= 1
	elif race == Race.SYLVAN:
		s_agi += 3; s_int += 2
	elif race == Race.IRONKIN:
		s_vit += 3; s_str += 2; s_agi -= 1
	elif race == Race.ASHVEIL:
		s_int += 3; s_agi += 2
	elif race == Race.BLIGHT:
		s_vit += 3; s_str += 2; s_mor += 15
	if role == "soldier":
		s_str += 2; s_vit += 2; s_mor += 8
	elif role == "builder":
		s_str += 1; s_int += 2
	if is_captain:
		s_str += 2; s_vit += 2; s_mor += 12
	if is_hero:
		s_str += 4; s_agi += 3; s_int += 3; s_vit += 4; s_mor = maxi(s_mor, 88)
	for tk_v in traits:
		var tk: String = str(tk_v)
		if tk == "GIANT": s_str += 4; s_vit += 4; s_agi -= 2
		elif tk == "TINY": s_agi += 4; s_vit -= 2
		elif tk == "SWIFT": s_agi += 4
		elif tk == "BERSERKER": s_str += 5; s_mor += 18; s_vit -= 1
		elif tk == "STALWART": s_vit += 5; s_mor += 10
		elif tk == "WISE": s_int += 5
		elif tk == "BLESSED": s_mor += 15; s_int += 2; s_vit += 2
		elif tk == "CURSED": s_str += 3; s_mor -= 8
		elif tk == "VETERAN": s_str += 2; s_agi += 2; s_mor += 12
	var bonus: int = maxi(0, lvl - 1)
	return {
		"str": clampi(s_str + bonus, 3, 40),
		"agi": clampi(s_agi + bonus, 3, 40),
		"int": clampi(s_int + bonus, 3, 40),
		"vit": clampi(s_vit + bonus, 3, 40),
		"mor": clampi(s_mor, 10, 100),
	}


func _init_agent_rpg_brain(a: Dictionary, traits: Array, role: String, race: int, is_hero: bool, is_captain: bool, sp_id: String, seed_id: int) -> void:
	var wpn: String = _pick_weapon_for_agent(race, role, is_hero, sp_id, seed_id)
	var st: Dictionary = _compute_agent_stats(role, race, traits, is_hero, is_captain, int(a.get("level", 1)), seed_id)
	a["weapon_id"] = wpn
	a["stats"] = st
	a["vel"] = Vector2.ZERO
	a["energy"] = 100.0
	a["hunger"] = 92.0
	a["morale"] = float(st["mor"])
	a["goal"] = "PATROL" if (role == "soldier" or role == "hero") else ("FORAGE" if role == "farm" else ("HUNT" if role == "wildlife" else "FORAGE"))
	a["goal_label"] = "Guarding Borders" if (role == "soldier" or role == "hero") else ("Working the Fields" if role == "farm" else ("Roaming Wilds" if role == "wildlife" else "Tending Home"))
	a["goal_target_id"] = -1
	a["ambition"] = "Graze in Peace" if role == "farm" else ("Survive the Wilds" if role == "wildlife" else AMBITIONS[posmod(seed_id * 29 + race * 7, AMBITIONS.size())])
	a["nemesis_id"] = -1
	a["nemesis_name"] = ""
	a["burn_t"] = 0.0
	a["poison_t"] = 0.0
	a["slow_t"] = 0.0
	a["stagger_t"] = 0.0
	a["rally_cd"] = 0.0


func _ensure_agent_brain_fields(ad: Dictionary) -> void:
	var aid: int = int(ad.get("id", 0))
	var role: String = str(ad.get("role", "citizen"))
	var race: int = int(ad.get("race", Race.HUMANS))
	var sp_id: String = str(ad.get("species", ""))
	var is_hero: bool = bool(ad.get("is_hero", false))
	var is_cap: bool = bool(ad.get("is_captain", false))
	var traits: Array = ad.get("traits", []) as Array if (ad.get("traits", null) is Array) else []
	if not ad.has("weapon_id") or not WEAPONS.has(str(ad.get("weapon_id", ""))):
		ad["weapon_id"] = _pick_weapon_for_agent(race, role, is_hero, sp_id, aid)
	if not ad.has("stats") or not (ad["stats"] is Dictionary):
		ad["stats"] = _compute_agent_stats(role, race, traits, is_hero, is_cap, int(ad.get("level", 1)), aid)
	if not ad.has("vel") or not (ad["vel"] is Vector2):
		ad["vel"] = Vector2.ZERO
	if not ad.has("energy"):
		ad["energy"] = 95.0
	if not ad.has("hunger"):
		ad["hunger"] = 90.0
	if not ad.has("morale"):
		var sd: Dictionary = ad["stats"] as Dictionary
		ad["morale"] = float(sd.get("mor", 72))
	if not ad.has("goal"):
		ad["goal"] = "PATROL" if (role == "soldier" or role == "hero") else "FORAGE"
	if not ad.has("goal_label"):
		ad["goal_label"] = "Guarding Borders" if (role == "soldier" or role == "hero") else "Tending Home"
	if not ad.has("goal_target_id"):
		ad["goal_target_id"] = -1
	if not ad.has("ambition"):
		ad["ambition"] = AMBITIONS[posmod(aid * 29 + race * 7, AMBITIONS.size())]
	if not ad.has("nemesis_id"):
		ad["nemesis_id"] = -1
	if not ad.has("nemesis_name"):
		ad["nemesis_name"] = ""
	if not ad.has("burn_t"):
		ad["burn_t"] = 0.0
	if not ad.has("poison_t"):
		ad["poison_t"] = 0.0
	if not ad.has("slow_t"):
		ad["slow_t"] = 0.0
	if not ad.has("stagger_t"):
		ad["stagger_t"] = 0.0
	if not ad.has("rally_cd"):
		ad["rally_cd"] = 0.0
	if not ad.has("cooldown"):
		ad["cooldown"] = 0.0
	if not ad.has("atk_timer"):
		ad["atk_timer"] = 0.0
	if not ad.has("flash"):
		ad["flash"] = 0.0
	if not ad.has("speed"):
		ad["speed"] = 36.0 if (role == "soldier" or is_hero) else 28.0
	if not ad.has("anim_state"):
		ad["anim_state"] = "walk"
	if not ad.has("combat_target_id"):
		ad["combat_target_id"] = -1
	if not ad.has("dmg"):
		ad["dmg"] = 14.0 if is_hero else (8.0 if role == "soldier" else 4.0)
	if not ad.has("kills"):
		ad["kills"] = 0
	if not ad.has("level"):
		ad["level"] = 1
	if not ad.has("is_hero"):
		ad["is_hero"] = is_hero
	if not ad.has("role"):
		ad["role"] = role
	if not ad.has("race"):
		ad["race"] = race
	if not ad.has("kingdom_id"):
		ad["kingdom_id"] = -1
	if not ad.has("species"):
		ad["species"] = sp_id
	if not ad.has("prev_pos") or not (ad["prev_pos"] is Vector2):
		ad["prev_pos"] = ad.get("pos", Vector2.ZERO)
	if not ad.has("target") or not (ad["target"] is Vector2):
		ad["target"] = ad.get("pos", Vector2.ZERO)
	if not ad.has("facing") or not (ad["facing"] is Vector2):
		ad["facing"] = Vector2.RIGHT
	if not ad.has("traits") or not (ad["traits"] is Array):
		ad["traits"] = traits
	if not ad.has("think_timer"):
		ad["think_timer"] = 0.0
	if not ad.has("passive_timer"):
		ad["passive_timer"] = 1.5
	if not ad.has("xp"):
		ad["xp"] = 0
	if not ad.has("mood"):
		ad["mood"] = "Calm"
	if not ad.has("city_id"):
		ad["city_id"] = -1
	if not ad.has("id"):
		ad["id"] = aid
	if not ad.has("last_tick_t"):
		ad["last_tick_t"] = total_sim_time
	if not ad.has("tick_gen"):
		ad["tick_gen"] = 0
	if not ad.has("water_recover_t"):
		ad["water_recover_t"] = 0.0
	# v16.0.0 Doctrine cultural trait & 32-fighter world roster backfill (v7 save-compatible!)
	var k_id_b: int = int(ad.get("kingdom_id", -1))
	var doc_b: String = str(ad.get("doctrine_id", ""))
	if doc_b.is_empty() and k_id_b >= 0:
		var k_b: Dictionary = get_kingdom(k_id_b)
		if not k_b.is_empty():
			weather_creed.ensure_kingdom_defaults(k_b)
			doc_b = str(k_b.get("doctrine_id", ""))
	if doc_b.is_empty() and role != "wildlife" and role != "farm":
		doc_b = _Doctrine.roll_doctrine_for_kingdom(race, aid * 13 + race * 7)
	ad["doctrine_id"] = doc_b
	if not ad.has("cultural_trait") or not (ad["cultural_trait"] is Dictionary) or (ad["cultural_trait"] as Dictionary).is_empty():
		if not doc_b.is_empty() and role != "wildlife" and role != "farm":
			var ct_b: Dictionary = _Doctrine.get_citizen_cultural_trait(doc_b)
			ad["cultural_trait"] = {"id": str(ct_b["id"]), "label": str(ct_b["label"])}
		else:
			ad["cultural_trait"] = {}
	var cur_afid: String = str(ad.get("arena_fighter_id", ""))
	if cur_afid.is_empty() or not GameProportions.FIGHTER_TRUE_BOUNDS.has(cur_afid):
		ad["arena_fighter_id"] = _assign_arena_fighter_id(doc_b, role, is_hero, is_cap, sp_id, aid, race)
	if not ad.has("tactical_role") or str(ad.get("tactical_role", "")).is_empty():
		ad["tactical_role"] = TacticalRoleSystem.resolve_world_role(ad)
	if not ad.has("quirk_id"):
		var q_seed_b: int = aid if (is_hero or is_cap or role == "king" or role == "hero") else 0
		ad["quirk_id"] = InconvenientPowers.resolve_for_fighter(str(ad.get("arena_fighter_id", "")), "", q_seed_b) if (role != "wildlife" and role != "farm") else ""


func _pick_agent_species(race: int, role: String, is_hero: bool, is_captain: bool) -> String:
	if race < 0:
		return "boar"
	if race == Race.BLIGHT:
		if is_hero:
			var bh: Array[String] = ["apex_alpha", "slime_void", "slime_magma"]
			return bh[rng.randi() % bh.size()]
		var b_list: Array[String] = ["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape", "slime3", "slime_magma", "slime_void", "a2_classic_blight", "cult_blight"]
		return b_list[rng.randi() % b_list.size()]
	if race == Race.ORCS:
		if is_hero:
			var oh: Array[String] = ["orc3", "orc_ash", "champ_chaos"]
			return oh[rng.randi() % oh.size()]
		if is_captain:
			var oc: Array[String] = ["orc_blood", "orc_ash", "a2_armored_crimson"]
			return oc[rng.randi() % oc.size()]
		if role == "soldier":
			var os: Array[String] = ["orc2", "orc_blood", "a2_vanguard_blood", "a2_armored_crimson"]
			return os[rng.randi() % os.size()]
		return "orc1" if rng.randf() < 0.78 else "orc_blood"
	if race == Race.ASHVEIL:
		if is_hero:
			var ah: Array[String] = ["vamp3", "vamp_gold", "a2_vanguard_void"]
			return ah[rng.randi() % ah.size()]
		if is_captain:
			var ac: Array[String] = ["vamp2", "vamp_frost", "champ_chaos"]
			return ac[rng.randi() % ac.size()]
		if role == "soldier":
			var as_: Array[String] = ["vamp1", "vamp2", "vamp_frost", "a2_vanguard_void", "a2_rifle_ash"]
			return as_[rng.randi() % as_.size()]
		var a_list: Array[String] = ["cult2", "cult3", "cult4", "cult5", "cult6", "cult_blight", "cult_ember"]
		return a_list[rng.randi() % a_list.size()]
	if race == Race.IRONKIN:
		if is_hero:
			var ih: Array[String] = ["hakon", "hakon_ember", "a2_vanguard_iron"]
			return ih[rng.randi() % ih.size()]
		if is_captain:
			var ic: Array[String] = ["champ_r3", "a2_armored_iron"]
			return ic[rng.randi() % ic.size()]
		if role == "soldier":
			var is_: Array[String] = ["a2_vanguard_iron", "a2_armored_iron", "a2_rifle_ash", "sw3"]
			return is_[rng.randi() % is_.size()]
		return "cit_irn_%d" % (rng.randi() % 6)
	if race == Race.SYLVAN:
		if is_hero:
			var syh: Array[String] = ["leader_r1", "champ_r1", "a2_armored_sylvan"]
			return syh[rng.randi() % syh.size()]
		if is_captain:
			var syc: Array[String] = ["champ_r1", "a2_armored_sylvan"]
			return syc[rng.randi() % syc.size()]
		if role == "soldier":
			var sys_: Array[String] = ["a2_armored_sylvan", "a2_classic_scout", "sw2", "sw3"]
			return sys_[rng.randi() % sys_.size()]
		return "cit_syl_%d" % (rng.randi() % 6)
	# HUMANS
	if is_hero:
		var hh: Array[String] = ["leader_r0", "champ_dawn", "a2_vanguard_gold"]
		return hh[rng.randi() % hh.size()]
	if is_captain:
		var hc: Array[String] = ["champ_r0", "champ_dawn", "a2_vanguard_gold"]
		return hc[rng.randi() % hc.size()]
	if role == "soldier":
		var hs: Array[String] = ["a2_vanguard_gold", "a2_vanguard_blood", "a2_rifle_gold", "a2_classic_scout", "sw1", "sw2"]
		return hs[rng.randi() % hs.size()]
	return "cit_hum_%d" % (rng.randi() % 6)


func _race_road_kind(race: int) -> int:
	# 1=Ashveil(road0), 2=Sylvan(road1), 3=Ironkin(road2), 4=Blight/Ruins/Orcs(road3), 5=Humans(road4)
	match race:
		Race.ASHVEIL:
			return 1
		Race.SYLVAN:
			return 2
		Race.IRONKIN:
			return 3
		Race.BLIGHT, Race.ORCS:
			return 4
		_:
			return 5


func _race_bridge_style(race: int) -> String:
	match race:
		Race.SYLVAN:
			return "rope"
		Race.IRONKIN, Race.ASHVEIL:
			return "stone"
		Race.BLIGHT:
			return "blight"
		_:
			return "wood"


func _pick_biome_wildlife_species(bm: int) -> String:
	match bm:
		RealmWorldGen.Biome.TUNDRA, RealmWorldGen.Biome.SNOW_PEAK:
			var tundra_pool: Array[String] = ["arctic_fox", "snow_hare", "white_elk"]
			return tundra_pool[rng.randi() % tundra_pool.size()]
		RealmWorldGen.Biome.DESERT, RealmWorldGen.Biome.SAVANNA, RealmWorldGen.Biome.BADLANDS:
			var arid_pool: Array[String] = ["desert_fox", "golden_deer", "sand_grouse"]
			return arid_pool[rng.randi() % arid_pool.size()]
		RealmWorldGen.Biome.VOLCANIC_ASH:
			var volc_pool: Array[String] = ["ember_boar", "raven_grouse", "slime_magma"]
			return volc_pool[rng.randi() % volc_pool.size()]
		RealmWorldGen.Biome.ASH_SWAMP:
			var ash_pool: Array[String] = ["ember_boar", "raven_grouse", "slime_magma", "boar", "fox"]
			return ash_pool[rng.randi() % ash_pool.size()]
		RealmWorldGen.Biome.BLIGHT:
			if rng.randf() < 0.04:
				return "apex_alpha"
			var blight_pool: Array[String] = ["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape", "slime3", "slime_void"]
			return blight_pool[rng.randi() % blight_pool.size()]
		_:
			return WILD_SPECIES[rng.randi() % WILD_SPECIES.size()]


func _apply_wildlife_stats(a: Dictionary, sp: String) -> void:
	a["species"] = sp
	a["npc_idx"] = -1
	if sp == "apex_alpha":
		a["hp"] = 180.0
		a["dmg"] = 18.0
		a["speed"] = 34.0
	elif sp == "armored_ape":
		a["hp"] = 56.0
		a["dmg"] = 10.0
		a["speed"] = 26.0
	elif sp == "stalker_jaguar":
		a["hp"] = 38.0
		a["dmg"] = 8.5
		a["speed"] = 46.0
	elif sp == "acid_spitter":
		a["hp"] = 32.0
		a["dmg"] = 7.5
		a["speed"] = 28.0
	elif sp == "spore_boar" or sp == "ember_boar":
		a["hp"] = 34.0
		a["dmg"] = 6.5
		a["speed"] = 32.0
	elif sp.begins_with("slime"):
		var heavy: bool = (sp == "slime3" or sp == "slime_magma" or sp == "slime_void")
		a["hp"] = 32.0 if heavy else 26.0
		a["dmg"] = 6.5 if heavy else 4.5
		a["speed"] = 26.0
	elif sp == "boar":
		a["hp"] = 28.0
		a["dmg"] = 4.5
		a["speed"] = 30.0
	elif sp == "deer" or sp == "golden_deer" or sp == "white_elk":
		a["hp"] = 24.0
		a["dmg"] = 1.5
		a["speed"] = 42.0
	elif sp == "fox" or sp == "arctic_fox" or sp == "desert_fox":
		a["hp"] = 20.0
		a["dmg"] = 3.0
		a["speed"] = 44.0
	elif sp == "hare" or sp == "snow_hare":
		a["hp"] = 14.0
		a["dmg"] = 1.0
		a["speed"] = 46.0
	else:
		# grouse, sand_grouse, raven_grouse
		a["hp"] = 12.0
		a["dmg"] = 1.0
		a["speed"] = 38.0
	a["max_hp"] = a["hp"]


func _spawn_wildlife() -> void:
	if agents.size() >= _max_agents_for_size():
		return
	var margin: int = maxi(8, int(round(12.0 * _size_scale())))
	for _i in range(64):
		var tx: int = rng.randi_range(margin, world.map_w - margin - 1)
		var ty: int = rng.randi_range(margin, world.map_h - margin - 1)
		var ti: int = ty * world.map_w + tx
		if world.is_land(tx, ty) and world.is_walkable(tx, ty) and world.owner_grid[ti] == -1:
			var bm: int = world.biomes[ti]
			var sp: String = _pick_biome_wildlife_species(bm)
			var a: Dictionary = _spawn_agent(-1, -1, -1, "wildlife", world.tile_to_world(tx, ty), false, false)
			if not a.is_empty():
				_apply_wildlife_stats(a, sp)
			return


# --- Simulation Tick & High-Speed 8x Engine ---

func step(dt: float) -> void:
	step_fast(dt, false)


func step_budgeted(dt: float, speed_mult: float = 1.0, fixed_dt: float = 0.1) -> int:
	var t0_usec: int = Time.get_ticks_usec()
	var clamped_dt: float = minf(maxf(dt, 0.0), 0.05)
	if speed_mult <= 0.0 or clamped_dt <= 0.0:
		if border_dirty or _border_slice_active:
			_step_border_rebuild_slice(24)
		last_substeps = 0
		last_sim_ms = float(Time.get_ticks_usec() - t0_usec) * 0.001
		return 0
	var cap_steps: int = maxi(1, max_substeps_per_frame)
	_sim_frame_accum = minf(_sim_frame_accum + clamped_dt * speed_mult, fixed_dt * float(cap_steps))
	var is_fast: bool = speed_mult >= 4.0
	var steps_done: int = 0
	var deadline_usec: int = t0_usec + int(max_sim_ms_per_frame * 1000.0)
	_agent_slice_deadline_usec = deadline_usec
	while _sim_frame_accum >= fixed_dt and steps_done < cap_steps:
		_sim_frame_accum -= fixed_dt
		_step_fast_internal(fixed_dt, is_fast)
		steps_done += 1
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0_usec) * 0.001
		if _agent_slice_in_progress or (steps_done >= 1 and elapsed_ms >= max_sim_ms_per_frame):
			# Break the 8x spiral of death: discard runaway backlog when over CPU budget.
			if _sim_frame_accum > fixed_dt * 2.0:
				_sim_frame_accum = fixed_dt * 2.0
			break
	_agent_slice_deadline_usec = 0
	if border_dirty or _border_slice_active:
		var rem_ms: float = max_sim_ms_per_frame - float(Time.get_ticks_usec() - t0_usec) * 0.001
		if rem_ms >= 0.5:
			_border_starve_frames = 0
			var slice_rows: int = 48 if rem_ms >= 2.0 else 24
			_step_border_rebuild_slice(slice_rows)
		else:
			_border_starve_frames += 1
			if _border_starve_frames >= 8:
				_border_starve_frames = 0
				_step_border_rebuild_slice(8)
	last_substeps = steps_done
	last_sim_ms = float(Time.get_ticks_usec() - t0_usec) * 0.001
	return steps_done


func get_sim_alpha(fixed_dt: float = 0.1) -> float:
	return clampf(_sim_frame_accum / maxf(fixed_dt, 0.001), 0.0, 1.0)


func get_kingdom_politics(kid: int) -> Dictionary:
	var k: Dictionary = get_kingdom(kid)
	if k.is_empty():
		return {
			"doctrine_id": "iron_bulwark",
			"doctrine_name": "Iron Bulwark",
			"doctrine_summary": _Doctrine.get_doctrine_summary("iron_bulwark"),
			"stability": 50.0,
			"loyalty": 50.0,
			"sovereign_name": "None",
			"sovereign_id": -1,
			"hero_count": 0,
			"captain_count": 0,
			"soldier_count": 0,
			"citizen_count": 0,
			"council_mood": "Steady",
		}
	weather_creed.ensure_kingdom_defaults(k)
	var doc_id: String = str(k.get("doctrine_id", "iron_bulwark"))
	var doc_name: String = str(k.get("doctrine_name", "Iron Bulwark"))
	var sov_id: int = int(k.get("sovereign_id", -1))
	var sov_name: String = str(k.get("leader", "Sovereign"))
	var hero_cnt: int = 0
	var cap_cnt: int = 0
	var sol_cnt: int = 0
	var cit_cnt: int = 0
	for a: Dictionary in agents:
		if int(a["kingdom_id"]) != kid or float(a["hp"]) <= 0.0:
			continue
		var r: String = str(a["role"])
		if r == "king":
			sov_id = int(a["id"])
			sov_name = str(a.get("name", sov_name))
		elif bool(a.get("is_hero", false)) or r == "hero":
			hero_cnt += 1
		elif bool(a.get("is_captain", false)) or r == "captain":
			cap_cnt += 1
		elif r == "soldier":
			sol_cnt += 1
		elif r == "citizen" or r == "builder":
			cit_cnt += 1
	return {
		"doctrine_id": doc_id,
		"doctrine_name": doc_name,
		"doctrine_summary": _Doctrine.get_doctrine_summary(doc_id),
		"stability": float(k.get("stability", 72.0)),
		"loyalty": float(k.get("loyalty", 78.0)),
		"sovereign_name": sov_name,
		"sovereign_id": sov_id,
		"hero_count": hero_cnt,
		"captain_count": cap_cnt,
		"soldier_count": sol_cnt,
		"citizen_count": cit_cnt,
		"council_mood": str(k.get("council_mood", "Steady")),
	}


func get_war_front_pos(kid_a: int, kid_b: int) -> Vector2:
	# 1) Prefer any besieged city belonging to either belligerent
	for c: Dictionary in cities:
		var ckid: int = int(c["kingdom_id"])
		if (ckid == kid_a or ckid == kid_b) and bool(c.get("under_siege", false)):
			var ct: Vector2i = c["tile"] as Vector2i
			return world.tile_to_world(ct.x, ct.y)
	# 2) Active combat cluster between the two kingdoms
	for a: Dictionary in agents:
		if float(a["hp"]) <= 0.0:
			continue
		var akid: int = int(a["kingdom_id"])
		if akid != kid_a and akid != kid_b:
			continue
		var tid: int = int(a.get("combat_target_id", -1))
		if tid >= 0:
			var foe: Dictionary = get_agent_by_id(tid)
			if not foe.is_empty():
				var fkid: int = int(foe["kingdom_id"])
				if (akid == kid_a and fkid == kid_b) or (akid == kid_b and fkid == kid_a):
					return ((a["pos"] as Vector2) + (foe["pos"] as Vector2)) * 0.5
	# 3) Closest city pair midpoint (border front), falling back to capital midpoint
	var best_d2: float = 1e20
	var best_mid: Vector2 = Vector2(-1.0, -1.0)
	for ca: Dictionary in cities:
		if int(ca["kingdom_id"]) != kid_a:
			continue
		var pa: Vector2 = world.tile_to_world((ca["tile"] as Vector2i).x, (ca["tile"] as Vector2i).y)
		for cb: Dictionary in cities:
			if int(cb["kingdom_id"]) != kid_b:
				continue
			var pb: Vector2 = world.tile_to_world((cb["tile"] as Vector2i).x, (cb["tile"] as Vector2i).y)
			var d2: float = pa.distance_squared_to(pb)
			if d2 < best_d2:
				best_d2 = d2
				best_mid = (pa + pb) * 0.5
	if best_mid.x >= 0.0:
		return best_mid
	var cap_a: Vector2 = capital_pos_map.get(kid_a, _world_center()) as Vector2
	var cap_b: Vector2 = capital_pos_map.get(kid_b, _world_center()) as Vector2
	return (cap_a + cap_b) * 0.5


func get_swimming_agent_count() -> int:
	var cnt: int = 0
	for a: Dictionary in agents:
		if int(a.get("hp", 0)) > 0 and str(a.get("anim_state", "")) == "swim":
			cnt += 1
	return cnt


func step_fast(dt: float, is_fast: bool) -> void:
	var t0_usec: int = Time.get_ticks_usec()
	_step_fast_internal(dt, is_fast)
	last_sim_ms = float(Time.get_ticks_usec() - t0_usec) * 0.001


func _step_fast_internal(dt: float, is_fast: bool) -> void:
	_rr_parity = 1 - _rr_parity
	_tick_parity += 1
	_sim_tick_counter += 1
	total_sim_time += dt
	season_time += dt
	if season_time >= 2.8:
		season_time -= 2.8
		month += 1
		hud_dirty = true
		if month > 12:
			month = 1
			year += 1
			_on_new_year()
	weather_creed.tick_weather(self, dt)
	if (_sim_tick_counter & 3) == 0:
		weather_creed.tick_ruins(self, dt * 4.0)

	if _siege_fx_cooldown > 0.0:
		_siege_fx_cooldown = maxf(0.0, _siege_fx_cooldown - dt)
	if _road_prune_cooldown > 0.0:
		_road_prune_cooldown = maxf(0.0, _road_prune_cooldown - dt)

	for c: Dictionary in cities:
		var st: float = float(c.get("siege_timer", 0.0))
		if st > 0.0:
			st = maxf(0.0, st - dt)
			c["siege_timer"] = st
			c["under_siege"] = (st > 0.0)
		elif bool(c.get("under_siege", false)):
			c["under_siege"] = false
		var sf: float = float(c.get("siege_flash", 0.0))
		if sf > 0.0:
			c["siege_flash"] = maxf(0.0, sf - dt * 1.4)
		var gcd: float = float(c.get("garrison_cd", 0.0))
		if gcd > 0.0:
			c["garrison_cd"] = maxf(0.0, gcd - dt)
		var mcd: float = float(c.get("muster_cd", 0.0))
		if mcd > 0.0:
			c["muster_cd"] = maxf(0.0, mcd - dt)

	# Stagger heavy systems across tick buckets so economy, diplomacy, and road pruning never spike on the same tick!
	var did_heavy_tick: bool = false
	_economy_timer += dt
	if _economy_timer >= 1.25:
		_economy_timer = 0.0
		_tick_cities_and_expansion()
		_check_landmarks()
		did_heavy_tick = true

	_diplomacy_timer += dt
	if _diplomacy_timer >= 3.2 and not did_heavy_tick:
		_diplomacy_timer = 0.0
		_tick_diplomacy()
		did_heavy_tick = true

	if _road_prune_pending and _road_prune_cooldown <= 0.0 and not did_heavy_tick:
		_road_prune_pending = false
		prune_orphan_roads()
		atlas_dirty = true
		did_heavy_tick = true

	_caravan_timer -= dt
	if _caravan_timer <= 0.0:
		_caravan_timer = 4.2
		_try_spawn_caravan()

	_event_timer -= dt
	if _event_timer <= 0.0:
		_event_timer = rng.randf_range(16.0, 26.0)
		_trigger_random_world_event()

	_wildlife_timer += dt
	if _wildlife_timer >= 4.5:
		_wildlife_timer = 0.0
		var wild_cap: int = maxi(36, int(round(76.0 * _size_scale())))
		var wild_count: int = 0
		for a: Dictionary in agents:
			if str(a["role"]) == "wildlife":
				wild_count += 1
		if wild_count < wild_cap:
			_spawn_wildlife()

	_tick_agents(dt, is_fast)
	_tick_caravans(dt)
	if _naval_fx_cooldown > 0.0:
		_naval_fx_cooldown = maxf(0.0, _naval_fx_cooldown - dt)
	_ship_spawn_timer -= dt
	if _ship_spawn_timer <= 0.0:
		_ship_spawn_timer = 6.5
		_try_spawn_ship_auto()
	_tick_ships(dt)
	_tick_ghosts(dt)
	_tick_birds(dt)
	_tick_cats(dt)
	_tick_dogs(dt)
	_tick_projectiles(dt)
	_tick_tornadoes(dt)


func rebuild_border_if_dirty() -> void:
	if border_dirty or _border_slice_active:
		_step_border_rebuild_slice(32)


func _on_new_year() -> void:
	var wonders_claimed: int = 0
	for lm: Dictionary in world.landmarks:
		if bool(lm.get("is_wonder", false)) and int(lm.get("owner", -1)) >= 0:
			wonders_claimed += 1
	if year >= 75 or total_deaths >= 320:
		era_name = "Age of Cataclysm"
	elif year >= 48 or wonders_claimed >= 3:
		era_name = "Age of Legends"
	elif year >= 28 or total_deaths >= 120:
		era_name = "Age of Blood & Iron"
	elif year >= 14:
		era_name = "Age of Empires"
	elif cities.size() >= 18:
		era_name = "Age of Expansion"
	else:
		era_name = "Age of Dawn"

	# Age characters
	for a: Dictionary in agents:
		a["age"] = int(a.get("age", 20)) + 1

	# Count down active truce cooldowns
	var expired_tr: Array[String] = []
	for tk in truce_years.keys():
		var left: int = int(truce_years[tk]) - 1
		if left <= 0:
			expired_tr.append(str(tk))
		else:
			truce_years[tk] = left
	for ek: String in expired_tr:
		truce_years.erase(ek)

	# Dynasty aging, succession, stability, loyalty & war exhaustion across living empires!
	for k: Dictionary in kingdoms:
		if not bool(k["alive"]):
			continue
		weather_creed.ensure_kingdom_defaults(k)
		var kid: int = int(k["id"])
		var race: int = int(k["race"])
		k["ruler_reign"] = int(k.get("ruler_reign", 0)) + 1
		k["ruler_age"] = int(k.get("ruler_age", 30)) + 1
		var at_war_cnt: int = 0
		for wk in active_wars.keys():
			var wd: Dictionary = active_wars[wk] as Dictionary
			if int(wd.get("a", -1)) == kid or int(wd.get("b", -1)) == kid:
				at_war_cnt += 1
		var exh: float = float(k.get("war_exhaustion", 0.0))
		exh = clampf(exh + (float(at_war_cnt) * 6.5 if at_war_cnt > 0 else -8.0), 0.0, 100.0)
		k["war_exhaustion"] = exh
		var doc_id_y: String = str(k.get("doctrine_id", "iron_bulwark"))
		var doc_mods_y: Dictionary = _Doctrine.get_doctrine(doc_id_y).get("world_mods", {}) as Dictionary
		var doc_stab_tick: float = float(doc_mods_y.get("stability_bonus", 0.0)) * 0.18
		var stab: float = float(k.get("stability", 78.0))
		var food_ok: float = 2.0 if float(k["food"]) > 30.0 else -6.0
		var war_pen: float = -float(at_war_cnt) * 2.6 - exh * 0.04
		var sov_alive: bool = int(k.get("sovereign_id", -1)) >= 0 and not get_agent_by_id(int(k.get("sovereign_id", -1))).is_empty()
		var sov_bonus: float = 1.0 if sov_alive else -3.0
		stab = clampf(stab + food_ok + war_pen + doc_stab_tick + sov_bonus + (1.5 if at_war_cnt == 0 else 0.0), 5.0, 100.0)
		k["stability"] = stab
		var loy: float = float(k.get("loyalty", 78.0))
		var loy_target: float = clampf(stab * 0.72 + (24.0 if at_war_cnt == 0 else 10.0) + (6.0 if sov_alive else -10.0), 10.0, 100.0)
		loy = clampf(lerpf(loy, loy_target, 0.25), 5.0, 100.0)
		k["loyalty"] = loy
		if stab >= 75.0:
			k["council_mood"] = "Unified"
		elif stab >= 48.0:
			k["council_mood"] = "Steady"
		elif stab >= 26.0:
			k["council_mood"] = "Restless"
		else:
			k["council_mood"] = "Fractured"
		# Noble Succession Crisis / Rebellion or Council Reform if stability < 22 and >= 3 cities
		if stab < 22.0:
			var k_cities: Array[Dictionary] = []
			for kc: Dictionary in cities:
				if int(kc["kingdom_id"]) == kid:
					k_cities.append(kc)
			if k_cities.size() >= 3:
				var rebel_c: Dictionary = {}
				for kc2: Dictionary in k_cities:
					if not bool(kc2.get("is_capital", false)):
						rebel_c = kc2
						break
				if not rebel_c.is_empty() and kingdoms.size() < _max_kingdoms_for_size():
					var rct: Vector2i = rebel_c["tile"] as Vector2i
					var rwp: Vector2 = world.tile_to_world(rct.x, rct.y)
					var rcol := Color(rng.randf_range(0.32, 0.96), rng.randf_range(0.32, 0.96), rng.randf_range(0.32, 0.96))
					var rk_reb: Dictionary = _create_kingdom("House " + str(rebel_c["name"]), race, rcol)
					var nkid_r: int = int(rk_reb["id"])
					rebel_c["kingdom_id"] = nkid_r
					rebel_c["is_capital"] = true
					rebel_c["spec"] = "Capital"
					rk_reb["capital_id"] = int(rebel_c["id"])
					capital_pos_map[nkid_r] = rwp
					_claim_rebel_territory(rebel_c, kid, nkid_r)
					_spawn_sovereign_for_kingdom(rk_reb, rwp, int(rebel_c["id"]))
					set_relation(nkid_r, kid, Relation.WAR)
					k["stability"] = 52.0
					k["loyalty"] = 58.0
					k["council_mood"] = "Steady"
					_log("Y%d: Succession Crisis! %s seceded from %s!" % [year, str(rebel_c["name"]), str(k["name"])], rcol, rwp, "flame")
					sound_cue.emit("alert")
				else:
					k["stability"] = 50.0
					k["loyalty"] = 60.0
					k["council_mood"] = "Steady"
					k["temperament"] = RULER_TEMPERAMENTS[rng.randi() % RULER_TEMPERAMENTS.size()]
					var kp_ref: Vector2 = capital_pos_map.get(kid, _world_center()) as Vector2
					_log("Y%d: Council Reform steadied %s under %s." % [year, str(k["name"]), str(k["leader"])], k["color"] as Color, kp_ref, "scroll")
		# Ruler succession for mortal races (syncs with physical Sovereign agent!)
		if race != Race.ASHVEIL and int(k["ruler_age"]) >= rng.randi_range(68, 88):
			var old_r: String = str(k["leader"])
			var new_r: String = _roll_agent_name(race, "hero", kid * 31 + year)
			k["leader"] = new_r
			k["ruler_age"] = rng.randi_range(20, 34)
			k["ruler_reign"] = 0
			k["temperament"] = RULER_TEMPERAMENTS[rng.randi() % RULER_TEMPERAMENTS.size()]
			k["stability"] = clampf(float(k["stability"]) - 6.0, 10.0, 100.0)
			var cur_sov: Dictionary = get_agent_by_id(int(k.get("sovereign_id", -1)))
			if not cur_sov.is_empty():
				cur_sov["name"] = new_r
				cur_sov["age"] = int(k["ruler_age"])
				cur_sov["hp"] = cur_sov["max_hp"]
			var kp: Vector2 = capital_pos_map.get(kid, _world_center()) as Vector2
			_log("Y%d: %s succeeded %s (%s, %s)." % [year, new_r, old_r, str(k["dynasty"]), str(k["temperament"])], k["color"] as Color, kp, "crown")

	# Decrement active volcanic fertility windows (2-year +35% farm/food boom after eruptions)
	var expired_fert: Array[String] = []
	for fk_var in fertility_years.keys():
		var fk: String = str(fk_var)
		var f_left: int = int(fertility_years[fk_var]) - 1
		if f_left <= 0:
			expired_fert.append(fk)
		else:
			fertility_years[fk_var] = f_left
	for efk: String in expired_fert:
		fertility_years.erase(efk)

	# Rare ambient volcano tremor (10%/yr) & major eruption fertility arc (4%/yr)
	var volcs: Array = _get_volcanoes()
	if not volcs.is_empty():
		var v_roll: float = rng.randf()
		if v_roll < 0.04:
			var pick_e: Variant = volcs[rng.randi() % volcs.size()]
			if pick_e is Vector2i:
				var et: Vector2i = pick_e as Vector2i
				var ewp: Vector2 = world.tile_to_world(et.x, et.y)
				fertility_years["%d_%d" % [et.x, et.y]] = 2
				visual_fx_cue.emit("volcano_ember", ewp, Color(1.0, 0.40, 0.10))
				world_event_fx.emit("eruption", ewp, Color(1.0, 0.46, 0.14))
				sound_cue.emit("quake")
				_log("Y%d: Eruption! Volcanic ash enriches nearby farms (+35%% crops for 2 yrs)!" % year, Color(1.0, 0.52, 0.18), ewp, "ember")
		elif v_roll < 0.14:
			var pick_v: Variant = volcs[rng.randi() % volcs.size()]
			if pick_v is Vector2i:
				var vt: Vector2i = pick_v as Vector2i
				var vwp: Vector2 = world.tile_to_world(vt.x, vt.y)
				visual_fx_cue.emit("volcano_ember", vwp, Color(1.0, 0.48, 0.16))
				var nearest_c_name: String = ""
				var nearest_d2: float = 36.0 * 36.0
				for c: Dictionary in cities:
					var ct: Vector2i = c["tile"] as Vector2i
					var d2_v: float = Vector2(vt).distance_squared_to(Vector2(ct))
					if d2_v <= nearest_d2:
						nearest_d2 = d2_v
						nearest_c_name = str(c["name"])
				if not nearest_c_name.is_empty():
					_log("Y%d: Volcanic tremors rattled %s as embers drifted skyward." % [year, nearest_c_name], Color(1.0, 0.56, 0.22), vwp, "ember")

	_check_world_milestones()
	_recount_wars()
	hud_dirty = true
	diplo_dirty = true
	# Clean automatic background save every 5 in-game years!
	if year > 1 and (year % 5) == 0 and not is_generating:
		auto_save_requested.emit()


func _check_landmarks() -> void:
	var mw: int = world.map_w
	for lm: Dictionary in world.landmarks:
		if not bool(lm.get("is_wonder", false)):
			continue
		var lt: Vector2i = lm["tile"]
		if not world.in_bounds(lt.x, lt.y):
			continue
		var owner_now: int = world.owner_grid[lt.y * mw + lt.x]
		var prev_owner: int = int(lm.get("owner", -1))
		if owner_now >= 0 and owner_now != prev_owner:
			lm["owner"] = owner_now
			var k: Dictionary = get_kingdom(owner_now)
			if not k.is_empty():
				var bonus: String = str(lm.get("bonus", ""))
				if bonus == "Tech":
					k["tech"] = mini(3, int(k["tech"]) + 1)
				elif bonus == "Hero":
					_spawn_agent(owner_now, int(k["capital_id"]), int(k["race"]), "hero", world.tile_to_world(lt.x, lt.y), true, false)
				elif bonus == "Gold":
					k["gold"] = float(k["gold"]) + 120.0
				elif bonus == "Food":
					k["food"] = float(k["food"]) + 120.0
				_log("Y%d: %s claimed %s (+%s)!" % [year, str(k["name"]), str(lm["name"]), bonus], k["color"] as Color, world.tile_to_world(lt.x, lt.y), "magic")
				sound_cue.emit("upgrade")


func _tick_cities_and_expansion() -> void:
	_road_astar_budget_tick = MAX_ROAD_ASTAR_PER_TICK
	var city_count: int = cities.size()
	var pending_new_cities: Array[Dictionary] = []

	for i in range(city_count):
		var c: Dictionary = cities[i]
		var kid: int = int(c["kingdom_id"])
		var k: Dictionary = get_kingdom(kid)
		if k.is_empty() or not bool(k["alive"]):
			continue
		var race: int = int(k["race"])
		var cp: Vector2i = c["tile"]

		var spec: String = str(c.get("spec", "Settlement"))
		var era_mods_c: Dictionary = weather_creed.get_era_modifiers(era_name)
		var season_mult: float = _get_season_farm_mult()
		var farm_info: Dictionary = _get_city_farm_bonus(int(c["id"]), cp)
		var food_mult: float = season_mult * float(farm_info["crop_factor"]) * float(era_mods_c.get("farm_mult", 1.0)) * weather_creed.get_weather_farm_mult()
		var is_summer: bool = (month >= 4 and month <= 6)
		var gold_mult: float = (1.25 if (is_summer or spec == "Market") else (1.18 if spec == "Port" else 1.0)) * float(era_mods_c.get("trade_mult", 1.0)) * float(era_mods_c.get("tax_mult", 1.0))
		k["food"] = clampf(float(k["food"]) + (3.6 + float(c["tier"]) * 1.6) * food_mult * (1.22 if spec == "Port" else 1.0), 0.0, 99999.0)
		k["wood"] = clampf(float(k["wood"]) + 2.8 + float(c["tier"]) * 1.2, 0.0, 99999.0)
		k["stone"] = clampf(float(k["stone"]) + (1.4 + float(c["tier"]) * 0.8) * (1.40 if spec == "Foundry" else 1.0), 0.0, 99999.0)
		k["gold"] = clampf(float(k["gold"]) + (2.0 + float(c["tier"]) * 1.3) * gold_mult, 0.0, 99999.0)
		# Sanctuary cities gently heal garrison/wounded allies; Foundries speed up tech!
		if spec == "Sanctuary" and rng.randf() < 0.25:
			_heal_units_and_cities(world.tile_to_world(cp.x, cp.y), 76.0, 10.0, 8.0)
		if spec == "Foundry" and int(k["tech"]) < 3 and float(k["stone"]) > 120.0 and rng.randf() < 0.04:
			k["tech"] = mini(3, int(k["tech"]) + 1)
			k["stone"] = float(k["stone"]) - 60.0
			_log("Y%d: %s forged Tech %s!" % [year, str(k["name"]), TECH_ROMAN[int(k["tech"])]], k["color"] as Color, world.tile_to_world(cp.x, cp.y), "magic")
		# Low stability can organically trigger a local civil breakaway!
		if float(k.get("stability", 75.0)) < 28.0 and not bool(c["is_capital"]) and kingdoms.size() < _max_kingdoms_for_size() and rng.randf() < 0.06:
			var rcol := Color(rng.randf_range(0.35, 1.0), rng.randf_range(0.35, 1.0), rng.randf_range(0.35, 1.0))
			var rk_s: Dictionary = _create_kingdom("Free " + str(c["name"]), race, rcol)
			var nkid: int = int(rk_s["id"])
			c["kingdom_id"] = nkid
			c["is_capital"] = true
			c["spec"] = "Capital"
			rk_s["capital_id"] = int(c["id"])
			var rwp_s: Vector2 = world.tile_to_world(cp.x, cp.y)
			capital_pos_map[nkid] = rwp_s
			_claim_rebel_territory(c, kid, nkid)
			set_relation(nkid, kid, Relation.WAR)
			k["stability"] = 58.0
			hud_dirty = true
			diplo_dirty = true
			minimap_dirty = true
			_log("Y%d: Unrest! %s declared independence!" % [year, str(c["name"])], rcol, rwp_s, "flame")
			continue

		if race == Race.BLIGHT and rng.randf() < 0.22:
			var bx: int = cp.x + rng.randi_range(-int(c["radius"]) - 2, int(c["radius"]) + 2)
			var by: int = cp.y + rng.randi_range(-int(c["radius"]) - 2, int(c["radius"]) + 2)
			if _is_passable_land(bx, by):
				var b_idx: int = by * world.map_w + bx
				if world.road_grid[b_idx] == 0 and world.prop_grid[b_idx] == 0 and not _has_nearby_blight_prop(bx, by) and _is_tile_clear_of_buildings(bx, by, 4.0):
					world.prop_grid[b_idx] = rng.randi_range(33, 42)
					if rng.randf() < 0.35:
						visual_fx_cue.emit("spore", world.tile_to_world(bx, by), Color(0.54, 0.94, 0.24))

		if float(k["food"]) >= 12.0:
			# v15.3.1 slow-burn growth curve with carrying-capacity drag (food/farms, tier, biome, war, legacy soft cap)
			var c_tier_g: int = int(c.get("tier", 0))
			var c_pop_g: int = int(c.get("pop", 1))
			var food_cap_drag: float = clampf(float(farm_info["crop_factor"]) * (1.0 if float(k["food"]) >= 45.0 else 0.72), 0.35, 1.30)
			var tier_drag: float = 1.0 / (1.0 + float(c_tier_g) * 0.24)
			var c_biome: int = world.get_biome(cp.x, cp.y)
			var biome_drag: float = 0.74 if (c_biome == RealmWorldGen.Biome.TUNDRA or c_biome == RealmWorldGen.Biome.SNOW_PEAK or c_biome == RealmWorldGen.Biome.DESERT or c_biome == RealmWorldGen.Biome.BADLANDS) else (0.80 if race == Race.BLIGHT else 1.0)
			var war_cnt_k: int = 0
			for wk_g in active_wars.keys():
				var wd_g: Dictionary = active_wars[wk_g] as Dictionary
				if int(wd_g.get("a", -1)) == kid or int(wd_g.get("b", -1)) == kid:
					war_cnt_k += 1
			var war_drag: float = 0.58 if war_cnt_k > 0 else 1.0
			var plague_drag: float = 0.45 if bool(c.get("plagued", false)) else 1.0
			var soft_cap_drag: float = 1.0
			if c_pop_g >= 180:
				soft_cap_drag = 0.08
			elif c_pop_g >= 110:
				soft_cap_drag = 0.28
			elif c_pop_g >= 72:
				soft_cap_drag = 0.55
			var g_step: float = float(era_mods_c.get("growth", 1.0)) * food_cap_drag * tier_drag * biome_drag * war_drag * plague_drag * soft_cap_drag
			c["grow_timer"] = float(c["grow_timer"]) + g_step
			if float(c["grow_timer"]) >= 9.6:
				c["grow_timer"] = 0.0
				var pop_gain: int = 2 if (c_pop_g < 24 and war_cnt_k == 0 and float(k["food"]) >= 85.0 and rng.randf() < 0.22) else 1
				c["pop"] = clampi(c_pop_g + pop_gain, 1, 9999)
				var new_tier: int = clampi(int(c["pop"]) / 14, 0, CITY_TIERS.size() - 1)
				if new_tier > int(c["tier"]):
					c["tier"] = new_tier
					c["max_hp"] = 140.0 + float(new_tier) * 85.0
					c["hp"] = c["max_hp"]
					c["radius"] = mini(44, 14 + new_tier * 6)
					_claim_disk(kid, cp.x, cp.y, int(c["radius"]))
					if new_tier >= 2 and cats.size() < MAX_CATS and race != Race.BLIGHT:
						var cwp: Vector2 = world.tile_to_world(cp.x, cp.y)
						cats.append({"pos": cwp + Vector2(18, 14), "city_id": int(c["id"]), "target": cwp, "id": cats.size()})
					if new_tier >= 1 and dogs.size() < MAX_DOGS and race != Race.BLIGHT:
						_spawn_city_dog(c)
					if new_tier >= 2:
						if new_tier >= 3 and int(k["tech"]) < 3:
							k["tech"] = mini(3, int(k["tech"]) + 1)
						hud_dirty = true
						minimap_dirty = true
						_log("Y%d: %s grew into a %s (%s)!" % [year, str(c["name"]), CITY_TIERS[new_tier], str(k["name"])], k["color"] as Color, world.tile_to_world(cp.x, cp.y), "crown")
						sound_cue.emit("upgrade")
				var doc_id_sp: String = str(k.get("doctrine_id", "iron_bulwark"))
				var doc_hmult: float = float(_Doctrine.get_doctrine(doc_id_sp).get("world_mods", {}).get("hero_chance_mult", 1.0))
				var role: String = "soldier" if rng.randf() < 0.45 else ("builder" if rng.randf() < 0.16 else "citizen")
				var off := Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-24.0, 24.0))
				var roll_hero: bool = (role == "soldier" and int(c["tier"]) >= 2 and rng.randf() < clampf(0.055 * doc_hmult, 0.02, 0.18))
				var roll_cap: bool = (not roll_hero and role == "soldier" and rng.randf() < clampf(0.16 * doc_hmult, 0.10, 0.34))
				if roll_hero:
					role = "hero"
				_spawn_agent(kid, int(c["id"]), race, role, world.tile_to_world(cp.x, cp.y) + off, roll_hero, roll_cap)

		c["expand_timer"] = float(c["expand_timer"]) + 1.0
		if float(c["expand_timer"]) >= 2.2:
			c["expand_timer"] = 0.0
			var rad: int = int(c["radius"])
			var tx: int = cp.x + rng.randi_range(-rad, rad)
			var ty: int = cp.y + rng.randi_range(-rad, rad)
			if world.in_bounds(tx, ty):
				if world.is_land(tx, ty):
					var idx: int = ty * world.map_w + tx
					if world.owner_grid[idx] == -1:
						world.owner_grid[idx] = kid
						border_dirty = true
						minimap_dirty = true
				elif world.get_biome(tx, ty) == RealmWorldGen.Biome.RIVER and rng.randf() < 0.42:
					world.try_build_bridge(tx, ty, _race_bridge_style(race))
			# Coherent Ring 1 / Ring 2 / Ring 3 urban district building growth!
			if float(k["wood"]) >= 16.0 and rng.randf() < 0.46:
				var site_d: Dictionary = _pick_district_building_site(c, race)
				if not site_d.is_empty():
					var bt_new: Vector2i = site_d["tile"] as Vector2i
					var d_cat: String = str(site_d.get("cat", "residential"))
					if _place_city_building(c, bt_new, false, d_cat):
						k["wood"] = float(k["wood"]) - 14.0
						if _road_astar_budget_tick > 0 and (_agent_slice_deadline_usec <= 0 or Time.get_ticks_usec() < _agent_slice_deadline_usec - 2500):
							_road_astar_budget_tick -= 1
							var r_anchor: Vector2i = _find_nearest_road_tile(bt_new, 18)
							if r_anchor.x < 0 or r_anchor == bt_new:
								r_anchor = cp
							_pave_road_line(r_anchor, bt_new, _race_road_kind(race), _race_bridge_style(race))

		var max_c_now: int = _max_cities_for_size()
		var pop_req: int = 28 if world.map_w <= 400 else (24 if world.map_w <= 544 else 20)
		var found_p: float = 0.045 if world.map_w <= 400 else (0.060 if world.map_w <= 544 else 0.075)
		if (cities.size() + pending_new_cities.size()) < max_c_now and int(c["pop"]) >= pop_req and float(k["wood"]) >= 45.0 and rng.randf() < found_p:
			var sc: Vector2i = _find_new_city_site(cp, pending_new_cities)
			if sc.x >= 0:
				k["wood"] = float(k["wood"]) - 40.0
				pending_new_cities.append({"kid": kid, "origin": cp, "tile": sc})

	for req: Dictionary in pending_new_cities:
		if cities.size() >= _max_cities_for_size():
			break
		var rkid: int = int(req["kid"])
		var rk: Dictionary = get_kingdom(rkid)
		if rk.is_empty() or not bool(rk["alive"]):
			continue
		var st_tile: Vector2i = req["tile"] as Vector2i
		var r_race: int = int(rk["race"])
		var nc: Dictionary = _create_city(rkid, st_tile, false)
		if nc.is_empty():
			continue
		if _road_astar_budget_tick > 0:
			_road_astar_budget_tick -= 1
			_pave_road_line(req["origin"] as Vector2i, st_tile, _race_road_kind(r_race), _race_bridge_style(r_race))
		if _road_astar_budget_tick > 0:
			_road_astar_budget_tick -= 1
			_connect_city_highways(nc, 1)
		if r_race != Race.BLIGHT:
			_spawn_farm_cluster(rkid, int(nc["id"]), st_tile)
			if dogs.size() < MAX_DOGS:
				_spawn_city_dog(nc)
		_log("Y%d: %s founded %s!" % [year, str(rk["name"]), str(nc["name"])], rk["color"] as Color, world.tile_to_world(st_tile.x, st_tile.y), "gold")
		sound_cue.emit("build")

	_check_world_milestones()


func _find_new_city_site(origin: Vector2i, pending: Array[Dictionary]) -> Vector2i:
	var sc: float = _size_scale()
	var margin: int = maxi(14, int(round(20.0 * sc)))
	var d_min: float = maxf(46.0, 74.0 * sc)
	var d_max: float = maxf(82.0, 134.0 * sc)
	var min_clear: float = maxf(44.0, 68.0 * sc)
	for _i in range(52):
		var ang: float = rng.randf() * TAU
		var d: float = rng.randf_range(d_min, d_max)
		var x: int = clampi(int(round(float(origin.x) + cos(ang) * d)), margin, world.map_w - margin - 1)
		var y: int = clampi(int(round(float(origin.y) + sin(ang) * d)), margin, world.map_h - margin - 1)
		if not world.is_land(x, y):
			continue
		if not _is_tile_clear_of_features(x, y, 14.0, 12.0, 4.0):
			continue
		var clear: bool = true
		for ec: Dictionary in cities:
			if Vector2(ec["tile"]).distance_to(Vector2(x, y)) < min_clear:
				clear = false
				break
		if clear:
			for pc: Dictionary in pending:
				if Vector2(pc["tile"] as Vector2i).distance_to(Vector2(x, y)) < min_clear:
					clear = false
					break
		if clear:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func _is_tile_road_or_bridge(tx: int, ty: int) -> bool:
	if not world.in_bounds(tx, ty):
		return false
	var idx: int = ty * world.map_w + tx
	if world.bridge_walk[idx] == 1:
		return true
	var rk: int = world.road_grid[idx]
	return rk >= 1 and rk <= 5


func _find_nearest_road_tile(origin: Vector2i, max_r: int = 18) -> Vector2i:
	var mw: int = world.map_w
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var tx: int = origin.x + dx
				var ty: int = origin.y + dy
				if world.in_bounds(tx, ty):
					var rk: int = world.road_grid[ty * mw + tx]
					if rk >= 1 and rk <= 5:
						return Vector2i(tx, ty)
	return Vector2i(-1, -1)


func _connect_city_highways(c: Dictionary, max_links: int = 2) -> void:
	if c.is_empty():
		return
	var cid: int = int(c["id"])
	var kid: int = int(c["kingdom_id"])
	var k: Dictionary = get_kingdom(kid)
	var race: int = int(k.get("race", Race.HUMANS))
	var ta: Vector2i = c["tile"] as Vector2i
	var max_d: float = maxf(96.0, 144.0 * _size_scale())
	var max_d2: float = max_d * max_d
	var cands: Array[Dictionary] = []
	for oc: Dictionary in cities:
		if int(oc["id"]) == cid:
			continue
		var okid: int = int(oc["kingdom_id"])
		var rel: int = get_relation(kid, okid)
		if okid != kid and rel != Relation.TRADE and rel != Relation.ALLIANCE:
			continue
		var d2: float = Vector2(ta).distance_squared_to(Vector2(oc["tile"] as Vector2i))
		if d2 >= 4.0 and d2 <= max_d2:
			cands.append({"tile": oc["tile"] as Vector2i, "d2": d2})
	cands.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["d2"]) < float(y["d2"]))
	var linked: int = 0
	for cand: Dictionary in cands:
		if linked >= max_links:
			break
		if _pave_road_line(ta, cand["tile"] as Vector2i, _race_road_kind(race), _race_bridge_style(race)):
			linked += 1


func _road_pair_key(a: Vector2i, b: Vector2i) -> String:
	var ax: int = a.x / 2
	var ay: int = a.y / 2
	var bx: int = b.x / 2
	var by: int = b.y / 2
	if ax < bx or (ax == bx and ay < by):
		return "%d_%d_%d_%d" % [ax, ay, bx, by]
	return "%d_%d_%d_%d" % [bx, by, ax, ay]


func _heap_clear() -> void:
	_astar_hf.clear()
	_astar_hn.clear()


func _heap_push(f: float, node_id: int) -> void:
	var idx: int = _astar_hf.size()
	_astar_hf.append(f)
	_astar_hn.append(node_id)
	while idx > 0:
		var par: int = (idx - 1) >> 1
		if _astar_hf[idx] < _astar_hf[par]:
			var tf: float = _astar_hf[idx]
			var tn: int = _astar_hn[idx]
			_astar_hf[idx] = _astar_hf[par]
			_astar_hn[idx] = _astar_hn[par]
			_astar_hf[par] = tf
			_astar_hn[par] = tn
			idx = par
		else:
			break


func _heap_pop() -> int:
	var top: int = _astar_hn[0]
	var last_i: int = _astar_hf.size() - 1
	if last_i <= 0:
		_astar_hf.clear()
		_astar_hn.clear()
		return top
	_astar_hf[0] = _astar_hf[last_i]
	_astar_hn[0] = _astar_hn[last_i]
	_astar_hf.resize(last_i)
	_astar_hn.resize(last_i)
	var idx: int = 0
	var n: int = last_i
	while true:
		var l: int = (idx << 1) + 1
		var r: int = l + 1
		var sm: int = idx
		if l < n and _astar_hf[l] < _astar_hf[sm]:
			sm = l
		if r < n and _astar_hf[r] < _astar_hf[sm]:
			sm = r
		if sm == idx:
			break
		var tf: float = _astar_hf[idx]
		var tn: int = _astar_hn[idx]
		_astar_hf[idx] = _astar_hf[sm]
		_astar_hn[idx] = _astar_hn[sm]
		_astar_hf[sm] = tf
		_astar_hn[sm] = tn
		idx = sm
	return top


func _road_tile_cost(tx: int, ty: int) -> float:
	if not world.in_bounds(tx, ty):
		return -1.0
	var idx: int = ty * world.map_w + tx
	if world.bridge_walk[idx] == 1:
		return 0.58
	var bm: int = world.biomes[idx]
	if bm == RealmWorldGen.Biome.DEEP_OCEAN or bm == RealmWorldGen.Biome.SHALLOW_WATER or bm == RealmWorldGen.Biome.MOUNTAIN or bm == RealmWorldGen.Biome.SNOW_PEAK or bm == RealmWorldGen.Biome.VOLCANO_LAVA:
		return -1.0
	var rk: int = world.road_grid[idx]
	if rk >= 1 and rk <= 5:
		return 0.58
	if bm == RealmWorldGen.Biome.RIVER:
		return 2.6
	if bm == RealmWorldGen.Biome.HIGHLAND or bm == RealmWorldGen.Biome.BADLANDS:
		return 1.4
	return 1.0


func _pave_road_line(a: Vector2i, b: Vector2i, road_kind: int = 5, bridge_style: String = "wood") -> bool:
	var cheb: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	var max_cheb: int = maxi(100, int(round(160.0 * _size_scale())))
	if cheb < 2 or cheb > max_cheb or road_paths.size() >= MAX_ROAD_PATHS:
		return false
	if not world.in_bounds(a.x, a.y) or not world.in_bounds(b.x, b.y):
		return false
	if _road_tile_cost(a.x, a.y) < 0.0 or _road_tile_cost(b.x, b.y) < 0.0:
		return false
	var rkey: String = _road_pair_key(a, b)
	if _road_keys.has(rkey):
		return false

	# Bounded 8-directional A* (octile heuristic, binary min-heap, hard cap 1600 expansions!)
	var sz: int = world.map_w
	var start_id: int = a.y * sz + a.x
	var goal_id: int = b.y * sz + b.x
	_heap_clear()
	var g_score: Dictionary = {start_id: 0.0}
	var parent: Dictionary = {}
	var closed: Dictionary = {}
	var h0_dx: int = absi(b.x - a.x)
	var h0_dy: int = absi(b.y - a.y)
	var h0: float = (float(maxi(h0_dx, h0_dy)) + 0.41421356 * float(mini(h0_dx, h0_dy))) * 0.85
	_heap_push(h0, start_id)

	var found: bool = false
	var expansions: int = 0
	const MAX_EXPANSIONS: int = 1600

	while not _astar_hn.is_empty() and expansions < MAX_EXPANSIONS:
		var cur_id: int = _heap_pop()
		if closed.has(cur_id):
			continue
		if cur_id == goal_id:
			found = true
			break
		closed[cur_id] = true
		expansions += 1
		var cx: int = cur_id % sz
		var cy: int = cur_id / sz
		var cur_g: float = float(g_score[cur_id])

		for oy in range(-1, 2):
			for ox in range(-1, 2):
				if ox == 0 and oy == 0:
					continue
				var nx: int = cx + ox
				var ny: int = cy + oy
				var nid: int = ny * sz + nx
				if closed.has(nid):
					continue
				var tcost: float = _road_tile_cost(nx, ny)
				if tcost < 0.0:
					continue
				# Prevent diagonal corner cutting through cliffs/lava/ocean
				var is_diag: bool = (ox != 0 and oy != 0)
				if is_diag and _road_tile_cost(cx + ox, cy) < 0.0 and _road_tile_cost(cx, cy + oy) < 0.0:
					continue
				var step_cost: float = tcost * (1.41421356 if is_diag else 1.0)
				var tent_g: float = cur_g + step_cost
				if not g_score.has(nid) or tent_g < float(g_score[nid]):
					g_score[nid] = tent_g
					parent[nid] = cur_id
					var hdx: int = absi(b.x - nx)
					var hdy: int = absi(b.y - ny)
					var h: float = (float(maxi(hdx, hdy)) + 0.41421356 * float(mini(hdx, hdy))) * 0.85
					_heap_push(tent_g + h, nid)

	# No path = no road! Zero circles, zero dead-end ocean stubs!
	if not found:
		return false

	# Reconstruct tile chain a -> b (bounded against corrupt parent chains)
	var path_tiles: Array[Vector2i] = []
	var walk_id: int = goal_id
	while walk_id != start_id and path_tiles.size() < MAX_EXPANSIONS + 4:
		path_tiles.append(Vector2i(walk_id % sz, walk_id / sz))
		if not parent.has(walk_id):
			return false
		walk_id = int(parent[walk_id])
	if walk_id != start_id:
		return false
	path_tiles.append(a)
	path_tiles.reverse()
	if path_tiles.size() < 2:
		return false

	# Validate simplified curved polyline BEFORE mutating road_grid or bridges
	var raw_pts: Array[Vector2] = []
	for pt_t: Vector2i in path_tiles:
		if world.in_bounds(pt_t.x, pt_t.y):
			raw_pts.append(world.tile_to_world(pt_t.x, pt_t.y))
	if raw_pts.size() < 2:
		return false
	var simplified: Array[Vector2] = _simplify_path_dp(raw_pts, 4.5)
	if simplified.size() < 2:
		return false
	var smooth_pts: PackedVector2Array = _subdivide_centripetal_catmull_rom(simplified, 3)
	if smooth_pts.size() < 2 or smooth_pts[0].distance_squared_to(smooth_pts[smooth_pts.size() - 1]) < 16.0:
		return false

	# Commit road_grid underneath for walkability & river bridges (skip painting ribbon over unbridged rivers!)
	var unbridged_river: bool = false
	for pt_t2: Vector2i in path_tiles:
		if not world.in_bounds(pt_t2.x, pt_t2.y):
			continue
		if world.is_water(pt_t2.x, pt_t2.y):
			if world.get_biome(pt_t2.x, pt_t2.y) == RealmWorldGen.Biome.RIVER:
				if world.bridge_walk[pt_t2.y * sz + pt_t2.x] == 0:
					if not world.try_build_bridge(pt_t2.x, pt_t2.y, bridge_style):
						unbridged_river = true
		elif _is_passable_land(pt_t2.x, pt_t2.y) and world.road_grid[pt_t2.y * sz + pt_t2.x] == 0:
			world.set_tile_road(pt_t2.x, pt_t2.y, road_kind)
	if unbridged_river:
		return false

	road_paths.append({
		"points": smooth_pts,
		"race_kind": road_kind,
		"a_tile": a,
		"b_tile": b,
	})
	_road_keys[rkey] = true
	road_version += 1
	return true


func _point_to_seg_dist_sq(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len2: float = ab.length_squared()
	if len2 < 0.0001:
		return p.distance_squared_to(a)
	var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_squared_to(a + ab * t)


func _simplify_path_dp(pts: Array[Vector2], epsilon: float) -> Array[Vector2]:
	var n: int = pts.size()
	if n <= 2:
		return pts
	var keep := PackedByteArray()
	keep.resize(n)
	keep[0] = 1
	keep[n - 1] = 1
	var eps2: float = epsilon * epsilon
	var stack: Array[Vector2i] = [Vector2i(0, n - 1)]
	while not stack.is_empty():
		var seg: Vector2i = stack.pop_back() as Vector2i
		var s_i: int = seg.x
		var e_i: int = seg.y
		var max_d2: float = -1.0
		var max_idx: int = s_i
		for k in range(s_i + 1, e_i):
			var d2: float = _point_to_seg_dist_sq(pts[k], pts[s_i], pts[e_i])
			if d2 > max_d2:
				max_d2 = d2
				max_idx = k
		if max_d2 > eps2 and max_idx > s_i and max_idx < e_i:
			keep[max_idx] = 1
			stack.append(Vector2i(s_i, max_idx))
			stack.append(Vector2i(max_idx, e_i))
	var out: Array[Vector2] = []
	for i in range(n):
		if keep[i] == 1:
			if out.is_empty() or out[out.size() - 1].distance_squared_to(pts[i]) >= 4.0:
				out.append(pts[i])
	if out.size() >= 1 and out[out.size() - 1].distance_squared_to(pts[n - 1]) > 0.25:
		out.append(pts[n - 1])
	return out


func _centripetal_cr_point(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, u: float) -> Vector2:
	var t0: float = 0.0
	var t1: float = t0 + maxf(sqrt(maxf(p0.distance_to(p1), 0.0)), 0.01)
	var t2: float = t1 + maxf(sqrt(maxf(p1.distance_to(p2), 0.0)), 0.01)
	var t3: float = t2 + maxf(sqrt(maxf(p2.distance_to(p3), 0.0)), 0.01)
	var t: float = lerpf(t1, t2, u)
	var a1: Vector2 = ((t1 - t) / (t1 - t0)) * p0 + ((t - t0) / (t1 - t0)) * p1
	var a2: Vector2 = ((t2 - t) / (t2 - t1)) * p1 + ((t - t1) / (t2 - t1)) * p2
	var a3: Vector2 = ((t3 - t) / (t3 - t2)) * p2 + ((t - t2) / (t3 - t2)) * p3
	var b1: Vector2 = ((t2 - t) / (t2 - t0)) * a1 + ((t - t0) / (t2 - t0)) * a2
	var b2: Vector2 = ((t3 - t) / (t3 - t1)) * a2 + ((t - t1) / (t3 - t1)) * a3
	return ((t2 - t) / (t2 - t1)) * b1 + ((t - t1) / (t2 - t1)) * b2


func _subdivide_centripetal_catmull_rom(ctrl: Array[Vector2], segs_per_span: int = 3) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n: int = ctrl.size()
	if n < 2:
		return out
	var max_w: float = float(world.world_w_px) - 4.0
	var max_h: float = float(world.world_h_px) - 4.0
	if n == 2:
		out.append(Vector2(clampf(ctrl[0].x, 4.0, max_w), clampf(ctrl[0].y, 4.0, max_h)))
		out.append(Vector2(clampf(ctrl[1].x, 4.0, max_w), clampf(ctrl[1].y, 4.0, max_h)))
		return out
	for i in range(n - 1):
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p0: Vector2 = (p1 + (p1 - p2)) if i == 0 else ctrl[i - 1]
		var p3: Vector2 = (p2 + (p2 - p1)) if (i + 2 >= n) else ctrl[i + 2]
		for s in range(segs_per_span):
			var pt: Vector2 = _centripetal_cr_point(p0, p1, p2, p3, float(s) / float(segs_per_span))
			out.append(Vector2(clampf(pt.x, 4.0, max_w), clampf(pt.y, 4.0, max_h)))
	var pend: Vector2 = ctrl[n - 1]
	out.append(Vector2(clampf(pend.x, 4.0, max_w), clampf(pend.y, 4.0, max_h)))
	return out


func _are_road_paths_valid() -> bool:
	if cities.size() >= 2 and road_paths.is_empty():
		return false
	var max_w: float = float(world.world_w_px)
	var max_h: float = float(world.world_h_px)
	for rpv: Dictionary in road_paths:
		var pts_var: Variant = rpv.get("points", PackedVector2Array())
		if not (pts_var is PackedVector2Array):
			return false
		var pts: PackedVector2Array = pts_var as PackedVector2Array
		if pts.size() < 2:
			return false
		if pts.size() >= 6 and pts[0].distance_to(pts[pts.size() - 1]) < 12.0:
			return false
		for i in range(pts.size()):
			var p: Vector2 = pts[i]
			if p.x < 0.0 or p.y < 0.0 or p.x > max_w or p.y > max_h:
				return false
			if i > 0 and p.distance_squared_to(pts[i - 1]) > 64.0 * 64.0:
				return false
	return true


func _is_road_step_traversable(tx: int, ty: int) -> bool:
	return _road_tile_cost(tx, ty) >= 0.0


func _get_season_farm_mult() -> float:
	if month <= 3:
		return 1.05 # Spring
	if month <= 6:
		return 1.25 # Summer
	if month <= 9:
		return 1.40 # Autumn
	return 0.72 # Winter


func _is_city_volcanic_fertile(cp: Vector2i) -> bool:
	if fertility_years.is_empty():
		return false
	var cp_f := Vector2(float(cp.x), float(cp.y))
	for fk_var in fertility_years.keys():
		if int(fertility_years[fk_var]) <= 0:
			continue
		var parts: PackedStringArray = str(fk_var).split("_")
		if parts.size() != 2:
			continue
		var vt := Vector2(float(parts[0].to_int()), float(parts[1].to_int()))
		if cp_f.distance_squared_to(vt) <= 28.0 * 28.0:
			return true
	return false


func _get_city_farm_bonus(cid: int, cp: Vector2i) -> Dictionary:
	var fm_tiles: int = 0
	if farm_meta.has(cid):
		var fm: Dictionary = farm_meta[cid] as Dictionary
		fm_tiles = int(fm.get("tiles", 0))
	var farm_factor: float = 1.0 + clampf(float(fm_tiles) * 0.004, 0.0, 0.35)
	var fertile: bool = _is_city_volcanic_fertile(cp)
	if fertile:
		farm_factor *= 1.35
	return {"tiles": fm_tiles, "crop_factor": farm_factor, "fertile": fertile}


func get_city_metrics(city_id: int) -> Dictionary:
	var c: Dictionary = get_city(city_id)
	if c.is_empty():
		return {"roads": 0, "farms": 0, "trade_routes": 0, "bridges": 0, "crop_bonus": 1.0, "fertile": false, "season_mult": _get_season_farm_mult()}
	var cp: Vector2i = c["tile"] as Vector2i
	var kid: int = int(c["kingdom_id"])
	var rad: int = int(c.get("radius", 14))
	var mw: int = world.map_w
	var mh: int = world.map_h
	var roads_cnt: int = 0
	var farms_cnt: int = 0
	for dy in range(-rad, rad + 1, 2):
		var ty: int = cp.y + dy
		if ty < 0 or ty >= mh:
			continue
		var row: int = ty * mw
		for dx in range(-rad, rad + 1, 2):
			var tx: int = cp.x + dx
			if tx < 0 or tx >= mw:
				continue
			var rk: int = world.road_grid[row + tx]
			if rk >= 1 and rk <= 5:
				roads_cnt += 1
			elif rk == 6:
				farms_cnt += 1
	var trade_cnt: int = 0
	for cv: Dictionary in caravans:
		if int(cv["kid"]) == kid or int(cv["dest_kid"]) == kid:
			trade_cnt += 1
	for ok: Dictionary in kingdoms:
		var okid: int = int(ok["id"])
		if okid != kid and bool(ok["alive"]):
			var r_k: int = get_relation(kid, okid)
			if r_k == Relation.TRADE or r_k == Relation.ALLIANCE:
				trade_cnt += 1
	var bridge_cnt: int = 0
	var br_max_d2: float = float((rad + 12) * (rad + 12))
	var cp_f := Vector2(float(cp.x), float(cp.y))
	for br: Dictionary in world.bridges:
		var bt: Vector2i = br.get("tile", Vector2i.ZERO) as Vector2i
		if cp_f.distance_squared_to(Vector2(bt)) <= br_max_d2:
			bridge_cnt += 1
	var fm_info: Dictionary = _get_city_farm_bonus(city_id, cp)
	var s_mult: float = _get_season_farm_mult()
	var total_farms: int = maxi(int(fm_info["tiles"]), farms_cnt * 4)
	return {
		"roads": roads_cnt,
		"farms": total_farms,
		"trade_routes": trade_cnt,
		"bridges": bridge_cnt,
		"crop_bonus": snappedf(s_mult * float(fm_info["crop_factor"]), 0.01),
		"fertile": bool(fm_info["fertile"]),
		"season_mult": s_mult,
	}


func _unlock_milestone(mid: String, title: String, detail: String, pos: Vector2) -> void:
	if milestones_unlocked.has(mid):
		return
	milestones_unlocked[mid] = {"title": title, "year": year, "detail": detail}
	milestone_unlocked.emit(mid, title, detail)
	_log("Y%d: Milestone — %s! (%s)" % [year, title, detail], Color(1.0, 0.88, 0.38), pos, "crown")
	sound_cue.emit("upgrade")


func get_milestone_progress() -> Dictionary:
	const TOTAL_MS: int = 9
	var unlocked_cnt: int = 0
	var all_ids: Array[String] = [
		"first_great_city", "road_builder", "trade_network",
		"century_survived", "peacekeeper", "mythic_legend",
		"apex_slain", "festival_host", "volcano_watcher",
	]
	for mid: String in all_ids:
		if milestones_unlocked.has(mid):
			unlocked_cnt += 1
	var next_label: String = "All Milestones Complete!"
	if not milestones_unlocked.has("road_builder"):
		next_label = "Road Builder (%d/15)" % mini(road_paths.size(), 15)
	elif not milestones_unlocked.has("festival_host"):
		next_label = "Festival Host (Throw a Feast)"
	elif not milestones_unlocked.has("trade_network"):
		var tp: int = 0
		for rk_m in relations.keys():
			var rv_m: int = int(relations[rk_m])
			if (rv_m == Relation.TRADE or rv_m == Relation.ALLIANCE) and _is_rel_pair_alive(rk_m):
				tp += 1
		next_label = "Trade Network (%d/6)" % mini(maxi(caravans.size(), tp), 6)
	elif not milestones_unlocked.has("volcano_watcher"):
		next_label = "Volcano Watcher (Trigger Eruption)"
	elif not milestones_unlocked.has("first_great_city"):
		var best_pop: int = 0
		for c_m: Dictionary in cities:
			best_pop = maxi(best_pop, int(c_m.get("pop", 0)))
		next_label = "First Great City (Pop %d/56)" % mini(best_pop, 56)
	elif not milestones_unlocked.has("peacekeeper"):
		var al_m: int = 0
		for ak_m in relations.keys():
			if int(relations[ak_m]) == Relation.ALLIANCE and _is_rel_pair_alive(ak_m):
				al_m += 1
		next_label = "Peacekeeper (%d/3)" % mini(al_m, 3)
	elif not milestones_unlocked.has("mythic_legend"):
		var best_k: int = 0
		for a_m: Dictionary in agents:
			best_k = maxi(best_k, int(a_m.get("kills", 0)))
		next_label = "Mythic Legend (%d/10)" % mini(best_k, 10)
	elif not milestones_unlocked.has("apex_slain"):
		next_label = "Apex Slain (Defeat Apex Alpha)"
	elif not milestones_unlocked.has("century_survived"):
		next_label = "Century Survived (Y%d/100)" % mini(year, 100)
	return {"unlocked": unlocked_cnt, "total": TOTAL_MS, "next_label": next_label}


func _check_world_milestones() -> void:
	if not milestones_unlocked.has("first_great_city"):
		for c: Dictionary in cities:
			if int(c.get("tier", 0)) >= 4 or int(c.get("pop", 0)) >= 56:
				var ct: Vector2i = c["tile"] as Vector2i
				_unlock_milestone("first_great_city", "First Great City", "%s reached Citadel status!" % str(c["name"]), world.tile_to_world(ct.x, ct.y))
				break
	if not milestones_unlocked.has("road_builder") and road_paths.size() >= 15:
		_unlock_milestone("road_builder", "Road Builder", "%d curved highways span the continent!" % road_paths.size(), _world_center())
	if not milestones_unlocked.has("trade_network"):
		var trade_pairs: int = 0
		for rk_var in relations.keys():
			var rv: int = int(relations[rk_var])
			if (rv == Relation.TRADE or rv == Relation.ALLIANCE) and _is_rel_pair_alive(rk_var):
				trade_pairs += 1
		if caravans.size() >= 6 or trade_pairs >= 6:
			_unlock_milestone("trade_network", "Trade Network", "Thriving merchant routes link the realms!", _world_center())
	if not milestones_unlocked.has("century_survived") and year >= 100:
		_unlock_milestone("century_survived", "Century Survived", "A hundred years of living history!", _world_center())
	if not milestones_unlocked.has("peacekeeper"):
		var alliances: int = 0
		for ak_var in relations.keys():
			if int(relations[ak_var]) == Relation.ALLIANCE and _is_rel_pair_alive(ak_var):
				alliances += 1
		if alliances >= 3:
			_unlock_milestone("peacekeeper", "Peacekeeper", "%d grand alliances endure!" % alliances, _world_center())
	if not milestones_unlocked.has("mythic_legend"):
		for a: Dictionary in agents:
			if float(a["hp"]) > 0.0 and int(a.get("kills", 0)) >= 10:
				_unlock_milestone("mythic_legend", "Mythic Legend", "%s claimed 10+ foes!" % str(a.get("name", "Champion")), a["pos"] as Vector2)
				break


func _bias_caravan_toward_road(pos: Vector2, base_dir: Vector2) -> Vector2:
	var ct: Vector2i = world.world_to_tile(pos)
	var mw: int = world.map_w
	var mh: int = world.map_h
	var best_dot: float = 0.25
	var best_vec := Vector2.ZERO
	for dy in range(-3, 4):
		var ny: int = ct.y + dy
		if ny < 0 or ny >= mh:
			continue
		var row: int = ny * mw
		for dx in range(-3, 4):
			if dx == 0 and dy == 0:
				continue
			var nx: int = ct.x + dx
			if nx < 0 or nx >= mw:
				continue
			var rk: int = world.road_grid[row + nx]
			if (rk >= 1 and rk <= 5) or world.bridge_walk[row + nx] == 1:
				var rv := Vector2(float(dx), float(dy)).normalized()
				var dp: float = rv.dot(base_dir)
				if dp > best_dot:
					best_dot = dp
					best_vec = rv
	if best_vec != Vector2.ZERO:
		return (base_dir * 0.65 + best_vec * 0.35).normalized()
	return base_dir


func _try_spawn_caravan() -> void:
	if caravans.size() >= MAX_CARAVANS or cities.size() < 2:
		return
	var ca: Dictionary = cities[rng.randi() % cities.size()]
	var cb: Dictionary = cities[rng.randi() % cities.size()]
	var ka: int = int(ca["kingdom_id"])
	var kb: int = int(cb["kingdom_id"])
	if int(ca["id"]) == int(cb["id"]):
		return
	var rel: int = get_relation(ka, kb)
	if ka != kb and rel != Relation.TRADE and rel != Relation.ALLIANCE:
		return
	var pa: Vector2 = world.tile_to_world((ca["tile"] as Vector2i).x, (ca["tile"] as Vector2i).y)
	var pb: Vector2 = world.tile_to_world((cb["tile"] as Vector2i).x, (cb["tile"] as Vector2i).y)
	var dist: float = pa.distance_to(pb)
	var sc_cv: float = _size_scale()
	if dist < maxf(96.0, 144.0 * sc_cv) or dist > maxf(1080.0, 2160.0 * sc_cv):
		return
	# Sample 7 points along route to decide boat vs cart accurately (Bug #12)
	var water_hits: int = 0
	for s in range(1, 8):
		var pt: Vector2 = pa.lerp(pb, float(s) / 8.0)
		var st_t: Vector2i = world.world_to_tile(pt)
		if world.is_water(st_t.x, st_t.y):
			water_hits += 1
	var mid_t: Vector2i = world.world_to_tile((pa + pb) * 0.5)
	var is_boat: bool = (water_hits >= 4) or (water_hits >= 3 and world.is_navigable_ocean(mid_t.x, mid_t.y))
	var spawn_pos: Vector2 = pa
	var dest_pos: Vector2 = pb
	if is_boat:
		var cw_a: Dictionary = _find_coastal_city_water(ca, -1)
		if cw_a.is_empty():
			is_boat = false
		else:
			var cw_b: Dictionary = _find_coastal_city_water(cb, int(cw_a["water_region"]))
			if cw_b.is_empty():
				is_boat = false
			else:
				spawn_pos = cw_a["pos"] as Vector2
				dest_pos = cw_b["pos"] as Vector2
	var k: Dictionary = get_kingdom(ka)
	var cid_cv: int = _next_caravan_id
	_next_caravan_id += 1
	caravans.append({
		"id": cid_cv,
		"age": 0.0,
		"pos": spawn_pos,
		"prev_pos": spawn_pos,
		"dest": dest_pos,
		"dest_kid": kb,
		"kid": ka,
		"kind": "boat" if is_boat else "cart",
		"color": k["color"] as Color if not k.is_empty() else Color.GOLD,
		"speed": 46.0 if is_boat else 32.0,
		"facing": (dest_pos - spawn_pos).normalized(),
	})


func get_land_region(tx: int, ty: int) -> int:
	if world == null:
		return -1
	return world.get_land_region(tx, ty)


func get_water_region(tx: int, ty: int) -> int:
	if world == null:
		return -1
	return world.get_water_region(tx, ty)


func get_shore_mask(tx: int, ty: int) -> int:
	if world == null:
		return 0
	return world.get_shore_mask(tx, ty)


func is_tile_water(tx: int, ty: int) -> bool:
	if world == null:
		return false
	return world.is_water(tx, ty)


func is_open_water(tx: int, ty: int) -> bool:
	if world == null:
		return false
	return world.is_open_water(tx, ty)


func _load_ships_from_dict(d: Dictionary, need_rescale: bool, world_scale_x: float, world_scale_y: float = -1.0) -> void:
	ships.clear()
	_ship_name_used.clear()
	_next_ship_id = maxi(0, int(d.get("next_ship_id", 0)))
	if not d.has("ships") or not (d["ships"] is Array):
		return
	var max_wx: float = float(world.world_w_px) - 8.0
	var max_wy: float = float(world.world_h_px) - 8.0
	var sc_x: float = world_scale_x if need_rescale else 1.0
	var sc_y: float = (world_scale_y if world_scale_y > 0.0 else world_scale_x) if need_rescale else 1.0
	for sv in (d["ships"] as Array):
		if ships.size() >= MAX_SHIPS_TOTAL:
			break
		if not (sv is Dictionary):
			continue
		var sd: Dictionary = (sv as Dictionary).duplicate(true)
		if not (sd.get("pos", null) is Vector2):
			continue
		for skey: String in ["pos", "prev_pos", "dest"]:
			if sd.has(skey) and sd[skey] is Vector2:
				var raw_sp: Vector2 = sd[skey] as Vector2
				if not (is_finite(raw_sp.x) and is_finite(raw_sp.y)):
					sd[skey] = Vector2(max_wx * 0.5, max_wy * 0.5)
				else:
					var sp_n := Vector2(raw_sp.x * sc_x, raw_sp.y * sc_y)
					sd[skey] = Vector2(clampf(sp_n.x, 8.0, max_wx), clampf(sp_n.y, 8.0, max_wy))
		var st_i: Vector2i = world.world_to_tile(sd["pos"] as Vector2)
		if not world.is_water(st_i.x, st_i.y):
			var rescue: Vector2 = _find_nearest_water_pos(sd["pos"] as Vector2, 12)
			if rescue.x < 0.0:
				continue
			sd["pos"] = rescue
			sd["prev_pos"] = rescue
		var sname: String = str(sd.get("name", ""))
		if not sname.is_empty():
			_ship_name_used[sname] = true
		_next_ship_id = maxi(_next_ship_id, int(sd.get("id", 0)) + 1)
		ships.append(sd)


func clear_ships() -> void:
	ships.clear()
	_ship_name_used.clear()


func get_ship_counts() -> Dictionary:
	var mc: int = 0
	var wc: int = 0
	var pc: int = 0
	for s: Dictionary in ships:
		var sr: String = str(s.get("role", "merchant"))
		if sr == "warship":
			wc += 1
		elif sr == "pirate":
			pc += 1
		else:
			mc += 1
	return {"total": ships.size(), "merchant": mc, "warship": wc, "pirate": pc}


func _count_empire_ships(kid: int) -> int:
	var c: int = 0
	for s: Dictionary in ships:
		if int(s.get("kid", -1)) == kid:
			c += 1
	return c


func _find_coastal_city_water(city: Dictionary, required_region: int = -1) -> Dictionary:
	var ct: Vector2i = city.get("tile", Vector2i(-1, -1)) as Vector2i
	if ct.x < 0 or world == null:
		return {}
	for r in range(1, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var tx: int = ct.x + dx
				var ty: int = ct.y + dy
				if not world.in_bounds(tx, ty) or not world.is_navigable_ocean(tx, ty):
					continue
				var wr: int = world.get_water_region(tx, ty)
				if wr < 0:
					continue
				if required_region >= 0 and wr != required_region:
					continue
				if world.get_water_region_size(wr) < MIN_OCEAN_REGION_SIZE:
					continue
				return {"tile": Vector2i(tx, ty), "pos": world.tile_to_world(tx, ty), "water_region": wr}
	return {}


func _find_open_water_spawn() -> Dictionary:
	if world == null:
		return {}
	for _att in range(48):
		var tx: int = rng.randi_range(4, maxi(5, world.map_w - 5))
		var ty: int = rng.randi_range(4, maxi(5, world.map_h - 5))
		if not world.is_water(tx, ty):
			continue
		if not world.is_open_water(tx, ty):
			continue
		var wr: int = world.get_water_region(tx, ty)
		if wr >= 0 and world.get_water_region_size(wr) >= MIN_OCEAN_REGION_SIZE * 2:
			return {"tile": Vector2i(tx, ty), "pos": world.tile_to_world(tx, ty), "water_region": wr}
	return {}


func _try_spawn_ship_auto() -> void:
	if ships.size() >= MAX_SHIPS_TOTAL or world == null:
		return
	var counts: Dictionary = get_ship_counts()
	if year >= PIRATE_MIN_YEAR and int(counts["pirate"]) < MAX_PIRATES and rng.randf() < 0.24:
		try_spawn_ship("pirate", -1)
		if ships.size() >= MAX_SHIPS_TOTAL:
			return
	if cities.is_empty():
		return
	var alive_ks: Array[Dictionary] = []
	for k: Dictionary in kingdoms:
		if bool(k.get("alive", false)):
			alive_ks.append(k)
	if alive_ks.is_empty():
		return
	var pick_k: Dictionary = alive_ks[rng.randi_range(0, alive_ks.size() - 1)]
	var kid: int = int(pick_k.get("id", -1))
	if kid < 0 or _count_empire_ships(kid) >= MAX_SHIPS_PER_EMPIRE:
		return
	var want_war: bool = (int(counts["warship"]) < int(counts["merchant"]) and rng.randf() < 0.58)
	try_spawn_ship("warship" if want_war else "merchant", kid)


func try_spawn_ship(role: String = "merchant", kid: int = -1, force_pos: Vector2 = Vector2(-1.0, -1.0)) -> Dictionary:
	if world == null or ships.size() >= MAX_SHIPS_TOTAL:
		return {}
	var r_id: String = role.strip_edges().to_lower()
	if r_id != "merchant" and r_id != "warship" and r_id != "pirate":
		r_id = "merchant"
	if world.water_region_id.size() != world.map_w * world.map_h:
		world.rebuild_region_fields()
	var counts: Dictionary = get_ship_counts()
	if r_id == "pirate":
		if int(counts["pirate"]) >= MAX_PIRATES:
			return {}
		kid = -1
	else:
		if kid < 0:
			for k: Dictionary in kingdoms:
				if bool(k.get("alive", false)):
					kid = int(k.get("id", -1))
					break
		if kid < 0 or _count_empire_ships(kid) >= MAX_SHIPS_PER_EMPIRE:
			return {}

	var spawn_pos: Vector2 = Vector2(-1.0, -1.0)
	var dest_pos: Vector2 = Vector2(-1.0, -1.0)
	var home_cid: int = -1
	var dest_cid: int = -1
	var water_reg: int = -1
	var emp_name: String = ""
	var emp_col: Color = Color(0.84, 0.18, 0.20, 1.0)

	if r_id != "pirate":
		var kd: Dictionary = get_kingdom(kid)
		if kd.is_empty():
			return {}
		emp_name = str(kd.get("name", ""))
		emp_col = kd.get("color", Color.GOLD) as Color

	if force_pos.x >= 0.0 and force_pos.y >= 0.0:
		var ft: Vector2i = world.world_to_tile(force_pos)
		if not world.is_water(ft.x, ft.y):
			var nw: Vector2 = _find_nearest_water_pos(force_pos, 16)
			if nw.x < 0.0:
				return {}
			ft = world.world_to_tile(nw)
		spawn_pos = world.tile_to_world(ft.x, ft.y)
		water_reg = world.get_water_region(ft.x, ft.y)
		dest_pos = spawn_pos + Vector2(64.0, 0.0)
	elif r_id == "pirate":
		var ow: Dictionary = _find_open_water_spawn()
		if ow.is_empty():
			return {}
		spawn_pos = ow["pos"] as Vector2
		water_reg = int(ow["water_region"])
		dest_pos = spawn_pos + Vector2(rng.randf_range(-90.0, 90.0), rng.randf_range(-90.0, 90.0))
	else:
		var home_cities: Array[Dictionary] = []
		for c: Dictionary in cities:
			if int(c.get("kingdom_id", -1)) == kid:
				home_cities.append(c)
		if home_cities.is_empty():
			return {}
		var start_info: Dictionary = {}
		var start_city: Dictionary = {}
		for _h_att in range(mini(home_cities.size(), 6)):
			var cand_c: Dictionary = home_cities[rng.randi_range(0, home_cities.size() - 1)]
			var info: Dictionary = _find_coastal_city_water(cand_c, -1)
			if not info.is_empty():
				start_info = info
				start_city = cand_c
				break
		if start_info.is_empty():
			return {}
		spawn_pos = start_info["pos"] as Vector2
		water_reg = int(start_info["water_region"])
		home_cid = int(start_city.get("id", -1))
		dest_pos = spawn_pos + Vector2(rng.randf_range(-80.0, 80.0), rng.randf_range(-80.0, 80.0))
		if r_id == "merchant" and cities.size() >= 2:
			for _d_att in range(mini(cities.size(), 10)):
				var dc: Dictionary = cities[rng.randi_range(0, cities.size() - 1)]
				if int(dc.get("id", -1)) == home_cid:
					continue
				var dkid: int = int(dc.get("kingdom_id", -1))
				if dkid != kid and get_relation(kid, dkid) == Relation.WAR:
					continue
				var d_info: Dictionary = _find_coastal_city_water(dc, water_reg)
				if not d_info.is_empty():
					dest_pos = d_info["pos"] as Vector2
					dest_cid = int(dc.get("id", -1))
					break

	if spawn_pos.x < 0.0:
		return {}
	var sid: int = _next_ship_id
	_next_ship_id += 1
	var vname: String = NameGenerator.make_vessel_name(r_id, emp_name, sid, _ship_name_used)
	var max_hp: float = 70.0 if r_id == "merchant" else (130.0 if r_id == "warship" else 105.0)
	var spd: float = 36.0 if r_id == "merchant" else (46.0 if r_id == "warship" else 50.0)
	var dvec: Vector2 = dest_pos - spawn_pos
	var facing_v: Vector2 = dvec.normalized() if dvec.length_squared() > 1.0 else Vector2.RIGHT
	var ship: Dictionary = {
		"id": sid,
		"name": vname,
		"role": r_id,
		"kid": kid,
		"color": emp_col,
		"pos": spawn_pos,
		"prev_pos": spawn_pos,
		"dest": dest_pos,
		"dest_cid": dest_cid,
		"home_cid": home_cid,
		"water_region": water_reg,
		"facing": facing_v,
		"speed": spd,
		"hp": max_hp,
		"max_hp": max_hp,
		"atk_cd": rng.randf_range(0.5, 1.4),
		"wake_t": rng.randf_range(0.0, 0.3),
		"age": 0.0,
	}
	ships.append(ship)
	if r_id == "pirate":
		_log("Pirate raider %s spotted in open waters!" % vname, Color(0.92, 0.34, 0.32), spawn_pos, "raid")
	return ship


func _step_ship_move_water_only(pos: Vector2, desired_dir: Vector2, spd: float, dt: float) -> Dictionary:
	# O(1) shore repulsion using precomputed shore_mask cardinal bits — never scans the map!
	var cur_t: Vector2i = world.world_to_tile(pos)
	var sm: int = world.get_shore_mask(cur_t.x, cur_t.y)
	var repel := Vector2.ZERO
	if (sm & RealmWorldGen.SHORE_N) != 0:
		repel.y += 0.42
	if (sm & RealmWorldGen.SHORE_S) != 0:
		repel.y -= 0.42
	if (sm & RealmWorldGen.SHORE_E) != 0:
		repel.x -= 0.42
	if (sm & RealmWorldGen.SHORE_W) != 0:
		repel.x += 0.42
	var dir: Vector2 = (desired_dir + repel)
	if dir.length_squared() < 0.001:
		dir = desired_dir if desired_dir.length_squared() > 0.001 else Vector2.RIGHT
	else:
		dir = dir.normalized()
	var step_d: float = spd * dt
	var angles: Array[float] = [0.0, 0.65, -0.65, 1.35, -1.35, 2.2, -2.2, PI]
	for ang: float in angles:
		var cand_d: Vector2 = dir.rotated(ang)
		var cand_p: Vector2 = Vector2(
			clampf(pos.x + cand_d.x * step_d, 8.0, float(world.world_w_px) - 8.0),
			clampf(pos.y + cand_d.y * step_d, 8.0, float(world.world_h_px) - 8.0)
		)
		var ct: Vector2i = world.world_to_tile(cand_p)
		if not world.is_navigable_ocean(ct.x, ct.y):
			continue
		var mid_t: Vector2i = world.world_to_tile((pos + cand_p) * 0.5)
		if not world.is_navigable_ocean(mid_t.x, mid_t.y):
			continue
		if ct.x != cur_t.x and ct.y != cur_t.y:
			if not (world.is_navigable_ocean(cur_t.x, ct.y) and world.is_navigable_ocean(ct.x, cur_t.y)):
				continue
		return {"pos": cand_p, "dir": cand_d, "moved": true}
	return {"pos": pos, "dir": dir, "moved": false}


func _naval_fire_shot(attacker: Dictionary, target: Dictionary, dt_dmg: float) -> void:
	attacker["atk_cd"] = 1.65 if str(attacker["role"]) == "warship" else 1.85
	target["hp"] = float(target["hp"]) - dt_dmg
	var hit_p: Vector2 = target["pos"] as Vector2
	if _naval_fx_cooldown <= 0.0:
		_naval_fx_cooldown = 0.25
		world_event_fx.emit("naval_hit", hit_p, attacker["color"] as Color)


func _tick_ships(dt: float) -> void:
	if ships.is_empty() or world == null:
		return
	var to_remove: Array[int] = []
	for i in range(ships.size()):
		var s: Dictionary = ships[i]
		if float(s.get("hp", 0.0)) <= 0.0:
			to_remove.append(i)
			continue
		var pos: Vector2 = s["pos"] as Vector2
		s["prev_pos"] = pos
		s["age"] = float(s.get("age", 0.0)) + dt
		s["atk_cd"] = maxf(0.0, float(s.get("atk_cd", 0.0)) - dt)

		# Safety: ensure ship stays strictly in water even after terrain mutations
		var ct: Vector2i = world.world_to_tile(pos)
		if not world.is_water(ct.x, ct.y):
			var rescue: Vector2 = _find_nearest_water_pos(pos, 14)
			if rescue.x < 0.0:
				to_remove.append(i)
				continue
			pos = rescue
			s["pos"] = pos
			s["prev_pos"] = pos
			ct = world.world_to_tile(pos)
		var wr: int = world.get_water_region(ct.x, ct.y)
		s["water_region"] = wr

		var role: String = str(s.get("role", "merchant"))
		var kid: int = int(s.get("kid", -1))
		var dest: Vector2 = s.get("dest", pos) as Vector2
		var spd: float = float(s.get("speed", 36.0))
		var cur_facing: Vector2 = s.get("facing", Vector2.RIGHT) as Vector2

		# Combat target acquisition for warships & pirates inside shared water region
		var target_idx: int = -1
		if role == "warship" or role == "pirate":
			var best_d2: float = 175.0 * 175.0
			for j in range(ships.size()):
				if j == i:
					continue
				var o: Dictionary = ships[j]
				if float(o.get("hp", 0.0)) <= 0.0:
					continue
				if int(o.get("water_region", -2)) != wr:
					continue
				var o_role: String = str(o.get("role", "merchant"))
				var o_kid: int = int(o.get("kid", -1))
				var hostile: bool = false
				if role == "pirate":
					hostile = (o_role != "pirate")
				else:
					hostile = (o_role == "pirate") or (o_kid != kid and o_kid >= 0 and get_relation(kid, o_kid) == Relation.WAR)
				if not hostile:
					continue
				var d2: float = pos.distance_squared_to(o["pos"] as Vector2)
				if d2 < best_d2:
					best_d2 = d2
					target_idx = j

		if target_idx >= 0:
			var tgt: Dictionary = ships[target_idx]
			var tp: Vector2 = tgt["pos"] as Vector2
			var diff_t: Vector2 = tp - pos
			var dist_t: float = diff_t.length()
			var want_d: Vector2 = diff_t.normalized() if dist_t > 1.0 else cur_facing
			if dist_t < 72.0:
				# Orbit broadside lightly
				want_d = Vector2(-want_d.y, want_d.x) * 0.72 + want_d * 0.28
			var mv_c: Dictionary = _step_ship_move_water_only(pos, want_d.normalized(), spd, dt)
			s["pos"] = mv_c["pos"] as Vector2
			s["facing"] = mv_c["dir"] as Vector2
			if dist_t <= 115.0 and float(s["atk_cd"]) <= 0.0:
				var dmg_s: float = 24.0 if role == "warship" else 19.0
				_naval_fire_shot(s, tgt, dmg_s)
				if float(tgt["hp"]) <= 0.0:
					var sunk_name: String = str(tgt.get("name", "Vessel"))
					var atk_name: String = str(s.get("name", "Raider"))
					var sunk_role: String = str(tgt.get("role", "merchant"))
					var sunk_p: Vector2 = tgt["pos"] as Vector2
					world_event_fx.emit("ship_sunk", sunk_p, tgt["color"] as Color)
					if role == "pirate":
						_log("Pirate %s sank %s off the coast!" % [atk_name, sunk_name], Color(0.92, 0.36, 0.30), sunk_p, "sword")
					elif sunk_role == "pirate":
						var pk: Dictionary = get_kingdom(kid)
						if not pk.is_empty():
							pk["gold"] = float(pk.get("gold", 0.0)) + 28.0
						_log("%s sank the pirate %s!" % [atk_name, sunk_name], Color(0.96, 0.80, 0.34), sunk_p, "shield")
					else:
						_log("%s sank enemy vessel %s!" % [atk_name, sunk_name], s["color"] as Color, sunk_p, "sword")
			continue

		# Non-combat navigation
		var diff: Vector2 = dest - pos
		var dist: float = diff.length()
		if role == "merchant":
			var k_home_chk: Dictionary = get_kingdom(kid)
			if k_home_chk.is_empty() or not bool(k_home_chk.get("alive", false)):
				to_remove.append(i)
				continue
			var cur_dest_cid: int = int(s.get("dest_cid", -1))
			var cur_dest_city: Dictionary = get_city(cur_dest_cid)
			var dest_kid_chk: int = int(cur_dest_city.get("kingdom_id", -1)) if not cur_dest_city.is_empty() else -1
			if cur_dest_cid >= 0 and (cur_dest_city.is_empty() or (dest_kid_chk >= 0 and dest_kid_chk != kid and get_relation(kid, dest_kid_chk) == Relation.WAR)):
				var retargeted: bool = false
				for cand_c: Dictionary in cities:
					var cc_id: int = int(cand_c.get("id", -1))
					var cc_kid: int = int(cand_c.get("kingdom_id", -1))
					if cc_id == int(s.get("home_cid", -1)) or (cc_kid >= 0 and cc_kid != kid and get_relation(kid, cc_kid) == Relation.WAR):
						continue
					var cc_info: Dictionary = _find_coastal_city_water(cand_c, wr)
					if not cc_info.is_empty():
						s["dest_cid"] = cc_id
						dest = cc_info["pos"] as Vector2
						s["dest"] = dest
						retargeted = true
						break
				if not retargeted:
					to_remove.append(i)
					continue
			if dist <= 32.0:
				var dc: Dictionary = get_city(int(s.get("dest_cid", -1)))
				var dkid2: int = int(dc.get("kingdom_id", -1)) if not dc.is_empty() else -1
				if dkid2 >= 0 and dkid2 != kid and get_relation(kid, dkid2) == Relation.WAR:
					to_remove.append(i)
					continue
				k_home_chk["gold"] = float(k_home_chk.get("gold", 0.0)) + 22.0
				k_home_chk["food"] = float(k_home_chk.get("food", 0.0)) + 14.0
				if dkid2 >= 0 and dkid2 != kid:
					var kd2: Dictionary = get_kingdom(dkid2)
					if not kd2.is_empty() and bool(kd2.get("alive", false)):
						kd2["gold"] = float(kd2.get("gold", 0.0)) + 14.0
				if float(s["age"]) >= 240.0:
					to_remove.append(i)
					continue
				# Swap route endpoints for looping coastal trade; despawn if return port lost or unreachable
				var old_home: int = int(s.get("home_cid", -1))
				var old_dest: int = int(s.get("dest_cid", -1))
				s["home_cid"] = old_dest
				s["dest_cid"] = old_home
				var next_city: Dictionary = get_city(old_home)
				if next_city.is_empty():
					to_remove.append(i)
					continue
				var n_info: Dictionary = _find_coastal_city_water(next_city, wr)
				if n_info.is_empty():
					to_remove.append(i)
					continue
				dest = n_info["pos"] as Vector2
				s["dest"] = dest
				diff = dest - pos
				dist = diff.length()
		elif role == "pirate":
			# Rare coastal plunder if near undefended settlement sharing this water region
			if float(s["atk_cd"]) <= 0.0:
				for c: Dictionary in cities:
					var cp_w: Vector2 = world.tile_to_world((c["tile"] as Vector2i).x, (c["tile"] as Vector2i).y)
					if pos.distance_squared_to(cp_w) <= 96.0 * 96.0:
						if _find_coastal_city_water(c, wr).is_empty():
							continue
						var ckid: int = int(c.get("kingdom_id", -1))
						var ck: Dictionary = get_kingdom(ckid)
						if not ck.is_empty() and float(ck.get("gold", 0.0)) > 10.0:
							var stolen: float = minf(18.0, float(ck.get("gold", 0.0)))
							ck["gold"] = maxf(0.0, float(ck.get("gold", 0.0)) - stolen)
							s["atk_cd"] = 18.0
							_log("Pirate %s raided %s for %d gold!" % [str(s["name"]), str(c.get("name", "port")), int(stolen)], Color(0.92, 0.36, 0.30), cp_w, "relic")
							world_event_fx.emit("naval_hit", cp_w, Color(0.92, 0.28, 0.24))
							break
			if dist <= 28.0:
				dest = pos + Vector2(rng.randf_range(-180.0, 180.0), rng.randf_range(-180.0, 180.0))
				s["dest"] = dest
				diff = dest - pos
		else:
			# Warship coastal patrol — retarget home port or retire if empire loses all coastal cities
			var w_home_cid: int = int(s.get("home_cid", -1))
			if w_home_cid >= 0 and get_city(w_home_cid).is_empty():
				var found_new_home: bool = false
				for hc_cand: Dictionary in cities:
					if int(hc_cand.get("kingdom_id", -1)) != kid:
						continue
					var hc_new_info: Dictionary = _find_coastal_city_water(hc_cand, wr)
					if not hc_new_info.is_empty():
						s["home_cid"] = int(hc_cand.get("id", -1))
						dest = hc_new_info["pos"] as Vector2
						s["dest"] = dest
						found_new_home = true
						break
				if not found_new_home:
					to_remove.append(i)
					continue
			if dist <= 28.0:
				var home_c: Dictionary = get_city(int(s.get("home_cid", -1)))
				var base_p: Vector2 = pos
				if not home_c.is_empty():
					var hc_info: Dictionary = _find_coastal_city_water(home_c, wr)
					if not hc_info.is_empty():
						base_p = hc_info["pos"] as Vector2
				dest = base_p + Vector2(rng.randf_range(-160.0, 160.0), rng.randf_range(-160.0, 160.0))
				s["dest"] = dest
				diff = dest - pos

		var want_dir: Vector2 = diff.normalized() if diff.length_squared() > 1.0 else cur_facing
		var mv: Dictionary = _step_ship_move_water_only(pos, want_dir, spd, dt)
		s["pos"] = mv["pos"] as Vector2
		s["facing"] = mv["dir"] as Vector2
		if not bool(mv["moved"]):
			s["dest"] = pos + cur_facing.rotated(rng.randf_range(1.2, 2.8)) * 120.0

	if not to_remove.is_empty():
		to_remove.sort()
		for k in range(to_remove.size() - 1, -1, -1):
			var ridx: int = to_remove[k]
			if ridx >= 0 and ridx < ships.size():
				var rm_name: String = str(ships[ridx].get("name", ""))
				_ship_name_used.erase(rm_name)
				ships.remove_at(ridx)


func find_nearest_land_pos(world_pos: Vector2, max_r: int = 16) -> Vector2:
	if world == null:
		return Vector2(-1.0, -1.0)
	var ct: Vector2i = world.world_to_tile(world_pos)
	if world.in_bounds(ct.x, ct.y) and world.is_walkable(ct.x, ct.y):
		return world.tile_to_world(ct.x, ct.y)
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var tx: int = ct.x + dx
				var ty: int = ct.y + dy
				if world.in_bounds(tx, ty) and world.is_walkable(tx, ty):
					return world.tile_to_world(tx, ty)
	return Vector2(-1.0, -1.0)


func recover_stranded_land_agents() -> int:
	if world == null:
		return 0
	var fixed: int = 0
	for a: Dictionary in agents:
		if str(a.get("species", "")) == "swarm":
			continue
		var p: Vector2 = a.get("pos", Vector2.ZERO) as Vector2
		var t: Vector2i = world.world_to_tile(p)
		if not world.is_walkable(t.x, t.y):
			var land_p: Vector2 = find_nearest_land_pos(p, 20)
			if land_p.x >= 0.0:
				a["pos"] = land_p
				a["prev_pos"] = land_p
				a["vel"] = Vector2.ZERO
				fixed += 1
	return fixed


func _find_nearest_water_pos(world_pos: Vector2, max_r: int) -> Vector2:
	var ct: Vector2i = world.world_to_tile(world_pos)
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var tx: int = ct.x + dx
				var ty: int = ct.y + dy
				if world.in_bounds(tx, ty) and world.is_water(tx, ty):
					return world.tile_to_world(tx, ty)
	return Vector2(-1.0, -1.0)


func _tick_caravans(dt: float) -> void:
	for i in range(caravans.size() - 1, -1, -1):
		var cv: Dictionary = caravans[i]
		var age_cv: float = float(cv.get("age", 0.0)) + dt
		cv["age"] = age_cv
		if age_cv >= 180.0:
			caravans.remove_at(i)
			continue
		var pos: Vector2 = cv["pos"]
		var dest: Vector2 = cv["dest"]
		cv["prev_pos"] = pos
		var diff: Vector2 = dest - pos
		if diff.length() <= 24.0:
			var k1: Dictionary = get_kingdom(int(cv.get("kid", -1)))
			var k2: Dictionary = get_kingdom(int(cv.get("dest_kid", -1)))
			if not k1.is_empty():
				k1["gold"] = float(k1.get("gold", 0.0)) + 18.0
			if not k2.is_empty():
				k2["gold"] = float(k2.get("gold", 0.0)) + 14.0
				k2["food"] = float(k2.get("food", 0.0)) + 10.0
			caravans.remove_at(i)
		else:
			var dir: Vector2 = diff.normalized()
			var cur_ct: Vector2i = world.world_to_tile(pos)
			var is_boat: bool = (str(cv.get("kind", "cart")) == "boat")
			if is_boat:
				var spd_b: float = float(cv.get("speed", 46.0))
				var mv_b: Dictionary = _step_ship_move_water_only(pos, dir, spd_b, dt)
				cv["pos"] = mv_b["pos"] as Vector2
				cv["facing"] = mv_b["dir"] as Vector2
				continue
			var on_road_cv: bool = _is_tile_road_or_bridge(cur_ct.x, cur_ct.y)
			var spd: float = float(cv.get("speed", 32.0)) * (1.35 if on_road_cv else 1.0)
			var steer_dir: Vector2 = dir
			if (not is_boat) and diff.length() > 48.0:
				steer_dir = _bias_caravan_toward_road(pos, dir)
			var nxt: Vector2 = pos + steer_dir * spd * dt
			var nt: Vector2i = world.world_to_tile(nxt)
			var ok: bool = world.is_water(nt.x, nt.y) if is_boat else world.is_walkable(nt.x, nt.y)
			if not ok and diff.length() > 72.0:
				var probe: float = maxf(spd * dt * 2.0, float(RealmWorldGen.TILE_PX) * 1.1)
				var t_l := Vector2(-dir.y, dir.x)
				var t_r := Vector2(dir.y, -dir.x)
				var l_t: Vector2i = world.world_to_tile(pos + t_l * probe)
				var r_t: Vector2i = world.world_to_tile(pos + t_r * probe)
				var l_ok: bool = world.is_water(l_t.x, l_t.y) if is_boat else world.is_walkable(l_t.x, l_t.y)
				var r_ok: bool = world.is_water(r_t.x, r_t.y) if is_boat else world.is_walkable(r_t.x, r_t.y)
				if l_ok:
					steer_dir = (t_l * 0.72 + dir * 0.28).normalized()
				elif r_ok:
					steer_dir = (t_r * 0.72 + dir * 0.28).normalized()
			var fpos: Vector2 = pos + steer_dir * spd * dt
			var ft: Vector2i = world.world_to_tile(fpos)
			if is_boat and not world.is_water(ft.x, ft.y):
				# Keep boats strictly inside water tiles; avoid clipping shorelines.
				if diff.length() <= 72.0:
					var k1_b: Dictionary = get_kingdom(int(cv["kid"]))
					var k2_b: Dictionary = get_kingdom(int(cv["dest_kid"]))
					if not k1_b.is_empty():
						k1_b["gold"] = float(k1_b["gold"]) + 18.0
					if not k2_b.is_empty():
						k2_b["gold"] = float(k2_b["gold"]) + 14.0
						k2_b["food"] = float(k2_b["food"]) + 10.0
					caravans.remove_at(i)
					continue
				else:
					var t_l2 := Vector2(-dir.y, dir.x)
					var alt_ok: bool = false
					for cand_d in [t_l2, -t_l2, -dir]:
						var ap: Vector2 = pos + (cand_d as Vector2) * spd * dt
						var at: Vector2i = world.world_to_tile(ap)
						if world.is_water(at.x, at.y):
							fpos = ap
							steer_dir = cand_d as Vector2
							alt_ok = true
							break
					if not alt_ok:
						fpos = pos
			elif (not is_boat) and not world.is_walkable(ft.x, ft.y):
				var t_l3 := Vector2(-dir.y, dir.x)
				var alt_land_ok: bool = false
				for cand_d3 in [t_l3, -t_l3, -dir]:
					var ap3: Vector2 = pos + (cand_d3 as Vector2) * spd * dt
					var at3: Vector2i = world.world_to_tile(ap3)
					if world.is_walkable(at3.x, at3.y):
						fpos = ap3
						steer_dir = cand_d3 as Vector2
						alt_land_ok = true
						break
				if not alt_land_ok:
					fpos = pos
			cv["pos"] = Vector2(
				clampf(fpos.x, 8.0, float(world.world_w_px) - 8.0),
				clampf(fpos.y, 8.0, float(world.world_h_px) - 8.0)
			)
			cv["facing"] = steer_dir


func _tick_ghosts(dt: float) -> void:
	while ghosts.size() > MAX_GHOSTS:
		ghosts.pop_front()
	for i in range(ghosts.size() - 1, -1, -1):
		var g: Dictionary = ghosts[i]
		g["age"] = float(g["age"]) + dt
		g["alt"] = float(g.get("alt", 0.0)) + 16.0 * dt
		if float(g["age"]) >= float(g["ttl"]):
			ghosts.remove_at(i)


func _tick_birds(dt: float) -> void:
	var max_w: float = float(world.world_w_px)
	var max_h: float = float(world.world_h_px)
	for b: Dictionary in birds:
		var vel: Vector2 = b["vel"]
		var p: Vector2 = (b["pos"] as Vector2) + vel * dt
		if p.x < 24.0 or p.x > max_w - 24.0:
			vel.x = -vel.x
			p.x = clampf(p.x, 28.0, max_w - 28.0)
		if p.y < 24.0 or p.y > max_h - 24.0:
			vel.y = -vel.y
			p.y = clampf(p.y, 28.0, max_h - 28.0)
		b["pos"] = p
		b["vel"] = vel


func _tick_cats(dt: float) -> void:
	var max_w: float = float(world.world_w_px) - 8.0
	var max_h: float = float(world.world_h_px) - 8.0
	for ct: Dictionary in cats:
		var p: Vector2 = ct["pos"]
		var tgt: Vector2 = ct["target"]
		var diff: Vector2 = tgt - p
		var dist: float = diff.length()
		if dist < 6.0:
			var hc: Dictionary = get_city(int(ct["city_id"]))
			if not hc.is_empty():
				var t: Vector2i = hc["tile"]
				var raw_t: Vector2 = world.tile_to_world(t.x, t.y) + Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-42.0, 42.0))
				ct["target"] = Vector2(clampf(raw_t.x, 8.0, max_w), clampf(raw_t.y, 8.0, max_h))
		else:
			var move_d: float = minf(14.0 * maxf(0.0, dt), dist)
			var np: Vector2 = p + (diff / dist) * move_d
			ct["pos"] = Vector2(clampf(np.x, 8.0, max_w), clampf(np.y, 8.0, max_h))


func _pick_dog_breed(city_tile: Vector2i, seed_idx: int) -> String:
	var bm: int = world.get_biome(city_tile.x, city_tile.y)
	if bm == RealmWorldGen.Biome.TUNDRA or bm == RealmWorldGen.Biome.SNOW_PEAK:
		return "dog_husky" if (seed_idx & 1) == 0 else "dog_bernard"
	if bm == RealmWorldGen.Biome.HIGHLAND:
		return "dog_bernard" if (seed_idx & 1) == 0 else "dog_schnauzer"
	if bm == RealmWorldGen.Biome.BLOSSOM_GROVE:
		return "dog_akita"
	return DOG_BREEDS[posmod(seed_idx, DOG_BREEDS.size())]


func _spawn_city_dog(c: Dictionary) -> void:
	if c.is_empty() or dogs.size() >= MAX_DOGS:
		return
	var cid: int = int(c["id"])
	var kid: int = int(c["kingdom_id"])
	var k: Dictionary = get_kingdom(kid)
	if not k.is_empty() and int(k.get("race", Race.HUMANS)) == Race.BLIGHT:
		return
	var ct: Vector2i = c["tile"] as Vector2i
	var cwp: Vector2 = world.tile_to_world(ct.x, ct.y)
	var off := Vector2(rng.randf_range(-28.0, 28.0), rng.randf_range(-24.0, 24.0))
	var start_pos := Vector2(clampf(cwp.x + off.x, 8.0, float(world.world_w_px) - 8.0), clampf(cwp.y + off.y, 8.0, float(world.world_h_px) - 8.0))
	var did: int = _next_dog_id
	_next_dog_id += 1
	var breed: String = _pick_dog_breed(ct, did)
	dogs.append({
		"id": did,
		"breed": breed,
		"pos": start_pos,
		"target": cwp,
		"facing": Vector2.RIGHT,
		"city_id": cid,
		"state": "idle",
		"anim_t": rng.randf() * 4.0,
	})


func _init_dogs() -> void:
	dogs.clear()
	_next_dog_id = 0
	var breed_i: int = 0
	for c: Dictionary in cities:
		if dogs.size() >= MAX_DOGS:
			break
		var k: Dictionary = get_kingdom(int(c["kingdom_id"]))
		if not k.is_empty() and int(k.get("race", Race.HUMANS)) == Race.BLIGHT:
			continue
		var ct: Vector2i = c["tile"] as Vector2i
		var cwp: Vector2 = world.tile_to_world(ct.x, ct.y)
		var off := Vector2(rng.randf_range(-26.0, 26.0), rng.randf_range(-22.0, 22.0))
		var start_pos := Vector2(clampf(cwp.x + off.x, 8.0, float(world.world_w_px) - 8.0), clampf(cwp.y + off.y, 8.0, float(world.world_h_px) - 8.0))
		var did: int = _next_dog_id
		_next_dog_id += 1
		var breed: String = DOG_BREEDS[breed_i] if breed_i < DOG_BREEDS.size() else _pick_dog_breed(ct, did)
		breed_i += 1
		dogs.append({
			"id": did,
			"breed": breed,
			"pos": start_pos,
			"target": cwp,
			"facing": Vector2.RIGHT,
			"city_id": int(c["id"]),
			"state": "walk",
			"anim_t": rng.randf() * 4.0,
		})


func _tick_dogs(dt: float) -> void:
	if dogs.is_empty() or dt <= 0.0:
		return
	var step_dt: float = minf(dt, 0.25)
	var max_w: float = float(world.world_w_px) - 8.0
	var max_h: float = float(world.world_h_px) - 8.0
	for dg: Dictionary in dogs:
		dg["anim_t"] = float(dg["anim_t"]) + step_dt
		var p: Vector2 = dg["pos"] as Vector2
		var tgt: Vector2 = dg["target"] as Vector2
		var diff: Vector2 = tgt - p
		var d2: float = diff.length_squared()
		if d2 < 25.0:
			dg["state"] = "idle"
			if float(dg["anim_t"]) > 1.8 and rng.randf() < step_dt * 1.4:
				var hc: Dictionary = get_city(int(dg["city_id"]))
				if hc.is_empty() and not cities.is_empty():
					var fallback_c: Dictionary = cities[posmod(int(dg["id"]), cities.size())]
					dg["city_id"] = int(fallback_c["id"])
					hc = fallback_c
				if not hc.is_empty():
					var ct: Vector2i = hc["tile"] as Vector2i
					var cwp: Vector2 = world.tile_to_world(ct.x, ct.y)
					var raw_t: Vector2 = cwp + Vector2(rng.randf_range(-44.0, 44.0), rng.randf_range(-40.0, 40.0))
					var clamped_t := Vector2(clampf(raw_t.x, 8.0, max_w), clampf(raw_t.y, 8.0, max_h))
					var tt: Vector2i = world.world_to_tile(clamped_t)
					if world.is_walkable(tt.x, tt.y):
						dg["target"] = clamped_t
						dg["state"] = "walk"
		else:
			var dist: float = sqrt(d2)
			var dir: Vector2 = diff / dist
			var move_d: float = minf(16.0 * step_dt, dist)
			var np: Vector2 = p + dir * move_d
			var nt: Vector2i = world.world_to_tile(np)
			if world.is_walkable(nt.x, nt.y):
				dg["pos"] = Vector2(clampf(np.x, 8.0, max_w), clampf(np.y, 8.0, max_h))
				dg["facing"] = dir
				dg["state"] = "walk"
			else:
				dg["target"] = p
				dg["state"] = "idle"


func get_v15_autumn_tree_tex() -> Texture2D:
	return atlas.get_v15_macro_tex(V15_MACRO_AUTUMN_TREE_KEY)


func get_v15_macro_tree_tex(idx: int) -> Texture2D:
	return atlas.get_v15_macro_tex(V15_MACRO_TREE_KEYS[posmod(idx, V15_MACRO_TREE_KEYS.size())])


func _rebuild_tree_accents() -> void:
	tree_accents.clear()
	var mw: int = world.map_w
	var mh: int = world.map_h
	if world.biomes.size() < mw * mh:
		return
	var arng := RandomNumberGenerator.new()
	arng.seed = world.world_seed + 15101
	var sc: float = _size_scale()
	var max_accents: int = maxi(18, int(round(44.0 * sc)))
	var margin: int = maxi(12, int(round(20.0 * sc)))
	# Cluster macro great-trees near existing forest groves (2-4 per copse) for natural composition!
	for att in range(280):
		if tree_accents.size() >= max_accents:
			break
		var tx: int = arng.randi_range(margin, mw - margin - 1)
		var ty: int = arng.randi_range(margin, mh - margin - 1)
		var idx: int = ty * mw + tx
		var bm: int = world.biomes[idx]
		if bm != RealmWorldGen.Biome.GRASSLAND and bm != RealmWorldGen.Biome.HIGHLAND and bm != RealmWorldGen.Biome.SAVANNA and bm != RealmWorldGen.Biome.RAINFOREST:
			continue
		# Prefer grove anchors that already have natural tree props nearby
		if world.prop_grid[idx] == 0 and arng.randf() < 0.65:
			continue
		if world.road_grid[idx] > 0 or not _is_tile_clear_of_buildings(tx, ty, 6.0) or not _is_tile_clear_of_features(tx, ty, 13.0, 9.0, 4.0):
			continue
		var is_autumn: bool = (bm == RealmWorldGen.Biome.SAVANNA or bm == RealmWorldGen.Biome.HIGHLAND or (bm == RealmWorldGen.Biome.GRASSLAND and (att % 3 == 0)))
		var cluster_cnt: int = arng.randi_range(2, 4)
		for ci in range(cluster_cnt):
			if tree_accents.size() >= max_accents:
				break
			var cx_t: int = tx + (0 if ci == 0 else arng.randi_range(-4, 4))
			var cy_t: int = ty + (0 if ci == 0 else arng.randi_range(-3, 3))
			if not world.in_bounds(cx_t, cy_t) or not world.is_land(cx_t, cy_t):
				continue
			var cidx: int = cy_t * mw + cx_t
			if world.road_grid[cidx] > 0 or not _is_tile_clear_of_buildings(cx_t, cy_t, 6.0) or not _is_tile_clear_of_features(cx_t, cy_t, 13.0, 9.0, 4.0):
				continue
			world.prop_grid[cidx] = 0
			var tkey: String = V15_MACRO_AUTUMN_TREE_KEY if is_autumn else V15_MACRO_TREE_KEYS[(att + ci) % V15_MACRO_TREE_KEYS.size()]
			tree_accents.append({
				"pos": world.tile_to_world(cx_t, cy_t),
				"key": tkey,
				"is_autumn": is_autumn,
				"biome": world.biomes[cidx],
			})


func _estimate_kingdom_power(kid: int) -> float:
	var k: Dictionary = get_kingdom(kid)
	if k.is_empty() or not bool(k.get("alive", false)):
		return 1.0
	var c_cnt: int = 0
	var pop_sum: int = 0
	for c: Dictionary in cities:
		if int(c["kingdom_id"]) == kid:
			c_cnt += 1
			pop_sum += int(c.get("pop", 6))
	return maxf(10.0, float(c_cnt) * 28.0 + float(pop_sum) * 1.4 + float(int(k.get("tech", 0))) * 22.0)


func _tick_diplomacy() -> void:
	var alive_k: Array[Dictionary] = []
	for k: Dictionary in kingdoms:
		if bool(k["alive"]):
			alive_k.append(k)
	if alive_k.size() < 2:
		return

	var a: Dictionary = alive_k[rng.randi() % alive_k.size()]
	var b: Dictionary = alive_k[rng.randi() % alive_k.size()]
	var ida: int = int(a["id"])
	var idb: int = int(b["id"])
	if ida == idb:
		return

	var rel: int = get_relation(ida, idb)
	var is_blight: bool = int(a["race"]) == Race.BLIGHT or int(b["race"]) == Race.BLIGHT
	var pos_a: Vector2 = capital_pos_map.get(ida, _world_center()) as Vector2
	var pos_b: Vector2 = capital_pos_map.get(idb, _world_center()) as Vector2
	var r: float = rng.randf()
	var tkey: String = "%d_%d" % [mini(ida, idb), maxi(ida, idb)]
	var has_truce: bool = truce_years.has(tkey)
	var arch_a: String = str(a.get("archetype", ""))
	var temp_a: String = str(a.get("temperament", ""))
	var exh_max: float = maxf(float(a.get("war_exhaustion", 0.0)), float(b.get("war_exhaustion", 0.0)))
	var doc_a: String = str(a.get("doctrine_id", "iron_bulwark"))
	var doc_mods_a: Dictionary = _Doctrine.get_doctrine(doc_a).get("world_mods", {}) as Dictionary
	var doc_war_bias: float = float(doc_mods_a.get("war_bias", 0.0))
	var doc_trade_bias: float = float(doc_mods_a.get("trade_bias", 0.0))

	# Relative power ratio & proximity awareness (weak empires avoid suicidal wars!)
	var pow_a: float = _estimate_kingdom_power(ida)
	var pow_b: float = _estimate_kingdom_power(idb)
	var power_ratio: float = pow_a / maxf(pow_b, 1.0)
	var cap_dist: float = pos_a.distance_to(pos_b)
	var prox_mult: float = 1.35 if cap_dist < 1400.0 else (0.70 if cap_dist > 2600.0 else 1.0)
	var suicidal_deter: float = 0.25 if (power_ratio < 0.55 and doc_a != "ashen_horde" and doc_a != "blight_dominion") else (1.25 if power_ratio > 1.35 else 1.0)

	var war_cap: int = maxi(3, alive_k.size() / 2)
	var at_war_now: int = active_wars.size()

	if is_blight:
		if rel != Relation.WAR and not has_truce and at_war_now < war_cap + 1 and r < clampf(0.32 * prox_mult, 0.14, 0.48):
			set_relation(ida, idb, Relation.WAR)
			_log("Y%d: %s marched against %s!" % [year, str(a["name"]), str(b["name"])], Color(0.96, 0.34, 0.30), pos_a, "flame")
			sound_cue.emit("alert")
		elif rel == Relation.WAR and exh_max >= 55.0 and r < 0.28:
			set_relation(ida, idb, Relation.TRUCE)
			truce_years[tkey] = rng.randi_range(4, 7)
			a["war_exhaustion"] = maxf(0.0, float(a.get("war_exhaustion", 0.0)) - 22.0)
			b["war_exhaustion"] = maxf(0.0, float(b.get("war_exhaustion", 0.0)) - 22.0)
			_log("Y%d: Uneasy truce: %s & %s." % [year, str(a["name"]), str(b["name"])], Color(0.92, 0.88, 0.65), pos_a, "scroll")
		return

	var era_war_mult: float = float(weather_creed.get_era_modifiers(era_name).get("war_chance", 1.0))
	match rel:
		Relation.NEUTRAL:
			var base_trade: float = 0.38 if (arch_a == "Mercantile" or temp_a == "Merchant" or temp_a == "Scholar") else 0.26
			var trade_p: float = clampf((base_trade + doc_trade_bias) * prox_mult, 0.06, 0.56)
			var base_war: float = 0.14 if (arch_a == "Expansionist" or arch_a == "Predator" or temp_a == "Warmonger") else 0.07
			var war_p: float = clampf((base_war + doc_war_bias) * era_war_mult * prox_mult * suicidal_deter, 0.01, 0.34)
			if r < trade_p:
				set_relation(ida, idb, Relation.TRADE)
				_log("Y%d: %s & %s opened Trade." % [year, str(a["name"]), str(b["name"])], Color(0.55, 0.88, 0.96), pos_a, "gold")
			elif not has_truce and at_war_now < war_cap and r < trade_p + war_p:
				set_relation(ida, idb, Relation.WAR)
				var wn: String = _get_war_name(ida, idb)
				_log("Y%d: %s erupted (%s vs %s)!" % [year, wn, str(a["name"]), str(b["name"])], Color(0.98, 0.34, 0.28), pos_a, "flame")
				sound_cue.emit("alert")
		Relation.TRADE:
			if r < clampf(0.28 + doc_trade_bias * 0.4, 0.12, 0.44):
				set_relation(ida, idb, Relation.ALLIANCE)
				_log("Y%d: Alliance: %s + %s!" % [year, str(a["name"]), str(b["name"])], Color(0.45, 0.98, 0.62), pos_a, "shield")
				sound_cue.emit("dawn")
			elif not has_truce and at_war_now < war_cap and (temp_a == "Warmonger" or doc_war_bias > 0.15) and power_ratio >= 0.75 and r < 0.32:
				set_relation(ida, idb, Relation.WAR)
				_log("Y%d: Betrayal! %s attacked %s!" % [year, str(a["name"]), str(b["name"])], Color(1.0, 0.42, 0.24), pos_a, "flame")
				sound_cue.emit("alert")
		Relation.WAR:
			var peace_p: float = 0.68 if exh_max >= 60.0 else (0.42 if exh_max >= 35.0 else 0.20)
			if r < peace_p:
				set_relation(ida, idb, Relation.TRUCE)
				truce_years[tkey] = rng.randi_range(5, 9)
				a["war_exhaustion"] = maxf(0.0, float(a.get("war_exhaustion", 0.0)) - 28.0)
				b["war_exhaustion"] = maxf(0.0, float(b.get("war_exhaustion", 0.0)) - 28.0)
				_log("Y%d: Peace truce: %s & %s." % [year, str(a["name"]), str(b["name"])], Color(0.92, 0.88, 0.65), pos_a, "scroll")
		Relation.TRUCE:
			if not has_truce:
				set_relation(ida, idb, Relation.NEUTRAL)
		Relation.ALLIANCE:
			if r < 0.035:
				set_relation(ida, idb, Relation.HOSTILE)
				_log("Y%d: Pact broken: %s & %s." % [year, str(a["name"]), str(b["name"])], Color(0.98, 0.72, 0.28), pos_a, "scroll")


func _get_war_name(a: int, b: int) -> String:
	var key: String = "%d_%d" % [mini(a, b), maxi(a, b)]
	if active_wars.has(key):
		return str((active_wars[key] as Dictionary)["name"])
	return "War"


func trigger_world_event(kind: String, world_pos: Vector2 = Vector2(-1, -1)) -> void:
	var wp: Vector2 = world_pos
	if wp.x < 0.0:
		var ev_m: int = maxi(14, int(round(24.0 * _size_scale())))
		var tx: int = rng.randi_range(ev_m, world.map_w - ev_m - 1)
		var ty: int = rng.randi_range(ev_m, world.map_h - ev_m - 1)
		var lt: Vector2i = _find_nearest_land_tile(Vector2i(tx, ty), 36)
		if lt.x >= 0:
			wp = world.tile_to_world(lt.x, lt.y)
		else:
			wp = _world_center()
	var pid: String = kind
	if kind == "meteor":
		pid = "meteor_shower"
	elif kind == "apex":
		pid = "apex_raid"
	elif kind == "champion":
		pid = "spawn_champion"
	elif kind == "rain":
		pid = "storm"
	cast_power(pid, wp, false)


func apply_deferred_impact(kind: String, pos: Vector2, radius: float) -> void:
	if kind == "meteor":
		var t: Vector2i = world.world_to_tile(pos)
		if world.in_bounds(t.x, t.y):
			world.stamp_scorch(t.x, t.y)
		_damage_units_aoe(pos, radius, 55.0, 64.0, 38.0, false, -1, "Survived Meteor")
		world_event_fx.emit("meteor", pos, Color(1.0, 0.56, 0.18))


func cast_power(power_id: String, world_pos: Vector2, charge_or_instant: Variant = 1.0, charge_mult_arg: float = 1.0) -> Dictionary:
	var apply_instant_if_no_fx: bool = false
	var charge_mult: float = 1.0
	if charge_or_instant is bool:
		apply_instant_if_no_fx = bool(charge_or_instant)
		if is_finite(charge_mult_arg):
			charge_mult = clampf(charge_mult_arg, 1.0, 2.4)
	elif charge_or_instant is float or charge_or_instant is int:
		var raw_cm: float = float(charge_or_instant)
		if is_finite(raw_cm):
			charge_mult = clampf(raw_cm, 1.0, 2.4)
	var cm01: float = clampf((charge_mult - 1.0) / 1.4, 0.0, 1.0)
	var clamped_wp := Vector2(
		clampf(world_pos.x, 16.0, float(world.world_w_px) - 16.0),
		clampf(world_pos.y, 16.0, float(world.world_h_px) - 16.0)
	)
	var base_tile: Vector2i = world.world_to_tile(clamped_wp)
	var sz: int = world.map_w

	match power_id:
		"meteor_shower":
			var shower_r: float = 115.0 * lerpf(1.0, 1.45, cm01)
			var cnt: int = clampi(int(round(float(rng.randi_range(6, 8)) * lerpf(1.0, 1.75, cm01))), 6, 14)
			var sub_r: float = 52.0 * lerpf(1.0, 1.35, cm01)
			var subs: Array[Dictionary] = []
			for i in range(cnt):
				var ang: float = rng.randf() * TAU
				var dist_r: float = sqrt(rng.randf()) * shower_r * 0.90
				var ip := Vector2(
					clampf(clamped_wp.x + cos(ang) * dist_r, 24.0, float(world.world_w_px) - 24.0),
					clampf(clamped_wp.y + sin(ang) * dist_r, 24.0, float(world.world_h_px) - 24.0)
				)
				var dly: float = float(i) * rng.randf_range(0.10, 0.17)
				subs.append({"pos": ip, "delay": dly, "radius": sub_r})
			var pcol := Color(1.0, 0.48, 0.20)
			pre_impact_cue.emit("meteor_shower", clamped_wp, shower_r, 0.3)
			_emit_power_fx("meteor_shower", clamped_wp, shower_r, pcol, cnt, Vector2(-1, -1), 0.0, subs, charge_mult)
			if apply_instant_if_no_fx:
				for si: Dictionary in subs:
					apply_deferred_impact("meteor", si["pos"] as Vector2, float(si["radius"]))
			weather_creed.record_power_cast(self, "meteor_shower", clamped_wp, charge_mult)
			_log("Y%d: Meteor shower tore across the sky!" % year, pcol, clamped_wp, "ember")
			return {"ok": true, "msg": "Meteor Shower!" if charge_mult < 1.25 else "Cataclysmic Meteors (%.1fx)!" % charge_mult, "color": pcol, "city_id": -1}

		"lightning":
			var l_rad: float = 46.0 * lerpf(1.0, 1.65, cm01)
			pre_impact_cue.emit("lightning", clamped_wp, l_rad, 0.3)
			if world.in_bounds(base_tile.x, base_tile.y):
				world.stamp_scorch(base_tile.x, base_tile.y)
				atlas_dirty = true
			_damage_units_aoe(clamped_wp, l_rad, 95.0 * charge_mult, 52.0 * lerpf(1.0, 1.4, cm01), 25.0 * charge_mult, false, -1, "Survived Sky-Bolt")
			var lcol := Color(0.45, 0.88, 1.0)
			_emit_power_fx("lightning", clamped_wp, l_rad, lcol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "lightning", clamped_wp, charge_mult)
			_log("Y%d: Sky-bolt smote the realm!" % year, lcol, clamped_wp, "storm")
			return {"ok": true, "msg": "Lightning Strike!" if charge_mult < 1.25 else "Thunderbolt (%.1fx)!" % charge_mult, "color": lcol, "city_id": -1}

		"quake":
			var q_rad: float = 130.0 * lerpf(1.0, 1.50, cm01)
			pre_impact_cue.emit("quake", clamped_wp, q_rad, 0.3)
			_damage_units_aoe(clamped_wp, q_rad, 24.0 * charge_mult, 110.0 * lerpf(1.0, 1.45, cm01), 45.0 * charge_mult, false, -1, "Survived Quake")
			var qcol := Color(0.78, 0.56, 0.34)
			_emit_power_fx("quake", clamped_wp, q_rad, qcol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "quake", clamped_wp, charge_mult)
			_log("Y%d: Great earthquake shook the continent!" % year, qcol, clamped_wp, "flame")
			return {"ok": true, "msg": "Earthquake!" if charge_mult < 1.25 else "Continental Quake (%.1fx)!" % charge_mult, "color": qcol, "city_id": -1}

		"storm":
			set_weather_state((weather_creed.weather_state + 1) % 6, 30.0 * lerpf(1.0, 1.5, cm01))
			var wlabel: String = weather_creed.get_weather_name()
			var scol := Color(0.56, 0.78, 1.0)
			_emit_power_fx("storm", clamped_wp, 160.0 * lerpf(1.0, 1.35, cm01), scol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "storm", clamped_wp, charge_mult)
			_log("Y%d: Weather shifted to %s." % [year, wlabel], scol, clamped_wp, "storm")
			return {"ok": true, "msg": wlabel, "color": scol, "city_id": -1}

		"golden_age":
			var gk: Dictionary = _find_kingdom_near(clamped_wp)
			if gk.is_empty():
				return {"ok": false, "msg": "No living kingdom found.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
			gk["food"] = float(gk.get("food", 0.0)) + 120.0 * charge_mult
			gk["gold"] = float(gk.get("gold", 0.0)) + 120.0 * charge_mult
			gk["wood"] = float(gk.get("wood", 0.0)) + 60.0 * charge_mult
			var gwp: Vector2 = capital_pos_map.get(int(gk.get("id", -1)), clamped_wp) as Vector2
			var heal_p: Vector2 = clamped_wp if gwp.distance_to(clamped_wp) > 200.0 else gwp
			var g_rad: float = 120.0 * lerpf(1.0, 1.50, cm01)
			_heal_units_and_cities(heal_p, g_rad, 55.0 * charge_mult, 75.0 * charge_mult, "Touched by Solar Blessing", "Inspired")
			var gcol := Color(1.0, 0.86, 0.36)
			_emit_power_fx("golden_age", clamped_wp, g_rad, gcol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "golden_age", clamped_wp, charge_mult)
			_log("Y%d: Golden Age blessed %s!" % [year, str(gk.get("name", "Empire"))], gcol, clamped_wp, "crown")
			return {"ok": true, "msg": "Blessed %s!" % str(gk.get("name", "Empire")), "color": gcol, "city_id": int(gk.get("capital_id", -1))}

		"bloom":
			var rad_b: int = clampi(int(round(22.0 * lerpf(1.0, 1.45, cm01))), 22, 34)
			var cleansed: int = 0
			for dy in range(-rad_b, rad_b + 1):
				for dx in range(-rad_b, rad_b + 1):
					if dx * dx + dy * dy > rad_b * rad_b:
						continue
					var bx: int = base_tile.x + dx
					var by: int = base_tile.y + dy
					if not world.in_bounds(bx, by):
						continue
					var bi: int = by * sz + bx
					if world.biomes[bi] == RealmWorldGen.Biome.BLIGHT:
						world.set_tile_grass(bx, by)
						cleansed += 1
						atlas_dirty = true
						minimap_dirty = true
			var planted: int = 0
			var target_trees: int = clampi(int(round(float(rng.randi_range(4, 7)) * lerpf(1.0, 1.75, cm01))), 4, 14)
			var tree_choices: Array[int] = [51, 52, 53, 54, 55, 1, 2, 3, 4, 5, 6]
			for _p in range(target_trees * 7):
				if planted >= target_trees:
					break
				var px_t: int = base_tile.x + rng.randi_range(-rad_b, rad_b)
				var py_t: int = base_tile.y + rng.randi_range(-rad_b, rad_b)
				if not world.in_bounds(px_t, py_t) or not world.is_land(px_t, py_t):
					continue
				var pi: int = py_t * sz + px_t
				if world.road_grid[pi] == 0 and world.prop_grid[pi] == 0:
					world.prop_grid[pi] = tree_choices[rng.randi() % tree_choices.size()]
					planted += 1
			_heal_units_and_cities(clamped_wp, 160.0 * lerpf(1.0, 1.4, cm01), 60.0 * charge_mult, 30.0 * charge_mult, "Blessed by Bloom", "Joyful")
			var bcol := Color(0.42, 0.92, 0.50)
			_emit_power_fx("bloom", clamped_wp, float(rad_b * RealmWorldGen.TILE_PX), bcol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "bloom", clamped_wp, charge_mult)
			_log("Y%d: Lush Bloom planted %d trees (%d cleansed)!" % [year, planted, cleansed], bcol, clamped_wp, "magic")
			return {"ok": true, "msg": "Lush Bloom! +%d trees" % planted, "color": bcol, "city_id": -1}

		"spawn_champion":
			var ck: Dictionary = _find_kingdom_near(clamped_wp)
			if ck.is_empty():
				return {"ok": false, "msg": "No living kingdom found.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
			var land_t: Vector2i = _find_nearest_land_tile(base_tile, 24)
			if land_t.x < 0:
				return {"ok": false, "msg": "Must cast on land.", "color": Color(0.75, 0.72, 0.65), "city_id": -1}
			var hwp: Vector2 = world.tile_to_world(land_t.x, land_t.y)
			var hero: Dictionary = _spawn_agent(int(ck["id"]), int(ck["capital_id"]), int(ck["race"]), "hero", hwp, true, false)
			var ccol: Color = ck["color"] as Color
			_emit_power_fx("spawn_champion", hwp, 56.0 * lerpf(1.0, 1.35, cm01), ccol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "spawn_champion", hwp, charge_mult)
			if not hero.is_empty():
				if charge_mult >= 1.35:
					hero["max_hp"] = float(hero["max_hp"]) * lerpf(1.0, 1.35, cm01)
					hero["hp"] = hero["max_hp"]
					hero["dmg"] = float(hero["dmg"]) * lerpf(1.0, 1.30, cm01)
				hero["mood"] = "Inspired"
				add_agent_deed(hero, "Descended from the Heavens")
				_log("Y%d: %s, champion of %s, descended!" % [year, str(hero["name"]), str(ck["name"])], ccol, hwp, "crown")
			return {"ok": true, "msg": "%s Hero rose!" % str(ck["name"]), "color": ccol, "city_id": int(ck["capital_id"])}

		"raise_city":
			var max_c_p: int = _max_cities_for_size()
			if cities.size() >= max_c_p:
				return {"ok": false, "msg": "City limit reached (%d)." % max_c_p, "color": Color(0.75, 0.72, 0.65), "city_id": -1}
			var site_t: Vector2i = _find_clear_city_tile_near(base_tile, 24, 32.0)
			if site_t.x < 0:
				return {"ok": false, "msg": "Too crowded or water!", "color": Color(0.85, 0.68, 0.45), "city_id": -1}
			var rk: Dictionary = _find_kingdom_near(clamped_wp)
			if rk.is_empty():
				return {"ok": false, "msg": "No living kingdom found.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
			var rkid: int = int(rk["id"])
			var rrace: int = int(rk["race"])
			var nc: Dictionary = _create_city(rkid, site_t, false)
			var ncid: int = int(nc["id"])
			var nwp: Vector2 = world.tile_to_world(site_t.x, site_t.y)
			for i in range(5):
				var role_c: String = "soldier" if i == 0 else "citizen"
				_spawn_agent(rkid, ncid, rrace, role_c, nwp + Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-20.0, 20.0)), false, false)
			if rrace != Race.BLIGHT:
				_spawn_farm_cluster(rkid, ncid, site_t)
			# Connect newly raised city to 1-2 nearest reachable same-kingdom / allied / trade cities via A*
			_connect_city_highways(nc, 2)
			var rcol := Color(0.96, 0.80, 0.36)
			_emit_power_fx("raise_city", nwp, 72.0, rcol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "raise_city", nwp, charge_mult)
			_log("Y%d: %s raised %s!" % [year, str(rk["name"]), str(nc["name"])], rcol, nwp, "gold")
			return {"ok": true, "msg": "Founded %s!" % str(nc["name"]), "color": rcol, "city_id": ncid}

		"blight_seed":
			var brad: int = clampi(int(round(8.0 * lerpf(1.0, 1.45, cm01))), 8, 13)
			for dy in range(-brad, brad + 1):
				for dx in range(-brad, brad + 1):
					if dx * dx + dy * dy <= brad * brad and rng.randf() < 0.22:
						var tx_b: int = base_tile.x + dx
						var ty_b: int = base_tile.y + dy
						if _is_passable_land(tx_b, ty_b):
							world.set_tile_blight(tx_b, ty_b)
							atlas_dirty = true
							minimap_dirty = true
			var flora_target: int = rng.randi_range(6, 10)
			var flora_placed: int = 0
			for _fp in range(64):
				if flora_placed >= flora_target:
					break
				var fx_b: int = base_tile.x + rng.randi_range(-12, 12)
				var fy_b: int = base_tile.y + rng.randi_range(-12, 12)
				if (fx_b - base_tile.x) * (fx_b - base_tile.x) + (fy_b - base_tile.y) * (fy_b - base_tile.y) > 144:
					continue
				if _is_passable_land(fx_b, fy_b):
					var f_idx: int = fy_b * sz + fx_b
					if world.road_grid[f_idx] == 0 and world.prop_grid[f_idx] == 0 and _is_tile_clear_of_buildings(fx_b, fy_b, 3.0):
						world.prop_grid[f_idx] = rng.randi_range(33, 42)
						flora_placed += 1
			var bkid: int = _find_blight_kingdom_id()
			var r_cnt: int = clampi(int(round(float(rng.randi_range(2, 3)) * lerpf(1.0, 1.6, cm01))), 2, 5)
			for _ri in range(r_cnt):
				var off_b := Vector2(rng.randf_range(-28.0, 28.0), rng.randf_range(-28.0, 28.0))
				var ra: Dictionary = _spawn_agent(bkid, -1, Race.BLIGHT, "soldier", clamped_wp + off_b, false, false)
				if not ra.is_empty():
					ra["species"] = "slime3" if rng.randf() < 0.5 else "spore_boar"
			_damage_units_aoe(clamped_wp, 110.0 * lerpf(1.0, 1.35, cm01), 22.0 * charge_mult, 24.0, 0.0, true, bkid)
			var pcol_b := Color(0.58, 0.96, 0.24)
			visual_fx_cue.emit("decal_blight_pool", clamped_wp, pcol_b)
			_emit_power_fx("blight_seed", clamped_wp, float(brad * RealmWorldGen.TILE_PX), pcol_b, r_cnt, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "blight_seed", clamped_wp, charge_mult)
			_log("Y%d: Blight spore cloud bloomed!" % year, pcol_b, clamped_wp, "skull")
			return {"ok": true, "msg": "Blight Seeded!", "color": pcol_b, "city_id": -1}

		"apex_raid":
			var land_a: Vector2i = _find_nearest_land_tile(base_tile, 28)
			if land_a.x < 0:
				return {"ok": false, "msg": "No land nearby for portal.", "color": Color(0.75, 0.72, 0.65), "city_id": -1}
			var awp: Vector2 = world.tile_to_world(land_a.x, land_a.y)
			var bkid_a: int = _find_blight_kingdom_id()
			var boss: Dictionary = _spawn_agent(bkid_a, -1, Race.BLIGHT, "hero", awp, true, false)
			if not boss.is_empty():
				boss["species"] = "apex_alpha"
				boss["npc_idx"] = -1
				boss["title"] = "Apex Alpha"
				boss["aura"] = "emerald"
				boss["scale_mult"] = 1.15
				boss["mood"] = "Furious"
				add_agent_deed(boss, "Tore through a Rift")
				boss["hp"] = 280.0 * lerpf(1.0, 1.35, cm01)
				boss["max_hp"] = boss["hp"]
				boss["dmg"] = 26.0 * lerpf(1.0, 1.25, cm01)
			for vi in range(2):
				var voff := Vector2(-24.0 if vi == 0 else 24.0, 12.0)
				var vg: Dictionary = _spawn_agent(bkid_a, -1, Race.BLIGHT, "soldier", awp + voff, false, false)
				if not vg.is_empty():
					vg["species"] = "slime3" if vi == 0 else "orc2"
			var acol := Color(0.92, 0.24, 0.30)
			_emit_power_fx("apex_raid", awp, 68.0, acol, 3, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "apex_raid", awp, charge_mult)
			_log("Y%d: APEX ALPHA tore through a rift!" % year, acol, awp, "skull")
			return {"ok": true, "msg": "Apex Raid!", "color": acol, "city_id": -1}

		"spark_war":
			var ka: Dictionary = _find_kingdom_near(clamped_wp)
			if ka.is_empty():
				return {"ok": false, "msg": "No living kingdom found.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
			var ida: int = int(ka["id"])
			var cap_a: Vector2 = capital_pos_map.get(ida, clamped_wp) as Vector2
			var kb: Dictionary = {}
			var best_kd2: float = INF
			for ok: Dictionary in kingdoms:
				if not bool(ok["alive"]) or int(ok["id"]) == ida:
					continue
				var kp: Vector2 = capital_pos_map.get(int(ok["id"]), _world_center()) as Vector2
				var kd2: float = cap_a.distance_squared_to(kp)
				if kd2 < best_kd2:
					best_kd2 = kd2
					kb = ok
			if kb.is_empty():
				return {"ok": false, "msg": "Need 2 living kingdoms.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
			var idb: int = int(kb["id"])
			var cap_b: Vector2 = capital_pos_map.get(idb, _world_center()) as Vector2
			var was_war: bool = (get_relation(ida, idb) == Relation.WAR)
			if was_war:
				set_relation(ida, idb, Relation.TRUCE)
				var tcol := Color(0.38, 0.92, 0.62)
				_emit_power_fx("spark_war", cap_a, 64.0, tcol, 0, cap_b, 0.0, [], charge_mult)
				weather_creed.record_power_cast(self, "spark_war", cap_a, charge_mult)
				_log("Y%d: Truce forged: %s & %s!" % [year, str(ka["name"]), str(kb["name"])], tcol, cap_a, "scroll")
				return {"ok": true, "msg": "Truce: %s & %s" % [str(ka["name"]), str(kb["name"])], "color": tcol, "city_id": int(ka["capital_id"])}
			set_relation(ida, idb, Relation.WAR)
			var wcol := Color(0.96, 0.30, 0.28)
			_emit_power_fx("spark_war", cap_a, 64.0, wcol, 1, cap_b, 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "spark_war", cap_a, charge_mult)
			_log("Y%d: %s vs %s erupted!" % [year, str(ka["name"]), str(kb["name"])], wcol, cap_a, "flame")
			return {"ok": true, "msg": "War: %s vs %s!" % [str(ka["name"]), str(kb["name"])], "color": wcol, "city_id": int(ka["capital_id"])}

		"spawn_herd":
			var land_h: Vector2i = _find_nearest_land_tile(base_tile, 20)
			if land_h.x < 0:
				return {"ok": false, "msg": "Must cast on land.", "color": Color(0.75, 0.72, 0.65), "city_id": -1}
			var h_bm: int = world.get_biome(land_h.x, land_h.y)
			var h_wp: Vector2 = world.tile_to_world(land_h.x, land_h.y)
			var h_cnt: int = clampi(int(round(float(rng.randi_range(4, 5)) * lerpf(1.0, 1.5, cm01))), 4, 8)
			for _hi in range(h_cnt):
				var sp_h: String = _pick_biome_wildlife_species(h_bm)
				var ha: Dictionary = _spawn_agent(-1, -1, -1, "wildlife", h_wp + Vector2(rng.randf_range(-28.0, 28.0), rng.randf_range(-28.0, 28.0)), false, false)
				if not ha.is_empty():
					_apply_wildlife_stats(ha, sp_h)
			var hcol := Color(0.86, 0.76, 0.52)
			_emit_power_fx("spawn_herd", h_wp, 56.0, hcol, h_cnt, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "spawn_herd", h_wp, charge_mult)
			_log("Y%d: Wild herd gathered (%d creatures)." % [year, h_cnt], hcol, h_wp, "scroll")
			return {"ok": true, "msg": "Spawned %d creatures" % h_cnt, "color": hcol, "city_id": -1}

		"tornado":
			var t_ang: float = rng.randf() * TAU
			var t_vel := Vector2(cos(t_ang), sin(t_ang)) * rng.randf_range(34.0, 52.0)
			if tornadoes.size() >= MAX_TORNADOES:
				tornadoes.pop_front()
			var t_rad: float = 64.0 * lerpf(1.0, 1.40, cm01)
			tornadoes.append({
				"pos": clamped_wp,
				"vel": t_vel,
				"age": 0.0,
				"ttl": 7.5 * lerpf(1.0, 1.45, cm01),
				"radius": t_rad,
				"phase": rng.randf() * TAU,
			})
			var tcol := Color(0.76, 0.86, 0.94)
			visual_fx_cue.emit("tornado", clamped_wp, tcol)
			_emit_power_fx("tornado", clamped_wp, t_rad, tcol, 1, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "tornado", clamped_wp, charge_mult)
			sound_cue.emit("thunder")
			_log("Y%d: A swirling tornado swept across the realm!" % year, tcol, clamped_wp, "storm")
			return {"ok": true, "msg": "Tornado Unleashed!", "color": tcol, "city_id": -1}

		"festival":
			var fc: Dictionary = _find_city_near(clamped_wp)
			if fc.is_empty():
				return {"ok": false, "msg": "No city found nearby.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
			var fres: Dictionary = city_feast(int(fc["id"]))
			if bool(fres.get("ok", false)):
				weather_creed.record_power_cast(self, "festival", clamped_wp, charge_mult)
			return {"ok": bool(fres["ok"]), "msg": str(fres["msg"]), "color": fres["color"] as Color, "city_id": int(fres.get("city_id", -1))}

		"erupt":
			var e_tile: Vector2i = base_tile
			var best_vd2: float = 200.0 * 200.0
			var found_volc: bool = false
			for vv in _get_volcanoes():
				if vv is Vector2i:
					var vt_e: Vector2i = vv as Vector2i
					var vwp_e: Vector2 = world.tile_to_world(vt_e.x, vt_e.y)
					var vd2: float = clamped_wp.distance_squared_to(vwp_e)
					if vd2 <= best_vd2:
						best_vd2 = vd2
						e_tile = vt_e
						found_volc = true
			var ewp: Vector2 = world.tile_to_world(e_tile.x, e_tile.y)
			var e_rad: float = 110.0 * lerpf(1.0, 1.40, cm01)
			pre_impact_cue.emit("erupt", ewp, e_rad, 0.3)
			if world.in_bounds(e_tile.x, e_tile.y):
				world.stamp_scorch(e_tile.x, e_tile.y)
				atlas_dirty = true
				if world.is_land(e_tile.x, e_tile.y):
					fertility_years["%d_%d" % [e_tile.x, e_tile.y]] = 2
			_damage_units_aoe(ewp, 72.0 * lerpf(1.0, 1.40, cm01), 28.0 * charge_mult, 48.0 * lerpf(1.0, 1.35, cm01), 18.0 * charge_mult, false, -1, "Survived Eruption")
			var ecol := Color(1.0, 0.44, 0.14)
			visual_fx_cue.emit("erupt", ewp, ecol)
			_emit_power_fx("erupt", ewp, e_rad, ecol, 5, Vector2(-1, -1), 0.0, [], charge_mult)
			weather_creed.record_power_cast(self, "erupt", ewp, charge_mult)
			world_event_fx.emit("eruption", ewp, ecol)
			sound_cue.emit("quake")
			_unlock_milestone("volcano_watcher", "Volcano Watcher", "Witnessed a magma eruption & ash bloom!", ewp)
			var elabel: String = "Volcano Eruption!" if found_volc else "Lava Geyser!"
			_log("Y%d: %s Ash enriches nearby farms (+35%% crops for 2 yrs)!" % [year, elabel], ecol, ewp, "ember")
			return {"ok": true, "msg": elabel, "color": ecol, "city_id": -1}

	return {"ok": false, "msg": "Unknown power.", "color": Color.GRAY, "city_id": -1}


func _emit_power_fx(kind: String, pos: Vector2, radius: float, col: Color, count: int = 1, target_pos: Vector2 = Vector2(-1, -1), delay: float = 0.0, sub_impacts: Array[Dictionary] = [], charge_mult: float = 1.0) -> void:
	power_fx_triggered.emit({
		"kind": kind,
		"pos": pos,
		"radius": radius,
		"color": col,
		"count": count,
		"charge_mult": charge_mult,
		"target_pos": target_pos,
		"delay": delay,
		"sub_impacts": sub_impacts,
	})


func _find_nearest_land_tile(origin: Vector2i, max_r: int = 28) -> Vector2i:
	if world.in_bounds(origin.x, origin.y) and world.is_land(origin.x, origin.y) and world.get_biome(origin.x, origin.y) != RealmWorldGen.Biome.VOLCANO_LAVA:
		return origin
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var tx: int = origin.x + dx
				var ty: int = origin.y + dy
				if world.in_bounds(tx, ty) and world.is_land(tx, ty) and world.get_biome(tx, ty) != RealmWorldGen.Biome.VOLCANO_LAVA:
					return Vector2i(tx, ty)
	return Vector2i(-1, -1)


func _find_clear_city_tile_near(origin: Vector2i, max_r: int, min_city_dist: float) -> Vector2i:
	var min_d2: float = min_city_dist * min_city_dist
	for r in range(0, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if r > 0 and absi(dx) != r and absi(dy) != r:
					continue
				var tx: int = origin.x + dx
				var ty: int = origin.y + dy
				if not world.in_bounds(tx, ty) or not world.is_land(tx, ty):
					continue
				if not _is_tile_clear_of_features(tx, ty, 14.0, 11.0, 4.0):
					continue
				var clear: bool = true
				for ec: Dictionary in cities:
					if Vector2(ec["tile"] as Vector2i).distance_squared_to(Vector2(float(tx), float(ty))) < min_d2:
						clear = false
						break
				if clear:
					return Vector2i(tx, ty)
	return Vector2i(-1, -1)


func _find_kingdom_near(wp: Vector2) -> Dictionary:
	var t: Vector2i = world.world_to_tile(wp)
	if world.in_bounds(t.x, t.y):
		var oid: int = world.owner_grid[t.y * world.map_w + t.x]
		if oid >= 0:
			var ok: Dictionary = get_kingdom(oid)
			if not ok.is_empty() and bool(ok["alive"]):
				return ok
	var best: Dictionary = {}
	var best_d2: float = INF
	for k: Dictionary in kingdoms:
		if not bool(k["alive"]):
			continue
		var kp: Vector2 = capital_pos_map.get(int(k["id"]), _world_center()) as Vector2
		var d2: float = wp.distance_squared_to(kp)
		if d2 < best_d2:
			best_d2 = d2
			best = k
	return best


func _finalize_non_combat_kill(victim: Dictionary) -> void:
	total_deaths += 1
	weather_creed.on_agent_death(self, victim)
	_handle_sovereign_death_if_needed(victim)
	if ghosts.size() < MAX_GHOSTS and (bool(victim.get("is_hero", false)) or str(victim.get("role", "")) == "soldier" or str(victim.get("role", "")) == "king"):
		ghosts.append({"pos": victim["pos"] as Vector2, "age": 0.0, "ttl": 2.4})


func _handle_sovereign_death_if_needed(victim: Dictionary) -> void:
	var v_kid: int = int(victim.get("kingdom_id", -1))
	if v_kid < 0:
		return
	var k: Dictionary = get_kingdom(v_kid)
	if k.is_empty() or not bool(k.get("alive", false)):
		return
	var vid: int = int(victim.get("id", -1))
	if str(victim.get("role", "")) != "king" and int(k.get("sovereign_id", -1)) != vid:
		return
	var old_name: String = str(victim.get("name", k.get("leader", "Sovereign")))
	k["stability"] = clampf(float(k.get("stability", 70.0)) - 10.0, 10.0, 100.0)
	k["loyalty"] = clampf(float(k.get("loyalty", 75.0)) - 6.0, 10.0, 100.0)
	# Crown top living Hero or Captain as successor!
	var best_heir: Dictionary = {}
	var best_score: float = -1.0
	for cand: Dictionary in agents:
		if int(cand["id"]) == vid or int(cand["kingdom_id"]) != v_kid or float(cand["hp"]) <= 0.0:
			continue
		var cr: String = str(cand["role"])
		if cr == "farm" or cr == "wildlife":
			continue
		var sc: float = float(int(cand.get("kills", 0))) * 10.0 + float(int(cand.get("level", 1))) * 8.0
		if bool(cand.get("is_hero", false)) or cr == "hero":
			sc += 100.0
		elif bool(cand.get("is_captain", false)) or cr == "captain":
			sc += 50.0
		elif cr == "soldier":
			sc += 15.0
		if sc > best_score:
			best_score = sc
			best_heir = cand
	var race: int = int(k["race"])
	var doc_id: String = str(k.get("doctrine_id", "iron_bulwark"))
	var cap_c: Dictionary = get_city(int(k.get("capital_id", -1)))
	if cap_c.is_empty():
		cap_c = _find_kingdom_capital(v_kid)
	var cap_wp: Vector2 = capital_pos_map.get(v_kid, _world_center()) as Vector2
	if not best_heir.is_empty():
		best_heir["role"] = "king"
		best_heir["is_hero"] = true
		best_heir["title"] = _sovereign_title_for_race(race)
		best_heir["vocation"] = "Sovereign"
		best_heir["max_hp"] = maxf(float(best_heir["max_hp"]) + 65.0, 260.0)
		best_heir["hp"] = best_heir["max_hp"]
		best_heir["dmg"] = maxf(float(best_heir["dmg"]) + 5.0, 24.0)
		best_heir["arena_fighter_id"] = _Doctrine.pick_doctrine_fighter(doc_id, "king", "", int(best_heir["id"]), race)
		best_heir["goal"] = "GOVERN"
		best_heir["goal_label"] = "Governing %s" % str(k["name"])
		if not cap_c.is_empty():
			best_heir["city_id"] = int(cap_c["id"])
		add_agent_deed(best_heir, "Crowned %s of %s" % [_sovereign_title_for_race(race), str(k["name"])])
		k["leader"] = str(best_heir["name"])
		k["sovereign_id"] = int(best_heir["id"])
		k["ruler_reign"] = 0
		k["ruler_age"] = int(best_heir.get("age", 28))
		visual_fx_cue.emit("promote", best_heir["pos"] as Vector2, k["color"] as Color)
		_log("Y%d: %s fell! %s crowned Sovereign of %s (-10 stability)." % [year, old_name, str(best_heir["name"]), str(k["name"])], k["color"] as Color, best_heir["pos"] as Vector2, "crown")
	elif not cap_c.is_empty():
		k["leader"] = _roll_agent_name(race, "hero", v_kid * 47 + year)
		k["ruler_reign"] = 0
		k["ruler_age"] = rng.randi_range(22, 36)
		var new_sov: Dictionary = _spawn_sovereign_for_kingdom(k, cap_wp, int(cap_c["id"]))
		if not new_sov.is_empty():
			_log("Y%d: %s fell! %s ascended the throne of %s." % [year, old_name, str(new_sov["name"]), str(k["name"])], k["color"] as Color, cap_wp, "crown")
	else:
		k["sovereign_id"] = -1


func _damage_units_aoe(center: Vector2, radius: float, unit_dmg: float, knockback: float, city_dmg: float, exclude_blight: bool = false, attacker_kid: int = -1, deed_if_survive: String = "") -> int:
	var r2: float = radius * radius
	var hits: int = 0
	var max_w: float = float(world.world_w_px) - 8.0
	var max_h: float = float(world.world_h_px) - 8.0
	var moved_or_died: bool = false
	var agent_count: int = agents.size()
	if agent_count > 0 and (_hash_dirty or _last_hash_agent_count != agent_count):
		_rebuild_spatial_hash(agent_count)
	var min_cx: int = clampi(int((center.x - radius) / HASH_CELL_PX), 0, HASH_W - 1)
	var max_cx: int = clampi(int((center.x + radius) / HASH_CELL_PX), 0, HASH_W - 1)
	var min_cy: int = clampi(int((center.y - radius) / HASH_CELL_PX), 0, HASH_W - 1)
	var max_cy: int = clampi(int((center.y + radius) / HASH_CELL_PX), 0, HASH_W - 1)
	for cy in range(min_cy, max_cy + 1):
		var row_b: int = cy * HASH_W
		for cx in range(min_cx, max_cx + 1):
			var bkt: Array = _hash_buckets[row_b + cx]
			for idx_v in bkt:
				var ai: int = int(idx_v)
				if ai < 0 or ai >= agent_count:
					continue
				var a: Dictionary = agents[ai]
				if float(a["hp"]) <= 0.0:
					continue
				if exclude_blight and int(a["race"]) == Race.BLIGHT:
					continue
				var p: Vector2 = a["pos"]
				var d2: float = center.distance_squared_to(p)
				if d2 <= r2:
					var falloff: float = lerpf(1.0, 0.45, sqrt(d2) / maxf(radius, 1.0))
					a["hp"] = float(a["hp"]) - unit_dmg * falloff
					a["flash"] = 1.0
					if knockback > 0.0:
						var push: Vector2 = (p - center).normalized() if d2 > 1.0 else Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
						var np: Vector2 = p + push * knockback * falloff
						var clamped_np := Vector2(clampf(np.x, 8.0, max_w), clampf(np.y, 8.0, max_h))
						var nt_k: Vector2i = world.world_to_tile(clamped_np)
						if str(a.get("species", "")) == "swarm" or world.is_walkable(nt_k.x, nt_k.y):
							a["pos"] = clamped_np
							moved_or_died = true
					if float(a["hp"]) <= 0.0:
						_finalize_non_combat_kill(a)
						moved_or_died = true
					elif not deed_if_survive.is_empty():
						add_agent_deed(a, deed_if_survive)
					hits += 1
	if moved_or_died:
		_hash_dirty = true
	if city_dmg > 0.0:
		for c: Dictionary in cities:
			var ct: Vector2i = c["tile"]
			var cwp: Vector2 = world.tile_to_world(ct.x, ct.y)
			if center.distance_squared_to(cwp) <= (radius + 24.0) * (radius + 24.0):
				c["under_siege"] = true
				c["siege_timer"] = 3.5
				c["siege_flash"] = 1.0
				if attacker_kid >= 0 and int(c["kingdom_id"]) != attacker_kid:
					_siege_city(c, attacker_kid, city_dmg)
				else:
					c["hp"] = maxf(18.0, float(c["hp"]) - city_dmg)
	return hits


func _heal_units_and_cities(center: Vector2, radius: float, unit_heal: float, city_heal: float, deed_text: String = "", mood_set: String = "") -> void:
	var r2: float = radius * radius
	for a: Dictionary in agents:
		if float(a["hp"]) > 0.0 and center.distance_squared_to(a["pos"] as Vector2) <= r2:
			a["hp"] = minf(float(a["max_hp"]), float(a["hp"]) + unit_heal)
			if not mood_set.is_empty():
				a["mood"] = mood_set
			if not deed_text.is_empty():
				add_agent_deed(a, deed_text)
	for c: Dictionary in cities:
		var ct: Vector2i = c["tile"]
		if center.distance_squared_to(world.tile_to_world(ct.x, ct.y)) <= r2:
			c["hp"] = minf(float(c["max_hp"]), float(c["hp"]) + city_heal)


func _trigger_random_world_event() -> void:
	var roll: int = rng.randi() % 5
	match roll:
		0:
			trigger_world_event("golden_age")
		1:
			if kingdoms.size() < _max_kingdoms_for_size() and cities.size() >= 8:
				var target_city: Dictionary = {}
				for c: Dictionary in cities:
					if not bool(c["is_capital"]) and rng.randf() < 0.45:
						target_city = c
						break
				if not target_city.is_empty():
					var old_kid: int = int(target_city["kingdom_id"])
					var old_k: Dictionary = get_kingdom(old_kid)
					if not old_k.is_empty():
						var rebel_col := Color(rng.randf_range(0.35, 1.0), rng.randf_range(0.35, 1.0), rng.randf_range(0.35, 1.0))
						var rk: Dictionary = _create_kingdom("Free " + str(target_city["name"]), int(old_k["race"]), rebel_col)
						var new_kid: int = int(rk["id"])
						target_city["kingdom_id"] = new_kid
						target_city["is_capital"] = true
						rk["capital_id"] = int(target_city["id"])
						var t_tile: Vector2i = target_city["tile"]
						var rwp: Vector2 = world.tile_to_world(t_tile.x, t_tile.y)
						capital_pos_map[new_kid] = rwp
						_claim_rebel_territory(target_city, old_kid, new_kid)
						set_relation(new_kid, old_kid, Relation.WAR)
						_log("Y%d: Rebellion! %s broke free!" % [year, str(target_city["name"])], Color(1.0, 0.56, 0.22), rwp, "flame")
						sound_cue.emit("alert")
		2:
			trigger_world_event("apex")
		3:
			trigger_world_event("champion")
		4:
			trigger_world_event("meteor")


func _claim_rebel_territory(c: Dictionary, old_kid: int, new_kid: int) -> void:
	var cp: Vector2i = c["tile"]
	var rad: int = int(c["radius"]) + 4
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var tx: int = cp.x + dx
			var ty: int = cp.y + dy
			if world.in_bounds(tx, ty):
				var idx: int = ty * world.map_w + tx
				if dx * dx + dy * dy <= rad * rad and (world.owner_grid[idx] == old_kid or (dx == 0 and dy == 0)):
					world.owner_grid[idx] = new_kid
	var cid: int = int(c["id"])
	var c_wp: Vector2 = world.tile_to_world(cp.x, cp.y)
	for b: Dictionary in buildings:
		if int(b["city_id"]) == cid:
			b["kingdom_id"] = new_kid
	for a: Dictionary in agents:
		if int(a["city_id"]) == cid:
			a["kingdom_id"] = new_kid
			# Bug #10 fix: clear stale duel/swing & rally back to captured/rebel city center
			a["combat_target_id"] = -1
			a["atk_timer"] = 0.0
			a["target"] = c_wp + Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-40.0, 40.0))
	border_dirty = true
	minimap_dirty = true
	hud_dirty = true


func _rebuild_spatial_hash(agent_count: int) -> void:
	for b_idx: int in _dirty_buckets:
		(_hash_buckets[b_idx] as Array).clear()
	_dirty_buckets.clear()
	_agent_idx_by_id.clear()
	for i in range(agent_count):
		var a: Dictionary = agents[i]
		_agent_idx_by_id[int(a["id"])] = i
		var p: Vector2 = a["pos"]
		var cx: int = clampi(int(p.x / HASH_CELL_PX), 0, HASH_W - 1)
		var cy: int = clampi(int(p.y / HASH_CELL_PX), 0, HASH_W - 1)
		var bi: int = cy * HASH_W + cx
		var bucket: Array = _hash_buckets[bi]
		if bucket.is_empty():
			_dirty_buckets.append(bi)
		bucket.append(i)
	_last_hash_agent_count = agent_count
	_hash_dirty = false


func _are_agents_hostile(my_kid: int, my_race: int, my_species: String, other: Dictionary) -> bool:
	var okid: int = int(other["kingdom_id"])
	if my_kid >= 0 and okid >= 0 and my_kid != okid:
		return get_relation(my_kid, okid) == Relation.WAR
	if my_kid >= 0 and my_race != Race.BLIGHT and str(other["species"]) == "apex_alpha":
		return true
	if my_species == "apex_alpha" and okid >= 0 and int(other["race"]) != Race.BLIGHT:
		return true
	return false


func _tick_agents(dt: float, is_fast: bool) -> void:
	_dead_indices.clear()
	var agent_count: int = agents.size()
	if agent_count == 0:
		_reset_agent_cursor()
		return
	var start_idx: int = clampi(_agent_tick_cursor, 0, agent_count - 1)
	if start_idx == 0 or _hash_dirty or _last_hash_agent_count != agent_count:
		_rebuild_spatial_hash(agent_count)
	if not is_finite(total_sim_time):
		total_sim_time = 0.0
	var has_deadline: bool = (_agent_slice_deadline_usec > 0)
	var processed: int = 0
	var next_cursor: int = 0
	var sliced_early: bool = false

	for i in range(start_idx, agent_count):
		if has_deadline and processed >= 16 and (processed & 15) == 0:
			if Time.get_ticks_usec() >= _agent_slice_deadline_usec:
				next_cursor = i
				sliced_early = true
				break
		processed += 1
		var a: Dictionary = agents[i]
		if float(a["hp"]) <= 0.0:
			_dead_indices.append(i)
			continue
		var role: String = str(a["role"])
		# Thermal optimization: stagger idle wildlife on 4x/8x BEFORE updating prev_pos or last_tick_t (prevents snap!)
		if is_fast and role == "wildlife" and int(a["combat_target_id"]) < 0 and float(a["flash"]) <= 0.0 and ((i & 1) != (_tick_parity & 1)):
			continue
		var last_t: float = float(a.get("last_tick_t", total_sim_time - dt))
		if not is_finite(last_t):
			last_t = total_sim_time - dt
		var eff_dt: float = clampf(total_sim_time - last_t, dt, 0.50)
		a["last_tick_t"] = total_sim_time
		var cd_a: float = float(a.get("cooldown", 0.0))
		if cd_a > 0.0:
			a["cooldown"] = maxf(0.0, cd_a - eff_dt)
		var atk_a: float = float(a.get("atk_timer", 0.0))
		if atk_a > 0.0:
			a["atk_timer"] = maxf(0.0, atk_a - eff_dt)
		var fl_a: float = float(a.get("flash", 0.0))
		if fl_a > 0.0:
			a["flash"] = maxf(0.0, fl_a - eff_dt * 3.0)
		if float(a.get("rally_cd", 0.0)) > 0.0:
			a["rally_cd"] = maxf(0.0, float(a["rally_cd"]) - eff_dt)

		var pos: Vector2 = a["pos"] as Vector2
		var my_kid: int = int(a["kingdom_id"])
		var my_race: int = int(a["race"])
		var my_species: String = str(a["species"])
		var is_king_r: bool = (role == "king")
		var is_combat_role: bool = (role == "soldier" or role == "hero" or role == "captain" or is_king_r)

		# Status effects (burn, poison, slow, stagger)
		var slow_mult: float = 1.0
		var burn_t: float = float(a.get("burn_t", 0.0))
		if burn_t > 0.0:
			burn_t = maxf(0.0, burn_t - eff_dt)
			a["burn_t"] = burn_t
			a["hp"] = float(a["hp"]) - 3.6 * eff_dt
			if (not is_fast) and (_tick_parity & 7) == (i & 7):
				visual_fx_cue.emit("burn", pos + Vector2(0.0, -8.0), Color(1.0, 0.52, 0.14))
		var poison_t: float = float(a.get("poison_t", 0.0))
		if poison_t > 0.0:
			poison_t = maxf(0.0, poison_t - eff_dt)
			a["poison_t"] = poison_t
			a["hp"] = float(a["hp"]) - 2.6 * eff_dt
			if (not is_fast) and (_tick_parity & 7) == (i & 7):
				visual_fx_cue.emit("poison", pos + Vector2(0.0, -8.0), Color(0.58, 0.96, 0.28))
		var slow_t: float = float(a.get("slow_t", 0.0))
		if slow_t > 0.0:
			slow_t = maxf(0.0, slow_t - eff_dt)
			a["slow_t"] = slow_t
			slow_mult = 0.62
		var stagger_t: float = float(a.get("stagger_t", 0.0))
		if stagger_t > 0.0:
			a["stagger_t"] = maxf(0.0, stagger_t - eff_dt)
		if float(a["hp"]) <= 0.0:
			_finalize_non_combat_kill(a)
			_dead_indices.append(i)
			continue

		if weather_creed.is_agent_held(int(a["id"])):
			a["prev_pos"] = a["pos"]
			a["anim_state"] = "idle"
			continue

		if ((int(a["id"]) + _sim_tick_counter) & 3) == 0:
			weather_creed.tick_agent_v15(self, world, city_map, a, minf(eff_dt * 4.0, 1.0))

		var step_dt: float = minf(eff_dt * 2.0, 0.50) if (is_fast and role == "wildlife" and int(a["combat_target_id"]) < 0 and float(a["flash"]) <= 0.0) else eff_dt
		var eval_ai: bool = (not is_fast) or ((i & 1) == _rr_parity)
		var traits: Array = a.get("traits", []) as Array
		var is_pacifist: bool = traits.has("PACIFIST")
		var is_berserker: bool = traits.has("BERSERKER")
		var wpn_id: String = str(a.get("weapon_id", "sword"))
		var wpn: Dictionary = WEAPONS.get(wpn_id, WEAPONS["sword"]) as Dictionary
		var wpn_range: float = float(wpn.get("range", 28.0))
		var stats_d: Dictionary = a.get("stats", {}) as Dictionary

		# Throttled passive trait ticks + needs (energy, hunger, morale) + reactive mood updates
		var p_timer: float = float(a.get("passive_timer", 1.5)) - step_dt
		if p_timer <= 0.0:
			a["passive_timer"] = 2.4
			var in_home_city: bool = false
			var hc_need: Dictionary = get_city(int(a.get("city_id", -1)))
			if not hc_need.is_empty():
				var hct_n: Vector2i = hc_need["tile"] as Vector2i
				in_home_city = pos.distance_squared_to(world.tile_to_world(hct_n.x, hct_n.y)) <= 120.0 * 120.0
			var cur_en: float = float(a.get("energy", 95.0))
			var cur_hu: float = float(a.get("hunger", 90.0))
			var cur_mo: float = float(a.get("morale", 75.0))
			if str(a.get("goal", "")) == "REST" or in_home_city:
				cur_en = minf(100.0, cur_en + 11.0)
				cur_hu = minf(100.0, cur_hu + 8.0)
				cur_mo = minf(100.0, cur_mo + 5.0)
				if float(a["hp"]) < float(a["max_hp"]) and in_home_city:
					a["hp"] = minf(float(a["max_hp"]), float(a["hp"]) + 3.5)
			else:
				cur_en = maxf(18.0, cur_en - 1.8)
				cur_hu = maxf(22.0, cur_hu - 1.1)
			if int(a["combat_target_id"]) >= 0 and not is_berserker:
				var hp_pct_m: float = float(a["hp"]) / maxf(float(a["max_hp"]), 1.0)
				if hp_pct_m < 0.35:
					cur_mo = maxf(5.0, cur_mo - 9.0)
			a["energy"] = cur_en
			a["hunger"] = cur_hu
			a["morale"] = cur_mo
			stats_d["mor"] = clampi(int(round(cur_mo)), 10, 100)

			if traits.has("BLESSED") and float(a["hp"]) < float(a["max_hp"]):
				a["hp"] = minf(float(a["max_hp"]), float(a["hp"]) + 5.0)
			if traits.has("GREEDY") and my_kid >= 0:
				var gk_p: Dictionary = get_kingdom(my_kid)
				if not gk_p.is_empty():
					gk_p["gold"] = float(gk_p["gold"]) + 2.5
					visual_fx_cue.emit("coin", pos + Vector2(0.0, -14.0), Color(1.0, 0.86, 0.28))
			if is_pacifist and my_kid >= 0:
				var pk_p: Dictionary = get_kingdom(my_kid)
				if not pk_p.is_empty():
					pk_p["food"] = float(pk_p["food"]) + 1.5
			if (traits.has("HEALER") or str(a.get("tactical_role", "")) == TacticalRoleSystem.ROLE_SUPPORT) and my_kid >= 0:
				var hcx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
				var hcy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
				var h_bucket: Array = _hash_buckets[hcy * HASH_W + hcx]
				var best_ally_idx: int = -1
				var lowest_ratio: float = 0.92
				for hj_var in h_bucket:
					var hj: int = int(hj_var)
					if hj == i or hj < 0 or hj >= agent_count:
						continue
					var ally: Dictionary = agents[hj]
					if int(ally["kingdom_id"]) != my_kid or float(ally["hp"]) <= 0.0:
						continue
					if pos.distance_squared_to(ally["pos"] as Vector2) <= 64.0 * 64.0:
						var ratio: float = float(ally["hp"]) / maxf(float(ally["max_hp"]), 1.0)
						if ratio < lowest_ratio:
							lowest_ratio = ratio
							best_ally_idx = hj
				if best_ally_idx >= 0:
					var ha: Dictionary = agents[best_ally_idx]
					ha["hp"] = minf(float(ha["max_hp"]), float(ha["hp"]) + 10.0)
					ha["morale"] = minf(100.0, float(ha.get("morale", 70.0)) + 6.0)
					ha["poison_t"] = 0.0
					if str(ha.get("mood", "")) != "Inspired":
						ha["mood"] = "Joyful"
					visual_fx_cue.emit("heal", (ha["pos"] as Vector2) + Vector2(0.0, -10.0), Color(0.38, 0.98, 0.58))
			# Builders repair damaged home city HP when nearby!
			if role == "builder" and not hc_need.is_empty() and in_home_city:
				var chp_r: float = float(hc_need.get("hp", 100.0))
				var cmax_r: float = float(hc_need.get("max_hp", 140.0))
				if chp_r < cmax_r and not bool(hc_need.get("under_siege", false)):
					hc_need["hp"] = minf(cmax_r, chp_r + 12.0)
					visual_fx_cue.emit("heal", pos + Vector2(0.0, -8.0), Color(0.95, 0.84, 0.42))
			# Monarch passive royal presence: boost nearby allies' morale at the capital plaza!
			if is_king_r and my_kid >= 0 and in_home_city:
				var kcx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
				var kcy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
				var k_bkt: Array = _hash_buckets[kcy * HASH_W + kcx]
				var k_insp: int = 0
				for kj_v in k_bkt:
					if k_insp >= 6:
						break
					var kj: int = int(kj_v)
					if kj == i or kj < 0 or kj >= agent_count:
						continue
					var subj: Dictionary = agents[kj]
					if int(subj["kingdom_id"]) == my_kid and float(subj["hp"]) > 0.0:
						subj["morale"] = minf(100.0, float(subj.get("morale", 72.0)) + 5.0)
						k_insp += 1
			var hp_ratio_m: float = float(a["hp"]) / maxf(float(a["max_hp"]), 1.0)
			if hp_ratio_m < 0.34:
				a["mood"] = "Shaken" if cur_mo < 35.0 else "Wounded"
			elif is_berserker or int(a["combat_target_id"]) >= 0:
				a["mood"] = "Furious"
			elif cur_mo >= 88.0:
				a["mood"] = "Inspired" if bool(a["is_hero"]) else "Joyful"
			elif str(a.get("mood", "")) != "Inspired":
				a["mood"] = "Joyful" if traits.has("BLESSED") else "Content"
		else:
			a["passive_timer"] = p_timer

		# Check tactical morale retreat + v16.3.0 Clever World NPC self-preservation & healer seeking
		var hp_frac: float = float(a["hp"]) / maxf(float(a["max_hp"]), 1.0)
		var morale_v: float = float(a.get("morale", 75.0))
		var my_quirk_id: String = str(a.get("quirk_id", ""))
		var is_civilian_role: bool = (role == "citizen" or role == "builder")
		var local_hostiles: int = 0
		var local_allies: int = 0
		var near_healer_pos := Vector2(-1.0, -1.0)
		var near_hostile_civ: bool = false
		var need_local_scan: bool = (is_civilian_role and eval_ai and ((not is_fast) or ((i & 1) == (_tick_parity & 1)))) or (is_combat_role and hp_frac < 0.36 and my_kid >= 0)
		if need_local_scan:
			var scx_l: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
			var scy_l: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
			var bkt_l: Array = _hash_buckets[scy_l * HASH_W + scx_l]
			var chk_l: int = 0
			for lj_v in bkt_l:
				if chk_l >= 10:
					break
				var lj: int = int(lj_v)
				if lj == i or lj < 0 or lj >= agent_count:
					continue
				chk_l += 1
				var lo_d: Dictionary = agents[lj]
				if float(lo_d["hp"]) <= 0.0:
					continue
				var lo_r: String = str(lo_d["role"])
				var lo_d2: float = pos.distance_squared_to(lo_d["pos"] as Vector2)
				if is_civilian_role:
					if lo_d2 <= 72.0 * 72.0 and (lo_r == "soldier" or lo_r == "hero" or lo_r == "captain" or lo_r == "king") and _are_agents_hostile(my_kid, my_race, my_species, lo_d):
						near_hostile_civ = true
						break
				elif lo_d2 <= 108.0 * 108.0:
					if int(lo_d["kingdom_id"]) == my_kid:
						local_allies += 1
						var lo_tr: Array = lo_d.get("traits", []) as Array
						if (lo_tr.has("HEALER") or str(lo_d.get("quirk_id", "")) == "hibernation_bloom") and near_healer_pos.x < 0.0:
							near_healer_pos = lo_d["pos"] as Vector2
					elif _are_agents_hostile(my_kid, my_race, my_species, lo_d):
						local_hostiles += 1
		var should_flee: bool = (
			(is_civilian_role and near_hostile_civ and my_kid >= 0)
			or (
				is_combat_role
				and not is_berserker
				and not is_king_r
				and my_kid >= 0
				and (
					hp_frac < 0.24
					or (hp_frac < 0.34 and local_hostiles > local_allies + 1)
					or (morale_v < 22.0 and hp_frac < 0.55)
				)
			)
		)
		# v16.3.0 World Inconvenient Powers passive ticks (blood_covenant burn, hibernation_bloom heal, toxic_trail)
		if my_quirk_id == "blood_covenant" and int(a["combat_target_id"]) >= 0 and hp_frac > 0.20:
			a["hp"] = maxf(float(a["max_hp"]) * 0.12, float(a["hp"]) - float(a["max_hp"]) * 0.014 * eff_dt)
		elif my_quirk_id == "hibernation_bloom" and hp_frac < 0.52 and float(a.get("bloom_cd", 0.0)) <= 0.0:
			a["bloom_cd"] = 12.0
			a["hp"] = minf(float(a["max_hp"]), float(a["hp"]) + float(a["max_hp"]) * 0.18)
			a["stagger_t"] = maxf(float(a.get("stagger_t", 0.0)), 1.0)
			visual_fx_cue.emit("heal", pos + Vector2(0.0, -8.0), Color(0.46, 0.94, 0.52))
		if float(a.get("bloom_cd", 0.0)) > 0.0:
			a["bloom_cd"] = maxf(0.0, float(a["bloom_cd"]) - eff_dt)
		if float(a.get("q_shell_cd", 0.0)) > 0.0:
			a["q_shell_cd"] = maxf(0.0, float(a["q_shell_cd"]) - eff_dt)

		var combat_target_pos := Vector2(-1, -1)
		var combat_target_idx: int = -1
		var nem_id: int = int(a.get("nemesis_id", -1))

		# Monarchs only engage in combat if their capital is besieged or hostiles threaten the capital!
		var king_can_sally: bool = true
		if is_king_r and my_kid >= 0:
			var k_cap_pos: Vector2 = capital_pos_map.get(my_kid, pos) as Vector2
			var k_cap_c: Dictionary = get_city(int(a.get("city_id", -1)))
			var cap_besieged: bool = (not k_cap_c.is_empty()) and bool(k_cap_c.get("under_siege", false))
			king_can_sally = cap_besieged or pos.distance_squared_to(k_cap_pos) <= 165.0 * 165.0

		if (not should_flee) and is_combat_role and king_can_sally and not is_pacifist:
			if eval_ai:
				var aggro_r2: float = AGGRO_RANGE_SQ * (1.35 if wpn_range > 50.0 else 1.0)
				if is_king_r:
					aggro_r2 = 150.0 * 150.0
				var my_doc_id: String = str(a.get("doctrine_id", ""))
				var is_assassin_like: bool = (my_doc_id == "shadow_guild" or wpn_id == "dagger" or wpn_range > 55.0)
				var is_protector_like: bool = (my_doc_id == "iron_bulwark" or role == "captain" or str(a.get("quirk_id", "")) == "gravity_magnet")
				var my_cap_p: Vector2 = capital_pos_map.get(my_kid, pos) as Vector2 if my_kid >= 0 else pos
				var best_score: float = -1000000.0
				var cx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
				var cy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
				for by in range(maxi(cy - 2, 0), mini(cy + 2, HASH_W - 1) + 1):
					var row_off: int = by * HASH_W
					for bx in range(maxi(cx - 2, 0), mini(cx + 2, HASH_W - 1) + 1):
						var bucket: Array = _hash_buckets[row_off + bx]
						for j_var in bucket:
							var j: int = int(j_var)
							if j == i or j < 0 or j >= agent_count:
								continue
							var other: Dictionary = agents[j]
							if float(other["hp"]) <= 0.0 or str(other["role"]) == "farm":
								continue
							if _are_agents_hostile(my_kid, my_race, my_species, other):
								var o_pos: Vector2 = other["pos"] as Vector2
								var d2: float = pos.distance_squared_to(o_pos)
								if d2 < aggro_r2:
									var score: float = -d2
									if int(other["id"]) == nem_id:
										score += 6400.0 # grudge priority!
									if bool(other.get("is_hero", false)):
										score += 1400.0
									# Role-aware target scoring: assassins/ranged finish wounded & healers; tanks protect capital/sovereign
									var o_hp_r: float = float(other["hp"]) / maxf(float(other["max_hp"]), 1.0)
									if is_assassin_like and o_hp_r < 0.45:
										score += 2400.0
									if is_assassin_like and ((other.get("traits", []) as Array).has("HEALER") or str(other.get("quirk_id", "")) == "hibernation_bloom"):
										score += 2000.0
									if is_protector_like and my_kid >= 0 and o_pos.distance_squared_to(my_cap_p) <= 140.0 * 140.0:
										score += 2600.0
									if str(other.get("tactical_role", "")) == TacticalRoleSystem.ROLE_TANK and int(other.get("combat_target_id", -1)) >= 0:
										score += 1600.0 # Frontline Tank taunt aggro pull!
									if float(other.get("stagger_t", 0.0)) > 0.0:
										score += 1800.0
									if score > best_score:
										best_score = score
										combat_target_pos = o_pos
										combat_target_idx = j
				a["combat_target_id"] = int(agents[combat_target_idx]["id"]) if combat_target_idx >= 0 else -1
			else:
				var prev_tid: int = int(a["combat_target_id"])
				if prev_tid >= 0 and _agent_idx_by_id.has(prev_tid):
					var p_idx: int = int(_agent_idx_by_id[prev_tid])
					if p_idx != i and p_idx >= 0 and p_idx < agent_count:
						var p_other: Dictionary = agents[p_idx]
						if float(p_other["hp"]) > 0.0 and str(p_other["role"]) != "farm" and _are_agents_hostile(my_kid, my_race, my_species, p_other):
							var pd2: float = pos.distance_squared_to(p_other["pos"] as Vector2)
							if pd2 <= AGGRO_RANGE_SQ * 1.45:
								combat_target_idx = p_idx
								combat_target_pos = p_other["pos"] as Vector2
							else:
								a["combat_target_id"] = -1
						else:
							a["combat_target_id"] = -1
					else:
						a["combat_target_id"] = -1
				elif prev_tid >= 0:
					a["combat_target_id"] = -1

		if stagger_t > 0.0:
			a["prev_pos"] = a["pos"]
			a["anim_state"] = "idle"
			continue

		if should_flee:
			a["combat_target_id"] = -1
			if near_healer_pos.x >= 0.0 and is_combat_role:
				a["target"] = near_healer_pos
				a["goal"] = "FLEE"
				a["goal_label"] = "Seeking Healer"
			else:
				var flee_c: Dictionary = get_city(int(a.get("city_id", -1)))
				if not flee_c.is_empty():
					var fct: Vector2i = flee_c["tile"] as Vector2i
					a["target"] = world.tile_to_world(fct.x, fct.y)
					a["goal"] = "FLEE"
					a["goal_label"] = "Fleeing to %s" % str(flee_c["name"])
		elif combat_target_idx >= 0:
			var foe_ref: Dictionary = agents[combat_target_idx]
			var foe_nm: String = str(foe_ref.get("name", "Foe"))
			a["goal"] = "VENGEANCE" if int(foe_ref["id"]) == nem_id else "DUEL"
			a["goal_label"] = ("Avenging vs %s" % foe_nm) if int(foe_ref["id"]) == nem_id else ("Fighting %s" % foe_nm)
			var dist: float = pos.distance_to(combat_target_pos)
			# Hero / Sovereign / Captain O(bucket) Rally War-Cry when engaging alongside allies!
			if (bool(a["is_hero"]) or bool(a.get("is_captain", false)) or is_king_r) and float(a.get("rally_cd", 0.0)) <= 0.0:
				a["rally_cd"] = 16.0
				visual_fx_cue.emit("rally", pos, kingdom_color_map.get(my_kid, Color(1.0, 0.86, 0.36)) as Color)
				a["morale"] = minf(100.0, float(a.get("morale", 75.0)) + 16.0)
				if my_kid >= 0:
					var rcx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
					var rcy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
					var r_bkt: Array = _hash_buckets[rcy * HASH_W + rcx]
					var rallied: int = 0
					for rj_v in r_bkt:
						if rallied >= 8:
							break
						var rj: int = int(rj_v)
						if rj == i or rj < 0 or rj >= agent_count:
							continue
						var ally_r: Dictionary = agents[rj]
						if int(ally_r["kingdom_id"]) == my_kid and float(ally_r["hp"]) > 0.0:
							ally_r["morale"] = minf(100.0, float(ally_r.get("morale", 70.0)) + 14.0)
							ally_r["hp"] = minf(float(ally_r["max_hp"]), float(ally_r["hp"]) + float(ally_r["max_hp"]) * 0.08)
							ally_r["mood"] = "Inspired"
							rallied += 1
			if dist <= wpn_range:
				a["facing"] = (combat_target_pos - pos).normalized()
				if float(a["cooldown"]) <= 0.0:
					_execute_weapon_attack(a, foe_ref, wpn, wpn_id, i, agent_count)
				# Ranged skirmish kite with tangential sidestep when foe closes dangerously near!
				if wpn_range > 60.0 and dist < 44.0:
					var kite_dir: Vector2 = (pos - combat_target_pos).normalized()
					var side_sign: float = 1.0 if ((int(a["id"]) & 1) == 0) else -1.0
					var perp_k := Vector2(-kite_dir.y, kite_dir.x) * side_sign * 0.45
					a["target"] = pos + (kite_dir + perp_k).normalized() * 44.0
				else:
					a["target"] = pos
			else:
				a["target"] = combat_target_pos
		elif eval_ai:
			if is_combat_role and (not is_king_r) and my_kid >= 0 and float(a["cooldown"]) <= 0.0:
				var near_ec: Dictionary = _find_enemy_city_in_range(my_kid, pos, maxf(48.0, wpn_range * 0.65))
				if not near_ec.is_empty():
					a["cooldown"] = float(wpn.get("cd", ATTACK_COOLDOWN))
					a["atk_timer"] = ATTACK_LUNGE_TIME
					a["anim_state"] = "attack"
					a["goal"] = "RAID"
					a["goal_label"] = "Besieging %s" % str(near_ec["name"])
					_siege_city(near_ec, my_kid, float(a["dmg"]) * float(wpn.get("dmg_mult", 1.0)) * 1.05)
			if float(a.get("water_recover_t", 0.0)) <= 0.0:
				var think_step: float = eff_dt * 2.0 if is_fast else eff_dt
				a["think_timer"] = float(a["think_timer"]) - think_step
				if float(a["think_timer"]) <= 0.0:
					_evaluate_agent_goal(a, pos, role, my_kid, my_race, traits, nem_id)

		# Stamp prev_pos & tick_gen ONLY when this agent actually executes its movement step!
		a["prev_pos"] = a["pos"]
		a["tick_gen"] = _sim_tick_counter
		_steer_agent_smooth(a, pos, i, agent_count, my_species, my_race, role, slow_mult, step_dt)

	var removed_any: bool = false
	for di in range(_dead_indices.size() - 1, -1, -1):
		var rem_i: int = _dead_indices[di]
		if rem_i >= 0 and rem_i < agents.size():
			agents.remove_at(rem_i)
			removed_any = true
			if rem_i < next_cursor:
				next_cursor -= 1
	if removed_any or sliced_early:
		_hash_dirty = true
	if sliced_early and agents.size() > 0:
		_agent_tick_cursor = clampi(next_cursor, 0, agents.size() - 1)
		_agent_slice_in_progress = true
	else:
		_agent_tick_cursor = 0
		_agent_slice_in_progress = false


func _execute_weapon_attack(a: Dictionary, foe: Dictionary, wpn: Dictionary, wpn_id: String, self_idx: int, agent_count: int) -> void:
	var pos: Vector2 = a["pos"] as Vector2
	var foe_pos: Vector2 = foe["pos"] as Vector2
	var dist: float = maxf(pos.distance_to(foe_pos), 1.0)
	var dir: Vector2 = (foe_pos - pos) / dist
	var my_kid: int = int(a["kingdom_id"])
	var my_race: int = int(a["race"])
	var traits: Array = a.get("traits", []) as Array
	var stats_a: Dictionary = a.get("stats", {}) as Dictionary
	var stats_f: Dictionary = foe.get("stats", {}) as Dictionary
	var agi_a: float = float(stats_a.get("agi", 10))
	var str_a: float = float(stats_a.get("str", 10))
	var int_a: float = float(stats_a.get("int", 10))
	var cd_scale: float = clampf(1.0 - (agi_a - 10.0) * 0.015, 0.72, 1.12)
	var rain_ranged_pen: float = 1.12 if (weather_creed.weather_state == WeatherCreedHelper.WeatherState.RAIN_STORM and float(wpn.get("range", 28.0)) > 60.0) else 1.0
	a["cooldown"] = float(wpn.get("cd", ATTACK_COOLDOWN)) * cd_scale * rain_ranged_pen
	a["atk_timer"] = ATTACK_LUNGE_TIME
	a["anim_state"] = "attack"

	# Check defender parry/block chance (readable sword-clashes in World battles!)
	var foe_wpn_id: String = str(foe.get("weapon_id", "sword"))
	var foe_wpn: Dictionary = WEAPONS.get(foe_wpn_id, WEAPONS["sword"]) as Dictionary
	var foe_doc_id: String = str(foe.get("doctrine_id", ""))
	var foe_doc_mit: float = 0.0
	if not foe_doc_id.is_empty():
		foe_doc_mit = float(_Doctrine.get_doctrine(foe_doc_id).get("world_mods", {}).get("mitigation", 0.0))
	var parry_ch: float = float(foe_wpn.get("parry", 0.06)) + float(stats_f.get("agi", 10)) * 0.005 + foe_doc_mit * 0.35 - float(wpn.get("pierce", 0.0)) * 0.22
	if float(foe.get("stagger_t", 0.0)) <= 0.0 and dist < 52.0 and rng.randf() < clampf(parry_ch, 0.04, 0.34):
		foe["flash"] = 0.65
		foe["morale"] = minf(100.0, float(foe.get("morale", 70.0)) + 4.0)
		visual_fx_cue.emit("parry", (pos + foe_pos) * 0.5 + Vector2(0.0, -8.0), Color(0.86, 0.94, 1.0))
		return

	var mk_tech: Dictionary = get_kingdom(my_kid)
	var tech_mult: float = 1.0 + (float(int(mk_tech["tech"])) * 0.12 if not mk_tech.is_empty() else 0.0)
	var stat_mult: float = 1.0 + (str_a - 10.0) * 0.022 if float(wpn.get("range", 28.0)) < 60.0 else (1.0 + (agi_a + int_a * 0.5 - 14.0) * 0.018)
	var crit_ch: float = float(wpn.get("crit", 0.12)) + (agi_a * 0.005)
	var is_crit: bool = rng.randf() < clampf(crit_ch, 0.05, 0.52)
	var crit_mult: float = 1.65 if is_crit else 1.0
	var era_dmg_mult: float = float(weather_creed.get_era_modifiers(era_name).get("combat_dmg", 1.0))
	# Armor / VIT / Gear / Doctrine mitigation for longer, readable world skirmishes
	var vit_f: float = float(stats_f.get("vit", 10))
	var foe_gt: int = int(foe.get("gear_tier", 0))
	var foe_role: String = str(foe.get("role", "citizen"))
	var armor_mit: float = clampf(
		foe_doc_mit
		+ maxf(0.0, (vit_f - 8.0) * 0.012)
		+ float(foe_gt) * 0.035
		+ (0.08 if foe_role == "king" else (0.04 if bool(foe.get("is_hero", false)) else 0.0))
		- float(wpn.get("pierce", 0.0)) * 0.18,
		0.0,
		0.52
	)
	# v16.3.0 World Inconvenient Powers offensive & reactive hooks
	var q_att: String = str(a.get("quirk_id", ""))
	var q_foe: String = str(foe.get("quirk_id", ""))
	var q_dmg_mult: float = 1.0
	if q_att == "blood_covenant":
		q_dmg_mult *= 1.30
	elif q_att == "overheat_recoil":
		var q_shots: int = int(a.get("q_shots", 0)) + 1
		a["q_shots"] = q_shots
		q_dmg_mult *= 1.28
		if q_shots % 3 == 0:
			a["stagger_t"] = maxf(float(a.get("stagger_t", 0.0)), 0.75)
	elif q_att == "whirlwind_dizzy" and rng.randf() < 0.30:
		q_dmg_mult *= 1.22
		a["stagger_t"] = maxf(float(a.get("stagger_t", 0.0)), 0.55)
	elif q_att == "unstable_blink" and rng.randf() < 0.25:
		is_crit = true
		crit_mult = 1.65
		a["stagger_t"] = maxf(float(a.get("stagger_t", 0.0)), 0.35)
	elif q_att == "momentum_curse":
		q_dmg_mult *= 1.24
	if q_foe == "glass_aegis":
		if float(foe.get("q_shell_cd", 0.0)) <= 0.0:
			armor_mit = minf(0.58, armor_mit + 0.25)
			if is_crit:
				foe["q_shell_cd"] = 6.0
				a["hp"] = maxf(1.0, float(a["hp"]) - 10.0)
	var dealt: float = float(a["dmg"]) * float(wpn.get("dmg_mult", 1.0)) * tech_mult * clampf(stat_mult, 0.85, 1.85) * crit_mult * era_dmg_mult * q_dmg_mult * (1.20 if bool(a["is_hero"]) else 1.0) * (1.0 - armor_mit)
	dealt = maxf(2.0, dealt)
	# v16.4.0 O(bucket) Tank Guardian Damage Share (20% redirected to nearest living allied Tank within 64px)
	var foe_kid_t: int = int(foe.get("kingdom_id", -1))
	if foe_kid_t >= 0 and str(foe.get("tactical_role", "")) != TacticalRoleSystem.ROLE_TANK and foe_role != "farm" and foe_role != "wildlife":
		var gcx: int = clampi(int(foe_pos.x / HASH_CELL_PX), 0, HASH_W - 1)
		var gcy: int = clampi(int(foe_pos.y / HASH_CELL_PX), 0, HASH_W - 1)
		var g_bkt: Array = _hash_buckets[gcy * HASH_W + gcx]
		for gj_v in g_bkt:
			var gj: int = int(gj_v)
			if gj < 0 or gj >= agent_count:
				continue
			var guard_a: Dictionary = agents[gj]
			if int(guard_a["kingdom_id"]) != foe_kid_t or float(guard_a["hp"]) <= 1.0:
				continue
			if str(guard_a.get("tactical_role", "")) != TacticalRoleSystem.ROLE_TANK:
				continue
			if foe_pos.distance_squared_to(guard_a["pos"] as Vector2) <= 64.0 * 64.0:
				var g_share: float = dealt * TacticalRoleSystem.TANK_GUARDIAN_SHARE
				dealt -= g_share
				guard_a["hp"] = maxf(1.0, float(guard_a["hp"]) - g_share)
				guard_a["flash"] = 0.45
				break
	var foe_was_alive: bool = float(foe["hp"]) > 0.0
	foe["hp"] = float(foe["hp"]) - dealt
	foe["flash"] = 1.0
	if q_att == "blood_covenant":
		a["hp"] = minf(float(a["max_hp"]), float(a["hp"]) + dealt * 0.38)
	elif q_att == "toxic_trail":
		foe["poison_t"] = maxf(float(foe.get("poison_t", 0.0)), 3.2)
		foe["slow_t"] = maxf(float(foe.get("slow_t", 0.0)), 1.6)
	elif q_att == "frozen_rage":
		foe["slow_t"] = maxf(float(foe.get("slow_t", 0.0)), 2.8)
		a["slow_t"] = maxf(float(a.get("slow_t", 0.0)), 0.7)
	elif q_att == "delayed_mortar" and rng.randf() < 0.28:
		foe["slow_t"] = maxf(float(foe.get("slow_t", 0.0)), 2.0)
	elif q_att == "gravity_magnet" and rng.randf() < 0.25:
		foe["stagger_t"] = maxf(float(foe.get("stagger_t", 0.0)), 0.35)
	if q_foe == "volatile_keg" and is_crit:
		a["hp"] = maxf(1.0, float(a["hp"]) - 14.0)
		visual_fx_cue.emit("crit", foe_pos + Vector2(0.0, -6.0), Color(1.0, 0.56, 0.18))

	# Record nemesis if struck hard!
	if foe_was_alive and float(foe["hp"]) > 0.0 and (is_crit or dealt >= float(foe["max_hp"]) * 0.20):
		foe["nemesis_id"] = int(a["id"])
		foe["nemesis_name"] = str(a.get("name", "Rival"))

	# Weapon-specific effects (knockback, stagger, burn, poison, slow, lifesteal)
	var kb: float = float(wpn.get("kb", 0.0)) * (1.35 if is_crit else 1.0)
	if kb > 1.0:
		var kpos: Vector2 = foe_pos + dir * kb
		var kt: Vector2i = world.world_to_tile(kpos)
		if world.is_walkable(kt.x, kt.y):
			foe["pos"] = Vector2(clampf(kpos.x, 8.0, float(world.world_w_px) - 8.0), clampf(kpos.y, 8.0, float(world.world_h_px) - 8.0))
	if wpn_id == "hammer" and (is_crit or rng.randf() < 0.35):
		foe["stagger_t"] = 0.65
		foe["morale"] = maxf(5.0, float(foe.get("morale", 70.0)) - 10.0)
	elif wpn_id == "staff":
		foe["burn_t"] = maxf(float(foe.get("burn_t", 0.0)), 3.2)
	elif wpn_id == "halberd":
		foe["slow_t"] = maxf(float(foe.get("slow_t", 0.0)), 2.8)
	elif wpn_id == "claws":
		foe["poison_t"] = maxf(float(foe.get("poison_t", 0.0)), 3.6)
		a["hp"] = minf(float(a["max_hp"]), float(a["hp"]) + dealt * 0.14)

	# Visual hit / slash / crit / projectile cues
	var hit_col: Color = Color(0.55, 1.0, 0.24) if (my_race == Race.BLIGHT or wpn_id == "claws") else (
		Color(0.52, 0.88, 1.0) if wpn_id == "halberd" else (
		Color(1.0, 0.56, 0.18) if wpn_id == "staff" else (
		Color(1.0, 0.90, 0.42) if (is_crit or bool(a["is_hero"])) else Color(1.0, 0.94, 0.84))))
	var hit_pos: Vector2 = (foe["pos"] as Vector2) + Vector2(0.0, -7.0)
	if is_crit:
		visual_fx_cue.emit("crit", hit_pos, hit_col)
	elif float(wpn.get("range", 28.0)) < 60.0:
		visual_fx_cue.emit("slash", (pos + foe_pos) * 0.5 + Vector2(0.0, -6.0), hit_col)
	else:
		visual_fx_cue.emit("hit", hit_pos, hit_col)

	var proj_kind: String = str(wpn.get("proj", ""))
	if projectiles.size() < MAX_PROJECTILES and (not proj_kind.is_empty() or str(a["species"]) == "acid_spitter"):
		var pk: String = "acid" if str(a["species"]) == "acid_spitter" else proj_kind
		var proj_dur: float = clampf(dist / 260.0, 0.16, 0.46)
		var arc_h: float = 24.0 if pk == "arrow" else (22.0 if pk == "acid" else (18.0 if pk == "fireball" else 6.0))
		projectiles.append({
			"kind": pk,
			"pos": pos,
			"start_pos": pos,
			"end_pos": foe_pos,
			"vel": dir * (dist / proj_dur),
			"arc_h": arc_h,
			"age": 0.0,
			"life": proj_dur,
			"ttl": proj_dur,
			"color": Color(0.55, 1.0, 0.22) if pk == "acid" else (Color(1.0, 0.52, 0.16) if pk == "fireball" else (Color(0.95, 0.88, 0.62) if pk == "arrow" else Color(0.92, 0.96, 1.0))),
		})

	# Cleave splash (Battleaxe / Frost Halberd / Firebrand Staff / Warhammer / Blight Claws)
	var cleave_max: int = int(wpn.get("cleave", 0))
	if cleave_max > 0:
		var cl_done: int = 0
		var c_min_x: int = clampi(int((foe_pos.x - 36.0) / HASH_CELL_PX), 0, HASH_W - 1)
		var c_max_x: int = clampi(int((foe_pos.x + 36.0) / HASH_CELL_PX), 0, HASH_W - 1)
		var c_min_y: int = clampi(int((foe_pos.y - 36.0) / HASH_CELL_PX), 0, HASH_W - 1)
		var c_max_y: int = clampi(int((foe_pos.y + 36.0) / HASH_CELL_PX), 0, HASH_W - 1)
		for cl_y in range(c_min_y, c_max_y + 1):
			if cl_done >= cleave_max:
				break
			var cl_row: int = cl_y * HASH_W
			for cl_x in range(c_min_x, c_max_x + 1):
				if cl_done >= cleave_max:
					break
				var cbk: Array = _hash_buckets[cl_row + cl_x]
				for cj_var in cbk:
					if cl_done >= cleave_max:
						break
					var cj: int = int(cj_var)
					if cj == self_idx or cj < 0 or cj >= agent_count:
						continue
					var splash: Dictionary = agents[cj]
					if int(splash["id"]) == int(foe["id"]) or float(splash["hp"]) <= 0.0 or str(splash["role"]) == "farm":
						continue
					if _are_agents_hostile(my_kid, my_race, str(a["species"]), splash):
						if foe_pos.distance_squared_to(splash["pos"] as Vector2) <= 36.0 * 36.0:
							var sp_alive: bool = float(splash["hp"]) > 0.0
							splash["hp"] = float(splash["hp"]) - dealt * 0.45
							splash["flash"] = 0.72
							if sp_alive and float(splash["hp"]) <= 0.0:
								_on_agent_kill(a, splash, mk_tech, traits, wpn, pos, false)
							if wpn_id == "staff":
								splash["burn_t"] = maxf(float(splash.get("burn_t", 0.0)), 2.2)
							elif wpn_id == "halberd":
								splash["slow_t"] = maxf(float(splash.get("slow_t", 0.0)), 2.0)
							cl_done += 1

	# Kill resolution, gear upgrades & deeds
	if foe_was_alive and float(foe["hp"]) <= 0.0:
		_on_agent_kill(a, foe, mk_tech, traits, wpn, pos)


func _on_agent_kill(a: Dictionary, foe: Dictionary, mk_tech: Dictionary, traits: Array, wpn: Dictionary, pos: Vector2, clear_target: bool = true) -> void:
	var my_kid: int = int(a["kingdom_id"])
	var role: String = str(a["role"])
	if clear_target:
		a["combat_target_id"] = -1
	var new_kills: int = int(a["kills"]) + 1
	a["kills"] = new_kills
	a["xp"] = int(a.get("xp", 0)) + 28
	a["morale"] = minf(100.0, float(a.get("morale", 75.0)) + 14.0)
	if int(foe["id"]) == int(a.get("nemesis_id", -1)):
		a["nemesis_id"] = -1
		a["nemesis_name"] = ""
		add_agent_deed(a, "Avenged vs %s" % str(foe.get("name", "Nemesis")))
		a["mood"] = "Inspired"
	total_deaths += 1
	weather_creed.on_agent_death(self, foe)
	_handle_sovereign_death_if_needed(foe)
	var cur_gt: int = int(a.get("gear_tier", 0))
	var target_gt: int = 4 if new_kills >= 10 else (3 if new_kills >= 6 else (2 if new_kills >= 3 else (1 if new_kills >= 1 else 0)))
	if target_gt > cur_gt:
		a["gear_tier"] = target_gt
		a["dmg"] = float(a["dmg"]) + 2.5
		a["max_hp"] = float(a["max_hp"]) + 8.0
		a["hp"] = minf(float(a["max_hp"]), float(a["hp"]) + 12.0)
		add_agent_deed(a, "Forged %s %s" % [GEAR_NAMES[target_gt], str(wpn.get("name", "Blade"))])
	var foe_name: String = str(foe.get("name", "a foe"))
	add_agent_deed(a, "Slayed %s" % foe_name)
	if str(foe.get("species", "")) == "apex_alpha":
		_unlock_milestone("apex_slain", "Apex Slain", "%s defeated the Apex Alpha!" % str(a.get("name", "Champion")), foe["pos"] as Vector2)
	if new_kills >= 10:
		_unlock_milestone("mythic_legend", "Mythic Legend", "%s claimed 10+ foes!" % str(a.get("name", "Champion")), pos)
	visual_fx_cue.emit("kill", foe["pos"] as Vector2, kingdom_color_map.get(int(foe["kingdom_id"]), Color(0.95, 0.45, 0.35)) as Color)
	if traits.has("GREEDY") and not mk_tech.is_empty():
		mk_tech["gold"] = float(mk_tech["gold"]) + 3.5
	var okid_dead: int = int(foe["kingdom_id"])
	var wkey: String = "%d_%d" % [mini(my_kid, okid_dead), maxi(my_kid, okid_dead)]
	if active_wars.has(wkey):
		var wd: Dictionary = active_wars[wkey] as Dictionary
		wd["casualties"] = int(wd.get("casualties", 0)) + 1
	if not mk_tech.is_empty():
		mk_tech["kills"] = int(mk_tech["kills"]) + 1
	if ghosts.size() < MAX_GHOSTS and (bool(foe["is_hero"]) or str(foe["role"]) == "soldier"):
		ghosts.append({"pos": foe["pos"] as Vector2, "age": 0.0, "ttl": 2.4})
	var lvl_mod: int = 2 if traits.has("WISE") else 3
	if (bool(a["is_hero"]) or role == "soldier") and new_kills % lvl_mod == 0:
		a["level"] = int(a["level"]) + 1
		a["max_hp"] = float(a["max_hp"]) + 22.0
		a["hp"] = a["max_hp"]
		a["dmg"] = float(a["dmg"]) + 4.5
		var sd: Dictionary = a.get("stats", {}) as Dictionary
		sd["str"] = clampi(int(sd.get("str", 10)) + 1, 3, 40)
		sd["vit"] = clampi(int(sd.get("vit", 10)) + 1, 3, 40)
		sd["agi"] = clampi(int(sd.get("agi", 10)) + (1 if (new_kills & 1) == 0 else 0), 3, 40)
	var aname: String = str(a.get("name", "Warrior"))
	var kcol_p: Color = kingdom_color_map.get(my_kid, Color.GOLD) as Color
	if new_kills == 3:
		a["title"] = "Slayer"
		a["max_hp"] = float(a["max_hp"]) + 18.0
		a["hp"] = a["max_hp"]
		a["dmg"] = float(a["dmg"]) + 4.0
		a["scale_mult"] = minf(1.30, float(a.get("scale_mult", 1.0)) + 0.05)
		if str(a.get("aura", "")).is_empty():
			a["aura"] = "crimson"
		add_agent_deed(a, "Named Slayer (3 kills)")
		visual_fx_cue.emit("promote", pos, kcol_p)
		_log("Y%d: %s became a Slayer!" % [year, aname], kcol_p, pos, "sword")
	elif new_kills == 7:
		a["title"] = "Legend"
		a["max_hp"] = float(a["max_hp"]) + 28.0
		a["hp"] = a["max_hp"]
		a["dmg"] = float(a["dmg"]) + 6.0
		a["scale_mult"] = minf(1.34, float(a.get("scale_mult", 1.0)) + 0.05)
		if str(a.get("aura", "")) != "violet" and str(a.get("aura", "")) != "emerald":
			a["aura"] = "amber"
		add_agent_deed(a, "Ascended to Legend")
		visual_fx_cue.emit("promote", pos, Color(1.0, 0.84, 0.32))
		_log("Y%d: %s rose as a Legend!" % [year, aname], kcol_p, pos, "crown")
	elif new_kills == 12:
		a["title"] = "Immortal"
		a["max_hp"] = float(a["max_hp"]) + 40.0
		a["hp"] = a["max_hp"]
		a["dmg"] = float(a["dmg"]) + 8.0
		a["mood"] = "Inspired"
		add_agent_deed(a, "Became Immortal")
		visual_fx_cue.emit("promote", pos, Color(1.0, 0.92, 0.48))
		_log("Y%d: %s became Immortal!" % [year, aname], Color(1.0, 0.88, 0.42), pos, "crown")


func _has_nearby_hostile_agent(my_kid: int, my_race: int, my_species: String, pos: Vector2, radius_px: float) -> bool:
	var agent_count: int = agents.size()
	if agent_count == 0:
		return false
	var r2: float = radius_px * radius_px
	var cx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
	var cy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
	var checked: int = 0
	for by in range(maxi(cy - 1, 0), mini(cy + 1, HASH_W - 1) + 1):
		var row_off: int = by * HASH_W
		for bx in range(maxi(cx - 1, 0), mini(cx + 1, HASH_W - 1) + 1):
			var bkt: Array = _hash_buckets[row_off + bx]
			for j_v in bkt:
				checked += 1
				if checked > 18:
					return false
				var j: int = int(j_v)
				if j < 0 or j >= agent_count:
					continue
				var other: Dictionary = agents[j]
				if float(other["hp"]) <= 0.0 or str(other["role"]) == "farm":
					continue
				if _are_agents_hostile(my_kid, my_race, my_species, other):
					if pos.distance_squared_to(other["pos"] as Vector2) <= r2:
						return true
	return false


func _find_besieged_kingdom_city(my_kid: int, pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d2: float = 1e20
	for c: Dictionary in cities:
		if int(c["kingdom_id"]) != my_kid or not bool(c.get("under_siege", false)):
			continue
		var ct: Vector2i = c["tile"] as Vector2i
		var d2: float = pos.distance_squared_to(world.tile_to_world(ct.x, ct.y))
		if d2 < best_d2:
			best_d2 = d2
			best = c
	return best


func _evaluate_agent_goal(a: Dictionary, pos: Vector2, role: String, my_kid: int, my_race: int, traits: Array, nem_id: int) -> void:
	a["think_timer"] = rng.randf_range(1.6, 3.6)
	if role == "wildlife":
		a["goal"] = "HUNT"
		a["goal_label"] = "Roaming the Wilds"
		a["target"] = pos + Vector2(rng.randf_range(-95.0, 95.0), rng.randf_range(-95.0, 95.0))
		return
	if role == "farm":
		a["goal"] = "FORAGE"
		a["goal_label"] = "Grazing Fields"
		var fc: Dictionary = get_city(int(a["city_id"]))
		if not fc.is_empty():
			var fct: Vector2i = fc["tile"] as Vector2i
			a["target"] = world.tile_to_world(fct.x, fct.y) + Vector2(rng.randf_range(-88.0, 88.0), rng.randf_range(-64.0, 84.0))
		return

	var hc: Dictionary = get_city(int(a.get("city_id", -1)))
	var en_v: float = float(a.get("energy", 90.0))
	var hu_v: float = float(a.get("hunger", 90.0))
	var is_king_g: bool = (role == "king")
	var is_cap_g: bool = bool(a.get("is_captain", false)) or role == "captain"
	var is_hero_g: bool = (role == "hero" or (bool(a.get("is_hero", false)) and not is_king_g))
	var is_mil_g: bool = (role == "soldier" or is_hero_g or is_cap_g)

	# 0. Sovereign Hierarchy AI: govern/rally at the capital plaza; ONLY sally when capital is besieged!
	if is_king_g and my_kid >= 0:
		var k_ref_g: Dictionary = get_kingdom(my_kid)
		var cap_c: Dictionary = get_city(int(k_ref_g.get("capital_id", int(a.get("city_id", -1)))))
		if cap_c.is_empty():
			cap_c = hc
		if not cap_c.is_empty():
			var cap_t: Vector2i = cap_c["tile"] as Vector2i
			var cap_wp: Vector2 = world.tile_to_world(cap_t.x, cap_t.y)
			if bool(cap_c.get("under_siege", false)):
				a["goal"] = "DEFEND_CITY"
				a["goal_label"] = "Defending Capital %s" % str(cap_c["name"])
				a["target"] = cap_wp + Vector2(rng.randf_range(-34.0, 34.0), rng.randf_range(-34.0, 34.0))
			else:
				a["goal"] = "GOVERN"
				a["goal_label"] = "Governing %s" % str(cap_c["name"])
				a["target"] = cap_wp + Vector2(rng.randf_range(-28.0, 28.0), rng.randf_range(-22.0, 26.0))
			return

	# 0b. Citizens & Builders shelter/flee to home keep when hostiles enter 110px!
	if (role == "citizen" or role == "builder") and my_kid >= 0 and not hc.is_empty():
		if _has_nearby_hostile_agent(my_kid, my_race, str(a.get("species", "")), pos, 110.0):
			var sct: Vector2i = hc["tile"] as Vector2i
			a["goal"] = "FLEE"
			a["goal_label"] = "Sheltering in %s" % str(hc["name"])
			a["target"] = world.tile_to_world(sct.x, sct.y) + Vector2(rng.randf_range(-16.0, 16.0), rng.randf_range(-16.0, 16.0))
			a["think_timer"] = 1.4
			return

	# 1. Rest when exhausted or hungry
	if (en_v < 34.0 or hu_v < 32.0) and not hc.is_empty():
		var rct: Vector2i = hc["tile"] as Vector2i
		a["goal"] = "REST"
		a["goal_label"] = "Resting at %s" % str(hc["name"])
		a["target"] = world.tile_to_world(rct.x, rct.y) + Vector2(rng.randf_range(-28.0, 28.0), rng.randf_range(-28.0, 28.0))
		return

	# 2. Homeland Defense FIRST: defend besieged home city OR reinforce besieged sister city!
	if is_mil_g and my_kid >= 0:
		if not hc.is_empty() and bool(hc.get("under_siege", false)):
			var dct: Vector2i = hc["tile"] as Vector2i
			a["goal"] = "DEFEND_CITY"
			a["goal_label"] = "Defending %s" % str(hc["name"])
			a["target"] = world.tile_to_world(dct.x, dct.y) + Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-42.0, 42.0))
			return
		var sister_siege: Dictionary = _find_besieged_kingdom_city(my_kid, pos)
		if not sister_siege.is_empty() and (is_cap_g or is_hero_g or rng.randf() < 0.72):
			var ss_t: Vector2i = sister_siege["tile"] as Vector2i
			a["goal"] = "DEFEND_CITY"
			a["goal_label"] = "Reinforcing %s" % str(sister_siege["name"])
			a["target"] = world.tile_to_world(ss_t.x, ss_t.y) + Vector2(rng.randf_range(-36.0, 36.0), rng.randf_range(-36.0, 36.0))
			return
		# Dedicated Garrison Hold: keep ~40% of Tanks and ~20% of Bruisers guarding homeland keeps!
		if not hc.is_empty() and TacticalRoleSystem.should_hold_world_garrison(a, false):
			var gct: Vector2i = hc["tile"] as Vector2i
			a["goal"] = "DEFEND_CITY"
			a["goal_label"] = "Garrisoning %s" % str(hc["name"])
			a["target"] = world.tile_to_world(gct.x, gct.y) + Vector2(rng.randf_range(-34.0, 34.0), rng.randf_range(-34.0, 34.0))
			return

	# 3. Vengeance hunt against live nemesis
	if is_mil_g and nem_id >= 0 and rng.randf() < 0.65:
		var nem: Dictionary = get_agent_by_id(nem_id)
		if not nem.is_empty() and float(nem["hp"]) > 0.0:
			a["goal"] = "VENGEANCE"
			a["goal_label"] = "Hunting %s" % str(nem.get("name", "Nemesis"))
			a["target"] = nem["pos"] as Vector2
			return
		a["nemesis_id"] = -1
		a["nemesis_name"] = ""

	# 4. Pilgrimage to world wonders for morale/inspiration!
	if not world.landmarks.is_empty() and (is_hero_g or traits.has("WISE")) and rng.randf() < 0.14:
		var lm: Dictionary = world.landmarks[rng.randi() % world.landmarks.size()]
		var lmt: Vector2i = lm["tile"] as Vector2i
		var lmp: Vector2 = world.tile_to_world(lmt.x, lmt.y)
		if pos.distance_to(lmp) < 480.0:
			a["goal"] = "PILGRIMAGE"
			a["goal_label"] = "Pilgrimage: %s" % str(lm.get("name", "Wonder"))
			a["target"] = lmp
			return

	# 5. Doctrine-aware March to War / Raid enemy city (Heroes lead offensives; Iron Bulwark holds tighter)
	if is_mil_g:
		var doc_id_g: String = str(a.get("doctrine_id", "iron_bulwark"))
		var doc_wb: float = float(_Doctrine.get_doctrine(doc_id_g).get("world_mods", {}).get("war_bias", 0.0))
		var march_chance: float = 0.72 if is_hero_g else (0.52 if is_cap_g else 0.44)
		march_chance = clampf(march_chance + doc_wb * 0.65, 0.25, 0.86)
		if rng.randf() < march_chance:
			var enemy_city: Dictionary = _find_nearest_enemy_city(my_kid, pos)
			if not enemy_city.is_empty():
				var ect: Vector2i = enemy_city["tile"] as Vector2i
				var is_raid: bool = (doc_id_g == "shadow_guild" or str(a.get("weapon_id", "")) == "dagger" or str(a.get("weapon_id", "")) == "bow" or rng.randf() < 0.40)
				# Smarter war raids: Raiders target weaker lower-HP frontier towns when scanning nearby kingdom cities!
				if is_raid:
					var best_raid_c: Dictionary = enemy_city
					var best_weak: float = float(enemy_city.get("hp", 100.0))
					var e_kid_chk: int = int(enemy_city.get("kingdom_id", -1))
					for ec_cand: Dictionary in cities:
						if int(ec_cand["kingdom_id"]) != e_kid_chk:
							continue
						var e_hp_c: float = float(ec_cand.get("hp", 100.0))
						var e_pos_c: Vector2 = world.tile_to_world((ec_cand["tile"] as Vector2i).x, (ec_cand["tile"] as Vector2i).y)
						if e_hp_c < best_weak and pos.distance_squared_to(e_pos_c) <= 560.0 * 560.0:
							best_weak = e_hp_c
							best_raid_c = ec_cand
					enemy_city = best_raid_c
					ect = enemy_city["tile"] as Vector2i
				a["goal"] = "RAID" if is_raid else "MARCH_WAR"
				a["goal_label"] = ("Raiding %s" if is_raid else "Marching: %s") % str(enemy_city["name"])
				a["target"] = world.tile_to_world(ect.x, ect.y) + Vector2(rng.randf_range(-26.0, 26.0), rng.randf_range(-26.0, 26.0))
				return

	# 6. Artisan / Builder repairs siege damage near home city or builds districts
	if role == "builder" and not hc.is_empty():
		var bct: Vector2i = hc["tile"] as Vector2i
		if float(hc.get("hp", 140.0)) < float(hc.get("max_hp", 140.0)):
			a["goal"] = "BUILD"
			a["goal_label"] = "Repairing %s" % str(hc["name"])
			a["target"] = world.tile_to_world(bct.x, bct.y) + Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-24.0, 24.0))
			return
		var br: float = float(int(hc["radius"]) * RealmWorldGen.TILE_PX) * 0.90
		a["goal"] = "BUILD"
		a["goal_label"] = "Building %s" % str(hc["name"])
		a["target"] = world.tile_to_world(bct.x, bct.y) + Vector2(rng.randf_range(-br, br), rng.randf_range(-br, br))
		return

	if not hc.is_empty():
		var cid_i: int = int(hc["id"])
		if role == "citizen" and farm_meta.has(cid_i) and rng.randf() < 0.45:
			var fm: Dictionary = farm_meta[cid_i] as Dictionary
			var fmc: Vector2i = fm["center"] as Vector2i
			a["goal"] = "FORAGE"
			a["goal_label"] = "Tending %s Farms" % str(hc["name"])
			a["target"] = world.tile_to_world(fmc.x, fmc.y) + Vector2(rng.randf_range(-32.0, 32.0), rng.randf_range(-24.0, 24.0))
			return
		var hct2: Vector2i = hc["tile"] as Vector2i
		var rad_px: float = float(int(hc["radius"]) * RealmWorldGen.TILE_PX) * (0.98 if is_cap_g else 0.82)
		if my_race == Race.ASHVEIL and role == "citizen" and rng.randf() < 0.25:
			a["goal"] = "PILGRIMAGE"
			a["goal_label"] = "Night Vigil"
		elif is_mil_g:
			a["goal"] = "PATROL"
			a["goal_label"] = ("Border Patrol: %s" if is_cap_g else "Patrolling %s") % str(hc["name"])
		else:
			a["goal"] = "TRADE" if rng.randf() < 0.28 else "FORAGE"
			a["goal_label"] = ("Trading in %s" if a["goal"] == "TRADE" else "Tending %s") % str(hc["name"])
		a["target"] = world.tile_to_world(hct2.x, hct2.y) + Vector2(rng.randf_range(-rad_px, rad_px), rng.randf_range(-rad_px, rad_px))


func _steer_agent_smooth(a: Dictionary, pos: Vector2, self_idx: int, agent_count: int, my_species: String, my_race: int, role: String, slow_mult: float, step_dt: float) -> void:
	var target: Vector2 = a["target"] as Vector2
	var diff: Vector2 = target - pos
	var cur_vel: Vector2 = a.get("vel", Vector2.ZERO) as Vector2
	var wrec: float = float(a.get("water_recover_t", 0.0))
	if wrec > 0.0:
		a["water_recover_t"] = maxf(0.0, wrec - step_dt)
	if float(a["atk_timer"]) > 0.0:
		a["vel"] = cur_vel * 0.5
		return
	# Arrival hysteresis (arrived_r2 = 25.0 to enter idle, resume_r2 = 64.0 to resume walking)
	var cur_state: String = str(a.get("anim_state", "walk"))
	var is_idle_now: bool = (cur_state == "idle" or cur_state == "pray")
	var stop_r2: float = 64.0 if is_idle_now else 25.0
	if diff.length_squared() <= stop_r2:
		a["vel"] = cur_vel * 0.35
		a["anim_state"] = "pray" if (my_race == Race.ASHVEIL and role == "citizen" and (int(a["id"]) & 1) == 0) else "idle"
		return
	var desired_dir: Vector2 = diff.normalized()
	# O(1) lightweight crowd separation (softened 0.32 weight; skipped when idle/pray!)
	var sep := Vector2.ZERO
	var scx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
	var scy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
	var bk: Array = _hash_buckets[scy * HASH_W + scx]
	var checked: int = 0
	for nj_v in bk:
		if checked >= 3:
			break
		var nj: int = int(nj_v)
		if nj == self_idx or nj < 0 or nj >= agent_count:
			continue
		var nb: Dictionary = agents[nj]
		var dv: Vector2 = pos - (nb["pos"] as Vector2)
		var d2: float = dv.length_squared()
		if d2 > 0.5 and d2 < 225.0:
			sep += dv / maxf(sqrt(d2), 1.0) * (1.0 - sqrt(d2) / 15.0)
			checked += 1
	var steer_dir: Vector2 = (desired_dir + sep * 0.32).normalized()
	var cur_at: Vector2i = world.world_to_tile(pos)
	var on_road_a: bool = _is_tile_road_or_bridge(cur_at.x, cur_at.y)
	var agi_spd: float = 1.0 + clampf((float((a.get("stats", {}) as Dictionary).get("agi", 10)) - 10.0) * 0.015, -0.08, 0.24)
	var spd_a: float = float(a["speed"]) * agi_spd * slow_mult * (1.35 if on_road_a else 1.0)
	var max_step_d: float = maxf(spd_a * step_dt * 1.15, 1.0)
	var desired_vel: Vector2 = steer_dir * spd_a
	var blend_v: float = clampf(step_dt * 8.5, 0.15, 1.0)
	var smooth_vel: Vector2 = cur_vel.lerp(desired_vel, blend_v)
	var move_dir: Vector2 = smooth_vel.normalized() if smooth_vel.length_squared() > 1.0 else desired_dir
	var disp: Vector2 = smooth_vel * step_dt
	var disp_len: float = disp.length()
	if disp_len > max_step_d:
		disp = disp * (max_step_d / disp_len)
	var nxt: Vector2 = pos + disp
	var nt: Vector2i = world.world_to_tile(nxt)
	var can_fly: bool = (my_species == "swarm")
	var max_w: float = float(world.world_w_px) - 8.0
	var max_h: float = float(world.world_h_px) - 8.0
	# Water-stuck recovery with 0.8s inland water_recover_t so units don't ping-pong back to water!
	if (not can_fly) and not world.is_walkable(cur_at.x, cur_at.y):
		var shore: Vector2 = find_nearest_land_pos(pos, 18)
		if shore.x >= 0.0:
			var sw_dir: Vector2 = (shore - pos).normalized()
			var sw_spd: float = maxf(10.0, spd_a * 0.48)
			var sw_step: float = minf(sw_spd * step_dt, max_step_d)
			var sw_nxt: Vector2 = pos + sw_dir * sw_step
			a["pos"] = Vector2(clampf(sw_nxt.x, 8.0, max_w), clampf(sw_nxt.y, 8.0, max_h))
			a["vel"] = sw_dir * sw_spd
			a["facing"] = sw_dir
			a["target"] = shore + sw_dir * 18.0
			a["water_recover_t"] = 0.8
			a["anim_state"] = "swim"
			if (_tick_parity & 7) == (self_idx & 7):
				visual_fx_cue.emit("ripple", pos, Color(0.76, 0.90, 1.0, 0.65))
			return
	if can_fly or world.is_walkable(nt.x, nt.y):
		a["pos"] = Vector2(clampf(nxt.x, 8.0, max_w), clampf(nxt.y, 8.0, max_h))
		a["vel"] = smooth_vel
		a["facing"] = move_dir
		a["anim_state"] = "walk"
		return
	# 4-angle tangent obstacle sliding: separate probe_d (lookahead) from move_d (no 10px teleports!)
	var probe_d: float = maxf(spd_a * step_dt, 10.0)
	var move_d: float = minf(spd_a * step_dt * 0.85, max_step_d)
	var angles: Array[float] = _SLIDE_ANGLES_POS
	if (int(a["id"]) & 1) == 1:
		angles = _SLIDE_ANGLES_NEG
	for ang: float in angles:
		var sd: Vector2 = desired_dir.rotated(ang)
		var probe_pt: Vector2 = pos + sd * probe_d
		var pt_t: Vector2i = world.world_to_tile(probe_pt)
		if world.is_walkable(pt_t.x, pt_t.y):
			var cand: Vector2 = pos + sd * move_d
			var ct: Vector2i = world.world_to_tile(cand)
			if world.is_walkable(ct.x, ct.y):
				a["pos"] = Vector2(clampf(cand.x, 8.0, max_w), clampf(cand.y, 8.0, max_h))
				a["vel"] = sd * spd_a * 0.78
				a["facing"] = sd
				a["anim_state"] = "walk"
				return
	a["vel"] = Vector2.ZERO
	a["target"] = pos + Vector2(rng.randf_range(-56.0, 56.0), rng.randf_range(-56.0, 56.0))
	a["anim_state"] = "idle"


func _siege_city(c: Dictionary, attacker_kid: int, dmg: float) -> void:
	c["under_siege"] = true
	c["siege_timer"] = 3.5
	c["siege_flash"] = 1.0
	c["hp"] = float(c["hp"]) - dmg
	var def_kid: int = int(c["kingdom_id"])
	var c_tile_s: Vector2i = c["tile"] as Vector2i
	var c_wp_s: Vector2 = world.tile_to_world(c_tile_s.x, c_tile_s.y)

	# Besieged city garrison arrow retaliation (O(local hash buckets), cooldown-gated)
	if float(c["hp"]) > 0.0 and float(c.get("garrison_cd", 0.0)) <= 0.0:
		c["garrison_cd"] = 1.8
		var agent_count: int = agents.size()
		if agent_count > 0:
			var gcx: int = clampi(int(c_wp_s.x / HASH_CELL_PX), 0, HASH_W - 1)
			var gcy: int = clampi(int(c_wp_s.y / HASH_CELL_PX), 0, HASH_W - 1)
			var shots: int = 0
			var max_shots: int = 2 if int(c.get("tier", 0)) >= 2 else 1
			for by in range(maxi(gcy - 1, 0), mini(gcy + 1, HASH_W - 1) + 1):
				if shots >= max_shots:
					break
				var row_g: int = by * HASH_W
				for bx in range(maxi(gcx - 1, 0), mini(gcx + 1, HASH_W - 1) + 1):
					if shots >= max_shots:
						break
					var gbkt: Array = _hash_buckets[row_g + bx]
					for gj_v in gbkt:
						if shots >= max_shots:
							break
						var gj: int = int(gj_v)
						if gj < 0 or gj >= agent_count:
							continue
						var bes: Dictionary = agents[gj]
						if int(bes["kingdom_id"]) != attacker_kid or float(bes["hp"]) <= 0.0:
							continue
						var bpos: Vector2 = bes["pos"] as Vector2
						if c_wp_s.distance_squared_to(bpos) <= 135.0 * 135.0:
							var arr_dmg: float = 12.0 + float(int(c.get("tier", 0))) * 3.0
							bes["hp"] = float(bes["hp"]) - arr_dmg
							bes["flash"] = 0.85
							if projectiles.size() < MAX_PROJECTILES:
								var d_arr: float = maxf(c_wp_s.distance_to(bpos), 1.0)
								var dur_a: float = clampf(d_arr / 250.0, 0.16, 0.42)
								projectiles.append({
									"kind": "arrow",
									"pos": c_wp_s + Vector2(0.0, -10.0),
									"start_pos": c_wp_s + Vector2(0.0, -10.0),
									"end_pos": bpos,
									"vel": (bpos - c_wp_s) / dur_a,
									"arc_h": 24.0,
									"age": 0.0,
									"life": dur_a,
									"ttl": dur_a,
									"color": Color(0.96, 0.90, 0.62),
								})
							shots += 1

	# Cooldown-capped emergency militia muster when city walls are battered!
	if float(c["hp"]) > 0.0 and float(c["hp"]) < float(c.get("max_hp", 140.0)) * 0.72 and float(c.get("muster_cd", 0.0)) <= 0.0:
		c["muster_cd"] = 14.0
		var def_k: Dictionary = get_kingdom(def_kid)
		if not def_k.is_empty() and bool(def_k.get("alive", false)) and agents.size() < _max_agents_for_size():
			var m_race: int = int(def_k["race"])
			var m_cnt: int = 2 if int(c.get("tier", 0)) >= 2 else 1
			for _mi in range(m_cnt):
				if agents.size() >= _max_agents_for_size():
					break
				var moff := Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-20.0, 20.0))
				var mil: Dictionary = _spawn_agent(def_kid, int(c["id"]), m_race, "soldier", c_wp_s + moff, false, false)
				if not mil.is_empty():
					mil["goal"] = "DEFEND_CITY"
					mil["goal_label"] = "Defending %s" % str(c["name"])
			visual_fx_cue.emit("rally", c_wp_s, def_k["color"] as Color)

	if float(c["hp"]) <= 0.0:
		var old_kid: int = int(c["kingdom_id"])
		var old_k: Dictionary = get_kingdom(old_kid)
		var atk_k: Dictionary = get_kingdom(attacker_kid)
		if atk_k.is_empty():
			c["hp"] = 50.0
			return
		var was_capital: bool = bool(c["is_capital"])
		var c_tile: Vector2i = c["tile"]
		var c_wp: Vector2 = world.tile_to_world(c_tile.x, c_tile.y)
		c["kingdom_id"] = attacker_kid
		c["hp"] = float(c["max_hp"]) * 0.55
		c["is_capital"] = false
		c["siege_timer"] = 0.0
		c["under_siege"] = false
		atk_k["wars_won"] = int(atk_k["wars_won"]) + 1
		world.stamp_scorch(c_tile.x, c_tile.y)
		atlas_dirty = true
		_claim_rebel_territory(c, old_kid, attacker_kid)
		weather_creed.on_city_razed(self, c, attacker_kid, old_kid)
		hud_dirty = true
		minimap_dirty = true
		diplo_dirty = true

		_log("Y%d: %s captured %s!" % [year, str(atk_k["name"]), str(c["name"])], atk_k["color"] as Color, c_wp, "flame")
		if _siege_fx_cooldown <= 0.0:
			_siege_fx_cooldown = 1.5
			world_event_fx.emit("siege", c_wp, atk_k["color"] as Color)
		sound_cue.emit("hit")

		var best_rem: Dictionary = {}
		var best_pop: int = -1
		for oc: Dictionary in cities:
			if int(oc["kingdom_id"]) == old_kid and int(oc["pop"]) > best_pop:
				best_pop = int(oc["pop"])
				best_rem = oc
		if best_rem.is_empty():
			if not old_k.is_empty():
				old_k["alive"] = false
				old_k["capital_id"] = -1
			capital_pos_map.erase(old_kid)
			_purge_kingdom_vessels(old_kid)
			_recount_wars()
			_log("Y%d: %s has FALLEN!" % [year, str(old_k.get("name", "?"))], Color(0.95, 0.25, 0.35), c_wp, "skull")
			sound_cue.emit("gameover")
		elif was_capital and not old_k.is_empty():
			best_rem["is_capital"] = true
			old_k["capital_id"] = int(best_rem["id"])
			var bt: Vector2i = best_rem["tile"]
			capital_pos_map[old_kid] = world.tile_to_world(bt.x, bt.y)
		_road_prune_pending = true
		_road_prune_cooldown = 0.25


func raze_city(city_id: int, attacker_kid: int = -1) -> bool:
	var c_idx: int = -1
	for i in range(cities.size()):
		if int(cities[i]["id"]) == city_id:
			c_idx = i
			break
	if c_idx < 0:
		return false
	var c: Dictionary = cities[c_idx]
	var old_kid: int = int(c["kingdom_id"])
	var old_k: Dictionary = get_kingdom(old_kid)
	var was_capital: bool = bool(c["is_capital"])
	var c_tile: Vector2i = c["tile"] as Vector2i
	var c_wp: Vector2 = world.tile_to_world(c_tile.x, c_tile.y)
	var c_name: String = str(c.get("name", "City"))

	cities.remove_at(c_idx)
	city_map.erase(city_id)
	var fm_rm: Variant = farm_meta.get(city_id, null)
	if fm_rm is Dictionary:
		var fc_rm: Vector2i = (fm_rm as Dictionary).get("center", c_tile) as Vector2i
		for fdy in range(-18, 19):
			for fdx in range(-18, 19):
				var ftx_r: int = fc_rm.x + fdx
				var fty_r: int = fc_rm.y + fdy
				if world.in_bounds(ftx_r, fty_r):
					var fidx_r: int = fty_r * world.map_w + ftx_r
					if world.road_grid[fidx_r] == 6:
						world.road_grid[fidx_r] = 0
						world.mark_chunk_dirty(ftx_r, fty_r)
	farm_meta.erase(city_id)

	for bi in range(buildings.size() - 1, -1, -1):
		if int(buildings[bi].get("city_id", -1)) == city_id:
			buildings.remove_at(bi)
	for ci in range(chunk_buildings.size()):
		var cb: Array = chunk_buildings[ci] as Array
		for j in range(cb.size() - 1, -1, -1):
			if int((cb[j] as Dictionary).get("city_id", -1)) == city_id:
				cb.remove_at(j)

	for a: Dictionary in agents:
		if int(a.get("city_id", -1)) == city_id:
			a["city_id"] = -1
	for cti in range(cats.size() - 1, -1, -1):
		if int(cats[cti].get("city_id", -1)) == city_id:
			cats.remove_at(cti)
	for dg: Dictionary in dogs:
		if int(dg.get("city_id", -1)) == city_id:
			dg["city_id"] = -1

	world.stamp_scorch(c_tile.x, c_tile.y)
	weather_creed.on_city_razed(self, c, attacker_kid, old_kid)
	border_dirty = true
	atlas_dirty = true
	minimap_dirty = true
	hud_dirty = true
	diplo_dirty = true

	var best_rem: Dictionary = {}
	var best_pop: int = -1
	for oc: Dictionary in cities:
		if int(oc["kingdom_id"]) == old_kid and int(oc["pop"]) > best_pop:
			best_pop = int(oc["pop"])
			best_rem = oc
	if best_rem.is_empty():
		if not old_k.is_empty():
			old_k["alive"] = false
			old_k["capital_id"] = -1
		capital_pos_map.erase(old_kid)
		if old_kid >= 0 and world.owner_grid.size() >= world.map_w * world.map_h:
			for oi in range(world.owner_grid.size()):
				if world.owner_grid[oi] == old_kid:
					world.owner_grid[oi] = -1
		_purge_kingdom_vessels(old_kid)
		_recount_wars()
	elif was_capital and not old_k.is_empty():
		best_rem["is_capital"] = true
		old_k["capital_id"] = int(best_rem["id"])
		var bt: Vector2i = best_rem["tile"] as Vector2i
		capital_pos_map[old_kid] = world.tile_to_world(bt.x, bt.y)

	_road_prune_pending = true
	_road_prune_cooldown = 0.25
	_log("Y%d: %s was razed to ruins!" % [year, c_name], Color(0.95, 0.36, 0.24), c_wp, "skull")
	world_event_fx.emit("siege", c_wp, Color(0.95, 0.36, 0.24))
	sound_cue.emit("hit")
	return true


func _is_tile_near_anchors(tile: Vector2i, anchors: Array[Vector2i], tol_sq: float = 9.0) -> bool:
	var tx: float = float(tile.x)
	var ty: float = float(tile.y)
	for an: Vector2i in anchors:
		var dx: float = tx - float(an.x)
		var dy: float = ty - float(an.y)
		if dx * dx + dy * dy <= tol_sq:
			return true
	return false


func _is_tile_near_road_polyline(tile: Vector2i, pts: PackedVector2Array, tol_sq_px: float = 576.0) -> bool:
	var wp := Vector2((float(tile.x) + 0.5) * float(RealmWorldGen.TILE_PX), (float(tile.y) + 0.5) * float(RealmWorldGen.TILE_PX))
	var n: int = pts.size()
	for k in range(n):
		if wp.distance_squared_to(pts[k]) <= tol_sq_px:
			return true
		if k > 0 and _point_to_seg_dist_sq(wp, pts[k - 1], pts[k]) <= tol_sq_px:
			return true
	return false


func prune_orphan_roads() -> int:
	if road_paths.is_empty():
		return 0
	var anchors: Array[Vector2i] = []
	for c: Dictionary in cities:
		anchors.append(c["tile"] as Vector2i)
	for b: Dictionary in buildings:
		if city_map.has(int(b.get("city_id", -1))):
			anchors.append(b["tile"] as Vector2i)

	var n: int = road_paths.size()
	var ep_a: Array[Vector2i] = []
	var ep_b: Array[Vector2i] = []
	var anc_a := PackedByteArray()
	var anc_b := PackedByteArray()
	var alive := PackedByteArray()
	ep_a.resize(n)
	ep_b.resize(n)
	anc_a.resize(n)
	anc_b.resize(n)
	alive.resize(n)
	alive.fill(1)

	for i in range(n):
		var rpd: Dictionary = road_paths[i]
		var pts: PackedVector2Array = rpd.get("points", PackedVector2Array()) as PackedVector2Array
		if pts.size() < 2:
			alive[i] = 0
			continue
		var ta: Vector2i = rpd["a_tile"] as Vector2i if (rpd.has("a_tile") and rpd["a_tile"] is Vector2i) else world.world_to_tile(pts[0])
		var tb: Vector2i = rpd["b_tile"] as Vector2i if (rpd.has("b_tile") and rpd["b_tile"] is Vector2i) else world.world_to_tile(pts[pts.size() - 1])
		ep_a[i] = ta
		ep_b[i] = tb
		anc_a[i] = 1 if _is_tile_near_anchors(ta, anchors, 9.0) else 0
		anc_b[i] = 1 if _is_tile_near_anchors(tb, anchors, 9.0) else 0

	var tol_px_sq: float = float(3 * RealmWorldGen.TILE_PX) * float(3 * RealmWorldGen.TILE_PX)
	var changed: bool = true
	while changed:
		changed = false
		for i in range(n):
			if alive[i] == 0:
				continue
			var ok_a: bool = (anc_a[i] == 1)
			var ok_b: bool = (anc_b[i] == 1)
			if not ok_a:
				var ta_i: Vector2i = ep_a[i]
				for j in range(n):
					if j != i and alive[j] == 1:
						var pts_j: PackedVector2Array = road_paths[j].get("points", PackedVector2Array()) as PackedVector2Array
						if _is_tile_near_road_polyline(ta_i, pts_j, tol_px_sq):
							ok_a = true
							break
			if not ok_b:
				var tb_i: Vector2i = ep_b[i]
				for j in range(n):
					if j != i and alive[j] == 1:
						var pts_j2: PackedVector2Array = road_paths[j].get("points", PackedVector2Array()) as PackedVector2Array
						if _is_tile_near_road_polyline(tb_i, pts_j2, tol_px_sq):
							ok_b = true
							break
			if not ok_a or not ok_b:
				alive[i] = 0
				changed = true

	var reached := PackedByteArray()
	reached.resize(n)
	var queue: Array[int] = []
	for i in range(n):
		if alive[i] == 1 and (anc_a[i] == 1 or anc_b[i] == 1):
			reached[i] = 1
			queue.append(i)
	var q_head: int = 0
	while q_head < queue.size():
		var cur: int = queue[q_head]
		q_head += 1
		var pts_c: PackedVector2Array = road_paths[cur].get("points", PackedVector2Array()) as PackedVector2Array
		var ta_c: Vector2i = ep_a[cur]
		var tb_c: Vector2i = ep_b[cur]
		for j in range(n):
			if alive[j] == 0 or reached[j] == 1:
				continue
			var pts_j3: PackedVector2Array = road_paths[j].get("points", PackedVector2Array()) as PackedVector2Array
			if _is_tile_near_road_polyline(ep_a[j], pts_c, tol_px_sq) or _is_tile_near_road_polyline(ep_b[j], pts_c, tol_px_sq) or _is_tile_near_road_polyline(ta_c, pts_j3, tol_px_sq) or _is_tile_near_road_polyline(tb_c, pts_j3, tol_px_sq):
				reached[j] = 1
				queue.append(j)

	var kept: Array[Dictionary] = []
	var pruned: int = 0
	for i in range(n):
		if alive[i] == 1 and reached[i] == 1:
			kept.append(road_paths[i])
		else:
			pruned += 1

	if pruned == 0:
		return 0

	road_paths = kept
	_road_keys.clear()
	for r_idx in range(world.road_grid.size()):
		var rk_old: int = world.road_grid[r_idx]
		if rk_old >= 1 and rk_old <= 5:
			world.road_grid[r_idx] = 0
	var sz: int = world.map_w
	for rpd2: Dictionary in road_paths:
		var pts2: PackedVector2Array = rpd2.get("points", PackedVector2Array()) as PackedVector2Array
		var rk_val: int = int(rpd2.get("race_kind", 5))
		var ta2: Vector2i = rpd2["a_tile"] as Vector2i if (rpd2.has("a_tile") and rpd2["a_tile"] is Vector2i) else world.world_to_tile(pts2[0])
		var tb2: Vector2i = rpd2["b_tile"] as Vector2i if (rpd2.has("b_tile") and rpd2["b_tile"] is Vector2i) else world.world_to_tile(pts2[pts2.size() - 1])
		_road_keys[_road_pair_key(ta2, tb2)] = true
		for p_i in range(1, pts2.size()):
			var p0: Vector2 = pts2[p_i - 1]
			var p1: Vector2 = pts2[p_i]
			var steps: int = maxi(1, int(ceil(p0.distance_to(p1) / 4.0)))
			for s in range(steps + 1):
				var t_s: float = float(s) / float(steps)
				var wt: Vector2i = world.world_to_tile(p0.lerp(p1, t_s))
				if world.in_bounds(wt.x, wt.y) and _is_passable_land(wt.x, wt.y):
					var idx_r: int = wt.y * sz + wt.x
					if world.road_grid[idx_r] == 0:
						world.road_grid[idx_r] = rk_val
	road_version += 1
	atlas_dirty = true
	return pruned


func _purge_kingdom_vessels(dead_kid: int) -> void:
	for cvi in range(caravans.size() - 1, -1, -1):
		var cv_d: Dictionary = caravans[cvi]
		if int(cv_d.get("kid", -1)) == dead_kid or int(cv_d.get("dest_kid", -1)) == dead_kid:
			caravans.remove_at(cvi)
	for si in range(ships.size() - 1, -1, -1):
		var s_d: Dictionary = ships[si]
		if int(s_d.get("kid", -1)) == dead_kid:
			_ship_name_used.erase(str(s_d.get("name", "")))
			ships.remove_at(si)


func _tick_tornadoes(dt: float) -> void:
	if tornadoes.is_empty():
		return
	var max_w: float = float(world.world_w_px) - 32.0
	var max_h: float = float(world.world_h_px) - 32.0
	var bound_w: float = float(world.world_w_px) - 8.0
	var bound_h: float = float(world.world_h_px) - 8.0
	var agent_count: int = agents.size()
	if agent_count > 0 and (_hash_dirty or _last_hash_agent_count != agent_count):
		_rebuild_spatial_hash(agent_count)
	var moved_any: bool = false
	for i in range(tornadoes.size() - 1, -1, -1):
		var td: Dictionary = tornadoes[i]
		var age: float = float(td["age"]) + dt
		var ttl: float = float(td["ttl"])
		if age >= ttl:
			tornadoes.remove_at(i)
			continue
		var phase: float = float(td["phase"]) + dt * 2.4
		var vel: Vector2 = td["vel"] as Vector2
		var wobble := Vector2(sin(phase) * 18.0, cos(phase * 0.8) * 18.0)
		var pos: Vector2 = (td["pos"] as Vector2) + (vel + wobble) * dt
		if pos.x < 32.0 or pos.x > max_w:
			vel.x = -vel.x
		if pos.y < 32.0 or pos.y > max_h:
			vel.y = -vel.y
		pos = Vector2(clampf(pos.x, 32.0, max_w), clampf(pos.y, 32.0, max_h))
		td["age"] = age
		td["phase"] = phase
		td["vel"] = vel
		td["pos"] = pos
		var rad: float = float(td["radius"])
		var r2: float = rad * rad
		var min_cx: int = clampi(int((pos.x - rad) / HASH_CELL_PX), 0, HASH_W - 1)
		var max_cx: int = clampi(int((pos.x + rad) / HASH_CELL_PX), 0, HASH_W - 1)
		var min_cy: int = clampi(int((pos.y - rad) / HASH_CELL_PX), 0, HASH_W - 1)
		var max_cy: int = clampi(int((pos.y + rad) / HASH_CELL_PX), 0, HASH_W - 1)
		for cy in range(min_cy, max_cy + 1):
			var row_t: int = cy * HASH_W
			for cx in range(min_cx, max_cx + 1):
				var bkt: Array = _hash_buckets[row_t + cx]
				for idx_v in bkt:
					var ai: int = int(idx_v)
					if ai < 0 or ai >= agent_count:
						continue
					var a: Dictionary = agents[ai]
					if float(a["hp"]) <= 0.0:
						continue
					var ap: Vector2 = a["pos"] as Vector2
					var diff: Vector2 = ap - pos
					var d2: float = diff.length_squared()
					if d2 > 1.0 and d2 <= r2:
						var d: float = sqrt(d2)
						var radial: Vector2 = diff / d
						var swirl := Vector2(-radial.y, radial.x)
						var push: Vector2 = (swirl * 38.0 + radial * 18.0) * (1.0 - d / maxf(rad, 1.0)) * dt
						var np := Vector2(clampf(ap.x + push.x, 8.0, bound_w), clampf(ap.y + push.y, 8.0, bound_h))
						var nt_t: Vector2i = world.world_to_tile(np)
						if str(a.get("species", "")) == "swarm" or world.is_walkable(nt_t.x, nt_t.y):
							a["pos"] = np
							moved_any = true
						a["hp"] = maxf(1.0, float(a["hp"]) - 2.2 * dt)
	if moved_any:
		_hash_dirty = true


func _tick_projectiles(dt: float) -> void:
	while projectiles.size() > MAX_PROJECTILES:
		projectiles.pop_front()
	for i in range(projectiles.size() - 1, -1, -1):
		var pr: Dictionary = projectiles[i]
		var age: float = float(pr.get("age", 0.0)) + dt
		var ttl: float = maxf(float(pr.get("ttl", 0.25)), 0.01)
		pr["age"] = age
		pr["life"] = ttl - age
		var sp: Vector2 = pr.get("start_pos", pr["pos"] as Vector2) as Vector2
		var ep: Vector2 = pr.get("end_pos", (pr["pos"] as Vector2) + (pr["vel"] as Vector2) * dt) as Vector2
		var u: float = clampf(age / ttl, 0.0, 1.0)
		pr["pos"] = sp.lerp(ep, u)
		if age >= ttl:
			projectiles.remove_at(i)


func _mark_frontier_3x3(x: int, y: int, mw: int, mh: int) -> void:
	var y0: int = maxi(0, y - 1)
	var y1: int = mini(mh - 1, y + 1)
	var x0: int = maxi(0, x - 1)
	var x1: int = mini(mw - 1, x + 1)
	for fy in range(y0, y1 + 1):
		var frow: int = fy * mw
		for fx in range(x0, x1 + 1):
			_border_frontier_buf[frow + fx] = 255


func _step_border_rebuild_slice(max_rows: int = 32) -> bool:
	# Incremental zero-alloc row-sliced border builder driven inside step_budgeted().
	# Returns true when a full border image pass completes and swaps border_version.
	if border_image == null:
		border_dirty = false
		_border_slice_active = false
		return false
	var mw: int = world.map_w
	var mh: int = world.map_h
	var total: int = mw * mh
	var owners: PackedInt32Array = world.owner_grid
	if owners.size() < total:
		return false
	if _border_buf.size() != total * 4:
		_border_buf.resize(total * 4)
		_border_slice_active = false
	if _border_frontier_buf.size() != total:
		_border_frontier_buf.resize(total)
		_border_slice_active = false
	if _border_slice_r.size() != 256:
		_border_slice_r.resize(256)
		_border_slice_g.resize(256)
		_border_slice_b.resize(256)
	if not _border_slice_active:
		if not border_dirty:
			return false
		border_dirty = false
		_border_slice_active = true
		_border_slice_y = 0
		_border_frontier_buf.fill(0)
		for kid_var in kingdom_color_map.keys():
			var kid_i: int = int(kid_var)
			if kid_i >= 0 and kid_i < 254:
				var cc: Color = kingdom_color_map[kid_var] as Color
				_border_slice_r[kid_i + 1] = clampi(int(cc.r * 255.0), 0, 255)
				_border_slice_g[kid_i + 1] = clampi(int(cc.g * 255.0), 0, 255)
				_border_slice_b[kid_i + 1] = clampi(int(cc.b * 255.0), 0, 255)
	var y_end: int = mini(_border_slice_y + maxi(1, max_rows), mh)
	for y in range(_border_slice_y, y_end):
		var row: int = y * mw
		var at_y_edge: bool = (y == 0 or y == mh - 1)
		for x in range(mw):
			var idx: int = row + x
			var off: int = idx * 4
			var kid: int = owners[idx]
			if kid < 0 or kid >= 254:
				_border_buf[off] = 0
				_border_buf[off + 1] = 0
				_border_buf[off + 2] = 0
				_border_buf[off + 3] = 0
			else:
				var slot: int = kid + 1
				_border_buf[off] = _border_slice_r[slot]
				_border_buf[off + 1] = _border_slice_g[slot]
				_border_buf[off + 2] = _border_slice_b[slot]
				_border_buf[off + 3] = slot
				if at_y_edge or x == 0 or x == mw - 1 or owners[idx - 1] != kid or owners[idx + 1] != kid or owners[idx - mw] != kid or owners[idx + mw] != kid:
					_mark_frontier_3x3(x, y, mw, mh)
	_border_slice_y = y_end
	if _border_slice_y >= mh:
		_border_slice_active = false
		_border_slice_y = 0
		border_image.set_data(mw, mh, false, Image.FORMAT_RGBA8, _border_buf)
		if border_frontier_image == null or border_frontier_image.get_width() != mw or border_frontier_image.get_height() != mh:
			border_frontier_image = Image.create(mw, mh, false, Image.FORMAT_L8)
		border_frontier_image.set_data(mw, mh, false, Image.FORMAT_L8, _border_frontier_buf)
		border_version += 1
		atlas_dirty = true
		minimap_dirty = true
		return true
	return false


func _rebuild_border_image() -> void:
	border_dirty = false
	_border_slice_active = false
	_border_slice_y = 0
	if border_image == null:
		return
	# v8.0.0 GPU-driven anti-aliased borders + L8 2-tile frontier early-out mask!
	var mw: int = world.map_w
	var mh: int = world.map_h
	var total: int = mw * mh
	var owners: PackedInt32Array = world.owner_grid
	if owners.size() < total:
		return
	if _border_buf.size() != total * 4:
		_border_buf.resize(total * 4)
	if _border_frontier_buf.size() != total:
		_border_frontier_buf.resize(total)
	_border_frontier_buf.fill(0)
	if _border_slice_r.size() != 256:
		_border_slice_r.resize(256)
		_border_slice_g.resize(256)
		_border_slice_b.resize(256)
	for kid_var in kingdom_color_map.keys():
		var kid_i: int = int(kid_var)
		if kid_i >= 0 and kid_i < 254:
			var cc: Color = kingdom_color_map[kid_var] as Color
			_border_slice_r[kid_i + 1] = clampi(int(cc.r * 255.0), 0, 255)
			_border_slice_g[kid_i + 1] = clampi(int(cc.g * 255.0), 0, 255)
			_border_slice_b[kid_i + 1] = clampi(int(cc.b * 255.0), 0, 255)
	for y in range(mh):
		var row: int = y * mw
		var at_y_edge: bool = (y == 0 or y == mh - 1)
		for x in range(mw):
			var idx: int = row + x
			var off: int = idx * 4
			var kid: int = owners[idx]
			if kid < 0 or kid >= 254:
				_border_buf[off] = 0
				_border_buf[off + 1] = 0
				_border_buf[off + 2] = 0
				_border_buf[off + 3] = 0
			else:
				var slot: int = kid + 1
				_border_buf[off] = _border_slice_r[slot]
				_border_buf[off + 1] = _border_slice_g[slot]
				_border_buf[off + 2] = _border_slice_b[slot]
				_border_buf[off + 3] = slot
				if at_y_edge or x == 0 or x == mw - 1 or owners[idx - 1] != kid or owners[idx + 1] != kid or owners[idx - mw] != kid or owners[idx + mw] != kid:
					_mark_frontier_3x3(x, y, mw, mh)
	border_image.set_data(mw, mh, false, Image.FORMAT_RGBA8, _border_buf)
	if border_frontier_image == null or border_frontier_image.get_width() != mw or border_frontier_image.get_height() != mh:
		border_frontier_image = Image.create(mw, mh, false, Image.FORMAT_L8)
	border_frontier_image.set_data(mw, mh, false, Image.FORMAT_L8, _border_frontier_buf)
	border_version += 1


func _rebuild_border_image_async() -> void:
	border_dirty = false
	_border_slice_active = false
	_border_slice_y = 0
	if border_image == null:
		return
	var mw: int = world.map_w
	var mh: int = world.map_h
	var total: int = mw * mh
	var owners: PackedInt32Array = world.owner_grid
	if owners.size() < total:
		return
	if _border_buf.size() != total * 4:
		_border_buf.resize(total * 4)
	if _border_frontier_buf.size() != total:
		_border_frontier_buf.resize(total)
	_border_frontier_buf.fill(0)
	if _border_slice_r.size() != 256:
		_border_slice_r.resize(256)
		_border_slice_g.resize(256)
		_border_slice_b.resize(256)
	for kid_var in kingdom_color_map.keys():
		var kid_i: int = int(kid_var)
		if kid_i >= 0 and kid_i < 254:
			var cc: Color = kingdom_color_map[kid_var] as Color
			_border_slice_r[kid_i + 1] = clampi(int(cc.r * 255.0), 0, 255)
			_border_slice_g[kid_i + 1] = clampi(int(cc.g * 255.0), 0, 255)
			_border_slice_b[kid_i + 1] = clampi(int(cc.b * 255.0), 0, 255)
	for y in range(mh):
		var row: int = y * mw
		var at_y_edge: bool = (y == 0 or y == mh - 1)
		for x in range(mw):
			var idx: int = row + x
			var off: int = idx * 4
			var kid: int = owners[idx]
			if kid < 0 or kid >= 254:
				_border_buf[off] = 0
				_border_buf[off + 1] = 0
				_border_buf[off + 2] = 0
				_border_buf[off + 3] = 0
			else:
				var slot: int = kid + 1
				_border_buf[off] = _border_slice_r[slot]
				_border_buf[off + 1] = _border_slice_g[slot]
				_border_buf[off + 2] = _border_slice_b[slot]
				_border_buf[off + 3] = slot
				if at_y_edge or x == 0 or x == mw - 1 or owners[idx - 1] != kid or owners[idx + 1] != kid or owners[idx - mw] != kid or owners[idx + mw] != kid:
					_mark_frontier_3x3(x, y, mw, mh)
		if (y & 31) == 31:
			await _slice_yield()
	border_image.set_data(mw, mh, false, Image.FORMAT_RGBA8, _border_buf)
	if border_frontier_image == null or border_frontier_image.get_width() != mw or border_frontier_image.get_height() != mh:
		border_frontier_image = Image.create(mw, mh, false, Image.FORMAT_L8)
	border_frontier_image.set_data(mw, mh, false, Image.FORMAT_L8, _border_frontier_buf)
	border_version += 1


# --- O(1) Helpers ---

func get_kingdom(kid: int) -> Dictionary:
	if kingdom_map.has(kid):
		return kingdom_map[kid] as Dictionary
	return {}


func get_city(cid: int) -> Dictionary:
	if city_map.has(cid):
		return city_map[cid] as Dictionary
	return {}


func _find_kingdom_capital(kid: int) -> Dictionary:
	var k: Dictionary = get_kingdom(kid)
	if not k.is_empty():
		var cap: Dictionary = get_city(int(k.get("capital_id", -1)))
		if not cap.is_empty() and int(cap["kingdom_id"]) == kid:
			return cap
	for c: Dictionary in cities:
		if int(c["kingdom_id"]) == kid:
			return c
	return {}


func _find_blight_kingdom_id() -> int:
	for k: Dictionary in kingdoms:
		if int(k["race"]) == Race.BLIGHT and bool(k["alive"]):
			return int(k["id"])
	return -1


func _find_enemy_city_in_range(my_kid: int, pos: Vector2, max_dist: float) -> Dictionary:
	var max_d2: float = max_dist * max_dist
	for c: Dictionary in cities:
		var okid: int = int(c["kingdom_id"])
		if okid == my_kid or get_relation(my_kid, okid) != Relation.WAR:
			continue
		var ct: Vector2i = c["tile"]
		if pos.distance_squared_to(world.tile_to_world(ct.x, ct.y)) <= max_d2:
			return c
	return {}


func _find_nearest_enemy_city(my_kid: int, pos: Vector2) -> Dictionary:
	if my_kid < 0:
		return {}
	var best: Dictionary = {}
	var best_d2: float = INF
	for c: Dictionary in cities:
		var okid: int = int(c["kingdom_id"])
		if okid == my_kid or get_relation(my_kid, okid) != Relation.WAR:
			continue
		var ct: Vector2i = c["tile"]
		var d2: float = pos.distance_squared_to(world.tile_to_world(ct.x, ct.y))
		if d2 < best_d2:
			best_d2 = d2
			best = c
	return best


func _rel_key(a: int, b: int) -> int:
	return (mini(a, b) << 24) | (maxi(a, b) & 0xFFFFFF)


func _is_rel_pair_alive(rk: Variant) -> bool:
	var lo: int = -1
	var hi: int = -1
	if rk is int:
		var ik: int = int(rk)
		lo = ik >> 24
		hi = ik & 0xFFFFFF
	else:
		var parts: PackedStringArray = str(rk).split("_")
		if parts.size() != 2:
			return false
		lo = parts[0].to_int()
		hi = parts[1].to_int()
	if not kingdom_map.has(lo) or not kingdom_map.has(hi):
		return false
	return bool((kingdom_map[lo] as Dictionary).get("alive", false)) and bool((kingdom_map[hi] as Dictionary).get("alive", false))


func _serialize_relations() -> Dictionary:
	var out: Dictionary = {}
	for rk in relations.keys():
		if rk is int:
			var ik: int = int(rk)
			out["%d_%d" % [ik >> 24, ik & 0xFFFFFF]] = int(relations[rk])
		else:
			out[str(rk)] = int(relations[rk])
	return out


func _deserialize_relations(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	var rd: Dictionary = raw as Dictionary
	for rk in rd.keys():
		if rk is int:
			out[int(rk)] = int(rd[rk])
		else:
			var parts: PackedStringArray = str(rk).split("_")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				var a_id: int = parts[0].to_int()
				var b_id: int = parts[1].to_int()
				if a_id >= 0 and b_id >= 0:
					out[_rel_key(a_id, b_id)] = int(rd[rk])
	return out


func get_relation(a: int, b: int) -> int:
	if a == b:
		return Relation.ALLIANCE
	var key: int = _rel_key(a, b)
	return int(relations.get(key, Relation.NEUTRAL))


func set_relation(a: int, b: int, rel: int) -> void:
	if a == b:
		return
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	var key: int = _rel_key(lo, hi)
	var prev: int = int(relations.get(key, Relation.NEUTRAL))
	relations[key] = rel
	var str_key: String = "%d_%d" % [lo, hi]
	if prev != Relation.WAR and rel == Relation.WAR:
		total_wars += 1
		var wn: String = "War of %s" % WAR_NOUNS[(lo * 7 + hi * 13 + year) % WAR_NOUNS.size()]
		active_wars[str_key] = {"name": wn, "start_year": year, "casualties": 0, "a": lo, "b": hi}
	elif prev == Relation.WAR and rel != Relation.WAR:
		total_wars = maxi(0, total_wars - 1)
		active_wars.erase(str_key)
	if prev != rel:
		diplomacy_version += 1
		diplo_dirty = true
		hud_dirty = true
		minimap_dirty = true


func _recount_wars() -> void:
	# Bug #9 fix: purge stale/dead/missing kingdoms from active_wars!
	var stale_keys: Array[String] = []
	for wk_var in active_wars.keys():
		var wk: String = str(wk_var)
		var wd: Dictionary = active_wars[wk_var] as Dictionary
		var ida_w: int = int(wd.get("a", -1))
		var idb_w: int = int(wd.get("b", -1))
		var ka_w: Dictionary = get_kingdom(ida_w)
		var kb_w: Dictionary = get_kingdom(idb_w)
		if ka_w.is_empty() or kb_w.is_empty() or not bool(ka_w["alive"]) or not bool(kb_w["alive"]) or get_relation(ida_w, idb_w) != Relation.WAR:
			stale_keys.append(wk)
	for sk: String in stale_keys:
		active_wars.erase(sk)
	# Also purge truces involving dead/missing kingdoms
	var stale_tr: Array[String] = []
	for tk_var in truce_years.keys():
		var tk_parts: PackedStringArray = str(tk_var).split("_")
		if tk_parts.size() != 2:
			stale_tr.append(str(tk_var))
			continue
		var tka: Dictionary = get_kingdom(tk_parts[0].to_int())
		var tkb: Dictionary = get_kingdom(tk_parts[1].to_int())
		if tka.is_empty() or tkb.is_empty() or not bool(tka["alive"]) or not bool(tkb["alive"]):
			stale_tr.append(str(tk_var))
	for stk: String in stale_tr:
		truce_years.erase(stk)

	var war_cnt: int = 0
	for i in range(kingdoms.size()):
		var ka: Dictionary = kingdoms[i]
		if not bool(ka["alive"]):
			continue
		var ida: int = int(ka["id"])
		for j in range(i + 1, kingdoms.size()):
			var kb: Dictionary = kingdoms[j]
			if not bool(kb["alive"]):
				continue
			if get_relation(ida, int(kb["id"])) == Relation.WAR:
				war_cnt += 1
	total_wars = war_cnt
	diplomacy_version += 1
	diplo_dirty = true
	hud_dirty = true


func get_kingdom_land(kid: int) -> int:
	if kid < 0:
		return 0
	var n: int = 0
	var arr: PackedInt32Array = world.owner_grid
	for i in range(0, arr.size(), 8):
		if arr[i] == kid:
			n += 8
	return n


func get_alive_kingdoms_count() -> int:
	var n: int = 0
	for k: Dictionary in kingdoms:
		if bool(k["alive"]):
			n += 1
	return n


func get_kingdom_pop(kid: int) -> int:
	var p: int = 0
	for c: Dictionary in cities:
		if int(c["kingdom_id"]) == kid:
			p += int(c["pop"])
	return p


func get_season_name() -> String:
	if month <= 3: return "Spring"
	if month <= 6: return "Summer"
	if month <= 9: return "Autumn"
	return "Winter"


func get_weather_name() -> String:
	return weather_creed.get_weather_name()


# --- Living Realms v15.0.0 Weather, Era, Creed, Divine Grasp & Coliseum Delegates ---

func get_weather_state() -> int:
	return weather_creed.weather_state


func set_weather_state(state: int, duration_sec: float = 28.0) -> void:
	weather_creed.set_weather_state(self, state, duration_sec)


func get_wind_vec() -> Vector2:
	return weather_creed.wind_vec


func get_era_modifiers() -> Dictionary:
	return weather_creed.get_era_modifiers(era_name)


func get_kingdom_creed(kid: int) -> String:
	var k: Dictionary = get_kingdom(kid)
	if k.is_empty():
		return "NONE"
	weather_creed.ensure_kingdom_defaults(k)
	return str(k["creed"])


func begin_divine_grasp(world_pos: Vector2, radius_px: float = 24.0) -> Dictionary:
	return weather_creed.begin_divine_grasp(self, world_pos, radius_px)


func move_divine_grasp(world_pos: Vector2) -> void:
	weather_creed.move_divine_grasp(self, world_pos)
	if bool(weather_creed.grasp_state["active"]) and str(weather_creed.grasp_state["kind"]) != "relic":
		_hash_dirty = true


func release_divine_grasp(world_pos: Vector2) -> Dictionary:
	var res: Dictionary = weather_creed.release_divine_grasp(self, world_pos)
	if bool(res.get("ok", false)) and str(res.get("kind", "")) != "relic":
		_hash_dirty = true
	return res


func is_divine_grasp_active() -> bool:
	return bool(weather_creed.grasp_state["active"])


func get_divine_grasp_state() -> Dictionary:
	return weather_creed.grasp_state.duplicate(true)


func update_power_charge(power_id: String, charge_sec: float) -> float:
	return weather_creed.update_power_charge(power_id, charge_sec)


func get_hover_cue(world_pos: Vector2) -> Dictionary:
	return weather_creed.get_hover_cue(world, agents, cities, world_pos)


func apply_coliseum_result(payload: Dictionary) -> Dictionary:
	return weather_creed.apply_coliseum_result(self, payload)


func _log(text: String, col: Color, pos: Vector2 = Vector2(-1, -1), icon: String = "scroll") -> void:
	var final_pos: Vector2 = _world_center() if pos.x < 0.0 else pos
	var entry: Dictionary = {"year": year, "text": text, "color": col, "pos": final_pos, "icon": icon}
	chronicle.push_front(entry)
	if chronicle.size() > MAX_CHRONICLE:
		chronicle.resize(MAX_CHRONICLE)
	chronicle_added.emit(entry)
	hud_dirty = true


func add_agent_deed(a: Dictionary, text: String) -> void:
	if a.is_empty() or text.is_empty():
		return
	var deeds: Array = a.get("deeds", []) as Array
	if deeds.has(text):
		deeds.erase(text)
	deeds.push_front(text)
	while deeds.size() > 4:
		deeds.pop_back()
	a["deeds"] = deeds


func get_agent_by_id(aid: int) -> Dictionary:
	if aid < 0:
		return {}
	if _agent_idx_by_id.has(aid):
		var idx: int = int(_agent_idx_by_id[aid])
		if idx >= 0 and idx < agents.size():
			var cand: Dictionary = agents[idx]
			if int(cand["id"]) == aid:
				return cand
	for a: Dictionary in agents:
		if int(a["id"]) == aid:
			return a
	return {}


func find_agent_near(wp: Vector2, max_dist_px: float = 28.0) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = max_dist_px
	var max_d2: float = max_dist_px * max_dist_px
	for a: Dictionary in agents:
		if float(a["hp"]) <= 0.0:
			continue
		var d2: float = wp.distance_squared_to(a["pos"] as Vector2)
		if d2 <= max_d2:
			var d: float = sqrt(d2)
			var score: float = d - (6.0 if bool(a["is_hero"]) else (2.5 if int(a["kills"]) >= 3 else 0.0))
			if score < best_score:
				best_score = score
				best = a
	return best


func bless_agent(aid: int) -> Dictionary:
	var a: Dictionary = get_agent_by_id(aid)
	if a.is_empty() or float(a["hp"]) <= 0.0:
		return {"ok": false, "msg": "Unit has fallen.", "color": Color(0.75, 0.72, 0.65), "pos": _world_center()}
	a["max_hp"] = float(a["max_hp"]) + 12.0
	a["hp"] = a["max_hp"]
	a["dmg"] = float(a["dmg"]) + 2.0
	a["mood"] = "Inspired"
	a["morale"] = 100.0
	a["energy"] = 100.0
	a["hunger"] = 100.0
	a["burn_t"] = 0.0
	a["poison_t"] = 0.0
	a["slow_t"] = 0.0
	if a.has("stats") and a["stats"] is Dictionary:
		var bs: Dictionary = a["stats"] as Dictionary
		bs["str"] = clampi(int(bs.get("str", 10)) + 1, 3, 40)
		bs["vit"] = clampi(int(bs.get("vit", 10)) + 1, 3, 40)
		bs["mor"] = 100
	var role: String = str(a["role"])
	if role != "farm" and role != "wildlife":
		var traits: Array = a.get("traits", []) as Array
		if not traits.has("BLESSED") and traits.size() < 2:
			traits.append("BLESSED")
			a["traits"] = traits
	a["aura"] = "amber"
	add_agent_deed(a, "Favored of the Gods")
	var pos: Vector2 = a["pos"] as Vector2
	var bcol := Color(1.0, 0.88, 0.40)
	visual_fx_cue.emit("bless", pos, bcol)
	visual_fx_cue.emit("promote", pos, bcol)
	world_event_fx.emit("magic", pos, bcol)
	sound_cue.emit("upgrade")
	return {"ok": true, "msg": "%s Blessed!" % str(a["name"]), "color": bcol, "pos": pos}


func _find_city_near(wp: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d2: float = INF
	for c: Dictionary in cities:
		var ct: Vector2i = c["tile"] as Vector2i
		var d2: float = wp.distance_squared_to(world.tile_to_world(ct.x, ct.y))
		if d2 < best_d2:
			best_d2 = d2
			best = c
	return best


func city_feast(city_id: int) -> Dictionary:
	var c: Dictionary = get_city(city_id)
	if c.is_empty():
		return {"ok": false, "msg": "City not found.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
	var k: Dictionary = get_kingdom(int(c["kingdom_id"]))
	var ct: Vector2i = c["tile"] as Vector2i
	var cwp: Vector2 = world.tile_to_world(ct.x, ct.y)
	c["pop"] = int(c["pop"]) + 2
	if not k.is_empty():
		k["stability"] = clampf(float(k.get("stability", 78.0)) + 12.0, 5.0, 100.0)
	_heal_units_and_cities(cwp, 130.0, 45.0, 20.0, "Celebrated Grand Feast", "Joyful")
	for a: Dictionary in agents:
		if int(a["city_id"]) == city_id and bool(a["is_hero"]):
			a["mood"] = "Inspired"
	var fcol := Color(1.0, 0.84, 0.34)
	visual_fx_cue.emit("festival", cwp, fcol)
	_emit_power_fx("festival", cwp, 120.0, fcol, 1)
	sound_cue.emit("dawn")
	_unlock_milestone("festival_host", "Festival Host", "Celebrated a grand festival in %s!" % str(c["name"]), cwp)
	_log("Y%d: Golden festival lit up %s (+2 pop, +12 stability)!" % [year, str(c["name"])], fcol, cwp, "crown")
	return {"ok": true, "msg": "Festival in %s!" % str(c["name"]), "color": fcol, "city_id": city_id}


func city_recruit(city_id: int) -> Dictionary:
	var c: Dictionary = get_city(city_id)
	if c.is_empty():
		return {"ok": false, "msg": "City not found.", "color": Color(0.72, 0.70, 0.65), "agent_id": -1}
	if agents.size() >= MAX_AGENTS:
		return {"ok": false, "msg": "Population cap reached (%d)." % MAX_AGENTS, "color": Color(0.78, 0.68, 0.48), "agent_id": -1}
	var kid: int = int(c["kingdom_id"])
	var k: Dictionary = get_kingdom(kid)
	if k.is_empty():
		return {"ok": false, "msg": "Kingdom has fallen.", "color": Color(0.72, 0.70, 0.65), "agent_id": -1}
	var race: int = int(k["race"])
	var ct: Vector2i = c["tile"] as Vector2i
	var cwp: Vector2 = world.tile_to_world(ct.x, ct.y) + Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(-18.0, 18.0))
	var make_champ: bool = int(c.get("tier", 0)) >= 2
	var unit: Dictionary = _spawn_agent(kid, city_id, race, "hero" if make_champ else "soldier", cwp, make_champ, false)
	if unit.is_empty():
		return {"ok": false, "msg": "Could not recruit defender.", "color": Color(0.72, 0.70, 0.65), "agent_id": -1}
	unit["mood"] = "Inspired"
	add_agent_deed(unit, "Sworn Defender of %s" % str(c["name"]))
	var col: Color = k["color"] as Color
	visual_fx_cue.emit("levelup", cwp, col)
	sound_cue.emit("upgrade")
	if make_champ:
		_log("Y%d: Champion %s enlisted to defend %s!" % [year, str(unit["name"]), str(c["name"])], col, cwp, "shield")
	return {"ok": true, "msg": "Recruited %s (%s)!" % [str(unit["name"]), "Champion" if make_champ else "Guard"], "color": col, "agent_id": int(unit["id"])}


func city_diplo_shift(city_id: int) -> Dictionary:
	var c: Dictionary = get_city(city_id)
	if c.is_empty():
		return {"ok": false, "msg": "City not found.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
	var ka: Dictionary = get_kingdom(int(c["kingdom_id"]))
	if ka.is_empty() or not bool(ka["alive"]):
		return {"ok": false, "msg": "Empire has fallen.", "color": Color(0.72, 0.70, 0.65), "city_id": -1}
	var ida: int = int(ka["id"])
	var cap_a: Vector2 = capital_pos_map.get(ida, world.tile_to_world((c["tile"] as Vector2i).x, (c["tile"] as Vector2i).y)) as Vector2
	var kb: Dictionary = {}
	var best_kd2: float = INF
	for ok: Dictionary in kingdoms:
		if not bool(ok["alive"]) or int(ok["id"]) == ida:
			continue
		var kp: Vector2 = capital_pos_map.get(int(ok["id"]), _world_center()) as Vector2
		var kd2: float = cap_a.distance_squared_to(kp)
		if kd2 < best_kd2:
			best_kd2 = kd2
			kb = ok
	if kb.is_empty():
		return {"ok": false, "msg": "No living rival empire.", "color": Color(0.72, 0.70, 0.65), "city_id": city_id}
	var idb: int = int(kb["id"])
	var cap_b: Vector2 = capital_pos_map.get(idb, _world_center()) as Vector2
	var was_war: bool = (get_relation(ida, idb) == Relation.WAR)
	if was_war:
		set_relation(ida, idb, Relation.TRUCE)
		truce_years["%d_%d" % [mini(ida, idb), maxi(ida, idb)]] = 4
		var tcol := Color(0.38, 0.92, 0.62)
		_emit_power_fx("spark_war", cap_a, 64.0, tcol, 0, cap_b)
		_log("Y%d: Truce forged: %s & %s!" % [year, str(ka["name"]), str(kb["name"])], tcol, cap_a, "scroll")
		return {"ok": true, "msg": "Truce: %s & %s" % [str(ka["name"]), str(kb["name"])], "color": tcol, "city_id": city_id}
	set_relation(ida, idb, Relation.WAR)
	var wcol := Color(0.96, 0.30, 0.28)
	_emit_power_fx("spark_war", cap_a, 64.0, wcol, 1, cap_b)
	_log("Y%d: %s declared war on %s!" % [year, str(ka["name"]), str(kb["name"])], wcol, cap_a, "flame")
	return {"ok": true, "msg": "War: %s vs %s!" % [str(ka["name"]), str(kb["name"])], "color": wcol, "city_id": city_id}


func get_best_hotspot() -> Dictionary:
	# Priority: siege > boss > active battle > tornado > eruption/fertility > high-kill hero > capital
	var best_siege: Dictionary = {}
	var best_st: float = 0.0
	for c: Dictionary in cities:
		if bool(c.get("under_siege", false)) and float(c.get("siege_timer", 0.0)) > best_st:
			best_st = float(c["siege_timer"])
			best_siege = c
	if not best_siege.is_empty():
		var st: Vector2i = best_siege["tile"] as Vector2i
		return {"pos": world.tile_to_world(st.x, st.y), "label": "Siege of %s!" % str(best_siege["name"]), "zoom": 1.6, "city_id": int(best_siege["id"]), "agent_id": -1}
	for a: Dictionary in agents:
		if float(a["hp"]) > 0.0 and str(a.get("species", "")) == "apex_alpha":
			return {"pos": a["pos"] as Vector2, "label": "Apex Alpha Sighting!", "zoom": 1.8, "city_id": -1, "agent_id": int(a["id"])}
	for a2: Dictionary in agents:
		if float(a2["hp"]) > 0.0 and int(a2.get("combat_target_id", -1)) >= 0 and float(a2.get("atk_timer", 0.0)) > 0.0:
			return {"pos": a2["pos"] as Vector2, "label": "Skirmish: %s!" % str(a2.get("name", "Warrior")), "zoom": 1.7, "city_id": int(a2.get("city_id", -1)), "agent_id": int(a2["id"])}
	if not tornadoes.is_empty():
		return {"pos": tornadoes[0]["pos"] as Vector2, "label": "Swirling Tornado!", "zoom": 1.3, "city_id": -1, "agent_id": -1}
	for fk_h in fertility_years.keys():
		if int(fertility_years[fk_h]) > 0:
			var fp: PackedStringArray = str(fk_h).split("_")
			if fp.size() == 2:
				return {"pos": world.tile_to_world(fp[0].to_int(), fp[1].to_int()), "label": "Fertile Ash Bloom!", "zoom": 1.1, "city_id": -1, "agent_id": -1}
	var best_hero: Dictionary = {}
	var best_kills: int = 2
	for ah: Dictionary in agents:
		if float(ah["hp"]) > 0.0 and int(ah.get("kills", 0)) > best_kills:
			best_kills = int(ah["kills"])
			best_hero = ah
	if not best_hero.is_empty():
		return {"pos": best_hero["pos"] as Vector2, "label": "%s (%d kills)" % [str(best_hero["name"]), best_kills], "zoom": 1.8, "city_id": int(best_hero.get("city_id", -1)), "agent_id": int(best_hero["id"])}
	for c_cap: Dictionary in cities:
		if bool(c_cap.get("is_capital", false)):
			var cap_t: Vector2i = c_cap["tile"] as Vector2i
			return {"pos": world.tile_to_world(cap_t.x, cap_t.y), "label": "Capital: %s" % str(c_cap["name"]), "zoom": 1.2, "city_id": int(c_cap["id"]), "agent_id": -1}
	return {"pos": _world_center(), "label": "Heart of the Realm", "zoom": 0.65, "city_id": -1, "agent_id": -1}


func promote_agent(aid: int) -> Dictionary:
	var a: Dictionary = get_agent_by_id(aid)
	if a.is_empty() or float(a["hp"]) <= 0.0:
		return {"ok": false, "msg": "Unit has fallen.", "color": Color(0.75, 0.72, 0.65), "pos": _world_center()}
	var pos: Vector2 = a["pos"] as Vector2
	var kid: int = int(a["kingdom_id"])
	var race: int = int(a["race"])
	var pcol: Color = kingdom_color_map.get(kid, Color(1.0, 0.82, 0.34)) as Color
	if bool(a["is_hero"]):
		a["level"] = int(a["level"]) + 1
		a["max_hp"] = float(a["max_hp"]) + 26.0
		a["hp"] = a["max_hp"]
		a["dmg"] = float(a["dmg"]) + 5.0
		a["mood"] = "Inspired"
		a["scale_mult"] = minf(1.36, float(a.get("scale_mult", 1.0)) + 0.03)
		add_agent_deed(a, "Ascended Lv.%d" % int(a["level"]))
		world_event_fx.emit("magic", pos, pcol)
		sound_cue.emit("upgrade")
		return {"ok": true, "msg": "%s Lv.%d!" % [str(a["name"]), int(a["level"])], "color": pcol, "pos": pos}
	a["is_hero"] = true
	a["role"] = "hero"
	a["title"] = "Champion"
	a["level"] = maxi(int(a["level"]), 3)
	a["max_hp"] = maxf(float(a["max_hp"]), 120.0) + 20.0
	a["hp"] = a["max_hp"]
	a["dmg"] = maxf(float(a["dmg"]), 19.0) + 3.0
	a["speed"] = maxf(float(a["speed"]), 44.0)
	a["scale_mult"] = clampf(maxf(float(a.get("scale_mult", 1.0)), 1.06), 0.90, 1.32)
	a["mood"] = "Inspired"
	a["morale"] = 100.0
	a["gear_tier"] = maxi(int(a.get("gear_tier", 1)), 2)
	if a.has("stats") and a["stats"] is Dictionary:
		var ps: Dictionary = a["stats"] as Dictionary
		ps["str"] = clampi(int(ps.get("str", 10)) + 2, 3, 40)
		ps["agi"] = clampi(int(ps.get("agi", 10)) + 1, 3, 40)
		ps["vit"] = clampi(int(ps.get("vit", 10)) + 2, 3, 40)
		ps["mor"] = 100
	if race >= 0:
		a["species"] = _pick_agent_species(race, "hero", true, false)
		a["npc_idx"] = -1
		a["aura"] = _hero_aura_for_race(race)
	elif str(a.get("aura", "")).is_empty():
		a["aura"] = "amber"
	add_agent_deed(a, "Crowned Champion")
	_log("Y%d: %s was crowned Champion!" % [year, str(a["name"])], pcol, pos, "crown")
	visual_fx_cue.emit("promote", pos, pcol)
	world_event_fx.emit("magic", pos, pcol)
	sound_cue.emit("upgrade")
	return {"ok": true, "msg": "%s Crowned!" % str(a["name"]), "color": pcol, "pos": pos}


# --- v10.0.0 Full World Serialization (Schema v4, auto-rescales legacy 320x320 v1..v3 saves!) ---

func _sanitize_save_vec2(raw: Vector2, max_x: float, max_y: float, min_pad: float = 8.0) -> Vector2:
	var fx: float = (max_x * 0.5) if not is_finite(raw.x) else raw.x
	var fy: float = (max_y * 0.5) if not is_finite(raw.y) else raw.y
	return Vector2(clampf(fx, min_pad, maxf(min_pad, max_x)), clampf(fy, min_pad, maxf(min_pad, max_y)))


func _scale_save_vec2(raw: Vector2, do_scale: bool, sx: float, sy: float, max_x: float, max_y: float, min_pad: float = 8.0) -> Vector2:
	var fx: float = (max_x * 0.5) if not is_finite(raw.x) else (raw.x * sx if do_scale else raw.x)
	var fy: float = (max_y * 0.5) if not is_finite(raw.y) else (raw.y * sy if do_scale else raw.y)
	return Vector2(clampf(fx, min_pad, maxf(min_pad, max_x)), clampf(fy, min_pad, maxf(min_pad, max_y)))


func _resample_byte_grid(src: PackedByteArray, src_w: int, dst_w: int, src_h: int = -1, dst_h: int = -1) -> PackedByteArray:
	var sh: int = src_h if src_h > 0 else src_w
	var dh: int = dst_h if dst_h > 0 else dst_w
	var out := PackedByteArray()
	out.resize(dst_w * dh)
	if src.size() < src_w * sh or src_w <= 0 or sh <= 0 or dst_w <= 0 or dh <= 0:
		return out
	var rx: float = float(src_w) / float(dst_w)
	var ry: float = float(sh) / float(dh)
	for y in range(dh):
		var sy: int = clampi(int(float(y) * ry), 0, sh - 1)
		var srow: int = sy * src_w
		var drow: int = y * dst_w
		for x in range(dst_w):
			var sx: int = clampi(int(float(x) * rx), 0, src_w - 1)
			out[drow + x] = src[srow + sx]
	return out


func _resample_int32_grid(src: PackedInt32Array, src_w: int, dst_w: int, src_h: int = -1, dst_h: int = -1) -> PackedInt32Array:
	var sh: int = src_h if src_h > 0 else src_w
	var dh: int = dst_h if dst_h > 0 else dst_w
	var out := PackedInt32Array()
	out.resize(dst_w * dh)
	out.fill(-1)
	if src.size() < src_w * sh or src_w <= 0 or sh <= 0 or dst_w <= 0 or dh <= 0:
		return out
	var rx: float = float(src_w) / float(dst_w)
	var ry: float = float(sh) / float(dh)
	for y in range(dh):
		var sy: int = clampi(int(float(y) * ry), 0, sh - 1)
		var srow: int = sy * src_w
		var drow: int = y * dst_w
		for x in range(dst_w):
			var sx: int = clampi(int(float(x) * rx), 0, src_w - 1)
			out[drow + x] = src[srow + sx]
	return out


func _resample_float32_grid(src: PackedFloat32Array, src_w: int, dst_w: int, src_h: int = -1, dst_h: int = -1) -> PackedFloat32Array:
	var sh: int = src_h if src_h > 0 else src_w
	var dh: int = dst_h if dst_h > 0 else dst_w
	var out := PackedFloat32Array()
	out.resize(dst_w * dh)
	if src.size() < src_w * sh or src_w <= 0 or sh <= 0 or dst_w <= 0 or dh <= 0:
		return out
	var rx: float = float(src_w) / float(dst_w)
	var ry: float = float(sh) / float(dh)
	for y in range(dh):
		var sy: int = clampi(int(float(y) * ry), 0, sh - 1)
		var srow: int = sy * src_w
		var drow: int = y * dst_w
		for x in range(dst_w):
			var sx: int = clampi(int(float(x) * rx), 0, src_w - 1)
			out[drow + x] = src[srow + sx]
	return out


func _resample_byte_grid_async(src: PackedByteArray, src_w: int, dst_w: int, src_h: int = -1, dst_h: int = -1) -> PackedByteArray:
	var sh: int = src_h if src_h > 0 else src_w
	var dh: int = dst_h if dst_h > 0 else dst_w
	var out := PackedByteArray()
	out.resize(dst_w * dh)
	if src.size() < src_w * sh or src_w <= 0 or sh <= 0 or dst_w <= 0 or dh <= 0:
		return out
	var rx: float = float(src_w) / float(dst_w)
	var ry: float = float(sh) / float(dh)
	for y in range(dh):
		var sy: int = clampi(int(float(y) * ry), 0, sh - 1)
		var srow: int = sy * src_w
		var drow: int = y * dst_w
		for x in range(dst_w):
			var sx: int = clampi(int(float(x) * rx), 0, src_w - 1)
			out[drow + x] = src[srow + sx]
		if (y & 31) == 31:
			await _slice_yield()
	return out


func _resample_int32_grid_async(src: PackedInt32Array, src_w: int, dst_w: int, src_h: int = -1, dst_h: int = -1) -> PackedInt32Array:
	var sh: int = src_h if src_h > 0 else src_w
	var dh: int = dst_h if dst_h > 0 else dst_w
	var out := PackedInt32Array()
	out.resize(dst_w * dh)
	out.fill(-1)
	if src.size() < src_w * sh or src_w <= 0 or sh <= 0 or dst_w <= 0 or dh <= 0:
		return out
	var rx: float = float(src_w) / float(dst_w)
	var ry: float = float(sh) / float(dh)
	for y in range(dh):
		var sy: int = clampi(int(float(y) * ry), 0, sh - 1)
		var srow: int = sy * src_w
		var drow: int = y * dst_w
		for x in range(dst_w):
			var sx: int = clampi(int(float(x) * rx), 0, src_w - 1)
			out[drow + x] = src[srow + sx]
		if (y & 31) == 31:
			await _slice_yield()
	return out


func _resample_float32_grid_async(src: PackedFloat32Array, src_w: int, dst_w: int, src_h: int = -1, dst_h: int = -1) -> PackedFloat32Array:
	var sh: int = src_h if src_h > 0 else src_w
	var dh: int = dst_h if dst_h > 0 else dst_w
	var out := PackedFloat32Array()
	out.resize(dst_w * dh)
	if src.size() < src_w * sh or src_w <= 0 or sh <= 0 or dst_w <= 0 or dh <= 0:
		return out
	var rx: float = float(src_w) / float(dst_w)
	var ry: float = float(sh) / float(dh)
	for y in range(dh):
		var sy: int = clampi(int(float(y) * ry), 0, sh - 1)
		var srow: int = sy * src_w
		var drow: int = y * dst_w
		for x in range(dst_w):
			var sx: int = clampi(int(float(x) * rx), 0, src_w - 1)
			out[drow + x] = src[srow + sx]
		if (y & 31) == 31:
			await _slice_yield()
	return out


func _rebuild_road_paths_from_cities_async(progress: Callable = Callable(), p_lo: float = 0.55, p_hi: float = 0.68) -> void:
	road_paths.clear()
	_road_keys.clear()
	for idx in range(world.road_grid.size()):
		var rk_old: int = world.road_grid[idx]
		if rk_old >= 1 and rk_old <= 5:
			world.road_grid[idx] = 0
		if (idx & 32767) == 32767:
			await _slice_yield()
	var budget: int = MAX_LOAD_ROAD_REBUILD
	var total_c: int = maxi(1, cities.size())
	var ci: int = 0
	for c: Dictionary in cities:
		ci += 1
		if budget <= 0:
			break
		_connect_city_highways(c, mini(2, budget))
		budget -= 1
		_report_progress(progress, lerpf(p_lo, p_hi, 0.5 * (float(ci) / float(total_c))), "Rebuilding highways...")
		await _slice_yield()
	var total_b: int = maxi(1, buildings.size())
	var bi_idx: int = 0
	for b: Dictionary in buildings:
		bi_idx += 1
		if budget <= 0:
			break
		if bool(b.get("is_center", false)):
			continue
		var hc: Dictionary = get_city(int(b.get("city_id", -1)))
		if hc.is_empty():
			continue
		var k: Dictionary = get_kingdom(int(hc["kingdom_id"]))
		var race: int = int(k.get("race", Race.HUMANS))
		var ct: Vector2i = hc["tile"] as Vector2i
		var bt: Vector2i = b["tile"] as Vector2i
		if maxi(absi(bt.x - ct.x), absi(bt.y - ct.y)) >= 2:
			var r_anchor: Vector2i = _find_nearest_road_tile(bt, 18)
			if r_anchor.x < 0 or r_anchor == bt:
				r_anchor = ct
			if _pave_road_line(r_anchor, bt, _race_road_kind(race), _race_bridge_style(race)):
				budget -= 1
			if (bi_idx & 3) == 0:
				_report_progress(progress, lerpf(p_lo, p_hi, 0.5 + 0.5 * (float(bi_idx) / float(total_b))), "Rebuilding roads...")
				await _slice_yield()
	road_version += 1


func _rebuild_road_paths_from_cities() -> void:
	road_paths.clear()
	_road_keys.clear()
	# Clear legacy road markings (1..5) while keeping farm soil plots (6) untouched!
	for idx in range(world.road_grid.size()):
		var rk_old: int = world.road_grid[idx]
		if rk_old >= 1 and rk_old <= 5:
			world.road_grid[idx] = 0
	for c: Dictionary in cities:
		_connect_city_highways(c, 2)
	for b: Dictionary in buildings:
		if bool(b.get("is_center", false)):
			continue
		var hc: Dictionary = get_city(int(b.get("city_id", -1)))
		if hc.is_empty():
			continue
		var k: Dictionary = get_kingdom(int(hc["kingdom_id"]))
		var race: int = int(k.get("race", Race.HUMANS))
		var ct: Vector2i = hc["tile"] as Vector2i
		var bt: Vector2i = b["tile"] as Vector2i
		if maxi(absi(bt.x - ct.x), absi(bt.y - ct.y)) >= 2:
			var r_anchor: Vector2i = _find_nearest_road_tile(bt, 18)
			if r_anchor.x < 0 or r_anchor == bt:
				r_anchor = ct
			_pave_road_line(r_anchor, bt, _race_road_kind(race), _race_bridge_style(race))
	road_version += 1


func _pack_elevation_u16(src: PackedFloat32Array) -> PackedByteArray:
	var n: int = src.size()
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var ev: float = src[i]
		if is_nan(ev) or is_inf(ev):
			ev = 0.0
		var q: int = clampi(int(round((ev - ELEV_Q_MIN) / ELEV_Q_STEP)), 0, ELEV_Q_MAX_U16)
		buf.encode_u16(i * 2, q)
	return buf


func _unpack_elevation_u16(buf: PackedByteArray, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var usable: int = mini(count, buf.size() / 2)
	for i in range(usable):
		out[i] = float(buf.decode_u16(i * 2)) * ELEV_Q_STEP + ELEV_Q_MIN
	return out


func _can_pack_owner_u8(owners: PackedInt32Array) -> bool:
	for oid: int in owners:
		if oid < -1 or oid >= 254:
			return false
	for kd: Dictionary in kingdoms:
		var kid_c: int = int(kd.get("id", -1))
		if kid_c < 0 or kid_c >= 254:
			return false
	return true


func _pack_owner_u8(owners: PackedInt32Array) -> PackedByteArray:
	var n: int = owners.size()
	var buf := PackedByteArray()
	buf.resize(n)
	for i in range(n):
		var oid: int = owners[i]
		buf[i] = 0 if oid < 0 else (oid + 1)
	return buf


func _unpack_owner_u8(buf: PackedByteArray) -> PackedInt32Array:
	var n: int = buf.size()
	var out := PackedInt32Array()
	out.resize(n)
	for i in range(n):
		var b: int = buf[i]
		out[i] = -1 if (b == 0 or b == 255) else (b - 1)
	return out


func _pack_road_paths_q16(paths: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rpd: Dictionary in paths:
		var pts: PackedVector2Array = rpd.get("points", PackedVector2Array()) as PackedVector2Array
		if pts.size() < 2:
			continue
		var q_buf := PackedByteArray()
		q_buf.resize(pts.size() * 4)
		for i in range(pts.size()):
			var p: Vector2 = pts[i]
			q_buf.encode_s16(i * 4, clampi(int(round(p.x)), -32768, 32767))
			q_buf.encode_s16(i * 4 + 2, clampi(int(round(p.y)), -32768, 32767))
		var entry: Dictionary = {
			"pts_q16": q_buf,
			"race_kind": int(rpd.get("race_kind", 5)),
		}
		if rpd.has("a_tile") and rpd["a_tile"] is Vector2i:
			entry["a_tile"] = rpd["a_tile"] as Vector2i
		if rpd.has("b_tile") and rpd["b_tile"] is Vector2i:
			entry["b_tile"] = rpd["b_tile"] as Vector2i
		out.append(entry)
	return out


func _unpack_road_paths_q16(arr: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rpv in arr:
		if not (rpv is Dictionary):
			continue
		var rpd: Dictionary = rpv as Dictionary
		var pts_raw: Variant = rpd.get("pts_q16", null)
		var pts := PackedVector2Array()
		if pts_raw is PackedByteArray:
			var pb: PackedByteArray = pts_raw as PackedByteArray
			var cnt: int = pb.size() / 4
			if cnt >= 2:
				pts.resize(cnt)
				for i in range(cnt):
					pts[i] = Vector2(float(pb.decode_s16(i * 4)), float(pb.decode_s16(i * 4 + 2)))
		elif pts_raw is PackedInt32Array:
			var pi: PackedInt32Array = pts_raw as PackedInt32Array
			var cnt_i: int = pi.size() / 2
			if cnt_i >= 2:
				pts.resize(cnt_i)
				for i in range(cnt_i):
					pts[i] = Vector2(float(pi[i * 2]), float(pi[i * 2 + 1]))
		if pts.size() < 2:
			continue
		var rec: Dictionary = {
			"points": pts,
			"race_kind": int(rpd.get("race_kind", 5)),
		}
		if rpd.has("a_tile") and rpd["a_tile"] is Vector2i:
			rec["a_tile"] = rpd["a_tile"] as Vector2i
		else:
			rec["a_tile"] = world.world_to_tile(pts[0])
		if rpd.has("b_tile") and rpd["b_tile"] is Vector2i:
			rec["b_tile"] = rpd["b_tile"] as Vector2i
		else:
			rec["b_tile"] = world.world_to_tile(pts[pts.size() - 1])
		out.append(rec)
	return out


func get_save_data() -> Dictionary:
	var bld_saved: Array[Dictionary] = []
	for b: Dictionary in buildings:
		var bc: Dictionary = b.duplicate(false)
		bc.erase("tex_ref") # never serialize Texture2D objects!
		bld_saved.append(bc)
	var agents_saved: Array[Dictionary] = []
	for a: Dictionary in agents:
		var ac: Dictionary = a.duplicate(true)
		ac.erase("_tex_sp")
		ac.erase("_tex_st")
		ac.erase("_tex_key")
		ac.erase("_tex_mode")
		agents_saved.append(ac)
	var total_pop_m: int = 0
	for c: Dictionary in cities:
		total_pop_m += int(c["pop"])
	var v7_data: Dictionary = weather_creed.to_save_dict()
	var can_u8: bool = _can_pack_owner_u8(world.owner_grid)
	var save_dict: Dictionary = {
		"save_schema": 7,
		"compact_grids": true,
		"world_size": world.get_world_size(),
		"map_w": world.map_w,
		"map_h": world.map_h,
		"chunks_x": world.chunks_x,
		"chunks_y": world.chunks_y,
		"map_size": world.map_size,
		"chunks_per_side": world.chunks_per_side,
		"world_seed": world.world_seed,
		"year": year,
		"month": month,
		"season_time": season_time,
		"weather": weather,
		"total_sim_time": total_sim_time,
		"total_wars": total_wars,
		"total_deaths": total_deaths,
		"era_name": era_name,
		"next_kingdom_id": _next_kingdom_id,
		"next_city_id": _next_city_id,
		"next_agent_id": _next_agent_id,
		"next_bld_id": _next_bld_id,
		"biomes": world.biomes.duplicate(),
		"elevation_u16": _pack_elevation_u16(world.elevation),
		"coast_dist": world.coast_dist.duplicate(),
		"road_grid": world.road_grid.duplicate(),
		"prop_grid": world.prop_grid.duplicate(),
		"bridges": world.bridges.duplicate(true),
		"landmarks": world.landmarks.duplicate(true),
		"volcanoes": _get_volcanoes_copy(),
		"road_paths_q16": _pack_road_paths_q16(road_paths),
		"milestones_unlocked": milestones_unlocked.duplicate(true),
		"fertility_years": fertility_years.duplicate(true),
		"farm_meta": farm_meta.duplicate(true),
		"kingdoms": kingdoms.duplicate(true),
		"cities": cities.duplicate(true),
		"buildings": bld_saved,
		"agents": agents_saved,
		"caravans": caravans.duplicate(true),
		"ships": ships.duplicate(true),
		"next_ship_id": _next_ship_id,
		"birds": birds.duplicate(true),
		"cats": cats.duplicate(true),
		"dogs": dogs.duplicate(true),
		"relations": _serialize_relations(),
		"active_wars": active_wars.duplicate(true),
		"truce_years": truce_years.duplicate(true),
		"chronicle": chronicle.duplicate(true),
		"meta_alive_empires": get_alive_kingdoms_count(),
		"meta_cities": cities.size(),
		"meta_pop": total_pop_m,
	}
	if can_u8:
		save_dict["owner_u8"] = _pack_owner_u8(world.owner_grid)
	else:
		save_dict["owner_grid"] = world.owner_grid.duplicate()
	for k7 in v7_data.keys():
		save_dict[k7] = v7_data[k7]
	return save_dict


func load_save_async(d: Dictionary, progress: Callable = Callable()) -> bool:
	var has_owners_a: bool = (
		(d.has("owner_grid") and d["owner_grid"] is PackedInt32Array)
		or (d.has("owner_u8") and d["owner_u8"] is PackedByteArray)
	)
	if d.is_empty() or not has_owners_a or not d.has("kingdoms") or not (d["kingdoms"] is Array):
		return false
	is_generating = true
	_slice_begin()
	prepare_world_boot()
	_report_progress(progress, 0.22, "Restoring world state...")

	world.world_seed = int(d.get("world_seed", 42))
	rng.seed = world.world_seed + 42
	year = maxi(1, int(d.get("year", 1)))
	month = clampi(int(d.get("month", 1)), 1, 12)
	var st_raw: float = float(d.get("season_time", 0.0))
	season_time = 0.0 if not is_finite(st_raw) else maxf(0.0, st_raw)
	weather = clampi(int(d.get("weather", 0)), 0, 2)
	var tst_raw: float = float(d.get("total_sim_time", 0.0))
	total_sim_time = 0.0 if not is_finite(tst_raw) else maxf(0.0, tst_raw)
	total_wars = maxi(0, int(d.get("total_wars", 0)))
	total_deaths = maxi(0, int(d.get("total_deaths", 0)))
	era_name = str(d.get("era_name", "Age of Dawn"))
	_next_kingdom_id = maxi(0, int(d.get("next_kingdom_id", 0)))
	_next_city_id = maxi(0, int(d.get("next_city_id", 0)))
	_next_agent_id = maxi(0, int(d.get("next_agent_id", 0)))
	_next_bld_id = maxi(0, int(d.get("next_bld_id", 0)))

	var src_owners: PackedInt32Array = (
		_unpack_owner_u8(d["owner_u8"] as PackedByteArray)
		if (d.has("owner_u8") and d["owner_u8"] is PackedByteArray)
		else (d["owner_grid"] as PackedInt32Array)
	)
	var src_w: int = int(d.get("map_w", 0))
	var src_h: int = int(d.get("map_h", 0))
	if src_w <= 0 or src_h <= 0:
		var legacy_sz: int = int(d.get("map_size", 0))
		if legacy_sz <= 0:
			legacy_sz = int(round(sqrt(float(src_owners.size()))))
		if legacy_sz <= 0:
			legacy_sz = 768 if (d.has("biomes") and d["biomes"] is PackedByteArray and (d["biomes"] as PackedByteArray).size() == 768 * 768) else (320 if (int(d.get("save_schema", 0)) <= 5 and int(d.get("save_schema", 0)) > 0) else world.map_w)
		src_w = legacy_sz
		src_h = legacy_sz
	_resolve_load_world_size(d, src_w, src_h)
	var src_sz: int = src_w
	var target_w: int = world.map_w
	var target_h: int = world.map_h
	var target_sz: int = target_w
	var target_total: int = target_w * target_h
	var need_rescale: bool = (src_w != target_w or src_h != target_h)
	var src_total: int = src_w * src_h
	var src_elev: PackedFloat32Array = (
		_unpack_elevation_u16(d["elevation_u16"] as PackedByteArray, src_total)
		if (d.has("elevation_u16") and d["elevation_u16"] is PackedByteArray)
		else ((d["elevation"] as PackedFloat32Array) if (d.has("elevation") and d["elevation"] is PackedFloat32Array) else PackedFloat32Array())
	)
	var tile_scale: float = float(target_w) / maxf(float(src_w), 1.0)
	var tile_scale_y: float = float(target_h) / maxf(float(src_h), 1.0)
	var src_tile_px: float = float(16 if src_w == 320 else RealmWorldGen.TILE_PX)
	var src_world_px: float = float(src_w) * src_tile_px
	var src_world_h_px: float = float(src_h) * src_tile_px
	var world_scale: float = float(world.world_w_px) / maxf(src_world_px, 1.0)
	var world_scale_y: float = float(world.world_h_px) / maxf(src_world_h_px, 1.0)
	var do_pos_scale: bool = need_rescale or not is_equal_approx(world_scale, 1.0) or not is_equal_approx(world_scale_y, 1.0)
	var max_w: float = float(world.world_w_px) - 8.0
	var max_h: float = float(world.world_h_px) - 8.0

	if need_rescale:
		world.owner_grid = await _resample_int32_grid_async(src_owners, src_sz, target_sz, src_h, target_h)
		world.biomes = await _resample_byte_grid_async(d["biomes"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("biomes") and d["biomes"] is PackedByteArray) else PackedByteArray()
		world.elevation = await _resample_float32_grid_async(src_elev, src_sz, target_sz, src_h, target_h) if not src_elev.is_empty() else PackedFloat32Array()
		world.coast_dist = await _resample_byte_grid_async(d["coast_dist"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("coast_dist") and d["coast_dist"] is PackedByteArray) else PackedByteArray()
		world.road_grid = await _resample_byte_grid_async(d["road_grid"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("road_grid") and d["road_grid"] is PackedByteArray) else PackedByteArray()
		world.prop_grid = await _resample_byte_grid_async(d["prop_grid"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("prop_grid") and d["prop_grid"] is PackedByteArray) else PackedByteArray()
	else:
		world.owner_grid = src_owners.duplicate()
		if world.owner_grid.size() != target_total:
			var old_os: int = world.owner_grid.size()
			world.owner_grid.resize(target_total)
			for oi_a in range(old_os, target_total):
				world.owner_grid[oi_a] = -1
		await _slice_yield()
		world.biomes = (d["biomes"] as PackedByteArray).duplicate() if (d.has("biomes") and d["biomes"] is PackedByteArray) else world.biomes
		await _slice_yield()
		world.elevation = src_elev.duplicate() if not src_elev.is_empty() else world.elevation
		await _slice_yield()
		world.coast_dist = (d["coast_dist"] as PackedByteArray).duplicate() if (d.has("coast_dist") and d["coast_dist"] is PackedByteArray) else world.coast_dist
		await _slice_yield()
		world.road_grid = (d["road_grid"] as PackedByteArray).duplicate() if (d.has("road_grid") and d["road_grid"] is PackedByteArray) else world.road_grid
		await _slice_yield()
		world.prop_grid = (d["prop_grid"] as PackedByteArray).duplicate() if (d.has("prop_grid") and d["prop_grid"] is PackedByteArray) else world.prop_grid

	if world.biomes.size() != target_total:
		world.biomes.resize(target_total)
	if world.elevation.size() != target_total:
		world.elevation.resize(target_total)
	if world.coast_dist.size() != target_total:
		world.coast_dist.resize(target_total)
	if world.road_grid.size() != target_total:
		world.road_grid.resize(target_total)
	if world.prop_grid.size() != target_total:
		world.prop_grid.resize(target_total)
	world.moisture.resize(target_total)
	world.moisture.fill(0.5)
	world.bridge_walk.resize(target_total)
	world.bridge_walk.fill(0)
	_report_progress(progress, 0.34, "Restoring landmarks & kingdoms...")
	await _slice_yield()

	world.bridges.clear()
	if d.has("bridges") and d["bridges"] is Array:
		for bv in (d["bridges"] as Array):
			if not (bv is Dictionary):
				continue
			var br: Dictionary = (bv as Dictionary).duplicate(true)
			var bt_raw: Variant = br.get("tile", Vector2i.ZERO)
			if not (bt_raw is Vector2i):
				continue
			var bt_old: Vector2i = bt_raw as Vector2i
			if need_rescale:
				br["tile"] = Vector2i(clampi(int(round(float(bt_old.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(bt_old.y) * tile_scale_y)), 0, target_h - 1))
				br["span"] = maxi(1, int(round(float(int(br.get("span", 1))) * tile_scale)))
			else:
				br["tile"] = Vector2i(clampi(bt_old.x, 0, target_sz - 1), clampi(bt_old.y, 0, target_h - 1))
			if br.has("center_wp") and br["center_wp"] is Vector2:
				br["center_wp"] = _scale_save_vec2(br["center_wp"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			var bsx: int = 1 if str(br.get("dir", "h")) == "h" else 0
			var bsy: int = 0 if bsx == 1 else 1
			var btile: Vector2i = br["tile"] as Vector2i
			for bk in range(maxi(1, int(br.get("span", 1)))):
				var bwx: int = btile.x + bsx * bk
				var bwy: int = btile.y + bsy * bk
				if world.in_bounds(bwx, bwy):
					world.bridge_walk[bwy * target_sz + bwx] = 1
			world.bridges.append(br)

	world.landmarks.clear()
	if d.has("landmarks") and d["landmarks"] is Array:
		for lv in (d["landmarks"] as Array):
			if not (lv is Dictionary):
				continue
			var ld: Dictionary = (lv as Dictionary).duplicate(true)
			if ld.has("tile") and ld["tile"] is Vector2i:
				var lt_old: Vector2i = ld["tile"] as Vector2i
				if need_rescale:
					ld["tile"] = Vector2i(clampi(int(round(float(lt_old.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(lt_old.y) * tile_scale_y)), 0, target_h - 1))
				else:
					ld["tile"] = Vector2i(clampi(lt_old.x, 0, target_sz - 1), clampi(lt_old.y, 0, target_h - 1))
			else:
				continue
			world.landmarks.append(ld)

	var restored_volcanoes: Array[Vector2i] = []
	if d.has("volcanoes") and d["volcanoes"] is Array:
		for vv in (d["volcanoes"] as Array):
			if vv is Vector2i:
				var vt_raw: Vector2i = vv as Vector2i
				if need_rescale:
					vt_raw = Vector2i(clampi(int(round(float(vt_raw.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(vt_raw.y) * tile_scale_y)), 0, target_h - 1))
				else:
					vt_raw = Vector2i(clampi(vt_raw.x, 0, target_sz - 1), clampi(vt_raw.y, 0, target_h - 1))
				restored_volcanoes.append(vt_raw)
	else:
		restored_volcanoes = _derive_volcanoes_from_biomes()
	var wv_var: Variant = world.get("volcanoes")
	if wv_var is Array:
		var wv_arr: Array = wv_var as Array
		wv_arr.clear()
		for vt: Vector2i in restored_volcanoes:
			wv_arr.append(vt)

	kingdoms.clear()
	kingdom_map.clear()
	kingdom_color_map.clear()
	kingdom_race_map.clear()
	for kv in (d["kingdoms"] as Array):
		if not (kv is Dictionary):
			continue
		var kd: Dictionary = (kv as Dictionary).duplicate(true)
		if not kd.has("id") or not (kd.get("color", null) is Color):
			continue
		weather_creed.ensure_kingdom_defaults(kd)
		kd["arch_style"] = resolve_kingdom_arch_style(kd)
		kingdoms.append(kd)
		var kid: int = int(kd["id"])
		kingdom_map[kid] = kd
		kingdom_color_map[kid] = kd["color"] as Color
		kingdom_race_map[kid] = int(kd.get("race", Race.HUMANS))

	cities.clear()
	city_map.clear()
	capital_pos_map.clear()
	if d.has("cities") and d["cities"] is Array:
		for cv in (d["cities"] as Array):
			if not (cv is Dictionary):
				continue
			var cd: Dictionary = (cv as Dictionary).duplicate(true)
			if not cd.has("id") or not (cd.get("tile", null) is Vector2i):
				continue
			var ct_old: Vector2i = cd["tile"] as Vector2i
			if need_rescale:
				cd["tile"] = Vector2i(clampi(int(round(float(ct_old.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(ct_old.y) * tile_scale_y)), 0, target_h - 1))
				cd["radius"] = maxi(6, int(round(float(int(cd.get("radius", 7))) * tile_scale)))
			else:
				cd["tile"] = Vector2i(clampi(ct_old.x, 0, target_sz - 1), clampi(ct_old.y, 0, target_h - 1))
				cd["radius"] = maxi(6, int(cd.get("radius", 14)))
			cd["pop"] = maxi(1, int(cd.get("pop", 6)))
			cd["max_hp"] = maxf(20.0, float(cd.get("max_hp", 140.0)))
			cd["hp"] = clampf(float(cd.get("hp", cd["max_hp"])), 1.0, float(cd["max_hp"]))
			if not cd.has("siege_timer"):
				cd["siege_timer"] = 0.0
			if not cd.has("under_siege"):
				cd["under_siege"] = false
			if not cd.has("siege_flash"):
				cd["siege_flash"] = 0.0
			cities.append(cd)
			city_map[int(cd["id"])] = cd
			if bool(cd.get("is_capital", false)):
				var ct: Vector2i = cd["tile"] as Vector2i
				capital_pos_map[int(cd.get("kingdom_id", -1))] = world.tile_to_world(ct.x, ct.y)
	await _slice_yield()

	buildings.clear()
	_ensure_world_sized_buffers()
	for ci in range(world.total_chunks):
		(chunk_buildings[ci] as Array).clear()
	if d.has("buildings") and d["buildings"] is Array:
		var bi_cnt: int = 0
		for bv2 in (d["buildings"] as Array):
			bi_cnt += 1
			if not (bv2 is Dictionary):
				continue
			var bd: Dictionary = (bv2 as Dictionary).duplicate(true)
			if bd.has("tile") and bd["tile"] is Vector2i:
				var bt_o: Vector2i = bd["tile"] as Vector2i
				var bt_n: Vector2i = Vector2i(
					clampi(int(round(float(bt_o.x) * tile_scale)) if need_rescale else bt_o.x, 0, target_sz - 1),
					clampi(int(round(float(bt_o.y) * tile_scale_y)) if need_rescale else bt_o.y, 0, target_h - 1)
				)
				bd["tile"] = bt_n
				if need_rescale or not (bd.get("pos", null) is Vector2):
					bd["pos"] = world.tile_to_world(bt_n.x, bt_n.y)
			elif bd.has("pos") and bd["pos"] is Vector2:
				bd["pos"] = _scale_save_vec2(bd["pos"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
				bd["tile"] = world.world_to_tile(bd["pos"] as Vector2)
			else:
				continue
			var sp_n: String = str(bd.get("sprite", ""))
			var b_tex: Texture2D = atlas.get_building_tex(sp_n)
			if b_tex == null:
				var b_kid: int = int(bd.get("kingdom_id", -1))
				var b_race: int = int(kingdom_race_map.get(b_kid, Race.HUMANS))
				var fb_sp: String = str(CENTER_BUILDING_BY_RACE.get(b_race, "v170_hum_keep.png"))
				b_tex = atlas.get_building_tex(fb_sp)
				if b_tex != null:
					bd["sprite"] = fb_sp
			bd["tex_ref"] = b_tex
			buildings.append(bd)
			var bp: Vector2 = bd["pos"] as Vector2
			var bt: Vector2i = world.world_to_tile(bp)
			var bci: int = world.get_chunk_idx(bt.x, bt.y)
			if bci >= 0 and bci < chunk_buildings.size():
				(chunk_buildings[bci] as Array).append(bd)
			if (bi_cnt & 63) == 0:
				await _slice_yield()

	_report_progress(progress, 0.44, "Restoring citizens & armies...")
	agents.clear()
	if d.has("agents") and d["agents"] is Array:
		var ag_cnt: int = 0
		for av in (d["agents"] as Array):
			ag_cnt += 1
			if not (av is Dictionary):
				continue
			var ad: Dictionary = (av as Dictionary).duplicate(true)
			if not (ad.get("pos", null) is Vector2):
				continue
			var hp_max_l: float = maxf(1.0, float(ad.get("max_hp", 24.0)))
			var hp_l: float = float(ad.get("hp", hp_max_l))
			if not is_finite(hp_l) or not is_finite(hp_max_l) or hp_l <= 0.0:
				continue
			ad["max_hp"] = hp_max_l
			ad["hp"] = clampf(hp_l, 0.5, hp_max_l)
			for pkey: String in ["pos", "prev_pos", "target"]:
				if ad.has(pkey) and ad[pkey] is Vector2:
					ad[pkey] = _scale_save_vec2(ad[pkey] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			if str(ad.get("species", "")) == "rpg_npc":
				var arace: int = int(ad.get("race", Race.HUMANS))
				var bank: Array = CITIZEN_KEYS_BY_RACE.get(arace, CITIZEN_KEYS_BY_RACE[Race.HUMANS]) as Array
				ad["species"] = str(bank[posmod(int(ad.get("id", 0)), bank.size())])
				ad["npc_idx"] = -1
			_ensure_agent_brain_fields(ad)
			agents.append(ad)
			if (ag_cnt & 63) == 0:
				await _slice_yield()

	caravans.clear()
	if d.has("caravans") and d["caravans"] is Array:
		for cv2 in (d["caravans"] as Array):
			if not (cv2 is Dictionary):
				continue
			var cvd: Dictionary = (cv2 as Dictionary).duplicate(true)
			if not (cvd.get("pos", null) is Vector2) or not (cvd.get("dest", null) is Vector2):
				continue
			for ckey: String in ["pos", "prev_pos", "dest"]:
				if cvd.has(ckey) and cvd[ckey] is Vector2:
					cvd[ckey] = _scale_save_vec2(cvd[ckey] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			if not cvd.has("prev_pos"):
				cvd["prev_pos"] = cvd["pos"]
			if not cvd.has("kid"):
				cvd["kid"] = -1
			if not cvd.has("dest_kid"):
				cvd["dest_kid"] = -1
			if not cvd.has("kind"):
				cvd["kind"] = "cart"
			if not cvd.has("speed"):
				cvd["speed"] = 46.0 if str(cvd["kind"]) == "boat" else 32.0
			if not cvd.has("facing") or not (cvd["facing"] is Vector2):
				cvd["facing"] = Vector2.RIGHT
			if not cvd.has("id") or int(cvd["id"]) <= 0:
				cvd["id"] = _next_caravan_id
				_next_caravan_id += 1
			else:
				_next_caravan_id = maxi(_next_caravan_id, int(cvd["id"]) + 1)
			caravans.append(cvd)
	_load_ships_from_dict(d, do_pos_scale, world_scale, world_scale_y)
	birds.clear()
	if d.has("birds") and d["birds"] is Array:
		for bv3 in (d["birds"] as Array):
			if not (bv3 is Dictionary):
				continue
			var bvd: Dictionary = (bv3 as Dictionary).duplicate(true)
			if not (bvd.get("pos", null) is Vector2):
				continue
			bvd["pos"] = _scale_save_vec2(bvd["pos"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w - 20.0, max_h - 20.0, 28.0)
			if bvd.has("vel") and bvd["vel"] is Vector2:
				var bvel: Vector2 = bvd["vel"] as Vector2
				if not (is_finite(bvel.x) and is_finite(bvel.y)):
					bvd["vel"] = Vector2(22.0, 6.0)
			else:
				bvd["vel"] = Vector2(22.0, 6.0)
			birds.append(bvd)
	cats.clear()
	if d.has("cats") and d["cats"] is Array:
		for ct2 in (d["cats"] as Array):
			if not (ct2 is Dictionary):
				continue
			var ctd: Dictionary = (ct2 as Dictionary).duplicate(true)
			if not (ctd.get("pos", null) is Vector2) or not city_map.has(int(ctd.get("city_id", -1))):
				continue
			for k_ct: String in ["pos", "target"]:
				if ctd.has(k_ct) and ctd[k_ct] is Vector2:
					ctd[k_ct] = _scale_save_vec2(ctd[k_ct] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			cats.append(ctd)
	dogs.clear()
	_next_dog_id = 0
	if d.has("dogs") and d["dogs"] is Array:
		for dgv in (d["dogs"] as Array):
			if not (dgv is Dictionary):
				continue
			var dgd: Dictionary = (dgv as Dictionary).duplicate(true)
			if not (dgd.get("pos", null) is Vector2):
				continue
			var br_s: String = str(dgd.get("breed", "dog_golden"))
			if not DOG_BREEDS.has(br_s):
				br_s = "dog_golden"
			dgd["breed"] = br_s
			for k_dg: String in ["pos", "target"]:
				if dgd.has(k_dg) and dgd[k_dg] is Vector2:
					dgd[k_dg] = _scale_save_vec2(dgd[k_dg] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			_next_dog_id = maxi(_next_dog_id, int(dgd.get("id", 0)) + 1)
			dogs.append(dgd)
	else:
		_init_dogs()

	projectiles.clear()
	tornadoes.clear()
	ghosts.clear()
	_dead_indices.clear()
	_reset_agent_cursor()
	for bi in range(_hash_buckets.size()):
		(_hash_buckets[bi] as Array).clear()
	_dirty_buckets.clear()
	_astar_hf.clear()
	_astar_hn.clear()
	relations = _deserialize_relations(d.get("relations", {}))
	active_wars = (d.get("active_wars", {}) as Dictionary).duplicate(true) if (d.get("active_wars", null) is Dictionary) else {}
	truce_years = (d.get("truce_years", {}) as Dictionary).duplicate(true) if (d.get("truce_years", null) is Dictionary) else {}
	chronicle.clear()
	if d.has("chronicle") and d["chronicle"] is Array:
		for chv in (d["chronicle"] as Array):
			if not (chv is Dictionary):
				continue
			var chd: Dictionary = (chv as Dictionary).duplicate(true)
			if chd.has("pos") and chd["pos"] is Vector2:
				chd["pos"] = _scale_save_vec2(chd["pos"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			chronicle.append(chd)
			if chronicle.size() >= MAX_CHRONICLE:
				break

	_rebuild_spatial_hash(agents.size())
	world._n_detail = FastNoiseLite.new()
	world._n_detail.seed = world.world_seed + 4243
	world._n_detail.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	world._n_detail.frequency = 0.045
	world._n_macro = FastNoiseLite.new()
	world._n_macro.seed = world.world_seed + 9187
	world._n_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	world._n_macro.frequency = 0.021

	milestones_unlocked = (d.get("milestones_unlocked", {}) as Dictionary).duplicate(true) if (d.get("milestones_unlocked", null) is Dictionary) else {}
	fertility_years.clear()
	if d.has("fertility_years") and d["fertility_years"] is Dictionary:
		for fk_ld in (d["fertility_years"] as Dictionary).keys():
			var yrs_left: int = int((d["fertility_years"] as Dictionary)[fk_ld])
			if yrs_left > 0:
				if need_rescale:
					var fpts: PackedStringArray = str(fk_ld).split("_")
					if fpts.size() == 2:
						var fx_n: int = clampi(int(round(float(fpts[0].to_int()) * tile_scale)), 0, target_sz - 1)
						var fy_n: int = clampi(int(round(float(fpts[1].to_int()) * tile_scale_y)), 0, target_h - 1)
						fertility_years["%d_%d" % [fx_n, fy_n]] = yrs_left
				else:
					fertility_years[str(fk_ld)] = yrs_left
	farm_meta.clear()
	if d.has("farm_meta") and d["farm_meta"] is Dictionary:
		for fmid in (d["farm_meta"] as Dictionary).keys():
			var fcid_k: int = int(fmid)
			if not city_map.has(fcid_k):
				continue
			var fm_raw: Variant = (d["farm_meta"] as Dictionary)[fmid]
			if not (fm_raw is Dictionary):
				continue
			var fmd: Dictionary = (fm_raw as Dictionary).duplicate(true)
			if not (fmd.get("center", null) is Vector2i):
				continue
			var fmc: Vector2i = fmd["center"] as Vector2i
			if need_rescale:
				fmd["center"] = Vector2i(clampi(int(round(float(fmc.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(fmc.y) * tile_scale_y)), 0, target_h - 1))
				fmd["tiles"] = maxi(0, int(round(float(int(fmd.get("tiles", 0))) * tile_scale * tile_scale_y)))
			else:
				fmd["center"] = Vector2i(clampi(fmc.x, 0, target_sz - 1), clampi(fmc.y, 0, target_h - 1))
				fmd["tiles"] = maxi(0, int(fmd.get("tiles", 0)))
			if int(fmd["tiles"]) > 0:
				farm_meta[fcid_k] = fmd
	else:
		for fc_ld: Dictionary in cities:
			var fcid: int = int(fc_ld["id"])
			var fcp: Vector2i = fc_ld["tile"] as Vector2i
			var fcnt: int = 0
			var fsum := Vector2.ZERO
			for dy_f in range(-18, 19):
				for dx_f in range(-18, 19):
					var ftx: int = fcp.x + dx_f
					var fty: int = fcp.y + dy_f
					if world.in_bounds(ftx, fty) and world.road_grid[fty * target_sz + ftx] == 6:
						fcnt += 1
						fsum += Vector2(float(ftx), float(fty))
			if fcnt > 0:
				var favg: Vector2 = fsum / float(fcnt)
				farm_meta[fcid] = {"center": Vector2i(int(round(favg.x)), int(round(favg.y))), "tiles": fcnt, "crop_kind": posmod(fcid, 3)}
			await _slice_yield()

	road_paths.clear()
	_road_keys.clear()
	var saved_schema: int = int(d.get("save_schema", 0))
	if (not need_rescale) and saved_schema >= 5 and d.has("road_paths_q16") and d["road_paths_q16"] is Array:
		road_paths = _unpack_road_paths_q16(d["road_paths_q16"] as Array)
		for rpd_q: Dictionary in road_paths:
			var ta_q: Vector2i = rpd_q["a_tile"] as Vector2i
			var tb_q: Vector2i = rpd_q["b_tile"] as Vector2i
			_road_keys[_road_pair_key(ta_q, tb_q)] = true
		if _are_road_paths_valid():
			road_version += 1
		else:
			await _rebuild_road_paths_from_cities_async(progress, 0.50, 0.62)
	elif (not need_rescale) and saved_schema >= 5 and d.has("road_paths") and d["road_paths"] is Array:
		for rpv in (d["road_paths"] as Array):
			if rpv is Dictionary:
				var rpd: Dictionary = rpv as Dictionary
				var pts_var: Variant = rpd.get("points", PackedVector2Array())
				if pts_var is PackedVector2Array and (pts_var as PackedVector2Array).size() >= 2:
					var dup_pts: PackedVector2Array = (pts_var as PackedVector2Array).duplicate()
					var ta_l: Vector2i = rpd["a_tile"] as Vector2i if (rpd.has("a_tile") and rpd["a_tile"] is Vector2i) else world.world_to_tile(dup_pts[0])
					var tb_l: Vector2i = rpd["b_tile"] as Vector2i if (rpd.has("b_tile") and rpd["b_tile"] is Vector2i) else world.world_to_tile(dup_pts[dup_pts.size() - 1])
					road_paths.append({"points": dup_pts, "race_kind": int(rpd.get("race_kind", 5)), "a_tile": ta_l, "b_tile": tb_l})
					_road_keys[_road_pair_key(ta_l, tb_l)] = true
		if _are_road_paths_valid():
			road_version += 1
		else:
			await _rebuild_road_paths_from_cities_async(progress, 0.50, 0.62)
	else:
		await _rebuild_road_paths_from_cities_async(progress, 0.50, 0.62)
	prune_orphan_roads()
	_rebuild_tree_accents()

	var bake_cb_prep: Callable = func(f: float, lbl: String) -> void:
		_report_progress(progress, lerpf(0.62, 0.74, clampf(f, 0.0, 1.0)), lbl)
	var bake_cb_chunks: Callable = func(f: float, lbl: String) -> void:
		_report_progress(progress, lerpf(0.74, 0.94, clampf(f, 0.0, 1.0)), lbl)
	if world.has_method("prepare_chunk_bake_async"):
		await world.prepare_chunk_bake_async(bake_cb_prep)
	else:
		world._build_water_mask()
		world.rebuild_region_fields()
	if world.has_method("bake_chunks_async"):
		await world.bake_chunks_async(bake_cb_chunks)
	else:
		world._bake_all_chunks()

	_report_progress(progress, 0.95, "Painting borders...")
	weather_creed.load_from_dict(d, weather, do_pos_scale, tile_scale, world_scale, target_sz, max_w, target_h, max_h, tile_scale_y, world_scale_y)
	weather = weather_creed.get_legacy_weather_code()
	_ensure_kingdom_sovereigns()
	border_image = Image.create(world.map_w, world.map_h, false, Image.FORMAT_RGBA8)
	border_frontier_image = Image.create(world.map_w, world.map_h, false, Image.FORMAT_L8)
	_recount_wars()
	await _rebuild_border_image_async()
	_mark_all_dirty()
	border_dirty = false
	_report_progress(progress, 1.0, "Realm restored")
	is_generating = false
	return true


func load_save_data(d: Dictionary) -> bool:
	var has_owners_s: bool = (
		(d.has("owner_grid") and d["owner_grid"] is PackedInt32Array)
		or (d.has("owner_u8") and d["owner_u8"] is PackedByteArray)
	)
	if d.is_empty() or not has_owners_s or not d.has("kingdoms") or not (d["kingdoms"] is Array):
		return false
	prepare_world_boot()
	world.world_seed = int(d.get("world_seed", 42))
	rng.seed = world.world_seed + 42
	year = maxi(1, int(d.get("year", 1)))
	month = clampi(int(d.get("month", 1)), 1, 12)
	var st_s_raw: float = float(d.get("season_time", 0.0))
	season_time = 0.0 if not is_finite(st_s_raw) else maxf(0.0, st_s_raw)
	weather = clampi(int(d.get("weather", 0)), 0, 2)
	var tst_s_raw: float = float(d.get("total_sim_time", 0.0))
	total_sim_time = 0.0 if not is_finite(tst_s_raw) else maxf(0.0, tst_s_raw)
	total_wars = maxi(0, int(d.get("total_wars", 0)))
	total_deaths = maxi(0, int(d.get("total_deaths", 0)))
	era_name = str(d.get("era_name", "Age of Dawn"))
	_next_kingdom_id = maxi(0, int(d.get("next_kingdom_id", 0)))
	_next_city_id = maxi(0, int(d.get("next_city_id", 0)))
	_next_agent_id = maxi(0, int(d.get("next_agent_id", 0)))
	_next_bld_id = maxi(0, int(d.get("next_bld_id", 0)))

	var src_owners: PackedInt32Array = (
		_unpack_owner_u8(d["owner_u8"] as PackedByteArray)
		if (d.has("owner_u8") and d["owner_u8"] is PackedByteArray)
		else (d["owner_grid"] as PackedInt32Array)
	)
	var src_w: int = int(d.get("map_w", 0))
	var src_h: int = int(d.get("map_h", 0))
	if src_w <= 0 or src_h <= 0:
		var legacy_sz: int = int(d.get("map_size", 0))
		if legacy_sz <= 0:
			legacy_sz = int(round(sqrt(float(src_owners.size()))))
		if legacy_sz <= 0:
			legacy_sz = 768 if (d.has("biomes") and d["biomes"] is PackedByteArray and (d["biomes"] as PackedByteArray).size() == 768 * 768) else (320 if (int(d.get("save_schema", 0)) <= 5 and int(d.get("save_schema", 0)) > 0) else world.map_w)
		src_w = legacy_sz
		src_h = legacy_sz
	_resolve_load_world_size(d, src_w, src_h)
	var src_sz: int = src_w
	var target_w: int = world.map_w
	var target_h: int = world.map_h
	var target_sz: int = target_w
	var target_total: int = target_w * target_h
	var need_rescale: bool = (src_w != target_w or src_h != target_h)
	var src_total: int = src_w * src_h
	var src_elev: PackedFloat32Array = (
		_unpack_elevation_u16(d["elevation_u16"] as PackedByteArray, src_total)
		if (d.has("elevation_u16") and d["elevation_u16"] is PackedByteArray)
		else ((d["elevation"] as PackedFloat32Array) if (d.has("elevation") and d["elevation"] is PackedFloat32Array) else PackedFloat32Array())
	)
	var tile_scale: float = float(target_w) / maxf(float(src_w), 1.0)
	var tile_scale_y: float = float(target_h) / maxf(float(src_h), 1.0)
	var src_tile_px: float = float(16 if src_w == 320 else RealmWorldGen.TILE_PX)
	var src_world_px: float = float(src_w) * src_tile_px
	var src_world_h_px: float = float(src_h) * src_tile_px
	var world_scale: float = float(world.world_w_px) / maxf(src_world_px, 1.0)
	var world_scale_y: float = float(world.world_h_px) / maxf(src_world_h_px, 1.0)
	var do_pos_scale: bool = need_rescale or not is_equal_approx(world_scale, 1.0) or not is_equal_approx(world_scale_y, 1.0)
	var max_w: float = float(world.world_w_px) - 8.0
	var max_h: float = float(world.world_h_px) - 8.0

	if need_rescale:
		world.owner_grid = _resample_int32_grid(src_owners, src_sz, target_sz, src_h, target_h)
		world.biomes = _resample_byte_grid(d["biomes"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("biomes") and d["biomes"] is PackedByteArray) else PackedByteArray()
		world.elevation = _resample_float32_grid(src_elev, src_sz, target_sz, src_h, target_h) if not src_elev.is_empty() else PackedFloat32Array()
		world.coast_dist = _resample_byte_grid(d["coast_dist"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("coast_dist") and d["coast_dist"] is PackedByteArray) else PackedByteArray()
		world.road_grid = _resample_byte_grid(d["road_grid"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("road_grid") and d["road_grid"] is PackedByteArray) else PackedByteArray()
		world.prop_grid = _resample_byte_grid(d["prop_grid"] as PackedByteArray, src_sz, target_sz, src_h, target_h) if (d.has("prop_grid") and d["prop_grid"] is PackedByteArray) else PackedByteArray()
	else:
		world.owner_grid = src_owners.duplicate()
		if world.owner_grid.size() != target_total:
			var old_os_s: int = world.owner_grid.size()
			world.owner_grid.resize(target_total)
			for oi_s in range(old_os_s, target_total):
				world.owner_grid[oi_s] = -1
		world.biomes = (d["biomes"] as PackedByteArray).duplicate() if (d.has("biomes") and d["biomes"] is PackedByteArray) else world.biomes
		world.elevation = src_elev.duplicate() if not src_elev.is_empty() else world.elevation
		world.coast_dist = (d["coast_dist"] as PackedByteArray).duplicate() if (d.has("coast_dist") and d["coast_dist"] is PackedByteArray) else world.coast_dist
		world.road_grid = (d["road_grid"] as PackedByteArray).duplicate() if (d.has("road_grid") and d["road_grid"] is PackedByteArray) else world.road_grid
		world.prop_grid = (d["prop_grid"] as PackedByteArray).duplicate() if (d.has("prop_grid") and d["prop_grid"] is PackedByteArray) else world.prop_grid

	if world.biomes.size() != target_total:
		world.biomes.resize(target_total)
	if world.elevation.size() != target_total:
		world.elevation.resize(target_total)
	if world.coast_dist.size() != target_total:
		world.coast_dist.resize(target_total)
	if world.road_grid.size() != target_total:
		world.road_grid.resize(target_total)
	if world.prop_grid.size() != target_total:
		world.prop_grid.resize(target_total)
	world.moisture.resize(target_total)
	world.moisture.fill(0.5)
	world.bridge_walk.resize(target_total)
	world.bridge_walk.fill(0)

	world.bridges.clear()
	if d.has("bridges") and d["bridges"] is Array:
		for bv in (d["bridges"] as Array):
			if not (bv is Dictionary):
				continue
			var br: Dictionary = (bv as Dictionary).duplicate(true)
			var bt_raw: Variant = br.get("tile", Vector2i.ZERO)
			if not (bt_raw is Vector2i):
				continue
			var bt_old: Vector2i = bt_raw as Vector2i
			if need_rescale:
				br["tile"] = Vector2i(clampi(int(round(float(bt_old.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(bt_old.y) * tile_scale_y)), 0, target_h - 1))
				br["span"] = maxi(1, int(round(float(int(br.get("span", 1))) * tile_scale)))
			else:
				br["tile"] = Vector2i(clampi(bt_old.x, 0, target_sz - 1), clampi(bt_old.y, 0, target_h - 1))
			if br.has("center_wp") and br["center_wp"] is Vector2:
				br["center_wp"] = _scale_save_vec2(br["center_wp"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			var bsx: int = 1 if str(br.get("dir", "h")) == "h" else 0
			var bsy: int = 0 if bsx == 1 else 1
			var btile: Vector2i = br["tile"] as Vector2i
			for bk in range(maxi(1, int(br.get("span", 1)))):
				var bwx: int = btile.x + bsx * bk
				var bwy: int = btile.y + bsy * bk
				if world.in_bounds(bwx, bwy):
					world.bridge_walk[bwy * target_sz + bwx] = 1
			world.bridges.append(br)

	world.landmarks.clear()
	if d.has("landmarks") and d["landmarks"] is Array:
		for lv in (d["landmarks"] as Array):
			if not (lv is Dictionary):
				continue
			var ld: Dictionary = (lv as Dictionary).duplicate(true)
			if ld.has("tile") and ld["tile"] is Vector2i:
				var lt_old: Vector2i = ld["tile"] as Vector2i
				if need_rescale:
					ld["tile"] = Vector2i(clampi(int(round(float(lt_old.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(lt_old.y) * tile_scale_y)), 0, target_h - 1))
				else:
					ld["tile"] = Vector2i(clampi(lt_old.x, 0, target_sz - 1), clampi(lt_old.y, 0, target_h - 1))
			else:
				continue
			world.landmarks.append(ld)

	var restored_volcanoes: Array[Vector2i] = []
	if d.has("volcanoes") and d["volcanoes"] is Array:
		for vv in (d["volcanoes"] as Array):
			if vv is Vector2i:
				var vt_raw: Vector2i = vv as Vector2i
				if need_rescale:
					vt_raw = Vector2i(clampi(int(round(float(vt_raw.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(vt_raw.y) * tile_scale_y)), 0, target_h - 1))
				else:
					vt_raw = Vector2i(clampi(vt_raw.x, 0, target_sz - 1), clampi(vt_raw.y, 0, target_h - 1))
				restored_volcanoes.append(vt_raw)
	else:
		restored_volcanoes = _derive_volcanoes_from_biomes()
	var wv_var: Variant = world.get("volcanoes")
	if wv_var is Array:
		var wv_arr: Array = wv_var as Array
		wv_arr.clear()
		for vt: Vector2i in restored_volcanoes:
			wv_arr.append(vt)

	kingdoms.clear()
	kingdom_map.clear()
	kingdom_color_map.clear()
	kingdom_race_map.clear()
	if d["kingdoms"] is Array:
		for kv in (d["kingdoms"] as Array):
			if not (kv is Dictionary):
				continue
			var kd: Dictionary = (kv as Dictionary).duplicate(true)
			if not kd.has("id") or not (kd.get("color", null) is Color):
				continue
			weather_creed.ensure_kingdom_defaults(kd)
			kingdoms.append(kd)
			var kid: int = int(kd["id"])
			kingdom_map[kid] = kd
			kingdom_color_map[kid] = kd["color"] as Color
			kingdom_race_map[kid] = int(kd.get("race", Race.HUMANS))

	cities.clear()
	city_map.clear()
	capital_pos_map.clear()
	if d.has("cities") and d["cities"] is Array:
		for cv in (d["cities"] as Array):
			if not (cv is Dictionary):
				continue
			var cd: Dictionary = (cv as Dictionary).duplicate(true)
			if not cd.has("id") or not (cd.get("tile", null) is Vector2i):
				continue
			var ct_old: Vector2i = cd["tile"] as Vector2i
			if need_rescale:
				cd["tile"] = Vector2i(clampi(int(round(float(ct_old.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(ct_old.y) * tile_scale_y)), 0, target_h - 1))
				cd["radius"] = maxi(6, int(round(float(int(cd.get("radius", 7))) * tile_scale)))
			else:
				cd["tile"] = Vector2i(clampi(ct_old.x, 0, target_sz - 1), clampi(ct_old.y, 0, target_h - 1))
				cd["radius"] = maxi(6, int(cd.get("radius", 14)))
			cd["pop"] = maxi(1, int(cd.get("pop", 6)))
			cd["max_hp"] = maxf(20.0, float(cd.get("max_hp", 140.0)))
			cd["hp"] = clampf(float(cd.get("hp", cd["max_hp"])), 1.0, float(cd["max_hp"]))
			if not cd.has("siege_timer"):
				cd["siege_timer"] = 0.0
			if not cd.has("under_siege"):
				cd["under_siege"] = false
			if not cd.has("siege_flash"):
				cd["siege_flash"] = 0.0
			cities.append(cd)
			city_map[int(cd["id"])] = cd
			if bool(cd.get("is_capital", false)):
				var ct: Vector2i = cd["tile"] as Vector2i
				capital_pos_map[int(cd.get("kingdom_id", -1))] = world.tile_to_world(ct.x, ct.y)

	buildings.clear()
	_ensure_world_sized_buffers()
	for ci in range(world.total_chunks):
		(chunk_buildings[ci] as Array).clear()
	if d.has("buildings") and d["buildings"] is Array:
		for bv2 in (d["buildings"] as Array):
			if not (bv2 is Dictionary):
				continue
			var bd: Dictionary = (bv2 as Dictionary).duplicate(true)
			if bd.has("tile") and bd["tile"] is Vector2i:
				var bt_o: Vector2i = bd["tile"] as Vector2i
				var bt_n: Vector2i = Vector2i(
					clampi(int(round(float(bt_o.x) * tile_scale)) if need_rescale else bt_o.x, 0, target_sz - 1),
					clampi(int(round(float(bt_o.y) * tile_scale_y)) if need_rescale else bt_o.y, 0, target_h - 1)
				)
				bd["tile"] = bt_n
				if need_rescale or not (bd.get("pos", null) is Vector2):
					bd["pos"] = world.tile_to_world(bt_n.x, bt_n.y)
			elif bd.has("pos") and bd["pos"] is Vector2:
				bd["pos"] = _scale_save_vec2(bd["pos"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
				bd["tile"] = world.world_to_tile(bd["pos"] as Vector2)
			else:
				continue
			var sp_n: String = str(bd.get("sprite", ""))
			var b_tex: Texture2D = atlas.get_building_tex(sp_n)
			if b_tex == null:
				var b_kid: int = int(bd.get("kingdom_id", -1))
				var b_race: int = int(kingdom_race_map.get(b_kid, Race.HUMANS))
				var fb_sp: String = str(CENTER_BUILDING_BY_RACE.get(b_race, "v170_hum_keep.png"))
				b_tex = atlas.get_building_tex(fb_sp)
				if b_tex != null:
					bd["sprite"] = fb_sp
			bd["tex_ref"] = b_tex
			buildings.append(bd)
			var bp: Vector2 = bd["pos"] as Vector2
			var bt: Vector2i = world.world_to_tile(bp)
			var bci: int = world.get_chunk_idx(bt.x, bt.y)
			if bci >= 0 and bci < chunk_buildings.size():
				(chunk_buildings[bci] as Array).append(bd)

	agents.clear()
	if d.has("agents") and d["agents"] is Array:
		for av in (d["agents"] as Array):
			if not (av is Dictionary):
				continue
			var ad: Dictionary = (av as Dictionary).duplicate(true)
			if not (ad.get("pos", null) is Vector2):
				continue
			var hp_max_l: float = maxf(1.0, float(ad.get("max_hp", 24.0)))
			var hp_l: float = float(ad.get("hp", hp_max_l))
			if not is_finite(hp_l) or not is_finite(hp_max_l) or hp_l <= 0.0:
				continue
			ad["max_hp"] = hp_max_l
			ad["hp"] = clampf(hp_l, 0.5, hp_max_l)
			for pkey: String in ["pos", "prev_pos", "target"]:
				if ad.has(pkey) and ad[pkey] is Vector2:
					ad[pkey] = _scale_save_vec2(ad[pkey] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			# Migrate legacy static rpg_npc citizens to animated v10 cit_* sheets!
			if str(ad.get("species", "")) == "rpg_npc":
				var arace: int = int(ad.get("race", Race.HUMANS))
				var bank: Array = CITIZEN_KEYS_BY_RACE.get(arace, CITIZEN_KEYS_BY_RACE[Race.HUMANS]) as Array
				ad["species"] = str(bank[posmod(int(ad.get("id", 0)), bank.size())])
				ad["npc_idx"] = -1
			_ensure_agent_brain_fields(ad)
			agents.append(ad)
	caravans.clear()
	if d.has("caravans") and d["caravans"] is Array:
		for cv2 in (d["caravans"] as Array):
			if not (cv2 is Dictionary):
				continue
			var cvd: Dictionary = (cv2 as Dictionary).duplicate(true)
			if not (cvd.get("pos", null) is Vector2) or not (cvd.get("dest", null) is Vector2):
				continue
			for ckey: String in ["pos", "prev_pos", "dest"]:
				if cvd.has(ckey) and cvd[ckey] is Vector2:
					cvd[ckey] = _scale_save_vec2(cvd[ckey] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			if not cvd.has("prev_pos"):
				cvd["prev_pos"] = cvd["pos"]
			if not cvd.has("kid"):
				cvd["kid"] = -1
			if not cvd.has("dest_kid"):
				cvd["dest_kid"] = -1
			if not cvd.has("kind"):
				cvd["kind"] = "cart"
			if not cvd.has("speed"):
				cvd["speed"] = 46.0 if str(cvd["kind"]) == "boat" else 32.0
			if not cvd.has("facing") or not (cvd["facing"] is Vector2):
				cvd["facing"] = Vector2.RIGHT
			if not cvd.has("id") or int(cvd["id"]) <= 0:
				cvd["id"] = _next_caravan_id
				_next_caravan_id += 1
			else:
				_next_caravan_id = maxi(_next_caravan_id, int(cvd["id"]) + 1)
			caravans.append(cvd)
	_load_ships_from_dict(d, do_pos_scale, world_scale, world_scale_y)
	birds.clear()
	if d.has("birds") and d["birds"] is Array:
		for bv3 in (d["birds"] as Array):
			if not (bv3 is Dictionary):
				continue
			var bvd: Dictionary = (bv3 as Dictionary).duplicate(true)
			if not (bvd.get("pos", null) is Vector2):
				continue
			bvd["pos"] = _scale_save_vec2(bvd["pos"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w - 20.0, max_h - 20.0, 28.0)
			if bvd.has("vel") and bvd["vel"] is Vector2:
				var bvel2: Vector2 = bvd["vel"] as Vector2
				if not (is_finite(bvel2.x) and is_finite(bvel2.y)):
					bvd["vel"] = Vector2(22.0, 6.0)
			else:
				bvd["vel"] = Vector2(22.0, 6.0)
			birds.append(bvd)
	cats.clear()
	if d.has("cats") and d["cats"] is Array:
		for ct2 in (d["cats"] as Array):
			if not (ct2 is Dictionary):
				continue
			var ctd: Dictionary = (ct2 as Dictionary).duplicate(true)
			if not (ctd.get("pos", null) is Vector2) or not city_map.has(int(ctd.get("city_id", -1))):
				continue
			for k_ct: String in ["pos", "target"]:
				if ctd.has(k_ct) and ctd[k_ct] is Vector2:
					ctd[k_ct] = _scale_save_vec2(ctd[k_ct] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			cats.append(ctd)
	dogs.clear()
	_next_dog_id = 0
	if d.has("dogs") and d["dogs"] is Array:
		for dgv in (d["dogs"] as Array):
			if not (dgv is Dictionary):
				continue
			var dgd: Dictionary = (dgv as Dictionary).duplicate(true)
			if not (dgd.get("pos", null) is Vector2):
				continue
			var br_s2: String = str(dgd.get("breed", "dog_golden"))
			if not DOG_BREEDS.has(br_s2):
				br_s2 = "dog_golden"
			dgd["breed"] = br_s2
			for k_dg2: String in ["pos", "target"]:
				if dgd.has(k_dg2) and dgd[k_dg2] is Vector2:
					dgd[k_dg2] = _scale_save_vec2(dgd[k_dg2] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			_next_dog_id = maxi(_next_dog_id, int(dgd.get("id", 0)) + 1)
			dogs.append(dgd)
	else:
		_init_dogs()
	projectiles.clear()
	tornadoes.clear()
	ghosts.clear()
	_dead_indices.clear()
	_reset_agent_cursor()
	for bi in range(_hash_buckets.size()):
		(_hash_buckets[bi] as Array).clear()
	_dirty_buckets.clear()
	_astar_hf.clear()
	_astar_hn.clear()
	relations = _deserialize_relations(d.get("relations", {}))
	active_wars = (d.get("active_wars", {}) as Dictionary).duplicate(true) if (d.get("active_wars", null) is Dictionary) else {}
	truce_years = (d.get("truce_years", {}) as Dictionary).duplicate(true) if (d.get("truce_years", null) is Dictionary) else {}
	chronicle.clear()
	if d.has("chronicle") and d["chronicle"] is Array:
		for chv in (d["chronicle"] as Array):
			if not (chv is Dictionary):
				continue
			var chd: Dictionary = (chv as Dictionary).duplicate(true)
			if chd.has("pos") and chd["pos"] is Vector2:
				chd["pos"] = _scale_save_vec2(chd["pos"] as Vector2, do_pos_scale, world_scale, world_scale_y, max_w, max_h)
			chronicle.append(chd)
			if chronicle.size() >= MAX_CHRONICLE:
				break

	_rebuild_spatial_hash(agents.size())
	world._n_detail = FastNoiseLite.new()
	world._n_detail.seed = world.world_seed + 4243
	world._n_detail.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	world._n_detail.frequency = 0.045
	world._n_macro = FastNoiseLite.new()
	world._n_macro.seed = world.world_seed + 9187
	world._n_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	world._n_macro.frequency = 0.021

	milestones_unlocked = (d.get("milestones_unlocked", {}) as Dictionary).duplicate(true)
	fertility_years.clear()
	if d.has("fertility_years") and d["fertility_years"] is Dictionary:
		for fk_ld in (d["fertility_years"] as Dictionary).keys():
			var yrs_left: int = int((d["fertility_years"] as Dictionary)[fk_ld])
			if yrs_left > 0:
				if need_rescale:
					var fpts: PackedStringArray = str(fk_ld).split("_")
					if fpts.size() == 2:
						var fx_n: int = clampi(int(round(float(fpts[0].to_int()) * tile_scale)), 0, target_sz - 1)
						var fy_n: int = clampi(int(round(float(fpts[1].to_int()) * tile_scale_y)), 0, target_h - 1)
						fertility_years["%d_%d" % [fx_n, fy_n]] = yrs_left
				else:
					fertility_years[str(fk_ld)] = yrs_left
	farm_meta.clear()
	if d.has("farm_meta") and d["farm_meta"] is Dictionary:
		for fmid in (d["farm_meta"] as Dictionary).keys():
			var fcid_k: int = int(fmid)
			if not city_map.has(fcid_k):
				continue
			var fm_raw: Variant = (d["farm_meta"] as Dictionary)[fmid]
			if not (fm_raw is Dictionary):
				continue
			var fmd: Dictionary = (fm_raw as Dictionary).duplicate(true)
			if not (fmd.get("center", null) is Vector2i):
				continue
			var fmc: Vector2i = fmd["center"] as Vector2i
			if need_rescale:
				fmd["center"] = Vector2i(clampi(int(round(float(fmc.x) * tile_scale)), 0, target_sz - 1), clampi(int(round(float(fmc.y) * tile_scale_y)), 0, target_h - 1))
				fmd["tiles"] = maxi(0, int(round(float(int(fmd.get("tiles", 0))) * tile_scale * tile_scale_y)))
			else:
				fmd["center"] = Vector2i(clampi(fmc.x, 0, target_sz - 1), clampi(fmc.y, 0, target_h - 1))
				fmd["tiles"] = maxi(0, int(fmd.get("tiles", 0)))
			if int(fmd["tiles"]) > 0:
				farm_meta[fcid_k] = fmd
	else:
		for fc_ld: Dictionary in cities:
			var fcid: int = int(fc_ld["id"])
			var fcp: Vector2i = fc_ld["tile"] as Vector2i
			var fcnt: int = 0
			var fsum := Vector2.ZERO
			for dy_f in range(-18, 19):
				for dx_f in range(-18, 19):
					var ftx: int = fcp.x + dx_f
					var fty: int = fcp.y + dy_f
					if world.in_bounds(ftx, fty) and world.road_grid[fty * target_sz + ftx] == 6:
						fcnt += 1
						fsum += Vector2(float(ftx), float(fty))
			if fcnt > 0:
				var favg: Vector2 = fsum / float(fcnt)
				farm_meta[fcid] = {"center": Vector2i(int(round(favg.x)), int(round(favg.y))), "tiles": fcnt, "crop_kind": posmod(fcid, 3)}

	road_paths.clear()
	_road_keys.clear()
	var saved_schema: int = int(d.get("save_schema", 0))
	if (not need_rescale) and saved_schema >= 5 and d.has("road_paths_q16") and d["road_paths_q16"] is Array:
		road_paths = _unpack_road_paths_q16(d["road_paths_q16"] as Array)
		for rpd_q2: Dictionary in road_paths:
			var ta_q2: Vector2i = rpd_q2["a_tile"] as Vector2i
			var tb_q2: Vector2i = rpd_q2["b_tile"] as Vector2i
			_road_keys[_road_pair_key(ta_q2, tb_q2)] = true
		if _are_road_paths_valid():
			road_version += 1
		else:
			_rebuild_road_paths_from_cities()
	elif (not need_rescale) and saved_schema >= 5 and d.has("road_paths") and d["road_paths"] is Array:
		for rpv in (d["road_paths"] as Array):
			if rpv is Dictionary:
				var rpd: Dictionary = rpv as Dictionary
				var pts_var: Variant = rpd.get("points", PackedVector2Array())
				if pts_var is PackedVector2Array and (pts_var as PackedVector2Array).size() >= 2:
					var dup_pts: PackedVector2Array = (pts_var as PackedVector2Array).duplicate()
					var ta_l2: Vector2i = rpd["a_tile"] as Vector2i if (rpd.has("a_tile") and rpd["a_tile"] is Vector2i) else world.world_to_tile(dup_pts[0])
					var tb_l2: Vector2i = rpd["b_tile"] as Vector2i if (rpd.has("b_tile") and rpd["b_tile"] is Vector2i) else world.world_to_tile(dup_pts[dup_pts.size() - 1])
					road_paths.append({"points": dup_pts, "race_kind": int(rpd.get("race_kind", 5)), "a_tile": ta_l2, "b_tile": tb_l2})
					_road_keys[_road_pair_key(ta_l2, tb_l2)] = true
		if _are_road_paths_valid():
			road_version += 1
		else:
			_rebuild_road_paths_from_cities()
	else:
		_rebuild_road_paths_from_cities()
	prune_orphan_roads()
	_rebuild_tree_accents()

	world.rebuild_region_fields(true)
	world._bake_all_chunks()
	weather_creed.load_from_dict(d, weather, do_pos_scale, tile_scale, world_scale, target_sz, max_w, target_h, max_h, tile_scale_y, world_scale_y)
	weather = weather_creed.get_legacy_weather_code()
	_ensure_kingdom_sovereigns()
	border_image = Image.create(world.map_w, world.map_h, false, Image.FORMAT_RGBA8)
	border_frontier_image = Image.create(world.map_w, world.map_h, false, Image.FORMAT_L8)
	_recount_wars()
	_rebuild_border_image()
	_mark_all_dirty()
	border_dirty = false
	return true
