class_name SpawnSystem
extends RefCounted

const NORMAL_POOL: Array[String] = ["boar", "jaguar", "viper", "swarm"]
const MUTATED_POOL: Array[String] = ["spore_boar", "stalker_jaguar", "acid_spitter", "armored_ape"]

var wave_queue: Array[Dictionary] = []
var spawn_timer: float = 0.0
var wave_active: bool = false
var wave_planned_day: int = -1
var total_planned: int = 0
var total_spawned: int = 0
var is_boss_night: bool = false
var boss_spawned: bool = false
var last_mutation_chance: float = 0.18

var _next_enemy_id: int = 1


func reset() -> void:
	wave_queue.clear()
	spawn_timer = 0.0
	wave_active = false
	wave_planned_day = -1
	total_planned = 0
	total_spawned = 0
	is_boss_night = false
	boss_spawned = false
	last_mutation_chance = GameConstants.mutation_chance(1, GameConstants.Weather.CLEAR)
	_next_enemy_id = 1


func plan_night_wave(day_number: int, weather: int, rng: RandomNumberGenerator, defense_score: float = 0.0) -> void:
	wave_queue.clear()
	spawn_timer = 0.5
	wave_active = true
	wave_planned_day = day_number
	total_spawned = 0
	boss_spawned = false
	is_boss_night = (day_number % 7 == 0)

	last_mutation_chance = GameConstants.mutation_chance(day_number, weather)

	var base_packs: int = 2 + int(floor(float(day_number) * 0.65))
	if weather == GameConstants.Weather.RAIN:
		base_packs += 1
	elif weather == GameConstants.Weather.MONSOON:
		base_packs += 2
	# Adaptive director: stronger forts face tenser waves (always fair on Night 1)
	if day_number >= 2 and defense_score > 0.0:
		var bonus_packs: int = clampi(int(floor(defense_score / 40.0)), 0, 4)
		base_packs += bonus_packs
	base_packs = clampi(base_packs, 2, 14)

	var t_cursor: float = 0.8
	var pack_spacing: float = clampf(40.0 / float(base_packs + 1), 2.5, 8.0)

	for p in range(base_packs):
		var roll_mut: float = rng.randf()
		var species_id: String = ""
		if roll_mut < last_mutation_chance:
			species_id = MUTATED_POOL[rng.randi_range(0, MUTATED_POOL.size() - 1)]
			wave_queue.append({
				"species_id": species_id,
				"delay": t_cursor,
				"pack_group": p,
				"spawned": false,
			})
			# High days can accompany mutated bruiser with a scout
			if day_number >= 4 and rng.randf() < 0.35:
				wave_queue.append({
					"species_id": "jaguar",
					"delay": t_cursor + 0.6,
					"pack_group": p,
					"spawned": false,
				})
		else:
			species_id = NORMAL_POOL[rng.randi_range(0, NORMAL_POOL.size() - 1)]
			if species_id == "swarm":
				var pack_size: int = rng.randi_range(4, 6)
				for s in range(pack_size):
					wave_queue.append({
						"species_id": "swarm",
						"delay": t_cursor + float(s) * 0.25,
						"pack_group": p,
						"spawned": false,
					})
			else:
				var count: int = 1
				if species_id == "boar" and day_number >= 3:
					count = 2
				for c in range(count):
					wave_queue.append({
						"species_id": species_id,
						"delay": t_cursor + float(c) * 0.5,
						"pack_group": p,
						"spawned": false,
					})
		t_cursor += pack_spacing + rng.randf_range(-0.6, 0.9)

	# Boss night: every 7th night spawns apex_alpha mid-early in the night
	if is_boss_night:
		wave_queue.append({
			"species_id": "apex_alpha",
			"delay": clampf(10.0, 4.0, 14.0),
			"pack_group": 999,
			"spawned": false,
		})

	wave_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["delay"]) < float(b["delay"])
	)
	total_planned = wave_queue.size()


func tick(
	dt: float,
	phase: int,
	day_number: int,
	weather: int,
	grid: JungleGridMap,
	time_light: TimeLightSystem,
	pool: EntityPool,
	rng: RandomNumberGenerator,
	defense_score: float = 0.0
) -> Array[Dictionary]:
	var events: Array[Dictionary] = []

	# Pre-plan during dusk so HUD/telegraphs show accurate wave details.
	if phase == GameConstants.DayPhase.DUSK and wave_planned_day != day_number:
		plan_night_wave(day_number, weather, rng, defense_score)
		events.append({
			"type": "wave_planned",
			"day_number": day_number,
			"count": total_planned,
			"boss": is_boss_night,
			"mutation_chance": last_mutation_chance,
		})
		return events

	if phase != GameConstants.DayPhase.NIGHT:
		if phase == GameConstants.DayPhase.DAY and wave_active:
			wave_active = false
		return events

	# Ensure wave exists if game loaded straight into NIGHT.
	if wave_planned_day != day_number:
		plan_night_wave(day_number, weather, rng, defense_score)

	if not wave_active:
		return events

	spawn_timer += dt
	var day_scale: float = 1.0 + maxf(0.0, float(day_number - 1)) * 0.06
	if weather == GameConstants.Weather.MONSOON:
		day_scale *= 1.08

	for entry in wave_queue:
		if bool(entry.get("spawned", false)):
			continue
		if spawn_timer < float(entry.get("delay", 0.0)):
			continue

		var enemy: JungleEnemy = pool.acquire_enemy()
		if enemy == null:
			# Pool capped; retry next tick once a slot frees up.
			break

		var species_id: String = str(entry["species_id"])
		var spawn_tile: Vector2i = _pick_perimeter_spawn_tile(grid, time_light, rng)
		var eid: int = _next_enemy_id
		_next_enemy_id += 1
		enemy.init_from_species(eid, species_id, spawn_tile, day_scale)
		entry["spawned"] = true
		total_spawned += 1
		if species_id == "apex_alpha":
			boss_spawned = true

		events.append({
			"type": "enemy_spawned",
			"enemy_id": eid,
			"species_id": species_id,
			"tile": spawn_tile,
			"is_boss": species_id == "apex_alpha",
			"is_mutated": enemy.is_mutated,
		})

	if total_spawned >= total_planned and total_planned > 0:
		wave_active = false

	return events


func _pick_perimeter_spawn_tile(
	grid: JungleGridMap,
	time_light: TimeLightSystem,
	rng: RandomNumberGenerator
) -> Vector2i:
	var dark_candidates: Array[Vector2i] = []
	var fallback_candidates: Array[Vector2i] = []
	var max_idx: int = GameConstants.GRID_SIZE - 1

	for i in range(48):
		var edge: int = rng.randi_range(0, 3)
		var x: int = 0
		var y: int = 0
		match edge:
			0:
				x = rng.randi_range(1, max_idx - 1)
				y = rng.randi_range(0, 2)
			1:
				x = rng.randi_range(1, max_idx - 1)
				y = rng.randi_range(max_idx - 2, max_idx)
			2:
				x = rng.randi_range(0, 2)
				y = rng.randi_range(1, max_idx - 1)
			3:
				x = rng.randi_range(max_idx - 2, max_idx)
				y = rng.randi_range(1, max_idx - 1)

		var tile: Vector2i = Vector2i(x, y)
		if not grid.is_walkable(tile):
			continue
		var tt: int = grid.get_tile(tile)
		if tt == GameConstants.TileType.OVERGROWTH:
			if time_light.get_light_at(tile) == 0:
				dark_candidates.append(tile)
			else:
				fallback_candidates.append(tile)
		elif time_light.get_light_at(tile) == 0:
			fallback_candidates.append(tile)

	if not dark_candidates.is_empty():
		return dark_candidates[rng.randi_range(0, dark_candidates.size() - 1)]
	if not fallback_candidates.is_empty():
		return fallback_candidates[rng.randi_range(0, fallback_candidates.size() - 1)]
	return Vector2i(2, 2)


func get_wave_preview_text() -> String:
	if wave_queue.is_empty():
		return "Calm tonight"
	var counts: Dictionary = {}
	var mutant_count: int = 0
	var has_boss: bool = false
	for entry in wave_queue:
		var sp: String = str(entry.get("species_id", ""))
		counts[sp] = int(counts.get(sp, 0)) + 1
		if sp == "apex_alpha":
			has_boss = true
		elif MUTATED_POOL.has(sp):
			mutant_count += 1
	if has_boss:
		return "APEX ALPHA + %d Mutants!" % mutant_count
	var parts: Array[String] = []
	for sp_var in counts.keys():
		var sp_id: String = str(sp_var)
		var pretty: String = sp_id.replace("_", " ").capitalize()
		parts.append("%d %s" % [int(counts[sp_var]), pretty])
		if parts.size() >= 3:
			break
	if counts.size() > 3:
		parts.append("+%d more" % (counts.size() - 3))
	return " • ".join(parts)


func get_wave_summary() -> Dictionary:
	var counts: Dictionary = {}
	for entry in wave_queue:
		var sp: String = str(entry.get("species_id", ""))
		counts[sp] = int(counts.get(sp, 0)) + 1
	return {
		"day_number": wave_planned_day,
		"active": wave_active,
		"total_planned": total_planned,
		"total_spawned": total_spawned,
		"remaining": maxi(0, total_planned - total_spawned),
		"is_boss_night": is_boss_night,
		"boss_spawned": boss_spawned,
		"mutation_chance": last_mutation_chance,
		"species_counts": counts,
	}


func to_dict() -> Dictionary:
	return {
		"wave_queue": wave_queue.duplicate(true),
		"spawn_timer": spawn_timer,
		"wave_active": wave_active,
		"wave_planned_day": wave_planned_day,
		"total_planned": total_planned,
		"total_spawned": total_spawned,
		"is_boss_night": is_boss_night,
		"boss_spawned": boss_spawned,
		"last_mutation_chance": last_mutation_chance,
		"next_enemy_id": _next_enemy_id,
	}


func from_dict(d: Dictionary) -> void:
	wave_queue.clear()
	if d.has("wave_queue") and d["wave_queue"] is Array:
		for e in d["wave_queue"]:
			if e is Dictionary:
				wave_queue.append(e.duplicate(true))
	spawn_timer = float(d.get("spawn_timer", 0.0))
	wave_active = bool(d.get("wave_active", false))
	wave_planned_day = int(d.get("wave_planned_day", -1))
	total_planned = int(d.get("total_planned", wave_queue.size()))
	total_spawned = int(d.get("total_spawned", 0))
	is_boss_night = bool(d.get("is_boss_night", false))
	boss_spawned = bool(d.get("boss_spawned", false))
	last_mutation_chance = float(d.get("last_mutation_chance", 0.18))
	_next_enemy_id = maxi(1, int(d.get("next_enemy_id", 1)))
