class_name RealmWorldSim
extends RefCounted

## Autonomous multi-race, multi-biome WorldBox-style civilization simulator!
## v2.1.0: Spatial-hash combat (O(A)), O(1) kingdom/city/capital caches,
## zero iteration-mutation bugs, persistent siege timers, capital promotion,
## shared WorldArt baking, and crisp biome-preserving border rendering.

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

const CITY_TIERS: Array[String] = ["Outpost", "Hamlet", "Village", "Town", "Citadel", "Metropolis"]

const KINGDOM_PRESETS: Array[Dictionary] = [
	{"name": "Sunward Crown", "race": Race.HUMANS, "color": Color(0.95, 0.74, 0.22)},
	{"name": "Crimson March", "race": Race.HUMANS, "color": Color(0.90, 0.28, 0.28)},
	{"name": "Verdant Pact", "race": Race.SYLVAN, "color": Color(0.22, 0.84, 0.50)},
	{"name": "Mossfang Circle", "race": Race.SYLVAN, "color": Color(0.16, 0.72, 0.68)},
	{"name": "Ashveil Coven", "race": Race.ASHVEIL, "color": Color(0.68, 0.34, 0.96)},
	{"name": "Obsidian Spire", "race": Race.ASHVEIL, "color": Color(0.90, 0.34, 0.76)},
	{"name": "Ironclad Guild", "race": Race.IRONKIN, "color": Color(0.36, 0.66, 0.96)},
	{"name": "Sporeborn Hive", "race": Race.BLIGHT, "color": Color(0.48, 0.98, 0.18)},
]

const BUILDING_POOL_BY_RACE := {
	Race.HUMANS: ["hut.png", "hut_farm.png", "market.png", "mill.png", "barracks.png", "church.png", "watchtower.png", "mansion.png", "capitol.png"],
	Race.SYLVAN: ["herbalist_hut.png", "timber_camp.png", "hunters_cabin.png", "dock.png", "kitchen.png", "watchtower_ruin.png", "wizard_hut.png", "guild.png"],
	Race.ASHVEIL: ["wizard_hut.png", "temple.png", "observatory.png", "library.png", "keep.png", "abandoned_house.png", "watchtower_ruin.png", "quarantine_bed.png"],
	Race.IRONKIN: ["stone_house.png", "workshop_forge.png", "mine.png", "storage_house.png", "clock_tower.png", "watchtower.png", "noble_house.png", "keep.png"],
	Race.BLIGHT: ["abandoned_house.png", "watchtower_ruin.png", "temple.png", "keep.png"],
}

const CITY_SYLLABLES_A: Array[String] = ["Sol", "Val", "Kor", "Ash", "Syl", "Iron", "Moss", "Dawn", "Vex", "Red", "Briar", "Oakh", "Frost", "Dread", "Fern", "Gold"]
const CITY_SYLLABLES_B: Array[String] = ["haven", "hold", "spire", "wood", "keep", "fall", "ford", "mere", "crest", "wick", "vale", "rot", "gate", "moor", "port", "reach"]

const MAX_AGENTS: int = 320
const MAX_CITIES: int = 38
const MAX_KINGDOMS: int = 14
const MAX_BUILDINGS: int = 260
const MAX_PROJECTILES: int = 80
const MAX_CHRONICLE: int = 50
const AGGRO_RANGE: float = 78.0
const AGGRO_RANGE_SQ: float = AGGRO_RANGE * AGGRO_RANGE
const HASH_CELL_PX: float = 40.0 # 1280 / 40 = 32; +/-2 cells covers >= 80px > 78px aggro
const HASH_W: int = 32
const HASH_TOTAL: int = HASH_W * HASH_W

var art: WorldArt = WorldArt.new()
var world: RealmWorldGen = RealmWorldGen.new()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var year: int = 1
var month: int = 1 # 1..12
var season_time: float = 0.0
var total_sim_time: float = 0.0
var total_wars: int = 0
var total_deaths: int = 0
var era_name: String = "Age of Dawn"

var kingdoms: Array[Dictionary] = []
var cities: Array[Dictionary] = []
var buildings: Array[Dictionary] = []
var agents: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var relations: Dictionary = {} # "minId_maxId" -> Relation int
var chronicle: Array[Dictionary] = []

# O(1) caches shared with WorldObserverRenderer
var kingdom_map: Dictionary = {}       # kingdom_id -> Dictionary
var kingdom_color_map: Dictionary = {} # kingdom_id -> Color
var city_map: Dictionary = {}          # city_id -> Dictionary
var capital_pos_map: Dictionary = {}   # kingdom_id -> Vector2

var border_image: Image = null
var border_dirty: bool = true
var border_version: int = 0

var _next_kingdom_id: int = 0
var _next_city_id: int = 0
var _next_agent_id: int = 0
var _next_bld_id: int = 0
var _diplomacy_timer: float = 0.0
var _economy_timer: float = 0.0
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
	art.bake_all()
	world.set_art(art)
	world.generate(seed_val)
	rng.seed = world.world_seed + 42

	year = 1
	month = 1
	season_time = 0.0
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
	_event_timer = 14.0
	_wildlife_timer = 0.0
	_border_refresh_timer = 0.0
	_siege_fx_cooldown = 0.0

	kingdoms.clear()
	cities.clear()
	buildings.clear()
	agents.clear()
	projectiles.clear()
	relations.clear()
	chronicle.clear()
	kingdom_map.clear()
	kingdom_color_map.clear()
	city_map.clear()
	capital_pos_map.clear()

	border_image = Image.create(RealmWorldGen.MAP_SIZE, RealmWorldGen.MAP_SIZE, false, Image.FORMAT_RGBA8)
	border_image.fill(Color(0, 0, 0, 0))
	border_dirty = true

	# Spawn 8 diverse multi-race kingdoms spread across suitable biomes
	for preset: Dictionary in KINGDOM_PRESETS:
		var race: int = int(preset["race"])
		var spawn_tile: Vector2i = _find_kingdom_spawn(race)
		if spawn_tile.x < 0:
			continue
		var k: Dictionary = _create_kingdom(str(preset["name"]), race, preset["color"] as Color)
		var c: Dictionary = _create_city(int(k["id"]), spawn_tile, true)
		k["capital_id"] = int(c["id"])
		capital_pos_map[int(k["id"])] = world.tile_to_world(spawn_tile.x, spawn_tile.y)
		for i in range(9):
			var role: String = "soldier" if i < 3 else ("builder" if i == 3 else "citizen")
			var off := Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0))
			_spawn_agent(int(k["id"]), int(c["id"]), race, role, world.tile_to_world(spawn_tile.x, spawn_tile.y) + off, false)
		_spawn_agent(int(k["id"]), int(c["id"]), race, "hero", world.tile_to_world(spawn_tile.x, spawn_tile.y), true)

	# Initial diplomacy (Sporeborn starts at war with everyone)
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

	for _w in range(28):
		_spawn_wildlife()

	_recount_wars()
	_rebuild_border_image()
	_log("Year 1: A new world awakens — %d kingdoms rise across the realm." % kingdoms.size(), Color(0.98, 0.86, 0.42))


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


func _create_kingdom(kname: String, race: int, col: Color) -> Dictionary:
	var kid: int = _next_kingdom_id
	_next_kingdom_id += 1
	var k: Dictionary = {
		"id": kid,
		"name": kname,
		"race": race,
		"color": col,
		"alive": true,
		"capital_id": -1,
		"food": 60.0,
		"wood": 50.0,
		"stone": 25.0,
		"gold": 40.0,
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
		"hp": 120.0,
		"max_hp": 120.0,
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
				sprite_name = "capitol.png"
			Race.BLIGHT:
				sprite_name = "temple.png"
			Race.ASHVEIL:
				sprite_name = "observatory.png"
			Race.IRONKIN:
				sprite_name = "clock_tower.png"
			Race.SYLVAN:
				sprite_name = "guild.png"
	buildings.append({
		"id": _next_bld_id,
		"city_id": int(c["id"]),
		"kingdom_id": int(c["kingdom_id"]),
		"tile": tile,
		"pos": world.tile_to_world(tile.x, tile.y),
		"sprite": sprite_name,
		"is_center": is_center,
		"is_fire": is_center and rng.randf() < 0.75,
	})
	_next_bld_id += 1
	if world.in_bounds(tile.x, tile.y):
		world.tree_grid[tile.y * RealmWorldGen.MAP_SIZE + tile.x] = 0


func _spawn_agent(kingdom_id: int, city_id: int, race: int, role: String, wpos: Vector2, is_hero: bool) -> Dictionary:
	if agents.size() >= MAX_AGENTS:
		return {}
	var aid: int = _next_agent_id
	_next_agent_id += 1
	var max_hp: float = 95.0 if is_hero else (46.0 if role == "soldier" else 28.0)
	var dmg: float = 16.0 if is_hero else (8.0 if role == "soldier" else 3.0)
	var clamped_pos := Vector2(
		clampf(wpos.x, 4.0, float(RealmWorldGen.WORLD_PX) - 4.0),
		clampf(wpos.y, 4.0, float(RealmWorldGen.WORLD_PX) - 4.0)
	)
	var a: Dictionary = {
		"id": aid,
		"kingdom_id": kingdom_id,
		"city_id": city_id,
		"race": race,
		"role": role,
		"species": _pick_agent_species(race, role, is_hero),
		"is_hero": is_hero,
		"pos": clamped_pos,
		"prev_pos": clamped_pos,
		"target": clamped_pos,
		"facing": Vector2.RIGHT,
		"hp": max_hp,
		"max_hp": max_hp,
		"dmg": dmg,
		"speed": 26.0 if is_hero else (22.0 if role == "soldier" else 17.0),
		"cooldown": 0.0,
		"think_timer": rng.randf() * 1.5,
		"level": 3 if is_hero else 1,
		"kills": 0,
		"infected": false,
		"flash": 0.0,
	}
	agents.append(a)
	return a


func _pick_agent_species(race: int, role: String, is_hero: bool) -> String:
	if race == Race.BLIGHT:
		if is_hero:
			return "apex_alpha"
		var b_list: Array[String] = ["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape"]
		return b_list[rng.randi() % b_list.size()]
	if race == Race.ASHVEIL:
		if is_hero:
			return "cultist4"
		var a_list: Array[String] = ["cultist1", "cultist2", "cultist4"]
		return a_list[rng.randi() % a_list.size()]
	if race == Race.SYLVAN:
		return "discoverer" if role == "citizen" else "swordsman1"
	if race == Race.IRONKIN:
		return "swordsman3" if (is_hero or role == "soldier") else "npc_craft"
	if is_hero:
		return "swordsman2"
	if role == "soldier":
		return "swordsman1"
	var h_list: Array[String] = ["npc_gather", "npc_build", "npc_heal"]
	return h_list[rng.randi() % h_list.size()]


func _spawn_wildlife() -> void:
	if agents.size() >= MAX_AGENTS:
		return
	var species_list: Array[String] = ["boar", "deer", "jaguar", "swarm"]
	for _i in range(40):
		var tx: int = rng.randi_range(6, RealmWorldGen.MAP_SIZE - 7)
		var ty: int = rng.randi_range(6, RealmWorldGen.MAP_SIZE - 7)
		if world.is_land(tx, ty) and world.owner_grid[ty * RealmWorldGen.MAP_SIZE + tx] == -1:
			var sp: String = species_list[rng.randi() % species_list.size()]
			var a: Dictionary = _spawn_agent(-1, -1, -1, "wildlife", world.tile_to_world(tx, ty), false)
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
	if season_time >= 2.5:
		season_time -= 2.5
		month += 1
		if month > 12:
			month = 1
			year += 1
			_on_new_year()

	if _siege_fx_cooldown > 0.0:
		_siege_fx_cooldown = maxf(0.0, _siege_fx_cooldown - dt)

	# Decay siege timers smoothly so battle badges pulse cleanly without flicker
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
	if _economy_timer >= 1.2:
		_economy_timer = 0.0
		_tick_cities_and_expansion()

	_diplomacy_timer += dt
	if _diplomacy_timer >= 3.0:
		_diplomacy_timer = 0.0
		_tick_diplomacy()

	_event_timer -= dt
	if _event_timer <= 0.0:
		_event_timer = rng.randf_range(16.0, 28.0)
		_trigger_random_world_event()

	_wildlife_timer += dt
	if _wildlife_timer >= 4.0:
		_wildlife_timer = 0.0
		var wild_count: int = 0
		for a: Dictionary in agents:
			if str(a["role"]) == "wildlife":
				wild_count += 1
		if wild_count < 24:
			_spawn_wildlife()

	_tick_agents(dt)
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


func _tick_cities_and_expansion() -> void:
	# Snapshot city count and defer newly founded settlements to avoid mutating cities mid-loop!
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

		k["food"] = float(k["food"]) + 3.2 + float(c["tier"]) * 1.4
		k["wood"] = float(k["wood"]) + 2.4 + float(c["tier"]) * 1.0
		k["stone"] = float(k["stone"]) + 1.1 + float(c["tier"]) * 0.6
		k["gold"] = float(k["gold"]) + 1.6 + float(c["tier"]) * 1.1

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
					c["max_hp"] = 120.0 + float(new_tier) * 75.0
					c["hp"] = c["max_hp"]
					c["radius"] = mini(14, 5 + new_tier * 2)
					_claim_disk(kid, cp.x, cp.y, int(c["radius"]))
					if new_tier >= 2:
						_log("Y%d: %s grew into a %s (%s)!" % [year, str(c["name"]), CITY_TIERS[new_tier], str(k["name"])], k["color"] as Color)
						sound_cue.emit("upgrade")
				var role: String = "soldier" if rng.randf() < 0.45 else "citizen"
				var off := Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0))
				_spawn_agent(kid, int(c["id"]), race, role, world.tile_to_world(cp.x, cp.y) + off, false)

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
					if float(k["wood"]) >= 16.0 and rng.randf() < 0.42:
						var too_packed: bool = false
						for b: Dictionary in buildings:
							if Vector2(b["tile"]).distance_to(Vector2(tx, ty)) < 3.5:
								too_packed = true
								break
						if not too_packed:
							k["wood"] = float(k["wood"]) - 14.0
							_place_city_building(c, Vector2i(tx, ty), false)
							_pave_road_line(cp, Vector2i(tx, ty))
				elif world.get_biome(tx, ty) == RealmWorldGen.Biome.RIVER and rng.randf() < 0.35:
					world.set_tile_road(tx, ty, 2)

		if (cities.size() + pending_new_cities.size()) < MAX_CITIES and int(c["pop"]) >= 26 and float(k["wood"]) >= 45.0 and rng.randf() < 0.14:
			var sc: Vector2i = _find_new_city_site(cp, pending_new_cities)
			if sc.x >= 0:
				k["wood"] = float(k["wood"]) - 40.0
				pending_new_cities.append({"kid": kid, "origin": cp, "tile": sc})

	# Now spawn pending cities safely outside iteration
	for req: Dictionary in pending_new_cities:
		if cities.size() >= MAX_CITIES:
			break
		var rkid: int = int(req["kid"])
		var rk: Dictionary = get_kingdom(rkid)
		if rk.is_empty() or not bool(rk["alive"]):
			continue
		var nc: Dictionary = _create_city(rkid, req["tile"] as Vector2i, false)
		_pave_road_line(req["origin"] as Vector2i, req["tile"] as Vector2i)
		_log("Y%d: %s founded a new settlement: %s!" % [year, str(rk["name"]), str(nc["name"])], rk["color"] as Color)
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


func _pave_road_line(a: Vector2i, b: Vector2i) -> void:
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
			world.set_tile_road(x, y, 1)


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
	var r: float = rng.randf()

	if is_blight:
		if rel != Relation.WAR and r < 0.65:
			set_relation(ida, idb, Relation.WAR)
			_log("Y%d: %s declared WAR on %s!" % [year, str(a["name"]), str(b["name"])], Color(0.96, 0.34, 0.30))
			sound_cue.emit("dusk")
		return

	match rel:
		Relation.NEUTRAL:
			if r < 0.24:
				set_relation(ida, idb, Relation.TRADE)
				_log("Y%d: %s & %s opened a Trade Pact." % [year, str(a["name"]), str(b["name"])], Color(0.55, 0.88, 0.96))
			elif r < 0.42:
				set_relation(ida, idb, Relation.WAR)
				_log("Y%d: WAR! %s marched against %s!" % [year, str(a["name"]), str(b["name"])], Color(0.98, 0.32, 0.28))
				sound_cue.emit("dusk")
		Relation.TRADE:
			if r < 0.22:
				set_relation(ida, idb, Relation.ALLIANCE)
				_log("Y%d: GRAND ALLIANCE forged: %s + %s!" % [year, str(a["name"]), str(b["name"])], Color(0.45, 0.98, 0.62))
				sound_cue.emit("dawn")
			elif r < 0.29:
				set_relation(ida, idb, Relation.WAR)
				_log("Y%d: BETRAYAL! %s broke trade & attacked %s!" % [year, str(a["name"]), str(b["name"])], Color(1.0, 0.42, 0.24))
				sound_cue.emit("alert")
		Relation.WAR:
			if r < 0.16:
				set_relation(ida, idb, Relation.TRUCE)
				_log("Y%d: %s & %s signed an uneasy Peace Truce." % [year, str(a["name"]), str(b["name"])], Color(0.92, 0.88, 0.65))
		Relation.TRUCE:
			if r < 0.35:
				set_relation(ida, idb, Relation.NEUTRAL)
		Relation.ALLIANCE:
			if r < 0.04:
				set_relation(ida, idb, Relation.HOSTILE)
				_log("Y%d: Alliance fractured between %s and %s!" % [year, str(a["name"]), str(b["name"])], Color(0.98, 0.72, 0.28))


func _trigger_random_world_event() -> void:
	var alive_k: Array[Dictionary] = []
	for k: Dictionary in kingdoms:
		if bool(k["alive"]):
			alive_k.append(k)
	if alive_k.is_empty():
		return
	var roll: int = rng.randi() % 5
	match roll:
		0: # Golden Age
			var gk: Dictionary = alive_k[rng.randi() % alive_k.size()]
			gk["food"] = float(gk["food"]) + 80.0
			gk["gold"] = float(gk["gold"]) + 80.0
			_log("Y%d: Golden Age dawns over %s!" % [year, str(gk["name"])], Color(1.0, 0.88, 0.36))
			sound_cue.emit("dawn")
		1: # Civil War / Rebellion (select target first, mutate outside loop!)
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
						capital_pos_map[new_kid] = world.tile_to_world(t_tile.x, t_tile.y)
						_claim_rebel_territory(target_city, old_kid, new_kid)
						set_relation(new_kid, old_kid, Relation.WAR)
						_log("Y%d: REBELLION! %s seceded from %s!" % [year, str(target_city["name"]), str(old_k["name"])], Color(1.0, 0.56, 0.22))
						sound_cue.emit("alert")
		2: # Apex Alpha Invasion
			var bl := Vector2i(rng.randi_range(20, RealmWorldGen.MAP_SIZE - 21), rng.randi_range(20, RealmWorldGen.MAP_SIZE - 21))
			if world.is_land(bl.x, bl.y):
				var boss: Dictionary = _spawn_agent(_find_blight_kingdom_id(), -1, Race.BLIGHT, "hero", world.tile_to_world(bl.x, bl.y), true)
				if not boss.is_empty():
					boss["species"] = "apex_alpha"
					boss["hp"] = 240.0
					boss["max_hp"] = 240.0
					boss["dmg"] = 22.0
					_log("Y%d: APEX ALPHA emerged in the wilds!" % year, Color(0.55, 1.0, 0.22))
					world_event_fx.emit("meteor", world.tile_to_world(bl.x, bl.y), Color(0.55, 1.0, 0.22))
					sound_cue.emit("boss_roar")
		3: # Heroic Champion Awakens
			var hk: Dictionary = alive_k[rng.randi() % alive_k.size()]
			var hc: Dictionary = _find_kingdom_capital(int(hk["id"]))
			if not hc.is_empty():
				var cp: Vector2i = hc["tile"]
				_spawn_agent(int(hk["id"]), int(hc["id"]), int(hk["race"]), "hero", world.tile_to_world(cp.x, cp.y), true)
				_log("Y%d: A legendary Champion rose in %s!" % [year, str(hk["name"])], Color(1.0, 0.92, 0.50))
				sound_cue.emit("upgrade")
		4: # Blight Meteor Ruin
			var mx: int = rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17)
			var my: int = rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17)
			if world.is_land(mx, my):
				world.set_tile_road(mx, my, 3)
				world_event_fx.emit("meteor", world.tile_to_world(mx, my), Color(1.0, 0.62, 0.22))
				_log("Y%d: A burning meteor scarred the earth with ancient ore!" % year, Color(1.0, 0.62, 0.22))
				sound_cue.emit("spore_burst")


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
		if float(a["flash"]) > 0.0:
			a["flash"] = maxf(0.0, float(a["flash"]) - dt * 3.0)

		var pos: Vector2 = a["pos"]
		var role: String = str(a["role"])
		var my_kid: int = int(a["kingdom_id"])
		var my_race: int = int(a["race"])
		var my_species: String = str(a["species"])
		var combat_target_pos := Vector2(-1, -1)
		var combat_target_idx: int = -1

		# O(1)-cell spatial hash scan for soldiers, heroes, and rogue Apex Alpha
		if role == "soldier" or role == "hero":
			var best_d2: float = AGGRO_RANGE_SQ
			var cx: int = clampi(int(pos.x / HASH_CELL_PX), 0, HASH_W - 1)
			var cy: int = clampi(int(pos.y / HASH_CELL_PX), 0, HASH_W - 1)
			var x0: int = maxi(cx - 2, 0)
			var x1: int = mini(cx + 2, HASH_W - 1)
			var y0: int = maxi(cy - 2, 0)
			var y1: int = mini(cy + 2, HASH_W - 1)
			for by in range(y0, y1 + 1):
				var row_off: int = by * HASH_W
				for bx in range(x0, x1 + 1):
					var bucket: Array = _hash_buckets[row_off + bx]
					for j_var in bucket:
						var j: int = int(j_var)
						if j == i:
							continue
						var other: Dictionary = agents[j]
						if float(other["hp"]) <= 0.0:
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
			if dist <= 14.0:
				if float(a["cooldown"]) <= 0.0:
					a["cooldown"] = 0.75
					var foe: Dictionary = agents[combat_target_idx]
					var dealt: float = float(a["dmg"]) * (1.3 if bool(a["is_hero"]) else 1.0)
					foe["hp"] = float(foe["hp"]) - dealt
					foe["flash"] = 1.0
					if projectiles.size() < MAX_PROJECTILES and (my_species == "acid_spitter" or my_species == "cultist4" or bool(a["is_hero"])):
						projectiles.append({
							"pos": pos,
							"vel": (combat_target_pos - pos).normalized() * 140.0,
							"life": 0.25,
							"color": Color(0.55, 1.0, 0.22) if my_race == Race.BLIGHT else Color(1.0, 0.85, 0.35),
						})
					if float(foe["hp"]) <= 0.0:
						a["kills"] = int(a["kills"]) + 1
						total_deaths += 1
						var mk: Dictionary = get_kingdom(my_kid)
						if not mk.is_empty():
							mk["kills"] = int(mk["kills"]) + 1
						if bool(a["is_hero"]) and int(a["kills"]) % 3 == 0:
							a["level"] = int(a["level"]) + 1
							a["max_hp"] = float(a["max_hp"]) + 20.0
							a["hp"] = a["max_hp"]
							a["dmg"] = float(a["dmg"]) + 4.0
			else:
				a["target"] = combat_target_pos
		else:
			# Direct siege check when already at an enemy city (no 3.8s think_timer stall!)
			if (role == "soldier" or role == "hero") and my_kid >= 0 and float(a["cooldown"]) <= 0.0:
				var near_ec: Dictionary = _find_enemy_city_in_range(my_kid, pos, 28.0)
				if not near_ec.is_empty():
					a["cooldown"] = 0.85
					_siege_city(near_ec, my_kid, float(a["dmg"]) * 1.15)

			a["think_timer"] = float(a["think_timer"]) - dt
			if float(a["think_timer"]) <= 0.0:
				a["think_timer"] = rng.randf_range(1.6, 3.8)
				if role == "wildlife":
					a["target"] = pos + Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-42.0, 42.0))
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

		# Smooth movement (respects water unless bridge or flying swarm)
		var target: Vector2 = a["target"]
		var diff: Vector2 = target - pos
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
			else:
				a["target"] = pos + Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-24.0, 24.0))

	# Remove dead agents cleanly in reverse order
	for di in range(dead_indices.size() - 1, -1, -1):
		agents.remove_at(dead_indices[di])


func _siege_city(c: Dictionary, attacker_kid: int, dmg: float) -> void:
	c["under_siege"] = true
	c["siege_timer"] = 3.2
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
		c["kingdom_id"] = attacker_kid
		c["hp"] = float(c["max_hp"]) * 0.55
		c["is_capital"] = false
		c["siege_timer"] = 0.0
		c["under_siege"] = false
		atk_k["wars_won"] = int(atk_k["wars_won"]) + 1
		_claim_rebel_territory(c, old_kid, attacker_kid)

		var c_tile: Vector2i = c["tile"]
		_log("Y%d: SIEGE! %s captured %s from %s!" % [year, str(atk_k["name"]), str(c["name"]), str(old_k.get("name", "?"))], atk_k["color"] as Color)
		if _siege_fx_cooldown <= 0.0:
			_siege_fx_cooldown = 1.5
			world_event_fx.emit("siege", world.tile_to_world(c_tile.x, c_tile.y), atk_k["color"] as Color)
		sound_cue.emit("hit")

		# Promote largest remaining city if old kingdom lost its capital, or mark fallen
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
			_log("Y%d: THE FALL OF %s — an empire has vanished." % [year, str(old_k.get("name", "?"))], Color(0.95, 0.25, 0.35))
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
			# Crisp outer border + delicate interior tint so shaded biomes shine!
			border_image.set_pixel(x, y, Color(col.r, col.g, col.b, 0.94 if is_edge else 0.13))
	border_version += 1


# --- O(1) Lookup Helpers ---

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
		var cap_id: int = int(k["capital_id"])
		var cap: Dictionary = get_city(cap_id)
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
		if okid == my_kid:
			continue
		if get_relation(my_kid, okid) != Relation.WAR:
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
		if okid == my_kid:
			continue
		if get_relation(my_kid, okid) != Relation.WAR:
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
	var key: String = "%d_%d" % [mini(a, b), maxi(a, b)]
	var prev: int = int(relations.get(key, Relation.NEUTRAL))
	relations[key] = rel
	if prev != Relation.WAR and rel == Relation.WAR:
		total_wars += 1
	elif prev == Relation.WAR and rel != Relation.WAR:
		total_wars = maxi(0, total_wars - 1)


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


func get_relation_label(rel: int) -> String:
	match rel:
		Relation.WAR: return "WAR"
		Relation.HOSTILE: return "Hostile"
		Relation.NEUTRAL: return "Neutral"
		Relation.TRUCE: return "Truce"
		Relation.TRADE: return "Trade"
		Relation.ALLIANCE: return "Allied"
		_: return "Neutral"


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


func _log(text: String, col: Color) -> void:
	var entry: Dictionary = {"year": year, "text": text, "color": col}
	chronicle.push_front(entry)
	if chronicle.size() > MAX_CHRONICLE:
		chronicle.resize(MAX_CHRONICLE)
	chronicle_added.emit(entry)
