class_name AutoDirector
extends RefCounted

## Smart Cinematic Auto-Director for Living Realms v10.0.0.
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


func notify_event(pos: Vector2, label: String, zoom_val: float = 1.48, priority: float = 120.0) -> void:
	if not enabled:
		return
	var entry: Dictionary = {
		"pos": Vector2(
			clampf(pos.x, 120.0, float(RealmWorldGen.WORLD_PX) - 120.0),
			clampf(pos.y, 120.0, float(RealmWorldGen.WORLD_PX) - 120.0)
		),
		"label": label,
		"zoom": zoom_val,
		"priority": priority,
		"age": 0.0,
	}
	_event_queue.push_front(entry)
	while _event_queue.size() > 4:
		_event_queue.pop_back()
	# Pre-empt non-event scenic shots immediately!
	if not _cur_is_event or _pick_timer < 2.2:
		_pick_timer = 0.0


func update(dt: float, sim: RealmWorldSim, camera: Camera2D, min_zoom: float = 0.25) -> void:
	if not enabled or sim == null or camera == null:
		return

	# Age out stale queued events
	var ew: int = 0
	for i in range(_event_queue.size()):
		var ev: Dictionary = _event_queue[i]
		var a: float = float(ev["age"]) + dt
		if a <= 8.0:
			ev["age"] = a
			_event_queue[ew] = ev
			ew += 1
	_event_queue.resize(ew)

	_orbit_t += dt * 0.42
	_pick_timer -= dt
	if _pick_timer <= 0.0:
		_pick_hotspot(sim, min_zoom)
		_pick_timer = _hold_dur

	var eff_min: float = maxf(min_zoom, 0.72)
	var drift := Vector2(cos(_orbit_t) * 20.0, sin(_orbit_t * 0.73) * 14.0)
	var goal_p: Vector2 = target_pos + drift
	var breathe_z: float = sin(_orbit_t * 0.65) * 0.045
	var goal_z: float = clampf(target_zoom + breathe_z, eff_min, 2.15)

	# Smooth distance-adaptive critically damped glide (never snaps, never crawls!)
	var dist: float = camera.position.distance_to(goal_p)
	var p_speed: float = clampf(1.8 + dist / 1400.0, 1.5, 4.4)
	camera.position = camera.position.lerp(goal_p, 1.0 - exp(-p_speed * dt))
	var nz: float = clampf(lerpf(camera.zoom.x, goal_z, 1.0 - exp(-1.6 * dt)), eff_min, 2.2)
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

	# 2. Active sieges
	if best_score < 120.0:
		for c: Dictionary in sim.cities:
			if bool(c["under_siege"]):
				var ct: Vector2i = c["tile"]
				var cwp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
				var pen: float = 28.0 if _was_recent(cwp) else 0.0
				var score: float = 112.0 + float(c["pop"]) * 0.4 + sim.rng.randf() * 14.0 - pen
				if score > best_score:
					best_score = score
					best_pos = cwp
					best_z = 1.62
					best_lbl = "Siege of %s" % str(c["name"])
					best_hold = 6.5

	# 3. Live combat skirmishes (active fighters colliding right now!)
	if best_score < 100.0:
		var combat_sample: Vector2 = Vector2.ZERO
		var combat_cnt: int = 0
		var fighter_name: String = ""
		for a: Dictionary in sim.agents:
			if int(a.get("combat_target_id", -1)) >= 0 and float(a["hp"]) > 0.0:
				var ap: Vector2 = a["pos"] as Vector2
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
			if str(a["species"]) == "apex_alpha" and float(a["hp"]) > 0.0:
				var ap_a: Vector2 = a["pos"] as Vector2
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
			if (bool(a["is_hero"]) or int(a.get("kills", 0)) >= 3) and float(a["hp"]) > 0.0:
				if not _was_recent(a["pos"] as Vector2, 160.0):
					heroes.append(a)
		if not heroes.is_empty():
			var h: Dictionary = heroes[sim.rng.randi() % heroes.size()]
			best_score = 74.0
			best_pos = h["pos"] as Vector2
			best_z = 1.75
			best_lbl = "%s · %s" % [str(h.get("name", "Hero")), str(h.get("title", "Champion"))]
			best_hold = 4.8

	# 6. Bustling trade caravans / boats
	if best_score < 56.0 and not sim.caravans.is_empty():
		var cv: Dictionary = sim.caravans[sim.rng.randi() % sim.caravans.size()]
		var cvp: Vector2 = cv["pos"] as Vector2
		if not _was_recent(cvp):
			best_score = 54.0
			best_pos = cvp
			best_z = 1.42
			best_lbl = "Trade Caravan" if str(cv["kind"]) == "cart" else "Riverboat Trade"
			best_hold = 4.6

	# 7. Grand capitals, cities & scenic wonders
	if best_score < 42.0 and not sim.cities.is_empty():
		var tries: int = mini(sim.cities.size(), 8)
		for _t in range(tries):
			var rc: Dictionary = sim.cities[sim.rng.randi() % sim.cities.size()]
			var rct: Vector2i = rc["tile"]
			var rwp: Vector2 = sim.world.tile_to_world(rct.x, rct.y)
			if _was_recent(rwp) and _t < tries - 1:
				continue
			best_pos = rwp
			best_z = 1.38 if bool(rc["is_capital"]) else 1.16
			best_lbl = "%s (%s)" % [str(rc["name"]), RealmWorldSim.CITY_TIERS[clampi(int(rc["tier"]), 0, RealmWorldSim.CITY_TIERS.size() - 1)]]
			best_hold = 4.8
			break

	target_pos = best_pos
	target_zoom = clampf(best_z, maxf(min_zoom, 0.72), 2.15)
	current_label = best_lbl
	_hold_dur = best_hold
	_cur_is_event = is_ev
	_record_visit(best_pos)
