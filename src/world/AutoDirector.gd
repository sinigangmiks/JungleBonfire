class_name AutoDirector
extends RefCounted

## Smart Cinematic Auto-Director for Living Realms v12.0.0.
## - Live event interrupts (meteors, lightning, quakes, Apex raids, wars, Legend ascensions)
## - Active skirmish cluster tracking (zooms right into live fighting!)
## - Anti-repetition ring buffer so the camera tours the entire 6144x6144 continent
## - Smooth ease-out pan, subtle drone orbit drift, and gentle breathing zoom
## - Yields immediately to any user drag/pinch/wheel/tap!

var enabled: bool = false
var target_pos: Vector2 = Vector2(3072.0, 3072.0)
var target_zoom: float = 1.25
var current_label: String = ""

var _pick_timer: float = 0.0
var _hold_dur: float = 5.0
var _orbit_t: float = 0.0
var _recent_pts: Array[Vector2] = []
var _event_queue: Array[Dictionary] = []
var _cur_is_event: bool = false


func toggle() -> bool:
	enabled = not enabled
	_pick_timer = 0.0
	_cur_is_event = false
	if not enabled:
		current_label = ""
		_event_queue.clear()
	return enabled


func disable() -> void:
	enabled = false
	current_label = ""
	_cur_is_event = false
	_event_queue.clear()


func reset() -> void:
	_pick_timer = 0.0
	_cur_is_event = false
	current_label = ""
	_event_queue.clear()
	_recent_pts.clear()
	target_pos = Vector2(float(RealmWorldGen.WORLD_PX) * 0.5, float(RealmWorldGen.WORLD_PX) * 0.5)
	target_zoom = 1.25


func notify_event(pos: Vector2, label: String, zoom_val: float = 1.48, priority: float = 120.0) -> void:
	if not enabled:
		return
	if not (is_finite(pos.x) and is_finite(pos.y)):
		return
	var safe_z: float = clampf(zoom_val if is_finite(zoom_val) else 1.48, 0.25, 2.2)
	var safe_p: float = priority if is_finite(priority) else 120.0
	var entry: Dictionary = {
		"pos": Vector2(
			clampf(pos.x, 120.0, float(RealmWorldGen.WORLD_PX) - 120.0),
			clampf(pos.y, 120.0, float(RealmWorldGen.WORLD_PX) - 120.0)
		),
		"label": label,
		"zoom": safe_z,
		"priority": safe_p,
		"age": 0.0,
	}
	_event_queue.push_front(entry)
	while _event_queue.size() > 4:
		_event_queue.pop_back()
	# Pre-empt non-event scenic shots immediately!
	if not _cur_is_event or _pick_timer < 2.2:
		_pick_timer = 0.0


func update(dt: float, sim: RealmWorldSim, camera: Camera2D, min_zoom: float = 0.25) -> void:
	if not enabled or not is_instance_valid(sim) or not is_instance_valid(camera) or sim.world == null:
		return
	if not is_finite(dt) or dt <= 0.0:
		return
	var safe_dt: float = clampf(dt, 0.0, 0.25)
	var safe_min_z: float = clampf(min_zoom if is_finite(min_zoom) else 0.25, 0.1, 2.0)

	# Age out stale queued events
	var ew: int = 0
	for i in range(_event_queue.size()):
		var ev: Dictionary = _event_queue[i]
		var a: float = float(ev.get("age", 99.0)) + safe_dt
		if a <= 8.0:
			ev["age"] = a
			_event_queue[ew] = ev
			ew += 1
	_event_queue.resize(ew)

	_orbit_t += safe_dt * 0.42
	_pick_timer -= safe_dt
	if _pick_timer <= 0.0:
		_pick_hotspot(sim, safe_min_z)
		_pick_timer = _hold_dur

	var eff_min: float = clampf(maxf(safe_min_z, 0.72), 0.25, 2.0)
	var w_max: float = float(RealmWorldGen.WORLD_PX)
	var drift := Vector2(cos(_orbit_t) * 20.0, sin(_orbit_t * 0.73) * 14.0)
	var goal_p := Vector2(
		clampf(target_pos.x + drift.x, 80.0, w_max - 80.0),
		clampf(target_pos.y + drift.y, 80.0, w_max - 80.0)
	)
	var breathe_z: float = sin(_orbit_t * 0.65) * 0.045
	var goal_z: float = clampf(target_zoom + breathe_z, eff_min, 2.15)

	# Smooth distance-adaptive critically damped glide (never snaps, never crawls!)
	if not (is_finite(camera.position.x) and is_finite(camera.position.y)):
		camera.position = goal_p
	var cur_z: float = camera.zoom.x if (is_finite(camera.zoom.x) and camera.zoom.x > 0.05) else goal_z
	var dist: float = camera.position.distance_to(goal_p)
	var p_speed: float = clampf(1.8 + dist / 1400.0, 1.5, 4.4)
	camera.position = camera.position.lerp(goal_p, 1.0 - exp(-p_speed * safe_dt))
	var nz: float = clampf(lerpf(cur_z, goal_z, 1.0 - exp(-1.6 * safe_dt)), eff_min, 2.2)
	camera.zoom = Vector2(nz, nz)


func _was_recent(p: Vector2, rad: float = 220.0) -> bool:
	var r2: float = rad * rad
	for rp: Vector2 in _recent_pts:
		if p.distance_squared_to(rp) < r2:
			return true
	return false


func _record_visit(p: Vector2) -> void:
	_recent_pts.push_front(p)
	while _recent_pts.size() > 5:
		_recent_pts.pop_back()


func _pick_hotspot(sim: RealmWorldSim, min_zoom: float = 0.25) -> void:
	var best_score: float = -1.0
	var best_pos: Vector2 = target_pos
	var best_z: float = 1.25
	var best_lbl: String = ""
	var best_hold: float = 5.0
	var is_ev: bool = false

	# 1. Live event interrupts (meteor, apex rift, war, promotion!)
	if not _event_queue.is_empty():
		var best_ei: int = 0
		var best_pr: float = -1.0
		for i in range(_event_queue.size()):
			var pr: float = float((_event_queue[i] as Dictionary)["priority"])
			if pr > best_pr:
				best_pr = pr
				best_ei = i
		var ev: Dictionary = _event_queue[best_ei]
		_event_queue.remove_at(best_ei)
		best_pos = ev["pos"] as Vector2
		best_z = float(ev["zoom"])
		best_lbl = str(ev["label"])
		best_hold = 5.4
		best_score = 140.0
		is_ev = true

	# 2. Active sieges (skip fallen kingdoms or empty cities)
	if best_score < 120.0:
		for c: Dictionary in sim.cities:
			if bool(c.get("under_siege", false)) and int(c.get("pop", 0)) > 0:
				var c_kid: int = int(c.get("kingdom_id", -1))
				if sim.kingdom_map.has(c_kid) and not bool((sim.kingdom_map[c_kid] as Dictionary).get("alive", true)):
					continue
				var ct: Vector2i = c.get("tile", Vector2i.ZERO)
				var cwp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
				var pen: float = 28.0 if _was_recent(cwp) else 0.0
				var score: float = 112.0 + float(c.get("pop", 0)) * 0.4 + sim.rng.randf() * 14.0 - pen
				if score > best_score:
					best_score = score
					best_pos = cwp
					best_z = 1.62
					best_lbl = "Siege of %s" % str(c.get("name", "City"))
					best_hold = 6.5

	# 3. Live combat skirmishes (active fighters colliding right now!)
	if best_score < 100.0:
		var combat_sample: Vector2 = Vector2.ZERO
		var combat_cnt: int = 0
		var fighter_name: String = ""
		for a: Dictionary in sim.agents:
			if int(a.get("combat_target_id", -1)) >= 0 and float(a.get("hp", 0.0)) > 0.0:
				var ap: Vector2 = a.get("pos", Vector2.ZERO) as Vector2
				if not (is_finite(ap.x) and is_finite(ap.y)):
					continue
				if not _was_recent(ap, 180.0):
					if combat_cnt == 0:
						combat_sample = ap
						fighter_name = str(a.get("name", ""))
					elif ap.distance_squared_to(combat_sample) < 160.0 * 160.0:
						combat_sample = combat_sample.lerp(ap, 0.25)
					combat_cnt += 1
					if combat_cnt >= 6:
						break
		if combat_cnt >= 2:
			best_score = 96.0 + float(combat_cnt) * 2.0
			best_pos = combat_sample
			best_z = 1.78
			best_lbl = "Battle Clash (%s)" % fighter_name if not fighter_name.is_empty() else "Battle Skirmish"
			best_hold = 6.0

	# 4. Apex Alpha bosses on the march
	if best_score < 90.0:
		for a: Dictionary in sim.agents:
			if str(a.get("species", "")) == "apex_alpha" and float(a.get("hp", 0.0)) > 0.0:
				var ap_a: Vector2 = a.get("pos", Vector2.ZERO) as Vector2
				if not (is_finite(ap_a.x) and is_finite(ap_a.y)):
					continue
				if not _was_recent(ap_a):
					best_score = 88.0
					best_pos = ap_a
					best_z = 1.70
					best_lbl = "Apex Alpha Sighting"
					best_hold = 5.6
					break

	# 5. Heroes & Legends (`kills >= 3`)
	if best_score < 76.0:
		var heroes: Array[Dictionary] = []
		for a: Dictionary in sim.agents:
			if (bool(a.get("is_hero", false)) or int(a.get("kills", 0)) >= 3) and float(a.get("hp", 0.0)) > 0.0:
				var hp_pos: Vector2 = a.get("pos", Vector2.ZERO) as Vector2
				if is_finite(hp_pos.x) and is_finite(hp_pos.y) and not _was_recent(hp_pos, 160.0):
					heroes.append(a)
		if not heroes.is_empty():
			var h: Dictionary = heroes[sim.rng.randi() % heroes.size()]
			best_score = 74.0
			best_pos = h.get("pos", best_pos) as Vector2
			best_z = 1.75
			best_lbl = "%s · %s" % [str(h.get("name", "Hero")), str(h.get("title", "Champion"))]
			best_hold = 4.8

	# 6. Bustling trade caravans / boats
	if best_score < 56.0 and not sim.caravans.is_empty():
		var cv: Dictionary = sim.caravans[sim.rng.randi() % sim.caravans.size()]
		var cvp: Vector2 = cv.get("pos", Vector2.ZERO) as Vector2
		if is_finite(cvp.x) and is_finite(cvp.y) and not _was_recent(cvp):
			best_score = 54.0
			best_pos = cvp
			best_z = 1.42
			best_lbl = "Trade Caravan" if str(cv.get("kind", "cart")) == "cart" else "Riverboat Trade"
			best_hold = 4.6

	# 7. Grand capitals, cities & scenic wonders (with empty-world fallback!)
	if best_score < 42.0 and not sim.cities.is_empty():
		var tries: int = mini(sim.cities.size(), 8)
		for _t in range(tries):
			var rc: Dictionary = sim.cities[sim.rng.randi() % sim.cities.size()]
			var rct: Vector2i = rc.get("tile", Vector2i.ZERO)
			var rwp: Vector2 = sim.world.tile_to_world(rct.x, rct.y)
			if _was_recent(rwp) and _t < tries - 1:
				continue
			best_score = 40.0
			best_pos = rwp
			best_z = 1.38 if bool(rc.get("is_capital", false)) else 1.16
			best_lbl = "%s (%s)" % [str(rc.get("name", "City")), RealmWorldSim.CITY_TIERS[clampi(int(rc.get("tier", 0)), 0, RealmWorldSim.CITY_TIERS.size() - 1)]]
			best_hold = 4.8
			break

	if best_score < 0.0:
		if not sim.world.volcanoes.is_empty():
			var vt0: Vector2i = sim.world.volcanoes[0]
			best_pos = sim.world.tile_to_world(vt0.x, vt0.y)
			best_lbl = "Volcano Caldera"
		else:
			best_pos = Vector2(float(RealmWorldGen.WORLD_PX) * 0.5, float(RealmWorldGen.WORLD_PX) * 0.5)
			best_lbl = "Realm Overview"
		best_z = 0.95
		best_hold = 5.0

	var w_max: float = float(RealmWorldGen.WORLD_PX)
	if not (is_finite(best_pos.x) and is_finite(best_pos.y)):
		best_pos = Vector2(w_max * 0.5, w_max * 0.5)
	target_pos = Vector2(clampf(best_pos.x, 120.0, w_max - 120.0), clampf(best_pos.y, 120.0, w_max - 120.0))
	var eff_min_z: float = clampf(maxf(min_zoom if is_finite(min_zoom) else 0.25, 0.72), 0.25, 2.0)
	target_zoom = clampf(best_z if is_finite(best_z) else 1.25, eff_min_z, 2.15)
	current_label = best_lbl
	_hold_dur = best_hold
	_cur_is_event = is_ev
	_record_visit(target_pos)
