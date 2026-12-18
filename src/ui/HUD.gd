class_name GameHUD
extends Control

signal shifts_requested
signal expedition_requested
signal settings_requested

const COL_BG := Color(0.07, 0.10, 0.08, 0.90)
const COL_BORDER := Color(0.28, 0.38, 0.25, 0.85)
const COL_TEXT := Color(0.95, 0.93, 0.86, 1.0)
const COL_MUTED := Color(0.72, 0.78, 0.68, 1.0)
const COL_EMBER := Color(0.95, 0.60, 0.20, 1.0)
const COL_TOXIC := Color(0.62, 0.96, 0.28, 1.0)
const COL_WATER := Color(0.46, 0.78, 0.98, 1.0)
const COL_DANGER := Color(0.94, 0.38, 0.34, 1.0)

@onready var _top_bar_panel: PanelContainer = $TopBarPanel
@onready var _day_phase_label: Label = $TopBarPanel/Margin/RootVBox/ControlsRow/DayPhaseLabel
@onready var _weather_badge: Label = $TopBarPanel/Margin/RootVBox/ControlsRow/WeatherBadge
@onready var _clock_bar: ProgressBar = $TopBarPanel/Margin/RootVBox/ControlsRow/ClockBar
@onready var _mutation_label: Label = $TopBarPanel/Margin/RootVBox/ControlsRow/MutationLabel

@onready var _speed_pause_btn: Button = $TopBarPanel/Margin/RootVBox/ControlsRow/SpeedPauseBtn
@onready var _speed_1x_btn: Button = $TopBarPanel/Margin/RootVBox/ControlsRow/Speed1xBtn
@onready var _speed_2x_btn: Button = $TopBarPanel/Margin/RootVBox/ControlsRow/Speed2xBtn
@onready var _shifts_btn: Button = $TopBarPanel/Margin/RootVBox/ControlsRow/ShiftsBtn
@onready var _expedition_btn: Button = $TopBarPanel/Margin/RootVBox/ControlsRow/ExpeditionBtn
@onready var _settings_btn: Button = $TopBarPanel/Margin/RootVBox/ControlsRow/SettingsBtn

@onready var _wood_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/WoodLabel
@onready var _vines_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/VinesLabel
@onready var _clay_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/ClayLabel
@onready var _fish_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/FishLabel
@onready var _herbs_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/HerbsLabel
@onready var _water_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/WaterLabel
@onready var _ration_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/RationLabel
@onready var _salve_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/SalveLabel
@onready var _bio_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/BioLabel
@onready var _fps_label: Label = $TopBarPanel/Margin/RootVBox/ResourcesRow/FpsLabel

var _fps_timer: float = 0.0
var _show_fps: bool = true
var _clock_accum: float = 0.0
var _last_phase: int = -1
var _last_weather: int = -1
var _last_mut_warn: int = -1
var _last_fps_band: int = -1


func _ready() -> void:
	_apply_styles()

	_speed_pause_btn.pressed.connect(func() -> void: _set_speed(0.0))
	_speed_1x_btn.pressed.connect(func() -> void: _set_speed(1.0))
	_speed_2x_btn.pressed.connect(func() -> void: _set_speed(2.0))
	_shifts_btn.pressed.connect(func() -> void: shifts_requested.emit())
	_expedition_btn.pressed.connect(func() -> void: expedition_requested.emit())
	_settings_btn.pressed.connect(func() -> void: settings_requested.emit())

	if SimManager != null:
		if SimManager.has_signal("resource_changed") and not SimManager.resource_changed.is_connected(refresh_all):
			SimManager.resource_changed.connect(refresh_all)
		if SimManager.has_signal("day_phase_changed") and not SimManager.day_phase_changed.is_connected(_on_phase_changed):
			SimManager.day_phase_changed.connect(_on_phase_changed)
		if SimManager.has_signal("state_ticked") and not SimManager.state_ticked.is_connected(_on_state_ticked):
			SimManager.state_ticked.connect(_on_state_ticked)

	_update_speed_buttons(SimManager.sim_speed if SimManager != null else 1.0)
	refresh_all()


func set_fps_visible(is_visible: bool) -> void:
	_show_fps = is_visible
	_fps_label.visible = is_visible


func toggle_fps() -> bool:
	set_fps_visible(not _show_fps)
	return _show_fps


func _process(delta: float) -> void:
	if not _show_fps:
		return
	_fps_timer += delta
	if _fps_timer >= 0.4:
		_fps_timer = 0.0
		var fps := Engine.get_frames_per_second()
		_fps_label.text = "FPS: %d" % fps
		var band: int = 2 if fps >= 50 else (1 if fps >= 30 else 0)
		if band != _last_fps_band:
			_last_fps_band = band
			if band == 2:
				_fps_label.add_theme_color_override("font_color", Color(0.45, 0.88, 0.52))
			elif band == 1:
				_fps_label.add_theme_color_override("font_color", COL_EMBER)
			else:
				_fps_label.add_theme_color_override("font_color", COL_DANGER)


func _set_speed(mult: float) -> void:
	if SimManager != null and SimManager.has_method("set_speed"):
		SimManager.set_speed(mult)
	_update_speed_buttons(mult)


func _update_speed_buttons(active_speed: float) -> void:
	var active_bg := Color(0.76, 0.45, 0.14)
	var inactive_bg := Color(0.15, 0.21, 0.16)

	_style_button(_speed_pause_btn, active_bg if is_equal_approx(active_speed, 0.0) else inactive_bg, COL_EMBER if is_equal_approx(active_speed, 0.0) else COL_BORDER)
	_style_button(_speed_1x_btn, active_bg if is_equal_approx(active_speed, 1.0) else inactive_bg, COL_EMBER if is_equal_approx(active_speed, 1.0) else COL_BORDER)
	_style_button(_speed_2x_btn, active_bg if is_equal_approx(active_speed, 2.0) else inactive_bg, COL_EMBER if is_equal_approx(active_speed, 2.0) else COL_BORDER)


func _on_phase_changed(_phase: int, _day_number: int) -> void:
	refresh_clock()


func _on_state_ticked(_sim_time: float) -> void:
	# Throttle clock UI updates (resources refresh ONLY on resource_changed signal!).
	_clock_accum += GameConstants.TICK_DT
	if _clock_accum >= 0.5:
		_clock_accum = 0.0
		refresh_clock()


func refresh_all() -> void:
	refresh_clock()
	refresh_resources()
	if SimManager != null:
		_update_speed_buttons(float(SimManager.sim_speed))


func refresh_clock() -> void:
	if SimManager == null or SimManager.time_light == null:
		return
	var tl := SimManager.time_light
	var phase_name := _phase_to_name(int(tl.phase))
	var day_num := int(tl.day_number)
	_day_phase_label.text = "Day %d • %s" % [day_num, phase_name]

	var phase_int: int = int(tl.phase)
	if phase_int != _last_phase:
		_last_phase = phase_int
		match phase_int:
			GameConstants.DayPhase.DAY:
				_day_phase_label.add_theme_color_override("font_color", COL_TEXT)
			GameConstants.DayPhase.DUSK:
				_day_phase_label.add_theme_color_override("font_color", COL_EMBER)
			GameConstants.DayPhase.NIGHT:
				_day_phase_label.add_theme_color_override("font_color", Color(0.76, 0.78, 1.0))

	var weather_int := int(tl.weather)
	_weather_badge.text = _weather_to_name(weather_int)
	if weather_int != _last_weather:
		_last_weather = weather_int
		match weather_int:
			GameConstants.Weather.CLEAR:
				_weather_badge.add_theme_color_override("font_color", Color(0.95, 0.88, 0.56))
			GameConstants.Weather.RAIN:
				_weather_badge.add_theme_color_override("font_color", COL_WATER)
			GameConstants.Weather.MONSOON:
				_weather_badge.add_theme_color_override("font_color", COL_DANGER)

	var prog := clampf(float(tl.cycle_time) / GameConstants.CYCLE_SECONDS, 0.0, 1.0)
	_clock_bar.value = prog

	var mut_pct := int(round(GameConstants.mutation_chance(day_num, weather_int) * 100.0))
	_mutation_label.text = "Mut: %d%%" % mut_pct
	var mut_warn: int = 1 if mut_pct >= 40 else 0
	if mut_warn != _last_mut_warn:
		_last_mut_warn = mut_warn
		_mutation_label.add_theme_color_override("font_color", COL_TOXIC if mut_warn == 1 else COL_MUTED)


func refresh_resources() -> void:
	if SimManager == null or SimManager.economy == null:
		return
	var econ := SimManager.economy
	_wood_label.text = "Wood: %d" % int(econ.get_count("wood"))
	_vines_label.text = "Vines: %d" % int(econ.get_count("vines"))
	_clay_label.text = "Clay: %d" % int(econ.get_count("clay"))
	_fish_label.text = "Fish: %d" % int(econ.get_count("fish"))
	_herbs_label.text = "Herbs: %d" % int(econ.get_count("herbs"))
	_water_label.text = "Water: %d" % int(econ.get_count("water"))
	_ration_label.text = "Ration: %d" % int(econ.get_count("ration"))
	_salve_label.text = "Salve: %d" % int(econ.get_count("salve"))
	var bio_total := (
		int(econ.get_count("chitin_plate"))
		+ int(econ.get_count("glow_gland"))
		+ int(econ.get_count("venom_sac"))
		+ int(econ.get_count("spore_core"))
	)
	_bio_label.text = "Bio: %d" % bio_total


func _phase_to_name(phase: int) -> String:
	match phase:
		GameConstants.DayPhase.DAY:
			return "DAY"
		GameConstants.DayPhase.DUSK:
			return "DUSK"
		GameConstants.DayPhase.NIGHT:
			return "NIGHT"
	return "DAY"


func _weather_to_name(weather: int) -> String:
	match weather:
		GameConstants.Weather.CLEAR:
			return "CLEAR"
		GameConstants.Weather.RAIN:
			return "RAIN"
		GameConstants.Weather.MONSOON:
			return "MONSOON"
	return "CLEAR"


func _apply_styles() -> void:
	var bar_sb := StyleBoxFlat.new()
	bar_sb.bg_color = COL_BG
	bar_sb.border_color = COL_BORDER
	bar_sb.set_border_width_all(1)
	bar_sb.set_corner_radius_all(10)
	_top_bar_panel.add_theme_stylebox_override("panel", bar_sb)

	var clock_bg := StyleBoxFlat.new()
	clock_bg.bg_color = Color(0.14, 0.18, 0.15, 0.95)
	clock_bg.set_corner_radius_all(5)
	_clock_bar.add_theme_stylebox_override("background", clock_bg)

	var clock_fill := StyleBoxFlat.new()
	clock_fill.bg_color = COL_EMBER
	clock_fill.set_corner_radius_all(5)
	_clock_bar.add_theme_stylebox_override("fill", clock_fill)

	for lbl in [_wood_label, _vines_label, _clay_label, _fish_label, _herbs_label, _water_label, _ration_label, _salve_label]:
		lbl.add_theme_color_override("font_color", COL_TEXT)
	_bio_label.add_theme_color_override("font_color", COL_TOXIC)
	_fps_label.add_theme_color_override("font_color", Color(0.45, 0.88, 0.52))

	_style_button(_shifts_btn, Color(0.17, 0.25, 0.19), COL_BORDER)
	_style_button(_expedition_btn, Color(0.16, 0.26, 0.34), Color(0.32, 0.58, 0.78))
	_style_button(_settings_btn, Color(0.18, 0.21, 0.19), COL_BORDER)


func _style_button(btn: Button, bg: Color, border: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.set_content_margin_left(8)
	normal.set_content_margin_right(8)
	normal.set_content_margin_top(6)
	normal.set_content_margin_bottom(6)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.16)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", COL_TEXT)
