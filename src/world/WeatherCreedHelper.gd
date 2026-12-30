class_name WeatherCreedHelper
extends RefCounted

const _Doctrine = preload("res://src/world/EmpireDoctrine.gd")

## Living Realms v15.0.0 — Weather, Era Modifiers, Devotion/Dread/Creeds, Relics,
## Ruins & Refugees, Divine Grasp & Hover Cue, and Coliseum Writeback Helper.
## Strictly statically typed, strictly acyclic (depends only on RealmWorldGen),
## with zero per-tick temporary Dictionary/Array allocations.

enum WeatherState {
	CLEAR = 0,
	RAIN_STORM = 1,
	SNOW_ASHFALL = 2,
	PARTLY_CLOUDY = 3,
	OVERCAST = 4,
	DROUGHT = 5,
}

const CREED_IDS: Array[String] = [
	"NONE",
	"SUN_BLESSED",
	"ASH_BOUND",
	"BLOOD_SWORN",
	"RELIC_SEEKERS",
]

const WEATHER_NAMES: Array[String] = [
	"Clear",
	"Rainstorm",
	"Snow/Ash",
	"Partly Cloudy",
	"Overcast",
	"Drought",
]

const RELIC_KINDS: Array[String] = ["blade", "crown", "amulet", "banner", "orb"]
const RELIC_PREFIX_RUNED: Array[String] = ["Runed", "Ancient", "Storm-Etched", "Oathbound", "Gilded"]
const RELIC_PREFIX_MYTHIC: Array[String] = ["Mythic", "Godforged", "Eternal", "Sunfire", "Sovereign"]
const RELIC_NOUNS: Array[String] = ["Blade", "Crown", "Amulet", "Standard", "Orb"]

const MAX_COLISEUM_HISTORY: int = 50
const MAX_RELICS: int = 64
const MAX_RUINS: int = 40
const MAX_SIM_AGENTS: int = 520
const RACE_ASHVEIL: int = 2
const RACE_BLIGHT: int = 4
const REL_WAR: int = 0
const REL_TRUCE: int = 3
const WORLD_CENTER_POS := Vector2(3072.0, 3072.0)

const ERA_MODIFIERS := {
	"Age of Dawn": {
		"growth": 1.18, "war_chance": 0.65, "farm_mult": 1.12, "morale_delta": 3.0,
		"expand_mult": 1.10, "road_cost": 0.90, "trade_mult": 0.95, "tax_mult": 0.90,
		"tech_mult": 0.92, "combat_dmg": 0.92, "siege_mult": 0.85, "xp_mult": 1.00,
		"hero_chance": 0.90, "devotion_mult": 1.15, "relic_drop": 0.80,
		"disaster_mult": 0.70, "drought_bias": 0.05,
	},
	"Age of Expansion": {
		"growth": 1.22, "war_chance": 0.85, "farm_mult": 1.10, "morale_delta": 2.0,
		"expand_mult": 1.35, "road_cost": 0.78, "trade_mult": 1.18, "tax_mult": 1.08,
		"tech_mult": 1.05, "combat_dmg": 1.00, "siege_mult": 0.95, "xp_mult": 1.05,
		"hero_chance": 1.00, "devotion_mult": 1.05, "relic_drop": 0.95,
		"disaster_mult": 0.85, "drought_bias": 0.10,
	},
	"Age of Empires": {
		"growth": 1.08, "war_chance": 1.05, "farm_mult": 1.05, "morale_delta": 1.0,
		"expand_mult": 1.15, "road_cost": 0.85, "trade_mult": 1.32, "tax_mult": 1.28,
		"tech_mult": 1.25, "combat_dmg": 1.05, "siege_mult": 1.12, "xp_mult": 1.12,
		"hero_chance": 1.10, "devotion_mult": 1.10, "relic_drop": 1.10,
		"disaster_mult": 1.00, "drought_bias": 0.14,
	},
	"Age of Blood & Iron": {
		"growth": 0.90, "war_chance": 1.55, "farm_mult": 0.90, "morale_delta": -2.0,
		"expand_mult": 0.95, "road_cost": 1.10, "trade_mult": 0.82, "tax_mult": 1.15,
		"tech_mult": 1.00, "combat_dmg": 1.26, "siege_mult": 1.38, "xp_mult": 1.30,
		"hero_chance": 1.25, "devotion_mult": 0.95, "relic_drop": 1.30,
		"disaster_mult": 1.15, "drought_bias": 0.18,
	},
	"Age of Legends": {
		"growth": 1.06, "war_chance": 1.15, "farm_mult": 1.08, "morale_delta": 4.0,
		"expand_mult": 1.05, "road_cost": 0.92, "trade_mult": 1.20, "tax_mult": 1.18,
		"tech_mult": 1.32, "combat_dmg": 1.18, "siege_mult": 1.15, "xp_mult": 1.40,
		"hero_chance": 1.55, "devotion_mult": 1.40, "relic_drop": 1.65,
		"disaster_mult": 1.10, "drought_bias": 0.12,
	},
	"Age of Cataclysm": {
		"growth": 0.78, "war_chance": 1.40, "farm_mult": 0.72, "morale_delta": -4.5,
		"expand_mult": 0.80, "road_cost": 1.25, "trade_mult": 0.70, "tax_mult": 0.88,
		"tech_mult": 1.10, "combat_dmg": 1.32, "siege_mult": 1.42, "xp_mult": 1.45,
		"hero_chance": 1.40, "devotion_mult": 1.25, "relic_drop": 1.80,
		"disaster_mult": 1.65, "drought_bias": 0.32,
	},
}

const DEFAULT_ERA_MODS := {
	"growth": 1.0, "war_chance": 1.0, "farm_mult": 1.0, "morale_delta": 0.0,
	"expand_mult": 1.0, "road_cost": 1.0, "trade_mult": 1.0, "tax_mult": 1.0,
	"tech_mult": 1.0, "combat_dmg": 1.0, "siege_mult": 1.0, "xp_mult": 1.0,
	"hero_chance": 1.0, "devotion_mult": 1.0, "relic_drop": 1.0,
	"disaster_mult": 1.0, "drought_bias": 0.10,
}

var weather_state: int = WeatherState.CLEAR
var weather_timer: float = 28.0
var wind_vec: Vector2 = Vector2(0.85, 0.35)
var drought_heat: float = 0.0
var relics: Array[Dictionary] = []
var ruins: Array[Dictionary] = []
var coliseum_history: Array[Dictionary] = []
var grasp_state: Dictionary = {
	"active": false,
	"kind": "",
	"id": -1,
	"hold_pos": Vector2.ZERO,
	"charge_sec": 0.0,
}
var next_relic_id: int = 1
var next_ruin_id: int = 1

var _wind_target: Vector2 = Vector2(0.85, 0.35)
var _empty_hover: Dictionary = {}
var _hover_buf: Dictionary = {"kind": "", "id": -1, "label": "", "pos": Vector2.ZERO}
var _next_bout_id: int = 1
var _orphan_sweep_t: float = 0.0


func reset() -> void:
	weather_state = WeatherState.CLEAR
	weather_timer = 28.0
	wind_vec = Vector2(0.85, 0.35)
	_wind_target = Vector2(0.85, 0.35)
	drought_heat = 0.0
	relics.clear()
	ruins.clear()
	coliseum_history.clear()
	grasp_state["active"] = false
	grasp_state["kind"] = ""
	grasp_state["id"] = -1
	grasp_state["hold_pos"] = Vector2.ZERO
	grasp_state["origin_pos"] = Vector2.ZERO
	grasp_state["charge_sec"] = 0.0
	next_relic_id = 1
	next_ruin_id = 1
	_next_bout_id = 1
	_orphan_sweep_t = 0.0


static func build_weather_particle_image(kind: String) -> Image:
	## Pure CPU procedural mini-textures for weather particles (zero exit leaks; caller caches ImageTexture).
	if kind == "rain":
		var im := Image.create(16, 4, false, Image.FORMAT_RGBA8)
		for x in range(16):
			var u: float = float(x) / 15.0
			var core_a: float = clampf(pow(u, 0.72) * 0.96, 0.08, 1.0)
			if x >= 12:
				im.set_pixel(x, 1, Color(1.0, 1.0, 1.0, core_a))
				im.set_pixel(x, 2, Color(0.88, 0.96, 1.0, core_a * 0.85))
			elif x >= 4:
				im.set_pixel(x, 1, Color(0.82, 0.93, 1.0, core_a * 0.78))
				im.set_pixel(x, 2, Color(0.70, 0.86, 1.0, core_a * 0.36))
			else:
				im.set_pixel(x, 1, Color(0.72, 0.88, 1.0, core_a * 0.42))
		return im
	elif kind == "pollen":
		var im := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		for y in range(8):
			for x in range(8):
				var dx: float = (float(x) - 3.5) / 3.5
				var dy: float = (float(y) - 3.5) / 3.5
				var d: float = sqrt(dx * dx + dy * dy)
				if d <= 1.0:
					var glow: float = pow(1.0 - d, 1.6)
					var core: float = 1.0 if d < 0.38 else 0.0
					im.set_pixel(x, y, Color(1.0, lerpf(0.92, 1.0, core), lerpf(0.62, 0.94, core), clampf(glow * 0.92 + core * 0.30, 0.0, 1.0)))
		return im
	elif kind == "leaf":
		var im := Image.create(10, 6, false, Image.FORMAT_RGBA8)
		for y in range(6):
			for x in range(10):
				var nx: float = (float(x) - 4.5) / 4.5
				var ny: float = (float(y) - 2.5) / 2.5
				var half_h: float = maxf(0.0, 1.0 - nx * nx * 0.92)
				if absf(ny) <= half_h:
					var vein: bool = (y == 2 or y == 3) and x >= 1 and x <= 8
					var shade: float = 0.82 if ny > 0.2 else (1.08 if vein else 0.96)
					im.set_pixel(x, y, Color(minf(1.0, shade), minf(1.0, shade * (0.94 if vein else 0.88)), minf(1.0, shade * 0.82), 0.95))
		return im
	elif kind == "ash":
		var im := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		for y in range(8):
			for x in range(8):
				var dx: float = absf(float(x) - 3.5)
				var dy: float = absf(float(y) - 3.5)
				var manh: float = dx + dy
				if manh <= 2.4:
					var bright: float = 1.0 if manh < 1.3 else 0.72
					im.set_pixel(x, y, Color(bright, bright, bright, 0.95 if manh < 1.6 else 0.62))
				elif (x == 3 or x == 4) and (y == 0 or y == 7):
					im.set_pixel(x, y, Color(0.86, 0.86, 0.86, 0.38))
				elif (y == 3 or y == 4) and (x == 0 or x == 7):
					im.set_pixel(x, y, Color(0.86, 0.86, 0.86, 0.38))
		return im
	elif kind == "ripple":
		var im := Image.create(12, 8, false, Image.FORMAT_RGBA8)
		for y in range(8):
			for x in range(12):
				var dx: float = (float(x) - 5.5) / 5.0
				var dy: float = (float(y) - 3.5) / 3.0
				var d: float = sqrt(dx * dx + dy * dy)
				var ring: float = maxf(0.0, 1.0 - absf(d - 0.78) * 5.2)
				if ring > 0.06:
					im.set_pixel(x, y, Color(0.92, 0.98, 1.0, ring * 0.92))
		return im
	var fb := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	fb.fill(Color.WHITE)
	return fb


func _get_world_dims(world_ref: RealmWorldGen) -> Vector2i:
	if world_ref != null:
		var vw: Variant = world_ref.get("map_w")
		var vh: Variant = world_ref.get("map_h")
		var vs: Variant = world_ref.get("map_size")
		var mw: int = int(vw) if (vw is int and int(vw) > 0) else (int(vs) if (vs is int and int(vs) > 0) else RealmWorldGen.MAP_SIZE)
		var mh: int = int(vh) if (vh is int and int(vh) > 0) else (int(vs) if (vs is int and int(vs) > 0) else mw)
		return Vector2i(mw, mh)
	return Vector2i(RealmWorldGen.MAP_SIZE, RealmWorldGen.MAP_SIZE)


func _get_world_px_vec(world_ref: RealmWorldGen) -> Vector2:
	if world_ref != null:
		var vw: Variant = world_ref.get("world_w_px")
		var vh: Variant = world_ref.get("world_h_px")
		var vp: Variant = world_ref.get("world_px")
		var dims: Vector2i = _get_world_dims(world_ref)
		var wx: float = float(vw) if ((vw is int or vw is float) and float(vw) > 0.0) else (float(vp) if ((vp is int or vp is float) and float(vp) > 0.0) else float(dims.x * RealmWorldGen.TILE_PX))
		var wy: float = float(vh) if ((vh is int or vh is float) and float(vh) > 0.0) else float(dims.y * RealmWorldGen.TILE_PX)
		return Vector2(wx, wy)
	return Vector2(float(RealmWorldGen.WORLD_PX), float(RealmWorldGen.WORLD_PX))


func _sanitize_pos(p: Vector2, world_ref: RealmWorldGen = null) -> Vector2:
	var wpx: Vector2 = _get_world_px_vec(world_ref)
	var max_w: float = maxf(8.0, wpx.x - 8.0)
	var max_h: float = maxf(8.0, wpx.y - 8.0)
	var sx: float = wpx.x * 0.5 if (is_nan(p.x) or is_inf(p.x)) else p.x
	var sy: float = wpx.y * 0.5 if (is_nan(p.y) or is_inf(p.y)) else p.y
	return Vector2(clampf(sx, 8.0, max_w), clampf(sy, 8.0, max_h))


func _sanitize_float(v: float, fallback: float = 0.0) -> float:
	if is_nan(v) or is_inf(v):
		return fallback
	return v


func get_weather_name(state: int = -1) -> String:
	var st: int = weather_state if state < 0 else state
	if st >= 0 and st < WEATHER_NAMES.size():
		return WEATHER_NAMES[st]
	return "Clear"


func get_legacy_weather_code(state: int = -1) -> int:
	var st: int = weather_state if state < 0 else state
	if st == WeatherState.RAIN_STORM:
		return 1
	if st == WeatherState.SNOW_ASHFALL:
		return 2
	return 0


func get_weather_farm_mult() -> float:
	if weather_state == WeatherState.RAIN_STORM:
		return 1.10
	if weather_state == WeatherState.DROUGHT:
		return lerpf(0.86, 0.62, clampf(drought_heat, 0.0, 1.0))
	if weather_state == WeatherState.SNOW_ASHFALL:
		return 0.85
	if weather_state == WeatherState.OVERCAST:
		return 0.96
	return 1.0


func get_era_modifiers(era_name: String) -> Dictionary:
	if ERA_MODIFIERS.has(era_name):
		return ERA_MODIFIERS[era_name] as Dictionary
	return DEFAULT_ERA_MODS


func ensure_kingdom_defaults(k: Dictionary) -> void:
	if k.is_empty():
		return
	if not k.has("devotion"):
		k["devotion"] = 0.0
	else:
		k["devotion"] = clampf(_sanitize_float(float(k["devotion"]), 0.0), 0.0, 100.0)
	if not k.has("dread"):
		k["dread"] = 0.0
	else:
		k["dread"] = clampf(_sanitize_float(float(k["dread"]), 0.0), 0.0, 100.0)
	if not k.has("last_miracle") or not (k["last_miracle"] is Dictionary):
		k["last_miracle"] = {"power": "", "year": 0, "kind": ""}
	if not k.has("creed") or not CREED_IDS.has(str(k["creed"])):
		k["creed"] = "NONE"
	# v16.0.0 Empire Doctrine & Politics defaults (v7 save-compatible backfill)
	var kid: int = int(k.get("id", 0))
	var race: int = int(k.get("race", 0))
	var arch: String = str(k.get("archetype", ""))
	var did: String = str(k.get("doctrine_id", "")).strip_edges().to_lower()
	if did.is_empty() or not _Doctrine.DOCTRINES.has(did):
		if not did.is_empty():
			did = _Doctrine.map_legacy_tradition(did)
		else:
			did = _Doctrine.roll_doctrine_for_kingdom(race, kid * 37 + race * 13 + 7, arch)
		k["doctrine_id"] = did
	var d_def: Dictionary = _Doctrine.get_doctrine(did)
	k["doctrine_name"] = str(d_def["name"])
	if not k.has("stability"):
		var mods: Dictionary = d_def.get("world_mods", {}) as Dictionary
		var s_bonus: float = float(mods.get("stability_bonus", 0.0))
		k["stability"] = clampf(72.0 + s_bonus + float(posmod(kid * 17, 13) - 6), 55.0, 95.0)
	else:
		k["stability"] = clampf(_sanitize_float(float(k["stability"]), 72.0), 0.0, 100.0)
	if not k.has("loyalty"):
		k["loyalty"] = clampf(78.0 + float(posmod(kid * 23, 15) - 7), 60.0, 96.0)
	else:
		k["loyalty"] = clampf(_sanitize_float(float(k["loyalty"]), 78.0), 0.0, 100.0)
	if not k.has("council_mood") or str(k["council_mood"]).is_empty():
		var st_val: float = float(k["stability"])
		if st_val >= 75.0:
			k["council_mood"] = "Unified"
		elif st_val >= 48.0:
			k["council_mood"] = "Steady"
		elif st_val >= 26.0:
			k["council_mood"] = "Restless"
		else:
			k["council_mood"] = "Fractured"
	if not k.has("sovereign_id"):
		k["sovereign_id"] = -1


func set_weather_state(sim: RefCounted, state: int, duration_sec: float = 28.0) -> void:
	var clamped_state: int = clampi(state, WeatherState.CLEAR, WeatherState.DROUGHT)
	weather_state = clamped_state
	weather_timer = maxf(1.0, _sanitize_float(duration_sec, 28.0))
	var rng_obj: RandomNumberGenerator = sim.get("rng") as RandomNumberGenerator if sim != null else null
	_pick_wind_target_for_state(rng_obj, clamped_state)
	wind_vec = _wind_target
	if sim != null:
		sim.set("weather", get_legacy_weather_code(clamped_state))
		sim.emit_signal("weather_changed", weather_state, wind_vec)


func _pick_wind_target_for_state(rng_obj: RandomNumberGenerator, state: int) -> void:
	var base_ang: float = rng_obj.randf() * TAU if rng_obj != null else 0.39
	var speed: float = 0.72
	match state:
		WeatherState.RAIN_STORM:
			speed = 1.45
		WeatherState.SNOW_ASHFALL:
			speed = 1.15
		WeatherState.OVERCAST:
			speed = 0.90
		WeatherState.PARTLY_CLOUDY:
			speed = 0.70
		WeatherState.DROUGHT:
			speed = 0.32
		_:
			speed = 0.55
	_wind_target = Vector2(cos(base_ang), sin(base_ang)) * speed


func tick_weather(sim: RefCounted, dt: float) -> void:
	if sim == null or dt <= 0.0:
		return
	var step_dt: float = minf(dt, 1.0)
	_orphan_sweep_t += step_dt
	if _orphan_sweep_t >= 2.0:
		_orphan_sweep_t = 0.0
		if not relics.is_empty():
			var world_sw: RealmWorldGen = sim.get("world") as RealmWorldGen
			for r: Dictionary in relics:
				var cid_sw: int = int(r.get("carrier_id", -1))
				if cid_sw >= 0:
					var holder: Dictionary = sim.call("get_agent_by_id", cid_sw) as Dictionary
					if holder.is_empty() or float(holder.get("hp", 0.0)) <= 0.0:
						r["carrier_id"] = -1
						var rpos_sw: Vector2 = _sanitize_pos(r.get("pos", _get_world_px_vec(world_sw) * 0.5) as Vector2, world_sw)
						r["pos"] = rpos_sw
						if world_sw != null:
							r["tile"] = world_sw.world_to_tile(rpos_sw)
						sim.emit_signal("relic_event", "dropped", r)
	wind_vec = wind_vec.lerp(_wind_target, clampf(step_dt * 0.45, 0.0, 1.0))
	if weather_state == WeatherState.DROUGHT:
		drought_heat = clampf(drought_heat + step_dt * 0.035, 0.0, 1.0)
	elif weather_state == WeatherState.RAIN_STORM or weather_state == WeatherState.SNOW_ASHFALL:
		drought_heat = clampf(drought_heat - step_dt * 0.065, 0.0, 1.0)
	else:
		drought_heat = clampf(drought_heat - step_dt * 0.025, 0.0, 1.0)

	weather_timer -= step_dt
	if weather_timer > 0.0:
		return

	var era_name: String = str(sim.get("era_name"))
	var era_mods: Dictionary = get_era_modifiers(era_name)
	var drought_bias: float = float(era_mods.get("drought_bias", 0.10))
	var m: int = int(sim.get("month"))
	var rng_obj: RandomNumberGenerator = sim.get("rng") as RandomNumberGenerator
	var r: float = rng_obj.randf() if rng_obj != null else 0.5
	var nxt: int = WeatherState.CLEAR
	if m >= 10 or m <= 2:
		if r < 0.34:
			nxt = WeatherState.SNOW_ASHFALL
		elif r < 0.58:
			nxt = WeatherState.OVERCAST
		elif r < 0.76:
			nxt = WeatherState.PARTLY_CLOUDY
		else:
			nxt = WeatherState.CLEAR
	elif m >= 7 and m <= 9:
		if r < 0.30:
			nxt = WeatherState.RAIN_STORM
		elif r < 0.52:
			nxt = WeatherState.OVERCAST
		elif r < 0.52 + drought_bias * 0.65:
			nxt = WeatherState.DROUGHT
		elif r < 0.80:
			nxt = WeatherState.PARTLY_CLOUDY
		else:
			nxt = WeatherState.CLEAR
	else:
		if r < drought_bias:
			nxt = WeatherState.DROUGHT
		elif r < drought_bias + 0.18:
			nxt = WeatherState.RAIN_STORM
		elif r < drought_bias + 0.34:
			nxt = WeatherState.OVERCAST
		elif r < drought_bias + 0.60:
			nxt = WeatherState.PARTLY_CLOUDY
		else:
			nxt = WeatherState.CLEAR
	if nxt == weather_state and r > 0.35:
		nxt = WeatherState.PARTLY_CLOUDY if weather_state == WeatherState.CLEAR else WeatherState.CLEAR
	weather_state = nxt
	weather_timer = rng_obj.randf_range(22.0, 38.0) if rng_obj != null else 28.0
	_pick_wind_target_for_state(rng_obj, nxt)
	sim.set("weather", get_legacy_weather_code(nxt))
	sim.emit_signal("weather_changed", weather_state, wind_vec)


func record_power_cast(sim: RefCounted, power_id: String, world_pos: Vector2, charge_mult: float = 1.0) -> void:
	if sim == null:
		return
	var k_arr: Array = sim.get("kingdoms") as Array
	if k_arr == null or k_arr.is_empty():
		return
	var dev_d: float = 0.0
	var dread_d: float = 0.0
	var kind_lbl: String = "omen"
	var aoe_mode: bool = false
	match power_id:
		"golden_age":
			dev_d = 18.0; dread_d = -6.0; kind_lbl = "blessing"
		"bloom":
			dev_d = 14.0; dread_d = -4.0; kind_lbl = "blessing"
		"spawn_champion":
			dev_d = 12.0; dread_d = -2.0; kind_lbl = "blessing"
		"raise_city":
			dev_d = 15.0; dread_d = -3.0; kind_lbl = "blessing"
		"festival":
			dev_d = 14.0; dread_d = -5.0; kind_lbl = "blessing"
		"spawn_herd":
			dev_d = 8.0; dread_d = -2.0; kind_lbl = "blessing"
		"meteor_shower":
			dev_d = 2.0; dread_d = 18.0; kind_lbl = "cataclysm"; aoe_mode = true
		"lightning":
			dev_d = -2.0; dread_d = 14.0; kind_lbl = "wrath"; aoe_mode = true
		"quake":
			dev_d = -2.0; dread_d = 15.0; kind_lbl = "cataclysm"; aoe_mode = true
		"tornado":
			dev_d = -2.0; dread_d = 14.0; kind_lbl = "wrath"; aoe_mode = true
		"blight_seed":
			dev_d = -6.0; dread_d = 16.0; kind_lbl = "blight"; aoe_mode = true
		"apex_raid":
			dev_d = -5.0; dread_d = 18.0; kind_lbl = "wrath"; aoe_mode = true
		"spark_war":
			dev_d = -3.0; dread_d = 12.0; kind_lbl = "war"
		"erupt":
			dev_d = 4.0; dread_d = 16.0; kind_lbl = "ash"; aoe_mode = true
		"storm":
			dev_d = 4.0; dread_d = 4.0; kind_lbl = "weather"
		_:
			return

	var era_mods: Dictionary = get_era_modifiers(str(sim.get("era_name")))
	var dev_mult: float = float(era_mods.get("devotion_mult", 1.0))
	var scale: float = clampf(_sanitize_float(charge_mult, 1.0), 1.0, 2.2)
	var cap_map: Dictionary = sim.get("capital_pos_map") as Dictionary
	var world_p: RealmWorldGen = sim.get("world") as RealmWorldGen
	var fallback_center: Vector2 = _get_world_px_vec(world_p) * 0.5
	var hit_any: bool = false
	if aoe_mode:
		for kv in k_arr:
			var k: Dictionary = kv as Dictionary
			if not bool(k.get("alive", false)):
				continue
			var kid: int = int(k["id"])
			var kp: Vector2 = cap_map.get(kid, fallback_center) as Vector2
			if kp.distance_squared_to(world_pos) <= 460.0 * 460.0:
				_apply_miracle_to_kingdom(sim, k, power_id, kind_lbl, dev_d * dev_mult * scale, dread_d * scale)
				hit_any = true
	if not hit_any:
		var near_k: Dictionary = sim.call("_find_kingdom_near", world_pos) as Dictionary
		if not near_k.is_empty():
			_apply_miracle_to_kingdom(sim, near_k, power_id, kind_lbl, dev_d * dev_mult * scale, dread_d * scale)


func _apply_miracle_to_kingdom(sim: RefCounted, k: Dictionary, power_id: String, kind_lbl: String, dev_delta: float, dread_delta: float) -> void:
	ensure_kingdom_defaults(k)
	k["devotion"] = clampf(float(k["devotion"]) + dev_delta, 0.0, 100.0)
	k["dread"] = clampf(float(k["dread"]) + dread_delta, 0.0, 100.0)
	k["last_miracle"] = {"power": power_id, "year": int(sim.get("year")), "kind": kind_lbl}
	evaluate_kingdom_creed(sim, k)


func evaluate_kingdom_creed(sim: RefCounted, k: Dictionary) -> String:
	if sim == null or k.is_empty():
		return "NONE"
	ensure_kingdom_defaults(k)
	var kid: int = int(k["id"])
	var prev_creed: String = str(k["creed"])
	var dev: float = float(k["devotion"])
	var drd: float = float(k["dread"])
	var lm: Dictionary = k["last_miracle"] as Dictionary
	var last_pow: String = str(lm.get("power", ""))
	var race: int = int(k.get("race", 0))

	var carried_relics: int = 0
	for r: Dictionary in relics:
		var cid_r: int = int(r.get("carrier_id", -1))
		if cid_r >= 0:
			var carrier: Dictionary = sim.call("get_agent_by_id", cid_r) as Dictionary
			if not carrier.is_empty() and int(carrier.get("kingdom_id", -1)) == kid:
				carried_relics += 1

	var next_creed: String = prev_creed
	if carried_relics >= 2 or (carried_relics >= 1 and dev >= 22.0 and drd < 50.0):
		next_creed = "RELIC_SEEKERS"
	elif (last_pow == "erupt" or last_pow == "meteor_shower" or last_pow == "quake") and drd >= 24.0:
		next_creed = "ASH_BOUND"
	elif race == RACE_ASHVEIL and drd >= 20.0 and dev >= 14.0:
		next_creed = "ASH_BOUND"
	elif drd >= 32.0 and drd > dev + 8.0:
		next_creed = "BLOOD_SWORN"
	elif dev >= 32.0 and dev >= drd + 8.0:
		next_creed = "SUN_BLESSED"

	if next_creed != prev_creed:
		k["creed"] = next_creed
		sim.emit_signal("creed_changed", kid, next_creed)
	return next_creed


func is_agent_held(aid: int) -> bool:
	return bool(grasp_state["active"]) and str(grasp_state["kind"]) != "relic" and int(grasp_state["id"]) == aid


func on_agent_death(sim: RefCounted, victim: Dictionary) -> Dictionary:
	if sim == null or victim.is_empty():
		return {}
	var world_ref: RealmWorldGen = sim.get("world") as RealmWorldGen
	var vid: int = int(victim.get("id", -1))
	var cur_year: int = int(sim.get("year"))
	var drop_pos: Vector2 = _sanitize_pos(victim.get("pos", _get_world_px_vec(world_ref) * 0.5) as Vector2, world_ref)
	var drop_tile: Vector2i = world_ref.world_to_tile(drop_pos) if world_ref != null else Vector2i.ZERO

	# First drop ALL carried relics back onto the ground
	var first_dropped: Dictionary = {}
	for r: Dictionary in relics:
		if int(r.get("carrier_id", -1)) == vid:
			r["carrier_id"] = -1
			r["pos"] = drop_pos
			r["tile"] = drop_tile
			sim.emit_signal("relic_event", "dropped", r)
			sim.call("_log", "Y%d: %s fell to the ground!" % [cur_year, str(r["name"])], Color(1.0, 0.84, 0.36), drop_pos, "crown")
			if first_dropped.is_empty():
				first_dropped = r
	if not first_dropped.is_empty():
		return first_dropped

	# Forge a new Runed/Mythic relic when a Legend or Immortal falls
	var title: String = str(victim.get("title", ""))
	var is_legendary: bool = (title == "Legend" or title == "Immortal" or (bool(victim.get("is_hero", false)) and int(victim.get("kills", 0)) >= 7))
	if not is_legendary or relics.size() >= MAX_RELICS:
		return {}

	var is_mythic: bool = (title == "Immortal" or int(victim.get("kills", 0)) >= 12)
	var tier: String = "Mythic" if is_mythic else "Runed"
	var kind_i: int = posmod(next_relic_id * 7 + vid, RELIC_KINDS.size())
	var kind: String = RELIC_KINDS[kind_i]
	var prefix_pool: Array[String] = RELIC_PREFIX_RUNED
	if is_mythic:
		prefix_pool = RELIC_PREFIX_MYTHIC
	var prefix: String = prefix_pool[posmod(next_relic_id * 3 + cur_year, prefix_pool.size())]
	var rname: String = "%s %s of %s" % [prefix, RELIC_NOUNS[kind_i], str(victim.get("name", "Hero"))]
	var rel: Dictionary = {
		"id": next_relic_id,
		"name": rname,
		"tier": tier,
		"kind": kind,
		"pos": drop_pos,
		"tile": drop_tile,
		"carrier_id": -1,
		"origin_hero": str(victim.get("name", "Unknown")),
		"origin_year": cur_year,
		"bonus_str": 5 if is_mythic else 3,
		"bonus_agi": 3 if is_mythic else 2,
		"bonus_mor": 16 if is_mythic else 10,
	}
	next_relic_id += 1
	relics.append(rel)
	sim.emit_signal("relic_event", "dropped", rel)
	sim.call("_log", "Y%d: %s (%s) dropped where %s fell!" % [cur_year, rname, tier, str(victim.get("name", "Legend"))], Color(1.0, 0.86, 0.34), drop_pos, "crown")
	return rel


func on_city_razed(sim: RefCounted, city: Dictionary, attacker_kid: int, old_kid: int) -> Dictionary:
	if sim == null or city.is_empty():
		return {}
	var world_ref: RealmWorldGen = sim.get("world") as RealmWorldGen
	var cur_year: int = int(sim.get("year"))
	var c_tile: Vector2i = city.get("tile", Vector2i.ZERO) as Vector2i
	var c_wp: Vector2 = _sanitize_pos(world_ref.tile_to_world(c_tile.x, c_tile.y) if world_ref != null else _get_world_px_vec(world_ref) * 0.5, world_ref)
	var old_k: Dictionary = sim.call("get_kingdom", old_kid) as Dictionary
	var orig_race: int = int(old_k.get("race", 0)) if not old_k.is_empty() else 0
	var ruin_rec: Dictionary = {}

	if ruins.size() < MAX_RUINS:
		var atk_k: Dictionary = sim.call("get_kingdom", attacker_kid) as Dictionary
		var spore_claim: int = attacker_kid if (not atk_k.is_empty() and int(atk_k.get("race", -1)) == RACE_BLIGHT) else -1
		ruin_rec = {
			"id": next_ruin_id,
			"tile": c_tile,
			"pos": c_wp,
			"orig_race": orig_race,
			"orig_name": str(city.get("name", "Fallen Town")),
			"year_razed": cur_year,
			"claimed_by": spore_claim,
			"rebuild_prog": 0.0,
		}
		next_ruin_id += 1
		ruins.append(ruin_rec)

	# Spawn 2-3 fleeing refugees heading toward nearest surviving friendly city or inland safety
	var agents_arr: Array = sim.get("agents") as Array
	if old_kid >= 0 and agents_arr != null and agents_arr.size() < MAX_SIM_AGENTS:
		var ref_count: int = mini(3, MAX_SIM_AGENTS - agents_arr.size())
		var escape_pos: Vector2 = c_wp + Vector2(96.0, -72.0)
		var best_d2: float = INF
		var cities_arr: Array = sim.get("cities") as Array
		if cities_arr != null and world_ref != null:
			for ocv in cities_arr:
				var oc: Dictionary = ocv as Dictionary
				if int(oc.get("kingdom_id", -1)) == old_kid and int(oc.get("id", -1)) != int(city.get("id", -1)):
					var ot: Vector2i = oc["tile"] as Vector2i
					var owp: Vector2 = world_ref.tile_to_world(ot.x, ot.y)
					var d2: float = c_wp.distance_squared_to(owp)
					if d2 < best_d2:
						best_d2 = d2
						escape_pos = owp
		var rng_obj: RandomNumberGenerator = sim.get("rng") as RandomNumberGenerator
		for _ri in range(ref_count):
			var ox: float = rng_obj.randf_range(-20.0, 20.0) if rng_obj != null else 10.0
			var oy: float = rng_obj.randf_range(-20.0, 20.0) if rng_obj != null else -10.0
			var off := Vector2(ox, oy)
			var ref_a: Dictionary = sim.call("_spawn_agent", old_kid, -1, orig_race, "citizen", _sanitize_pos(c_wp + off, world_ref), false, false) as Dictionary
			if not ref_a.is_empty():
				ref_a["is_refugee"] = true
				ref_a["goal"] = "FLEE"
				ref_a["goal_label"] = "Fleeing %s" % str(city.get("name", "Ruins"))
				ref_a["mood"] = "Shaken"
				ref_a["target"] = _sanitize_pos(escape_pos + off * 1.4, world_ref)
				ref_a["morale"] = 26.0
				sim.call("add_agent_deed", ref_a, "Fled %s" % str(city.get("name", "Ruins")))
	return ruin_rec


func tick_ruins(sim: RefCounted, dt: float) -> void:
	if sim == null or ruins.is_empty() or dt <= 0.0:
		return
	var world_ref: RealmWorldGen = sim.get("world") as RealmWorldGen
	if world_ref == null:
		return
	var dims: Vector2i = _get_world_dims(world_ref)
	var mw: int = dims.x
	var mh: int = dims.y
	var owners: PackedInt32Array = world_ref.owner_grid
	if owners.size() < mw * mh:
		return
	var cur_year: int = int(sim.get("year"))
	for i in range(ruins.size() - 1, -1, -1):
		var ru: Dictionary = ruins[i]
		var rt: Vector2i = ru["tile"] as Vector2i
		if not world_ref.in_bounds(rt.x, rt.y):
			ruins.remove_at(i)
			continue
		var owner_id: int = owners[rt.y * mw + rt.x]
		var claimed: int = int(ru.get("claimed_by", -1))
		if claimed < 0 and owner_id >= 0:
			var ok_check: Dictionary = sim.call("get_kingdom", owner_id) as Dictionary
			if not ok_check.is_empty() and bool(ok_check.get("alive", false)):
				claimed = owner_id
				ru["claimed_by"] = claimed
		if claimed >= 0:
			var ck: Dictionary = sim.call("get_kingdom", claimed) as Dictionary
			if ck.is_empty() or not bool(ck.get("alive", false)):
				ru["claimed_by"] = -1
				continue
			var rate: float = 0.025 if int(ck.get("race", 0)) == RACE_BLIGHT else 0.018
			var prog: float = float(ru.get("rebuild_prog", 0.0)) + rate * dt
			ru["rebuild_prog"] = prog
			if prog >= 1.0:
				var rpos: Vector2 = _sanitize_pos(ru.get("pos", world_ref.tile_to_world(rt.x, rt.y)) as Vector2, world_ref)
				ck["stone"] = float(ck.get("stone", 0.0)) + 25.0
				ck["gold"] = float(ck.get("gold", 0.0)) + 30.0
				var is_spore: bool = int(ck.get("race", 0)) == RACE_BLIGHT
				var msg: String = "Y%d: %s %s the ruins of %s!" % [
					cur_year,
					str(ck.get("name", "Realm")),
					"infested" if is_spore else "rebuilt",
					str(ru.get("orig_name", "Old Town")),
				]
				sim.call("_log", msg, ck.get("color", Color.GOLD) as Color, rpos, "crown" if not is_spore else "skull")
				ruins.remove_at(i)


func tick_agent_v15(sim: RefCounted, world_ref: RealmWorldGen, city_map: Dictionary, a: Dictionary, dt: float) -> void:
	if a.is_empty():
		return
	var aid: int = int(a.get("id", -1))
	var pos: Vector2 = a["pos"] as Vector2
	var role: String = str(a.get("role", "citizen"))

	# Decay injury timer
	var inj_t: float = float(a.get("injury_timer", 0.0))
	if inj_t > 0.0:
		inj_t = maxf(0.0, inj_t - dt)
		a["injury_timer"] = inj_t
		if inj_t <= 0.0:
			a["injured"] = false

	# Weather gameplay tie-ins (rain dampens burn & nudges citizens toward shelter; drought stresses hunger)
	if weather_state == WeatherState.RAIN_STORM:
		var bt: float = float(a.get("burn_t", 0.0))
		if bt > 0.0:
			a["burn_t"] = maxf(0.0, bt - dt * 1.8)
		if role == "citizen" and int(a.get("combat_target_id", -1)) < 0 and not bool(a.get("is_refugee", false)):
			var cid_h: int = int(a.get("city_id", -1))
			if city_map.has(cid_h) and world_ref != null:
				var hc: Dictionary = city_map[cid_h] as Dictionary
				var hct: Vector2i = hc["tile"] as Vector2i
				var hwp: Vector2 = world_ref.tile_to_world(hct.x, hct.y)
				if pos.distance_squared_to(hwp) > 56.0 * 56.0:
					a["target"] = hwp
					a["goal"] = "REST"
					a["goal_label"] = "Sheltering from Rain"
	elif weather_state == WeatherState.DROUGHT and role != "farm" and role != "wildlife":
		var hu: float = float(a.get("hunger", 90.0))
		a["hunger"] = maxf(8.0, hu - dt * (0.65 + drought_heat * 0.95))

	# Ground relic pickup check (zero allocs when no relics exist)
	if not relics.is_empty() and role != "farm" and role != "wildlife" and world_ref != null:
		for r: Dictionary in relics:
			if int(r.get("carrier_id", -1)) == -1:
				var rp: Vector2 = r["pos"] as Vector2
				if pos.distance_squared_to(rp) <= 576.0:
					_assign_relic_to_agent(sim, world_ref, r, a)
					break
			elif int(r.get("carrier_id", -1)) == aid:
				r["pos"] = pos
				r["tile"] = world_ref.world_to_tile(pos)


func _assign_relic_to_agent(sim: RefCounted, world_ref: RealmWorldGen, r: Dictionary, a: Dictionary) -> void:
	var aid: int = int(a.get("id", -1))
	r["carrier_id"] = aid
	var apos: Vector2 = a["pos"] as Vector2
	r["pos"] = apos
	if world_ref != null:
		r["tile"] = world_ref.world_to_tile(apos)
	var b_str: int = int(r.get("bonus_str", 2))
	var b_agi: int = int(r.get("bonus_agi", 1))
	var b_mor: int = int(r.get("bonus_mor", 8))
	if a.has("stats") and a["stats"] is Dictionary:
		var sd: Dictionary = a["stats"] as Dictionary
		sd["str"] = clampi(int(sd.get("str", 10)) + b_str, 3, 45)
		sd["agi"] = clampi(int(sd.get("agi", 10)) + b_agi, 3, 45)
		sd["mor"] = clampi(int(sd.get("mor", 70)) + b_mor, 10, 100)
	a["dmg"] = float(a.get("dmg", 6.0)) + float(b_str) * 1.15
	a["morale"] = clampf(float(a.get("morale", 75.0)) + float(b_mor), 10.0, 100.0)
	a["relic_id"] = int(r["id"])
	if str(a.get("role", "")) == "citizen":
		a["title"] = "Relic-Bearer"
	if sim != null:
		sim.call("add_agent_deed", a, "Claimed %s" % str(r["name"]))
		sim.emit_signal("relic_event", "picked_up", r)
		sim.call("_log", "Y%d: %s claimed %s!" % [int(sim.get("year")), str(a.get("name", "Hero")), str(r["name"])], Color(1.0, 0.88, 0.40), apos, "crown")
		var k: Dictionary = sim.call("get_kingdom", int(a.get("kingdom_id", -1))) as Dictionary
		if not k.is_empty():
			evaluate_kingdom_creed(sim, k)


func _remove_relic_bonuses_from_agent(a: Dictionary, r: Dictionary) -> void:
	var b_str: int = int(r.get("bonus_str", 2))
	var b_agi: int = int(r.get("bonus_agi", 1))
	var b_mor: int = int(r.get("bonus_mor", 8))
	if a.has("stats") and a["stats"] is Dictionary:
		var sd: Dictionary = a["stats"] as Dictionary
		sd["str"] = clampi(int(sd.get("str", 10)) - b_str, 3, 45)
		sd["agi"] = clampi(int(sd.get("agi", 10)) - b_agi, 3, 45)
		sd["mor"] = clampi(int(sd.get("mor", 70)) - b_mor, 10, 100)
	a["dmg"] = maxf(2.0, float(a.get("dmg", 6.0)) - float(b_str) * 1.15)
	a["morale"] = clampf(float(a.get("morale", 75.0)) - float(b_mor), 5.0, 100.0)


func begin_divine_grasp(sim: RefCounted, world_pos: Vector2, radius_px: float = 24.0) -> Dictionary:
	var world_ref: RealmWorldGen = sim.get("world") as RealmWorldGen if sim != null else null
	var clamped: Vector2 = _sanitize_pos(world_pos, world_ref)
	var rad: float = maxf(8.0, _sanitize_float(radius_px, 24.0))
	var r2: float = rad * rad

	var best_kind: String = ""
	var best_id: int = -1
	var best_origin: Vector2 = clamped
	var best_d2: float = r2 + 0.01

	# Check ground relics first
	for r: Dictionary in relics:
		if int(r.get("carrier_id", -1)) != -1:
			continue
		var d2: float = clamped.distance_squared_to(r["pos"] as Vector2)
		if d2 <= best_d2:
			best_d2 = d2
			best_kind = "relic"
			best_id = int(r["id"])
			best_origin = r["pos"] as Vector2

	# Then check agents & beasts
	if sim != null:
		var agents_arr: Array = sim.get("agents") as Array
		if agents_arr != null:
			for av in agents_arr:
				var a: Dictionary = av as Dictionary
				if float(a.get("hp", 0.0)) <= 0.0:
					continue
				var d2_a: float = clamped.distance_squared_to(a["pos"] as Vector2)
				if d2_a < best_d2:
					best_d2 = d2_a
					var role_a: String = str(a.get("role", "citizen"))
					best_kind = "beast" if (role_a == "wildlife" or role_a == "farm") else "agent"
					best_id = int(a["id"])
					best_origin = a["pos"] as Vector2

	if best_id < 0:
		grasp_state["active"] = false
		grasp_state["kind"] = ""
		grasp_state["id"] = -1
		grasp_state["hold_pos"] = clamped
		grasp_state["origin_pos"] = clamped
		grasp_state["charge_sec"] = 0.0
		return {"ok": false, "active": false, "kind": "", "id": -1, "pos": clamped}

	grasp_state["active"] = true
	grasp_state["kind"] = best_kind
	grasp_state["id"] = best_id
	grasp_state["hold_pos"] = clamped
	grasp_state["origin_pos"] = best_origin
	grasp_state["charge_sec"] = 0.0
	if sim != null:
		sim.emit_signal("grasp_changed", true, best_kind, best_id, clamped)
	return {"ok": true, "active": true, "kind": best_kind, "id": best_id, "pos": clamped}


func move_divine_grasp(sim: RefCounted, world_pos: Vector2) -> void:
	if not bool(grasp_state["active"]):
		return
	var world_ref: RealmWorldGen = sim.get("world") as RealmWorldGen if sim != null else null
	var clamped: Vector2 = _sanitize_pos(world_pos, world_ref)
	grasp_state["hold_pos"] = clamped
	var kind: String = str(grasp_state["kind"])
	var gid: int = int(grasp_state["id"])
	if kind == "relic":
		for r: Dictionary in relics:
			if int(r["id"]) == gid:
				r["pos"] = clamped
				if world_ref != null:
					r["tile"] = world_ref.world_to_tile(clamped)
				return
	elif sim != null:
		var a: Dictionary = sim.call("get_agent_by_id", gid) as Dictionary
		if not a.is_empty():
			a["pos"] = clamped
			a["prev_pos"] = clamped
			a["target"] = clamped
			a["vel"] = Vector2.ZERO
			a["combat_target_id"] = -1


func release_divine_grasp(sim: RefCounted, world_pos: Vector2) -> Dictionary:
	var world_ref: RealmWorldGen = sim.get("world") as RealmWorldGen if sim != null else null
	if not bool(grasp_state["active"]):
		return {"ok": false, "active": false, "kind": "", "id": -1, "pos": _sanitize_pos(world_pos, world_ref), "reaction": "drop"}
	var drop_pos: Vector2 = _sanitize_pos(world_pos, world_ref)
	var dtile := Vector2i.ZERO
	if sim != null and world_ref != null:
		dtile = world_ref.world_to_tile(drop_pos)
		if not world_ref.is_walkable(dtile.x, dtile.y):
			var land_t: Vector2i = sim.call("_find_nearest_land_tile", dtile, 24) as Vector2i
			if land_t.x >= 0:
				dtile = land_t
				drop_pos = _sanitize_pos(world_ref.tile_to_world(land_t.x, land_t.y), world_ref)
			else:
				var origin_v: Variant = grasp_state.get("origin_pos", drop_pos)
				if origin_v is Vector2:
					drop_pos = _sanitize_pos(origin_v as Vector2, world_ref)
					dtile = world_ref.world_to_tile(drop_pos)

	var prev_kind: String = str(grasp_state["kind"])
	var prev_id: int = int(grasp_state["id"])
	var reaction: String = "drop"
	if prev_kind == "relic":
		for r: Dictionary in relics:
			if int(r["id"]) == prev_id:
				r["pos"] = drop_pos
				if world_ref != null:
					r["tile"] = dtile
				# Immediate relic pickup if dropped within 28px of a living non-farm/non-wildlife agent
				if sim != null:
					var agents_rel: Array = sim.get("agents") as Array
					if agents_rel != null:
						var best_a: Dictionary = {}
						var best_d2: float = 28.0 * 28.0
						for av in agents_rel:
							var ag: Dictionary = av as Dictionary
							if float(ag.get("hp", 0.0)) <= 0.0:
								continue
							var ag_role: String = str(ag.get("role", "citizen"))
							if ag_role == "farm" or ag_role == "wildlife":
								continue
							var d2_r: float = drop_pos.distance_squared_to(ag["pos"] as Vector2)
							if d2_r <= best_d2:
								best_d2 = d2_r
								best_a = ag
						if not best_a.is_empty():
							_assign_relic_to_agent(sim, world_ref, r, best_a)
							reaction = "relic_pickup"
				break
	elif sim != null:
		var a: Dictionary = sim.call("get_agent_by_id", prev_id) as Dictionary
		if not a.is_empty():
			a["pos"] = drop_pos
			a["prev_pos"] = drop_pos
			a["target"] = drop_pos
			a["vel"] = Vector2.ZERO
			a["flash"] = 0.45
			if prev_kind == "agent" and world_ref != null:
				var dims: Vector2i = _get_world_dims(world_ref)
				var mw: int = dims.x
				var mh: int = dims.y
				var owners: PackedInt32Array = world_ref.owner_grid
				if owners.size() >= mw * mh and world_ref.in_bounds(dtile.x, dtile.y):
					var tile_owner: int = owners[dtile.y * mw + dtile.x]
					var my_kid: int = int(a.get("kingdom_id", -1))
					if tile_owner >= 0 and tile_owner != my_kid:
						var rival_k: Dictionary = sim.call("get_kingdom", tile_owner) as Dictionary
						if not rival_k.is_empty() and bool(rival_k.get("alive", false)):
							reaction = "rival_duel"
							var agents_rv: Array = sim.get("agents") as Array
							var first_guard_id: int = -1
							var rallied: int = 0
							if agents_rv != null:
								for rv_v in agents_rv:
									var g: Dictionary = rv_v as Dictionary
									if float(g.get("hp", 0.0)) <= 0.0 or int(g.get("id", -1)) == prev_id:
										continue
									if int(g.get("kingdom_id", -1)) != tile_owner:
										continue
									var gr: String = str(g.get("role", "citizen"))
									if gr != "soldier" and gr != "hero" and gr != "captain":
										continue
									if drop_pos.distance_squared_to(g["pos"] as Vector2) <= 120.0 * 120.0:
										g["combat_target_id"] = prev_id
										g["goal"] = "FIGHT"
										g["goal_label"] = "Rally vs %s" % str(a.get("name", "Intruder"))
										g["target"] = drop_pos
										if first_guard_id < 0:
											first_guard_id = int(g["id"])
										rallied += 1
										if rallied >= 4:
											break
							a["combat_target_id"] = first_guard_id
							a["goal"] = "FIGHT" if first_guard_id >= 0 else "RALLY"
							a["goal_label"] = "Rival Duel!" if first_guard_id >= 0 else "Behind Enemy Lines"
							a["mood"] = "Alert"
							sim.call("_log", "Y%d: %s dropped into %s lands — guards rally!" % [int(sim.get("year")), str(a.get("name", "Unit")), str(rival_k.get("name", "rival"))], Color(1.0, 0.72, 0.34), drop_pos, "flame")

	grasp_state["active"] = false
	grasp_state["kind"] = ""
	grasp_state["id"] = -1
	grasp_state["hold_pos"] = drop_pos
	grasp_state["charge_sec"] = 0.0
	if sim != null:
		sim.emit_signal("grasp_changed", false, prev_kind, prev_id, drop_pos)
		sim.emit_signal("world_event_fx", "grasp_drop", drop_pos, Color(0.92, 0.84, 0.66))
	return {"ok": true, "active": false, "kind": prev_kind, "id": prev_id, "pos": drop_pos, "reaction": reaction}


func update_power_charge(_power_id: String, charge_sec: float) -> float:
	var c: float = clampf(_sanitize_float(charge_sec, 0.0), 0.0, 2.0)
	if bool(grasp_state["active"]):
		grasp_state["charge_sec"] = c
	return clampf(1.0 + (c * 0.5) * 1.2, 1.0, 2.2)


func get_hover_cue(world_ref: RealmWorldGen, agents_arr: Array, cities_arr: Array, world_pos: Vector2) -> Dictionary:
	if is_nan(world_pos.x) or is_nan(world_pos.y) or is_inf(world_pos.x) or is_inf(world_pos.y):
		return _empty_hover
	var wpx: Vector2 = _get_world_px_vec(world_ref)
	if world_pos.x < 0.0 or world_pos.y < 0.0 or world_pos.x > wpx.x or world_pos.y > wpx.y:
		return _empty_hover

	for r: Dictionary in relics:
		if int(r.get("carrier_id", -1)) != -1:
			continue
		var rp: Vector2 = r["pos"] as Vector2
		if world_pos.distance_squared_to(rp) <= 484.0:
			_hover_buf["kind"] = "relic"
			_hover_buf["id"] = int(r["id"])
			_hover_buf["label"] = "%s (%s)" % [str(r["name"]), str(r["tier"])]
			_hover_buf["pos"] = rp
			return _hover_buf

	var best_idx: int = -1
	var best_d2: float = 484.0
	for i in range(agents_arr.size()):
		var a: Dictionary = agents_arr[i] as Dictionary
		if float(a.get("hp", 0.0)) <= 0.0:
			continue
		var d2: float = world_pos.distance_squared_to(a["pos"] as Vector2)
		if d2 <= best_d2:
			best_d2 = d2
			best_idx = i
	if best_idx >= 0:
		var hit_a: Dictionary = agents_arr[best_idx] as Dictionary
		_hover_buf["kind"] = "agent"
		_hover_buf["id"] = int(hit_a["id"])
		_hover_buf["label"] = "%s (%s)" % [str(hit_a.get("name", "Unit")), str(hit_a.get("title", "Citizen"))]
		_hover_buf["pos"] = hit_a["pos"] as Vector2
		return _hover_buf

	for ru: Dictionary in ruins:
		var rup: Vector2 = ru["pos"] as Vector2
		if world_pos.distance_squared_to(rup) <= 784.0:
			_hover_buf["kind"] = "ruin"
			_hover_buf["id"] = int(ru["id"])
			_hover_buf["label"] = "Ruins of %s" % str(ru.get("orig_name", "Fallen Town"))
			_hover_buf["pos"] = rup
			return _hover_buf

	if world_ref != null:
		for cv in cities_arr:
			var c: Dictionary = cv as Dictionary
			var ct: Vector2i = c["tile"] as Vector2i
			var cp: Vector2 = world_ref.tile_to_world(ct.x, ct.y)
			if world_pos.distance_squared_to(cp) <= 1296.0:
				_hover_buf["kind"] = "city"
				_hover_buf["id"] = int(c["id"])
				_hover_buf["label"] = "%s (Pop %d)" % [str(c.get("name", "City")), int(c.get("pop", 0))]
				_hover_buf["pos"] = cp
				return _hover_buf

	return _empty_hover


func apply_coliseum_result(sim: RefCounted, payload: Dictionary) -> Dictionary:
	if sim == null:
		return {"ok": false, "bout_id": -1, "winner_id": -1, "loser_id": -1, "diplomacy_outcome": ""}

	var world_ref: RealmWorldGen = sim.get("world") as RealmWorldGen
	var cur_year: int = int(sim.get("year"))
	var winner_id: int = int(payload.get("winner_id", -1))
	var loser_id: int = int(payload.get("loser_id", -1))
	var winner_kid: int = int(payload.get("winner_kid", -1))
	var loser_kid: int = int(payload.get("loser_kid", -1))
	var lethal: bool = bool(payload.get("lethal", false))
	var wager_gold: int = maxi(0, int(payload.get("wager_gold", 0)))
	var morale_swing: float = _sanitize_float(float(payload.get("morale_swing", 0.0)), 0.0)
	var relic_stake_id: int = int(payload.get("relic_stake_id", -1))
	var mode: String = str(payload.get("mode", "duel"))
	var devotion_delta: float = _sanitize_float(float(payload.get("devotion_delta", 0.0)), 0.0)
	var dread_delta: float = _sanitize_float(float(payload.get("dread_delta", 0.0)), 0.0)
	var diplomacy_outcome: String = str(payload.get("diplomacy_outcome", ""))

	var winner: Dictionary = sim.call("get_agent_by_id", winner_id) as Dictionary
	var loser: Dictionary = sim.call("get_agent_by_id", loser_id) as Dictionary
	if winner_kid < 0 and not winner.is_empty():
		winner_kid = int(winner.get("kingdom_id", -1))
	if loser_kid < 0 and not loser.is_empty():
		loser_kid = int(loser.get("kingdom_id", -1))

	var wk: Dictionary = sim.call("get_kingdom", winner_kid) as Dictionary
	var lk: Dictionary = sim.call("get_kingdom", loser_kid) as Dictionary

	# Gold wager transfer
	if wager_gold > 0 and not wk.is_empty() and not lk.is_empty() and winner_kid != loser_kid:
		var available: float = maxf(0.0, float(lk.get("gold", 0.0)))
		var transfer: float = minf(available, float(wager_gold))
		lk["gold"] = available - transfer
		wk["gold"] = float(wk.get("gold", 0.0)) + transfer

	# Devotion & dread deltas
	if not wk.is_empty():
		ensure_kingdom_defaults(wk)
		if devotion_delta != 0.0:
			wk["devotion"] = clampf(float(wk["devotion"]) + devotion_delta, 0.0, 100.0)
		if dread_delta != 0.0:
			wk["dread"] = clampf(float(wk["dread"]) + dread_delta, 0.0, 100.0)
	if not lk.is_empty() and loser_kid != winner_kid:
		ensure_kingdom_defaults(lk)
		if devotion_delta != 0.0:
			lk["devotion"] = clampf(float(lk["devotion"]) - devotion_delta * 0.25, 0.0, 100.0)
		if dread_delta != 0.0:
			var l_dread_scale: float = 0.5 if lethal else 0.35
			lk["dread"] = clampf(float(lk["dread"]) + absf(dread_delta) * l_dread_scale, 0.0, 100.0)

	# Morale swing & winner honor
	if not winner.is_empty():
		winner["morale"] = clampf(float(winner.get("morale", 75.0)) + morale_swing, 5.0, 100.0)
		winner["xp"] = int(winner.get("xp", 0)) + 20
		sim.call("add_agent_deed", winner, "Coliseum Victor (%s)" % mode)
		if lethal:
			winner["kills"] = int(winner.get("kills", 0)) + 1
	if not loser.is_empty():
		loser["morale"] = clampf(float(loser.get("morale", 75.0)) - morale_swing, 5.0, 100.0)
		_apply_coliseum_injury(loser, payload.get("injury", null), lethal)
		if lethal:
			loser["hp"] = 0.0
			sim.set("total_deaths", int(sim.get("total_deaths")) + 1)
			on_agent_death(sim, loser)

	# Relic stake transfer
	if relic_stake_id >= 0:
		for r: Dictionary in relics:
			if int(r["id"]) == relic_stake_id:
				if not loser.is_empty() and int(loser.get("relic_id", -1)) == relic_stake_id:
					_remove_relic_bonuses_from_agent(loser, r)
					loser["relic_id"] = -1
				if not winner.is_empty():
					_assign_relic_to_agent(sim, world_ref, r, winner)
					sim.emit_signal("relic_event", "transferred", r)
				else:
					r["carrier_id"] = -1
					sim.emit_signal("relic_event", "dropped", r)
				break

	# Diplomacy outcome
	var log_pos: Vector2 = winner.get("pos", _get_world_px_vec(world_ref) * 0.5) as Vector2 if not winner.is_empty() else _get_world_px_vec(world_ref) * 0.5
	if not diplomacy_outcome.is_empty() and not wk.is_empty() and not lk.is_empty() and winner_kid != loser_kid:
		var tkey: String = "%d_%d" % [mini(winner_kid, loser_kid), maxi(winner_kid, loser_kid)]
		var truce_map: Dictionary = sim.get("truce_years") as Dictionary
		match diplomacy_outcome:
			"truce":
				sim.call("set_relation", winner_kid, loser_kid, REL_TRUCE)
				if truce_map != null:
					truce_map[tkey] = maxi(int(truce_map.get(tkey, 0)), 4)
				sim.call("_log", "Y%d: Coliseum Truce sealed between %s & %s!" % [cur_year, str(wk["name"]), str(lk["name"])], Color(0.50, 0.94, 0.68), log_pos, "scroll")
			"war":
				sim.call("set_relation", winner_kid, loser_kid, REL_WAR)
				sim.call("_log", "Y%d: Coliseum bout ignited war between %s & %s!" % [cur_year, str(wk["name"]), str(lk["name"])], Color(0.98, 0.34, 0.28), log_pos, "flame")
			"blood_feud":
				sim.call("set_relation", winner_kid, loser_kid, REL_WAR)
				wk["dread"] = clampf(float(wk["dread"]) + 8.0, 0.0, 100.0)
				lk["dread"] = clampf(float(lk["dread"]) + 8.0, 0.0, 100.0)
				if not winner.is_empty() and not loser.is_empty():
					winner["nemesis_id"] = loser_id
					winner["nemesis_name"] = str(loser.get("name", "Rival"))
					loser["nemesis_id"] = winner_id
					loser["nemesis_name"] = str(winner.get("name", "Rival"))
				sim.call("_log", "Y%d: Blood Feud declared in the Coliseum (%s vs %s)!" % [cur_year, str(wk["name"]), str(lk["name"])], Color(0.94, 0.22, 0.32), log_pos, "skull")
			"border_cession":
				var ceded: Vector2i = _transfer_one_border_tile(sim, world_ref, loser_kid, winner_kid)
				if ceded.x >= 0 and world_ref != null:
					sim.call("_log", "Y%d: %s ceded border land (%d,%d) to %s!" % [cur_year, str(lk["name"]), ceded.x, ceded.y, str(wk["name"])], wk["color"] as Color, world_ref.tile_to_world(ceded.x, ceded.y), "crown")
				else:
					sim.call("_log", "Y%d: %s demanded border tribute from %s." % [cur_year, str(wk["name"]), str(lk["name"])], wk["color"] as Color, log_pos, "scroll")

	if not wk.is_empty():
		evaluate_kingdom_creed(sim, wk)
	if not lk.is_empty() and loser_kid != winner_kid:
		evaluate_kingdom_creed(sim, lk)

	var bout_id: int = _next_bout_id
	_next_bout_id += 1
	var hist_entry: Dictionary = {
		"bout_id": bout_id,
		"year": cur_year,
		"mode": mode,
		"winner_id": winner_id,
		"loser_id": loser_id,
		"winner_kid": winner_kid,
		"loser_kid": loser_kid,
		"lethal": lethal,
		"wager_gold": wager_gold,
		"morale_swing": morale_swing,
		"relic_stake_id": relic_stake_id,
		"devotion_delta": devotion_delta,
		"dread_delta": dread_delta,
		"diplomacy_outcome": diplomacy_outcome,
	}
	coliseum_history.append(hist_entry)
	while coliseum_history.size() > MAX_COLISEUM_HISTORY:
		coliseum_history.pop_front()

	var result: Dictionary = {
		"ok": true,
		"bout_id": bout_id,
		"winner_id": winner_id,
		"loser_id": loser_id,
		"diplomacy_outcome": diplomacy_outcome,
	}
	sim.emit_signal("coliseum_resolved", result)
	return result


func _apply_coliseum_injury(loser: Dictionary, injury_var: Variant, lethal: bool) -> void:
	if injury_var == null:
		return
	var max_hp: float = maxf(1.0, float(loser.get("max_hp", 20.0)))
	var cur_hp: float = float(loser.get("hp", max_hp))
	var dmg_amt: float = 0.0
	var inj_dur: float = 0.0

	if injury_var is bool:
		if bool(injury_var):
			dmg_amt = max_hp * 0.25
			inj_dur = 15.0
	elif injury_var is float or injury_var is int:
		var fv: float = maxf(0.0, _sanitize_float(float(injury_var), 0.0))
		if fv > 0.0:
			dmg_amt = max_hp * clampf(fv, 0.0, 0.95) if fv <= 1.0 else fv
			inj_dur = 12.0 + clampf(fv, 0.0, 1.0) * 20.0
	elif injury_var is Dictionary:
		var idict: Dictionary = injury_var as Dictionary
		var frac: float = maxf(0.0, _sanitize_float(float(idict.get("frac", idict.get("damage", 0.0))), 0.0))
		if frac > 0.0:
			dmg_amt = max_hp * clampf(frac, 0.0, 0.95) if frac <= 1.0 else frac
		inj_dur = maxf(0.0, _sanitize_float(float(idict.get("duration", idict.get("timer", 16.0))), 16.0))

	if dmg_amt <= 0.0 and inj_dur <= 0.0:
		return
	var new_hp: float = cur_hp - dmg_amt
	loser["hp"] = maxf(0.0, new_hp) if lethal else maxf(1.0, new_hp)
	loser["energy"] = maxf(5.0, float(loser.get("energy", 80.0)) - clampf(dmg_amt / max_hp, 0.0, 1.0) * 40.0)
	loser["injured"] = true
	loser["injury_timer"] = maxf(float(loser.get("injury_timer", 0.0)), maxf(8.0, inj_dur))
	loser["stagger_t"] = maxf(float(loser.get("stagger_t", 0.0)), 1.5)


func _transfer_one_border_tile(sim: RefCounted, world_ref: RealmWorldGen, from_kid: int, to_kid: int) -> Vector2i:
	if world_ref == null:
		return Vector2i(-1, -1)
	var dims: Vector2i = _get_world_dims(world_ref)
	var mw: int = dims.x
	var mh: int = dims.y
	var owners: PackedInt32Array = world_ref.owner_grid
	if owners.size() < mw * mh:
		return Vector2i(-1, -1)
	var fallback_tile := Vector2i(-1, -1)
	var fallback_d2: float = INF
	var cap_map: Dictionary = sim.get("capital_pos_map") as Dictionary
	var win_cap: Vector2 = cap_map.get(to_kid, _get_world_px_vec(world_ref) * 0.5) as Vector2
	var win_t: Vector2i = world_ref.world_to_tile(win_cap)
	var w_tx: float = float(win_t.x)
	var w_ty: float = float(win_t.y)

	for y in range(1, mh - 1):
		var row: int = y * mw
		for x in range(1, mw - 1):
			var idx: int = row + x
			if owners[idx] != from_kid:
				continue
			if owners[idx - 1] == to_kid or owners[idx + 1] == to_kid or owners[idx - mw] == to_kid or owners[idx + mw] == to_kid:
				owners[idx] = to_kid
				sim.set("border_dirty", true)
				return Vector2i(x, y)
			if (x & 3) == 0 and (y & 3) == 0:
				var dx: float = float(x) - w_tx
				var dy: float = float(y) - w_ty
				var d2: float = dx * dx + dy * dy
				if d2 < fallback_d2:
					fallback_d2 = d2
					fallback_tile = Vector2i(x, y)

	if fallback_tile.x >= 0:
		owners[fallback_tile.y * mw + fallback_tile.x] = to_kid
		sim.set("border_dirty", true)
	return fallback_tile


func to_save_dict() -> Dictionary:
	return {
		"weather_state": weather_state,
		"weather_timer": weather_timer,
		"wind_vec": [wind_vec.x, wind_vec.y],
		"drought_heat": drought_heat,
		"relics": relics.duplicate(true),
		"ruins": ruins.duplicate(true),
		"coliseum_history": coliseum_history.duplicate(true),
		"grasp_state": grasp_state.duplicate(true),
		"next_relic_id": next_relic_id,
		"next_ruin_id": next_ruin_id,
	}


func load_from_dict(d: Dictionary, legacy_weather: int, need_rescale: bool, tile_scale: float, world_scale: float, target_w: int, max_w: float, target_h: int = -1, max_h: float = -1.0, tile_scale_y: float = -1.0, world_scale_y: float = -1.0) -> void:
	reset()
	var eff_tw: int = maxi(1, target_w)
	var eff_th: int = maxi(1, target_h if target_h > 0 else eff_tw)
	var eff_mw: float = maxf(8.0, max_w)
	var eff_mh: float = maxf(8.0, max_h if max_h > 0.0 else eff_mw)
	var eff_tsy: float = tile_scale_y if tile_scale_y > 0.0 else tile_scale
	var eff_wsy: float = world_scale_y if world_scale_y > 0.0 else world_scale
	var mid_p := Vector2(eff_mw * 0.5, eff_mh * 0.5)
	if d.has("weather_state"):
		weather_state = clampi(int(d.get("weather_state", 0)), WeatherState.CLEAR, WeatherState.DROUGHT)
	else:
		weather_state = WeatherState.RAIN_STORM if legacy_weather == 1 else (WeatherState.SNOW_ASHFALL if legacy_weather == 2 else WeatherState.CLEAR)
	weather_timer = maxf(1.0, _sanitize_float(float(d.get("weather_timer", 28.0)), 28.0))
	var wv_raw: Variant = d.get("wind_vec", null)
	if wv_raw is Array and (wv_raw as Array).size() >= 2:
		var wa: Array = wv_raw as Array
		wind_vec = Vector2(_sanitize_float(float(wa[0]), 0.85), _sanitize_float(float(wa[1]), 0.35))
	elif wv_raw is Vector2:
		var wv2: Vector2 = wv_raw as Vector2
		wind_vec = Vector2(_sanitize_float(wv2.x, 0.85), _sanitize_float(wv2.y, 0.35))
	else:
		wind_vec = Vector2(0.85, 0.35)
	_wind_target = wind_vec
	drought_heat = clampf(_sanitize_float(float(d.get("drought_heat", 0.0)), 0.0), 0.0, 1.0)
	next_relic_id = maxi(1, int(d.get("next_relic_id", 1)))
	next_ruin_id = maxi(1, int(d.get("next_ruin_id", 1)))

	if d.has("relics") and d["relics"] is Array:
		for rv in (d["relics"] as Array):
			if not (rv is Dictionary):
				continue
			var rd: Dictionary = (rv as Dictionary).duplicate(true)
			if rd.get("pos", null) is Vector2:
				var rp_raw: Vector2 = rd["pos"] as Vector2
				var rp := Vector2(rp_raw.x * (world_scale if need_rescale else 1.0), rp_raw.y * (eff_wsy if need_rescale else 1.0))
				rd["pos"] = Vector2(clampf(_sanitize_float(rp.x, mid_p.x), 8.0, eff_mw), clampf(_sanitize_float(rp.y, mid_p.y), 8.0, eff_mh))
			else:
				rd["pos"] = mid_p
			if rd.get("tile", null) is Vector2i:
				var rt: Vector2i = rd["tile"] as Vector2i
				rd["tile"] = Vector2i(
					clampi(int(round(float(rt.x) * tile_scale)) if need_rescale else rt.x, 0, eff_tw - 1),
					clampi(int(round(float(rt.y) * eff_tsy)) if need_rescale else rt.y, 0, eff_th - 1)
				)
			else:
				rd["tile"] = Vector2i(0, 0)
			relics.append(rd)
			next_relic_id = maxi(next_relic_id, int(rd.get("id", 0)) + 1)
			if relics.size() >= MAX_RELICS:
				break

	if d.has("ruins") and d["ruins"] is Array:
		for ruv in (d["ruins"] as Array):
			if not (ruv is Dictionary):
				continue
			var rud: Dictionary = (ruv as Dictionary).duplicate(true)
			if rud.get("tile", null) is Vector2i:
				var rut: Vector2i = rud["tile"] as Vector2i
				rud["tile"] = Vector2i(
					clampi(int(round(float(rut.x) * tile_scale)) if need_rescale else rut.x, 0, eff_tw - 1),
					clampi(int(round(float(rut.y) * eff_tsy)) if need_rescale else rut.y, 0, eff_th - 1)
				)
			else:
				continue
			if rud.get("pos", null) is Vector2:
				var rup_raw: Vector2 = rud["pos"] as Vector2
				var rup := Vector2(rup_raw.x * (world_scale if need_rescale else 1.0), rup_raw.y * (eff_wsy if need_rescale else 1.0))
				rud["pos"] = Vector2(clampf(_sanitize_float(rup.x, mid_p.x), 8.0, eff_mw), clampf(_sanitize_float(rup.y, mid_p.y), 8.0, eff_mh))
			else:
				var t_fix: Vector2i = rud["tile"] as Vector2i
				rud["pos"] = Vector2((float(t_fix.x) + 0.5) * float(RealmWorldGen.TILE_PX), (float(t_fix.y) + 0.5) * float(RealmWorldGen.TILE_PX))
			ruins.append(rud)
			next_ruin_id = maxi(next_ruin_id, int(rud.get("id", 0)) + 1)
			if ruins.size() >= MAX_RUINS:
				break

	if d.has("coliseum_history") and d["coliseum_history"] is Array:
		for hv in (d["coliseum_history"] as Array):
			if hv is Dictionary:
				var hd: Dictionary = (hv as Dictionary).duplicate(true)
				coliseum_history.append(hd)
				_next_bout_id = maxi(_next_bout_id, int(hd.get("bout_id", 0)) + 1)
		while coliseum_history.size() > MAX_COLISEUM_HISTORY:
			coliseum_history.pop_front()

	# Always release divine grasp cleanly across save loads
	grasp_state["active"] = false
	grasp_state["kind"] = ""
	grasp_state["id"] = -1
	grasp_state["hold_pos"] = Vector2.ZERO
	grasp_state["charge_sec"] = 0.0
