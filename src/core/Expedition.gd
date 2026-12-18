class_name JungleExpedition
extends RefCounted

## Manages riverboat / canopy expeditions launched from a RIVER DOCK once a
## RAFT is crafted. Provides exact pre-launch supply calculators, event
## resolution, and an always-available Abort & Return option with partial
## supply refunds so crews are never unfairly wiped.

enum State {
	IDLE,
	OUTBOUND,
	AT_SITE,
	RETURNING,
	COMPLETED,
	ABORTED,
}

const SITES: Dictionary = {
	"TRADE_POST": {
		"id": "TRADE_POST",
		"name": "River Trade Post",
		"distance_days": 1.2,
		"base_food_per_crew": 3,
		"base_salves": 1,
		"base_risk": 0.14,
		"rewards_preview": {
			"ration": 6,
			"clay": 6,
			"herbs": 4,
			"treated_wood": 3,
		},
	},
	"STRANDED_CAMP": {
		"id": "STRANDED_CAMP",
		"name": "Stranded Camp",
		"distance_days": 1.8,
		"base_food_per_crew": 4,
		"base_salves": 2,
		"base_risk": 0.24,
		"rewards_preview": {
			"rescued_villager": 1,
			"vines": 5,
			"herbs": 4,
		},
	},
	"RUIN_SITE": {
		"id": "RUIN_SITE",
		"name": "Sunken Ruin Site",
		"distance_days": 2.4,
		"base_food_per_crew": 5,
		"base_salves": 2,
		"base_risk": 0.34,
		"rewards_preview": {
			"ruin_tech": 1,
			"treated_wood": 5,
			"chitin_plate": 3,
			"charcoal": 4,
		},
	},
	"SPORE_CORE_LAIR": {
		"id": "SPORE_CORE_LAIR",
		"name": "Spore Core Lair",
		"distance_days": 3.2,
		"base_food_per_crew": 7,
		"base_salves": 4,
		"base_risk": 0.48,
		"rewards_preview": {
			"spore_core": 2,
			"glow_gland": 4,
			"venom_sac": 4,
			"chitin_plate": 4,
		},
	},
}

const SITE_ORDER: Array[String] = [
	"TRADE_POST",
	"STRANDED_CAMP",
	"RUIN_SITE",
	"SPORE_CORE_LAIR",
]

var active: bool = false
var state: int = State.IDLE
var site_id: String = ""
var dock_building_id: int = -1
var crew_ids: Array[int] = []
var crew_stats_snapshot: Array[Dictionary] = []

var food_sent: int = 0
var salves_sent: int = 0
var salves_remaining: int = 0
var estimated_days: float = 0.0
var elapsed_seconds: float = 0.0
var total_duration_seconds: float = 1.0
var progress: float = 0.0
var return_chance: float = 0.0
var start_weather: int = GameConstants.Weather.CLEAR

var event_progress_marks: Array[float] = []
var events_triggered: int = 0
var pending_rewards: Dictionary = {}
var crew_injuries: Dictionary = {}
var rescued_villager_count: int = 0
var ruin_tech_found: int = 0
var event_log: Array[Dictionary] = []
var aborted: bool = false
var _site_reward_granted: bool = false


static func get_site_ids() -> Array[String]:
	return SITE_ORDER.duplicate()


static func get_site_def(p_site_id: String) -> Dictionary:
	return SITES.get(p_site_id, {})


static func calculate_plan(
	p_site_id: String,
	crew_stats: Array[Dictionary],
	has_raft: bool,
	weather: int
) -> Dictionary:
	if not SITES.has(p_site_id):
		return {
			"site_id": p_site_id,
			"site_name": "Unknown",
			"food_needed": 0,
			"salves_recommended": 0,
			"estimated_days": 0.0,
			"return_chance": 0.0,
			"risk_label": "INVALID",
			"rewards_preview": {},
			"can_launch": false,
			"blocker_reason": "Unknown expedition site.",
		}

	var def: Dictionary = SITES[p_site_id]
	var crew_count: int = crew_stats.size()
	var effective_crew: int = maxi(crew_count, 1)

	var weather_day_mult: float = 1.0
	var weather_food_mult: float = 1.0
	var weather_salve_mult: float = 1.0
	var weather_risk: float = 0.0
	match weather:
		GameConstants.Weather.RAIN:
			weather_day_mult = 1.15
			weather_food_mult = 1.15
			weather_salve_mult = 1.25
			weather_risk = 0.08
		GameConstants.Weather.MONSOON:
			weather_day_mult = 1.35
			weather_food_mult = 1.35
			weather_salve_mult = 1.5
			weather_risk = 0.20

	var total_str: float = 0.0
	var total_agi: float = 0.0
	var total_int: float = 0.0
	var total_hp_ratio: float = 0.0
	var trait_bonus: float = 0.0

	for cs in crew_stats:
		total_str += float(cs.get("strength", cs.get("str", 5)))
		total_agi += float(cs.get("agility", cs.get("agi", 5)))
		total_int += float(cs.get("intelligence", cs.get("int", 5)))
		var hp_val: float = float(cs.get("health", 100.0))
		var max_hp_val: float = maxf(float(cs.get("max_health", 100.0)), 1.0)
		total_hp_ratio += clampf(hp_val / max_hp_val, 0.1, 1.0)
		var traits: Array = cs.get("traits", [])
		for t in traits:
			var t_int: int = int(t)
			if t_int == GameConstants.Trait.TRACKER:
				trait_bonus += 0.20
			elif t_int == GameConstants.Trait.STALWART or t_int == GameConstants.Trait.VENOM_RESISTANT:
				trait_bonus += 0.05

	var avg_str: float = total_str / float(effective_crew) if crew_count > 0 else 5.0
	var avg_agi: float = total_agi / float(effective_crew) if crew_count > 0 else 5.0
	var avg_int: float = total_int / float(effective_crew) if crew_count > 0 else 5.0
	var avg_hp_ratio: float = total_hp_ratio / float(effective_crew) if crew_count > 0 else 1.0

	var speed_bonus: float = clampf(0.85 + (avg_agi - 4.0) * 0.03 + float(crew_count - 1) * 0.04, 0.85, 1.30)
	var stat_safety: float = clampf((avg_str + avg_int - 8.0) * 0.015, -0.05, 0.14)
	var crew_size_safety: float = minf(float(maxi(crew_count - 1, 0)) * 0.06, 0.18)
	var hp_penalty: float = maxf(0.0, (0.85 - avg_hp_ratio) * 0.35)

	var food_needed: int = int(ceil(float(def["base_food_per_crew"]) * float(effective_crew) * weather_food_mult))
	var salves_recommended: int = int(ceil(float(def["base_salves"]) * weather_salve_mult))
	var est_days: float = snappedf((float(def["distance_days"]) * weather_day_mult) / speed_bonus, 0.1)

	var base_risk: float = float(def["base_risk"]) + weather_risk + hp_penalty
	var return_pct: float = clampf(1.0 - base_risk + trait_bonus + stat_safety + crew_size_safety, 0.15, 0.98)

	var risk_label: String = "EXTREME"
	if return_pct >= 0.80:
		risk_label = "LOW"
	elif return_pct >= 0.60:
		risk_label = "MODERATE"
	elif return_pct >= 0.40:
		risk_label = "HIGH"

	var can_launch: bool = true
	var blocker: String = ""
	if not has_raft:
		can_launch = false
		blocker = "Requires a crafted Raft."
	elif crew_count <= 0:
		can_launch = false
		blocker = "Assign at least 1 villager."

	return {
		"site_id": p_site_id,
		"site_name": str(def["name"]),
		"food_needed": food_needed,
		"salves_recommended": salves_recommended,
		"estimated_days": est_days,
		"return_chance": snappedf(return_pct, 0.01),
		"risk_label": risk_label,
		"rewards_preview": (def["rewards_preview"] as Dictionary).duplicate(true),
		"can_launch": can_launch,
		"blocker_reason": blocker,
	}


func launch(
	p_site_id: String,
	p_dock_building_id: int,
	p_crew_ids: Array[int],
	p_crew_stats: Array[Dictionary],
	p_food_sent: int,
	p_salves_sent: int,
	p_has_raft: bool,
	p_weather: int
) -> Dictionary:
	if active:
		return {"ok": false, "error": "An expedition is already underway.", "plan": {}}

	var plan: Dictionary = calculate_plan(p_site_id, p_crew_stats, p_has_raft, p_weather)
	if not bool(plan["can_launch"]):
		return {"ok": false, "error": str(plan["blocker_reason"]), "plan": plan}
	if p_dock_building_id < 0:
		return {"ok": false, "error": "Build a River Dock first.", "plan": plan}
	if p_food_sent < int(plan["food_needed"]):
		return {
			"ok": false,
			"error": "Need %d food rations (only %d provided)." % [int(plan["food_needed"]), p_food_sent],
			"plan": plan,
		}

	active = true
	aborted = false
	state = State.OUTBOUND
	site_id = p_site_id
	dock_building_id = p_dock_building_id
	crew_ids = p_crew_ids.duplicate()
	crew_stats_snapshot.clear()
	for cs in p_crew_stats:
		crew_stats_snapshot.append(cs.duplicate(true))

	food_sent = p_food_sent
	salves_sent = p_salves_sent
	salves_remaining = p_salves_sent
	estimated_days = maxf(float(plan["estimated_days"]), 0.5)
	elapsed_seconds = 0.0
	total_duration_seconds = estimated_days * GameConstants.CYCLE_SECONDS
	progress = 0.0
	return_chance = float(plan["return_chance"])
	start_weather = p_weather

	event_progress_marks = [0.28, 0.55, 0.80]
	events_triggered = 0
	pending_rewards.clear()
	crew_injuries.clear()
	rescued_villager_count = 0
	ruin_tech_found = 0
	event_log.clear()
	_site_reward_granted = false

	var launch_ev := {
		"type": "launched",
		"site_id": site_id,
		"message": "Expedition departed for %s (ETA %.1f days)." % [str(plan["site_name"]), estimated_days],
	}
	event_log.append(launch_ev)
	return {"ok": true, "error": "", "plan": plan, "event": launch_ev}


func tick(
	dt_sim: float,
	day_phase: int,
	weather: int,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var emitted: Array[Dictionary] = []
	if not active:
		return emitted

	var pace: float = 1.0
	if weather == GameConstants.Weather.MONSOON:
		pace *= 0.80
	elif weather == GameConstants.Weather.RAIN:
		pace *= 0.92
	if day_phase == GameConstants.DayPhase.NIGHT:
		pace *= 0.88

	elapsed_seconds += maxf(dt_sim, 0.0) * pace
	progress = clampf(elapsed_seconds / maxf(total_duration_seconds, 1.0), 0.0, 1.0)

	# State transitions along journey arc
	if state == State.OUTBOUND and progress >= 0.48:
		state = State.AT_SITE
		if not _site_reward_granted:
			_site_reward_granted = true
			_apply_site_arrival_rewards()
			var site_ev := {
				"type": "site_reached",
				"site_id": site_id,
				"message": "Crew reached %s and secured cargo." % str(get_site_def(site_id).get("name", site_id)),
			}
			event_log.append(site_ev)
			emitted.append(site_ev)
	elif state == State.AT_SITE and progress >= 0.56:
		state = State.RETURNING

	# Resolve scheduled journey events
	while events_triggered < event_progress_marks.size() and progress >= event_progress_marks[events_triggered]:
		events_triggered += 1
		var ev: Dictionary = _resolve_random_event(weather, rng)
		event_log.append(ev)
		emitted.append(ev)

	# Journey completed
	if progress >= 1.0:
		state = State.COMPLETED
		active = false
		var surplus_food: int = 1 if weather == GameConstants.Weather.CLEAR and food_sent >= 4 else 0
		var done_ev := {
			"type": "completed",
			"site_id": site_id,
			"message": "Expedition returned from %s!" % str(get_site_def(site_id).get("name", site_id)),
			"rewards": pending_rewards.duplicate(true),
			"crew_ids": crew_ids.duplicate(),
			"crew_injuries": crew_injuries.duplicate(true),
			"rescued_villagers": rescued_villager_count,
			"ruin_tech": ruin_tech_found,
			"food_refund": surplus_food,
			"salves_refund": salves_remaining,
		}
		event_log.append(done_ev)
		emitted.append(done_ev)

	return emitted


func _apply_site_arrival_rewards() -> void:
	var def: Dictionary = get_site_def(site_id)
	var rewards: Dictionary = def.get("rewards_preview", {})
	for key in rewards.keys():
		var amount: int = int(rewards[key])
		if str(key) == "rescued_villager":
			rescued_villager_count += amount
		elif str(key) == "ruin_tech":
			ruin_tech_found += amount
		else:
			_add_pending_reward(str(key), amount)


func _add_pending_reward(item_id: String, amount: int) -> void:
	if amount <= 0:
		return
	pending_rewards[item_id] = int(pending_rewards.get(item_id, 0)) + amount


func _crew_has_trait(trait_id: int) -> bool:
	for cs in crew_stats_snapshot:
		for t in cs.get("traits", []):
			if int(t) == trait_id:
				return true
	return false


func _record_crew_injury(dmg: float, infection: float) -> void:
	if crew_ids.is_empty():
		return
	var capped_dmg: float = clampf(dmg, 0.0, 22.0)
	var capped_inf: float = clampf(infection, 0.0, 18.0)
	for cid in crew_ids:
		var prev: Dictionary = crew_injuries.get(cid, {"damage": 0.0, "infection": 0.0})
		# Never exceed fair survivable total per expedition (max 65 dmg, 45 infection).
		prev["damage"] = minf(float(prev["damage"]) + capped_dmg, 65.0)
		prev["infection"] = minf(float(prev["infection"]) + capped_inf, 45.0)
		crew_injuries[cid] = prev


func _resolve_random_event(weather: int, rng: RandomNumberGenerator) -> Dictionary:
	var roll: float = rng.randf()
	var hazard_bias: float = 0.0
	if weather == GameConstants.Weather.MONSOON:
		hazard_bias = 0.14
	elif weather == GameConstants.Weather.RAIN:
		hazard_bias = 0.06
	if _crew_has_trait(GameConstants.Trait.TRACKER):
		hazard_bias -= 0.12

	var event_kind: String = "herb_cache"
	if roll < clampf(0.24 + hazard_bias, 0.08, 0.42):
		event_kind = "ambush"
	elif roll < clampf(0.42 + hazard_bias, 0.22, 0.60):
		event_kind = "rapids"
	elif roll < 0.60:
		event_kind = "herb_cache"
	elif roll < 0.76:
		event_kind = "ruin_relic"
	elif roll < 0.88:
		event_kind = "trader"
	else:
		event_kind = "stranded_survivor"

	match event_kind:
		"ambush":
			var dmg: float = rng.randf_range(8.0, 16.0)
			var inf: float = 10.0
			if _crew_has_trait(GameConstants.Trait.TRACKER):
				dmg *= 0.6
				inf *= 0.5
			var msg: String = "Wild fauna ambush along the bank!"
			if salves_remaining > 0:
				salves_remaining -= 1
				inf = 0.0
				dmg *= 0.5
				msg = "Ambush repelled; used 1 salve to prevent infection."
			_record_crew_injury(dmg, inf)
			return {"type": "ambush", "message": msg, "damage": dmg, "infection": inf}

		"rapids":
			var delay_sec: float = total_duration_seconds * (0.06 if weather == GameConstants.Weather.MONSOON else 0.03)
			elapsed_seconds = maxf(elapsed_seconds - delay_sec, 0.0)
			var minor_dmg: float = rng.randf_range(3.0, 7.0)
			_record_crew_injury(minor_dmg, 0.0)
			return {
				"type": "rapids",
				"message": "Rough rapids slowed the raft slightly.",
				"delay_seconds": delay_sec,
			}

		"herb_cache":
			var herbs_found: int = rng.randi_range(2, 4)
			var vines_found: int = rng.randi_range(1, 3)
			_add_pending_reward("herbs", herbs_found)
			_add_pending_reward("vines", vines_found)
			return {
				"type": "herb_cache",
				"message": "Found a wild herb cache (+%d herbs, +%d vines)." % [herbs_found, vines_found],
				"rewards": {"herbs": herbs_found, "vines": vines_found},
			}

		"ruin_relic":
			var wood_found: int = rng.randi_range(1, 3)
			_add_pending_reward("treated_wood", wood_found)
			if site_id == "RUIN_SITE" or rng.randf() < 0.35:
				ruin_tech_found += 1
				return {
					"type": "ruin_relic",
					"message": "Recovered a ruin relic (+1 ruin tech, +%d treated wood)." % wood_found,
					"rewards": {"treated_wood": wood_found, "ruin_tech": 1},
				}
			var charcoal_found: int = rng.randi_range(2, 4)
			_add_pending_reward("charcoal", charcoal_found)
			return {
				"type": "ruin_relic",
				"message": "Salvaged dry ruin stores (+%d treated wood, +%d charcoal)." % [wood_found, charcoal_found],
				"rewards": {"treated_wood": wood_found, "charcoal": charcoal_found},
			}

		"trader":
			var rations: int = rng.randi_range(2, 4)
			var clay_amt: int = rng.randi_range(2, 4)
			_add_pending_reward("ration", rations)
			_add_pending_reward("clay", clay_amt)
			return {
				"type": "trader",
				"message": "Met a river trader (+%d rations, +%d clay)." % [rations, clay_amt],
				"rewards": {"ration": rations, "clay": clay_amt},
			}

		"stranded_survivor":
			rescued_villager_count += 1
			return {
				"type": "stranded_survivor",
				"message": "Discovered a stranded survivor willing to join camp!",
				"rescued_villagers": 1,
			}

	return {"type": "calm", "message": "Quiet stretch along the river."}


func abort_and_return() -> Dictionary:
	## Always available abort safety valve: recalls the crew immediately with
	## partial food/salve refund proportional to remaining trip progress plus any
	## loot already salvaged from earlier events.
	if not active:
		return {"ok": false, "error": "No active expedition to abort."}

	var refund_ratio: float = clampf(1.0 - progress * 0.65, 0.25, 0.90)
	var food_refund: int = int(floor(float(food_sent) * refund_ratio))
	var salves_refund: int = mini(salves_remaining, salves_sent)
	var partial_rewards: Dictionary = pending_rewards.duplicate(true)
	var crew_copy: Array[int] = crew_ids.duplicate()
	var injuries_copy: Dictionary = crew_injuries.duplicate(true)
	var rescued_copy: int = rescued_villager_count
	var tech_copy: int = ruin_tech_found
	var old_site: String = site_id

	active = false
	aborted = true
	state = State.ABORTED

	var abort_ev := {
		"type": "aborted",
		"site_id": old_site,
		"message": "Expedition recalled early (%d food, %d salves refunded)." % [food_refund, salves_refund],
		"food_refund": food_refund,
		"salves_refund": salves_refund,
		"rewards": partial_rewards,
		"crew_ids": crew_copy,
		"crew_injuries": injuries_copy,
		"rescued_villagers": rescued_copy,
		"ruin_tech": tech_copy,
	}
	event_log.append(abort_ev)

	return {
		"ok": true,
		"site_id": old_site,
		"refund_ratio": snappedf(refund_ratio, 0.01),
		"food_refund": food_refund,
		"salves_refund": salves_refund,
		"rewards": partial_rewards,
		"crew_ids": crew_copy,
		"crew_injuries": injuries_copy,
		"rescued_villagers": rescued_copy,
		"ruin_tech": tech_copy,
		"event": abort_ev,
	}


func get_status_dict() -> Dictionary:
	return {
		"active": active,
		"state": state,
		"site_id": site_id,
		"site_name": str(get_site_def(site_id).get("name", "")) if not site_id.is_empty() else "",
		"dock_building_id": dock_building_id,
		"crew_ids": crew_ids.duplicate(),
		"food_sent": food_sent,
		"salves_sent": salves_sent,
		"salves_remaining": salves_remaining,
		"estimated_days": estimated_days,
		"elapsed_seconds": elapsed_seconds,
		"total_duration_seconds": total_duration_seconds,
		"progress": progress,
		"return_chance": return_chance,
		"pending_rewards": pending_rewards.duplicate(true),
		"rescued_villager_count": rescued_villager_count,
		"ruin_tech_found": ruin_tech_found,
		"event_log": event_log.duplicate(true),
		"aborted": aborted,
	}


func to_dict() -> Dictionary:
	var injuries_ser: Dictionary = {}
	for k in crew_injuries.keys():
		injuries_ser[str(k)] = (crew_injuries[k] as Dictionary).duplicate(true)

	return {
		"active": active,
		"state": state,
		"site_id": site_id,
		"dock_building_id": dock_building_id,
		"crew_ids": crew_ids.duplicate(),
		"crew_stats_snapshot": crew_stats_snapshot.duplicate(true),
		"food_sent": food_sent,
		"salves_sent": salves_sent,
		"salves_remaining": salves_remaining,
		"estimated_days": estimated_days,
		"elapsed_seconds": elapsed_seconds,
		"total_duration_seconds": total_duration_seconds,
		"progress": progress,
		"return_chance": return_chance,
		"start_weather": start_weather,
		"event_progress_marks": event_progress_marks.duplicate(),
		"events_triggered": events_triggered,
		"pending_rewards": pending_rewards.duplicate(true),
		"crew_injuries": injuries_ser,
		"rescued_villager_count": rescued_villager_count,
		"ruin_tech_found": ruin_tech_found,
		"event_log": event_log.duplicate(true),
		"aborted": aborted,
		"site_reward_granted": _site_reward_granted,
	}


func from_dict(d: Dictionary) -> void:
	active = bool(d.get("active", false))
	state = int(d.get("state", State.IDLE))
	site_id = str(d.get("site_id", ""))
	dock_building_id = int(d.get("dock_building_id", -1))

	crew_ids.clear()
	for cid in d.get("crew_ids", []):
		crew_ids.append(int(cid))

	crew_stats_snapshot.clear()
	for cs in d.get("crew_stats_snapshot", []):
		if cs is Dictionary:
			crew_stats_snapshot.append((cs as Dictionary).duplicate(true))

	food_sent = int(d.get("food_sent", 0))
	salves_sent = int(d.get("salves_sent", 0))
	salves_remaining = int(d.get("salves_remaining", salves_sent))
	estimated_days = float(d.get("estimated_days", 0.0))
	elapsed_seconds = float(d.get("elapsed_seconds", 0.0))
	total_duration_seconds = maxf(float(d.get("total_duration_seconds", 1.0)), 1.0)
	progress = clampf(float(d.get("progress", 0.0)), 0.0, 1.0)
	return_chance = float(d.get("return_chance", 0.0))
	start_weather = int(d.get("start_weather", GameConstants.Weather.CLEAR))

	event_progress_marks.clear()
	for m in d.get("event_progress_marks", []):
		event_progress_marks.append(float(m))
	events_triggered = int(d.get("events_triggered", 0))

	pending_rewards = (d.get("pending_rewards", {}) as Dictionary).duplicate(true)

	crew_injuries.clear()
	var inj_raw: Dictionary = d.get("crew_injuries", {})
	for k in inj_raw.keys():
		if inj_raw[k] is Dictionary:
			crew_injuries[int(k)] = (inj_raw[k] as Dictionary).duplicate(true)

	rescued_villager_count = int(d.get("rescued_villager_count", 0))
	ruin_tech_found = int(d.get("ruin_tech_found", 0))

	event_log.clear()
	for ev in d.get("event_log", []):
		if ev is Dictionary:
			event_log.append((ev as Dictionary).duplicate(true))

	aborted = bool(d.get("aborted", false))
	_site_reward_granted = bool(d.get("site_reward_granted", false))
