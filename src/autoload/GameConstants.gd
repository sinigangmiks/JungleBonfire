extends Node

## App & release metadata (validated against git tags by release-android.yml).
const APP_VERSION: String = "16.2.0"
const APP_VERSION_CODE: int = 160200
const GITHUB_OWNER: String = "sinigangmiks"
const GITHUB_REPO: String = "JungleBonfire"

## Core world & simulation constants.
const GRID_SIZE: int = 40
const TILE_SIZE: int = 32
const WORLD_PIXEL_SIZE: int = GRID_SIZE * TILE_SIZE
const TICK_DT: float = 0.1

## Day / Dusk / Night cycle (seconds at 1x speed).
const CYCLE_SECONDS: float = 180.0
const DAY_SECONDS: float = 110.0
const DUSK_SECONDS: float = 20.0
const NIGHT_SECONDS: float = 50.0

## Jungle encroachment probabilities per dawn on unlit CLEARING tiles next to OVERGROWTH.
const ENCROACH_BASE: float = 0.12
const ENCROACH_MONSOON: float = 0.25

## Pre-allocated object pool caps (zero runtime instantiate/queue_free during combat waves).
const POOL_ENEMIES: int = 60
const POOL_PROJECTILES: int = 40
const POOL_LABELS: int = 24
const MAX_PATHS_PER_TICK: int = 6

## Combat, disease, and pacing constants.
const CORPSE_TTL_SECONDS: float = 45.0
const CORPSE_HARVEST_INFECTION: float = 10.0
const SPORE_CLOUD_DURATION: float = 6.0
const SPORE_CLOUD_INFECTION: float = 15.0
const SPORE_CLOUD_RADIUS: int = 1
const BOSS_NIGHT_INTERVAL: int = 7
const BUILDING_MAX_LEVEL: int = 3
const FEVER_INFECTION_THRESHOLD: float = 50.0
const LETHAL_INFECTION_THRESHOLD: float = 100.0
const RETREAT_HP_RATIO: float = 0.30
const PATH_RECALC_INTERVAL: float = 0.4
const HOLD_PERIMETER_RADIUS_TILES: int = 3
const LIGHT_MAX_LEVEL: int = 10

## Weather modifiers.
enum TileType {
	CLEARING,
	OVERGROWTH,
	IRONWOOD,
	RIVER,
	MUD_PATH,
	BOARDWALK,
	RUIN,
}

enum Weather {
	CLEAR,
	RAIN,
	MONSOON,
}

enum DayPhase {
	DAY,
	DUSK,
	NIGHT,
}

enum Role {
	GATHER,
	BUILD,
	CRAFT,
	HEAL,
	GUARD,
	REST,
}

enum GuardDoctrine {
	HOLD_PERIMETER,
	PATROL_PATH,
	INTERCEPT,
	RETREAT_AT_HP,
}

enum VillagerState {
	IDLE,
	MOVE,
	WORK,
	EAT,
	SLEEP,
	GUARD,
	RETREAT,
	HEAL,
	HARVEST,
	DEAD,
}

enum Trait {
	VENOM_RESISTANT,
	TRACKER,
	HEAVY_SLEEPER,
	BOTANIST,
	STALWART,
	SKITTISH,
}

enum EnemyState {
	IDLE,
	SEEK,
	ATTACK,
	STALK,
	FLEE,
	DEAD,
}

enum BuildingType {
	CAMPFIRE,
	BRAZIER,
	WATCHTOWER,
	TIMBER_CAMP,
	STILL,
	WALL,
	HUT,
	QUARANTINE_BED,
	WORKSHOP,
	KITCHEN,
	DOCK,
	SPIKE_TRAP,
}

## Movement/hauling speed multipliers by tile type. RIVER is impassable (0.0).
const HAUL_SPEED: Dictionary = {
	TileType.BOARDWALK: 1.5,
	TileType.MUD_PATH: 1.25,
	TileType.CLEARING: 1.0,
	TileType.OVERGROWTH: 0.5,
	TileType.IRONWOOD: 0.6,
	TileType.RUIN: 0.8,
	TileType.RIVER: 0.0,
}

const WEATHER_FUEL_MULT: Dictionary = {
	Weather.CLEAR: 1.0,
	Weather.RAIN: 1.2,
	Weather.MONSOON: 1.35,
}

const WEATHER_VISIBILITY_MULT: Dictionary = {
	Weather.CLEAR: 1.0,
	Weather.RAIN: 0.9,
	Weather.MONSOON: 0.75,
}

const WEATHER_MUTATION_BONUS: Dictionary = {
	Weather.CLEAR: 0.0,
	Weather.RAIN: 0.10,
	Weather.MONSOON: 0.25,
}

const WEATHER_ENCROACH_CHANCE: Dictionary = {
	Weather.CLEAR: ENCROACH_BASE,
	Weather.RAIN: ENCROACH_BASE,
	Weather.MONSOON: ENCROACH_MONSOON,
}

## Resource lists and definitions.
const RAW_RESOURCES: Array[String] = [
	"wood",
	"vines",
	"clay",
	"fish",
	"herbs",
	"water",
]

const REFINED_RESOURCES: Array[String] = [
	"treated_wood",
	"charcoal",
	"salve",
	"ration",
]

const BIO_MATERIALS: Array[String] = [
	"chitin_plate",
	"glow_gland",
	"venom_sac",
	"spore_core",
]

const RESOURCE_DEFS: Dictionary = {
	"wood": {
		"name": "Wood",
		"category": "raw",
		"fuel_value": 10.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#8b5a2b"),
	},
	"vines": {
		"name": "Vines",
		"category": "raw",
		"fuel_value": 2.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#4a8c3f"),
	},
	"clay": {
		"name": "Clay",
		"category": "raw",
		"fuel_value": 0.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#b36b4c"),
	},
	"fish": {
		"name": "Fish",
		"category": "raw",
		"fuel_value": 0.0,
		"nutrition": 22.0,
		"cure_infection": 0.0,
		"color": Color("#5da9c6"),
	},
	"herbs": {
		"name": "Herbs",
		"category": "raw",
		"fuel_value": 0.0,
		"nutrition": 4.0,
		"cure_infection": 5.0,
		"color": Color("#6cc26d"),
	},
	"water": {
		"name": "Clean Water",
		"category": "raw",
		"fuel_value": 0.0,
		"nutrition": 8.0,
		"cure_infection": 4.0,
		"color": Color("#4fc3f7"),
	},
	"treated_wood": {
		"name": "Treated Wood",
		"category": "refined",
		"fuel_value": 14.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#6d4c41"),
	},
	"charcoal": {
		"name": "Charcoal",
		"category": "refined",
		"fuel_value": 28.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#45484f"),
	},
	"salve": {
		"name": "Herbal Salve",
		"category": "refined",
		"fuel_value": 0.0,
		"nutrition": 0.0,
		"cure_infection": 40.0,
		"color": Color("#9be564"),
	},
	"ration": {
		"name": "Field Ration",
		"category": "refined",
		"fuel_value": 0.0,
		"nutrition": 45.0,
		"cure_infection": 0.0,
		"color": Color("#d4a359"),
	},
	"chitin_plate": {
		"name": "Chitin Plate",
		"category": "bio",
		"fuel_value": 0.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#7c6f9c"),
	},
	"glow_gland": {
		"name": "Glow Gland",
		"category": "bio",
		"fuel_value": 18.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#69f0ae"),
	},
	"venom_sac": {
		"name": "Venom Sac",
		"category": "bio",
		"fuel_value": 0.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#c6ff00"),
	},
	"spore_core": {
		"name": "Spore Core",
		"category": "bio",
		"fuel_value": 0.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#e040fb"),
	},
	"ruin_tech": {
		"name": "Ruin Relic",
		"category": "relic",
		"fuel_value": 0.0,
		"nutrition": 0.0,
		"cure_infection": 0.0,
		"color": Color("#4dd0e1"),
	},
}

## Unlockable settlement technologies (v1.0.0 Heart of the Canopy).
const TECH_DEFS: Dictionary = {
	"ironwood_framing": {
		"id": "ironwood_framing",
		"name": "Ironwood Framing",
		"desc": "+25% building max HP",
		"cost": {"wood": 12, "ruin_tech": 1},
		"bonus_key": "building_hp_mult",
		"bonus_val": 0.25,
	},
	"refined_torches": {
		"id": "refined_torches",
		"name": "Refined Torches",
		"desc": "+20% light radius, -15% fuel drain",
		"cost": {"charcoal": 6, "glow_gland": 1},
		"bonus_key": "light_radius_mult",
		"bonus_val": 0.20,
		"fuel_reduction": 0.15,
	},
	"antivenom_distillation": {
		"id": "antivenom_distillation",
		"name": "Antivenom Distillation",
		"desc": "+1 bonus salve per craft, -25% spore infection",
		"cost": {"herbs": 8, "venom_sac": 1},
		"bonus_key": "salve_bonus",
		"bonus_val": 1.0,
		"infection_reduction": 0.25,
	},
	"chitin_forging": {
		"id": "chitin_forging",
		"name": "Chitin Forging",
		"desc": "+20% guard damage",
		"cost": {"treated_wood": 6, "chitin_plate": 2},
		"bonus_key": "guard_dmg_mult",
		"bonus_val": 0.20,
	},
}

## Gear and deployable item definitions.
const GEAR_DEFS: Dictionary = {
	"stone_axe": {
		"id": "stone_axe",
		"name": "Stone Axe",
		"slot": "tool",
		"gather_mult": 1.25,
		"build_mult": 1.15,
		"dmg_bonus": 2.0,
		"ranged": false,
		"fire": false,
		"pierce": false,
		"armor": 0.0,
		"description": "Reliable starter felling and clearing axe.",
	},
	"ironwood_machete": {
		"id": "ironwood_machete",
		"name": "Ironwood Machete",
		"slot": "tool",
		"gather_mult": 1.55,
		"build_mult": 1.25,
		"dmg_bonus": 6.0,
		"ranged": false,
		"fire": false,
		"pierce": false,
		"armor": 0.0,
		"description": "Cuts overgrowth fast and doubles as a blade.",
	},
	"harvester_hook": {
		"id": "harvester_hook",
		"name": "Harvester Hook",
		"slot": "tool",
		"gather_mult": 1.35,
		"harvest_bonus": 1,
		"infection_resist": 0.25,
		"dmg_bonus": 3.0,
		"ranged": false,
		"fire": false,
		"pierce": false,
		"armor": 0.0,
		"description": "Extracts bio-materials cleanly from mutated corpses.",
	},
	"wood_spear": {
		"id": "wood_spear",
		"name": "Wood Spear",
		"slot": "weapon",
		"dmg_bonus": 8.0,
		"range_tiles": 1.3,
		"ranged": false,
		"fire": false,
		"pierce": false,
		"armor": 0.0,
		"description": "Balanced melee spear for perimeter guards.",
	},
	"fire_torch": {
		"id": "fire_torch",
		"name": "Fire Torch",
		"slot": "weapon",
		"dmg_bonus": 7.0,
		"range_tiles": 1.2,
		"ranged": false,
		"fire": true,
		"pierce": false,
		"light_bonus": 2,
		"armor": 0.0,
		"description": "Deals fire damage (+50% vs Armored Ape) and sheds light.",
	},
	"blowdart": {
		"id": "blowdart",
		"name": "Venom Blowdart",
		"slot": "weapon",
		"dmg_bonus": 11.0,
		"range_tiles": 5.0,
		"ranged": true,
		"fire": false,
		"pierce": false,
		"poison_dps": 2.0,
		"poison_duration": 6.0,
		"armor": 0.0,
		"description": "Silent ranged dart coated with jungle venom.",
	},
	"chitin_pike": {
		"id": "chitin_pike",
		"name": "Chitin Pike",
		"slot": "weapon",
		"dmg_bonus": 15.0,
		"range_tiles": 1.6,
		"ranged": false,
		"fire": false,
		"pierce": true,
		"armor": 0.0,
		"description": "Pierces heavy armor plating (bypasses Armored Ape DR).",
	},
	"woven_shield": {
		"id": "woven_shield",
		"name": "Woven Shield",
		"slot": "defense",
		"armor": 0.18,
		"dmg_bonus": 0.0,
		"ranged": false,
		"fire": false,
		"pierce": false,
		"description": "Light vine-and-wood buckler reducing physical hits.",
	},
	"chitin_vest": {
		"id": "chitin_vest",
		"name": "Chitin Vest",
		"slot": "defense",
		"armor": 0.35,
		"infection_resist": 0.20,
		"dmg_bonus": 0.0,
		"ranged": false,
		"fire": false,
		"pierce": false,
		"description": "Bio-material armor offering strong protection and spore resistance.",
	},
	"brazier": {
		"id": "brazier",
		"name": "Portable Brazier",
		"slot": "deployable",
		"building_type": BuildingType.BRAZIER,
		"description": "Deployable light source for expanding patrol corridors.",
	},
	"spike_trap": {
		"id": "spike_trap",
		"name": "Spike Trap Kit",
		"slot": "deployable",
		"building_type": BuildingType.SPIKE_TRAP,
		"description": "Deployable perimeter trap that impales charging fauna.",
	},
	"quarantine_bed": {
		"id": "quarantine_bed",
		"name": "Quarantine Bed Kit",
		"slot": "deployable",
		"building_type": BuildingType.QUARANTINE_BED,
		"description": "Deployable isolation cot to treat infected villagers safely.",
	},
	"raft": {
		"id": "raft",
		"name": "River Raft",
		"slot": "expedition",
		"description": "Unlocks riverboat expeditions from any built Dock.",
	},
}

## Crafting and refining recipes (output_id -> cost, output_amount, work_seconds, category).
const RECIPES: Dictionary = {
	"treated_wood": {
		"name": "Treated Wood",
		"category": "refine",
		"cost": {"wood": 2, "vines": 1},
		"output_amount": 2,
		"work_seconds": 6.0,
	},
	"charcoal": {
		"name": "Charcoal",
		"category": "refine",
		"cost": {"wood": 3},
		"output_amount": 2,
		"work_seconds": 7.0,
	},
	"salve": {
		"name": "Herbal Salve",
		"category": "refine",
		"cost": {"herbs": 2, "water": 1},
		"output_amount": 1,
		"work_seconds": 6.0,
	},
	"ration": {
		"name": "Field Ration",
		"category": "refine",
		"cost": {"fish": 1, "herbs": 1},
		"output_amount": 2,
		"work_seconds": 5.0,
	},
	"stone_axe": {
		"name": "Stone Axe",
		"category": "gear",
		"cost": {"wood": 3, "clay": 2, "vines": 1},
		"output_amount": 1,
		"work_seconds": 8.0,
	},
	"ironwood_machete": {
		"name": "Ironwood Machete",
		"category": "gear",
		"cost": {"treated_wood": 3, "clay": 2, "vines": 2},
		"output_amount": 1,
		"work_seconds": 12.0,
	},
	"harvester_hook": {
		"name": "Harvester Hook",
		"category": "gear",
		"cost": {"treated_wood": 2, "chitin_plate": 1, "vines": 2},
		"output_amount": 1,
		"work_seconds": 10.0,
	},
	"wood_spear": {
		"name": "Wood Spear",
		"category": "gear",
		"cost": {"wood": 3, "vines": 1},
		"output_amount": 1,
		"work_seconds": 7.0,
	},
	"fire_torch": {
		"name": "Fire Torch",
		"category": "gear",
		"cost": {"wood": 2, "charcoal": 1, "vines": 1},
		"output_amount": 1,
		"work_seconds": 6.0,
	},
	"blowdart": {
		"name": "Venom Blowdart",
		"category": "gear",
		"cost": {"treated_wood": 2, "venom_sac": 1, "vines": 2},
		"output_amount": 1,
		"work_seconds": 11.0,
	},
	"chitin_pike": {
		"name": "Chitin Pike",
		"category": "gear",
		"cost": {"treated_wood": 3, "chitin_plate": 2, "vines": 2},
		"output_amount": 1,
		"work_seconds": 14.0,
	},
	"woven_shield": {
		"name": "Woven Shield",
		"category": "gear",
		"cost": {"wood": 3, "vines": 3},
		"output_amount": 1,
		"work_seconds": 9.0,
	},
	"chitin_vest": {
		"name": "Chitin Vest",
		"category": "gear",
		"cost": {"chitin_plate": 3, "vines": 3, "clay": 1},
		"output_amount": 1,
		"work_seconds": 15.0,
	},
	"brazier": {
		"name": "Portable Brazier",
		"category": "deployable",
		"cost": {"clay": 4, "charcoal": 2, "wood": 2},
		"output_amount": 1,
		"work_seconds": 10.0,
	},
	"spike_trap": {
		"name": "Spike Trap Kit",
		"category": "deployable",
		"cost": {"wood": 4, "vines": 2},
		"output_amount": 1,
		"work_seconds": 8.0,
	},
	"quarantine_bed": {
		"name": "Quarantine Bed Kit",
		"category": "deployable",
		"cost": {"treated_wood": 3, "vines": 3, "herbs": 2},
		"output_amount": 1,
		"work_seconds": 12.0,
	},
	"raft": {
		"name": "River Raft",
		"category": "expedition",
		"cost": {"treated_wood": 6, "vines": 6, "wood": 6},
		"output_amount": 1,
		"work_seconds": 20.0,
	},
}

## Building definitions indexed by BuildingType enum.
const BUILDING_DEFS: Dictionary = {
	BuildingType.CAMPFIRE: {
		"id": "campfire",
		"name": "Campfire",
		"cost": {"wood": 6, "clay": 3},
		"max_workers": 0,
		"hp": 220.0,
		"light_radius": 5,
		"fuel_burn": 0.45,
		"max_fuel": 100.0,
		"walkable": false,
		"is_wood": false,
		"build_work": 10.0,
		"adjacency": "Core hearth. Keeps clearing lit and safe from encroachment.",
	},
	BuildingType.BRAZIER: {
		"id": "brazier",
		"name": "Brazier",
		"cost": {"clay": 4, "wood": 3, "charcoal": 1},
		"max_workers": 0,
		"hp": 110.0,
		"light_radius": 4,
		"fuel_burn": 0.30,
		"max_fuel": 100.0,
		"walkable": false,
		"is_wood": false,
		"build_work": 8.0,
		"adjacency": "Link two braziers for patrol corridors.",
	},
	BuildingType.WATCHTOWER: {
		"id": "watchtower",
		"name": "Watchtower",
		"cost": {"wood": 10, "vines": 4, "clay": 2},
		"max_workers": 1,
		"hp": 180.0,
		"light_radius": 4,
		"fuel_burn": 0.22,
		"max_fuel": 100.0,
		"walkable": false,
		"is_wood": true,
		"build_work": 16.0,
		"adjacency": "Chokepoint: +25% range, +15% crit.",
		"base_range_tiles": 6.0,
		"base_dmg": 14.0,
		"fire_interval": 1.6,
	},
	BuildingType.TIMBER_CAMP: {
		"id": "timber_camp",
		"name": "Timber Camp",
		"cost": {"wood": 8, "vines": 3},
		"max_workers": 2,
		"hp": 130.0,
		"light_radius": 1,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": false,
		"is_wood": true,
		"build_work": 12.0,
		"adjacency": "Adjacent to Ironwood: +35% wood yield.",
	},
	BuildingType.STILL: {
		"id": "still",
		"name": "Water Still",
		"cost": {"clay": 6, "wood": 4, "vines": 2},
		"max_workers": 1,
		"hp": 110.0,
		"light_radius": 0,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": false,
		"is_wood": false,
		"build_work": 11.0,
		"adjacency": "Adjacent to River: +40% clean water speed.",
	},
	BuildingType.WALL: {
		"id": "wall",
		"name": "Palisade Wall",
		"cost": {"wood": 4, "vines": 1},
		"max_workers": 0,
		"hp": 160.0,
		"light_radius": 0,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": false,
		"is_wood": true,
		"build_work": 6.0,
		"adjacency": "Blocks fauna; vulnerable (2x) to Acid Spitter.",
	},
	BuildingType.HUT: {
		"id": "hut",
		"name": "Villager Hut",
		"cost": {"wood": 8, "vines": 4, "clay": 2},
		"max_workers": 2,
		"hp": 140.0,
		"light_radius": 1,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": false,
		"is_wood": true,
		"build_work": 12.0,
		"adjacency": "Shelter for faster energy recovery.",
	},
	BuildingType.QUARANTINE_BED: {
		"id": "quarantine_bed",
		"name": "Quarantine Bed",
		"cost": {"wood": 6, "vines": 3, "herbs": 2},
		"max_workers": 1,
		"hp": 95.0,
		"light_radius": 1,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": false,
		"is_wood": true,
		"build_work": 9.0,
		"adjacency": "Isolates and cures infected villagers safely.",
	},
	BuildingType.WORKSHOP: {
		"name": "Workshop",
		"id": "workshop",
		"cost": {"wood": 10, "clay": 5, "vines": 3},
		"max_workers": 2,
		"hp": 150.0,
		"light_radius": 2,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": false,
		"is_wood": true,
		"build_work": 15.0,
		"adjacency": "Crafts gear, tools, and bio-material equipment.",
	},
	BuildingType.KITCHEN: {
		"id": "kitchen",
		"name": "Camp Kitchen",
		"cost": {"wood": 7, "clay": 5, "vines": 2},
		"max_workers": 1,
		"hp": 125.0,
		"light_radius": 2,
		"fuel_burn": 0.12,
		"max_fuel": 100.0,
		"walkable": false,
		"is_wood": true,
		"build_work": 12.0,
		"adjacency": "Refines fish and herbs into rations and salves.",
	},
	BuildingType.DOCK: {
		"id": "dock",
		"name": "River Dock",
		"cost": {"wood": 12, "vines": 6, "clay": 2},
		"max_workers": 1,
		"hp": 150.0,
		"light_radius": 2,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": true,
		"is_wood": true,
		"build_work": 16.0,
		"adjacency": "Must be built adjacent to River. Launches Raft expeditions.",
	},
	BuildingType.SPIKE_TRAP: {
		"id": "spike_trap",
		"name": "Spike Trap",
		"cost": {"wood": 4, "vines": 2},
		"max_workers": 0,
		"hp": 80.0,
		"light_radius": 0,
		"fuel_burn": 0.0,
		"max_fuel": 0.0,
		"walkable": true,
		"is_wood": true,
		"build_work": 5.0,
		"adjacency": "Damages enemies walking over tile.",
		"trap_dmg": 18.0,
		"trap_cooldown": 2.0,
	},
}

## Exact enemy roster stats (Normal, Mutated, Boss).
const ENEMY_DEFS: Dictionary = {
	"boar": {
		"id": "boar",
		"name": "Wild Boar",
		"category": "normal",
		"is_mutated": false,
		"is_boss": false,
		"hp": 45.0,
		"speed": 1.1,
		"dmg": 8.0,
		"attack_range_tiles": 1.1,
		"attack_cooldown": 1.3,
		"wall_damage_mult": 1.4,
		"physical_dr": 0.0,
		"fire_vuln_mult": 1.0,
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 0.0,
		"pack_min": 1,
		"pack_max": 2,
		"drops": {"ration": 1},
		"color": Color("#7d563c"),
	},
	"jaguar": {
		"id": "jaguar",
		"name": "Jaguar",
		"category": "normal",
		"is_mutated": false,
		"is_boss": false,
		"hp": 35.0,
		"speed": 1.9,
		"dmg": 12.0,
		"attack_range_tiles": 1.1,
		"attack_cooldown": 1.0,
		"wall_damage_mult": 1.0,
		"physical_dr": 0.0,
		"fire_vuln_mult": 1.1,
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 0.0,
		"pack_min": 1,
		"pack_max": 2,
		"drops": {},
		"color": Color("#c89b3c"),
	},
	"viper": {
		"id": "viper",
		"name": "Jungle Viper",
		"category": "normal",
		"is_mutated": false,
		"is_boss": false,
		"hp": 20.0,
		"speed": 1.4,
		"dmg": 5.0,
		"attack_range_tiles": 1.0,
		"attack_cooldown": 1.2,
		"wall_damage_mult": 0.5,
		"physical_dr": 0.0,
		"fire_vuln_mult": 1.1,
		"poison_dps": 2.0,
		"poison_duration": 8.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 0.0,
		"pack_min": 1,
		"pack_max": 2,
		"drops": {"venom_sac": 1},
		"color": Color("#76a33e"),
	},
	"swarm": {
		"id": "swarm",
		"name": "Bite Swarm",
		"category": "normal",
		"is_mutated": false,
		"is_boss": false,
		"hp": 15.0,
		"speed": 2.1,
		"dmg": 3.0,
		"attack_range_tiles": 0.9,
		"attack_cooldown": 0.75,
		"wall_damage_mult": 0.6,
		"physical_dr": 0.0,
		"fire_vuln_mult": 1.25,
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 0.0,
		"pack_min": 4,
		"pack_max": 6,
		"drops": {},
		"color": Color("#5c4d42"),
	},
	"spore_boar": {
		"id": "spore_boar",
		"name": "Spore Boar",
		"category": "mutated",
		"is_mutated": true,
		"is_boss": false,
		"hp": 95.0,
		"speed": 0.9,
		"dmg": 14.0,
		"attack_range_tiles": 1.15,
		"attack_cooldown": 1.4,
		"wall_damage_mult": 1.3,
		"physical_dr": 0.0,
		"fire_vuln_mult": 1.2,
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": true,
		"spore_radius": 1,
		"spore_duration": 6.0,
		"spore_infection": 15.0,
		"roar_cooldown": 0.0,
		"pack_min": 1,
		"pack_max": 1,
		"drops": {"chitin_plate": 1, "glow_gland": 1},
		"color": Color("#79d76b"),
	},
	"stalker_jaguar": {
		"id": "stalker_jaguar",
		"name": "Stalker Jaguar",
		"category": "mutated",
		"is_mutated": true,
		"is_boss": false,
		"hp": 70.0,
		"speed": 2.2,
		"dmg": 18.0,
		"attack_range_tiles": 1.15,
		"attack_cooldown": 0.95,
		"wall_damage_mult": 1.0,
		"physical_dr": 0.0,
		"fire_vuln_mult": 1.2,
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": true,
		"reveal_dist_tiles": 1.5,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 0.0,
		"pack_min": 1,
		"pack_max": 1,
		"drops": {"chitin_plate": 1, "glow_gland": 1},
		"color": Color("#3df2b4"),
	},
	"acid_spitter": {
		"id": "acid_spitter",
		"name": "Acid Spitter",
		"category": "mutated",
		"is_mutated": true,
		"is_boss": false,
		"hp": 55.0,
		"speed": 1.0,
		"dmg": 16.0,
		"attack_range_tiles": 5.0,
		"attack_cooldown": 2.1,
		"wall_damage_mult": 2.0,
		"physical_dr": 0.0,
		"fire_vuln_mult": 1.1,
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 0.0,
		"pack_min": 1,
		"pack_max": 1,
		"drops": {"venom_sac": 1, "glow_gland": 1},
		"color": Color("#b4ff39"),
	},
	"armored_ape": {
		"id": "armored_ape",
		"name": "Armored Ape",
		"category": "mutated",
		"is_mutated": true,
		"is_boss": false,
		"hp": 160.0,
		"speed": 0.8,
		"dmg": 22.0,
		"attack_range_tiles": 1.25,
		"attack_cooldown": 1.65,
		"wall_damage_mult": 1.6,
		"physical_dr": 0.50,
		"fire_vuln_mult": 1.50,
		"pierced_by": "chitin_pike",
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 0.0,
		"pack_min": 1,
		"pack_max": 1,
		"drops": {"chitin_plate": 2},
		"color": Color("#9f78ff"),
	},
	"apex_alpha": {
		"id": "apex_alpha",
		"name": "Apex Alpha",
		"category": "boss",
		"is_mutated": true,
		"is_boss": true,
		"hp": 450.0,
		"speed": 1.2,
		"dmg": 35.0,
		"attack_range_tiles": 1.6,
		"attack_cooldown": 1.4,
		"wall_damage_mult": 2.0,
		"physical_dr": 0.25,
		"fire_vuln_mult": 1.25,
		"poison_dps": 0.0,
		"poison_duration": 0.0,
		"camouflage": false,
		"reveal_dist_tiles": 0.0,
		"death_burst_spore": false,
		"spore_radius": 0,
		"spore_duration": 0.0,
		"spore_infection": 0.0,
		"roar_cooldown": 12.0,
		"boss_interval": 7,
		"pack_min": 1,
		"pack_max": 1,
		"drops": {"spore_core": 1, "chitin_plate": 3, "glow_gland": 2, "venom_sac": 2},
		"color": Color("#ff3d7f"),
	},
}

const NORMAL_ENEMY_IDS: Array[String] = ["boar", "jaguar", "viper", "swarm"]
const MUTATED_ENEMY_IDS: Array[String] = ["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape"]


## Computes mutation spawn probability for a given day and weather enum.
static func mutation_chance(day: int, weather: int) -> float:
	var weather_bonus: float = float(WEATHER_MUTATION_BONUS.get(weather, 0.0))
	return clampf(0.18 + float(day) * 0.035 + weather_bonus, 0.18, 0.65)


## Parses a semver string (stripping optional leading "v"/"V" and build metadata "+...").
static func parse_semver(version: String) -> Dictionary:
	var cleaned: String = version.strip_edges()
	if cleaned.begins_with("v") or cleaned.begins_with("V"):
		cleaned = cleaned.substr(1)
	var plus_idx: int = cleaned.find("+")
	if plus_idx != -1:
		cleaned = cleaned.substr(0, plus_idx)

	var prerelease: String = ""
	var dash_idx: int = cleaned.find("-")
	if dash_idx != -1:
		prerelease = cleaned.substr(dash_idx + 1)
		cleaned = cleaned.substr(0, dash_idx)

	var raw_parts: PackedStringArray = cleaned.split(".")
	var nums: Array[int] = []
	for part in raw_parts:
		if part.is_valid_int():
			nums.append(int(part))
		else:
			nums.append(0)
	while nums.size() < 3:
		nums.append(0)

	return {
		"numbers": nums,
		"prerelease": prerelease,
	}


## Compares two semver strings. Returns -1 if a < b, 0 if a == b, 1 if a > b.
static func compare_semver(a: String, b: String) -> int:
	var pa: Dictionary = parse_semver(a)
	var pb: Dictionary = parse_semver(b)
	var na: Array = pa["numbers"]
	var nb: Array = pb["numbers"]
	var max_len: int = maxi(na.size(), nb.size())

	for i in range(max_len):
		var va: int = int(na[i]) if i < na.size() else 0
		var vb: int = int(nb[i]) if i < nb.size() else 0
		if va < vb:
			return -1
		if va > vb:
			return 1

	var pre_a: String = str(pa["prerelease"])
	var pre_b: String = str(pb["prerelease"])
	if pre_a == pre_b:
		return 0
	if pre_a.is_empty():
		return 1
	if pre_b.is_empty():
		return -1
	return -1 if pre_a < pre_b else 1


static func get_tile_name(tile_type: int) -> String:
	match tile_type:
		TileType.CLEARING:
			return "Clearing"
		TileType.OVERGROWTH:
			return "Overgrowth"
		TileType.IRONWOOD:
			return "Ironwood Grove"
		TileType.RIVER:
			return "River"
		TileType.MUD_PATH:
			return "Mud Path"
		TileType.BOARDWALK:
			return "Boardwalk"
		TileType.RUIN:
			return "Ancient Ruin"
		_:
			return "Unknown"


static func get_weather_name(weather: int) -> String:
	match weather:
		Weather.CLEAR:
			return "Clear"
		Weather.RAIN:
			return "Rain"
		Weather.MONSOON:
			return "Monsoon"
		_:
			return "Clear"


static func get_phase_name(phase: int) -> String:
	match phase:
		DayPhase.DAY:
			return "Day"
		DayPhase.DUSK:
			return "Dusk"
		DayPhase.NIGHT:
			return "Night"
		_:
			return "Day"


static func get_role_name(role: int) -> String:
	match role:
		Role.GATHER:
			return "Gather"
		Role.BUILD:
			return "Build"
		Role.CRAFT:
			return "Craft"
		Role.HEAL:
			return "Heal"
		Role.GUARD:
			return "Guard"
		Role.REST:
			return "Rest"
		_:
			return "Gather"


static func get_doctrine_name(doctrine: int) -> String:
	match doctrine:
		GuardDoctrine.HOLD_PERIMETER:
			return "Hold Perimeter"
		GuardDoctrine.PATROL_PATH:
			return "Patrol Path"
		GuardDoctrine.INTERCEPT:
			return "Intercept"
		GuardDoctrine.RETREAT_AT_HP:
			return "Retreat <30% HP"
		_:
			return "Hold Perimeter"


static func get_trait_name(trait_id: int) -> String:
	match trait_id:
		Trait.VENOM_RESISTANT:
			return "Venom Resistant"
		Trait.TRACKER:
			return "Tracker"
		Trait.HEAVY_SLEEPER:
			return "Heavy Sleeper"
		Trait.BOTANIST:
			return "Botanist"
		Trait.STALWART:
			return "Stalwart"
		Trait.SKITTISH:
			return "Skittish"
		_:
			return "Unknown"


static func get_building_name(b_type: int) -> String:
	var def: Dictionary = BUILDING_DEFS.get(b_type, {})
	return str(def.get("name", "Building"))


static func get_resource_name(res_id: String) -> String:
	var def: Dictionary = RESOURCE_DEFS.get(res_id, {})
	return str(def.get("name", res_id.capitalize()))
