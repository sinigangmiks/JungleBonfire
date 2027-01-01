class_name AutoDirector
extends RefCounted

## Smart Cinematic Auto-Director for Living Realms v15.0.0.
## - Dual modes: DRIFT (calm scenic tour) and DIRECTOR (scored action tracking)
## - Prioritized event queue (eruptions, civil wars, meteors/lightning, nemesis clashes,
##   relic drops, sieges, apex raids, wars, hero promotions)
## - Anti-repetition ring buffer (cap 8) + velocity lead-the-action framing
## - Immediate yield on manual drag/pinch/wheel/power hold with 6-10s idle resume

enum Mode { DRIFT = 0, DIRECTOR = 1 }

const RECENT_CAP: int = 8
const EVENT_QUEUE_CAP: int = 8
const VEL_LEAD_SEC: float = 0.65

var enabled: bool = false
var mode: int = Mode.DIRECTOR
var target_pos: Vector2 = Vector2(1536.0, 768.0)
var target_zoom: float = 1.25
var current_label: String = ""

var _pick_timer: float = 0.0
var _hold_dur: float = 5.0
var _orbit_t: float = 0.0
var _recent_pts: Array[Vector2] = []
var _event_queue: Array[Dictionary] = []
var _cur_is_event: bool = false
var _cur_event_priority: float = 0.0
var _yield_timer: float = 0.0
var _track_agent_id: int = -1
var _track_caravan_id: int = -1
var _track_prev_pos: Vector2 = Vector2.ZERO
var _track_vel: Vector2 = Vector2.ZERO
var _world_w: float = float(RealmWorldGen.WORLD_PX)
var _world_h: float = float(RealmWorldGen.WORLD_PX)


func set_world_bounds(w_px: float, h_px: float) -> void:
	if is_finite(w_px) and w_px >= 256.0:
		_world_w = w_px
	if is_finite(h_px) and h_px >= 256.0:
		_world_h = h_px


func _sync_world_bounds(sim: RealmWorldSim) -> void:
	if sim != null and sim.world != null:
		set_world_bounds(float(sim.world.world_w_px), float(sim.world.world_h_px))


func set_mode(new_mode: int) -> void:
	mode = clampi(new_mode, Mode.DRIFT, Mode.DIRECTOR)
	if enabled:
		_pick_timer = 0.0
		_cur_is_event = false
		_cur_event_priority = 0.0
		_track_agent_id = -1
		_track_caravan_id = -1
		_track_vel = Vector2.ZERO
		if mode == Mode.DRIFT:
			_event_queue.clear()


func get_mode() -> int:
	return mode


func cycle_mode() -> int:
	if not enabled:
		enabled = true
		mode = Mode.DRIFT
		_yield_timer = 0.0
		_pick_timer = 0.0
		_cur_is_event = false
		_cur_event_priority = 0.0
		return mode
	if mode == Mode.DRIFT:
		mode = Mode.DIRECTOR
		_yield_timer = 0.0
		_pick_timer = 0.0
		_cur_is_event = false
		_cur_event_priority = 0.0
		return mode
	disable()
	return -1


func toggle() -> bool:
	enabled = not enabled
	_pick_timer = 0.0
	_cur_is_event = false
	_cur_event_priority = 0.0
	_yield_timer = 0.0
	_track_agent_id = -1
	_track_caravan_id = -1
	_track_vel = Vector2.ZERO
	if not enabled:
		current_label = ""
		_event_queue.clear()
	return enabled


func disable() -> void:
	enabled = false
	current_label = ""
	_cur_is_event = false
	_cur_event_priority = 0.0
	_yield_timer = 0.0
	_track_agent_id = -1
	_track_caravan_id = -1
	_track_vel = Vector2.ZERO
	_event_queue.clear()


func yield_to_user(resume_sec: float = 8.0) -> void:
	if not enabled:
		return
	var safe_sec: float = clampf(resume_sec if is_finite(resume_sec) else 8.0, 6.0, 10.0)
	_yield_timer = safe_sec
	_cur_is_event = false
	_cur_event_priority = 0.0
	_track_agent_id = -1
	_track_caravan_id = -1
	_track_vel = Vector2.ZERO


func is_yielding() -> bool:
	return _yield_timer > 0.0


func reset() -> void:
	_pick_timer = 0.0
	_cur_is_event = false
	_cur_event_priority = 0.0
	_yield_timer = 0.0
	_track_agent_id = -1
	_track_caravan_id = -1
	_track_vel = Vector2.ZERO
	current_label = ""
	_event_queue.clear()
	_recent_pts.clear()
	target_pos = Vector2(_world_w * 0.5, _world_h * 0.5)
	target_zoom = 1.25


func _kind_base_priority(kind: String) -> float:
	var k: String = kind.strip_edges().to_lower()
	match k:
		"eruption", "erupt":
			return 155.0
		"civil_war":
			return 150.0
		"meteor", "meteor_shower", "lightning", "quake", "tornado":
			return 145.0
		"nemesis_clash", "nemesis":
			return 142.0
		"relic_drop", "relic":
			return 138.0
		"siege":
			return 132.0
		"apex_raid", "apex":
			return 128.0
		"war":
			return 122.0
		"hero", "crown", "promotion":
			return 112.0
		_:
			return 100.0


func notify_event(pos: Vector2, label: String, zoom_val: float = 1.48, priority: float = 120.0, kind: String = "") -> void:
	if not enabled or mode == Mode.DRIFT:
		return
	if not (is_finite(pos.x) and is_finite(pos.y)):
		return
	var safe_z: float = clampf(zoom_val if is_finite(zoom_val) else 1.48, 0.25, 2.2)
	var raw_p: float = priority if is_finite(priority) else 120.0
	var safe_p: float = maxf(raw_p, _kind_base_priority(kind)) if not kind.is_empty() else raw_p
	var w_max: float = maxf(_world_w, 256.0)
	var h_max: float = maxf(_world_h, 256.0)
	var entry: Dictionary = {
		"pos": Vector2(clampf(pos.x, 120.0, w_max - 120.0), clampf(pos.y, 120.0, h_max - 120.0)),
		"label": label,
		"zoom": safe_z,
		"priority": safe_p,
		"kind": kind,
		"age": 0.0,
	}
	_event_queue.append(entry)
	while _event_queue.size() > EVENT_QUEUE_CAP:
		var low_idx: int = 0
		var low_pr: float = float((_event_queue[0] as Dictionary).get("priority", 0.0))
		for i in range(1, _event_queue.size()):
			var p_i: float = float((_event_queue[i] as Dictionary).get("priority", 0.0))
			if p_i < low_pr:
				low_pr = p_i
				low_idx = i
		_event_queue.remove_at(low_idx)
	if not _cur_is_event or safe_p > _cur_event_priority + 12.0 or _pick_timer < 2.0:
		_pick_timer = 0.0


func update(dt: float, sim: RealmWorldSim, camera: Camera2D, min_zoom: float = 0.25, renderer: Node2D = null) -> void:
	if not enabled or not is_instance_valid(sim) or not is_instance_valid(camera) or sim.world == null:
		return
	if not is_finite(dt) or dt <= 0.0:
		return
	var safe_dt: float = clampf(dt, 0.0, 0.25)
	_sync_world_bounds(sim)
	if _yield_timer > 0.0:
		_yield_timer = maxf(0.0, _yield_timer - safe_dt)
		if _yield_timer > 0.0:
			return
		_pick_timer = 0.0
	var safe_min_z: float = clampf(min_zoom if is_finite(min_zoom) else 0.25, 0.1, 2.0)

	# Age out stale queued events
	var ew: int = 0
	for i in range(_event_queue.size()):
		var ev: Dictionary = _event_queue[i]
		var a: float = float(ev.get("age", 99.0)) + safe_dt
		if a <= 8.5:
			ev["age"] = a
			_event_queue[ew] = ev
			ew += 1
	_event_queue.resize(ew)

	var orbit_rate: float = 0.28 if mode == Mode.DRIFT else 0.42
	_orbit_t += safe_dt * orbit_rate
	_pick_timer -= safe_dt
	if _pick_timer <= 0.0:
		_pick_hotspot(sim, safe_min_z)
		_pick_timer = _hold_dur

	var w_max: float = maxf(_world_w, 256.0)
	var h_max: float = maxf(_world_h, 256.0)
	# Velocity lead-the-action framing for moving combat clashes, heroes, and caravans
	if mode == Mode.DIRECTOR:
		if _track_agent_id >= 0:
			var ta: Dictionary = sim.get_agent_by_id(_track_agent_id)
			if not ta.is_empty() and float(ta.get("hp", 0.0)) > 0.0:
				var tp: Vector2 = ta.get("pos", target_pos) as Vector2
				if is_finite(tp.x) and is_finite(tp.y):
					var tv: Vector2 = ta.get("vel", Vector2.ZERO) as Vector2
					if not (is_finite(tv.x) and is_finite(tv.y)):
						tv = (tp - _track_prev_pos) / maxf(safe_dt, 0.016)
					elif tv.length_squared() < 1.0:
						tv = (tp - _track_prev_pos) / maxf(safe_dt, 0.016)
					_track_prev_pos = tp
					_track_vel = _track_vel.lerp(tv.limit_length(160.0), clampf(safe_dt * 4.5, 0.0, 1.0))
					var led: Vector2 = tp + _track_vel * VEL_LEAD_SEC
					target_pos = Vector2(clampf(led.x, 120.0, w_max - 120.0), clampf(led.y, 120.0, h_max - 120.0))
			else:
				_track_agent_id = -1
				_track_vel = Vector2.ZERO
		elif _track_caravan_id >= 0:
			var found_cv: bool = false
			for cv: Dictionary in sim.caravans:
				if int(cv.get("id", -1)) == _track_caravan_id:
					var cp: Vector2 = cv.get("pos", target_pos) as Vector2
					if is_finite(cp.x) and is_finite(cp.y):
						var cv_v: Vector2 = (cp - _track_prev_pos) / maxf(safe_dt, 0.016)
						_track_prev_pos = cp
						_track_vel = _track_vel.lerp(cv_v.limit_length(140.0), clampf(safe_dt * 4.0, 0.0, 1.0))
						var cled: Vector2 = cp + _track_vel * VEL_LEAD_SEC
						target_pos = Vector2(clampf(cled.x, 120.0, w_max - 120.0), clampf(cled.y, 120.0, h_max - 120.0))
						found_cv = true
					break
			if not found_cv:
				_track_caravan_id = -1
				_track_vel = Vector2.ZERO

	var eff_min: float = clampf(maxf(safe_min_z, 0.72), 0.25, 2.0)
	var drift_amp: float = 34.0 if mode == Mode.DRIFT else 18.0
	var drift := Vector2(cos(_orbit_t) * drift_amp, sin(_orbit_t * 0.73) * (drift_amp * 0.72))
	var goal_sim := Vector2(
		clampf(target_pos.x + drift.x, 80.0, w_max - 80.0),
		clampf(target_pos.y + drift.y, 80.0, h_max - 80.0)
	)
	var has_iso: bool = is_instance_valid(renderer) and renderer.has_method("sim_to_diorama")
	var goal_p: Vector2 = (renderer.call("sim_to_diorama", goal_sim, true) as Vector2) if has_iso else goal_sim
	var breathe_z: float = sin(_orbit_t * 0.65) * (0.055 if mode == Mode.DRIFT else 0.04)
	var goal_z: float = clampf(target_zoom + breathe_z, eff_min, 2.15)

	if not (is_finite(camera.position.x) and is_finite(camera.position.y)):
		camera.position = goal_p
	var cur_z: float = camera.zoom.x if (is_finite(camera.zoom.x) and camera.zoom.x > 0.05) else goal_z
	var dist: float = camera.position.distance_to(goal_p)
	var p_speed: float = clampf((0.9 if mode == Mode.DRIFT else 1.8) + dist / (1900.0 if mode == Mode.DRIFT else 1400.0), 0.85, 4.4)
	camera.position = camera.position.lerp(goal_p, 1.0 - exp(-p_speed * safe_dt))
	var nz: float = clampf(lerpf(cur_z, goal_z, 1.0 - exp(-(1.0 if mode == Mode.DRIFT else 1.6) * safe_dt)), eff_min, 2.2)
	camera.zoom = Vector2(nz, nz)
	if is_instance_valid(renderer) and renderer.has_method("clamp_camera"):
		renderer.call("clamp_camera")


func _was_recent(p: Vector2, rad: float = 220.0) -> bool:
	var r2: float = rad * rad
	for rp: Vector2 in _recent_pts:
		if p.distance_squared_to(rp) < r2:
			return true
	return false


func _record_visit(p: Vector2) -> void:
	_recent_pts.push_front(p)
	while _recent_pts.size() > RECENT_CAP:
		_recent_pts.pop_back()


func _pick_hotspot(sim: RealmWorldSim, min_zoom: float = 0.25) -> void:
	var best_score: float = -1.0
	var best_pos: Vector2 = target_pos
	var best_z: float = 1.25
	var best_lbl: String = ""
	var best_hold: float = 7.5 if mode == Mode.DRIFT else 5.0
	var is_ev: bool = false
	var ev_prio: float = 0.0
	var next_track_agent: int = -1
	var next_track_cv: int = -1

	if mode == Mode.DIRECTOR:
		# 1. Live event interrupts (eruption, civil_war, meteor, nemesis_clash, relic_drop, siege, apex, war, hero)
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
			best_score = maxf(140.0, best_pr)
			ev_prio = best_pr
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
					var score: float = 114.0 + float(c.get("pop", 0)) * 0.4 + sim.rng.randf() * 14.0 - pen
					if score > best_score:
						best_score = score
						best_pos = cwp
						best_z = 1.62
						best_lbl = "Siege of %s" % str(c.get("name", "City"))
						best_hold = 6.5

		# 3. Ground relics awaiting claim
		if best_score < 110.0 and sim.weather_creed != null:
			for rel: Dictionary in sim.weather_creed.relics:
				if int(rel.get("carrier_id", -1)) != -1:
					continue
				var rp: Vector2 = rel.get("pos", Vector2.ZERO) as Vector2
				if is_finite(rp.x) and is_finite(rp.y) and not _was_recent(rp, 180.0):
					best_score = 108.0
					best_pos = rp
					best_z = 1.72
					best_lbl = str(rel.get("name", "Relic"))
					best_hold = 5.2
					break

		# 4. Nemesis clashes & live combat skirmishes
		if best_score < 108.0:
			var combat_sample: Vector2 = Vector2.ZERO
			var combat_cnt: int = 0
			var fighter_name: String = ""
			var lead_id: int = -1
			var found_nemesis: bool = false
			for a: Dictionary in sim.agents:
				if int(a.get("combat_target_id", -1)) >= 0 and float(a.get("hp", 0.0)) > 0.0:
					var ap: Vector2 = a.get("pos", Vector2.ZERO) as Vector2
					if not (is_finite(ap.x) and is_finite(ap.y)):
						continue
					if not str(a.get("nemesis_name", "")).is_empty() and not _was_recent(ap, 180.0):
						best_score = 110.0
						best_pos = ap
						best_z = 1.82
						best_lbl = "Nemesis Clash: %s" % str(a.get("name", "Hero"))
						best_hold = 6.0
						next_track_agent = int(a.get("id", -1))
						found_nemesis = true
						break
					if not _was_recent(ap, 180.0):
						if combat_cnt == 0:
							combat_sample = ap
							fighter_name = str(a.get("name", ""))
							lead_id = int(a.get("id", -1))
						elif ap.distance_squared_to(combat_sample) < 160.0 * 160.0:
							combat_sample = combat_sample.lerp(ap, 0.25)
						combat_cnt += 1
						if combat_cnt >= 6:
							break
			if not found_nemesis and combat_cnt >= 2:
				best_score = 96.0 + float(combat_cnt) * 2.0
				best_pos = combat_sample
				best_z = 1.78
				best_lbl = "Battle Clash (%s)" % fighter_name if not fighter_name.is_empty() else "Battle Skirmish"
				best_hold = 6.0
				next_track_agent = lead_id

		# 5. Apex Alpha bosses on the march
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
						next_track_agent = int(a.get("id", -1))
						break

		# 6. Heroes & Legends (`kills >= 3`)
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
				next_track_agent = int(h.get("id", -1))

		# 7. Bustling trade caravans / boats
		if best_score < 56.0 and not sim.caravans.is_empty():
			var cvi: int = sim.rng.randi() % sim.caravans.size()
			var cv: Dictionary = sim.caravans[cvi]
			var cvp: Vector2 = cv.get("pos", Vector2.ZERO) as Vector2
			if is_finite(cvp.x) and is_finite(cvp.y) and not _was_recent(cvp):
				best_score = 54.0
				best_pos = cvp
				best_z = 1.42
				best_lbl = "Trade Caravan" if str(cv.get("kind", "cart")) == "cart" else "Riverboat Trade"
				best_hold = 4.6
				next_track_cv = int(cv.get("id", -1))

	# 8. Grand capitals, cities & scenic wonders (used by DRIFT mode and DIRECTOR fallback)
	if best_score < 42.0 and not sim.cities.is_empty():
		var tries: int = mini(sim.cities.size(), 10)
		for _t in range(tries):
			var rc: Dictionary = sim.cities[sim.rng.randi() % sim.cities.size()]
			var rct: Vector2i = rc.get("tile", Vector2i.ZERO)
			var rwp: Vector2 = sim.world.tile_to_world(rct.x, rct.y)
			if _was_recent(rwp) and _t < tries - 1:
				continue
			best_score = 40.0
			best_pos = rwp
			if mode == Mode.DRIFT:
				best_z = 1.08 if bool(rc.get("is_capital", false)) else 0.92
				best_hold = 7.5
			else:
				best_z = 1.38 if bool(rc.get("is_capital", false)) else 1.16
				best_hold = 4.8
			best_lbl = "%s (%s)" % [str(rc.get("name", "City")), RealmWorldSim.CITY_TIERS[clampi(int(rc.get("tier", 0)), 0, RealmWorldSim.CITY_TIERS.size() - 1)]]
			break

	if best_score < 0.0:
		if not sim.world.volcanoes.is_empty():
			var vt0: Vector2i = sim.world.volcanoes[0]
			best_pos = sim.world.tile_to_world(vt0.x, vt0.y)
			best_lbl = "Volcano Caldera"
		else:
			best_pos = Vector2(_world_w * 0.5, _world_h * 0.5)
			best_lbl = "Realm Overview"
		best_z = 0.92 if mode == Mode.DRIFT else 0.95
		best_hold = 7.5 if mode == Mode.DRIFT else 5.0

	var w_max: float = maxf(_world_w, 256.0)
	var h_max: float = maxf(_world_h, 256.0)
	if not (is_finite(best_pos.x) and is_finite(best_pos.y)):
		best_pos = Vector2(w_max * 0.5, h_max * 0.5)
	target_pos = Vector2(clampf(best_pos.x, 120.0, w_max - 120.0), clampf(best_pos.y, 120.0, h_max - 120.0))
	var eff_min_z: float = clampf(maxf(min_zoom if is_finite(min_zoom) else 0.25, 0.72), 0.25, 2.0)
	target_zoom = clampf(best_z if is_finite(best_z) else 1.25, eff_min_z, 2.15)
	current_label = best_lbl
	_hold_dur = best_hold
	_cur_is_event = is_ev
	_cur_event_priority = ev_prio
	_track_agent_id = next_track_agent
	_track_caravan_id = next_track_cv
	_track_prev_pos = target_pos
	_track_vel = Vector2.ZERO
	_record_visit(target_pos)
