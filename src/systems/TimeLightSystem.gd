class_name TimeLightSystem
extends RefCounted

const GRID_SIZE: int = GameConstants.GRID_SIZE
const LIGHT_CELL_COUNT: int = GRID_SIZE * GRID_SIZE

var day_number: int = 1
var cycle_time: float = 0.0
var phase: int = GameConstants.DayPhase.DAY
var weather: int = GameConstants.Weather.CLEAR
var weather_timer: float = 95.0

var fuel_drain_mult: float = 1.0
var visibility_mult: float = 1.0
var mutation_weather_bonus: float = 0.0

var light_grid: PackedInt32Array = PackedInt32Array()
var light_dirty: bool = true

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	light_grid.resize(LIGHT_CELL_COUNT)
	light_grid.fill(0)
	_rng.randomize()
	_apply_weather_modifiers()


func reset(seed_val: int = -1) -> void:
	day_number = 1
	cycle_time = 0.0
	phase = GameConstants.DayPhase.DAY
	weather = GameConstants.Weather.CLEAR
	if seed_val >= 0:
		_rng.seed = seed_val
	else:
		_rng.randomize()
	weather_timer = _rng.randf_range(75.0, 140.0)
	_apply_weather_modifiers()
	light_grid.fill(0)
	light_dirty = true


func tick(dt: float) -> Dictionary:
	var prev_phase: int = phase
	var prev_weather: int = weather
	var new_day: bool = false
	var dusk_started: bool = false
	var night_started: bool = false
	var weather_changed: bool = false

	cycle_time += dt
	if cycle_time >= GameConstants.CYCLE_SECONDS:
		cycle_time -= GameConstants.CYCLE_SECONDS
		day_number += 1
		new_day = true

	var next_phase: int = _compute_phase(cycle_time)
	if next_phase != prev_phase:
		phase = next_phase
		if phase == GameConstants.DayPhase.DUSK:
			dusk_started = true
		elif phase == GameConstants.DayPhase.NIGHT:
			night_started = true

	weather_timer -= dt
	if weather_timer <= 0.0:
		var next_weather: int = _pick_next_weather()
		weather_timer = _rng.randf_range(65.0, 130.0)
		if next_weather != prev_weather:
			weather = next_weather
			weather_changed = true
			_apply_weather_modifiers()

	return {
		"phase_changed": phase != prev_phase,
		"new_day": new_day,
		"dusk_started": dusk_started,
		"night_started": night_started,
		"weather_changed": weather_changed,
		"new_phase": phase,
		"new_weather": weather,
	}


func mark_light_dirty() -> void:
	light_dirty = true


func rebuild_light_grid(buildings: Array) -> void:
	light_grid.fill(0)

	for b_var in buildings:
		if b_var == null:
			continue
		if not b_var.built:
			continue
		var radius: int = int(b_var.light_radius)
		if radius <= 0:
			continue
		# Only lit sources contribute to the cached light grid.
		if b_var.max_fuel > 0.0 and b_var.fuel <= 0.0:
			continue

		var origin: Vector2i = b_var.tile_pos
		var min_x: int = maxi(0, origin.x - radius)
		var max_x: int = mini(GRID_SIZE - 1, origin.x + radius)
		var min_y: int = maxi(0, origin.y - radius)
		var max_y: int = mini(GRID_SIZE - 1, origin.y + radius)
		var inv_span: float = 1.0 / (float(radius) + 0.5)

		for y in range(min_y, max_y + 1):
			var dy: int = y - origin.y
			var row_offset: int = y * GRID_SIZE
			for x in range(min_x, max_x + 1):
				var dx: int = x - origin.x
				var dist: float = sqrt(float(dx * dx + dy * dy))
				if dist <= float(radius) + 0.25:
					var falloff: float = clampf(1.0 - dist * inv_span, 0.05, 1.0)
					var level: int = clampi(int(round(falloff * 10.0)), 1, 10)
					var idx: int = row_offset + x
					if level > light_grid[idx]:
						light_grid[idx] = level

	light_dirty = false


func get_light_at(tile: Vector2i) -> int:
	if tile.x < 0 or tile.y < 0 or tile.x >= GRID_SIZE or tile.y >= GRID_SIZE:
		return 0
	return light_grid[tile.y * GRID_SIZE + tile.x]


func get_ambient_tint() -> Color:
	var base: Color
	if phase == GameConstants.DayPhase.DAY:
		var t: float = cycle_time / GameConstants.DAY_SECONDS
		if t < 0.15:
			# Dawn warm lift
			var k: float = t / 0.15
			base = Color(0.72, 0.68, 0.72, 1.0).lerp(Color(1.0, 0.98, 0.92, 1.0), k)
		elif t > 0.85:
			# Late afternoon golden shift
			var k2: float = (t - 0.85) / 0.15
			base = Color(1.0, 0.98, 0.92, 1.0).lerp(Color(0.95, 0.76, 0.58, 1.0), k2)
		else:
			base = Color(1.0, 0.98, 0.92, 1.0)
	elif phase == GameConstants.DayPhase.DUSK:
		var td: float = (cycle_time - GameConstants.DAY_SECONDS) / GameConstants.DUSK_SECONDS
		base = Color(0.95, 0.70, 0.50, 1.0).lerp(Color(0.42, 0.34, 0.48, 1.0), clampf(td, 0.0, 1.0))
	else:
		var tn: float = (cycle_time - GameConstants.DAY_SECONDS - GameConstants.DUSK_SECONDS) / GameConstants.NIGHT_SECONDS
		if tn > 0.82:
			var k3: float = (tn - 0.82) / 0.18
			base = Color(0.24, 0.27, 0.38, 1.0).lerp(Color(0.68, 0.62, 0.66, 1.0), k3)
		else:
			base = Color(0.24, 0.27, 0.38, 1.0)

	# Apply weather dim/cool tint
	if weather == GameConstants.Weather.RAIN:
		base = base.lerp(Color(base.r * 0.78, base.g * 0.84, base.b * 0.92, 1.0), 0.75)
	elif weather == GameConstants.Weather.MONSOON:
		base = base.lerp(Color(base.r * 0.62, base.g * 0.70, base.b * 0.82, 1.0), 0.85)

	return base


func get_phase_progress() -> float:
	if phase == GameConstants.DayPhase.DAY:
		return clampf(cycle_time / GameConstants.DAY_SECONDS, 0.0, 1.0)
	elif phase == GameConstants.DayPhase.DUSK:
		return clampf((cycle_time - GameConstants.DAY_SECONDS) / GameConstants.DUSK_SECONDS, 0.0, 1.0)
	else:
		var night_start: float = GameConstants.DAY_SECONDS + GameConstants.DUSK_SECONDS
		return clampf((cycle_time - night_start) / GameConstants.NIGHT_SECONDS, 0.0, 1.0)


func get_cycle_progress() -> float:
	return clampf(cycle_time / GameConstants.CYCLE_SECONDS, 0.0, 1.0)


func get_time_string() -> String:
	var norm: float = clampf(cycle_time / GameConstants.CYCLE_SECONDS, 0.0, 1.0)
	# Map 0..1 to 06:00 -> 06:00 next day
	var total_minutes: int = int(floor(norm * 24.0 * 60.0)) + 6 * 60
	var hours: int = (total_minutes / 60) % 24
	var minutes: int = total_minutes % 60
	return "%02d:%02d" % [hours, minutes]


func get_phase_name() -> String:
	match phase:
		GameConstants.DayPhase.DAY:
			return "DAY"
		GameConstants.DayPhase.DUSK:
			return "DUSK"
		GameConstants.DayPhase.NIGHT:
			return "NIGHT"
	return "DAY"


func get_weather_name() -> String:
	match weather:
		GameConstants.Weather.CLEAR:
			return "CLEAR"
		GameConstants.Weather.RAIN:
			return "RAIN"
		GameConstants.Weather.MONSOON:
			return "MONSOON"
	return "CLEAR"


func get_dusk_telegraph(target_day: int = -1) -> String:
	var d: int = target_day if target_day > 0 else day_number
	if d % 7 == 0:
		return "APEX ALPHA APPROACHES — Night %d! Rally guards, fire weapons, and check campfire fuel." % d
	if weather == GameConstants.Weather.MONSOON:
		return "Monsoon Dusk — Heavy fog, faster fuel drain, and mutated fauna surge tonight."
	if weather == GameConstants.Weather.RAIN:
		return "Rainy Dusk — Fuel drains 20%% faster and mutated sightings are rising."
	var mut_pct: int = int(round(GameConstants.mutation_chance(d, weather) * 100.0))
	return "Dusk falls on Day %d — Secure the perimeter. Mutation risk: %d%%." % [d, mut_pct]


func get_fuel_drain_multiplier() -> float:
	return fuel_drain_mult


func get_visibility_multiplier() -> float:
	return visibility_mult


func get_mutation_weather_bonus() -> float:
	return mutation_weather_bonus


func _compute_phase(t: float) -> int:
	if t < GameConstants.DAY_SECONDS:
		return GameConstants.DayPhase.DAY
	if t < GameConstants.DAY_SECONDS + GameConstants.DUSK_SECONDS:
		return GameConstants.DayPhase.DUSK
	return GameConstants.DayPhase.NIGHT


func _pick_next_weather() -> int:
	var roll: float = _rng.randf()
	var monsoon_bias: float = clampf(float(day_number - 1) * 0.015, 0.0, 0.12)
	if weather == GameConstants.Weather.MONSOON:
		# Avoid back-to-back monsoon lock
		if roll < 0.55:
			return GameConstants.Weather.RAIN
		return GameConstants.Weather.CLEAR
	if roll < 0.52 - monsoon_bias:
		return GameConstants.Weather.CLEAR
	elif roll < 0.85 - monsoon_bias * 0.5:
		return GameConstants.Weather.RAIN
	else:
		return GameConstants.Weather.MONSOON


func _apply_weather_modifiers() -> void:
	match weather:
		GameConstants.Weather.CLEAR:
			fuel_drain_mult = 1.0
			visibility_mult = 1.0
			mutation_weather_bonus = 0.0
		GameConstants.Weather.RAIN:
			fuel_drain_mult = 1.2
			visibility_mult = 0.9
			mutation_weather_bonus = 0.10
		GameConstants.Weather.MONSOON:
			fuel_drain_mult = 1.35
			visibility_mult = 0.75
			mutation_weather_bonus = 0.25


func to_dict() -> Dictionary:
	return {
		"day_number": day_number,
		"cycle_time": cycle_time,
		"phase": phase,
		"weather": weather,
		"weather_timer": weather_timer,
	}


func from_dict(d: Dictionary) -> void:
	day_number = maxi(1, int(d.get("day_number", 1)))
	cycle_time = clampf(float(d.get("cycle_time", 0.0)), 0.0, GameConstants.CYCLE_SECONDS - 0.01)
	phase = int(d.get("phase", _compute_phase(cycle_time)))
	weather = int(d.get("weather", GameConstants.Weather.CLEAR))
	weather_timer = maxf(10.0, float(d.get("weather_timer", 90.0)))
	_apply_weather_modifiers()
	light_dirty = true
