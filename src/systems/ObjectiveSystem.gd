class_name ObjectiveSystem
extends RefCounted

## 5-chapter campaign progression, unlockable tech bonuses, lifetime run stats,
## and lively dawn event roller for Jungle Bonfire v1.0.0.

const CHAPTER_ORDER: Array[String] = [
	"first_flame",
	"fortress_green",
	"harvest_rot",
	"chart_river",
	"purge_apex",
]

const CHAPTER_DEFS: Dictionary = {
	"first_flame": {
		"index": 1,
		"title": "First Flame",
		"desc": "Build a Brazier or Still & survive to Day 2.",
		"rewards": {"wood": 10, "ration": 4, "salve": 1},
		"gear_rewards": {},
	},
	"fortress_green": {
		"index": 2,
		"title": "Fortress of Green",
		"desc": "Have 2+ Walls, 1+ Watchtower, and 2+ Guards.",
		"rewards": {"treated_wood": 10},
		"gear_rewards": {"blowdart": 1},
	},
	"harvest_rot": {
		"index": 3,
		"title": "Harvest the Rot",
		"desc": "Harvest a mutated corpse & build a Quarantine Bed.",
		"rewards": {"salve": 2, "herbs": 6},
		"gear_rewards": {"chitin_vest": 1},
	},
	"chart_river": {
		"index": 4,
		"title": "Chart the River",
		"desc": "Build a Dock, craft a Raft, & finish 1 Expedition (or Day 6).",
		"rewards": {"ration": 8, "ruin_tech": 1},
		"gear_rewards": {"chitin_pike": 1},
	},
	"purge_apex": {
		"index": 5,
		"title": "Purge the Apex",
		"desc": "Defeat Apex Alpha, collect a Spore Core, & survive Night 7.",
		"rewards": {"charcoal": 10, "salve": 3, "ration": 10},
		"gear_rewards": {},
	},
}

const TECH_IDS: Array[String] = [
	"ironwood_framing",
	"refined_torches",
	"antivenom_distillation",
	"chitin_forging",
]

var completed_chapters: Dictionary = {}
var unlocked_techs: Dictionary = {}

# Lifetime / run stats
var beasts_slain: int = 0
var mutants_slain: int = 0
var mutants_harvested: int = 0
var expeditions_completed: int = 0
var buildings_built: int = 0
var buildings_upgraded: int = 0
var boss_defeated: bool = false
var victory_reached: bool = false
var endless_mode: bool = false
var best_day_ever: int = 1
var last_event_id: String = ""

# Cached progress snapshot for UI / HUD Goal Chip
var _active_index: int = 0
var _active_progress_text: String = "0/2"
var _active_progress_ratio: float = 0.0


func reset(keep_best_day: bool = true) -> void:
	var saved_best: int = best_day_ever if keep_best_day else 1
	completed_chapters.clear()
	unlocked_techs.clear()
	beasts_slain = 0
	mutants_slain = 0
	mutants_harvested = 0
	expeditions_completed = 0
	buildings_built = 0
	buildings_upgraded = 0
	boss_defeated = false
	victory_reached = false
	endless_mode = false
	best_day_ever = maxi(1, saved_best)
	last_event_id = ""
	_active_index = 0
	_active_progress_text = "0/2"
	_active_progress_ratio = 0.0


func record_day(day_number: int) -> void:
	if day_number > best_day_ever:
		best_day_ever = day_number


func record_enemy_kill(is_mutated: bool, is_boss: bool) -> void:
	beasts_slain += 1
	if is_mutated:
		mutants_slain += 1
	if is_boss:
		boss_defeated = true


func record_corpse_harvest(is_mutated: bool, is_boss: bool) -> void:
	if is_mutated or is_boss:
		mutants_harvested += 1


func record_building_built() -> void:
	buildings_built += 1


func record_building_upgraded() -> void:
	buildings_upgraded += 1


func record_expedition_completed() -> void:
	expeditions_completed += 1


# --- Tech Unlocks & Multipliers ---

func has_tech(tech_id: String) -> bool:
	return bool(unlocked_techs.get(tech_id, false))


func unlock_tech(tech_id: String) -> bool:
	if not TECH_IDS.has(tech_id):
		return false
	if has_tech(tech_id):
		return false
	unlocked_techs[tech_id] = true
	return true


func get_hp_mult() -> float:
	return 1.25 if has_tech("ironwood_framing") else 1.0


func get_light_mult() -> float:
	return 1.20 if has_tech("refined_torches") else 1.0


func get_fuel_mult() -> float:
	return 0.85 if has_tech("refined_torches") else 1.0


func get_spore_infection_mult() -> float:
	return 0.75 if has_tech("antivenom_distillation") else 1.0


func get_salve_craft_bonus() -> int:
	return 1 if has_tech("antivenom_distillation") else 0


func get_guard_dmg_mult() -> float:
	return 1.20 if has_tech("chitin_forging") else 1.0


# --- Chapter Evaluation ---

func evaluate_chapters(
	day_number: int,
	buildings: Array,
	villagers: Array,
	economy: EconomySystem
) -> Array[Dictionary]:
	record_day(day_number)
	var newly_completed: Array[Dictionary] = []

	var has_brazier_or_still: bool = false
	var wall_count: int = 0
	var tower_count: int = 0
	var has_quarantine: bool = false
	var has_dock: bool = false

	for b_var in buildings:
		if b_var == null:
			continue
		var b: JungleBuilding = b_var
		if not b.built:
			continue
		match b.type:
			GameConstants.BuildingType.BRAZIER, GameConstants.BuildingType.STILL:
				has_brazier_or_still = true
			GameConstants.BuildingType.WALL:
				wall_count += 1
			GameConstants.BuildingType.WATCHTOWER:
				tower_count += 1
			GameConstants.BuildingType.QUARANTINE_BED:
				has_quarantine = true
			GameConstants.BuildingType.DOCK:
				has_dock = true

	var guard_count: int = 0
	for v_var in villagers:
		if v_var == null:
			continue
		var v: JungleVillager = v_var
		if v.state == GameConstants.VillagerState.DEAD:
			continue
		if v.day_role == GameConstants.Role.GUARD or v.night_role == GameConstants.Role.GUARD or v.active_role == GameConstants.Role.GUARD:
			guard_count += 1

	var has_raft: bool = economy != null and economy.has_raft()
	var has_spore_core: bool = economy != null and economy.get_count("spore_core") > 0

	# Evaluate each chapter in sequence and record first incomplete as active
	_active_index = CHAPTER_ORDER.size()
	_active_progress_text = "DONE"
	_active_progress_ratio = 1.0

	for i in range(CHAPTER_ORDER.size()):
		var cid: String = CHAPTER_ORDER[i]
		if bool(completed_chapters.get(cid, false)):
			continue

		var done_steps: int = 0
		var total_steps: int = 2
		var is_done: bool = false

		match cid:
			"first_flame":
				total_steps = 2
				done_steps = (1 if has_brazier_or_still else 0) + (1 if day_number >= 2 else 0)
				is_done = has_brazier_or_still and day_number >= 2
			"fortress_green":
				total_steps = 3
				var w_ok: int = 1 if wall_count >= 2 else 0
				var t_ok: int = 1 if tower_count >= 1 else 0
				var g_ok: int = 1 if guard_count >= 2 else 0
				done_steps = w_ok + t_ok + g_ok
				is_done = (wall_count >= 2 and tower_count >= 1 and guard_count >= 2)
			"harvest_rot":
				total_steps = 2
				done_steps = (1 if mutants_harvested >= 1 else 0) + (1 if has_quarantine else 0)
				is_done = (mutants_harvested >= 1 and has_quarantine)
			"chart_river":
				total_steps = 3
				if day_number >= 6:
					done_steps = 3
					is_done = true
				else:
					done_steps = (1 if has_dock else 0) + (1 if has_raft else 0) + (1 if expeditions_completed >= 1 else 0)
					is_done = (has_dock and has_raft and expeditions_completed >= 1)
			"purge_apex":
				total_steps = 3
				done_steps = (1 if boss_defeated else 0) + (1 if has_spore_core else 0) + (1 if day_number >= 8 else 0)
				is_done = (boss_defeated and has_spore_core and day_number >= 8)

		if is_done:
			completed_chapters[cid] = true
			var def: Dictionary = CHAPTER_DEFS.get(cid, {})
			var rewards: Dictionary = def.get("rewards", {})
			var gear_rewards: Dictionary = def.get("gear_rewards", {})
			newly_completed.append({
				"id": cid,
				"index": i + 1,
				"title": str(def.get("title", cid)),
				"rewards": rewards.duplicate(true),
				"gear_rewards": gear_rewards.duplicate(true),
				"triggers_victory": (cid == "purge_apex" and not victory_reached),
			})
			if cid == "purge_apex" and not victory_reached:
				victory_reached = true
		elif _active_index == CHAPTER_ORDER.size():
			_active_index = i
			_active_progress_text = "%d/%d" % [done_steps, total_steps]
			_active_progress_ratio = clampf(float(done_steps) / float(maxi(1, total_steps)), 0.0, 1.0)

	return newly_completed


func is_chapter_complete(chapter_id: String) -> bool:
	return bool(completed_chapters.get(chapter_id, false))


func get_active_chapter() -> Dictionary:
	if _active_index >= CHAPTER_ORDER.size():
		return {
			"id": "endless",
			"index": CHAPTER_ORDER.size(),
			"title": "Endless Canopy" if endless_mode else "Victory!",
			"desc": "All 5 chapters complete. Survive as long as the ember burns.",
			"progress_text": "5/5",
			"progress_ratio": 1.0,
			"all_complete": true,
		}
	var cid: String = CHAPTER_ORDER[_active_index]
	var def: Dictionary = CHAPTER_DEFS.get(cid, {})
	return {
		"id": cid,
		"index": int(def.get("index", _active_index + 1)),
		"title": str(def.get("title", cid)),
		"desc": str(def.get("desc", "")),
		"progress_text": _active_progress_text,
		"progress_ratio": _active_progress_ratio,
		"all_complete": false,
	}


func get_all_chapters_status() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(CHAPTER_ORDER.size()):
		var cid: String = CHAPTER_ORDER[i]
		var def: Dictionary = CHAPTER_DEFS.get(cid, {})
		var done: bool = is_chapter_complete(cid)
		var active_here: bool = (i == _active_index)
		out.append({
			"id": cid,
			"index": i + 1,
			"title": str(def.get("title", cid)),
			"desc": str(def.get("desc", "")),
			"rewards": def.get("rewards", {}).duplicate(true),
			"gear_rewards": def.get("gear_rewards", {}).duplicate(true),
			"completed": done,
			"active": active_here,
			"progress_text": "DONE" if done else (_active_progress_text if active_here else "Locked"),
			"progress_ratio": 1.0 if done else (_active_progress_ratio if active_here else 0.0),
		})
	return out


func get_stats_dict(day_number: int) -> Dictionary:
	return {
		"days_survived": day_number,
		"best_day_ever": maxi(best_day_ever, day_number),
		"beasts_slain": beasts_slain,
		"mutants_slain": mutants_slain,
		"mutants_harvested": mutants_harvested,
		"expeditions_completed": expeditions_completed,
		"buildings_built": buildings_built,
		"buildings_upgraded": buildings_upgraded,
		"boss_defeated": boss_defeated,
		"victory_reached": victory_reached,
		"endless_mode": endless_mode,
		"chapters_completed": completed_chapters.size(),
		"techs_unlocked": unlocked_techs.size(),
	}


# --- Lively Dawn Events ---

func roll_daily_event(day_number: int, weather: int, rng: RandomNumberGenerator) -> Dictionary:
	if day_number <= 1:
		return {}
	if rng.randf() > 0.65:
		return {}

	var pool: Array[String] = [
		"ironwood_windfall",
		"merchant_canoe",
		"stranded_scout",
		"spore_bloom",
		"monsoon_surge",
		"clear_skies_blessing",
	]
	# Avoid repeating the exact same event two days in a row
	if last_event_id != "" and pool.has(last_event_id):
		pool.erase(last_event_id)

	var ev_id: String = pool[rng.randi_range(0, pool.size() - 1)]
	last_event_id = ev_id

	match ev_id:
		"ironwood_windfall":
			return {
				"id": ev_id,
				"title": "Ironwood Windfall",
				"text": "Storm winds felled ancient timber near the clearing (+10 wood, +2 treated wood).",
				"severity": "good",
				"rewards": {"wood": 10, "treated_wood": 2},
			}
		"merchant_canoe":
			return {
				"id": ev_id,
				"title": "Merchant Canoe",
				"text": "A river trader drifted past and gifted supplies (+4 ration, +3 clay, +2 charcoal).",
				"severity": "good",
				"rewards": {"ration": 4, "clay": 3, "charcoal": 2},
			}
		"stranded_scout":
			return {
				"id": ev_id,
				"title": "Stranded Scout",
				"text": "A weary scout dropped a pack while passing (+1 salve, +5 herbs, +3 vines).",
				"severity": "good",
				"rewards": {"salve": 1, "herbs": 5, "vines": 3},
				"recruit_chance": 0.40,
			}
		"spore_bloom":
			return {
				"id": ev_id,
				"title": "Spore Bloom",
				"text": "Glowing mushrooms burst near camp (+4 herbs, +1 glow gland). Watch infection!",
				"severity": "warn",
				"rewards": {"herbs": 4, "glow_gland": 1},
			}
		"monsoon_surge":
			var extra_water: int = 8 if weather != GameConstants.Weather.CLEAR else 5
			return {
				"id": ev_id,
				"title": "Monsoon Surge",
				"text": "Heavy downpour filled every basin (+%d water, +3 fish)." % extra_water,
				"severity": "info",
				"rewards": {"water": extra_water, "fish": 3},
			}
		"clear_skies_blessing":
			return {
				"id": ev_id,
				"title": "Clear Skies Blessing",
				"text": "Bright canopy morning lifts spirits (+5 wood, +3 herbs, morale +10).",
				"severity": "good",
				"rewards": {"wood": 5, "herbs": 3},
				"morale_bonus": 10.0,
			}

	return {}


func to_dict() -> Dictionary:
	return {
		"completed_chapters": completed_chapters.duplicate(true),
		"unlocked_techs": unlocked_techs.duplicate(true),
		"beasts_slain": beasts_slain,
		"mutants_slain": mutants_slain,
		"mutants_harvested": mutants_harvested,
		"expeditions_completed": expeditions_completed,
		"buildings_built": buildings_built,
		"buildings_upgraded": buildings_upgraded,
		"boss_defeated": boss_defeated,
		"victory_reached": victory_reached,
		"endless_mode": endless_mode,
		"best_day_ever": best_day_ever,
		"last_event_id": last_event_id,
		"active_index": _active_index,
		"active_progress_text": _active_progress_text,
		"active_progress_ratio": _active_progress_ratio,
	}


func from_dict(d: Dictionary) -> void:
	completed_chapters.clear()
	unlocked_techs.clear()
	if d.has("completed_chapters") and d["completed_chapters"] is Dictionary:
		for k in d["completed_chapters"].keys():
			completed_chapters[str(k)] = bool(d["completed_chapters"][k])
	if d.has("unlocked_techs") and d["unlocked_techs"] is Dictionary:
		for tk in d["unlocked_techs"].keys():
			unlocked_techs[str(tk)] = bool(d["unlocked_techs"][tk])

	beasts_slain = int(d.get("beasts_slain", 0))
	mutants_slain = int(d.get("mutants_slain", 0))
	mutants_harvested = int(d.get("mutants_harvested", 0))
	expeditions_completed = int(d.get("expeditions_completed", 0))
	buildings_built = int(d.get("buildings_built", 0))
	buildings_upgraded = int(d.get("buildings_upgraded", 0))
	boss_defeated = bool(d.get("boss_defeated", false))
	victory_reached = bool(d.get("victory_reached", false))
	endless_mode = bool(d.get("endless_mode", false))
	best_day_ever = maxi(1, int(d.get("best_day_ever", 1)))
	last_event_id = str(d.get("last_event_id", ""))
	_active_index = clampi(int(d.get("active_index", 0)), 0, CHAPTER_ORDER.size())
	_active_progress_text = str(d.get("active_progress_text", "0/2"))
	_active_progress_ratio = clampf(float(d.get("active_progress_ratio", 0.0)), 0.0, 1.0)
