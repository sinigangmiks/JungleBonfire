class_name CombatSystem
extends RefCounted

const MAX_SPORE_CLOUDS: int = 24
const MAX_CORPSES: int = 40
const SPORE_DURATION: float = 6.0
const SPORE_INFECTION: float = 15.0
const CORPSE_TTL: float = 45.0
const CORPSE_HARVEST_INFECTION: float = 10.0
const TILE_PX: float = float(GameConstants.TILE_SIZE)

var spore_clouds: Array[Dictionary] = []
var corpses: Array[Dictionary] = []

var _next_cloud_id: int = 1
var _next_corpse_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func reset() -> void:
	spore_clouds.clear()
	corpses.clear()
	_next_cloud_id = 1
	_next_corpse_id = 1


var _guard_dmg_mult: float = 1.0


func tick(
	dt: float,
	villagers: Array,
	buildings: Array,
	grid: JungleGridMap,
	time_light: TimeLightSystem,
	pool: EntityPool,
	phase: int,
	economy: EconomySystem,
	guard_dmg_mult: float = 1.0
) -> Array[Dictionary]:
	_guard_dmg_mult = guard_dmg_mult
	var events: Array[Dictionary] = []

	var living_villagers: Array = []
	var villager_by_id: Dictionary = {}
	for v_var in villagers:
		if v_var == null or v_var.state == GameConstants.VillagerState.DEAD:
			continue
		living_villagers.append(v_var)
		villager_by_id[v_var.id] = v_var

	var building_by_id: Dictionary = {}
	var campfire: JungleBuilding = null
	var retreat_targets: Array[JungleBuilding] = []
	for b_var in buildings:
		if b_var == null:
			continue
		building_by_id[b_var.id] = b_var
		if b_var.built:
			if b_var.type == GameConstants.BuildingType.CAMPFIRE:
				campfire = b_var
				retreat_targets.append(b_var)
			elif b_var.type == GameConstants.BuildingType.QUARANTINE_BED:
				retreat_targets.append(b_var)

	var active_enemies: Array = pool.get_active_enemies()

	# 1. Tick spore clouds (3x3 toxic zones, 6s duration, +15 infection)
	_tick_spore_clouds(dt, living_villagers, events)

	# 2. Tick corpses (45s TTL)
	_tick_corpses(dt, events)

	# 3. Tick watchtowers & spike traps
	_tick_defensive_buildings(dt, buildings, active_enemies, grid, pool, events)

	# 4. Villager guard AI doctrines & combat
	_tick_villager_combat(
		dt, living_villagers, active_enemies, building_by_id,
		campfire, retreat_targets, grid, time_light, pool, phase, events
	)

	# 5. Enemy AI (camouflage, rally roar, target selection, attacks)
	_tick_enemy_ai(
		dt, active_enemies, living_villagers, buildings, campfire,
		grid, time_light, pool, economy, events
	)

	# 6. Pooled projectiles (cap 40)
	_tick_projectiles(dt, pool, living_villagers, active_enemies, buildings, grid, events)

	# 7. Pooled floating damage labels (cap 30)
	_tick_labels(dt, pool)

	return events


func _tick_spore_clouds(dt: float, living_villagers: Array, events: Array[Dictionary]) -> void:
	for i in range(spore_clouds.size() - 1, -1, -1):
		var cloud: Dictionary = spore_clouds[i]
		cloud["remaining"] = float(cloud.get("remaining", 0.0)) - dt
		var center: Vector2i = cloud["center_tile"]
		var radius: int = int(cloud.get("radius", 1))
		var infected_ids: Array = cloud.get("infected_ids", [])

		for v_var in living_villagers:
			var v: JungleVillager = v_var
			if abs(v.tile_pos.x - center.x) <= radius and abs(v.tile_pos.y - center.y) <= radius:
				if not infected_ids.has(v.id):
					infected_ids.append(v.id)
					v.apply_infection(SPORE_INFECTION, false)
					events.append({
						"type": "spore_exposure",
						"villager_id": v.id,
						"amount": SPORE_INFECTION,
						"tile": v.tile_pos,
					})
		cloud["infected_ids"] = infected_ids

		if float(cloud["remaining"]) <= 0.0:
			spore_clouds.remove_at(i)


func _tick_corpses(dt: float, events: Array[Dictionary]) -> void:
	for i in range(corpses.size() - 1, -1, -1):
		var c: Dictionary = corpses[i]
		var rem: float = float(c.get("remaining", c.get("ttl", 0.0))) - dt
		c["remaining"] = rem
		c["ttl"] = rem
		if rem <= 0.0 or bool(c.get("harvested", false)):
			if rem <= 0.0:
				events.append({"type": "corpse_expired", "corpse_id": int(c["id"]), "species_id": str(c["species_id"])})
			corpses.remove_at(i)


func _tick_defensive_buildings(
	dt: float,
	buildings: Array,
	active_enemies: Array,
	grid: JungleGridMap,
	pool: EntityPool,
	events: Array[Dictionary]
) -> void:
	if active_enemies.is_empty():
		for b_var in buildings:
			if b_var != null and b_var.cooldown > 0.0:
				b_var.cooldown = maxf(0.0, b_var.cooldown - dt)
		return

	for b_var in buildings:
		if b_var == null or not b_var.built:
			continue
		if b_var.cooldown > 0.0:
			b_var.cooldown = maxf(0.0, b_var.cooldown - dt)

		if b_var.type == GameConstants.BuildingType.WATCHTOWER:
			if b_var.cooldown > 0.0:
				continue
			var is_choke: bool = grid.is_chokepoint(b_var.tile_pos)
			var w_def: Dictionary = GameConstants.BUILDING_DEFS.get(GameConstants.BuildingType.WATCHTOWER, {})
			var base_range_tiles: float = float(w_def.get("base_range_tiles", 6.0))
			var r_mult: float = b_var.range_mult if b_var.range_mult > 1.0 else (1.25 if is_choke else 1.0)
			var range_tiles: float = base_range_tiles * r_mult
			var c_bonus: float = b_var.crit_bonus if b_var.crit_bonus > 0.0 else (0.15 if is_choke else 0.0)
			var crit_chance: float = 0.10 + c_bonus
			var tower_pos: Vector2 = grid.tile_to_world(b_var.tile_pos)
			var range_px: float = range_tiles * TILE_PX

			var target: JungleEnemy = _find_nearest_enemy(tower_pos, active_enemies, range_px, false)
			if target != null:
				var manned_bonus: float = 1.35 if not b_var.worker_ids.is_empty() else 1.0
				var dmg: float = 14.0 * manned_bonus
				if _rng.randf() < crit_chance:
					dmg *= 1.75
				var dir: Vector2 = (target.pos - tower_pos).normalized()
				var proj: Dictionary = pool.acquire_projectile(
					"arrow", tower_pos, dir * 280.0, target.id,
					dmg, false, b_var.fuel > 0.0, 1.0, 1.6, true
				)
				if not proj.is_empty():
					b_var.cooldown = 1.15 if not b_var.worker_ids.is_empty() else 1.55
					events.append({"type": "tower_shot", "building_id": b_var.id, "target_id": target.id})

		elif b_var.type == GameConstants.BuildingType.SPIKE_TRAP:
			if b_var.cooldown > 0.0:
				continue
			var trap_pos: Vector2 = grid.tile_to_world(b_var.tile_pos)
			var hit_any: bool = false
			for e_var in active_enemies:
				var e: JungleEnemy = e_var
				if not e.active or e.state == GameConstants.EnemyState.DEAD:
					continue
				if e.pos.distance_to(trap_pos) <= TILE_PX * 0.72:
					hit_any = true
					_apply_damage_to_enemy(e, 14.0, false, false, grid, pool, events)
					b_var.take_damage(4.0)
			if hit_any:
				b_var.cooldown = 1.6
				if b_var.hp <= 0.0:
					events.append({"type": "building_destroyed", "building_id": b_var.id, "building_type": b_var.type, "tile": b_var.tile_pos})


func _tick_villager_combat(
	dt: float,
	living_villagers: Array,
	active_enemies: Array,
	building_by_id: Dictionary,
	campfire: JungleBuilding,
	retreat_targets: Array[JungleBuilding],
	grid: JungleGridMap,
	time_light: TimeLightSystem,
	pool: EntityPool,
	_phase: int,
	events: Array[Dictionary]
) -> void:
	var camp_tile: Vector2i = campfire.tile_pos if campfire != null else Vector2i(20, 20)

	for v_var in living_villagers:
		var v: JungleVillager = v_var
		if v.attack_cooldown > 0.0:
			v.attack_cooldown = maxf(0.0, v.attack_cooldown - dt)

		var hp_ratio: float = v.health / maxf(1.0, v.max_health)
		var retreat_threshold: float = v.get_retreat_hp_threshold()

		# RETREAT_AT_HP doctrine (< 30% HP, adjusted higher for SKITTISH)
		if v.guard_doctrine == GameConstants.GuardDoctrine.RETREAT_AT_HP and hp_ratio < retreat_threshold:
			v.state = GameConstants.VillagerState.RETREAT
			var safe_tile: Vector2i = _pick_retreat_tile(v.pos, retreat_targets, camp_tile, grid)
			v.update_path(grid, safe_tile, false)
			v.step_along_path(dt, grid)
			continue
		elif hp_ratio < retreat_threshold * 0.85 and v.active_role == GameConstants.Role.GUARD:
			# Safety fallback for wounded non-RETREAT guards
			v.state = GameConstants.VillagerState.RETREAT
			var safe_tile2: Vector2i = _pick_retreat_tile(v.pos, retreat_targets, camp_tile, grid)
			v.update_path(grid, safe_tile2, false)
			v.step_along_path(dt, grid)
			continue

		var is_guard: bool = (v.active_role == GameConstants.Role.GUARD)
		if not is_guard:
			# Self-defense if an enemy is right next to a non-guard
			var close_threat: JungleEnemy = _find_nearest_enemy(v.pos, active_enemies, TILE_PX * 1.4, false)
			if close_threat != null and v.attack_cooldown <= 0.0:
				_villager_attack_enemy(v, close_threat, grid, pool, events)
			continue

		v.state = GameConstants.VillagerState.GUARD
		var target_enemy: JungleEnemy = null
		var post_tile: Vector2i = camp_tile
		if v.assigned_building_id != -1 and building_by_id.has(v.assigned_building_id):
			post_tile = building_by_id[v.assigned_building_id].tile_pos

		match v.guard_doctrine:
			GameConstants.GuardDoctrine.HOLD_PERIMETER:
				var post_world: Vector2 = grid.tile_to_world(post_tile)
				target_enemy = _find_nearest_enemy_near_anchor(post_world, active_enemies, 3.0 * TILE_PX)
				if target_enemy == null:
					if v.tile_pos.distance_to(post_tile) > 1.2:
						v.update_path(grid, post_tile, false)
						v.step_along_path(dt, grid)

			GameConstants.GuardDoctrine.PATROL_PATH:
				var a_tile: Vector2i = post_tile
				var b_tile: Vector2i = camp_tile
				if v.patrol_target_a_id != -1 and building_by_id.has(v.patrol_target_a_id):
					a_tile = building_by_id[v.patrol_target_a_id].tile_pos
				if v.patrol_target_b_id != -1 and building_by_id.has(v.patrol_target_b_id):
					b_tile = building_by_id[v.patrol_target_b_id].tile_pos
				target_enemy = _find_nearest_enemy(v.pos, active_enemies, 2.8 * TILE_PX, false)
				if target_enemy == null:
					var dest: Vector2i = b_tile if v.patrol_going_to_b else a_tile
					if v.tile_pos == dest or v.pos.distance_to(grid.tile_to_world(dest)) < TILE_PX * 0.7:
						v.patrol_going_to_b = not v.patrol_going_to_b
						dest = b_tile if v.patrol_going_to_b else a_tile
					v.update_path(grid, dest, false)
					v.step_along_path(dt, grid)

			GameConstants.GuardDoctrine.INTERCEPT:
				# Engage closest threat inside lit zone ONLY; drop chase if it leaves light
				target_enemy = _find_nearest_lit_enemy(v.pos, active_enemies, 9.0 * TILE_PX, time_light)
				if target_enemy == null:
					if v.tile_pos.distance_to(camp_tile) > 2.5:
						v.update_path(grid, camp_tile, false)
						v.step_along_path(dt, grid)

			GameConstants.GuardDoctrine.RETREAT_AT_HP:
				var anchor: Vector2 = grid.tile_to_world(post_tile)
				target_enemy = _find_nearest_enemy_near_anchor(anchor, active_enemies, 4.5 * TILE_PX)
				if target_enemy == null and v.tile_pos.distance_to(post_tile) > 1.5:
					v.update_path(grid, post_tile, false)
					v.step_along_path(dt, grid)

		if target_enemy != null:
			var dist_px: float = v.pos.distance_to(target_enemy.pos)
			var attack_range_px: float = (4.2 if v.is_ranged() else 1.25) * TILE_PX
			if dist_px <= attack_range_px:
				if v.attack_cooldown <= 0.0:
					_villager_attack_enemy(v, target_enemy, grid, pool, events)
			else:
				v.update_path(grid, target_enemy.tile_pos, false)
				v.step_along_path(dt, grid)


func _villager_attack_enemy(
	v: JungleVillager,
	target: JungleEnemy,
	grid: JungleGridMap,
	pool: EntityPool,
	events: Array[Dictionary]
) -> void:
	v.facing = (target.pos - v.pos).normalized()
	var is_fire: bool = v.uses_fire()
	var is_pierce: bool = v.is_armor_piercing()

	if v.is_ranged():
		var proj: Dictionary = pool.acquire_projectile(
			"dart", v.pos, v.facing * 260.0, target.id,
			v.get_ranged_damage() * _guard_dmg_mult, is_pierce, is_fire, 1.0, 1.3, true
		)
		if not proj.is_empty():
			v.attack_cooldown = 1.05
			return

	var dmg: float = v.get_melee_damage() * _guard_dmg_mult
	_apply_damage_to_enemy(target, dmg, is_fire, is_pierce, grid, pool, events)
	v.attack_cooldown = 0.95
	v.gain_xp(2.0)


func _tick_enemy_ai(
	dt: float,
	active_enemies: Array,
	living_villagers: Array,
	buildings: Array,
	campfire: JungleBuilding,
	grid: JungleGridMap,
	time_light: TimeLightSystem,
	pool: EntityPool,
	_economy: EconomySystem,
	events: Array[Dictionary]
) -> void:
	for e_var in active_enemies:
		var e: JungleEnemy = e_var
		if not e.active or e.state == GameConstants.EnemyState.DEAD:
			continue

		e.tick_timers(dt)

		var light_val: int = time_light.get_light_at(e.tile_pos)

		# Update camouflage for stalker_jaguar
		var nearest_v_dist_tiles: float = 99.0
		for v_var in living_villagers:
			var d_t: float = e.pos.distance_to(v_var.pos) / TILE_PX
			if d_t < nearest_v_dist_tiles:
				nearest_v_dist_tiles = d_t
		e.update_camouflage(light_val, nearest_v_dist_tiles)

		# Boss roar rallies nearby fauna + dynamic phase minion summons (70% & 35% HP!)
		if e.is_boss and e.species_id == "apex_alpha":
			var hp_ratio: float = e.hp / maxf(e.max_hp, 1.0)
			if hp_ratio <= 0.70 and hp_ratio > 0.35 and not bool(e.drop_table.get("_summon_70", false)):
				e.drop_table["_summon_70"] = true
				for _sm in range(2):
					var mn: JungleEnemy = pool.acquire_enemy()
					if mn != null:
						mn.init_from_species(mn.id, "spore_boar" if _sm == 0 else "stalker_jaguar", e.tile_pos, 1.0)
				events.append({"type": "boss_roar", "enemy_id": e.id, "rallied": 2})
			elif hp_ratio <= 0.35 and not bool(e.drop_table.get("_summon_35", false)):
				e.drop_table["_summon_35"] = true
				for _sm in range(2):
					var mn2: JungleEnemy = pool.acquire_enemy()
					if mn2 != null:
						mn2.init_from_species(mn2.id, "acid_spitter" if _sm == 0 else "swarm", e.tile_pos, 1.0)
				events.append({"type": "boss_roar", "enemy_id": e.id, "rallied": 2})
			if e.roar_cooldown <= 0.0:
				e.roar_cooldown = e.roar_interval if e.roar_interval > 0.0 else 12.0
				var rallied: int = 0
				for other_var in active_enemies:
					var other: JungleEnemy = other_var
					if other.active and other.id != e.id and other.pos.distance_to(e.pos) <= 8.0 * TILE_PX:
						other.rally_buff_timer = 6.0
						rallied += 1
				events.append({"type": "boss_roar", "enemy_id": e.id, "rallied": rallied})

		# Target acquisition by species AI
		var target_villager: JungleVillager = null
		var target_building: JungleBuilding = null

		match e.species_id:
			"boar", "armored_ape":
				target_building = _find_nearest_outer_building(e.pos, buildings, grid, e.species_id == "boar")
				if target_building == null:
					target_villager = _find_nearest_villager(e.pos, living_villagers)
			"jaguar", "stalker_jaguar":
				target_villager = _find_isolated_villager(e.pos, living_villagers, campfire, grid)
				if target_villager == null:
					target_building = _find_nearest_outer_building(e.pos, buildings, grid, false)
			"acid_spitter":
				target_building = _find_nearest_wall_or_building(e.pos, buildings, grid)
				if target_building == null:
					target_villager = _find_nearest_villager(e.pos, living_villagers)
			_:
				target_villager = _find_nearest_villager(e.pos, living_villagers)
				if target_villager == null:
					target_building = _find_nearest_outer_building(e.pos, buildings, grid, false)

		var dest_pos: Vector2 = e.pos
		var dest_tile: Vector2i = e.tile_pos
		var has_target: bool = false

		if target_villager != null:
			dest_pos = target_villager.pos
			dest_tile = target_villager.tile_pos
			e.target_type = "villager"
			e.target_id = target_villager.id
			has_target = true
		elif target_building != null:
			dest_pos = grid.tile_to_world(target_building.tile_pos)
			dest_tile = target_building.tile_pos
			e.target_type = "building"
			e.target_id = target_building.id
			has_target = true
		else:
			e.target_type = "none"
			e.target_id = -1

		if not has_target:
			continue

		var dist_tiles: float = e.pos.distance_to(dest_pos) / TILE_PX
		var range_tiles: float = maxf(1.15, e.attack_range_tiles)

		# Smart independent fauna tactics:
		# 1) Stalker Jaguar retreats into darkness (<50% HP while exposed) to re-cloak and ambush again!
		if e.species_id == "stalker_jaguar" and light_val > 0 and (e.hp / maxf(e.max_hp, 1.0)) < 0.50:
			var away_dir: Vector2 = (e.pos - dest_pos).normalized()
			if away_dir.length_squared() < 0.01:
				away_dir = Vector2.LEFT
			var flee_tile: Vector2i = grid.world_to_tile(e.pos + away_dir * TILE_PX * 3.0)
			flee_tile.x = clampi(flee_tile.x, 1, GameConstants.GRID_SIZE - 2)
			flee_tile.y = clampi(flee_tile.y, 1, GameConstants.GRID_SIZE - 2)
			e.state = GameConstants.EnemyState.FLEE
			e.update_path(grid, flee_tile, false)
			e.step_along_path(dt, grid, light_val)
			continue

		# 2) Acid Spitter kites backward if a villager closes within 2.2 tiles!
		if e.species_id == "acid_spitter" and target_villager != null and dist_tiles < 2.2:
			var kdir: Vector2 = (e.pos - target_villager.pos).normalized()
			var kite_tile: Vector2i = grid.world_to_tile(e.pos + kdir * TILE_PX * 2.5)
			kite_tile.x = clampi(kite_tile.x, 1, GameConstants.GRID_SIZE - 2)
			kite_tile.y = clampi(kite_tile.y, 1, GameConstants.GRID_SIZE - 2)
			if grid.is_walkable(kite_tile):
				e.update_path(grid, kite_tile, false)
				e.step_along_path(dt, grid, light_val)
				if e.attack_cooldown <= 0.0:
					_enemy_execute_attack(e, target_villager, target_building, dest_pos, grid, pool, events)
				continue

		if dist_tiles <= range_tiles:
			e.state = GameConstants.EnemyState.ATTACK
			if e.attack_cooldown <= 0.0:
				_enemy_execute_attack(e, target_villager, target_building, dest_pos, grid, pool, events)
		else:
			e.state = GameConstants.EnemyState.STALK if e.camouflaged else GameConstants.EnemyState.SEEK
			e.update_path(grid, dest_tile, false)
			e.step_along_path(dt, grid, light_val)


func _enemy_execute_attack(
	e: JungleEnemy,
	target_villager: JungleVillager,
	target_building: JungleBuilding,
	target_pos: Vector2,
	grid: JungleGridMap,
	pool: EntityPool,
	events: Array[Dictionary]
) -> void:
	var buff_mult: float = 1.2 if e.rally_buff_timer > 0.0 else 1.0
	var dmg: float = float(e.damage) * buff_mult

	if e.species_id == "acid_spitter":
		var dir: Vector2 = (target_pos - e.pos).normalized()
		var t_id: int = target_villager.id if target_villager != null else (target_building.id if target_building != null else -1)
		var proj: Dictionary = pool.acquire_projectile(
			"acid", e.pos, dir * 210.0, t_id,
			dmg, false, false, e.wall_damage_mult, 1.6, false
		)
		if not proj.is_empty():
			e.attack_cooldown = e.attack_interval
			return

	if target_villager != null:
		var dodge: float = target_villager.get_dodge_chance()
		if _rng.randf() < dodge:
			_spawn_label(pool, target_villager.pos + Vector2(0, -14), "DODGE", Color(0.75, 0.92, 1.0))
			e.attack_cooldown = e.attack_interval
			return
		var dealt: float = target_villager.take_damage(dmg)
		_spawn_label(pool, target_villager.pos + Vector2(0, -14), "-%d" % int(round(dealt)), Color(1.0, 0.35, 0.35))
		events.append({
			"type": "villager_hit",
			"villager_id": target_villager.id,
			"enemy_id": e.id,
			"damage": dealt,
		})
		if e.species_id == "viper":
			target_villager.apply_poison(2.0, 8.0)
			events.append({"type": "poison_applied", "villager_id": target_villager.id})
		if target_villager.state == GameConstants.VillagerState.DEAD:
			events.append({"type": "villager_died", "villager_id": target_villager.id, "name": target_villager.display_name})
		e.attack_cooldown = e.attack_interval
		return

	if target_building != null:
		var b_dmg: float = dmg
		if target_building.type == GameConstants.BuildingType.WALL:
			b_dmg *= e.wall_damage_mult
		var destroyed: bool = target_building.take_damage(b_dmg)
		_spawn_label(pool, grid.tile_to_world(target_building.tile_pos) + Vector2(0, -16), "-%d" % int(round(b_dmg)), Color(1.0, 0.65, 0.28))
		events.append({
			"type": "building_hit",
			"building_id": target_building.id,
			"damage": b_dmg,
			"destroyed": destroyed,
		})
		if destroyed:
			events.append({
				"type": "building_destroyed",
				"building_id": target_building.id,
				"building_type": target_building.type,
				"tile": target_building.tile_pos,
			})
		e.attack_cooldown = e.attack_interval


func _tick_projectiles(
	dt: float,
	pool: EntityPool,
	living_villagers: Array,
	active_enemies: Array,
	buildings: Array,
	grid: JungleGridMap,
	events: Array[Dictionary]
) -> void:
	var projs: Array = pool.get_active_projectiles()
	for p_var in projs:
		var p: Dictionary = p_var
		p["life"] = float(p.get("life", 0.0)) - dt
		if float(p["life"]) <= 0.0:
			pool.release_projectile(p)
			continue
		var pos: Vector2 = p["pos"] + p["vel"] * dt
		p["pos"] = pos

		if bool(p.get("from_player", true)):
			for e_var in active_enemies:
				var e: JungleEnemy = e_var
				if not e.active or e.state == GameConstants.EnemyState.DEAD:
					continue
				if pos.distance_to(e.pos) <= TILE_PX * 0.55:
					_apply_damage_to_enemy(
						e,
						float(p.get("dmg", 10.0)),
						bool(p.get("fire", false)),
						bool(p.get("pierce", false)),
						grid,
						pool,
						events
					)
					pool.release_projectile(p)
					break
		else:
			var hit: bool = false
			for v_var in living_villagers:
				var v: JungleVillager = v_var
				if pos.distance_to(v.pos) <= TILE_PX * 0.55:
					var dealt: float = v.take_damage(float(p.get("dmg", 10.0)))
					_spawn_label(pool, v.pos + Vector2(0, -14), "-%d" % int(round(dealt)), Color(0.70, 1.0, 0.30))
					events.append({"type": "villager_hit", "villager_id": v.id, "damage": dealt})
					if v.state == GameConstants.VillagerState.DEAD:
						events.append({"type": "villager_died", "villager_id": v.id, "name": v.display_name})
					pool.release_projectile(p)
					hit = true
					break
			if not hit:
				for b_var in buildings:
					var b: JungleBuilding = b_var
					if b == null or not b.built:
						continue
					var bp: Vector2 = grid.tile_to_world(b.tile_pos)
					if pos.distance_to(bp) <= TILE_PX * 0.60:
						var bdmg: float = float(p.get("dmg", 10.0))
						if b.type == GameConstants.BuildingType.WALL:
							bdmg *= float(p.get("wall_mult", 1.0))
						var dest: bool = b.take_damage(bdmg)
						_spawn_label(pool, bp + Vector2(0, -16), "-%d" % int(round(bdmg)), Color(0.68, 0.96, 0.25))
						events.append({"type": "building_hit", "building_id": b.id, "damage": bdmg, "destroyed": dest})
						if dest:
							events.append({"type": "building_destroyed", "building_id": b.id, "building_type": b.type, "tile": b.tile_pos})
						pool.release_projectile(p)
						break


func _tick_labels(dt: float, pool: EntityPool) -> void:
	for lbl_var in pool.get_active_labels():
		var lbl: Dictionary = lbl_var
		lbl["life"] = float(lbl.get("life", 0.0)) - dt
		if float(lbl["life"]) <= 0.0:
			pool.release_label(lbl)
			continue
		lbl["pos"] = lbl["pos"] + lbl["vel"] * dt


func _apply_damage_to_enemy(
	e: JungleEnemy,
	raw_dmg: float,
	is_fire: bool,
	is_pierce: bool,
	grid: JungleGridMap,
	pool: EntityPool,
	events: Array[Dictionary]
) -> void:
	var res: Dictionary = e.take_damage(raw_dmg, is_fire, is_pierce)
	var actual: float = float(res.get("actual_dmg", raw_dmg))
	var col: Color = Color(1.0, 0.88, 0.35)
	if is_fire:
		col = Color(1.0, 0.52, 0.20)
	elif is_pierce:
		col = Color(0.55, 0.95, 1.0)
	_spawn_label(pool, e.pos + Vector2(0, -14), "%d" % int(round(actual)), col)

	if bool(res.get("killed", false)):
		var death_tile: Vector2i = e.tile_pos
		var death_pos: Vector2 = e.pos
		var sp_id: String = e.species_id
		var was_mutated: bool = e.is_mutated
		var was_boss: bool = e.is_boss

		var burst: Variant = res.get("death_spore_burst", {})
		if (burst is Dictionary and not burst.is_empty()) or sp_id == "spore_boar":
			_spawn_spore_cloud(death_tile, events)

		_spawn_corpse(sp_id, death_tile, death_pos, was_mutated, was_boss, grid)
		events.append({
			"type": "enemy_killed",
			"enemy_id": e.id,
			"species_id": sp_id,
			"tile": death_tile,
			"is_mutated": was_mutated,
			"is_boss": was_boss,
		})
		pool.release_enemy(e)


func _spawn_spore_cloud(center_tile: Vector2i, events: Array[Dictionary]) -> void:
	if spore_clouds.size() >= MAX_SPORE_CLOUDS:
		spore_clouds.pop_front()
	var cid: int = _next_cloud_id
	_next_cloud_id += 1
	spore_clouds.append({
		"id": cid,
		"center_tile": center_tile,
		"radius": 1, # 3x3 area
		"remaining": SPORE_DURATION,
		"max_duration": SPORE_DURATION,
		"infection_amount": SPORE_INFECTION,
		"infected_ids": [],
	})
	events.append({
		"type": "spore_cloud_spawned",
		"cloud_id": cid,
		"tile": center_tile,
		"duration": SPORE_DURATION,
	})


func _spawn_corpse(
	species_id: String,
	tile: Vector2i,
	pos: Vector2,
	is_mutated: bool,
	is_boss: bool,
	grid: JungleGridMap
) -> void:
	if corpses.size() >= MAX_CORPSES:
		corpses.pop_front()
	var yields: Dictionary = _get_corpse_yields(species_id, is_mutated, is_boss)
	var cid: int = _next_corpse_id
	_next_corpse_id += 1
	corpses.append({
		"id": cid,
		"species_id": species_id,
		"tile_pos": tile,
		"pos": pos if pos != Vector2.ZERO else grid.tile_to_world(tile),
		"is_mutated": is_mutated,
		"is_boss": is_boss,
		"remaining": CORPSE_TTL,
		"ttl": CORPSE_TTL,
		"max_ttl": CORPSE_TTL,
		"yields": yields,
		"harvested": false,
	})


func _get_corpse_yields(species_id: String, is_mutated: bool, is_boss: bool) -> Dictionary:
	match species_id:
		"apex_alpha":
			return {"spore_core": 1, "chitin_plate": 3, "glow_gland": 2}
		"spore_boar":
			return {"glow_gland": 2, "chitin_plate": 1}
		"stalker_jaguar":
			return {"glow_gland": 1, "venom_sac": 1}
		"acid_spitter":
			return {"venom_sac": 2, "chitin_plate": 1}
		"armored_ape":
			return {"chitin_plate": 3}
		"viper":
			return {"venom_sac": 1}
		"boar":
			return {"fish": 1}
		_:
			if is_boss:
				return {"spore_core": 1, "chitin_plate": 2}
			if is_mutated:
				return {"chitin_plate": 1, "glow_gland": 1}
			return {"vines": 1}


func harvest_corpse(corpse_id: int, villager: JungleVillager, economy: EconomySystem) -> Dictionary:
	var idx: int = -1
	for i in range(corpses.size()):
		if int(corpses[i]["id"]) == corpse_id:
			idx = i
			break
	if idx == -1:
		return {"ok": false, "reason": "Corpse not found or expired."}

	var c: Dictionary = corpses[idx]
	var yields: Dictionary = c.get("yields", {})
	var is_hazard: bool = bool(c.get("is_mutated", false)) or bool(c.get("is_boss", false))
	var salve_used: bool = false
	var infection_applied: float = 0.0

	if is_hazard and villager != null:
		if villager.has_trait(GameConstants.Trait.VENOM_RESISTANT):
			infection_applied = 0.0
		elif economy.consume_resource("salve", 1):
			salve_used = true
			infection_applied = 0.0
		else:
			villager.apply_infection(CORPSE_HARVEST_INFECTION, true)
			infection_applied = CORPSE_HARVEST_INFECTION

	for res_k in yields.keys():
		var amt: int = int(yields[res_k])
		economy.add_resource(str(res_k), amt)

	corpses.remove_at(idx)
	return {
		"ok": true,
		"species_id": str(c.get("species_id", "")),
		"yields": yields.duplicate(),
		"salve_used": salve_used,
		"infection_applied": infection_applied,
	}


func get_corpse_at_tile(tile: Vector2i) -> Dictionary:
	for c in corpses:
		if c["tile_pos"] == tile and not bool(c.get("harvested", false)):
			return c
	return {}


func get_corpse_by_id(corpse_id: int) -> Dictionary:
	for c in corpses:
		if int(c["id"]) == corpse_id:
			return c
	return {}


func _spawn_label(pool: EntityPool, pos: Vector2, text: String, color: Color) -> void:
	pool.acquire_label(pos, text, color, Vector2(0.0, -24.0), 0.85)


func _find_nearest_enemy(origin: Vector2, enemies: Array, max_dist_px: float, include_camo: bool) -> JungleEnemy:
	var best: JungleEnemy = null
	var best_d: float = max_dist_px
	for e_var in enemies:
		var e: JungleEnemy = e_var
		if not e.active or e.state == GameConstants.EnemyState.DEAD:
			continue
		if e.camouflaged and not include_camo:
			continue
		var d: float = origin.distance_to(e.pos)
		if d <= best_d:
			best_d = d
			best = e
	return best


func _find_nearest_enemy_near_anchor(anchor: Vector2, enemies: Array, max_dist_px: float) -> JungleEnemy:
	return _find_nearest_enemy(anchor, enemies, max_dist_px, false)


func _find_nearest_lit_enemy(origin: Vector2, enemies: Array, max_dist_px: float, time_light: TimeLightSystem) -> JungleEnemy:
	var best: JungleEnemy = null
	var best_d: float = max_dist_px
	for e_var in enemies:
		var e: JungleEnemy = e_var
		if not e.active or e.state == GameConstants.EnemyState.DEAD:
			continue
		if time_light.get_light_at(e.tile_pos) <= 0:
			continue
		var d: float = origin.distance_to(e.pos)
		if d <= best_d:
			best_d = d
			best = e
	return best


func _find_nearest_villager(origin: Vector2, villagers: Array) -> JungleVillager:
	var best: JungleVillager = null
	var best_d: float = INF
	for v_var in villagers:
		var d: float = origin.distance_to(v_var.pos)
		if d < best_d:
			best_d = d
			best = v_var
	return best


func _find_isolated_villager(origin: Vector2, villagers: Array, campfire: JungleBuilding, grid: JungleGridMap) -> JungleVillager:
	var best: JungleVillager = null
	var best_score: float = INF
	var camp_pos: Vector2 = grid.tile_to_world(campfire.tile_pos) if campfire != null else Vector2(640, 640)
	for v_var in villagers:
		var dist_self: float = origin.distance_to(v_var.pos)
		var dist_camp: float = v_var.pos.distance_to(camp_pos)
		var score: float = dist_self - dist_camp * 0.45
		if v_var.active_role == GameConstants.Role.GATHER:
			score -= 80.0
		if score < best_score:
			best_score = score
			best = v_var
	return best


func _find_nearest_outer_building(origin: Vector2, buildings: Array, grid: JungleGridMap, prefer_wall: bool) -> JungleBuilding:
	var best: JungleBuilding = null
	var best_score: float = INF
	for b_var in buildings:
		var b: JungleBuilding = b_var
		if b == null or not b.built or b.type == GameConstants.BuildingType.SPIKE_TRAP:
			continue
		var bp: Vector2 = grid.tile_to_world(b.tile_pos)
		var score: float = origin.distance_to(bp)
		if prefer_wall and b.type == GameConstants.BuildingType.WALL:
			score *= 0.68
		if score < best_score:
			best_score = score
			best = b
	return best


func _find_nearest_wall_or_building(origin: Vector2, buildings: Array, grid: JungleGridMap) -> JungleBuilding:
	return _find_nearest_outer_building(origin, buildings, grid, true)


func _pick_retreat_tile(origin: Vector2, targets: Array[JungleBuilding], fallback: Vector2i, grid: JungleGridMap) -> Vector2i:
	var best_tile: Vector2i = fallback
	var best_d: float = INF
	for b in targets:
		var d: float = origin.distance_to(grid.tile_to_world(b.tile_pos))
		if d < best_d:
			best_d = d
			best_tile = b.tile_pos
	return best_tile


func to_dict() -> Dictionary:
	var ser_clouds: Array[Dictionary] = []
	for c in spore_clouds:
		var ct: Vector2i = c["center_tile"]
		ser_clouds.append({
			"id": int(c["id"]),
			"cx": ct.x,
			"cy": ct.y,
			"radius": int(c["radius"]),
			"remaining": float(c["remaining"]),
			"max_duration": float(c["max_duration"]),
			"infection_amount": float(c["infection_amount"]),
			"infected_ids": c.get("infected_ids", []).duplicate(),
		})
	var ser_corpses: Array[Dictionary] = []
	for co in corpses:
		var tp: Vector2i = co["tile_pos"]
		var pp: Vector2 = co["pos"]
		ser_corpses.append({
			"id": int(co["id"]),
			"species_id": str(co["species_id"]),
			"tx": tp.x,
			"ty": tp.y,
			"px": pp.x,
			"py": pp.y,
			"is_mutated": bool(co["is_mutated"]),
			"is_boss": bool(co["is_boss"]),
			"remaining": float(co["remaining"]),
			"max_ttl": float(co["max_ttl"]),
			"yields": co["yields"].duplicate(true),
			"harvested": bool(co.get("harvested", false)),
		})
	return {
		"spore_clouds": ser_clouds,
		"corpses": ser_corpses,
		"next_cloud_id": _next_cloud_id,
		"next_corpse_id": _next_corpse_id,
	}


func from_dict(d: Dictionary) -> void:
	spore_clouds.clear()
	corpses.clear()
	if d.has("spore_clouds") and d["spore_clouds"] is Array:
		for raw_c in d["spore_clouds"]:
			if raw_c is Dictionary:
				spore_clouds.append({
					"id": int(raw_c.get("id", 1)),
					"center_tile": Vector2i(int(raw_c.get("cx", 20)), int(raw_c.get("cy", 20))),
					"radius": int(raw_c.get("radius", 1)),
					"remaining": float(raw_c.get("remaining", 4.0)),
					"max_duration": float(raw_c.get("max_duration", SPORE_DURATION)),
					"infection_amount": float(raw_c.get("infection_amount", SPORE_INFECTION)),
					"infected_ids": raw_c.get("infected_ids", []).duplicate(),
				})
	if d.has("corpses") and d["corpses"] is Array:
		for raw_co in d["corpses"]:
			if raw_co is Dictionary:
				var rem_load: float = float(raw_co.get("remaining", raw_co.get("ttl", 30.0)))
				corpses.append({
					"id": int(raw_co.get("id", 1)),
					"species_id": str(raw_co.get("species_id", "boar")),
					"tile_pos": Vector2i(int(raw_co.get("tx", 20)), int(raw_co.get("ty", 20))),
					"pos": Vector2(float(raw_co.get("px", 640.0)), float(raw_co.get("py", 640.0))),
					"is_mutated": bool(raw_co.get("is_mutated", false)),
					"is_boss": bool(raw_co.get("is_boss", false)),
					"remaining": rem_load,
					"ttl": rem_load,
					"max_ttl": float(raw_co.get("max_ttl", CORPSE_TTL)),
					"yields": raw_co.get("yields", {}).duplicate(true),
					"harvested": bool(raw_co.get("harvested", false)),
				})
	_next_cloud_id = maxi(1, int(d.get("next_cloud_id", 1)))
	_next_corpse_id = maxi(1, int(d.get("next_corpse_id", 1)))
