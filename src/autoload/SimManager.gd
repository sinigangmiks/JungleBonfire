extends Node

const TICK_DT: float = GameConstants.TICK_DT
const MAX_FRAME_DELTA: float = 0.05

signal state_ticked(sim_time: float)
signal day_phase_changed(phase: int, day_number: int)
signal resource_changed()
signal selection_changed(kind: String, id: int, tile: Vector2i)
signal log_message(text: String, severity: String)
signal villager_updated(id: int)
signal expedition_updated()
signal game_over(reason: String)
signal light_grid_updated()
signal impact_fx(kind: String, pos: Vector2, intensity: float)
signal objective_updated()
signal victory_reached(stats: Dictionary)

var sim_speed: float = 1.0
var is_paused: bool = false
var is_game_over: bool = false
var sim_time: float = 0.0
var tick_alpha: float = 0.0

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var world_seed: int = 0

var grid: JungleGridMap
var pool: EntityPool
var time_light: TimeLightSystem
var economy: EconomySystem
var combat: CombatSystem
var spawner: SpawnSystem
var expedition: JungleExpedition
var objectives: ObjectiveSystem
var audio: AudioSystem

var villagers: Array[JungleVillager] = []
var buildings: Array[JungleBuilding] = []
var ambient_deer: Array[Dictionary] = []

var selected_kind: String = ""
var selected_id: int = -1
var selected_tile: Vector2i = Vector2i(-1, -1)

var _accumulator: float = 0.0
var _next_villager_id: int = 1
var _next_building_id: int = 1
var _last_dusk_telegraph: String = ""
var _chapter_check_timer: float = 0.0


func _ready() -> void:
	audio = AudioSystem.new()
	audio.attach(self)
	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_scene.find("WorldSimMain") == -1:
		new_game(-1)


func _process(delta: float) -> void:
	if audio != null and time_light != null:
		audio.update_ambience(time_light.phase, time_light.weather, delta)
	if is_game_over or time_light == null or grid == null:
		return
	var clamped_delta: float = minf(delta, MAX_FRAME_DELTA)
	if is_paused or sim_speed <= 0.0:
		tick_alpha = 1.0
		return

	_accumulator += clamped_delta * sim_speed
	# Prevent runaway catch-up spiral if app resumes after backgrounding
	if _accumulator > TICK_DT * 3.0:
		_accumulator = TICK_DT * 3.0

	var stepped: bool = false
	while _accumulator >= TICK_DT:
		_accumulator -= TICK_DT
		_sim_tick(TICK_DT)
		stepped = true

	tick_alpha = clampf(_accumulator / TICK_DT, 0.0, 1.0)
	if stepped:
		state_ticked.emit(sim_time)


func new_game(seed_val: int = -1) -> void:
	if seed_val >= 0:
		world_seed = seed_val
	else:
		rng.randomize()
		world_seed = rng.randi_range(1, 9999999)
	rng.seed = world_seed

	is_game_over = false
	is_paused = false
	sim_speed = 1.0
	sim_time = 0.0
	_accumulator = 0.0
	tick_alpha = 0.0
	_next_villager_id = 1
	_next_building_id = 1
	_last_dusk_telegraph = ""
	_chapter_check_timer = 0.0

	villagers.clear()
	buildings.clear()
	ambient_deer.clear()
	selected_kind = ""
	selected_id = -1
	selected_tile = Vector2i(-1, -1)

	grid = JungleGridMap.new()
	grid.generate(world_seed)

	pool = EntityPool.new()
	time_light = TimeLightSystem.new()
	time_light.reset(world_seed)

	economy = EconomySystem.new()
	economy.init_starter_resources()

	combat = CombatSystem.new()
	combat.reset()

	spawner = SpawnSystem.new()
	spawner.reset()

	expedition = JungleExpedition.new()

	var keep_best: bool = (objectives != null)
	if objectives == null:
		objectives = ObjectiveSystem.new()
	objectives.reset(keep_best)

	if audio == null:
		audio = AudioSystem.new()
		audio.attach(self)

	_setup_starter_clearing()
	_init_ambient_deer()
	objectives.evaluate_chapters(time_light.day_number, buildings, villagers, economy)

	time_light.rebuild_light_grid(buildings)
	light_grid_updated.emit()
	resource_changed.emit()
	day_phase_changed.emit(time_light.phase, time_light.day_number)
	selection_changed.emit(selected_kind, selected_id, selected_tile)
	expedition_updated.emit()
	objective_updated.emit()
	log_message.emit("Day 1 begins. Keep the bonfire lit and prepare for dusk.", "info")


func _setup_starter_clearing() -> void:
	var center: Vector2i = Vector2i(GameConstants.GRID_SIZE / 2, GameConstants.GRID_SIZE / 2)

	# Campfire at clearing center
	var camp: JungleBuilding = _create_building_internal(GameConstants.BuildingType.CAMPFIRE, center, true)
	camp.fuel = camp.max_fuel

	# Starter Hut nearby
	var hut_tile: Vector2i = _find_clear_tile_near(center + Vector2i(-2, -1), 3)
	_create_building_internal(GameConstants.BuildingType.HUT, hut_tile, true)

	# Starter Timber Camp near ironwood (or clearing edge)
	var timber_tile: Vector2i = _find_ironwood_adjacent_tile(center)
	var timber: JungleBuilding = _create_building_internal(GameConstants.BuildingType.TIMBER_CAMP, timber_tile, true)
	timber.apply_adjacency_bonuses(grid)

	# Starter mud paths connecting campfire to hut and timber camp
	for t in [
		center + Vector2i(-1, 0),
		center + Vector2i(-2, 0),
		center + Vector2i(1, 0),
		center + Vector2i(0, 1),
		center + Vector2i(0, -1),
	]:
		if grid.in_bounds(t) and grid.get_tile(t) == GameConstants.TileType.CLEARING:
			grid.place_path(t, GameConstants.TileType.MUD_PATH)

	# Create 5 procedural starter villagers with varied day/night roles
	var role_presets: Array[Dictionary] = [
		{"day": GameConstants.Role.GATHER, "night": GameConstants.Role.REST, "building": timber.id, "doctrine": GameConstants.GuardDoctrine.HOLD_PERIMETER},
		{"day": GameConstants.Role.GATHER, "night": GameConstants.Role.REST, "building": -1, "doctrine": GameConstants.GuardDoctrine.RETREAT_AT_HP},
		{"day": GameConstants.Role.BUILD, "night": GameConstants.Role.GUARD, "building": camp.id, "doctrine": GameConstants.GuardDoctrine.INTERCEPT},
		{"day": GameConstants.Role.CRAFT, "night": GameConstants.Role.REST, "building": -1, "doctrine": GameConstants.GuardDoctrine.HOLD_PERIMETER},
		{"day": GameConstants.Role.GUARD, "night": GameConstants.Role.GUARD, "building": camp.id, "doctrine": GameConstants.GuardDoctrine.HOLD_PERIMETER},
	]

	for i in range(role_presets.size()):
		var vid: int = _next_villager_id
		_next_villager_id += 1
		var v: JungleVillager = JungleVillager.create_procedural(vid, rng)
		var spawn_offset: Vector2i = Vector2i((i % 3) - 1, (i / 3) + 1)
		v.tile_pos = _find_clear_tile_near(center + spawn_offset, 2)
		v.pos = grid.tile_to_world(v.tile_pos)
		v.prev_pos = v.pos
		v.target_tile = v.tile_pos
		var preset: Dictionary = role_presets[i]
		v.day_role = int(preset["day"])
		v.night_role = int(preset["night"])
		v.guard_doctrine = int(preset["doctrine"])
		v.set_role_for_phase(time_light.phase)

		# Give starter equipment to make early defense intuitive
		if i == 0:
			v.tool = "stone_axe"
		elif i == 2:
			v.weapon = "fire_torch"
		elif i == 4:
			v.weapon = "wood_spear"

		villagers.append(v)

		var target_bid: int = int(preset["building"])
		if target_bid != -1:
			var b: JungleBuilding = get_building_by_id(target_bid)
			if b != null and b.has_worker_slot():
				b.assign_worker(v.id)
				v.assigned_building_id = b.id


func _sim_tick(dt: float) -> void:
	sim_time += dt

	# 1. Time & Weather
	var time_ev: Dictionary = time_light.tick(dt)
	if bool(time_ev.get("phase_changed", false)):
		var new_phase: int = int(time_ev["new_phase"])
		for v in villagers:
			if v.state != GameConstants.VillagerState.DEAD:
				v.set_role_for_phase(new_phase)
		day_phase_changed.emit(new_phase, time_light.day_number)

		if bool(time_ev.get("dusk_started", false)):
			_last_dusk_telegraph = time_light.get_dusk_telegraph(time_light.day_number)
			var sev: String = "danger" if (time_light.day_number % 7 == 0) else "warn"
			log_message.emit(_last_dusk_telegraph, sev)
			audio.play("dusk", -9.0)
			if time_light.day_number % 7 == 0:
				audio.play("alert", -6.0)
		elif bool(time_ev.get("night_started", false)):
			log_message.emit("Night %d descends! Keep fires burning." % time_light.day_number, "warn")

	if bool(time_ev.get("weather_changed", false)):
		log_message.emit("Weather shifted to %s." % time_light.get_weather_name(), "info")

	if bool(time_ev.get("new_day", false)):
		_handle_new_day()

	# 2. Rebuild cached light grid ONLY if dirty
	if time_light.light_dirty:
		time_light.rebuild_light_grid(buildings)
		light_grid_updated.emit()

	# 3. Villager needs, movement, building/healing AI + peaceful ambient deer
	_tick_villagers(dt)
	_tick_ambient_deer(dt)

	# 4. Economy & Fuel
	var fuel_tech_mult: float = objectives.get_fuel_mult() if objectives != null else 1.0
	var eco_events: Array[Dictionary] = economy.tick_production(dt, villagers, buildings, grid, time_light.weather, fuel_tech_mult)
	var eco_dirty: bool = false
	for ev in eco_events:
		var t: String = str(ev.get("type", ""))
		match t:
			"harvest", "refine_complete":
				eco_dirty = true
			"craft_complete":
				eco_dirty = true
				var crafted_id: String = str(ev["item_id"])
				var crafted_amt: int = int(ev["amount"])
				if crafted_id == "salve" and objectives != null and objectives.get_salve_craft_bonus() > 0:
					var bonus_s: int = objectives.get_salve_craft_bonus()
					economy.add_resource("salve", bonus_s)
					crafted_amt += bonus_s
				log_message.emit("Crafted %dx %s." % [crafted_amt, crafted_id], "good")
				audio.play("upgrade", -11.0)
				_check_objectives()
			"fuel_transition":
				time_light.mark_light_dirty()
				if not bool(ev.get("lit", false)):
					log_message.emit("A light source ran out of fuel!", "danger")
					audio.play("alert", -8.0)
			"fuel_low":
				log_message.emit("Fuel running low (<25%%)!", "warn")
	if eco_dirty:
		resource_changed.emit()

	# 5. Night wave spawning (adaptive wave director using defense score)
	var spawn_events: Array[Dictionary] = spawner.tick(
		dt, time_light.phase, time_light.day_number, time_light.weather,
		grid, time_light, pool, rng, get_defense_score()
	)
	for sev in spawn_events:
		if str(sev.get("type", "")) == "enemy_spawned" and bool(sev.get("is_boss", false)):
			log_message.emit("APEX ALPHA has entered the clearing!", "danger")
			audio.play("boss_roar", -4.0)
			impact_fx.emit("boss_roar", grid.tile_to_world(sev.get("tile", Vector2i(20, 20))), 1.0)

	# 6. Combat, AI doctrines, towers, traps, projectiles, labels, spore clouds, corpses
	var guard_tech_mult: float = objectives.get_guard_dmg_mult() if objectives != null else 1.0
	var combat_events: Array[Dictionary] = combat.tick(
		dt, villagers, buildings, grid, time_light, pool, time_light.phase, economy, guard_tech_mult
	)
	for cev in combat_events:
		match str(cev.get("type", "")):
			"building_destroyed":
				var d_tile: Vector2i = cev.get("tile", Vector2i(20, 20))
				impact_fx.emit("destroy", grid.tile_to_world(d_tile), 0.9)
				audio.play("hit", -5.0)
				_handle_building_destroyed(int(cev["building_id"]))
			"villager_died":
				var dead_vid: int = int(cev["villager_id"])
				for b in buildings:
					if b != null:
						b.remove_worker(dead_vid)
						b.remove_patient(dead_vid)
				log_message.emit("%s has fallen!" % str(cev.get("name", "Villager")), "danger")
				audio.play("alert", -6.0)
				villager_updated.emit(dead_vid)
			"boss_roar":
				log_message.emit("Apex Alpha roars, rallying nearby fauna!", "danger")
				audio.play("boss_roar", -4.0)
				impact_fx.emit("boss_roar", Vector2(640.0, 640.0), 0.85)
			"spore_exposure":
				if objectives != null and objectives.get_spore_infection_mult() < 1.0:
					var sp_v: JungleVillager = get_villager_by_id(int(cev.get("villager_id", -1)))
					if sp_v != null and sp_v.state != GameConstants.VillagerState.DEAD:
						var refund_inf: float = float(cev.get("amount", 15.0)) * (1.0 - objectives.get_spore_infection_mult())
						sp_v.cure_infection(refund_inf)
				log_message.emit("A villager inhaled toxic spores!", "warn")
			"spore_cloud_spawned":
				var st: Vector2i = cev.get("tile", Vector2i(20, 20))
				impact_fx.emit("spore_burst", grid.tile_to_world(st), 0.7)
				audio.play("spore_burst", -7.0)
			"tower_shot":
				audio.play("hit", -14.0)
			"enemy_killed":
				var k_mut: bool = bool(cev.get("is_mutated", false))
				var k_boss: bool = bool(cev.get("is_boss", false))
				if objectives != null:
					objectives.record_enemy_kill(k_mut, k_boss)
				var kt: Vector2i = cev.get("tile", Vector2i(20, 20))
				impact_fx.emit("crit" if (k_boss or k_mut) else "hit", grid.tile_to_world(kt), 1.0 if k_boss else (0.55 if k_mut else 0.3))
				audio.play("crit" if (k_boss or k_mut) else "hit", -7.0 if k_boss else -11.0)
				if k_boss:
					log_message.emit("Apex Alpha defeated! Harvest the corpse for a Spore Core.", "good")
					_check_objectives()

	# 7. Active expedition tick
	if expedition != null:
		var exp_events: Array[Dictionary] = expedition.tick(dt, time_light.phase, time_light.weather, rng)
		if not exp_events.is_empty():
			for eev in exp_events:
				_handle_expedition_event(eev)
			expedition_updated.emit()

	# 8. Rebuild light grid immediately if fuel ran out or building destroyed this tick
	if time_light.light_dirty:
		time_light.rebuild_light_grid(buildings)
		light_grid_updated.emit()

	# 8b. Periodic lightweight objective evaluation (every 2.0s)
	_chapter_check_timer += dt
	if _chapter_check_timer >= 2.0:
		_chapter_check_timer = 0.0
		_check_objectives()

	# 9. Check failure condition (all villagers dead)
	if _count_living_villagers() <= 0 and not is_game_over:
		is_game_over = true
		is_paused = true
		audio.play("gameover", -5.0)
		log_message.emit("The clearing has fallen silent. Game Over.", "danger")
		game_over.emit("All villagers perished.")


func _tick_villagers(dt: float) -> void:
	var camp: JungleBuilding = get_campfire()
	var camp_tile: Vector2i = camp.tile_pos if camp != null else Vector2i(20, 20)

	var fed_any: bool = false
	for v in villagers:
		if v.state == GameConstants.VillagerState.DEAD:
			continue

		var in_quarantine: bool = false
		if v.assigned_building_id != -1:
			var ab: JungleBuilding = get_building_by_id(v.assigned_building_id)
			if ab != null and ab.type == GameConstants.BuildingType.QUARANTINE_BED:
				in_quarantine = true

		var is_resting: bool = (v.active_role == GameConstants.Role.REST or v.state == GameConstants.VillagerState.SLEEP or v.state == GameConstants.VillagerState.HEAL)
		v.tick_needs(dt, is_resting, in_quarantine)

		# Feed hungry villagers automatically from rations or fish
		if v.hunger < 35.0:
			if economy.consume_resource("ration", 1):
				v.hunger = minf(100.0, v.hunger + 38.0)
				fed_any = true
			elif economy.consume_resource("fish", 1):
				v.hunger = minf(100.0, v.hunger + 20.0)
				fed_any = true

		# Autonomous self-preservation & camp care (smart independent villagers!):
		# 1) Auto-use salve during fever crisis (infection >= 50)
		if v.infection >= GameConstants.FEVER_INFECTION_THRESHOLD and economy.get_count("salve") >= 1:
			if economy.consume_resource("salve", 1):
				v.cure_infection(45.0)
				v.poison_timer = 0.0
				fed_any = true
				log_message.emit("%s used a salve to fight off fever." % v.display_name, "good")

		# 2) Auto-refuel nearby starving fire sources (<30% fuel) when wood is available
		if v.active_role != GameConstants.Role.GUARD and economy.get_count("wood") >= 2:
			for fb in buildings:
				if fb != null and fb.built and fb.max_fuel > 0.0 and fb.get_fuel_ratio() < 0.30 and v.tile_pos.distance_to(fb.tile_pos) <= 2.2:
					if economy.consume_resource("wood", 2):
						if fb.add_fuel(35.0):
							time_light.mark_light_dirty()
						fed_any = true
						break

		# 3) Auto-seek quarantine bed if seriously infected (>=35) and not guarding
		if v.infection >= 35.0 and v.active_role != GameConstants.Role.GUARD and v.state != GameConstants.VillagerState.HEAL:
			for qb in buildings:
				if qb != null and qb.built and qb.type == GameConstants.BuildingType.QUARANTINE_BED:
					v.state = GameConstants.VillagerState.HEAL
					v.update_path(grid, qb.tile_pos, false)
					v.step_along_path(dt, grid)
					break

		# 4) Auto-harvest safe mutated corpse during DAY if VENOM_RESISTANT or camp has salves
		if time_light.phase == GameConstants.DayPhase.DAY and v.active_role == GameConstants.Role.GATHER and combat != null and not combat.corpses.is_empty():
			var can_safe: bool = v.has_trait(GameConstants.Trait.VENOM_RESISTANT) or economy.get_count("salve") >= 2
			if can_safe:
				for cp in combat.corpses:
					var ctp: Vector2i = cp.get("tile_pos", Vector2i(-1, -1))
					if ctp.x >= 0 and v.tile_pos.distance_to(ctp) <= 1.8:
						harvest_corpse(int(cp.get("id", -1)), v.id)
						break

		# Skip movement override if CombatSystem is controlling guard/retreat this tick
		if v.active_role == GameConstants.Role.GUARD or v.state == GameConstants.VillagerState.RETREAT:
			if v.state == GameConstants.VillagerState.RETREAT and v.health / maxf(1.0, v.max_health) > 0.65:
				v.state = GameConstants.VillagerState.IDLE
			continue

		match v.active_role:
			GameConstants.Role.REST:
				v.state = GameConstants.VillagerState.SLEEP
				v.update_path(grid, camp_tile, false)
				v.step_along_path(dt, grid)
			GameConstants.Role.HEAL:
				v.state = GameConstants.VillagerState.HEAL
				var q_tile: Vector2i = camp_tile
				for b in buildings:
					if b.built and b.type == GameConstants.BuildingType.QUARANTINE_BED:
						q_tile = b.tile_pos
						break
				v.update_path(grid, q_tile, false)
				v.step_along_path(dt, grid)
			GameConstants.Role.BUILD:
				var site: JungleBuilding = _find_unbuilt_building()
				if site != null:
					v.state = GameConstants.VillagerState.WORK
					if v.tile_pos.distance_to(site.tile_pos) <= 1.6:
						site.build_progress = minf(1.0, site.build_progress + dt * 0.22)
						if site.build_progress >= 1.0:
							site.built = true
							site.apply_adjacency_bonuses(grid)
							if site.light_radius > 0:
								time_light.mark_light_dirty()
							log_message.emit("Construction complete!", "good")
					else:
						v.update_path(grid, site.tile_pos, false)
						v.step_along_path(dt, grid)
				else:
					v.state = GameConstants.VillagerState.IDLE
			GameConstants.Role.GATHER, GameConstants.Role.CRAFT:
				v.state = GameConstants.VillagerState.WORK
				if v.assigned_building_id != -1:
					var wb: JungleBuilding = get_building_by_id(v.assigned_building_id)
					if wb != null and v.tile_pos.distance_to(wb.tile_pos) > 1.8:
						v.update_path(grid, wb.tile_pos, false)
						v.step_along_path(dt, grid)
	if fed_any:
		resource_changed.emit()


func _handle_new_day() -> void:
	log_message.emit("Dawn breaks on Day %d." % time_light.day_number, "good")
	audio.play("dawn", -9.0)

	# Build occupied dictionary so encroachment never overwrites buildings or villagers
	var occupied: Dictionary = {}
	for b in buildings:
		occupied[b.tile_pos] = true
	for v in villagers:
		if v.state != GameConstants.VillagerState.DEAD:
			occupied[v.tile_pos] = true

	var reclaimed: Array[Vector2i] = grid.process_daily_encroachment(
		time_light.weather, time_light.light_grid, occupied, rng
	)
	if not reclaimed.is_empty():
		log_message.emit("Jungle reclaimed %d unlit clearing tile(s)." % reclaimed.size(), "warn")

	# Evaluate chapters & roll lively dawn event
	if objectives != null:
		_check_objectives()
		var daily_ev: Dictionary = objectives.roll_daily_event(time_light.day_number, time_light.weather, rng)
		if not daily_ev.is_empty():
			log_message.emit("%s: %s" % [str(daily_ev.get("title", "Event")), str(daily_ev.get("text", ""))], str(daily_ev.get("severity", "info")))
			if daily_ev.has("rewards") and daily_ev["rewards"] is Dictionary:
				var r_dict: Dictionary = daily_ev["rewards"]
				for rk in r_dict.keys():
					economy.add_resource(str(rk), int(r_dict[rk]))
				resource_changed.emit()
			var morale_b: float = float(daily_ev.get("morale_bonus", 0.0))
			if morale_b > 0.0:
				for mv in villagers:
					if mv.state != GameConstants.VillagerState.DEAD:
						mv.adjust_morale(morale_b)

	# Dawn wanderer recruitment if morale >= 65 and housing allows (3 + hut_count * 2, cap 16)
	var hut_count: int = 0
	for hb in buildings:
		if hb.built and hb.type == GameConstants.BuildingType.HUT:
			hut_count += 1
	var max_pop: int = mini(16, 3 + hut_count * 2)
	var living_now: int = _count_living_villagers()
	var avg_morale: float = _get_average_morale()
	if living_now < max_pop and avg_morale >= 65.0 and rng.randf() < 0.35:
		var camp: JungleBuilding = get_campfire()
		var spawn_center: Vector2i = camp.tile_pos if camp != null else Vector2i(20, 20)
		var nid: int = _next_villager_id
		_next_villager_id += 1
		var nv: JungleVillager = JungleVillager.create_procedural(nid, rng)
		nv.tile_pos = _find_clear_tile_near(spawn_center + Vector2i(1, 1), 3)
		nv.pos = grid.tile_to_world(nv.tile_pos)
		nv.prev_pos = nv.pos
		nv.target_tile = nv.tile_pos
		nv.set_role_for_phase(time_light.phase)
		villagers.append(nv)
		villager_updated.emit(nv.id)
		audio.play("upgrade", -8.0)
		log_message.emit("A wanderer arrived at dawn! %s joined the camp." % nv.display_name, "good")

	# Daily auto-save on dawn
	if SaveManager != null and SaveManager.has_method("save_game"):
		SaveManager.save_game()


func _handle_building_destroyed(building_id: int) -> void:
	for i in range(buildings.size() - 1, -1, -1):
		var b: JungleBuilding = buildings[i]
		if b.id == building_id:
			for wid in b.worker_ids:
				var w: JungleVillager = get_villager_by_id(wid)
				if w != null and w.assigned_building_id == building_id:
					w.assigned_building_id = -1
			grid.set_tile_blocked(b.tile_pos, false)
			if b.light_radius > 0:
				time_light.mark_light_dirty()
			buildings.remove_at(i)
			log_message.emit("A building was destroyed!", "danger")
			if selected_kind == "building" and selected_id == building_id:
				clear_selection()
			return


func _handle_expedition_event(eev: Dictionary) -> void:
	var msg: String = str(eev.get("message", ""))
	if not msg.is_empty():
		log_message.emit(msg, str(eev.get("severity", "info")))
	var res_dirty: bool = false
	if eev.has("rewards") and eev["rewards"] is Dictionary:
		var rewards: Dictionary = eev["rewards"]
		for k in rewards.keys():
			economy.add_resource(str(k), int(rewards[k]))
		res_dirty = true
	if str(eev.get("type", "")) == "completed":
		if objectives != null:
			objectives.record_expedition_completed()
		var food_refund: int = int(eev.get("food_refund", 0))
		var salves_refund: int = int(eev.get("salves_refund", 0))
		if food_refund > 0:
			economy.add_resource("ration", food_refund)
			res_dirty = true
		if salves_refund > 0:
			economy.add_resource("salve", salves_refund)
			res_dirty = true
		if eev.has("crew_injuries") and eev["crew_injuries"] is Dictionary:
			var injuries: Dictionary = eev["crew_injuries"]
			for cid_var in injuries.keys():
				var v: JungleVillager = get_villager_by_id(int(cid_var))
				if v == null or v.state == GameConstants.VillagerState.DEAD:
					continue
				var inj: Dictionary = injuries[cid_var]
				var dmg_amt: float = float(inj.get("damage", 0.0))
				var inf_amt: float = float(inj.get("infection", 0.0))
				if dmg_amt > 0.0:
					v.take_damage(dmg_amt)
				if inf_amt > 0.0:
					v.apply_infection(inf_amt, false)
				villager_updated.emit(v.id)
		var rescued_count: int = int(eev.get("rescued_villagers", 0))
		if rescued_count > 0:
			var camp: JungleBuilding = get_campfire()
			var spawn_center: Vector2i = camp.tile_pos if camp != null else Vector2i(20, 20)
			for _i in range(rescued_count):
				var nid: int = _next_villager_id
				_next_villager_id += 1
				var nv: JungleVillager = JungleVillager.create_procedural(nid, rng)
				nv.tile_pos = _find_clear_tile_near(spawn_center + Vector2i(0, 1), 3)
				nv.pos = grid.tile_to_world(nv.tile_pos)
				nv.prev_pos = nv.pos
				nv.target_tile = nv.tile_pos
				nv.set_role_for_phase(time_light.phase)
				villagers.append(nv)
				villager_updated.emit(nv.id)
				log_message.emit("Rescued %s joined the camp!" % nv.display_name, "good")
		_check_objectives()
	if res_dirty:
		resource_changed.emit()


# --- Speed & Selection API ---

func get_interp_alpha() -> float:
	return tick_alpha


func set_speed(mult: float) -> void:
	if mult <= 0.0:
		is_paused = true
		sim_speed = 0.0
	else:
		is_paused = false
		sim_speed = clampf(mult, 0.5, 4.0)


func toggle_pause() -> void:
	if is_paused or sim_speed <= 0.0:
		is_paused = false
		sim_speed = 1.0
	else:
		is_paused = true
		sim_speed = 0.0


func select_entity(kind: String, id: int, tile: Vector2i = Vector2i(-1, -1)) -> void:
	selected_kind = kind
	selected_id = id
	selected_tile = tile
	selection_changed.emit(selected_kind, selected_id, selected_tile)


func clear_selection() -> void:
	selected_kind = ""
	selected_id = -1
	selected_tile = Vector2i(-1, -1)
	selection_changed.emit("", -1, Vector2i(-1, -1))


func select_at_world_pos(world_pos: Vector2) -> void:
	var tile: Vector2i = grid.world_to_tile(world_pos)
	if not grid.in_bounds(tile):
		clear_selection()
		return

	# Priority 1: Villager
	var best_v: JungleVillager = null
	var best_d: float = float(GameConstants.TILE_SIZE) * 0.72
	for v in villagers:
		if v.state == GameConstants.VillagerState.DEAD:
			continue
		var d: float = v.pos.distance_to(world_pos)
		if d <= best_d:
			best_d = d
			best_v = v
	if best_v != null:
		select_entity("villager", best_v.id, best_v.tile_pos)
		return

	# Priority 2: Corpse harvest node
	var corpse: Dictionary = combat.get_corpse_at_tile(tile)
	if not corpse.is_empty():
		select_entity("corpse", int(corpse["id"]), tile)
		return

	# Priority 3: Building
	var b: JungleBuilding = get_building_at_tile(tile)
	if b != null:
		select_entity("building", b.id, tile)
		return

	# Priority 4: Terrain tile
	select_entity("tile", -1, tile)


# --- World & Building Commands ---

func clear_overgrowth(tile: Vector2i) -> bool:
	if not grid.in_bounds(tile):
		return false
	var tt: int = grid.get_tile(tile)
	if tt != GameConstants.TileType.OVERGROWTH and tt != GameConstants.TileType.IRONWOOD:
		return false
	var cleared: bool = false
	if tt == GameConstants.TileType.IRONWOOD:
		cleared = grid.set_tile(tile, GameConstants.TileType.CLEARING, true)
	else:
		cleared = grid.clear_overgrowth(tile)
	if cleared:
		var wood_gain: int = 4 if tt == GameConstants.TileType.IRONWOOD else 2
		economy.add_resource("wood", wood_gain)
		economy.add_resource("vines", 1)
		resource_changed.emit()
		log_message.emit("Cleared tile (+%d wood, +1 vine)." % wood_gain, "info")
		return true
	return false


func place_path(tile: Vector2i, tile_type: int) -> bool:
	if not grid.in_bounds(tile):
		return false
	var cost: Dictionary = {"wood": 2, "clay": 1} if tile_type == GameConstants.TileType.MUD_PATH else {"treated_wood": 2, "wood": 2}
	if not economy.consume_cost(cost):
		log_message.emit("Insufficient resources for path.", "warn")
		return false
	if grid.place_path(tile, tile_type):
		resource_changed.emit()
		log_message.emit("Path laid.", "info")
		return true
	# Refund if invalid tile
	for k in cost.keys():
		economy.add_resource(str(k), int(cost[k]))
	return false


func place_building(building_type: int, tile: Vector2i) -> bool:
	if not grid.in_bounds(tile):
		return false
	if get_building_at_tile(tile) != null:
		log_message.emit("Tile already occupied by a building.", "warn")
		return false
	var tt: int = grid.get_tile(tile)
	if tt == GameConstants.TileType.OVERGROWTH:
		log_message.emit("Clear overgrowth before building here.", "warn")
		return false
	if building_type == GameConstants.BuildingType.DOCK:
		if not grid.is_adjacent_to_tile(tile, GameConstants.TileType.RIVER) and tt != GameConstants.TileType.RIVER:
			log_message.emit("Dock must be placed along a river bank.", "warn")
			return false
	elif tt == GameConstants.TileType.RIVER:
		log_message.emit("Cannot build directly on water.", "warn")
		return false

	var cost: Dictionary = _get_building_cost(building_type)
	if not economy.consume_cost(cost):
		log_message.emit("Not enough resources to build.", "warn")
		return false

	var b: JungleBuilding = _create_building_internal(building_type, tile, true)
	b.apply_adjacency_bonuses(grid)
	if b.light_radius > 0:
		time_light.mark_light_dirty()
		time_light.rebuild_light_grid(buildings)
		light_grid_updated.emit()

	if objectives != null:
		objectives.record_building_built()
	audio.play("build", -7.0)
	impact_fx.emit("build", grid.tile_to_world(tile), 0.25)
	resource_changed.emit()
	log_message.emit("Built structure at (%d, %d)." % [tile.x, tile.y], "good")
	select_entity("building", b.id, tile)
	_check_objectives()
	return true


func upgrade_building(building_id: int) -> bool:
	var b: JungleBuilding = get_building_by_id(building_id)
	if b == null or not b.built:
		return false
	var cost: Dictionary = b.get_upgrade_cost()
	if cost.is_empty():
		log_message.emit("Building is already at max level (Lv.3).", "info")
		return false
	if not economy.consume_cost(cost):
		log_message.emit("Insufficient resources to upgrade.", "warn")
		return false
	if b.upgrade(grid):
		if b.light_radius > 0:
			time_light.mark_light_dirty()
			time_light.rebuild_light_grid(buildings)
			light_grid_updated.emit()
		if objectives != null:
			objectives.record_building_upgraded()
		audio.play("upgrade", -6.0)
		impact_fx.emit("upgrade", grid.tile_to_world(b.tile_pos), 0.35)
		resource_changed.emit()
		log_message.emit("Upgraded building to Lv.%d!" % b.level, "good")
		selection_changed.emit(selected_kind, selected_id, selected_tile)
		_check_objectives()
		return true
	return false


func unlock_tech(tech_id: String) -> bool:
	if objectives == null or objectives.has_tech(tech_id):
		return false
	var cost: Dictionary = {}
	var t_name: String = tech_id.replace("_", " ").capitalize()
	if GameConstants.TECH_DEFS.has(tech_id):
		var tdef: Dictionary = GameConstants.TECH_DEFS[tech_id]
		cost = tdef.get("cost", {}).duplicate()
		t_name = str(tdef.get("name", t_name))
	else:
		return false
	if not economy.consume_cost(cost):
		log_message.emit("Not enough materials to unlock %s." % t_name, "warn")
		return false
	if not objectives.unlock_tech(tech_id):
		return false

	# Apply immediate building buffs for framing/torches
	if tech_id == "ironwood_framing":
		for b in buildings:
			b.max_hp = roundf(b.max_hp * 1.25)
			b.hp = minf(b.max_hp, roundf(b.hp * 1.25))
	elif tech_id == "refined_torches":
		for b in buildings:
			if b.light_radius > 0:
				b.light_radius += 1
		time_light.mark_light_dirty()
		time_light.rebuild_light_grid(buildings)
		light_grid_updated.emit()

	audio.play("upgrade", -5.0)
	resource_changed.emit()
	objective_updated.emit()
	log_message.emit("Tech unlocked: %s!" % t_name, "good")
	return true


func continue_endless() -> void:
	if objectives != null:
		objectives.endless_mode = true
	is_paused = false
	sim_speed = 1.0
	objective_updated.emit()
	log_message.emit("Endless Canopy mode engaged. Survive as long as you can!", "info")


func toggle_mute() -> bool:
	if audio == null:
		return false
	return audio.toggle_mute()


func get_defense_score() -> float:
	var score: float = 0.0
	for b in buildings:
		if not b.built:
			continue
		match b.type:
			GameConstants.BuildingType.WALL:
				score += 8.0 * float(b.level)
			GameConstants.BuildingType.WATCHTOWER:
				score += 22.0 * float(b.level)
			GameConstants.BuildingType.SPIKE_TRAP:
				score += 10.0 * float(b.level)
			GameConstants.BuildingType.BRAZIER:
				score += 5.0 * float(b.level)
	for v in villagers:
		if v.state == GameConstants.VillagerState.DEAD:
			continue
		if v.day_role == GameConstants.Role.GUARD or v.night_role == GameConstants.Role.GUARD or v.active_role == GameConstants.Role.GUARD:
			score += 14.0
			if v.weapon != "":
				score += 6.0
	if objectives != null and objectives.has_tech("chitin_forging"):
		score += 15.0
	return score


func get_stats_summary() -> Dictionary:
	if objectives == null:
		return {"days_survived": time_light.day_number, "best_day_ever": time_light.day_number}
	return objectives.get_stats_dict(time_light.day_number)


func destroy_building(building_id: int) -> bool:
	var b: JungleBuilding = get_building_by_id(building_id)
	if b == null or b.type == GameConstants.BuildingType.CAMPFIRE:
		return false
	_handle_building_destroyed(building_id)
	return true


func refuel_building(building_id: int, amount: float = 40.0) -> bool:
	var b: JungleBuilding = get_building_by_id(building_id)
	if b == null or b.max_fuel <= 0.0:
		return false
	if b.fuel >= b.max_fuel:
		return false
	var cost: Dictionary = {"charcoal": 1} if economy.get_count("charcoal") > 0 else {"wood": 3}
	if not economy.consume_cost(cost):
		log_message.emit("Need 1 charcoal or 3 wood to refuel.", "warn")
		return false
	var bonus: float = amount * (1.25 if cost.has("charcoal") else 1.0)
	var transitioned: bool = b.add_fuel(bonus)
	if transitioned:
		time_light.mark_light_dirty()
	resource_changed.emit()
	log_message.emit("Refueled fire (+%d)." % int(round(bonus)), "info")
	return true


func repair_building(building_id: int) -> bool:
	var b: JungleBuilding = get_building_by_id(building_id)
	if b == null or b.hp >= b.max_hp:
		return false
	if not economy.consume_resource("wood", 3):
		log_message.emit("Need 3 wood to repair.", "warn")
		return false
	b.repair(40.0)
	resource_changed.emit()
	log_message.emit("Repaired building.", "info")
	return true


func link_buildings(id_a: int, id_b: int) -> bool:
	var a: JungleBuilding = get_building_by_id(id_a)
	var b: JungleBuilding = get_building_by_id(id_b)
	if a == null or b == null or a.id == b.id:
		return false
	a.linked_id = b.id
	b.linked_id = a.id
	return true


# --- Villager / Shift / Doctrine Commands ---

func assign_shift(villager_id: int, day_role: int, night_role: int) -> bool:
	var v: JungleVillager = get_villager_by_id(villager_id)
	if v == null or v.state == GameConstants.VillagerState.DEAD:
		return false
	v.day_role = day_role
	v.night_role = night_role
	v.set_role_for_phase(time_light.phase)
	villager_updated.emit(v.id)
	return true


func assign_villager_to_building(villager_id: int, building_id: int) -> bool:
	var v: JungleVillager = get_villager_by_id(villager_id)
	var b: JungleBuilding = get_building_by_id(building_id)
	if v == null or b == null or v.state == GameConstants.VillagerState.DEAD:
		return false
	if not b.has_worker_slot():
		return false
	if v.assigned_building_id != -1:
		var old_b: JungleBuilding = get_building_by_id(v.assigned_building_id)
		if old_b != null:
			old_b.remove_worker(v.id)
	if b.assign_worker(v.id):
		v.assigned_building_id = b.id
		villager_updated.emit(v.id)
		return true
	return false


func unassign_villager_from_building(villager_id: int) -> bool:
	var v: JungleVillager = get_villager_by_id(villager_id)
	if v == null or v.assigned_building_id == -1:
		return false
	var b: JungleBuilding = get_building_by_id(v.assigned_building_id)
	if b != null:
		b.remove_worker(v.id)
	v.assigned_building_id = -1
	villager_updated.emit(v.id)
	return true


func set_doctrine(villager_id: int, doctrine: int) -> bool:
	var v: JungleVillager = get_villager_by_id(villager_id)
	if v == null or v.state == GameConstants.VillagerState.DEAD:
		return false
	v.guard_doctrine = doctrine
	villager_updated.emit(v.id)
	return true


func set_patrol_targets(villager_id: int, building_a_id: int, building_b_id: int) -> bool:
	var v: JungleVillager = get_villager_by_id(villager_id)
	if v == null:
		return false
	v.patrol_target_a_id = building_a_id
	v.patrol_target_b_id = building_b_id
	v.guard_doctrine = GameConstants.GuardDoctrine.PATROL_PATH
	villager_updated.emit(v.id)
	return true


func cure_villager(villager_id: int) -> bool:
	var v: JungleVillager = get_villager_by_id(villager_id)
	if v == null or v.state == GameConstants.VillagerState.DEAD:
		return false
	if not economy.consume_resource("salve", 1):
		log_message.emit("No salve available!", "warn")
		return false
	v.cure_infection(45.0)
	v.poison_timer = 0.0
	v.poison_dps = 0.0
	v.heal(25.0)
	resource_changed.emit()
	villager_updated.emit(v.id)
	log_message.emit("Used salve on %s." % v.display_name, "good")
	return true


func rest_villager(villager_id: int) -> bool:
	return assign_shift(villager_id, GameConstants.Role.REST, GameConstants.Role.REST)


func equip_gear(villager_id: int, gear_id: String) -> bool:
	var v: JungleVillager = get_villager_by_id(villager_id)
	if v == null or v.state == GameConstants.VillagerState.DEAD:
		return false
	if not economy.consume_gear(gear_id, 1):
		return false
	if gear_id in ["stone_axe", "ironwood_machete", "harvester_hook"]:
		if v.tool != "":
			economy.add_gear(v.tool, 1)
		v.tool = gear_id
	elif gear_id in ["wood_spear", "fire_torch", "blowdart", "chitin_pike"]:
		if v.weapon != "":
			economy.add_gear(v.weapon, 1)
		v.weapon = gear_id
	elif gear_id in ["woven_shield", "chitin_vest"]:
		if v.defense != "":
			economy.add_gear(v.defense, 1)
		v.defense = gear_id
	else:
		economy.add_gear(gear_id, 1)
		return false
	resource_changed.emit()
	villager_updated.emit(v.id)
	return true


func apply_shift_preset(preset_id: String) -> void:
	match preset_id:
		"all_gather_day":
			for v in villagers:
				if v.state != GameConstants.VillagerState.DEAD:
					v.day_role = GameConstants.Role.GATHER
					v.set_role_for_phase(time_light.phase)
			log_message.emit("Shift preset: All Gather (Day).", "info")
		"half_guard_night":
			var idx: int = 0
			for v in villagers:
				if v.state != GameConstants.VillagerState.DEAD:
					v.night_role = GameConstants.Role.GUARD if (idx % 2 == 0) else GameConstants.Role.REST
					v.set_role_for_phase(time_light.phase)
					idx += 1
			log_message.emit("Shift preset: Half Guard (Night).", "info")
		"rest_wounded":
			for v in villagers:
				if v.state == GameConstants.VillagerState.DEAD:
					continue
				var hp_r: float = v.health / maxf(1.0, v.max_health)
				if hp_r < 0.60 or v.infection >= 40.0:
					v.day_role = GameConstants.Role.HEAL
					v.night_role = GameConstants.Role.REST
					v.set_role_for_phase(time_light.phase)
			log_message.emit("Shift preset: Rest Wounded.", "info")
	for v in villagers:
		villager_updated.emit(v.id)


# --- Crafting & Corpses ---

func craft_item(item_id: String, amount: int = 1) -> bool:
	var ok: bool = economy.queue_craft(item_id, amount)
	if ok:
		resource_changed.emit()
		log_message.emit("Queued %dx %s." % [amount, item_id], "info")
	else:
		log_message.emit("Cannot craft %s (missing materials)." % item_id, "warn")
	return ok


func cancel_craft(index: int) -> bool:
	var ok: bool = economy.cancel_craft(index)
	if ok:
		resource_changed.emit()
	return ok


func harvest_corpse(corpse_id: int, villager_id: int = -1) -> bool:
	var corpse_preview: Dictionary = combat.get_corpse_by_id(corpse_id)
	var was_mutated: bool = bool(corpse_preview.get("is_mutated", false))
	var was_boss: bool = bool(corpse_preview.get("is_boss", false))
	var v: JungleVillager = get_villager_by_id(villager_id) if villager_id >= 0 else _find_best_harvester()
	var res: Dictionary = combat.harvest_corpse(corpse_id, v, economy)
	if bool(res.get("ok", false)):
		if objectives != null:
			objectives.record_corpse_harvest(was_mutated, was_boss)
		resource_changed.emit()
		if v != null:
			villager_updated.emit(v.id)
		var note: String = "Harvested %s corpse." % str(res.get("species_id", ""))
		if bool(res.get("salve_used", false)):
			note += " (Salve prevented infection)"
		elif float(res.get("infection_applied", 0.0)) > 0.0:
			note += " (+%d infection!)" % int(round(float(res["infection_applied"])))
		log_message.emit(note, "good" if float(res.get("infection_applied", 0.0)) <= 0.0 else "warn")
		if selected_kind == "corpse" and selected_id == corpse_id:
			clear_selection()
		_check_objectives()
		return true
	return false


# --- Expeditions ---

func calculate_expedition_plan(site_id: String, crew_ids: Array[int]) -> Dictionary:
	var crew_stats: Array[Dictionary] = _build_crew_stats(crew_ids)
	var has_raft_ready: bool = economy.has_raft() and get_dock() != null
	return JungleExpedition.calculate_plan(site_id, crew_stats, has_raft_ready, time_light.weather)


func launch_expedition(site_id: String, crew_ids: Array[int] = []) -> bool:
	var dock: JungleBuilding = get_dock()
	if dock == null:
		log_message.emit("Build a River Dock first.", "warn")
		return false
	var chosen_crew: Array[int] = crew_ids.duplicate()
	if chosen_crew.is_empty():
		for v in villagers:
			if v.state != GameConstants.VillagerState.DEAD and v.health > v.max_health * 0.4:
				chosen_crew.append(v.id)
				if chosen_crew.size() >= 2:
					break
	var crew_stats: Array[Dictionary] = _build_crew_stats(chosen_crew)
	var plan: Dictionary = JungleExpedition.calculate_plan(site_id, crew_stats, economy.has_raft(), time_light.weather)
	if not bool(plan.get("can_launch", false)):
		log_message.emit(str(plan.get("blocker_reason", "Cannot launch expedition.")), "warn")
		return false
	var food_needed: int = int(plan.get("food_needed", 0))
	if not economy.consume_resource("ration", food_needed):
		log_message.emit("Need %d rations to launch expedition." % food_needed, "warn")
		return false
	var salves_rec: int = int(plan.get("salves_recommended", 0))
	var salves_to_send: int = mini(salves_rec, economy.get_count("salve"))
	if salves_to_send > 0:
		economy.consume_resource("salve", salves_to_send)
	var res: Dictionary = expedition.launch(
		site_id, dock.id, chosen_crew, crew_stats,
		food_needed, salves_to_send, economy.has_raft(), time_light.weather
	)
	if bool(res.get("ok", false)):
		resource_changed.emit()
		expedition_updated.emit()
		log_message.emit("Expedition launched to %s!" % site_id, "good")
		return true
	# Refund supplies if launch rejected
	economy.add_resource("ration", food_needed)
	if salves_to_send > 0:
		economy.add_resource("salve", salves_to_send)
	log_message.emit(str(res.get("error", "Launch failed.")), "warn")
	return false


func abort_expedition() -> bool:
	if expedition == null or not expedition.active:
		return false
	var res: Dictionary = expedition.abort_and_return()
	var food_refund: int = int(res.get("food_refund", 0))
	var salves_refund: int = int(res.get("salves_refund", 0))
	if food_refund > 0:
		economy.add_resource("ration", food_refund)
	if salves_refund > 0:
		economy.add_resource("salve", salves_refund)
	if res.has("rewards") and res["rewards"] is Dictionary:
		for rk in res["rewards"].keys():
			economy.add_resource(str(rk), int(res["rewards"][rk]))
	resource_changed.emit()
	expedition_updated.emit()
	log_message.emit("Expedition aborted. Returned safely (+%d ration, +%d salve refund)." % [food_refund, salves_refund], "info")
	return true


# --- Queries ---

func get_villager_by_id(id: int) -> JungleVillager:
	for v in villagers:
		if v.id == id:
			return v
	return null


func get_building_by_id(id: int) -> JungleBuilding:
	for b in buildings:
		if b.id == id:
			return b
	return null


func get_building_at_tile(tile: Vector2i) -> JungleBuilding:
	for b in buildings:
		if b.tile_pos == tile:
			return b
	return null


func get_campfire() -> JungleBuilding:
	for b in buildings:
		if b.type == GameConstants.BuildingType.CAMPFIRE:
			return b
	return null


func get_dock() -> JungleBuilding:
	for b in buildings:
		if b.built and b.type == GameConstants.BuildingType.DOCK:
			return b
	return null


func get_status_summary() -> Dictionary:
	return {
		"day": time_light.day_number,
		"phase": time_light.phase,
		"phase_name": time_light.get_phase_name(),
		"weather": time_light.weather,
		"weather_name": time_light.get_weather_name(),
		"time_string": time_light.get_time_string(),
		"mutation_chance": GameConstants.mutation_chance(time_light.day_number, time_light.weather),
		"living_villagers": _count_living_villagers(),
		"active_enemies": pool.get_active_enemies().size(),
		"wave_summary": spawner.get_wave_summary(),
		"dusk_telegraph": _last_dusk_telegraph,
	}


# --- Save / Load ---

func get_save_data() -> Dictionary:
	if grid == null or time_light == null or economy == null:
		return {}
	var ser_villagers: Array[Dictionary] = []
	for v in villagers:
		ser_villagers.append(v.to_dict())
	var ser_buildings: Array[Dictionary] = []
	for b in buildings:
		ser_buildings.append(b.to_dict())
	return {
		"world_seed": world_seed,
		"sim_time": sim_time,
		"sim_speed": sim_speed,
		"is_paused": is_paused,
		"next_villager_id": _next_villager_id,
		"next_building_id": _next_building_id,
		"grid": grid.to_dict(),
		"time_light": time_light.to_dict(),
		"economy": economy.to_dict(),
		"combat": combat.to_dict(),
		"spawner": spawner.to_dict(),
		"expedition": expedition.to_dict(),
		"objectives": objectives.to_dict() if objectives != null else {},
		"villagers": ser_villagers,
		"buildings": ser_buildings,
	}


func load_save_data(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	world_seed = int(data.get("world_seed", world_seed))
	sim_time = float(data.get("sim_time", 0.0))
	sim_speed = float(data.get("sim_speed", 1.0))
	is_paused = bool(data.get("is_paused", false))
	is_game_over = false
	_accumulator = 0.0
	_next_villager_id = maxi(1, int(data.get("next_villager_id", 1)))
	_next_building_id = maxi(1, int(data.get("next_building_id", 1)))

	pool.reset_all()

	if data.has("grid") and data["grid"] is Dictionary:
		grid.from_dict(data["grid"])
	if data.has("time_light") and data["time_light"] is Dictionary:
		time_light.from_dict(data["time_light"])
	if data.has("economy") and data["economy"] is Dictionary:
		economy.from_dict(data["economy"])
	if data.has("combat") and data["combat"] is Dictionary:
		combat.from_dict(data["combat"])
	if data.has("spawner") and data["spawner"] is Dictionary:
		spawner.from_dict(data["spawner"])
	if data.has("expedition") and data["expedition"] is Dictionary:
		expedition.from_dict(data["expedition"])
	if objectives == null:
		objectives = ObjectiveSystem.new()
	if data.has("objectives") and data["objectives"] is Dictionary:
		objectives.from_dict(data["objectives"])
	else:
		objectives.reset(false)

	villagers.clear()
	if data.has("villagers") and data["villagers"] is Array:
		for vd in data["villagers"]:
			if vd is Dictionary:
				villagers.append(JungleVillager.from_dict(vd))

	buildings.clear()
	if data.has("buildings") and data["buildings"] is Array:
		for bd in data["buildings"]:
			if bd is Dictionary:
				var nb: JungleBuilding = JungleBuilding.from_dict(bd)
				nb.apply_adjacency_bonuses(grid)
				buildings.append(nb)

	time_light.mark_light_dirty()
	time_light.rebuild_light_grid(buildings)
	clear_selection()
	light_grid_updated.emit()
	resource_changed.emit()
	day_phase_changed.emit(time_light.phase, time_light.day_number)
	expedition_updated.emit()
	objective_updated.emit()
	log_message.emit("Save loaded (Day %d)." % time_light.day_number, "good")
	return true


# --- Internal Helpers ---

func _create_building_internal(building_type: int, tile: Vector2i, built_now: bool) -> JungleBuilding:
	var bid: int = _next_building_id
	_next_building_id += 1
	var b: JungleBuilding = JungleBuilding.new(bid, building_type, tile, built_now)
	if objectives != null and objectives.has_tech("ironwood_framing"):
		b.max_hp = roundf(b.max_hp * 1.25)
		b.hp = b.max_hp
	if objectives != null and objectives.has_tech("refined_torches") and b.light_radius > 0:
		b.light_radius += 1
	if GameConstants.BUILDING_DEFS.has(building_type):
		var def: Dictionary = GameConstants.BUILDING_DEFS[building_type]
		var walkable: bool = bool(def.get("walkable", false))
		grid.set_tile_blocked(tile, not walkable)
	buildings.append(b)
	return b


func _get_building_cost(building_type: int) -> Dictionary:
	if GameConstants.BUILDING_DEFS.has(building_type):
		var def: Dictionary = GameConstants.BUILDING_DEFS[building_type]
		if def.has("cost") and def["cost"] is Dictionary:
			return def["cost"].duplicate()
	return {"wood": 8}


func _find_clear_tile_near(origin: Vector2i, radius: int) -> Vector2i:
	if grid.in_bounds(origin) and grid.is_walkable(origin) and get_building_at_tile(origin) == null:
		return origin
	for r in range(1, radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t: Vector2i = origin + Vector2i(dx, dy)
				if grid.in_bounds(t) and grid.is_walkable(t) and get_building_at_tile(t) == null:
					return t
	return origin


func _find_ironwood_adjacent_tile(center: Vector2i) -> Vector2i:
	for r in range(2, 7):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t: Vector2i = center + Vector2i(dx, dy)
				if not grid.in_bounds(t) or get_building_at_tile(t) != null:
					continue
				if grid.get_tile(t) == GameConstants.TileType.CLEARING and grid.is_adjacent_to_tile(t, GameConstants.TileType.IRONWOOD):
					return t
	return _find_clear_tile_near(center + Vector2i(2, -1), 3)


func _find_unbuilt_building() -> JungleBuilding:
	for b in buildings:
		if not b.built:
			return b
	return null


func _find_best_harvester() -> JungleVillager:
	var best: JungleVillager = null
	for v in villagers:
		if v.state == GameConstants.VillagerState.DEAD:
			continue
		if v.has_trait(GameConstants.Trait.VENOM_RESISTANT):
			return v
		if best == null:
			best = v
	return best


func _count_living_villagers() -> int:
	var count: int = 0
	for v in villagers:
		if v.state != GameConstants.VillagerState.DEAD:
			count += 1
	return count


func _build_crew_stats(crew_ids: Array[int]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid in crew_ids:
		var v: JungleVillager = get_villager_by_id(cid)
		if v != null and v.state != GameConstants.VillagerState.DEAD:
			out.append({
				"id": v.id,
				"name": v.display_name,
				"strength": v.strength,
				"agility": v.agility,
				"intelligence": v.intelligence,
				"traits": v.traits.duplicate(),
				"has_tracker": v.has_trait(GameConstants.Trait.TRACKER),
			})
	return out


func _check_objectives() -> void:
	if objectives == null:
		return
	var completed: Array[Dictionary] = objectives.evaluate_chapters(
		time_light.day_number, buildings, villagers, economy
	)
	var changed: bool = false
	for ch in completed:
		changed = true
		var title: String = str(ch.get("title", "Chapter"))
		log_message.emit("Chapter Complete: %s!" % title, "good")
		if ch.has("rewards") and ch["rewards"] is Dictionary:
			var r_dict: Dictionary = ch["rewards"]
			for rk in r_dict.keys():
				economy.add_resource(str(rk), int(r_dict[rk]))
		if ch.has("gear_rewards") and ch["gear_rewards"] is Dictionary:
			var g_dict: Dictionary = ch["gear_rewards"]
			for gk in g_dict.keys():
				economy.add_gear(str(gk), int(g_dict[gk]))
		resource_changed.emit()
		audio.play("victory" if bool(ch.get("triggers_victory", false)) else "upgrade", -5.0)
		if bool(ch.get("triggers_victory", false)):
			is_paused = true
			sim_speed = 0.0
			victory_reached.emit(get_stats_summary())
	if changed or not completed.is_empty():
		objective_updated.emit()


func _get_average_morale() -> float:
	var sum: float = 0.0
	var count: int = 0
	for v in villagers:
		if v.state != GameConstants.VillagerState.DEAD:
			sum += v.morale
			count += 1
	return (sum / float(count)) if count > 0 else 0.0


func _init_ambient_deer() -> void:
	ambient_deer.clear()
	var center: Vector2i = Vector2i(GameConstants.GRID_SIZE / 2, GameConstants.GRID_SIZE / 2)
	var offsets: Array[Vector2i] = [
		Vector2i(-8, -6),
		Vector2i(9, -5),
		Vector2i(-7, 8),
		Vector2i(8, 7),
	]
	for i in range(offsets.size()):
		var tile: Vector2i = _find_clear_tile_near(center + offsets[i], 4)
		var world_p: Vector2 = grid.tile_to_world(tile)
		ambient_deer.append({
			"id": i + 1,
			"pos": world_p,
			"prev_pos": world_p,
			"target": world_p,
			"facing": Vector2.RIGHT if (i % 2 == 0) else Vector2.LEFT,
		})


func _tick_ambient_deer(dt: float) -> void:
	if ambient_deer.is_empty():
		return
	var tile_px: float = float(GameConstants.TILE_SIZE)
	for deer in ambient_deer:
		var pos: Vector2 = deer["pos"]
		var target: Vector2 = deer["target"]
		deer["prev_pos"] = pos
		var to_t: Vector2 = target - pos
		var dist: float = to_t.length()
		if dist < 6.0:
			if rng.randf() < 0.12:
				var cur_tile: Vector2i = grid.world_to_tile(pos)
				var nt: Vector2i = cur_tile + Vector2i(rng.randi_range(-3, 3), rng.randi_range(-3, 3))
				if grid.in_bounds(nt) and grid.is_walkable(nt):
					deer["target"] = grid.tile_to_world(nt)
		else:
			var dir: Vector2 = to_t / dist
			var step: float = minf(dist, 26.0 * dt)
			deer["pos"] = pos + dir * step
			deer["facing"] = dir
			if deer["pos"].length() > float(GameConstants.GRID_SIZE) * tile_px:
				deer["pos"] = pos
