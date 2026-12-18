class_name JungleBuilding
extends RefCounted

## Data and tactical logic for a placed camp building, including worker slots,
## fuel burn, quarantine occupancy, combat cooldowns, and adjacency bonuses.

var id: int = 0
var type: int = GameConstants.BuildingType.CAMPFIRE
var tile_pos: Vector2i = Vector2i.ZERO
var hp: float = 100.0
var max_hp: float = 100.0
var level: int = 1
var built: bool = false
var build_progress: float = 0.0

var worker_ids: Array[int] = []
var max_workers: int = 0

var fuel: float = 0.0
var max_fuel: float = 100.0
var light_radius: int = 0

var linked_id: int = -1
var quarantine_patient_ids: Array[int] = []
var max_patients: int = 0
var cooldown: float = 0.0

# Computed adjacency modifiers (updated via apply_adjacency_bonuses)
var yield_mult: float = 1.0
var speed_mult: float = 1.0
var range_mult: float = 1.0
var crit_bonus: float = 0.0
var adjacency_active: bool = false
var adjacency_bonus_label: String = ""


func _init(
	p_id: int = 0,
	p_type: int = GameConstants.BuildingType.CAMPFIRE,
	p_tile_pos: Vector2i = Vector2i.ZERO,
	p_built: bool = false
) -> void:
	id = p_id
	type = p_type
	tile_pos = p_tile_pos
	built = p_built
	build_progress = 1.0 if p_built else 0.0
	_load_defaults_from_type(p_type)


func _load_defaults_from_type(p_type: int) -> void:
	var def: Dictionary = GameConstants.BUILDING_DEFS.get(p_type, {})
	max_hp = float(def.get("hp", _fallback_hp(p_type)))
	hp = max_hp
	max_workers = int(def.get("max_workers", _fallback_workers(p_type)))
	light_radius = int(def.get("light_radius", _fallback_light(p_type)))

	var def_max_fuel: float = float(def.get("max_fuel", 100.0 if light_radius > 0 else 0.0))
	max_fuel = def_max_fuel
	if light_radius > 0 and max_fuel > 0.0:
		fuel = max_fuel if built else max_fuel * 0.5
	else:
		fuel = 0.0

	max_patients = 2 if p_type == GameConstants.BuildingType.QUARANTINE_BED else 0


static func _fallback_hp(p_type: int) -> float:
	match p_type:
		GameConstants.BuildingType.CAMPFIRE:
			return 220.0
		GameConstants.BuildingType.WALL:
			return 180.0
		GameConstants.BuildingType.WATCHTOWER:
			return 160.0
		GameConstants.BuildingType.HUT:
			return 120.0
		GameConstants.BuildingType.WORKSHOP, GameConstants.BuildingType.KITCHEN:
			return 130.0
		GameConstants.BuildingType.DOCK:
			return 140.0
		GameConstants.BuildingType.BRAZIER:
			return 75.0
		GameConstants.BuildingType.SPIKE_TRAP:
			return 60.0
		_:
			return 100.0


static func _fallback_workers(p_type: int) -> int:
	match p_type:
		GameConstants.BuildingType.TIMBER_CAMP:
			return 2
		GameConstants.BuildingType.STILL:
			return 1
		GameConstants.BuildingType.WATCHTOWER:
			return 2
		GameConstants.BuildingType.WORKSHOP:
			return 2
		GameConstants.BuildingType.KITCHEN:
			return 1
		GameConstants.BuildingType.QUARANTINE_BED:
			return 1
		GameConstants.BuildingType.DOCK:
			return 1
		_:
			return 0


static func _fallback_light(p_type: int) -> int:
	match p_type:
		GameConstants.BuildingType.CAMPFIRE:
			return 6
		GameConstants.BuildingType.BRAZIER:
			return 4
		GameConstants.BuildingType.WATCHTOWER:
			return 3
		_:
			return 0


func apply_adjacency_bonuses(grid: JungleGridMap) -> void:
	yield_mult = 1.0
	speed_mult = 1.0
	range_mult = 1.0
	crit_bonus = 0.0
	adjacency_active = false
	adjacency_bonus_label = ""

	if grid != null:
		match type:
			GameConstants.BuildingType.TIMBER_CAMP:
				if grid.is_adjacent_to_tile(tile_pos, GameConstants.TileType.IRONWOOD, false):
					yield_mult = 1.35
					adjacency_active = true
					adjacency_bonus_label = "+35% Wood"
			GameConstants.BuildingType.STILL:
				if grid.is_adjacent_to_tile(tile_pos, GameConstants.TileType.RIVER, false):
					speed_mult = 1.40
					adjacency_active = true
					adjacency_bonus_label = "+40% Water"
			GameConstants.BuildingType.WATCHTOWER:
				if grid.is_chokepoint(tile_pos):
					range_mult = 1.25
					crit_bonus = 0.15
					adjacency_active = true
					adjacency_bonus_label = "+25% Rng / +15% Crit"

	# Preserve upgrade level bonuses across adjacency recalculations
	var extra_levels: int = maxi(0, level - 1)
	if extra_levels > 0:
		yield_mult += 0.25 * float(extra_levels)
		speed_mult += 0.25 * float(extra_levels)
		range_mult += 0.15 * float(extra_levels)
		crit_bonus += 0.08 * float(extra_levels)


func get_upgrade_cost() -> Dictionary:
	if level >= 3:
		return {}
	if level == 1:
		match type:
			GameConstants.BuildingType.WALL, GameConstants.BuildingType.SPIKE_TRAP:
				return {"wood": 6, "treated_wood": 1}
			GameConstants.BuildingType.BRAZIER:
				return {"wood": 5, "clay": 3, "charcoal": 1}
			_:
				return {"wood": 8, "treated_wood": 2}
	# level == 2 -> 3
	match type:
		GameConstants.BuildingType.WALL, GameConstants.BuildingType.SPIKE_TRAP:
			return {"treated_wood": 4, "chitin_plate": 1, "clay": 2}
		_:
			return {"treated_wood": 5, "chitin_plate": 2, "clay": 3}


func upgrade(grid: JungleGridMap) -> bool:
	if level >= 3:
		return false
	level += 1
	max_hp = roundf(max_hp * 1.35)
	hp = max_hp
	if uses_fuel():
		max_fuel = roundf(max_fuel * 1.25)
		fuel = max_fuel
		light_radius += 1
	apply_adjacency_bonuses(grid)
	return true


func has_worker_slot() -> bool:
	return worker_ids.size() < max_workers


func assign_worker(villager_id: int) -> bool:
	if worker_ids.has(villager_id):
		return true
	if not has_worker_slot():
		return false
	worker_ids.append(villager_id)
	return true


func remove_worker(villager_id: int) -> bool:
	var idx: int = worker_ids.find(villager_id)
	if idx < 0:
		return false
	worker_ids.remove_at(idx)
	return true


func has_quarantine_slot() -> bool:
	return max_patients > 0 and quarantine_patient_ids.size() < max_patients


func assign_patient(villager_id: int) -> bool:
	if quarantine_patient_ids.has(villager_id):
		return true
	if not has_quarantine_slot():
		return false
	quarantine_patient_ids.append(villager_id)
	return true


func remove_patient(villager_id: int) -> bool:
	var idx: int = quarantine_patient_ids.find(villager_id)
	if idx < 0:
		return false
	quarantine_patient_ids.remove_at(idx)
	return true


func uses_fuel() -> bool:
	return light_radius > 0 and max_fuel > 0.0


func is_lit() -> bool:
	if not built or light_radius <= 0:
		return false
	if uses_fuel():
		return fuel > 0.0
	return true


func get_effective_light_radius() -> int:
	if not is_lit():
		return 0
	return light_radius


func get_fuel_ratio() -> float:
	if max_fuel <= 0.0:
		return 0.0
	return clampf(fuel / max_fuel, 0.0, 1.0)


func consume_fuel(amount: float) -> bool:
	## Returns true if fuel crossed from lit (> 0) to empty (<= 0) so the
	## caller can mark TimeLightSystem.light_dirty = true.
	if not uses_fuel() or amount <= 0.0:
		return false
	var was_lit: bool = fuel > 0.0
	fuel = clampf(fuel - amount, 0.0, max_fuel)
	return was_lit and fuel <= 0.0


func add_fuel(amount: float) -> bool:
	## Returns true if fuel crossed from empty (<= 0) to lit (> 0) so the
	## caller can mark TimeLightSystem.light_dirty = true.
	if not uses_fuel() or amount <= 0.0:
		return false
	var was_empty: bool = fuel <= 0.0
	fuel = clampf(fuel + amount, 0.0, max_fuel)
	return was_empty and fuel > 0.0


func advance_build(amount: float) -> bool:
	if built:
		return false
	build_progress = clampf(build_progress + amount, 0.0, 1.0)
	if build_progress >= 1.0:
		built = true
		if uses_fuel() and fuel <= 0.0:
			fuel = max_fuel * 0.6
		return true
	return false


func get_hp_ratio() -> float:
	if max_hp <= 0.0:
		return 0.0
	return clampf(hp / max_hp, 0.0, 1.0)


func take_damage(amount: float) -> bool:
	## Returns true if building was destroyed (hp <= 0).
	if amount <= 0.0:
		return hp <= 0.0
	hp = maxf(hp - amount, 0.0)
	return hp <= 0.0


func repair(amount: float) -> void:
	if amount <= 0.0:
		return
	hp = minf(hp + amount, max_hp)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"type": type,
		"tile_pos": [tile_pos.x, tile_pos.y],
		"hp": hp,
		"max_hp": max_hp,
		"level": level,
		"built": built,
		"build_progress": build_progress,
		"worker_ids": worker_ids.duplicate(),
		"max_workers": max_workers,
		"fuel": fuel,
		"max_fuel": max_fuel,
		"light_radius": light_radius,
		"linked_id": linked_id,
		"quarantine_patient_ids": quarantine_patient_ids.duplicate(),
		"max_patients": max_patients,
		"cooldown": cooldown,
		"yield_mult": yield_mult,
		"speed_mult": speed_mult,
		"range_mult": range_mult,
		"crit_bonus": crit_bonus,
		"adjacency_active": adjacency_active,
		"adjacency_bonus_label": adjacency_bonus_label,
	}


static func from_dict(d: Dictionary) -> JungleBuilding:
	var tp_arr: Array = d.get("tile_pos", [0, 0])
	var tp := Vector2i(int(tp_arr[0]), int(tp_arr[1])) if tp_arr.size() >= 2 else Vector2i.ZERO
	var b := JungleBuilding.new(
		int(d.get("id", 0)),
		int(d.get("type", GameConstants.BuildingType.CAMPFIRE)),
		tp,
		bool(d.get("built", false))
	)
	b.max_hp = float(d.get("max_hp", b.max_hp))
	b.hp = clampf(float(d.get("hp", b.max_hp)), 0.0, b.max_hp)
	b.level = int(d.get("level", 1))
	b.build_progress = float(d.get("build_progress", 1.0 if b.built else 0.0))

	b.worker_ids.clear()
	for wid in d.get("worker_ids", []):
		b.worker_ids.append(int(wid))
	b.max_workers = int(d.get("max_workers", b.max_workers))

	b.max_fuel = float(d.get("max_fuel", b.max_fuel))
	b.fuel = clampf(float(d.get("fuel", b.fuel)), 0.0, b.max_fuel)
	b.light_radius = int(d.get("light_radius", b.light_radius))
	b.linked_id = int(d.get("linked_id", -1))

	b.quarantine_patient_ids.clear()
	for pid in d.get("quarantine_patient_ids", []):
		b.quarantine_patient_ids.append(int(pid))
	b.max_patients = int(d.get("max_patients", b.max_patients))
	b.cooldown = float(d.get("cooldown", 0.0))

	b.yield_mult = float(d.get("yield_mult", 1.0))
	b.speed_mult = float(d.get("speed_mult", 1.0))
	b.range_mult = float(d.get("range_mult", 1.0))
	b.crit_bonus = float(d.get("crit_bonus", 0.0))
	b.adjacency_active = bool(d.get("adjacency_active", false))
	b.adjacency_bonus_label = str(d.get("adjacency_bonus_label", ""))
	return b
