class_name EconomySystem
extends RefCounted

const RESOURCE_KEYS: Array[String] = [
	"wood", "vines", "clay", "fish", "herbs", "water",
	"treated_wood", "charcoal", "salve", "ration",
	"chitin_plate", "glow_gland", "venom_sac", "spore_core", "ruin_tech",
]

const GEAR_KEYS: Array[String] = [
	"stone_axe", "ironwood_machete", "harvester_hook",
	"wood_spear", "fire_torch", "blowdart", "chitin_pike",
	"woven_shield", "chitin_vest",
	"brazier", "spike_trap", "quarantine_bed", "raft",
]

# Fallback recipe specs used only if GameConstants.RECIPES lacks an entry.
const FALLBACK_RECIPES: Dictionary = {
	"treated_wood": {"cost": {"wood": 4, "clay": 1}, "work": 8.0, "is_gear": false, "yield": 2},
	"charcoal": {"cost": {"wood": 3}, "work": 6.0, "is_gear": false, "yield": 2},
	"salve": {"cost": {"herbs": 2, "water": 1}, "work": 7.0, "is_gear": false, "yield": 1},
	"ration": {"cost": {"fish": 1, "herbs": 1}, "work": 6.0, "is_gear": false, "yield": 2},
	"stone_axe": {"cost": {"wood": 4, "clay": 2}, "work": 10.0, "is_gear": true, "yield": 1},
	"ironwood_machete": {"cost": {"wood": 6, "treated_wood": 3, "clay": 2}, "work": 14.0, "is_gear": true, "yield": 1},
	"harvester_hook": {"cost": {"wood": 4, "vines": 3, "chitin_plate": 1}, "work": 12.0, "is_gear": true, "yield": 1},
	"wood_spear": {"cost": {"wood": 5, "vines": 2}, "work": 9.0, "is_gear": true, "yield": 1},
	"fire_torch": {"cost": {"wood": 3, "charcoal": 1, "vines": 1}, "work": 6.0, "is_gear": true, "yield": 1},
	"blowdart": {"cost": {"wood": 4, "vines": 2, "venom_sac": 1}, "work": 12.0, "is_gear": true, "yield": 1},
	"chitin_pike": {"cost": {"treated_wood": 4, "chitin_plate": 2, "vines": 2}, "work": 16.0, "is_gear": true, "yield": 1},
	"woven_shield": {"cost": {"wood": 4, "vines": 4}, "work": 10.0, "is_gear": true, "yield": 1},
	"chitin_vest": {"cost": {"chitin_plate": 3, "vines": 3, "clay": 1}, "work": 18.0, "is_gear": true, "yield": 1},
	"brazier": {"cost": {"clay": 4, "charcoal": 2, "wood": 2}, "work": 12.0, "is_gear": true, "yield": 1},
	"spike_trap": {"cost": {"wood": 5, "vines": 2}, "work": 8.0, "is_gear": true, "yield": 1},
	"quarantine_bed": {"cost": {"treated_wood": 3, "vines": 4, "herbs": 2}, "work": 14.0, "is_gear": true, "yield": 1},
	"raft": {"cost": {"treated_wood": 6, "wood": 12, "vines": 8}, "work": 24.0, "is_gear": true, "yield": 1},
}

var inventory: Dictionary = {}
var gear: Dictionary = {}
var craft_queue: Array[Dictionary] = []

var _building_accum: Dictionary = {}
var _villager_accum: Dictionary = {}
var _refine_accum: float = 0.0
var _low_fuel_warned: Dictionary = {}


func _init() -> void:
	_ensure_keys()


func _ensure_keys() -> void:
	for k in RESOURCE_KEYS:
		if not inventory.has(k):
			inventory[k] = 0
	for g in GEAR_KEYS:
		if not gear.has(g):
			gear[g] = 0


func init_starter_resources() -> void:
	inventory.clear()
	gear.clear()
	craft_queue.clear()
	_building_accum.clear()
	_villager_accum.clear()
	_refine_accum = 0.0
	_low_fuel_warned.clear()
	_ensure_keys()

	inventory["wood"] = 45
	inventory["vines"] = 22
	inventory["clay"] = 14
	inventory["fish"] = 10
	inventory["herbs"] = 8
	inventory["water"] = 16
	inventory["treated_wood"] = 4
	inventory["charcoal"] = 6
	inventory["salve"] = 3
	inventory["ration"] = 8

	gear["stone_axe"] = 1
	gear["wood_spear"] = 2
	gear["fire_torch"] = 1


func add_resource(res_id: String, amount: int) -> void:
	if amount <= 0:
		return
	if gear.has(res_id) and not inventory.has(res_id):
		gear[res_id] = int(gear.get(res_id, 0)) + amount
		return
	inventory[res_id] = int(inventory.get(res_id, 0)) + amount


func consume_resource(res_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if gear.has(res_id) and not inventory.has(res_id):
		return consume_gear(res_id, amount)
	var cur: int = int(inventory.get(res_id, 0))
	if cur < amount:
		return false
	inventory[res_id] = cur - amount
	return true


func get_count(res_id: String) -> int:
	if inventory.has(res_id):
		return int(inventory[res_id])
	if gear.has(res_id):
		return int(gear[res_id])
	return 0


func add_gear(gear_id: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	gear[gear_id] = int(gear.get(gear_id, 0)) + amount


func consume_gear(gear_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return true
	var cur: int = int(gear.get(gear_id, 0))
	if cur < amount:
		return false
	gear[gear_id] = cur - amount
	return true


func get_gear_count(gear_id: String) -> int:
	return int(gear.get(gear_id, 0))


func has_raft() -> bool:
	return int(gear.get("raft", 0)) > 0


func has_cost(cost: Dictionary) -> bool:
	for key_var in cost.keys():
		var key: String = str(key_var)
		var needed: int = int(cost[key_var])
		if get_count(key) < needed:
			return false
	return true


func consume_cost(cost: Dictionary) -> bool:
	if not has_cost(cost):
		return false
	for key_var in cost.keys():
		var key: String = str(key_var)
		var needed: int = int(cost[key_var])
		consume_resource(key, needed)
	return true


func get_recipe(item_id: String) -> Dictionary:
	var cost: Dictionary = {}
	var work: float = 10.0
	var is_gear: bool = GEAR_KEYS.has(item_id)
	var yield_amt: int = 1

	if GameConstants.RECIPES.has(item_id):
		var raw: Dictionary = GameConstants.RECIPES[item_id]
		if raw.has("cost"):
			cost = raw["cost"].duplicate()
		elif raw.has("ingredients"):
			cost = raw["ingredients"].duplicate()
		if raw.has("work_seconds"):
			work = float(raw["work_seconds"])
		elif raw.has("work"):
			work = float(raw["work"])
		elif raw.has("work_needed"):
			work = float(raw["work_needed"])
		elif raw.has("craft_time"):
			work = float(raw["craft_time"])
		if raw.has("is_gear"):
			is_gear = bool(raw["is_gear"])
		if raw.has("output_amount"):
			yield_amt = int(raw["output_amount"])
		elif raw.has("yield"):
			yield_amt = int(raw["yield"])
		elif raw.has("amount"):
			yield_amt = int(raw["amount"])
		return {
			"cost": cost,
			"work": work,
			"is_gear": is_gear,
			"yield": maxi(1, yield_amt),
		}

	if FALLBACK_RECIPES.has(item_id):
		var fb: Dictionary = FALLBACK_RECIPES[item_id]
		return {
			"cost": fb["cost"].duplicate(),
			"work": float(fb["work"]),
			"is_gear": bool(fb["is_gear"]),
			"yield": int(fb["yield"]),
		}

	return {}


func queue_craft(item_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return false
	var recipe: Dictionary = get_recipe(item_id)
	if recipe.is_empty():
		return false
	var unit_cost: Dictionary = recipe["cost"]
	var total_cost: Dictionary = {}
	for k in unit_cost.keys():
		total_cost[k] = int(unit_cost[k]) * amount
	if not consume_cost(total_cost):
		return false
	craft_queue.append({
		"item_id": item_id,
		"amount": amount,
		"progress": 0.0,
		"work_needed": float(recipe["work"]) * float(amount),
		"worker_id": -1,
		"is_gear": bool(recipe["is_gear"]),
		"yield_per_unit": int(recipe["yield"]),
		"unit_cost": unit_cost.duplicate(),
	})
	return true


func cancel_craft(index: int) -> bool:
	if index < 0 or index >= craft_queue.size():
		return false
	var job: Dictionary = craft_queue[index]
	var amt: int = int(job.get("amount", 1))
	var unit_cost: Dictionary = job.get("unit_cost", {})
	for k in unit_cost.keys():
		add_resource(str(k), int(unit_cost[k]) * amt)
	craft_queue.remove_at(index)
	return true


func tick_production(
	dt: float,
	villagers: Array,
	buildings: Array,
	grid: JungleGridMap,
	weather: int,
	fuel_drain_mult: float = 1.0
) -> Array[Dictionary]:
	var events: Array[Dictionary] = []

	var weather_fuel_mult: float = 1.0
	if weather == GameConstants.Weather.RAIN:
		weather_fuel_mult = 1.2
	elif weather == GameConstants.Weather.MONSOON:
		weather_fuel_mult = 1.35
	weather_fuel_mult *= fuel_drain_mult

	var villager_by_id: Dictionary = {}
	var craft_power: float = 0.0
	var idle_gatherers: Array = []

	for v_var in villagers:
		if v_var == null or v_var.state == GameConstants.VillagerState.DEAD:
			continue
		villager_by_id[v_var.id] = v_var
		if v_var.active_role == GameConstants.Role.CRAFT and v_var.state != GameConstants.VillagerState.SLEEP and v_var.state != GameConstants.VillagerState.RETREAT:
			var intel: float = float(v_var.intelligence)
			craft_power += 1.0 + intel * 0.12
		elif v_var.active_role == GameConstants.Role.GATHER and v_var.assigned_building_id == -1 and v_var.state != GameConstants.VillagerState.SLEEP and v_var.state != GameConstants.VillagerState.RETREAT:
			idle_gatherers.append(v_var)

	var has_workshop: bool = false
	var has_kitchen: bool = false

	# 1. Fuel drain & building-based production
	for b_var in buildings:
		if b_var == null or not b_var.built:
			continue

		if b_var.type == GameConstants.BuildingType.WORKSHOP:
			has_workshop = true
		elif b_var.type == GameConstants.BuildingType.KITCHEN:
			has_kitchen = true

		# Fuel burn for light sources
		if b_var.light_radius > 0 and b_var.max_fuel > 0.0:
			var was_lit: bool = b_var.fuel > 0.0
			var base_burn: float = _get_fuel_burn_rate(b_var.type)
			if was_lit and base_burn > 0.0:
				var transitioned: bool = b_var.consume_fuel(base_burn * weather_fuel_mult * dt)
				if transitioned and b_var.fuel <= 0.0:
					b_var.fuel = 0.0
					events.append({
						"type": "fuel_transition",
						"building_id": b_var.id,
						"lit": false,
						"building_type": b_var.type,
					})
					_low_fuel_warned[b_var.id] = true
				elif b_var.fuel < b_var.max_fuel * 0.25 and not bool(_low_fuel_warned.get(b_var.id, false)):
					_low_fuel_warned[b_var.id] = true
					events.append({
						"type": "fuel_low",
						"building_id": b_var.id,
						"building_type": b_var.type,
						"fuel": b_var.fuel,
					})
				elif b_var.fuel >= b_var.max_fuel * 0.35:
					_low_fuel_warned[b_var.id] = false

		# Skip harvesting if no assigned workers
		if b_var.worker_ids.is_empty():
			continue

		var active_workers: float = 0.0
		var has_botanist: bool = false
		for wid in b_var.worker_ids:
			var w: JungleVillager = villager_by_id.get(wid, null)
			if w == null:
				continue
			if w.state == GameConstants.VillagerState.SLEEP or w.state == GameConstants.VillagerState.RETREAT or w.state == GameConstants.VillagerState.HEAL:
				continue
			var str_val: float = float(w.strength)
			var int_val: float = float(w.intelligence)
			var eff: float = 0.75 + (str_val + int_val) * 0.04
			if w.tool == "ironwood_machete" or w.tool == "harvester_hook":
				eff *= 1.25
			elif w.tool == "stone_axe":
				eff *= 1.12
			if w.needs_fever_debuff():
				eff *= 0.7
			active_workers += eff
			if w.has_trait(GameConstants.Trait.BOTANIST):
				has_botanist = true

		if active_workers <= 0.0:
			continue

		var haul_mult: float = grid.get_haul_multiplier(b_var.tile_pos)
		if haul_mult <= 0.0:
			haul_mult = 1.0

		if b_var.type == GameConstants.BuildingType.TIMBER_CAMP:
			var wood_adj: float = b_var.yield_mult if b_var.yield_mult > 1.0 else (1.35 if grid.is_adjacent_to_tile(b_var.tile_pos, GameConstants.TileType.IRONWOOD) else 1.0)
			var rate: float = 0.28 * active_workers * wood_adj * clampf(haul_mult, 0.8, 1.35)
			var acc_key: String = "%d_wood" % b_var.id
			var acc: float = float(_building_accum.get(acc_key, 0.0)) + rate * dt
			if acc >= 1.0:
				var gained: int = int(floor(acc))
				acc -= float(gained)
				add_resource("wood", gained)
				events.append({"type": "harvest", "resource": "wood", "amount": gained, "building_id": b_var.id})
			_building_accum[acc_key] = acc

			var vine_key: String = "%d_vines" % b_var.id
			var vacc: float = float(_building_accum.get(vine_key, 0.0)) + 0.08 * active_workers * dt
			if vacc >= 1.0:
				var vg: int = int(floor(vacc))
				vacc -= float(vg)
				add_resource("vines", vg)
				events.append({"type": "harvest", "resource": "vines", "amount": vg, "building_id": b_var.id})
			_building_accum[vine_key] = vacc

		elif b_var.type == GameConstants.BuildingType.STILL:
			var water_adj: float = b_var.speed_mult if b_var.speed_mult > 1.0 else (1.40 if grid.is_adjacent_to_tile(b_var.tile_pos, GameConstants.TileType.RIVER) else 1.0)
			var weather_water: float = 1.25 if weather != GameConstants.Weather.CLEAR else 1.0
			var rate_w: float = 0.25 * active_workers * water_adj * weather_water
			var w_key: String = "%d_water" % b_var.id
			var wacc: float = float(_building_accum.get(w_key, 0.0)) + rate_w * dt
			if wacc >= 1.0:
				var wg: int = int(floor(wacc))
				wacc -= float(wg)
				add_resource("water", wg)
				events.append({"type": "harvest", "resource": "water", "amount": wg, "building_id": b_var.id})
			_building_accum[w_key] = wacc

		elif b_var.type == GameConstants.BuildingType.KITCHEN:
			var k_key: String = "%d_ration" % b_var.id
			var kacc: float = float(_building_accum.get(k_key, 0.0)) + 0.14 * active_workers * dt
			if kacc >= 1.0 and get_count("fish") >= 1 and get_count("water") >= 1:
				kacc -= 1.0
				consume_resource("fish", 1)
				consume_resource("water", 1)
				var yield_rat: int = 2
				if has_botanist:
					yield_rat = 3
				add_resource("ration", yield_rat)
				events.append({"type": "refine_complete", "resource": "ration", "amount": yield_rat, "building_id": b_var.id})
			_building_accum[k_key] = minf(kacc, 1.5)

	# 2. Free-roaming gatherers harvest nearby terrain tiles (fish/herbs/clay/wood/vines)
	for g_var in idle_gatherers:
		var gv: JungleVillager = g_var
		var t: int = grid.get_tile(gv.tile_pos)
		var res_id: String = "vines"
		var base_rate: float = 0.14
		if grid.is_adjacent_to_tile(gv.tile_pos, GameConstants.TileType.RIVER) or t == GameConstants.TileType.RIVER:
			res_id = "fish"
			base_rate = 0.16
		elif t == GameConstants.TileType.RUIN:
			res_id = "clay"
			base_rate = 0.15
		elif t == GameConstants.TileType.IRONWOOD:
			res_id = "wood"
			base_rate = 0.22
		elif t == GameConstants.TileType.CLEARING:
			res_id = "herbs"
			base_rate = 0.12
		elif t == GameConstants.TileType.OVERGROWTH:
			res_id = "wood" if (gv.id % 2 == 0) else "vines"
			base_rate = 0.16

		if gv.tool == "stone_axe" and res_id == "wood":
			base_rate *= 1.15
		elif gv.tool == "ironwood_machete" and (res_id == "wood" or res_id == "vines"):
			base_rate *= 1.30
		elif gv.tool == "harvester_hook" and (res_id == "herbs" or res_id == "vines"):
			base_rate *= 1.35

		if gv.has_trait(GameConstants.Trait.BOTANIST) and (res_id == "herbs" or res_id == "salve"):
			base_rate *= 1.25

		if gv.needs_fever_debuff():
			base_rate *= 0.70

		var v_key: String = "%d_%s" % [gv.id, res_id]
		var vacc2: float = float(_villager_accum.get(v_key, 0.0)) + base_rate * dt
		if vacc2 >= 1.0:
			var amount_g: int = int(floor(vacc2))
			vacc2 -= float(amount_g)
			add_resource(res_id, amount_g)
			events.append({"type": "harvest", "resource": res_id, "amount": amount_g, "villager_id": gv.id})
		_villager_accum[v_key] = vacc2

	# 3. Gentle automatic campfire refining when no dedicated kitchen exists
	if not has_kitchen:
		_refine_accum += dt
		if _refine_accum >= 18.0:
			_refine_accum = 0.0
			if get_count("fish") >= 1 and get_count("herbs") >= 1:
				consume_resource("fish", 1)
				consume_resource("herbs", 1)
				add_resource("ration", 2)
				events.append({"type": "refine_complete", "resource": "ration", "amount": 2})

	# 4. Crafting queue progression
	if not craft_queue.is_empty():
		var eff_craft: float = craft_power
		if has_workshop:
			eff_craft = maxf(eff_craft * 1.45, 0.85)
		else:
			eff_craft = maxf(eff_craft, 0.35) # Campfire fallback crafting

		var job: Dictionary = craft_queue[0]
		job["progress"] = float(job.get("progress", 0.0)) + eff_craft * dt
		if float(job["progress"]) >= float(job.get("work_needed", 10.0)):
			var item_id: String = str(job["item_id"])
			var amt: int = int(job.get("amount", 1))
			var ypu: int = int(job.get("yield_per_unit", 1))
			var total_yield: int = amt * ypu
			if bool(job.get("is_gear", false)):
				add_gear(item_id, total_yield)
			else:
				# Botanist bonus on salve crafting
				if item_id == "salve" and _any_craft_botanist(villagers):
					total_yield += maxi(1, int(floor(float(total_yield) * 0.25)))
				add_resource(item_id, total_yield)
			craft_queue.pop_front()
			events.append({
				"type": "craft_complete",
				"item_id": item_id,
				"amount": total_yield,
				"is_gear": bool(job.get("is_gear", false)),
			})

	return events


func _any_craft_botanist(villagers: Array) -> bool:
	for v_var in villagers:
		if v_var == null or v_var.state == GameConstants.VillagerState.DEAD:
			continue
		if v_var.active_role == GameConstants.Role.CRAFT and v_var.has_trait(GameConstants.Trait.BOTANIST):
			return true
	return false


func _get_fuel_burn_rate(b_type: int) -> float:
	if GameConstants.BUILDING_DEFS.has(b_type):
		var def: Dictionary = GameConstants.BUILDING_DEFS[b_type]
		if def.has("fuel_burn"):
			return float(def["fuel_burn"])
	match b_type:
		GameConstants.BuildingType.CAMPFIRE:
			return 0.38
		GameConstants.BuildingType.BRAZIER:
			return 0.28
		GameConstants.BuildingType.WATCHTOWER:
			return 0.16
	return 0.0


func to_dict() -> Dictionary:
	return {
		"inventory": inventory.duplicate(true),
		"gear": gear.duplicate(true),
		"craft_queue": craft_queue.duplicate(true),
	}


func from_dict(d: Dictionary) -> void:
	inventory.clear()
	gear.clear()
	craft_queue.clear()
	_building_accum.clear()
	_villager_accum.clear()
	_low_fuel_warned.clear()

	if d.has("inventory") and d["inventory"] is Dictionary:
		for k in d["inventory"].keys():
			inventory[str(k)] = int(d["inventory"][k])
	if d.has("gear") and d["gear"] is Dictionary:
		for g in d["gear"].keys():
			gear[str(g)] = int(d["gear"][g])
	if d.has("craft_queue") and d["craft_queue"] is Array:
		for item in d["craft_queue"]:
			if item is Dictionary:
				craft_queue.append(item.duplicate(true))
	_ensure_keys()
