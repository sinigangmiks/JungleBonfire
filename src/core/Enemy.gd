class_name JungleEnemy
extends RefCounted

## Pool-friendly enemy simulation data and behavior model.
## Zero SceneTree Node overhead — pre-allocated inside EntityPool and reused
## across combat waves without instantiate()/queue_free().

const PATH_RECALC_INTERVAL: float = 0.5
const WAYPOINT_REACH_PX: float = 3.0
const RALLY_SPEED_MULT: float = 1.25
const RALLY_DAMAGE_MULT: float = 1.20
const CAMOUFLAGE_REVEAL_TILES: float = 1.5
const CORPSE_DEFAULT_TTL: float = 45.0

# Identity & Pool lifecycle
var pool_index: int = -1
var id: int = -1
var active: bool = false
var species_id: String = ""
var category: String = "normal" # "normal", "mutated", "boss"
var is_mutated: bool = false
var is_boss: bool = false

# Combat & Species stats (loaded from GameConstants.ENEMY_DEFS)
var hp: float = 0.0
var max_hp: float = 0.0
var base_speed: float = 1.0 # tiles/sec
var damage: float = 5.0
var attack_cooldown: float = 0.0
var attack_interval: float = 1.2
var attack_range_tiles: float = 1.1
var wall_damage_mult: float = 1.0
var physical_dr: float = 0.0
var fire_vuln_mult: float = 1.0

# Darkness / Stealth mechanics
var ambush_speed_mult: float = 1.30
var can_camouflage: bool = false
var camouflaged: bool = false
var camouflage_reveal_dist: float = CAMOUFLAGE_REVEAL_TILES

# Poison on hit (viper)
var poison_on_hit: bool = false
var poison_dps: float = 0.0
var poison_duration: float = 0.0

# Death burst spore cloud (spore_boar)
var death_burst_spore: bool = false
var death_spore_radius: int = 1 # 1 => 3x3 tiles
var death_spore_duration: float = 6.0
var death_spore_infection: float = 15.0

# Boss roar / fauna rally (apex_alpha & rallied allies)
var roar_cooldown: float = 0.0
var roar_interval: float = 12.0
var rally_buff_timer: float = 0.0

# Bio-material / boss drops
var drop_table: Dictionary = {}

# Spatial, interpolation & throttled pathfinding
var pos: Vector2 = Vector2.ZERO
var prev_pos: Vector2 = Vector2.ZERO
var tile_pos: Vector2i = Vector2i.ZERO
var facing: Vector2 = Vector2.LEFT
var target_type: String = "none" # "villager", "building", "none"
var target_id: int = -1
var target_tile: Vector2i = Vector2i(-1, -1)
var path: Array[Vector2i] = []
var path_index: int = 0
var path_recalc_timer: float = 0.0
var hurt_flash: float = 0.0

# Combat / AI state (GameConstants.EnemyState)
var state: int = GameConstants.EnemyState.IDLE


# ---------------------------------------------------------------------------
# Pool Lifecycle Methods
# ---------------------------------------------------------------------------

func reset_for_pool() -> void:
	id = -1
	active = false
	species_id = ""
	category = "normal"
	is_mutated = false
	is_boss = false
	hp = 0.0
	max_hp = 0.0
	base_speed = 1.0
	damage = 0.0
	attack_cooldown = 0.0
	attack_interval = 1.2
	attack_range_tiles = 1.1
	wall_damage_mult = 1.0
	physical_dr = 0.0
	fire_vuln_mult = 1.0
	ambush_speed_mult = 1.30
	can_camouflage = false
	camouflaged = false
	camouflage_reveal_dist = CAMOUFLAGE_REVEAL_TILES
	poison_on_hit = false
	poison_dps = 0.0
	poison_duration = 0.0
	death_burst_spore = false
	death_spore_radius = 1
	death_spore_duration = 6.0
	death_spore_infection = 15.0
	roar_cooldown = 0.0
	roar_interval = 12.0
	rally_buff_timer = 0.0
	drop_table.clear()
	pos = Vector2.ZERO
	prev_pos = Vector2.ZERO
	tile_pos = Vector2i.ZERO
	facing = Vector2.LEFT
	target_type = "none"
	target_id = -1
	target_tile = Vector2i(-1, -1)
	path.clear()
	path_index = 0
	path_recalc_timer = 0.0
	hurt_flash = 0.0
	state = GameConstants.EnemyState.IDLE


func deactivate() -> void:
	active = false
	state = GameConstants.EnemyState.DEAD
	camouflaged = false
	target_type = "none"
	target_id = -1
	target_tile = Vector2i(-1, -1)
	path.clear()
	path_index = 0
	rally_buff_timer = 0.0
	hurt_flash = 0.0


func init_from_species(p_id: int, p_species_id: String, spawn_tile: Vector2i, day_scale: float = 1.0) -> void:
	reset_for_pool()
	id = p_id
	species_id = p_species_id
	active = true
	state = GameConstants.EnemyState.SEEK

	var scale_mult: float = maxf(0.5, day_scale)
	var def: Dictionary = {}
	if GameConstants.ENEMY_DEFS.has(p_species_id):
		var raw: Variant = GameConstants.ENEMY_DEFS[p_species_id]
		if raw is Dictionary:
			def = raw

	category = str(def.get("category", "normal")).to_lower()
	is_mutated = bool(def.get("is_mutated", category == "mutated"))
	is_boss = bool(def.get("is_boss", category == "boss"))

	var def_hp: float = float(def.get("hp", def.get("max_hp", 30.0)))
	max_hp = roundf(def_hp * scale_mult)
	hp = max_hp
	base_speed = float(def.get("speed", 1.2))
	var def_dmg: float = float(def.get("dmg", def.get("damage", 6.0)))
	damage = def_dmg * (1.0 + (scale_mult - 1.0) * 0.5)
	attack_interval = float(def.get("attack_cooldown", def.get("attack_interval", 1.2)))
	attack_range_tiles = float(def.get("attack_range_tiles", def.get("range", 1.1)))
	wall_damage_mult = float(def.get("wall_damage_mult", def.get("wall_mult", 1.0)))
	physical_dr = clampf(float(def.get("physical_dr", def.get("phys_dr", 0.0))), 0.0, 0.90)
	fire_vuln_mult = float(def.get("fire_vuln_mult", def.get("fire_mult", 1.0)))
	ambush_speed_mult = float(def.get("ambush_speed_mult", 1.30))

	# Poison
	if def.has("poison_on_hit"):
		poison_on_hit = bool(def["poison_on_hit"])
	elif float(def.get("poison_dps", 0.0)) > 0.0:
		poison_on_hit = true
	poison_dps = float(def.get("poison_dps", 0.0))
	poison_duration = float(def.get("poison_duration", 0.0))

	# Camouflage
	can_camouflage = bool(def.get("can_camouflage", def.get("camouflage", false)))
	camouflage_reveal_dist = float(def.get("reveal_dist_tiles", def.get("camouflage_reveal_dist", CAMOUFLAGE_REVEAL_TILES)))

	# Spore death burst
	death_burst_spore = bool(def.get("death_burst_spore", def.get("spore_burst", false)))
	death_spore_radius = int(def.get("spore_radius", def.get("death_spore_radius", 1)))
	death_spore_duration = float(def.get("spore_duration", def.get("death_spore_duration", 6.0)))
	death_spore_infection = float(def.get("spore_infection", def.get("death_spore_infection", 15.0)))

	var def_roar: float = float(def.get("roar_cooldown", 0.0))
	if def_roar > 0.0:
		roar_interval = def_roar

	# Drops
	var raw_drops: Variant = def.get("drops", def.get("drop_table", {}))
	if raw_drops is Dictionary:
		drop_table = raw_drops.duplicate()
	elif raw_drops is Array:
		for item in raw_drops:
			var key: String = str(item)
			drop_table[key] = int(drop_table.get(key, 0)) + 1

	# Enforce exact species mechanics even if GameConstants uses compact keys.
	match p_species_id:
		"boar":
			category = "normal"
			is_mutated = false
			is_boss = false
			wall_damage_mult = maxf(wall_damage_mult, 1.4)
			attack_range_tiles = maxf(attack_range_tiles, 1.1)
			if drop_table.is_empty():
				drop_table = {"chitin_plate": 1}
		"jaguar":
			category = "normal"
			is_mutated = false
			is_boss = false
			attack_range_tiles = maxf(attack_range_tiles, 1.15)
		"viper":
			category = "normal"
			is_mutated = false
			is_boss = false
			poison_on_hit = true
			poison_dps = 2.0
			poison_duration = 8.0
			attack_range_tiles = maxf(attack_range_tiles, 1.05)
			if drop_table.is_empty():
				drop_table = {"venom_sac": 1}
		"swarm":
			category = "normal"
			is_mutated = false
			is_boss = false
			attack_range_tiles = 1.0
			attack_interval = 0.9
		"spore_boar":
			category = "mutated"
			is_mutated = true
			is_boss = false
			death_burst_spore = true
			death_spore_radius = 1
			death_spore_duration = 6.0
			death_spore_infection = 15.0
			wall_damage_mult = maxf(wall_damage_mult, 1.4)
			if drop_table.is_empty():
				drop_table = {"glow_gland": 1, "chitin_plate": 1}
		"stalker_jaguar":
			category = "mutated"
			is_mutated = true
			is_boss = false
			can_camouflage = true
			camouflaged = true
			camouflage_reveal_dist = CAMOUFLAGE_REVEAL_TILES
			state = GameConstants.EnemyState.STALK
			if drop_table.is_empty():
				drop_table = {"glow_gland": 1}
		"acid_spitter":
			category = "mutated"
			is_mutated = true
			is_boss = false
			attack_range_tiles = 5.0
			wall_damage_mult = 2.0
			attack_interval = 1.6
			if drop_table.is_empty():
				drop_table = {"venom_sac": 1, "glow_gland": 1}
		"armored_ape":
			category = "mutated"
			is_mutated = true
			is_boss = false
			physical_dr = 0.50
			fire_vuln_mult = 1.50
			attack_range_tiles = 1.2
			wall_damage_mult = maxf(wall_damage_mult, 1.3)
			if drop_table.is_empty():
				drop_table = {"chitin_plate": 2}
		"apex_alpha":
			category = "boss"
			is_mutated = true
			is_boss = true
			attack_range_tiles = 1.35
			wall_damage_mult = maxf(wall_damage_mult, 1.8)
			physical_dr = maxf(physical_dr, 0.25)
			fire_vuln_mult = maxf(fire_vuln_mult, 1.25)
			roar_interval = 12.0
			roar_cooldown = 4.0
			drop_table = {"spore_core": 1, "chitin_plate": 3, "glow_gland": 2, "venom_sac": 2}

	tile_pos = spawn_tile
	var ts: float = float(GameConstants.TILE_SIZE)
	pos = Vector2((float(spawn_tile.x) + 0.5) * ts, (float(spawn_tile.y) + 0.5) * ts)
	prev_pos = pos
	hurt_flash = 0.0


# ---------------------------------------------------------------------------
# Combat, Stealth, Rally & Damage Helpers
# ---------------------------------------------------------------------------

func is_rallied() -> bool:
	return rally_buff_timer > 0.0


func apply_rally_buff(duration: float = 6.0) -> void:
	rally_buff_timer = maxf(rally_buff_timer, duration)


func tick_timers(dt: float) -> void:
	if not active or dt <= 0.0:
		return
	attack_cooldown = maxf(0.0, attack_cooldown - dt)
	path_recalc_timer = maxf(0.0, path_recalc_timer - dt)
	hurt_flash = maxf(0.0, hurt_flash - dt)
	rally_buff_timer = maxf(0.0, rally_buff_timer - dt)
	if is_boss:
		roar_cooldown = maxf(0.0, roar_cooldown - dt)


func compute_incoming_damage(raw_dmg: float, is_fire: bool = false, is_piercing: bool = false) -> float:
	if raw_dmg <= 0.0:
		return 0.0
	var dmg: float = raw_dmg
	if is_fire:
		dmg *= fire_vuln_mult
		# Fire also bypasses part of physical shell armor.
	elif not is_piercing and physical_dr > 0.0:
		dmg *= (1.0 - physical_dr)
	return maxf(1.0, dmg)


func take_damage(raw_dmg: float, is_fire: bool = false, is_piercing: bool = false) -> Dictionary:
	if not active or state == GameConstants.EnemyState.DEAD:
		return {
			"killed": false,
			"actual_dmg": 0.0,
			"death_spore_burst": {},
			"corpse_data": {},
		}

	var actual_dmg: float = compute_incoming_damage(raw_dmg, is_fire, is_piercing)
	hp = maxf(0.0, hp - actual_dmg)
	hurt_flash = 0.25
	camouflaged = false # Taking damage reveals camouflaged stalkers briefly.

	var killed: bool = hp <= 0.0
	var spore_burst: Dictionary = {}
	var corpse_data: Dictionary = {}

	if killed:
		state = GameConstants.EnemyState.DEAD
		active = false
		if death_burst_spore:
			spore_burst = {
				"center_tile": tile_pos,
				"radius": death_spore_radius,
				"duration": death_spore_duration,
				"infection": death_spore_infection,
			}
		if is_mutated or is_boss or not drop_table.is_empty():
			corpse_data = {
				"species_id": species_id,
				"category": category,
				"is_mutated": is_mutated,
				"is_boss": is_boss,
				"tile_pos": tile_pos,
				"pos": pos,
				"ttl": CORPSE_DEFAULT_TTL,
				"max_ttl": CORPSE_DEFAULT_TTL,
				"drops": drop_table.duplicate(),
				"infection_cost": 10.0 if (is_mutated or is_boss) else 0.0,
			}

	return {
		"killed": killed,
		"actual_dmg": actual_dmg,
		"death_spore_burst": spore_burst,
		"corpse_data": corpse_data,
	}


func get_effective_damage(against_wall: bool = false) -> float:
	var dmg: float = damage
	if against_wall:
		dmg *= wall_damage_mult
	if is_rallied():
		dmg *= RALLY_DAMAGE_MULT
	return dmg


func update_camouflage(light_val: int, nearest_dist_tiles: float) -> bool:
	if not can_camouflage or not active:
		camouflaged = false
		return false
	camouflaged = (light_val <= 0) and (nearest_dist_tiles > camouflage_reveal_dist)
	if camouflaged and state == GameConstants.EnemyState.SEEK:
		state = GameConstants.EnemyState.STALK
	elif not camouflaged and state == GameConstants.EnemyState.STALK:
		state = GameConstants.EnemyState.SEEK
	return camouflaged


func get_effective_speed(light_val: int, tile_mult: float = 1.0) -> float:
	# Returns speed in world pixels per second.
	var safe_tile_mult: float = maxf(0.35, tile_mult) if tile_mult > 0.0 else 0.35
	var tiles_per_sec: float = base_speed * safe_tile_mult
	if light_val <= 0:
		tiles_per_sec *= ambush_speed_mult # +30% speed in darkness
	if is_rallied():
		tiles_per_sec *= RALLY_SPEED_MULT # +25% speed from apex_alpha roar
	return tiles_per_sec * float(GameConstants.TILE_SIZE)


# ---------------------------------------------------------------------------
# Spatial & Throttled AStarGrid2D Pathfinding
# ---------------------------------------------------------------------------

func sync_tile_pos() -> void:
	var ts: float = float(GameConstants.TILE_SIZE)
	tile_pos = Vector2i(int(floorf(pos.x / ts)), int(floorf(pos.y / ts)))


func update_path(grid, dest_tile: Vector2i, force: bool = false) -> bool:
	if grid == null or not active:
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
	if path.size() > 1 and path[0] == tile_pos:
		path_index = 1
	else:
		path_index = 0
	return not path.is_empty()


func step_along_path(dt: float, grid, light_val: int) -> bool:
	# Returns true if arrived at final destination (or no path remaining).
	prev_pos = pos
	if not active or dt <= 0.0:
		return true
	if path_index >= path.size():
		return true

	var tile_mult: float = 1.0
	if grid != null:
		tile_mult = float(grid.get_haul_multiplier(tile_pos))
	var remaining: float = get_effective_speed(light_val, tile_mult) * dt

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
# Serialization (Pool-safe instance restore)
# ---------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var path_data: Array = []
	for p in path:
		path_data.append([p.x, p.y])
	return {
		"pool_index": pool_index,
		"id": id,
		"active": active,
		"species_id": species_id,
		"category": category,
		"is_mutated": is_mutated,
		"is_boss": is_boss,
		"hp": hp,
		"max_hp": max_hp,
		"base_speed": base_speed,
		"damage": damage,
		"attack_cooldown": attack_cooldown,
		"attack_interval": attack_interval,
		"attack_range_tiles": attack_range_tiles,
		"wall_damage_mult": wall_damage_mult,
		"physical_dr": physical_dr,
		"fire_vuln_mult": fire_vuln_mult,
		"ambush_speed_mult": ambush_speed_mult,
		"can_camouflage": can_camouflage,
		"camouflaged": camouflaged,
		"camouflage_reveal_dist": camouflage_reveal_dist,
		"poison_on_hit": poison_on_hit,
		"poison_dps": poison_dps,
		"poison_duration": poison_duration,
		"death_burst_spore": death_burst_spore,
		"death_spore_radius": death_spore_radius,
		"death_spore_duration": death_spore_duration,
		"death_spore_infection": death_spore_infection,
		"roar_cooldown": roar_cooldown,
		"roar_interval": roar_interval,
		"rally_buff_timer": rally_buff_timer,
		"drop_table": drop_table.duplicate(),
		"pos": [pos.x, pos.y],
		"prev_pos": [prev_pos.x, prev_pos.y],
		"tile_pos": [tile_pos.x, tile_pos.y],
		"facing": [facing.x, facing.y],
		"target_type": target_type,
		"target_id": target_id,
		"target_tile": [target_tile.x, target_tile.y],
		"path": path_data,
		"path_index": path_index,
		"state": state,
	}


func from_dict(d: Dictionary) -> void:
	# Restores directly into this existing pool object without allocating a new instance.
	var saved_pool_idx: int = pool_index
	reset_for_pool()
	pool_index = int(d.get("pool_index", saved_pool_idx))
	id = int(d.get("id", -1))
	active = bool(d.get("active", false))
	species_id = str(d.get("species_id", ""))
	category = str(d.get("category", "normal"))
	is_mutated = bool(d.get("is_mutated", category == "mutated"))
	is_boss = bool(d.get("is_boss", category == "boss"))
	hp = float(d.get("hp", 0.0))
	max_hp = float(d.get("max_hp", hp))
	base_speed = float(d.get("base_speed", 1.0))
	damage = float(d.get("damage", 5.0))
	attack_cooldown = maxf(0.0, float(d.get("attack_cooldown", 0.0)))
	attack_interval = maxf(0.2, float(d.get("attack_interval", 1.2)))
	attack_range_tiles = float(d.get("attack_range_tiles", 1.1))
	wall_damage_mult = float(d.get("wall_damage_mult", 1.0))
	physical_dr = clampf(float(d.get("physical_dr", 0.0)), 0.0, 0.90)
	fire_vuln_mult = float(d.get("fire_vuln_mult", 1.0))
	ambush_speed_mult = float(d.get("ambush_speed_mult", 1.30))
	can_camouflage = bool(d.get("can_camouflage", false))
	camouflaged = bool(d.get("camouflaged", false))
	camouflage_reveal_dist = float(d.get("camouflage_reveal_dist", CAMOUFLAGE_REVEAL_TILES))
	poison_on_hit = bool(d.get("poison_on_hit", false))
	poison_dps = float(d.get("poison_dps", 0.0))
	poison_duration = float(d.get("poison_duration", 0.0))
	death_burst_spore = bool(d.get("death_burst_spore", false))
	death_spore_radius = int(d.get("death_spore_radius", 1))
	death_spore_duration = float(d.get("death_spore_duration", 6.0))
	death_spore_infection = float(d.get("death_spore_infection", 15.0))
	roar_cooldown = maxf(0.0, float(d.get("roar_cooldown", 0.0)))
	roar_interval = maxf(1.0, float(d.get("roar_interval", 12.0)))
	rally_buff_timer = maxf(0.0, float(d.get("rally_buff_timer", 0.0)))

	var raw_drops: Variant = d.get("drop_table", {})
	if raw_drops is Dictionary:
		drop_table = raw_drops.duplicate()

	var pos_arr: Variant = d.get("pos", [0.0, 0.0])
	if pos_arr is Array and pos_arr.size() >= 2:
		pos = Vector2(float(pos_arr[0]), float(pos_arr[1]))
	var prev_arr: Variant = d.get("prev_pos", [pos.x, pos.y])
	if prev_arr is Array and prev_arr.size() >= 2:
		prev_pos = Vector2(float(prev_arr[0]), float(prev_arr[1]))
	else:
		prev_pos = pos
	var tile_arr: Variant = d.get("tile_pos", [0, 0])
	if tile_arr is Array and tile_arr.size() >= 2:
		tile_pos = Vector2i(int(tile_arr[0]), int(tile_arr[1]))
	else:
		sync_tile_pos()
	var facing_arr: Variant = d.get("facing", [-1.0, 0.0])
	if facing_arr is Array and facing_arr.size() >= 2:
		facing = Vector2(float(facing_arr[0]), float(facing_arr[1]))

	target_type = str(d.get("target_type", "none"))
	target_id = int(d.get("target_id", -1))
	var target_arr: Variant = d.get("target_tile", [-1, -1])
	if target_arr is Array and target_arr.size() >= 2:
		target_tile = Vector2i(int(target_arr[0]), int(target_arr[1]))

	path.clear()
	var path_arr: Variant = d.get("path", [])
	if path_arr is Array:
		for pt in path_arr:
			if pt is Array and pt.size() >= 2:
				path.append(Vector2i(int(pt[0]), int(pt[1])))
	path_index = clampi(int(d.get("path_index", 0)), 0, path.size())
	state = int(d.get("state", GameConstants.EnemyState.IDLE))
