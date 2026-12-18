class_name RealmWorldSim
extends RefCounted

## Autonomous multi-race, multi-biome WorldBox-style civilization simulator!
## NPCs have ZERO artificial restrictions: kingdoms expand territories, found cities,
## pave roads & bridges, construct race-themed Pixel-Deck buildings, upgrade cities
## (Outpost -> Hamlet -> Village -> Town -> Citadel -> Metropolis), form alliances,
## trade, break truces, trigger civil wars/rebellions, wage total siege wars,
## spawn champions/heroes, unleash plagues & Apex Alpha invasions, and record history!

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
const CITY_SYLLABLES_B: Array[String] = ["haven", "hold", "spire", "wood", "keep", "fall", "ford", "mere", "crest", "wick", "vale", "rot", "gate", "moor", "port", "Reach"]

const MAX_AGENTS: int = 320
const MAX_CITIES: int = 38
const MAX_KINGDOMS: int = 14
const MAX_BUILDINGS: int = 260
const MAX_PROJECTILES: int = 80
const MAX_CHRONICLE: int = 50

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


func new_world(seed_val: int = -1) -> void:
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

	kingdoms.clear()
	cities.clear()
	buildings.clear()
	agents.clear()
	projectiles.clear()
	relations.clear()
	chronicle.clear()

	border_image = Image.create(RealmWorldGen.MAP_SIZE, RealmWorldGen.MAP_SIZE, false, Image.FORMAT_RGBA8)
	border_image.fill(Color(0, 0, 0, 0))
	border_dirty = true

	# Spawn 8 diverse multi-race kingdoms spread across suitable biomes!
	for preset: Dictionary in KINGDOM_PRESETS:
		var race: int = int(preset["race"])
		var spawn_tile: Vector2i = _find_kingdom_spawn(race)
		if spawn_tile.x < 0:
			continue
		var k: Dictionary = _create_kingdom(str(preset["name"]), race, preset["color"])
		var c: Dictionary = _create_city(k["id"], spawn_tile, true)
		k["capital_id"] = c["id"]
		# Initial citizens & guards + 1 starter hero
		for i in range(9):
			var role: String = "soldier" if i < 3 else ("builder" if i == 3 else "citizen")
			_spawn_agent(k["id"], c["id"], race, role, world.tile_to_world(spawn_tile.x, spawn_tile.y) + Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0)), false)
		_spawn_agent(k["id"], c["id"], race, "hero", world.tile_to_world(spawn_tile.x, spawn_tile.y), true)

	# Initial baseline diplomacy (Blight starts hostile to everyone!)
	for i in range(kingdoms.size()):
		for j in range(i + 1, kingdoms.size()):
			var ka: Dictionary = kingdoms[i]
			var kb: Dictionary = kingdoms[j]
			if int(ka["race"]) == Race.BLIGHT or int(kb["race"]) == Race.BLIGHT:
				set_relation(ka["id"], kb["id"], Relation.WAR)
			elif int(ka["race"]) == int(kb["race"]):
				set_relation(ka["id"], kb["id"], Relation.TRADE)
			else:
				set_relation(ka["id"], kb["id"], Relation.NEUTRAL)

	# Initial roaming wildlife (boars, deer, foxes, flying grouse)
	for _w in range(28):
		_spawn_wildlife()

	_rebuild_border_image()
	_log("Year 1: A new world awakens — %d kingdoms rise across the realm." % kingdoms.size(), Color(0.98, 0.86, 0.42))


func _find_kingdom_spawn(race: int) -> Vector2i:
	for _attempt in range(500):
		var x: int = rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17)
		var y: int = rng.randi_range(16, RealmWorldGen.MAP_SIZE - 17)
		if not world.is_land(x, y):
			continue
		var b: int = world.get_biome(x, y)
		if b == RealmWorldGen.Biome.MOUNTAIN or b == RealmWorldGen.Biome.SNOW_PEAK:
			continue
		# Prefer race homeland biome in first 250 tries
		if _attempt < 250:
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
		# Keep healthy distance between starting capitals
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
		"siege_flash": 0.0,
	}
	cities.append(c)
	_claim_disk(kingdom_id, tile.x, tile.y, 5)
	_place_city_building(c, tile, true)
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
	var sprite_name: String = "capitol.png" if (is_center and race == Race.HUMANS) else str(pool[rng.randi() % pool.size()])
	if is_center and race == Race.BLIGHT:
		sprite_name = "temple.png"
	elif is_center and race == Race.ASHVEIL:
		sprite_name = "observatory.png"
	elif is_center and race == Race.IRONKIN:
		sprite_name = "clock_tower.png"
	elif is_center and race == Race.SYLVAN:
		sprite_name = "guild.png"
	buildings.append({
		"id": _next_bld_id,
		"city_id": c["id"],
		"kingdom_id": c["kingdom_id"],
		"tile": tile,
		"pos": world.tile_to_world(tile.x, tile.y),
		"sprite": sprite_name,
		"is_center": is_center,
		"is_fire": is_center and rng.randf() < 0.75,
	})
	_next_bld_id += 1
	world.tree_grid[tile.y * RealmWorldGen.MAP_SIZE + tile.x] = 0


func _spawn_agent(kingdom_id: int, city_id: int, race: int, role: String, wpos: Vector2, is_hero: bool) -> Dictionary:
	if agents.size() >= MAX_AGENTS:
		return {}
	var aid: int = _next_agent_id
	_next_agent_id += 1
	var max_hp: float = 95.0 if is_hero else (46.0 if role == "soldier" else 28.0)
	var dmg: float = 16.0 if is_hero else (8.0 if role == "soldier" else 3.0)
	var a: Dictionary = {
		"id": aid,
		"kingdom_id": kingdom_id,
		"city_id": city_id,
		"race": race,
		"role": role, # citizen, builder, soldier, hero, wildlife, monster
		"species": _pick_agent_species(race, role, is_hero),
		"is_hero": is_hero,
		"pos": wpos,
		"prev_pos": wpos,
		"target": wpos,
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
		return "apex_alpha" if is_hero else (["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape"][rng.randi() % 4])
	if race == Race.ASHVEIL:
		return "cultist4" if is_hero else (["cultist1", "cultist2", "cultist4"][rng.randi() % 3])
	if race == Race.SYLVAN:
		return "discoverer" if role == "citizen" else "swordsman1"
	if race == Race.IRONKIN:
		return "swordsman3" if (is_hero or role == "soldier") else "npc_craft"
	if is_hero:
		return "swordsman2"
	return "swordsman1" if role == "soldier" else (["npc_gather", "npc_build", "npc_heal"][rng.randi() % 3])


func _spawn_wildlife() -> void:
	if agents.size() >= MAX_AGENTS:
		return
	for _i in range(40):
		var tx: int = rng.randi_range(6, RealmWorldGen.MAP_SIZE - 7)
		var ty: int = rng.randi_range(6, RealmWorldGen.MAP_SIZE - 7)
		if world.is_land(tx, ty) and world.owner_grid[ty * RealmWorldGen.MAP_SIZE + tx] == -1:
			var sp: String = ["boar", "deer", "jaguar", "swarm"][rng.randi() % 4]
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
	if border_dirty and _border_refresh_timer >= 0.45:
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

	# Count active wars
	var war_cnt: int = 0
	for k in relations.keys():
		if int(relations[k]) == Relation.WAR:
			war_cnt += 1
	total_wars = war_cnt


func _tick_cities_and_expansion() -> void:
	for c: Dictionary in cities:
		var k: Dictionary = get_kingdom(int(c["kingdom_id"]))
		if k.is_empty() or not bool(k["alive"]):
			continue
		var race: int = int(k["race"])
		var cp: Vector2i = c["tile"]

		# Biome yields -> kingdom treasury
		k["food"] = float(k["food"]) + 3.2 + float(c["tier"]) * 1.4
		k["wood"] = float(k["wood"]) + 2.4 + float(c["tier"]) * 1.0
		k["stone"] = float(k["stone"]) + 1.1 + float(c["tier"]) * 0.6
		k["gold"] = float(k["gold"]) + 1.6 + float(c["tier"]) * 1.1

		if float(c["siege_flash"]) > 0.0:
			c["siege_flash"] = maxf(0.0, float(c["siege_flash"]) - 0.5)
		c["under_siege"] = false

		# Blight spreads toxic biome slowly around Sporeborn cities!
		if race == Race.BLIGHT and rng.randf() < 0.35:
			var bx: int = cp.x + rng.randi_range(-int(c["radius"]) - 1, int(c["radius"]) + 1)
			var by: int = cp.y + rng.randi_range(-int(c["radius"]) - 1, int(c["radius"]) + 1)
			world.set_tile_blight(bx, by)

		# Population & tier growth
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
					_claim_disk(k["id"], cp.x, cp.y, int(c["radius"]))
					if new_tier >= 2:
						_log("Y%d: %s grew into a %s (%s)!" % [year, str(c["name"]), CITY_TIERS[new_tier], str(k["name"])], k["color"])
						sound_cue.emit("upgrade")
				# Spawn citizen or soldier into the living world!
				var role: String = "soldier" if rng.randf() < 0.45 else "citizen"
				_spawn_agent(k["id"], c["id"], race, role, world.tile_to_world(cp.x, cp.y) + Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0)), false)

		# Territory border expansion + autonomous building construction + roads/bridges!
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
						world.owner_grid[idx] = k["id"]
						border_dirty = true
					# Build a new Pixel-Deck building if kingdom has wood!
					if float(k["wood"]) >= 16.0 and rng.randf() < 0.42:
						var too_packed: bool = false
						for b: Dictionary in buildings:
							if Vector2(b["tile"]).distance_to(Vector2(tx, ty)) < 3.5:
								too_packed = true
								break
						if not too_packed:
							k["wood"] = float(k["wood"]) - 14.0
							_place_city_building(c, Vector2i(tx, ty), false)
							# Pave a road/bridge back toward city center!
							_pave_road_line(cp, Vector2i(tx, ty))
				elif world.get_biome(tx, ty) == RealmWorldGen.Biome.RIVER and rng.randf() < 0.35:
					# Autonomously build bridges across rivers!
					world.set_tile_road(tx, ty, 2)

		# Autonomous Settler: found a new mini-city when strong & affluent!
		if cities.size() < MAX_CITIES and int(c["pop"]) >= 26 and float(k["wood"]) >= 45.0 and rng.randf() < 0.14:
			var sc: Vector2i = _find_new_city_site(cp)
			if sc.x >= 0:
				k["wood"] = float(k["wood"]) - 40.0
				var nc: Dictionary = _create_city(k["id"], sc, false)
				_pave_road_line(cp, sc)
				_log("Y%d: %s founded a new settlement: %s!" % [year, str(k["name"]), str(nc["name"])], k["color"])
				sound_cue.emit("build")


func _find_new_city_site(origin: Vector2i) -> Vector2i:
	for _i in range(40):
		var ang: float = rng.randf() * TAU
		var d: float = rng.randf_range(13.0, 26.0)
		var x: int = clampi(int(round(float(origin.x) + cos(ang) * d)), 8, RealmWorldGen.MAP_SIZE - 9)
		var y: int = clampi(int(round(float(origin.y) + sin(ang) * d)), 8, RealmWorldGen.MAP_SIZE - 9)
		if not world.is_land(x, y) or world.get_biome(x, y) == RealmWorldGen.Biome.MOUNTAIN:
			continue
		var clear: bool = true
		for ec: Dictionary in cities:
			if Vector2(ec["tile"]).distance_to(Vector2(x, y)) < 12.0:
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
			world.set_tile_road(x, y, 2) # Bridge!
		elif world.road_grid[y * RealmWorldGen.MAP_SIZE + x] == 0:
			world.set_tile_road(x, y, 1) # Road!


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
		1: # Civil War / Rebellion!
			if kingdoms.size() < MAX_KINGDOMS and cities.size() >= 6:
				for c: Dictionary in cities:
					if not bool(c["is_capital"]) and rng.randf() < 0.45:
						var old_k: Dictionary = get_kingdom(int(c["kingdom_id"]))
						if old_k.is_empty():
							continue
						var rebel_col := Color(rng.randf_range(0.35, 1.0), rng.randf_range(0.35, 1.0), rng.randf_range(0.35, 1.0))
						var rk: Dictionary = _create_kingdom("Free " + str(c["name"]), int(old_k["race"]), rebel_col)
						c["kingdom_id"] = rk["id"]
						c["is_capital"] = true
						rk["capital_id"] = c["id"]
						_claim_rebel_territory(c, old_k["id"], rk["id"])
						set_relation(rk["id"], old_k["id"], Relation.WAR)
						_log("Y%d: REBELLION! %s seceded from %s!" % [year, str(c["name"]), str(old_k["name"])], Color(1.0, 0.56, 0.22))
						sound_cue.emit("alert")
						break
		2: # Apex Alpha Invasion!
			var bl: Vector2i = Vector2i(rng.randi_range(20, RealmWorldGen.MAP_SIZE - 21), rng.randi_range(20, RealmWorldGen.MAP_SIZE - 21))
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
				_spawn_agent(hk["id"], hc["id"], int(hk["race"]), "hero", world.tile_to_world(cp.x, cp.y), true)
				_log("Y%d: A legendary Champion rose in %s!" % [year, str(hk["name"])], Color(1.0, 0.92, 0.50))
				sound_cue.emit("upgrade")
		4: # Blight Outbreak / Meteor Ruin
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
				if world.owner_grid[idx] == old_kid and dx * dx + dy * dy <= rad * rad:
					world.owner_grid[idx] = new_kid
	for b: Dictionary in buildings:
		if int(b["city_id"]) == int(c["id"]):
			b["kingdom_id"] = new_kid
	for a: Dictionary in agents:
		if int(a["city_id"]) == int(c["id"]):
			a["kingdom_id"] = new_kid
	border_dirty = true


func _tick_agents(dt: float) -> void:
	var dead_indices: Array[int] = []
	var agent_count: int = agents.size()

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
		var combat_target_pos: Vector2 = Vector2(-1, -1)
		var combat_target_idx: int = -1

		# Soldiers & Heroes scan nearest hostile agent within aggro range
		if role == "soldier" or role == "hero":
			var best_d2: float = 78.0 * 78.0
			for j in range(agent_count):
				if j == i:
					continue
				var other: Dictionary = agents[j]
				if float(other["hp"]) <= 0.0:
					continue
				var okid: int = int(other["kingdom_id"])
				var hostile: bool = false
				if okid == -1 and str(other["role"]) == "wildlife" and role == "hero":
					hostile = false
				elif my_kid != okid and okid >= 0 and my_kid >= 0:
					hostile = (get_relation(my_kid, okid) == Relation.WAR)
				elif my_kid >= 0 and int(a["race"]) != Race.BLIGHT and str(other["species"]) == "apex_alpha":
					hostile = true
				if hostile:
					var d2: float = pos.distance_squared_to(other["pos"])
					if d2 < best_d2:
						best_d2 = d2
						combat_target_pos = other["pos"]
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
					if projectiles.size() < MAX_PROJECTILES and (str(a["species"]) == "acid_spitter" or str(a["species"]) == "cultist4" or bool(a["is_hero"])):
						projectiles.append({
							"pos": pos,
							"vel": (combat_target_pos - pos).normalized() * 140.0,
							"life": 0.25,
							"color": Color(0.55, 1.0, 0.22) if int(a["race"]) == Race.BLIGHT else Color(1.0, 0.85, 0.35),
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
			# Autonomous AI brain (zero restrictions — roam, patrol, march to enemy cities, siege!)
			a["think_timer"] = float(a["think_timer"]) - dt
			if float(a["think_timer"]) <= 0.0:
				a["think_timer"] = rng.randf_range(1.6, 3.8)
				if role == "wildlife":
					a["target"] = pos + Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-42.0, 42.0))
				elif (role == "soldier" or role == "hero") and rng.randf() < 0.52:
					var enemy_city: Dictionary = _find_nearest_enemy_city(my_kid, pos)
					if not enemy_city.is_empty():
						var ect: Vector2i = enemy_city["tile"]
						a["target"] = world.tile_to_world(ect.x, ect.y)
						# Attack enemy city if close!
						if pos.distance_to(a["target"]) < 26.0:
							_siege_city(enemy_city, my_kid, float(a["dmg"]) * 1.4)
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

		# Move smoothly (respects water unless bridge or flying swarm!)
		var target: Vector2 = a["target"]
		var diff: Vector2 = target - pos
		if diff.length_squared() > 9.0:
			var dir: Vector2 = diff.normalized()
			var nxt: Vector2 = pos + dir * float(a["speed"]) * dt
			var nt: Vector2i = world.world_to_tile(nxt)
			var can_fly: bool = (str(a["species"]) == "swarm")
			if can_fly or world.is_walkable(nt.x, nt.y):
				a["pos"] = nxt
				a["facing"] = dir
			else:
				a["target"] = pos + Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-24.0, 24.0))

	# Remove dead agents cleanly (reverse order)
	for di in range(dead_indices.size() - 1, -1, -1):
		agents.remove_at(dead_indices[di])


func _siege_city(c: Dictionary, attacker_kid: int, dmg: float) -> void:
	c["under_siege"] = true
	c["siege_flash"] = 1.0
	c["hp"] = float(c["hp"]) - dmg
	if float(c["hp"]) <= 0.0:
		var old_kid: int = int(c["kingdom_id"])
		var old_k: Dictionary = get_kingdom(old_kid)
		var atk_k: Dictionary = get_kingdom(attacker_kid)
		if atk_k.is_empty():
			c["hp"] = 50.0
			return
		c["kingdom_id"] = attacker_kid
		c["hp"] = float(c["max_hp"]) * 0.55
		c["is_capital"] = false
		atk_k["wars_won"] = int(atk_k["wars_won"]) + 1
		_claim_rebel_territory(c, old_kid, attacker_kid)
		_log("Y%d: SIEGE! %s captured %s from %s!" % [year, str(atk_k["name"]), str(c["name"]), str(old_k.get("name", "?"))], atk_k["color"])
		world_event_fx.emit("siege", world.tile_to_world(int((c["tile"] as Vector2i).x), int((c["tile"] as Vector2i).y)), atk_k["color"])
		sound_cue.emit("hit")
		# Check if old kingdom fell!
		var has_city: bool = false
		for oc: Dictionary in cities:
			if int(oc["kingdom_id"]) == old_kid:
				has_city = true
				break
		if not has_city and not old_k.is_empty():
			old_k["alive"] = false
			_log("Y%d: THE FALL OF %s — an empire has vanished." % [year, str(old_k["name"])], Color(0.95, 0.25, 0.35))
			sound_cue.emit("gameover")


func _tick_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var pr: Dictionary = projectiles[i]
		pr["pos"] = (pr["pos"] as Vector2) + (pr["vel"] as Vector2) * dt
		pr["life"] = float(pr["life"]) - dt
		if float(pr["life"]) <= 0.0:
			projectiles.remove_at(i)


func _rebuild_border_image() -> void:
	border_dirty = false
	var sz: int = RealmWorldGen.MAP_SIZE
	for y in range(sz):
		for x in range(sz):
			var kid: int = world.owner_grid[y * sz + x]
			if kid < 0:
				border_image.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var k: Dictionary = get_kingdom(kid)
			if k.is_empty():
				border_image.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col: Color = k["color"]
			var is_edge: bool = (
				(x == 0 or world.owner_grid[y * sz + x - 1] != kid)
				or (x == sz - 1 or world.owner_grid[y * sz + x + 1] != kid)
				or (y == 0 or world.owner_grid[(y - 1) * sz + x] != kid)
				or (y == sz - 1 or world.owner_grid[(y + 1) * sz + x] != kid)
			)
			border_image.set_pixel(x, y, Color(col.r, col.g, col.b, 0.88 if is_edge else 0.24))
	border_version += 1


# --- Helpers ---

func get_kingdom(kid: int) -> Dictionary:
	for k: Dictionary in kingdoms:
		if int(k["id"]) == kid:
			return k
	return {}


func get_city(cid: int) -> Dictionary:
	for c: Dictionary in cities:
		if int(c["id"]) == cid:
			return c
	return {}


func _find_kingdom_capital(kid: int) -> Dictionary:
	for c: Dictionary in cities:
		if int(c["kingdom_id"]) == kid:
			return c
	return {}


func _find_blight_kingdom_id() -> int:
	for k: Dictionary in kingdoms:
		if int(k["race"]) == Race.BLIGHT and bool(k["alive"]):
			return int(k["id"])
	return -1


func _find_nearest_enemy_city(my_kid: int, pos: Vector2) -> Dictionary:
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
	var key: String = "%d_%d" % [mini(a, b), maxi(a, b)]
	return int(relations.get(key, Relation.NEUTRAL))


func set_relation(a: int, b: int, rel: int) -> void:
	var key: String = "%d_%d" % [mini(a, b), maxi(a, b)]
	relations[key] = rel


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
