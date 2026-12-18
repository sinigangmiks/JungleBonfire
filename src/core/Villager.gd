class_name JungleVillager
extends RefCounted

## Pure simulation data and behavior model for a Jungle Bonfire villager.
## Decoupled from SceneTree Nodes so SimManager can tick at a fixed 10 Hz
## while WorldRenderer smoothly interpolates prev_pos -> pos at 60 FPS.

const PATH_RECALC_INTERVAL: float = 0.5
const HOLD_PERIMETER_MAX_TILES: float = 3.0
const FEVER_INFECTION_THRESHOLD: float = 50.0
const LETHAL_INFECTION_THRESHOLD: float = 100.0
const DEFAULT_RETREAT_HP_RATIO: float = 0.30
const BASE_MOVE_SPEED_TILES: float = 2.1
const BASE_MELEE_DAMAGE: float = 6.0
const BASE_RANGED_DAMAGE: float = 5.0
const BASE_ATTACK_INTERVAL: float = 1.0
const MAX_TRAITS: int = 2
const WAYPOINT_REACH_PX: float = 3.0

const FIRST_NAMES: Array[String] = [
	"Kael", "Mira", "Tarin", "Sora", "Dax", "Lina", "Oren", "Veya",
	"Bram", "Nia", "Ruko", "Tala", "Jori", "Zara", "Fen", "Koa",
	"Elin", "Pako", "Maren", "Silo", "Vina", "Tove", "Daro", "Yuna"
]

# Identity
var id: int = 0
var display_name: String = ""
var age: int = 24

# Base stats (1..10)
var strength: int = 5
var agility: int = 5
var intelligence: int = 5

# Progression
var xp: float = 0.0
var level: int = 1

# Needs (0..100)
# hunger: 100 = well-fed, 0 = starving
# energy: 100 = rested, 0 = exhausted
# infection: 0 = healthy, >= 50 = fever debuff, 100 = lethal
# morale: 0 = broken, 100 = steadfast
var hunger: float = 100.0
var energy: float = 100.0
var health: float = 100.0
var max_health: float = 100.0
var infection: float = 0.0
var morale: float = 75.0

# Traits (max 2, values from GameConstants.Trait)
var traits: Array[int] = []

# Equipment slots (String IDs matching GameConstants.GEAR_DEFS)
var tool: String = ""
var weapon: String = ""
var defense: String = ""

# Status effects
var poison_timer: float = 0.0
var poison_dps: float = 0.0
var fever_active: bool = false
var hurt_flash: float = 0.0

# Day / Night shift assignments
var day_role: int = GameConstants.Role.GATHER
var night_role: int = GameConstants.Role.REST
var guard_doctrine: int = GameConstants.GuardDoctrine.HOLD_PERIMETER
var assigned_building_id: int = -1
var patrol_target_a_id: int = -1
var patrol_target_b_id: int = -1
var patrol_going_to_b: bool = true
var active_role: int = GameConstants.Role.GATHER

# Explicit state machine (GameConstants.VillagerState)
var state: int = GameConstants.VillagerState.IDLE

# Spatial & throttled pathfinding state
var pos: Vector2 = Vector2.ZERO
var prev_pos: Vector2 = Vector2.ZERO
var tile_pos: Vector2i = Vector2i.ZERO
var target_tile: Vector2i = Vector2i(-1, -1)
var path: Array[Vector2i] = []
var path_index: int = 0
var path_recalc_timer: float = 0.0
var facing: Vector2 = Vector2.RIGHT
var attack_cooldown: float = 0.0
var carry_resource: String = ""
var carry_amount: int = 0
var work_progress: float = 0.0

# Internal dusk-wake delay tracker for HEAVY_SLEEPER
var dusk_wake_timer: float = 0.0


# ---------------------------------------------------------------------------
# Identity, Traits & Progression
# ---------------------------------------------------------------------------

func is_alive() -> bool:
	return state != GameConstants.VillagerState.DEAD and health > 0.0


func has_trait(trait_id: int) -> bool:
	return traits.has(trait_id)


func add_trait(trait_id: int) -> bool:
	if traits.size() >= MAX_TRAITS:
		return false
	if traits.has(trait_id):
		return false
	traits.append(trait_id)
	return true


func get_trait_names() -> Array[String]:
	var names: Array[String] = []
	for t in traits:
		match t:
			GameConstants.Trait.VENOM_RESISTANT:
				names.append("Venom Resistant")
			GameConstants.Trait.TRACKER:
				names.append("Tracker")
			GameConstants.Trait.HEAVY_SLEEPER:
				names.append("Heavy Sleeper")
			GameConstants.Trait.BOTANIST:
				names.append("Botanist")
			GameConstants.Trait.STALWART:
				names.append("Stalwart")
			GameConstants.Trait.SKITTISH:
				names.append("Skittish")
			_:
				names.append("Unknown")
	return names


func gain_xp(amount: float) -> bool:
	if not is_alive() or amount <= 0.0:
		return false
	var int_mult: float = 1.0 + float(intelligence - 5) * 0.06
	xp += amount * maxf(0.5, int_mult)
	var leveled_up: bool = false
	var xp_needed: float = float(level) * 100.0
	while xp >= xp_needed:
		xp -= xp_needed
		level += 1
		leveled_up = true
		max_health += 5.0
		health = minf(max_health, health + 10.0)
		# Gently improve a stat tied to current active role every even level.
		if level % 2 == 0:
			match active_role:
				GameConstants.Role.GUARD, GameConstants.Role.BUILD:
					strength = mini(10, strength + 1)
				GameConstants.Role.GATHER:
					agility = mini(10, agility + 1)
				GameConstants.Role.CRAFT, GameConstants.Role.HEAL:
					intelligence = mini(10, intelligence + 1)
				_:
					pass
		xp_needed = float(level) * 100.0
	return leveled_up


func adjust_morale(delta: float) -> void:
	if not is_alive():
		return
	var adjusted: float = delta
	if delta < 0.0 and has_trait(GameConstants.Trait.STALWART):
		adjusted *= 0.80 # +20% morale stability
	elif delta < 0.0 and has_trait(GameConstants.Trait.SKITTISH):
		adjusted *= 1.15
	morale = clampf(morale + adjusted, 0.0, 100.0)


# ---------------------------------------------------------------------------
# Trait & Equipment Stat Helpers
# ---------------------------------------------------------------------------

func _get_gear_def(item_id: String) -> Dictionary:
	if item_id.is_empty():
		return {}
	if GameConstants.GEAR_DEFS.has(item_id):
		var def_val: Variant = GameConstants.GEAR_DEFS[item_id]
		if def_val is Dictionary:
			return def_val
	return {}


func _gear_float(item_id: String, key: String, fallback: float = 0.0) -> float:
	var def: Dictionary = _get_gear_def(item_id)
	if def.has(key):
		return float(def[key])
	return fallback


func _gear_bool(item_id: String, key: String, fallback: bool = false) -> bool:
	var def: Dictionary = _get_gear_def(item_id)
	if def.has(key):
		return bool(def[key])
	return fallback


func needs_fever_debuff() -> bool:
	fever_active = infection >= FEVER_INFECTION_THRESHOLD
	return fever_active


func get_herb_yield_multiplier() -> float:
	var mult: float = 1.0
	if has_trait(GameConstants.Trait.BOTANIST):
		mult += 0.25
	if tool == "harvester_hook":
		mult += 0.20
	return mult


func get_ambush_detection_bonus() -> float:
	return 0.20 if has_trait(GameConstants.Trait.TRACKER) else 0.0


func get_expedition_return_bonus() -> float:
	return 0.20 if has_trait(GameConstants.Trait.TRACKER) else 0.0


func get_dusk_wake_delay() -> float:
	return 4.0 if has_trait(GameConstants.Trait.HEAVY_SLEEPER) else 0.0


func get_effective_move_speed(tile_mult: float = 1.0) -> float:
	# Returns speed in world pixels per second.
	var agi_mult: float = 0.85 + float(agility) * 0.035
	var fatigue_mult: float = 0.72 if energy < 20.0 else (0.88 if energy < 40.0 else 1.0)
	var hunger_mult: float = 0.78 if hunger < 20.0 else 1.0
	var fever_mult: float = 0.78 if needs_fever_debuff() else 1.0
	var safe_tile_mult: float = maxf(0.25, tile_mult) if tile_mult > 0.0 else 0.25
	var tiles_per_sec: float = BASE_MOVE_SPEED_TILES * agi_mult * fatigue_mult * hunger_mult * fever_mult * safe_tile_mult
	return tiles_per_sec * float(GameConstants.TILE_SIZE)


func get_melee_damage() -> float:
	var stat_dmg: float = BASE_MELEE_DAMAGE + float(strength) * 1.4
	var weapon_bonus: float = 0.0
	if not weapon.is_empty():
		var w_def: Dictionary = _get_gear_def(weapon)
		if w_def.has("dmg_bonus"):
			weapon_bonus = float(w_def["dmg_bonus"])
		elif w_def.has("damage"):
			weapon_bonus = float(w_def["damage"])
		elif w_def.has("dmg"):
			weapon_bonus = float(w_def["dmg"])
		elif w_def.has("melee_dmg"):
			weapon_bonus = float(w_def["melee_dmg"])
		else:
			match weapon:
				"wood_spear": weapon_bonus = 6.0
				"fire_torch": weapon_bonus = 5.0
				"chitin_pike": weapon_bonus = 14.0
				"blowdart": weapon_bonus = 2.0
	elif not tool.is_empty():
		var t_def: Dictionary = _get_gear_def(tool)
		if t_def.has("dmg_bonus"):
			weapon_bonus = float(t_def["dmg_bonus"])
		else:
			match tool:
				"ironwood_machete": weapon_bonus = 5.0
				"stone_axe": weapon_bonus = 3.0
				"harvester_hook": weapon_bonus = 3.0
	var total: float = stat_dmg + weapon_bonus
	if needs_fever_debuff():
		total *= 0.80
	if energy < 20.0:
		total *= 0.85
	return maxf(1.0, total)


func get_ranged_damage() -> float:
	if not is_ranged():
		return 0.0
	var stat_dmg: float = BASE_RANGED_DAMAGE + float(agility) * 1.3
	var w_def: Dictionary = _get_gear_def(weapon)
	var weapon_bonus: float = 0.0
	if w_def.has("dmg_bonus"):
		weapon_bonus = float(w_def["dmg_bonus"])
	elif w_def.has("damage"):
		weapon_bonus = float(w_def["damage"])
	elif w_def.has("dmg"):
		weapon_bonus = float(w_def["dmg"])
	elif w_def.has("ranged_dmg"):
		weapon_bonus = float(w_def["ranged_dmg"])
	elif weapon == "blowdart":
		weapon_bonus = 7.0
	var total: float = stat_dmg + weapon_bonus
	if needs_fever_debuff():
		total *= 0.80
	return maxf(1.0, total)


func get_attack_range_tiles() -> float:
	if is_ranged():
		var w_range: float = _gear_float(weapon, "range_tiles", _gear_float(weapon, "range", 0.0))
		return w_range if w_range > 0.0 else 4.5
	if weapon == "chitin_pike" or weapon == "wood_spear":
		return 1.5
	return 1.15


func get_carry_capacity() -> int:
	return 6 + strength * 2


func get_armor() -> float:
	# Returned as fractional physical damage reduction in [0.0, 0.70].
	var armor: float = 0.0
	if has_trait(GameConstants.Trait.STALWART):
		armor += 0.10
	if not defense.is_empty():
		var d_def: Dictionary = _get_gear_def(defense)
		if d_def.has("armor"):
			armor += float(d_def["armor"])
		elif d_def.has("dr"):
			armor += float(d_def["dr"])
		else:
			match defense:
				"woven_shield": armor += 0.15
				"chitin_vest": armor += 0.30
	return clampf(armor, 0.0, 0.70)


func get_dodge_chance() -> float:
	var base: float = float(agility) * 0.025
	if needs_fever_debuff():
		base *= 0.5
	if energy < 20.0:
		base *= 0.5
	return clampf(base, 0.0, 0.35)


func get_retreat_hp_threshold() -> float:
	var threshold: float = DEFAULT_RETREAT_HP_RATIO
	if has_trait(GameConstants.Trait.SKITTISH):
		threshold = 0.45
	elif has_trait(GameConstants.Trait.STALWART):
		threshold = 0.22
	return threshold


func get_morale_retreat_threshold() -> float:
	# SKITTISH explicitly raises morale retreat threshold — never random uncommanded death.
	if has_trait(GameConstants.Trait.SKITTISH):
		return 45.0
	if has_trait(GameConstants.Trait.STALWART):
		return 12.0
	return 25.0


func get_guard_leash_tiles() -> float:
	if guard_doctrine == GameConstants.GuardDoctrine.HOLD_PERIMETER:
		return HOLD_PERIMETER_MAX_TILES
	return 999.0


func is_ranged() -> bool:
	if weapon.is_empty():
		return false
	if _gear_bool(weapon, "ranged", false):
		return true
	var w_range: float = _gear_float(weapon, "range_tiles", _gear_float(weapon, "range", 0.0))
	if w_range >= 2.5:
		return true
	return weapon == "blowdart"


func uses_fire() -> bool:
	if weapon.is_empty():
		return false
	if _gear_bool(weapon, "fire", false) or _gear_bool(weapon, "is_fire", false):
		return true
	return weapon == "fire_torch"


func is_armor_piercing() -> bool:
	if weapon.is_empty():
		return false
	if _gear_bool(weapon, "pierce", false) or _gear_bool(weapon, "armor_piercing", false):
		return true
	return weapon == "chitin_pike"


func get_gather_tool_multiplier() -> float:
	if not tool.is_empty():
		var t_def: Dictionary = _get_gear_def(tool)
		if t_def.has("gather_mult"):
			return float(t_def["gather_mult"])
	match tool:
		"ironwood_machete":
			return 1.40
		"stone_axe":
			return 1.20
		"harvester_hook":
			return 1.25
		_:
			return 1.0


func equip_item(slot: String, item_id: String) -> String:
	var previous: String = ""
	match slot:
		"tool":
			previous = tool
			tool = item_id
		"weapon":
			previous = weapon
			weapon = item_id
		"defense":
			previous = defense
			defense = item_id
	return previous


# ---------------------------------------------------------------------------
# Day/Night Role & Guard Doctrine Helpers
# ---------------------------------------------------------------------------

func get_active_role(phase: int) -> int:
	if phase == GameConstants.DayPhase.DAY:
		return day_role
	return night_role


func set_role_for_phase(phase: int) -> void:
	if not is_alive():
		return
	var prev_role: int = active_role
	active_role = get_active_role(phase)
	if phase == GameConstants.DayPhase.DUSK and prev_role == GameConstants.Role.REST and active_role == GameConstants.Role.GUARD:
		dusk_wake_timer = get_dusk_wake_delay()
	else:
		dusk_wake_timer = 0.0


func can_engage_target(enemy_tile: Vector2i, post_tile: Vector2i, target_light: int) -> bool:
	if not is_alive():
		return false
	if should_retreat():
		return false
	match guard_doctrine:
		GameConstants.GuardDoctrine.HOLD_PERIMETER:
			var dist_from_post: float = Vector2(enemy_tile - post_tile).length()
			return dist_from_post <= HOLD_PERIMETER_MAX_TILES
		GameConstants.GuardDoctrine.PATROL_PATH:
			var dist_from_self: float = Vector2(enemy_tile - tile_pos).length()
			return dist_from_self <= 5.5
		GameConstants.GuardDoctrine.INTERCEPT:
			# Only engages targets inside lit zone (light > 0); breaks chase when target exits light.
			return target_light > 0
		GameConstants.GuardDoctrine.RETREAT_AT_HP:
			var dist_retreat_mode: float = Vector2(enemy_tile - post_tile).length()
			return dist_retreat_mode <= 6.0 and not should_retreat()
		_:
			return true


func should_retreat() -> bool:
	if not is_alive():
		return false
	if max_health <= 0.0:
		return true
	var hp_ratio: float = health / max_health
	if guard_doctrine == GameConstants.GuardDoctrine.RETREAT_AT_HP and hp_ratio < DEFAULT_RETREAT_HP_RATIO:
		return true
	if hp_ratio < get_retreat_hp_threshold():
		return true
	if morale < get_morale_retreat_threshold():
		return true
	return false


func get_next_patrol_target(tile_a: Vector2i, tile_b: Vector2i) -> Vector2i:
	var valid_a: bool = tile_a.x >= 0 and tile_a.y >= 0
	var valid_b: bool = tile_b.x >= 0 and tile_b.y >= 0
	if valid_a and not valid_b:
		return tile_a
	if valid_b and not valid_a:
		return tile_b
	if not valid_a and not valid_b:
		return tile_pos
	var current_dest: Vector2i = tile_b if patrol_going_to_b else tile_a
	if tile_pos.distance_squared_to(current_dest) <= 1:
		patrol_going_to_b = not patrol_going_to_b
		current_dest = tile_b if patrol_going_to_b else tile_a
	return current_dest


# ---------------------------------------------------------------------------
# Health, Infection, Poison & Needs
# ---------------------------------------------------------------------------

func apply_infection(amount: float, source_is_harvest: bool = false) -> float:
	if not is_alive() or amount <= 0.0:
		return 0.0
	if has_trait(GameConstants.Trait.VENOM_RESISTANT):
		if source_is_harvest:
			return 0.0
		amount *= 0.5
	var before: float = infection
	infection = clampf(infection + amount, 0.0, LETHAL_INFECTION_THRESHOLD)
	fever_active = infection >= FEVER_INFECTION_THRESHOLD
	if infection >= LETHAL_INFECTION_THRESHOLD:
		health = 0.0
		state = GameConstants.VillagerState.DEAD
	return infection - before


func cure_infection(amount: float) -> void:
	if amount <= 0.0:
		return
	infection = clampf(infection - amount, 0.0, LETHAL_INFECTION_THRESHOLD)
	fever_active = infection >= FEVER_INFECTION_THRESHOLD
	if infection < 10.0 and poison_timer > 0.0:
		poison_timer = 0.0
		poison_dps = 0.0


func apply_poison(dps: float, duration: float) -> void:
	if not is_alive() or dps <= 0.0 or duration <= 0.0:
		return
	var eff_dps: float = dps
	var eff_dur: float = duration
	if has_trait(GameConstants.Trait.VENOM_RESISTANT):
		eff_dps *= 0.5
		eff_dur *= 0.5
	poison_dps = maxf(poison_dps, eff_dps)
	poison_timer = maxf(poison_timer, eff_dur)


func take_damage(amount: float) -> float:
	if not is_alive() or amount <= 0.0:
		return 0.0
	var armor_val: float = get_armor()
	var actual: float = maxf(1.0, amount * (1.0 - armor_val))
	health = maxf(0.0, health - actual)
	hurt_flash = 0.25
	adjust_morale(-actual * 0.35)
	if health <= 0.0:
		state = GameConstants.VillagerState.DEAD
		poison_timer = 0.0
		poison_dps = 0.0
	return actual


func heal(amount: float) -> float:
	if not is_alive() or amount <= 0.0:
		return 0.0
	var before: float = health
	health = minf(max_health, health + amount)
	return health - before


func tick_needs(dt: float, is_resting: bool = false, in_quarantine: bool = false) -> void:
	if not is_alive() or dt <= 0.0:
		return

	# Timers
	hurt_flash = maxf(0.0, hurt_flash - dt)
	attack_cooldown = maxf(0.0, attack_cooldown - dt)
	path_recalc_timer = maxf(0.0, path_recalc_timer - dt)
	if dusk_wake_timer > 0.0:
		dusk_wake_timer = maxf(0.0, dusk_wake_timer - dt)

	# Hunger drains gently (~100 -> 0 in ~450s active, slower resting)
	var hunger_drain: float = (0.14 if is_resting else 0.24) * dt
	hunger = clampf(hunger - hunger_drain, 0.0, 100.0)

	# Energy recovery vs drain
	if is_resting or state == GameConstants.VillagerState.SLEEP or state == GameConstants.VillagerState.HEAL:
		var recovery_rate: float = 4.2
		if has_trait(GameConstants.Trait.HEAVY_SLEEPER):
			recovery_rate *= 1.35
		if in_quarantine:
			recovery_rate *= 1.15
		energy = clampf(energy + recovery_rate * dt, 0.0, 100.0)
		# Natural gentle HP regen when well-fed and resting
		if hunger > 30.0 and not needs_fever_debuff():
			heal(0.6 * dt)
	else:
		var energy_drain: float = 0.30 * dt
		if state == GameConstants.VillagerState.WORK or state == GameConstants.VillagerState.HARVEST:
			energy_drain *= 1.30
		elif state == GameConstants.VillagerState.GUARD:
			energy_drain *= 1.15
		energy = clampf(energy - energy_drain, 0.0, 100.0)

	# Poison DOT
	if poison_timer > 0.0:
		poison_timer = maxf(0.0, poison_timer - dt)
		var p_dmg: float = poison_dps * dt
		health = maxf(0.0, health - p_dmg)
		hurt_flash = maxf(hurt_flash, 0.08)
		if poison_timer <= 0.0:
			poison_dps = 0.0
		if health <= 0.0:
			state = GameConstants.VillagerState.DEAD
			return

	# Infection progression & quarantine treatment
	if in_quarantine and infection > 0.0:
		cure_infection(1.4 * dt)
		heal(0.9 * dt)
	elif infection > 0.0:
		# Untreated high infection slowly worsens; low infection stabilizes slightly.
		if infection >= FEVER_INFECTION_THRESHOLD:
			apply_infection(0.45 * dt, false)
			if not is_alive():
				return
			health = maxf(0.0, health - 0.55 * dt)
			adjust_morale(-0.4 * dt)
			if health <= 0.0:
				state = GameConstants.VillagerState.DEAD
				return
		else:
			infection = maxf(0.0, infection - 0.08 * dt)

	fever_active = infection >= FEVER_INFECTION_THRESHOLD

	# Starvation damage when hunger hits 0
	if hunger <= 0.0:
		health = maxf(0.0, health - 0.8 * dt)
		adjust_morale(-0.6 * dt)
		if health <= 0.0:
			state = GameConstants.VillagerState.DEAD
			return

	# Gradual morale recovery while rested & fed
	if hunger > 50.0 and energy > 40.0 and not fever_active:
		adjust_morale(0.35 * dt)
	elif hunger < 20.0 or energy < 20.0:
		adjust_morale(-0.25 * dt)


# ---------------------------------------------------------------------------
# Spatial & Throttled AStarGrid2D Pathfinding
# ---------------------------------------------------------------------------

func sync_tile_pos() -> void:
	var ts: float = float(GameConstants.TILE_SIZE)
	tile_pos = Vector2i(int(floorf(pos.x / ts)), int(floorf(pos.y / ts)))


func update_path(grid, dest_tile: Vector2i, force: bool = false) -> bool:
	if grid == null or not is_alive():
		return false
	if dest_tile.x < 0 or dest_tile.y < 0:
		path.clear()
		path_index = 0
		target_tile = Vector2i(-1, -1)
		return false

	var target_changed: bool = dest_tile != target_tile
	if not force and not target_changed and path_recalc_timer > 0.0:
		return path_index < path.size()

	target_tile = dest_tile
	path_recalc_timer = PATH_RECALC_INTERVAL
	if tile_pos == dest_tile:
		path.clear()
		path_index = 0
		return true

	var found: Array[Vector2i] = grid.find_path(tile_pos, dest_tile)
	path = found
	# Skip starting tile if AStarGrid2D included it as element 0.
	if path.size() > 1 and path[0] == tile_pos:
		path_index = 1
	else:
		path_index = 0
	return not path.is_empty()


func step_along_path(dt: float, grid) -> bool:
	# Returns true if arrived at final destination (or no path remaining).
	prev_pos = pos
	if not is_alive() or dt <= 0.0:
		return true
	if path_index >= path.size():
		return true

	var tile_mult: float = 1.0
	if grid != null:
		tile_mult = float(grid.get_haul_multiplier(tile_pos))
	var step_dist: float = get_effective_move_speed(tile_mult) * dt
	var remaining: float = step_dist

	while remaining > 0.0 and path_index < path.size():
		var wp_tile: Vector2i = path[path_index]
		var wp_world: Vector2
		if grid != null:
			wp_world = grid.tile_to_world(wp_tile)
		else:
			var ts: float = float(GameConstants.TILE_SIZE)
			wp_world = Vector2((float(wp_tile.x) + 0.5) * ts, (float(wp_tile.y) + 0.5) * ts)

		var delta: Vector2 = wp_world - pos
		var dist: float = delta.length()
		if dist > 0.001:
			facing = delta / dist

		if dist <= remaining or dist <= WAYPOINT_REACH_PX:
			pos = wp_world
			remaining = maxf(0.0, remaining - dist)
			path_index += 1
		else:
			pos += (delta / dist) * remaining
			remaining = 0.0

	sync_tile_pos()
	return path_index >= path.size()


# ---------------------------------------------------------------------------
# Factory & Serialization
# ---------------------------------------------------------------------------

static func create_procedural(p_id: int, rng: RandomNumberGenerator = null) -> JungleVillager:
	var gen: RandomNumberGenerator = rng
	if gen == null:
		gen = RandomNumberGenerator.new()
		gen.randomize()

	var v: JungleVillager = JungleVillager.new()
	v.id = p_id
	v.display_name = FIRST_NAMES[gen.randi_range(0, FIRST_NAMES.size() - 1)]
	v.age = gen.randi_range(19, 48)
	v.strength = gen.randi_range(3, 8)
	v.agility = gen.randi_range(3, 8)
	v.intelligence = gen.randi_range(3, 8)
	v.max_health = 90.0 + float(v.strength) * 3.0
	v.health = v.max_health
	v.hunger = gen.randf_range(85.0, 100.0)
	v.energy = gen.randf_range(80.0, 100.0)
	v.morale = gen.randf_range(68.0, 90.0)
	v.infection = 0.0

	# Assign 1 or 2 distinct traits from GameConstants.Trait
	var trait_pool: Array[int] = [
		GameConstants.Trait.VENOM_RESISTANT,
		GameConstants.Trait.TRACKER,
		GameConstants.Trait.HEAVY_SLEEPER,
		GameConstants.Trait.BOTANIST,
		GameConstants.Trait.STALWART,
		GameConstants.Trait.SKITTISH,
	]
	var trait_count: int = 1 if gen.randf() < 0.55 else 2
	for _i in range(trait_count):
		if trait_pool.is_empty():
			break
		var idx: int = gen.randi_range(0, trait_pool.size() - 1)
		v.add_trait(trait_pool[idx])
		trait_pool.remove_at(idx)

	# Starter tool/weapon based on strongest stat
	if v.strength >= v.agility and v.strength >= v.intelligence:
		v.day_role = GameConstants.Role.GATHER
		v.night_role = GameConstants.Role.GUARD
		v.tool = "stone_axe"
		v.weapon = "wood_spear"
	elif v.intelligence >= v.strength and v.intelligence >= v.agility:
		v.day_role = GameConstants.Role.CRAFT
		v.night_role = GameConstants.Role.REST
		v.tool = "harvester_hook"
		v.weapon = "fire_torch"
	else:
		v.day_role = GameConstants.Role.GATHER
		v.night_role = GameConstants.Role.REST
		v.tool = "stone_axe"
		v.weapon = "blowdart"
	v.active_role = v.day_role
	v.guard_doctrine = GameConstants.GuardDoctrine.HOLD_PERIMETER
	return v


func to_dict() -> Dictionary:
	var path_data: Array = []
	for p in path:
		path_data.append([p.x, p.y])
	return {
		"id": id,
		"display_name": display_name,
		"age": age,
		"strength": strength,
		"agility": agility,
		"intelligence": intelligence,
		"xp": xp,
		"level": level,
		"hunger": hunger,
		"energy": energy,
		"health": health,
		"max_health": max_health,
		"infection": infection,
		"morale": morale,
		"traits": traits.duplicate(),
		"tool": tool,
		"weapon": weapon,
		"defense": defense,
		"poison_timer": poison_timer,
		"poison_dps": poison_dps,
		"fever_active": fever_active,
		"day_role": day_role,
		"night_role": night_role,
		"guard_doctrine": guard_doctrine,
		"assigned_building_id": assigned_building_id,
		"patrol_target_a_id": patrol_target_a_id,
		"patrol_target_b_id": patrol_target_b_id,
		"patrol_going_to_b": patrol_going_to_b,
		"active_role": active_role,
		"state": state,
		"pos": [pos.x, pos.y],
		"prev_pos": [prev_pos.x, prev_pos.y],
		"tile_pos": [tile_pos.x, tile_pos.y],
		"target_tile": [target_tile.x, target_tile.y],
		"path": path_data,
		"path_index": path_index,
		"facing": [facing.x, facing.y],
		"attack_cooldown": attack_cooldown,
		"carry_resource": carry_resource,
		"carry_amount": carry_amount,
		"work_progress": work_progress,
		"dusk_wake_timer": dusk_wake_timer,
	}


static func from_dict(d: Dictionary) -> JungleVillager:
	var v: JungleVillager = JungleVillager.new()
	v.id = int(d.get("id", 0))
	v.display_name = str(d.get("display_name", "Survivor"))
	v.age = int(d.get("age", 24))
	v.strength = clampi(int(d.get("strength", 5)), 1, 10)
	v.agility = clampi(int(d.get("agility", 5)), 1, 10)
	v.intelligence = clampi(int(d.get("intelligence", 5)), 1, 10)
	v.xp = float(d.get("xp", 0.0))
	v.level = maxi(1, int(d.get("level", 1)))
	v.hunger = clampf(float(d.get("hunger", 100.0)), 0.0, 100.0)
	v.energy = clampf(float(d.get("energy", 100.0)), 0.0, 100.0)
	v.max_health = maxf(10.0, float(d.get("max_health", 100.0)))
	v.health = clampf(float(d.get("health", v.max_health)), 0.0, v.max_health)
	v.infection = clampf(float(d.get("infection", 0.0)), 0.0, LETHAL_INFECTION_THRESHOLD)
	v.morale = clampf(float(d.get("morale", 75.0)), 0.0, 100.0)

	v.traits.clear()
	var raw_traits: Variant = d.get("traits", [])
	if raw_traits is Array:
		for t in raw_traits:
			v.add_trait(int(t))

	v.tool = str(d.get("tool", ""))
	v.weapon = str(d.get("weapon", ""))
	v.defense = str(d.get("defense", ""))
	v.poison_timer = maxf(0.0, float(d.get("poison_timer", 0.0)))
	v.poison_dps = maxf(0.0, float(d.get("poison_dps", 0.0)))
	v.fever_active = v.infection >= FEVER_INFECTION_THRESHOLD
	v.hurt_flash = 0.0

	v.day_role = int(d.get("day_role", GameConstants.Role.GATHER))
	v.night_role = int(d.get("night_role", GameConstants.Role.REST))
	v.guard_doctrine = int(d.get("guard_doctrine", GameConstants.GuardDoctrine.HOLD_PERIMETER))
	v.assigned_building_id = int(d.get("assigned_building_id", -1))
	v.patrol_target_a_id = int(d.get("patrol_target_a_id", -1))
	v.patrol_target_b_id = int(d.get("patrol_target_b_id", -1))
	v.patrol_going_to_b = bool(d.get("patrol_going_to_b", true))
	v.active_role = int(d.get("active_role", v.day_role))
	v.state = int(d.get("state", GameConstants.VillagerState.IDLE))

	var pos_arr: Variant = d.get("pos", [0.0, 0.0])
	if pos_arr is Array and pos_arr.size() >= 2:
		v.pos = Vector2(float(pos_arr[0]), float(pos_arr[1]))
	var prev_arr: Variant = d.get("prev_pos", [v.pos.x, v.pos.y])
	if prev_arr is Array and prev_arr.size() >= 2:
		v.prev_pos = Vector2(float(prev_arr[0]), float(prev_arr[1]))
	else:
		v.prev_pos = v.pos
	var tile_arr: Variant = d.get("tile_pos", [0, 0])
	if tile_arr is Array and tile_arr.size() >= 2:
		v.tile_pos = Vector2i(int(tile_arr[0]), int(tile_arr[1]))
	else:
		v.sync_tile_pos()
	var target_arr: Variant = d.get("target_tile", [-1, -1])
	if target_arr is Array and target_arr.size() >= 2:
		v.target_tile = Vector2i(int(target_arr[0]), int(target_arr[1]))

	v.path.clear()
	var path_arr: Variant = d.get("path", [])
	if path_arr is Array:
		for pt in path_arr:
			if pt is Array and pt.size() >= 2:
				v.path.append(Vector2i(int(pt[0]), int(pt[1])))
	v.path_index = clampi(int(d.get("path_index", 0)), 0, v.path.size())

	var facing_arr: Variant = d.get("facing", [1.0, 0.0])
	if facing_arr is Array and facing_arr.size() >= 2:
		v.facing = Vector2(float(facing_arr[0]), float(facing_arr[1]))

	v.attack_cooldown = maxf(0.0, float(d.get("attack_cooldown", 0.0)))
	v.carry_resource = str(d.get("carry_resource", ""))
	v.carry_amount = int(d.get("carry_amount", 0))
	v.work_progress = float(d.get("work_progress", 0.0))
	v.dusk_wake_timer = maxf(0.0, float(d.get("dusk_wake_timer", 0.0)))
	return v
