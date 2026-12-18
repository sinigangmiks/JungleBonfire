class_name RealmWorldSim
extends RefCounted

## Living Realms v3.0.0 — Autonomous Multi-Race, Multi-Biome Living Civilization Simulator!
## Keeps v2.1.0 O(1) caches, O(A) spatial hash, and mutation-safe ticks while adding:
## - All 58 Pixel-Deck buildings organized by race & district + tilled farm plots
## - Domesticated farm herds (bull, calf, sheep, lamb, piglet, rooster, turkey, chick)
## - Trade wagons & coastal riverboats traveling between allied/trading capitals
## - Named wars with casualty counters, banner captains, rising ghosts, scorch craters
## - Soaring birds & cozy village cats, weather seasons, Wonder claiming & tech tiers
## - Location-tagged Chronicle entries (tap toast to swoop camera to event!)

signal chronicle_added(entry: Dictionary)
signal world_event_fx(kind: String, pos: Vector2, color: Color)
signal sound_cue(sfx_name: String)

enum Race { HUMANS, SYLVAN, ASHVEIL, IRONKIN, BLIGHT }
enum Relation { WAR, HOSTILE, NEUTRAL, TRUCE, TRADE, ALLIANCE }

const RACE_NAMES := {
	Race.HUMANS: "Humans",
	Race.SYLVAN: "Sylvan",
	Race.ASHVEIL: "Ashveil",
	Race.IRONKIN: "Ironkin",
	Race.BLIGHT: "Sporeborn",
}

const ARCHETYPES: Array[String] = ["Expansionist", "Mercantile", "Zealous", "Fortress", "Predator"]
const CITY_TIERS: Array[String] = ["Outpost", "Hamlet", "Village", "Town", "Citadel", "Metropolis"]
const TECH_ROMAN: Array[String] = ["I", "II", "III", "IV"]

const KINGDOM_PRESETS: Array[Dictionary] = [
	{"name": "Sunward Crown", "race": Race.HUMANS, "color": Color(0.96, 0.76, 0.22), "arch": "Mercantile"},
	{"name": "Crimson March", "race": Race.HUMANS, "color": Color(0.92, 0.28, 0.28), "arch": "Expansionist"},
	{"name": "Verdant Pact", "race": Race.SYLVAN, "color": Color(0.24, 0.86, 0.50), "arch": "Expansionist"},
	{"name": "Mossfang Circle", "race": Race.SYLVAN, "color": Color(0.18, 0.74, 0.72), "arch": "Fortress"},
	{"name": "Ashveil Coven", "race": Race.ASHVEIL, "color": Color(0.70, 0.36, 0.96), "arch": "Zealous"},
	{"name": "Obsidian Spire", "race": Race.ASHVEIL, "color": Color(0.92, 0.34, 0.78), "arch": "Zealous"},
	{"name": "Ironclad Guild", "race": Race.IRONKIN, "color": Color(0.36, 0.68, 0.98), "arch": "Fortress"},
	{"name": "Sporeborn Hive", "race": Race.BLIGHT, "color": Color(0.50, 0.98, 0.20), "arch": "Predator"},
]

const BUILDING_POOL_BY_RACE := {
	Race.HUMANS: [
		"small_wooden_cottage.png", "farmers_house.png", "bakery.png", "general_store.png",
		"mill_house.png", "stable.png", "church.png", "guard_house.png", "mansion.png",
		"merchant_house.png", "tavern.png", "butcher_shop.png", "cheese_makers_house.png",
		"tailors_house.png", "school_house.png", "post_house.png", "musicians_house.png",
		"toy_makers_house.png", "mayors_residence.png", "town_hall.png", "orphanage.png",
	],
	Race.SYLVAN: [
		"herbalist_house.png", "lumberjack_house.png", "hunters_cabin.png", "fishermans_hut.png",
		"beekeepers_hut.png", "florists_house.png", "brewers_house.png", "potters_house.png",
		"carpenters_house.png", "adventurers_guild.png", "abandoned_tower.png", "wizard_hut.png",
		"doctors_house.png", "painters_house.png", "perfumers_house.png",
	],
	Race.ASHVEIL: [
		"wizard_hut.png", "temple_building.png", "observatory.png", "library.png",
		"bookbinders_house.png", "scribes_house.png", "fortune_tellers_tent.png",
		"thieves_hideout.png", "abandoned_house.png", "abandoned_house_2.png", "abandoned_tower.png",
		"prison_jail_house.png", "doctors_house.png", "mapmakers_house.png",
	],
	Race.IRONKIN: [
		"stone_village_house.png", "blacksmith_house.png", "mine_entrance_building.png",
		"storage_house.png", "clock_tower_building.png", "guard_house.png", "noble_house.png",
		"jewelers_house.png", "glassmakers_house.png", "watchmakers_house.png", "workshop_house.png",
		"town_house.png", "prison_jail_house.png",
	],
	Race.BLIGHT: [
		"abandoned_house.png", "abandoned_house_2.png", "abandoned_tower.png",
		"temple_building.png", "thieves_hideout.png", "prison_jail_house.png",
	],
}

const CITY_SYLLABLES_A: Array[String] = ["Sol", "Val", "Kor", "Ash", "Syl", "Iron", "Moss", "Dawn", "Vex", "Red", "Briar", "Oakh", "Frost", "Dread", "Fern", "Gold", "Raven", "Star"]
const CITY_SYLLABLES_B: Array[String] = ["haven", "hold", "spire", "wood", "keep", "fall", "ford", "mere", "crest", "wick", "vale", "rot", "gate", "moor", "port", "reach", "watch", "holm"]
const LEADER_TITLES: Array[String] = ["Aldric", "Mireya", "Thorne", "Vael", "Orin", "Seris", "Krag", "Nyxa", "Bram", "Lyra", "Darius", "Zora", "Fen", "Morv"]
const WAR_NOUNS: Array[String] = ["Crown", "Ford", "Spore", "Iron", "Crimson", "Ashen", "Shattered Veil", "Thorn", "Obsidian", "Dawn"]
const FARM_SPECIES: Array[String] = ["farm_sheep", "farm_lamb", "farm_bull", "farm_calf", "farm_piglet", "farm_rooster", "farm_turkey", "farm_chick"]
const WILD_SPECIES: Array[String] = ["boar", "deer", "jaguar", "swarm"]

const MAX_AGENTS: int = 320
const MAX_CITIES: int = 38
const MAX_KINGDOMS: int = 14
const MAX_BUILDINGS: int = 280
const MAX_PROJECTILES: int = 90
const MAX_CHRONICLE: int = 50
const MAX_CARAVANS: int = 20
const MAX_GHOSTS: int = 16
const MAX_BIRDS: int = 14
const MAX_CATS: int = 14

const AGGRO_RANGE: float = 82.0
const AGGRO_RANGE_SQ: float = AGGRO_RANGE * AGGRO_RANGE
const HASH_CELL_PX: float = 40.0
const HASH_W: int = 32
const HASH_TOTAL: int = HASH_W * HASH_W

var atlas: AssetAtlas = AssetAtlas.new()
var world: RealmWorldGen = RealmWorldGen.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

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
var agents: Array[Dictionary] = []
var caravans: Array[Dictionary] = []
var ghosts: Array[Dictionary] = []
var birds: Array[Dictionary] = []
var cats: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var relations: Dictionary = {}
var active_wars: Dictionary = {} # "min_max" -> {name, start_year, casualties, a, b}
var chronicle: Array[Dictionary] = []

# O(1) caches shared with WorldObserverRenderer
var kingdom_map: Dictionary = {}
var kingdom_color_map: Dictionary = {}
var city_map: Dictionary = {}
var capital_pos_map: Dictionary = {}

var border_image: Image = null
var border_dirty: bool = true
var border_version: int = 0

var _next_kingdom_id: int = 0
var _next_city_id: int = 0
var _next_agent_id: int = 0
var _next_bld_id: int = 0
var _diplomacy_timer: float = 0.0
var _economy_timer: float = 0.0
var _caravan_timer: float = 0.0
var _event_timer: float = 0.0
var _wildlife_timer: float = 0.0
var _border_refresh_timer: float = 0.0
var _siege_fx_cooldown: float = 0.0
var _hash_buckets: Array = []
var _dirty_buckets: Array[int] = []


func _init() -> void:
	_hash_buckets.resize(HASH_TOTAL)
	for i in range(HASH_TOTAL):
		_hash_buckets[i] = []


func new_world(seed_val: int = -1) -> void:
	atlas.bake_all()
	world.set_atlas(atlas)
	world.generate(seed_val)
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
	_border_refresh_timer = 0.0
	_siege_fx_cooldown = 0.0

	kingdoms.clear()
	cities.clear()
	buildings.clear()
	agents.clear()
	caravans.clear()
	ghosts.clear()
	birds.clear()
	cats.clear()
	projectiles.clear()
	relations.clear()
	active_wars.clear()
	chronicle.clear()
	kingdom_map.clear()
	kingdom_color_map.clear()
	city_map.clear()
	capital_pos_map.clear()

	border_image = Image.create(RealmWorldGen.MAP_SIZE, RealmWorldGen.MAP_SIZE, false, Image.FORMAT_RGBA8)
	border_image.fill(Color(0, 0, 0, 0))
	border_dirty = true

	for preset: Dictionary in KINGDOM_PRESETS:
		var race: int = int(preset["race"])
		var spawn_tile: Vector2i = _find_kingdom_spawn(race)
		if spawn_tile.x < 0:
			continue
		var k: Dictionary = _create_kingdom(str(preset["name"]), race, preset["color"] as Color, str(preset["arch"]))
		var kid: int = int(k["id"])
		var c: Dictionary = _create_city(kid, spawn_tile, true)
		var cid: int = int(c["id"])
		k["capital_id"] = cid
		capital_pos_map[kid] = world.tile_to_world(spawn_tile.x, spawn_tile.y)
		# Initial citizens, guards, banner captain + starter farm herd
		for i in range(9):
			var role: String = "soldier" if i < 3 else ("builder" if i == 3 else "citizen")
			var off := Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0))
			_spawn_agent(kid, cid, race, role, world.tile_to_world(spawn_tile.x, spawn_tile.y) + off, false, i == 0)
		_spawn_agent(kid, cid, race, "hero", world.tile_to_world(spawn_tile.x, spawn_tile.y), true, false)
		if race != Race.BLIGHT:
			_spawn_farm_cluster(kid, cid, spawn_tile)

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

	for _w in range(24):
		_spawn_wildlife()
	_init_birds()

	_recount_wars()
	_rebuild_border_image()
	_log("Year 1: %d kingdoms awaken across a new realm." % kingdoms.size(), Color(0.98, 0.86, 0.42), Vector2(640.0, 640.0), "crown")


func _init_birds() -> void:
	for i in range(MAX_BIRDS):
		var p := Vector2(rng.randf_range(80.0, float(RealmWorldGen.WORLD_PX) - 80.0), rng.randf_range(80.0, float(RealmWorldGen.WORLD_PX) - 80.0))
		var ang: float = rng.randf() * TAU
		birds.append({
			"pos": p,
			"vel": Vector2(cos(ang), sin(ang)) * rng.randf_range(16.0, 28.0),
			"id": i,
			"alt": rng.randf_range(14.0, 24.0),
		})


func _spawn_farm_cluster(kid: int, cid: int, center: Vector2i) -> void:
	# Place a tilled farm patch + 2 cozy domesticated animals!
	var fx: int = center.x + (3 if rng.randf() < 0.5 else -3)
	var fy: int = center.y + 2
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if world.in_bounds(fx + dx, fy + dy) and world.is_land(fx + dx, fy + dy):
				world.set_tile_road(fx + dx, fy + dy, 5)
	for _a in range(2):
		if agents.size() >= MAX_AGENTS:
			break
		var sp: String = FARM_SPECIES[rng.randi() % FARM_SPECIES.size()]
		var fa: Dictionary = _spawn_agent(kid, cid, -1, "farm", world.tile_to_world(fx, fy) + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0)), false, false)
		if not fa.is_empty():
			fa["species"] = sp
			fa["speed"] = 10.0
			fa["hp"] = 16.0
			fa["max_hp"] = 16.0


func _find_kingdom_spawn(race: int) -> Vector2i:
	for attempt in range(500):
		var x: int = rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17)
		var y: int = rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17)
		if not world.is_land(x, y):
			continue
		var b: int = world.get_biome(x, y)
		if b == RealmWorldGen.Biome.MOUNTAIN or b == RealmWorldGen.Biome.SNOW_PEAK:
			continue
		if attempt < 250:
			if race == Race.BLIGHT and b != RealmWorldGen.Biome.BLIGHT and b != RealmWorldGen.Biome.ASH_SWAMP:
				continue
			if race == Race.SYLVAN and b != RealmWorldGen.Biome.RAINFOREST and b != RealmWorldGen.Biome.GRASSLAND:
				continue
			if race == Race.IRONKIN and b != RealmWorldGen.Biome.HIGHLAND and b != RealmWorldGen.Biome.GRASSLAND:
				continue
			if race == Race.ASHVEIL and b != RealmWorldGen.Biome.ASH_SWAMP and b != RealmWorldGen.Biome.DESERT and b != RealmWorldGen.Biome.GRASSLAND:
				continue
			if race == Race.HUMANS and b != RealmWorldGen.Biome.GRASSLAND and b != RealmWorldGen.Biome.SAND_BEACH:
				continue
		var too_close: bool = false
		for c: Dictionary in cities:
			var cp: Vector2i = c["tile"]
			if Vector2(cp).distance_to(Vector2(x, y)) < 26.0:
				too_close = true
				break
		if not too_close:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func _create_kingdom(kname: String, race: int, col: Color, arch: String = "") -> Dictionary:
	var kid: int = _next_kingdom_id
	_next_kingdom_id += 1
	if arch.is_empty():
		arch = ARCHETYPES[rng.randi() % ARCHETYPES.size()]
	var k: Dictionary = {
		"id": kid,
		"name": kname,
		"race": race,
		"color": col,
		"archetype": arch,
		"leader": LEADER_TITLES[rng.randi() % LEADER_TITLES.size()],
		"tech": 0, # 0..3 -> I..IV
		"alive": true,
		"capital_id": -1,
		"food": 65.0,
		"wood": 55.0,
		"stone": 30.0,
		"gold": 45.0,
		"kills": 0,
		"wars_won": 0,
		"founded_year": year,
	}
	kingdoms.append(k)
	kingdom_map[kid] = k
	kingdom_color_map[kid] = col
	return k


func _create_city(kingdom_id: int, tile: Vector2i, is_capital: bool) -> Dictionary:
	var cid: int = _next_city_id
	_next_city_id += 1
	var cname: String = CITY_SYLLABLES_A[rng.randi() % CITY_SYLLABLES_A.size()] + CITY_SYLLABLES_B[rng.randi() % CITY_SYLLABLES_B.size()]
	var c: Dictionary = {
		"id": cid,
		"kingdom_id": kingdom_id,
		"name": cname,
		"tile": tile,
		"is_capital": is_capital,
		"tier": 0,
		"pop": 6,
		"hp": 130.0,
		"max_hp": 130.0,
		"radius": 5,
		"grow_timer": 0.0,
		"expand_timer": 0.0,
		"under_siege": false,
		"siege_timer": 0.0,
		"siege_flash": 0.0,
	}
	cities.append(c)
	city_map[cid] = c
	_claim_disk(kingdom_id, tile.x, tile.y, 5)
	_place_city_building(c, tile, true)
	# Starter district pair beside capital so towns immediately look rich!
	for off: Vector2i in [Vector2i(-3, -1), Vector2i(3, -1)]:
		var bt: Vector2i = tile + off
		if world.in_bounds(bt.x, bt.y) and world.is_land(bt.x, bt.y):
			_place_city_building(c, bt, false)
	if is_capital:
		capital_pos_map[kingdom_id] = world.tile_to_world(tile.x, tile.y)
	return c


func _claim_disk(kingdom_id: int, cx: int, cy: int, rad: int) -> void:
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			if dx * dx + dy * dy > rad * rad + 2:
				continue
			var tx: int = cx + dx
			var ty: int = cy + dy
			if not world.in_bounds(tx, ty) or not world.is_land(tx, ty):
				continue
			var idx: int = ty * RealmWorldGen.MAP_SIZE + tx
			if world.owner_grid[idx] == -1:
				world.owner_grid[idx] = kingdom_id
				border_dirty = true


func _place_city_building(c: Dictionary, tile: Vector2i, is_center: bool) -> void:
	if buildings.size() >= MAX_BUILDINGS:
		return
	var k: Dictionary = get_kingdom(int(c["kingdom_id"]))
	if k.is_empty():
		return
	var race: int = int(k["race"])
	var pool: Array = BUILDING_POOL_BY_RACE.get(race, BUILDING_POOL_BY_RACE[Race.HUMANS])
	var sprite_name: String = str(pool[rng.randi() % pool.size()])
	if is_center:
		match race:
			Race.HUMANS:
				sprite_name = "mayors_residence.png"
			Race.BLIGHT:
				sprite_name = "temple_building.png"
			Race.ASHVEIL:
				sprite_name = "observatory.png"
			Race.IRONKIN:
				sprite_name = "clock_tower_building.png"
			Race.SYLVAN:
				sprite_name = "adventurers_guild.png"
	buildings.append({
		"id": _next_bld_id,
		"city_id": int(c["id"]),
		"kingdom_id": int(c["kingdom_id"]),
		"tile": tile,
		"pos": world.tile_to_world(tile.x, tile.y),
		"sprite": sprite_name,
		"is_center": is_center,
		"is_fire": is_center and rng.randf() < 0.85,
	})
	_next_bld_id += 1
	if world.in_bounds(tile.x, tile.y):
		world.prop_grid[tile.y * RealmWorldGen.MAP_SIZE + tile.x] = 0


func _spawn_agent(kingdom_id: int, city_id: int, race: int, role: String, wpos: Vector2, is_hero: bool, is_captain: bool = false) -> Dictionary:
	if agents.size() >= MAX_AGENTS:
		return {}
	var aid: int = _next_agent_id
	_next_agent_id += 1
	var max_hp: float = 105.0 if is_hero else (52.0 if role == "soldier" else 28.0)
	var dmg: float = 17.0 if is_hero else (8.5 if role == "soldier" else 3.0)
	var clamped_pos := Vector2(
		clampf(wpos.x, 4.0, float(RealmWorldGen.WORLD_PX) - 4.0),
		clampf(wpos.y, 4.0, float(RealmWorldGen.WORLD_PX) - 4.0)
	)
	var a: Dictionary = {
		"id": aid,
		"kingdom_id": kingdom_id,
		"city_id": city_id,
		"race": race,
		"role": role, # citizen, builder, soldier, hero, wildlife, farm
		"species": _pick_agent_species(race, role, is_hero),
		"is_hero": is_hero,
		"is_captain": is_captain,
		"anim_state": "idle", # idle | walk | attack | pray
		"atk_timer": 0.0,
		"pos": clamped_pos,
		"prev_pos": clamped_pos,
		"target": clamped_pos,
		"facing": Vector2.RIGHT,
		"hp": max_hp,
		"max_hp": max_hp,
		"dmg": dmg,
		"speed": 26.0 if is_hero else (22.0 if role == "soldier" else 16.0),
		"cooldown": 0.0,
		"think_timer": rng.randf() * 1.5,
		"level": 3 if is_hero else 1,
		"kills": 0,
		"flash": 0.0,
	}
	agents.append(a)
	return a


func _pick_agent_species(race: int, role: String, is_hero: bool) -> String:
	if race < 0:
		return "boar"
	if race == Race.BLIGHT:
		if is_hero:
			return "apex_alpha"
		var b_list: Array[String] = ["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape"]
		return b_list[rng.randi() % b_list.size()]
	if race == Race.ASHVEIL:
		if is_hero:
			return "cult4"
		var a_list: Array[String] = ["cult1", "cult2", "cult3", "cult4", "cult5", "cult6"]
		return a_list[rng.randi() % a_list.size()]
	if race == Race.SYLVAN:
		return "discoverer" if role == "citizen" else ("sw2" if is_hero else "sword")
	if race == Race.IRONKIN:
		return "sw3" if (is_hero or role == "soldier") else "unarmed"
	if is_hero:
		return "sw2"
	if role == "soldier":
		return "sw1"
	return "unarmed"


func _spawn_wildlife() -> void:
	if agents.size() >= MAX_AGENTS:
		return
	for _i in range(40):
		var tx: int = rng.randi_range(6, RealmWorldGen.MAP_SIZE - 7)
		var ty: int = rng.randi_range(6, RealmWorldGen.MAP_SIZE - 7)
		if world.is_land(tx, ty) and world.owner_grid[ty * RealmWorldGen.MAP_SIZE + tx] == -1:
			var sp: String = WILD_SPECIES[rng.randi() % WILD_SPECIES.size()]
			var a: Dictionary = _spawn_agent(-1, -1, -1, "wildlife", world.tile_to_world(tx, ty), false, false)
			if not a.is_empty():
				a["species"] = sp
				a["hp"] = 22.0
				a["max_hp"] = 22.0
				a["dmg"] = 4.0 if (sp == "boar" or sp == "jaguar") else 1.0
				a["speed"] = 24.0 if sp == "deer" else 16.0
			return


# --- Fixed 10 Hz Simulation Tick ---

func step(dt: float) -> void:
	total_sim_time += dt
	season_time += dt
	if season_time >= 2.8:
		season_time -= 2.8
		month += 1
		if month > 12:
			month = 1
			year += 1
			_on_new_year()
		# Seasonal weather shift
		var r_w: float = rng.randf()
		if month >= 10 or month <= 2:
			weather = 2 if r_w < 0.35 else 0
		elif month >= 7 and month <= 9:
			weather = 1 if r_w < 0.45 else 0
		else:
			weather = 1 if r_w < 0.14 else 0

	if _siege_fx_cooldown > 0.0:
		_siege_fx_cooldown = maxf(0.0, _siege_fx_cooldown - dt)

	for c: Dictionary in cities:
		var st: float = float(c["siege_timer"])
		if st > 0.0:
			st = maxf(0.0, st - dt)
			c["siege_timer"] = st
			c["under_siege"] = (st > 0.0)
		elif bool(c["under_siege"]):
			c["under_siege"] = false
		if float(c["siege_flash"]) > 0.0:
			c["siege_flash"] = maxf(0.0, float(c["siege_flash"]) - dt * 1.4)

	_economy_timer += dt
	if _economy_timer >= 1.25:
		_economy_timer = 0.0
		_tick_cities_and_expansion()
		_check_landmarks()

	_diplomacy_timer += dt
	if _diplomacy_timer >= 3.2:
		_diplomacy_timer = 0.0
		_tick_diplomacy()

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
		var wild_count: int = 0
		for a: Dictionary in agents:
			if str(a["role"]) == "wildlife":
				wild_count += 1
		if wild_count < 22:
			_spawn_wildlife()

	_tick_agents(dt)
	_tick_caravans(dt)
	_tick_ghosts(dt)
	_tick_birds(dt)
	_tick_cats(dt)
	_tick_projectiles(dt)

	_border_refresh_timer += dt
	if border_dirty and _border_refresh_timer >= 0.6:
		_border_refresh_timer = 0.0
		_rebuild_border_image()


func _on_new_year() -> void:
	if year >= 60:
		era_name = "Age of Legends"
	elif year >= 35:
		era_name = "Age of Blood & Iron"
	elif year >= 15:
		era_name = "Age of Empires"
	else:
		era_name = "Age of Dawn"
	_recount_wars()


func _check_landmarks() -> void:
	var sz: int = RealmWorldGen.MAP_SIZE
	for lm: Dictionary in world.landmarks:
		if not bool(lm.get("is_wonder", false)):
			continue
		var lt: Vector2i = lm["tile"]
		var owner_now: int = world.owner_grid[lt.y * sz + lt.x]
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

		k["food"] = float(k["food"]) + 3.4 + float(c["tier"]) * 1.5
		k["wood"] = float(k["wood"]) + 2.5 + float(c["tier"]) * 1.1
		k["stone"] = float(k["stone"]) + 1.2 + float(c["tier"]) * 0.7
		k["gold"] = float(k["gold"]) + 1.8 + float(c["tier"]) * 1.2

		if race == Race.BLIGHT and rng.randf() < 0.35:
			var bx: int = cp.x + rng.randi_range(-int(c["radius"]) - 1, int(c["radius"]) + 1)
			var by: int = cp.y + rng.randi_range(-int(c["radius"]) - 1, int(c["radius"]) + 1)
			world.set_tile_blight(bx, by)

		if float(k["food"]) >= 12.0:
			c["grow_timer"] = float(c["grow_timer"]) + 1.0
			if float(c["grow_timer"]) >= 3.2:
				c["grow_timer"] = 0.0
				c["pop"] = int(c["pop"]) + rng.randi_range(1, 3)
				var new_tier: int = clampi(int(c["pop"]) / 16, 0, CITY_TIERS.size() - 1)
				if new_tier > int(c["tier"]):
					c["tier"] = new_tier
					c["max_hp"] = 130.0 + float(new_tier) * 80.0
					c["hp"] = c["max_hp"]
					c["radius"] = mini(14, 5 + new_tier * 2)
					_claim_disk(kid, cp.x, cp.y, int(c["radius"]))
					if new_tier >= 2 and cats.size() < MAX_CATS and race != Race.BLIGHT:
						cats.append({"pos": world.tile_to_world(cp.x, cp.y) + Vector2(8, 8), "city_id": int(c["id"]), "target": world.tile_to_world(cp.x, cp.y), "id": cats.size()})
					if new_tier >= 2:
						if new_tier >= 3 and int(k["tech"]) < 3:
							k["tech"] = mini(3, int(k["tech"]) + 1)
						_log("Y%d: %s grew into a %s (%s)!" % [year, str(c["name"]), CITY_TIERS[new_tier], str(k["name"])], k["color"] as Color, world.tile_to_world(cp.x, cp.y), "crown")
						sound_cue.emit("upgrade")
				var role: String = "soldier" if rng.randf() < 0.45 else "citizen"
				var off := Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0))
				_spawn_agent(kid, int(c["id"]), race, role, world.tile_to_world(cp.x, cp.y) + off, false, role == "soldier" and rng.randf() < 0.14)

		c["expand_timer"] = float(c["expand_timer"]) + 1.0
		if float(c["expand_timer"]) >= 2.2:
			c["expand_timer"] = 0.0
			var rad: int = int(c["radius"])
			var tx: int = cp.x + rng.randi_range(-rad, rad)
			var ty: int = cp.y + rng.randi_range(-rad, rad)
			if world.in_bounds(tx, ty):
				if world.is_land(tx, ty):
					var idx: int = ty * RealmWorldGen.MAP_SIZE + tx
					if world.owner_grid[idx] == -1:
						world.owner_grid[idx] = kid
						border_dirty = true
					if float(k["wood"]) >= 16.0 and rng.randf() < 0.44:
						var too_packed: bool = false
						for b: Dictionary in buildings:
							if Vector2(b["tile"]).distance_to(Vector2(tx, ty)) < 3.4:
								too_packed = true
								break
						if not too_packed:
							k["wood"] = float(k["wood"]) - 14.0
							_place_city_building(c, Vector2i(tx, ty), false)
							_pave_road_line(cp, Vector2i(tx, ty), 4 if race == Race.IRONKIN or race == Race.ASHVEIL else 1)
				elif world.get_biome(tx, ty) == RealmWorldGen.Biome.RIVER and rng.randf() < 0.40:
					world.set_tile_road(tx, ty, 2)

		if (cities.size() + pending_new_cities.size()) < MAX_CITIES and int(c["pop"]) >= 26 and float(k["wood"]) >= 45.0 and rng.randf() < 0.14:
			var sc: Vector2i = _find_new_city_site(cp, pending_new_cities)
			if sc.x >= 0:
				k["wood"] = float(k["wood"]) - 40.0
				pending_new_cities.append({"kid": kid, "origin": cp, "tile": sc})

	for req: Dictionary in pending_new_cities:
		if cities.size() >= MAX_CITIES:
			break
		var rkid: int = int(req["kid"])
		var rk: Dictionary = get_kingdom(rkid)
		if rk.is_empty() or not bool(rk["alive"]):
			continue
		var st_tile: Vector2i = req["tile"] as Vector2i
		var nc: Dictionary = _create_city(rkid, st_tile, false)
		_pave_road_line(req["origin"] as Vector2i, st_tile, 4 if int(rk["race"]) == Race.IRONKIN else 1)
		if int(rk["race"]) != Race.BLIGHT:
			_spawn_farm_cluster(rkid, int(nc["id"]), st_tile)
		_log("Y%d: %s founded %s!" % [year, str(rk["name"]), str(nc["name"])], rk["color"] as Color, world.tile_to_world(st_tile.x, st_tile.y), "gold")
		sound_cue.emit("build")


func _find_new_city_site(origin: Vector2i, pending: Array[Dictionary]) -> Vector2i:
	for _i in range(40):
		var ang: float = rng.randf() * TAU
		var d: float = rng.randf_range(13.0, 26.0)
		var x: int = clampi(int(round(float(origin.x) + cos(ang) * d)), 8, RealmWorldGen.MAP_SIZE - 9)
		var y: int = clampi(int(round(float(origin.y) + sin(ang) * d)), 8, RealmWorldGen.MAP_SIZE - 9)
		if not world.is_land(x, y):
			continue
		var bm: int = world.get_biome(x, y)
		if bm == RealmWorldGen.Biome.MOUNTAIN or bm == RealmWorldGen.Biome.SNOW_PEAK:
			continue
		var clear: bool = true
		for ec: Dictionary in cities:
			if Vector2(ec["tile"]).distance_to(Vector2(x, y)) < 12.0:
				clear = false
				break
		if clear:
			for pc: Dictionary in pending:
				if Vector2(pc["tile"] as Vector2i).distance_to(Vector2(x, y)) < 12.0:
					clear = false
					break
		if clear:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func _pave_road_line(a: Vector2i, b: Vector2i, road_kind: int = 1) -> void:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 0 or steps > 40:
		return
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var x: int = int(round(lerpf(float(a.x), float(b.x), t)))
		var y: int = int(round(lerpf(float(a.y), float(b.y), t)))
		if not world.in_bounds(x, y):
			continue
		if world.is_water(x, y):
			world.set_tile_road(x, y, 2)
		elif world.road_grid[y * RealmWorldGen.MAP_SIZE + x] == 0:
			world.set_tile_road(x, y, road_kind)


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
	if dist < 40.0 or dist > 520.0:
		return
	# Detect whether midpoint is water -> launch a wooden riverboat/skiff!
	var mid_t: Vector2i = world.world_to_tile((pa + pb) * 0.5)
	var is_boat: bool = world.is_water(mid_t.x, mid_t.y)
	var k: Dictionary = get_kingdom(ka)
	caravans.append({
		"pos": pa,
		"prev_pos": pa,
		"dest": pb,
		"dest_kid": kb,
		"kid": ka,
		"kind": "boat" if is_boat else "cart",
		"color": k["color"] as Color if not k.is_empty() else Color.GOLD,
		"speed": 26.0 if is_boat else 18.0,
		"facing": (pb - pa).normalized(),
	})


func _tick_caravans(dt: float) -> void:
	for i in range(caravans.size() - 1, -1, -1):
		var cv: Dictionary = caravans[i]
		var pos: Vector2 = cv["pos"]
		var dest: Vector2 = cv["dest"]
		cv["prev_pos"] = pos
		var diff: Vector2 = dest - pos
		if diff.length() <= 14.0:
			var k1: Dictionary = get_kingdom(int(cv["kid"]))
			var k2: Dictionary = get_kingdom(int(cv["dest_kid"]))
			if not k1.is_empty():
				k1["gold"] = float(k1["gold"]) + 18.0
			if not k2.is_empty():
				k2["gold"] = float(k2["gold"]) + 14.0
				k2["food"] = float(k2["food"]) + 10.0
			caravans.remove_at(i)
		else:
			var dir: Vector2 = diff.normalized()
			cv["pos"] = pos + dir * float(cv["speed"]) * dt
			cv["facing"] = dir


func _tick_ghosts(dt: float) -> void:
	for i in range(ghosts.size() - 1, -1, -1):
		var g: Dictionary = ghosts[i]
		g["age"] = float(g["age"]) + dt
		g["pos"] = (g["pos"] as Vector2) + Vector2(0.0, -9.0 * dt)
		if float(g["age"]) >= float(g["ttl"]):
			ghosts.remove_at(i)


func _tick_birds(dt: float) -> void:
	var max_w: float = float(RealmWorldGen.WORLD_PX)
	for b: Dictionary in birds:
		var vel: Vector2 = b["vel"]
		var p: Vector2 = (b["pos"] as Vector2) + vel * dt
		if p.x < 10.0 or p.x > max_w - 10.0:
			vel.x = -vel.x
			p.x = clampf(p.x, 12.0, max_w - 12.0)
		if p.y < 10.0 or p.y > max_w - 10.0:
			vel.y = -vel.y
			p.y = clampf(p.y, 12.0, max_w - 12.0)
		b["pos"] = p
		b["vel"] = vel


func _tick_cats(dt: float) -> void:
	for ct: Dictionary in cats:
		var p: Vector2 = ct["pos"]
		var tgt: Vector2 = ct["target"]
		var diff: Vector2 = tgt - p
		if diff.length() < 3.0:
			var hc: Dictionary = get_city(int(ct["city_id"]))
			if not hc.is_empty():
				var t: Vector2i = hc["tile"]
				ct["target"] = world.tile_to_world(t.x, t.y) + Vector2(rng.randf_range(-20.0, 20.0), rng.randf_range(-20.0, 20.0))
		else:
			ct["pos"] = p + diff.normalized() * 8.0 * dt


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
	var pos_a: Vector2 = capital_pos_map.get(ida, Vector2(640.0, 640.0)) as Vector2
	var r: float = rng.randf()

	if is_blight:
		if rel != Relation.WAR and r < 0.65:
			set_relation(ida, idb, Relation.WAR)
			_log("Y%d: %s marched against %s!" % [year, str(a["name"]), str(b["name"])], Color(0.96, 0.34, 0.30), pos_a, "flame")
			sound_cue.emit("dusk")
		return

	match rel:
		Relation.NEUTRAL:
			if r < 0.25:
				set_relation(ida, idb, Relation.TRADE)
				_log("Y%d: %s & %s opened Trade." % [year, str(a["name"]), str(b["name"])], Color(0.55, 0.88, 0.96), pos_a, "gold")
			elif r < 0.44:
				set_relation(ida, idb, Relation.WAR)
				var wn: String = _get_war_name(ida, idb)
				_log("Y%d: %s erupted (%s vs %s)!" % [year, wn, str(a["name"]), str(b["name"])], Color(0.98, 0.34, 0.28), pos_a, "flame")
				sound_cue.emit("dusk")
		Relation.TRADE:
			if r < 0.24:
				set_relation(ida, idb, Relation.ALLIANCE)
				_log("Y%d: Alliance: %s + %s!" % [year, str(a["name"]), str(b["name"])], Color(0.45, 0.98, 0.62), pos_a, "shield")
				sound_cue.emit("dawn")
			elif r < 0.31:
				set_relation(ida, idb, Relation.WAR)
				_log("Y%d: Betrayal! %s attacked %s!" % [year, str(a["name"]), str(b["name"])], Color(1.0, 0.42, 0.24), pos_a, "flame")
				sound_cue.emit("alert")
		Relation.WAR:
			if r < 0.16:
				set_relation(ida, idb, Relation.TRUCE)
				_log("Y%d: Peace truce: %s & %s." % [year, str(a["name"]), str(b["name"])], Color(0.92, 0.88, 0.65), pos_a, "scroll")
		Relation.TRUCE:
			if r < 0.35:
				set_relation(ida, idb, Relation.NEUTRAL)
		Relation.ALLIANCE:
			if r < 0.04:
				set_relation(ida, idb, Relation.HOSTILE)
				_log("Y%d: Pact broken: %s & %s." % [year, str(a["name"]), str(b["name"])], Color(0.98, 0.72, 0.28), pos_a, "scroll")


func _get_war_name(a: int, b: int) -> String:
	var key: String = "%d_%d" % [mini(a, b), maxi(a, b)]
	if active_wars.has(key):
		return str((active_wars[key] as Dictionary)["name"])
	return "War"


func trigger_world_event(kind: String, world_pos: Vector2 = Vector2(-1, -1)) -> void:
	var alive_k: Array[Dictionary] = []
	for k: Dictionary in kingdoms:
		if bool(k["alive"]):
			alive_k.append(k)
	if alive_k.is_empty():
		return
	var target_tile: Vector2i = world.world_to_tile(world_pos) if world_pos.x >= 0.0 else Vector2i(rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17), rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17))
	match kind:
		"golden_age":
			var gk: Dictionary = alive_k[rng.randi() % alive_k.size()]
			gk["food"] = float(gk["food"]) + 100.0
			gk["gold"] = float(gk["gold"]) + 100.0
			_log("Y%d: Golden Age over %s!" % [year, str(gk["name"])], Color(1.0, 0.88, 0.36), capital_pos_map.get(int(gk["id"]), Vector2(640, 640)) as Vector2, "crown")
			sound_cue.emit("dawn")
		"apex":
			if world.is_land(target_tile.x, target_tile.y):
				var wp: Vector2 = world.tile_to_world(target_tile.x, target_tile.y)
				var boss: Dictionary = _spawn_agent(_find_blight_kingdom_id(), -1, Race.BLIGHT, "hero", wp, true, false)
				if not boss.is_empty():
					boss["species"] = "apex_alpha"
					boss["hp"] = 250.0
					boss["max_hp"] = 250.0
					boss["dmg"] = 24.0
					_log("Y%d: APEX ALPHA emerged!" % year, Color(0.55, 1.0, 0.22), wp, "skull")
					world_event_fx.emit("meteor", wp, Color(0.55, 1.0, 0.22))
					sound_cue.emit("boss_roar")
		"meteor":
			if world.is_land(target_tile.x, target_tile.y):
				world.stamp_scorch(target_tile.x, target_tile.y)
				world.set_tile_road(target_tile.x, target_tile.y, 3)
				var mp: Vector2 = world.tile_to_world(target_tile.x, target_tile.y)
				world_event_fx.emit("meteor", mp, Color(1.0, 0.56, 0.18))
				_log("Y%d: Meteor struck ancient stone!" % year, Color(1.0, 0.62, 0.22), mp, "ember")
				sound_cue.emit("spore_burst")
		"champion":
			var hk: Dictionary = alive_k[rng.randi() % alive_k.size()]
			var hc: Dictionary = _find_kingdom_capital(int(hk["id"]))
			if not hc.is_empty():
				var cp: Vector2i = hc["tile"]
				var hwp: Vector2 = world.tile_to_world(cp.x, cp.y)
				_spawn_agent(int(hk["id"]), int(hc["id"]), int(hk["race"]), "hero", hwp, true, false)
				_log("Y%d: Champion rose in %s!" % [year, str(hk["name"])], Color(1.0, 0.92, 0.50), hwp, "crown")
				sound_cue.emit("upgrade")
		"rain":
			weather = 1 if weather != 1 else 2
			_log("Y%d: Storms sweep across the realm." % year, Color(0.52, 0.78, 1.0), Vector2(640, 640), "storm")


func _trigger_random_world_event() -> void:
	var roll: int = rng.randi() % 5
	match roll:
		0:
			trigger_world_event("golden_age")
		1:
			if kingdoms.size() < MAX_KINGDOMS and cities.size() >= 6:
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
	var rad: int = int(c["radius"]) + 2
	for dy in range(-rad, rad + 1):
		for dx in range(-rad, rad + 1):
			var tx: int = cp.x + dx
			var ty: int = cp.y + dy
			if world.in_bounds(tx, ty):
				var idx: int = ty * RealmWorldGen.MAP_SIZE + tx
				if dx * dx + dy * dy <= rad * rad and (world.owner_grid[idx] == old_kid or (dx == 0 and dy == 0)):
					world.owner_grid[idx] = new_kid
	var cid: int = int(c["id"])
	for b: Dictionary in buildings:
		if int(b["city_id"]) == cid:
			b["kingdom_id"] = new_kid
	for a: Dictionary in agents:
		if int(a["city_id"]) == cid:
			a["kingdom_id"] = new_kid
	border_dirty = true


func _rebuild_spatial_hash(agent_count: int) -> void:
	for b_idx: int in _dirty_buckets:
		(_hash_buckets[b_idx] as Array).clear()
	_dirty_buckets.clear()
	for i in range(agent_count):
		var p: Vector2 = agents[i]["pos"]
		var cx: int = clampi(int(p.x / HASH_CELL_PX), 0, HASH_W - 1)
		var cy: int = clampi(int(p.y / HASH_CELL_PX), 0, HASH_W - 1)
		var bi: int = cy * HASH_W + cx
		var bucket: Array = _hash_buckets[bi]
		if bucket.is_empty():
			_dirty_buckets.append(bi)
		bucket.append(i)


func _tick_agents(dt: float) -> void:
	var dead_indices: Array[int] = []
	var agent_count: int = agents.size()
	_rebuild_spatial_hash(agent_count)

	for i in range(agent_count):
		var a: Dictionary = agents[i]
		if float(a["hp"]) <= 0.0:
			dead_indices.append(i)
			continue
		a["prev_pos"] = a["pos"]
		if float(a["cooldown"]) > 0.0:
			a["cooldown"] = float(a["cooldown"]) - dt
		if float(a["atk_timer"]) > 0.0:
			a["atk_timer"] = maxf(0.0, float(a["atk_timer"]) - dt)
		if float(a["flash"]) > 0.0:
			a["flash"] = maxf(0.0, float(a["flash"]) - dt * 3.0)

		var pos: Vector2 = a["pos"]
		var role: String = str(a["role"])
		var my_kid: int = int(a["kingdom_id"])
		var my_race: int = int(a["race"])
		var my_species: String = str(a["species"])
		var combat_target_pos := Vector2(-1, -1)
		var combat_target_idx: int = -1

		if role == "soldier" or role == "hero":
			var best_d2: float = AGGRO_RANGE_SQ
			var cx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
			var cy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
			for by in range(maxi(cy - 2, 0), mini(cy + 2, HASH_W - 1) + 1):
				var row_off: int = by * HASH_W
				for bx in range(maxi(cx - 2, 0), mini(cx + 2, HASH_W - 1) + 1):
					var bucket: Array = _hash_buckets[row_off + bx]
					for j_var in bucket:
						var j: int = int(j_var)
						if j == i:
							continue
						var other: Dictionary = agents[j]
						if float(other["hp"]) <= 0.0 or str(other["role"]) == "farm":
							continue
						var okid: int = int(other["kingdom_id"])
						var hostile: bool = false
						if my_kid >= 0 and okid >= 0 and my_kid != okid:
							hostile = (get_relation(my_kid, okid) == Relation.WAR)
						elif my_kid >= 0 and my_race != Race.BLIGHT and str(other["species"]) == "apex_alpha":
							hostile = true
						elif my_species == "apex_alpha" and okid >= 0 and int(other["race"]) != Race.BLIGHT:
							hostile = true
						if hostile:
							var d2: float = pos.distance_squared_to(other["pos"] as Vector2)
							if d2 < best_d2:
								best_d2 = d2
								combat_target_pos = other["pos"] as Vector2
								combat_target_idx = j

		if combat_target_idx >= 0:
			var dist: float = pos.distance_to(combat_target_pos)
			if dist <= 16.0:
				a["facing"] = (combat_target_pos - pos).normalized()
				if float(a["cooldown"]) <= 0.0:
					a["cooldown"] = 0.72
					a["atk_timer"] = 0.48
					a["anim_state"] = "attack"
					var foe: Dictionary = agents[combat_target_idx]
					var mk_tech: Dictionary = get_kingdom(my_kid)
					var tech_mult: float = 1.0 + (float(int(mk_tech["tech"])) * 0.12 if not mk_tech.is_empty() else 0.0)
					var dealt: float = float(a["dmg"]) * tech_mult * (1.3 if bool(a["is_hero"]) else 1.0)
					foe["hp"] = float(foe["hp"]) - dealt
					foe["flash"] = 1.0
					if projectiles.size() < MAX_PROJECTILES and (my_species == "acid_spitter" or my_species.begins_with("cult") or bool(a["is_hero"])):
						projectiles.append({
							"pos": pos,
							"vel": (combat_target_pos - pos).normalized() * 145.0,
							"life": 0.25,
							"color": Color(0.55, 1.0, 0.22) if my_race == Race.BLIGHT else Color(1.0, 0.85, 0.35),
						})
					if float(foe["hp"]) <= 0.0:
						a["kills"] = int(a["kills"]) + 1
						total_deaths += 1
						var okid_dead: int = int(foe["kingdom_id"])
						var wkey: String = "%d_%d" % [mini(my_kid, okid_dead), maxi(my_kid, okid_dead)]
						if active_wars.has(wkey):
							var wd: Dictionary = active_wars[wkey] as Dictionary
							wd["casualties"] = int(wd["casualties"]) + 1
						if not mk_tech.is_empty():
							mk_tech["kills"] = int(mk_tech["kills"]) + 1
						if ghosts.size() < MAX_GHOSTS and (bool(foe["is_hero"]) or str(foe["role"]) == "soldier"):
							ghosts.append({"pos": foe["pos"] as Vector2, "age": 0.0, "ttl": 2.4})
						if bool(a["is_hero"]) and int(a["kills"]) % 3 == 0:
							a["level"] = int(a["level"]) + 1
							a["max_hp"] = float(a["max_hp"]) + 20.0
							a["hp"] = a["max_hp"]
							a["dmg"] = float(a["dmg"]) + 4.0
			else:
				a["target"] = combat_target_pos
		else:
			if (role == "soldier" or role == "hero") and my_kid >= 0 and float(a["cooldown"]) <= 0.0:
				var near_ec: Dictionary = _find_enemy_city_in_range(my_kid, pos, 28.0)
				if not near_ec.is_empty():
					a["cooldown"] = 0.82
					a["atk_timer"] = 0.45
					a["anim_state"] = "attack"
					_siege_city(near_ec, my_kid, float(a["dmg"]) * 1.15)

			a["think_timer"] = float(a["think_timer"]) - dt
			if float(a["think_timer"]) <= 0.0:
				a["think_timer"] = rng.randf_range(1.6, 3.8)
				if role == "wildlife":
					a["target"] = pos + Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-42.0, 42.0))
				elif role == "farm":
					var fc: Dictionary = get_city(int(a["city_id"]))
					if not fc.is_empty():
						var fct: Vector2i = fc["tile"]
						a["target"] = world.tile_to_world(fct.x, fct.y) + Vector2(rng.randf_range(-30.0, 30.0), rng.randf_range(-26.0, 26.0))
				elif (role == "soldier" or role == "hero") and rng.randf() < 0.56:
					var enemy_city: Dictionary = _find_nearest_enemy_city(my_kid, pos)
					if not enemy_city.is_empty():
						var ect: Vector2i = enemy_city["tile"]
						a["target"] = world.tile_to_world(ect.x, ect.y)
					else:
						var hc: Dictionary = get_city(int(a["city_id"]))
						if not hc.is_empty():
							var hct: Vector2i = hc["tile"]
							a["target"] = world.tile_to_world(hct.x, hct.y) + Vector2(rng.randf_range(-34.0, 34.0), rng.randf_range(-34.0, 34.0))
				else:
					var hc2: Dictionary = get_city(int(a["city_id"]))
					if not hc2.is_empty():
						var hct2: Vector2i = hc2["tile"]
						var rad_px: float = float(int(hc2["radius"]) * RealmWorldGen.TILE_PX) * 0.85
						a["target"] = world.tile_to_world(hct2.x, hct2.y) + Vector2(rng.randf_range(-rad_px, rad_px), rng.randf_range(-rad_px, rad_px))

		var target: Vector2 = a["target"]
		var diff: Vector2 = target - pos
		if float(a["atk_timer"]) <= 0.0:
			if diff.length_squared() > 9.0:
				var dir: Vector2 = diff.normalized()
				var nxt: Vector2 = pos + dir * float(a["speed"]) * dt
				var nt: Vector2i = world.world_to_tile(nxt)
				var can_fly: bool = (my_species == "swarm")
				if can_fly or world.is_walkable(nt.x, nt.y):
					a["pos"] = Vector2(
						clampf(nxt.x, 4.0, float(RealmWorldGen.WORLD_PX) - 4.0),
						clampf(nxt.y, 4.0, float(RealmWorldGen.WORLD_PX) - 4.0)
					)
					a["facing"] = dir
					a["anim_state"] = "walk"
				else:
					a["target"] = pos + Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-24.0, 24.0))
					a["anim_state"] = "idle"
			else:
				a["anim_state"] = "pray" if (my_race == Race.ASHVEIL and role == "citizen" and (int(a["id"]) & 1) == 0) else "idle"

	for di in range(dead_indices.size() - 1, -1, -1):
		agents.remove_at(dead_indices[di])


func _siege_city(c: Dictionary, attacker_kid: int, dmg: float) -> void:
	c["under_siege"] = true
	c["siege_timer"] = 3.5
	c["siege_flash"] = 1.0
	c["hp"] = float(c["hp"]) - dmg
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
		_claim_rebel_territory(c, old_kid, attacker_kid)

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
			_recount_wars()
			_log("Y%d: %s has FALLEN!" % [year, str(old_k.get("name", "?"))], Color(0.95, 0.25, 0.35), c_wp, "skull")
			sound_cue.emit("gameover")
		elif was_capital and not old_k.is_empty():
			best_rem["is_capital"] = true
			old_k["capital_id"] = int(best_rem["id"])
			var bt: Vector2i = best_rem["tile"]
			capital_pos_map[old_kid] = world.tile_to_world(bt.x, bt.y)


func _tick_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var pr: Dictionary = projectiles[i]
		pr["pos"] = (pr["pos"] as Vector2) + (pr["vel"] as Vector2) * dt
		pr["life"] = float(pr["life"]) - dt
		if float(pr["life"]) <= 0.0:
			projectiles.remove_at(i)


func _rebuild_border_image() -> void:
	border_dirty = false
	if border_image == null:
		return
	var sz: int = RealmWorldGen.MAP_SIZE
	var transparent := Color(0, 0, 0, 0)
	for y in range(sz):
		var row: int = y * sz
		for x in range(sz):
			var kid: int = world.owner_grid[row + x]
			if kid < 0 or not kingdom_color_map.has(kid):
				border_image.set_pixel(x, y, transparent)
				continue
			var col: Color = kingdom_color_map[kid] as Color
			var is_edge: bool = (
				(x == 0 or world.owner_grid[row + x - 1] != kid)
				or (x == sz - 1 or world.owner_grid[row + x + 1] != kid)
				or (y == 0 or world.owner_grid[(y - 1) * sz + x] != kid)
				or (y == sz - 1 or world.owner_grid[(y + 1) * sz + x] != kid)
			)
			border_image.set_pixel(x, y, Color(col.r, col.g, col.b, 0.94 if is_edge else 0.11))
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
		var cap: Dictionary = get_city(int(k["capital_id"]))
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


func get_relation(a: int, b: int) -> int:
	if a == b:
		return Relation.ALLIANCE
	var key: String = "%d_%d" % [mini(a, b), maxi(a, b)]
	return int(relations.get(key, Relation.NEUTRAL))


func set_relation(a: int, b: int, rel: int) -> void:
	if a == b:
		return
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	var key: String = "%d_%d" % [lo, hi]
	var prev: int = int(relations.get(key, Relation.NEUTRAL))
	relations[key] = rel
	if prev != Relation.WAR and rel == Relation.WAR:
		total_wars += 1
		var wn: String = "War of %s" % WAR_NOUNS[(lo * 7 + hi * 13 + year) % WAR_NOUNS.size()]
		active_wars[key] = {"name": wn, "start_year": year, "casualties": 0, "a": lo, "b": hi}
	elif prev == Relation.WAR and rel != Relation.WAR:
		total_wars = maxi(0, total_wars - 1)
		active_wars.erase(key)


func _recount_wars() -> void:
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


func get_kingdom_land(kid: int) -> int:
	var n: int = 0
	var arr: PackedInt32Array = world.owner_grid
	for i in range(0, arr.size(), 4):
		if arr[i] == kid:
			n += 4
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
	if weather == 2: return "Snow"
	if weather == 1: return "Rain"
	return "Clear"


func _log(text: String, col: Color, pos: Vector2 = Vector2(640, 640), icon: String = "scroll") -> void:
	var entry: Dictionary = {"year": year, "text": text, "color": col, "pos": pos, "icon": icon}
	chronicle.push_front(entry)
	if chronicle.size() > MAX_CHRONICLE:
		chronicle.resize(MAX_CHRONICLE)
	chronicle_added.emit(entry)
