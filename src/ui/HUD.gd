class_name GameHUD
extends Control

signal shifts_requested
signal expedition_requested
signal settings_requested
signal goals_requested
signal focus_camp_requested

const COL_BG := Color(0.07, 0.10, 0.08, 0.92)
const COL_BORDER := Color(0.32, 0.44, 0.28, 0.90)
const COL_TEXT := Color(0.957, 0.937, 0.878, 1.0)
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

@onready var _camp_btn: Button = $TopBarPanel/Margin/RootVBox/ControlsRow/CampBtn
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

@onready var _goal_chip_btn: Button = $StatusRow/GoalChipBtn
@onready var _wave_preview_panel: PanelContainer = $StatusRow/WavePreviewPanel
@onready var _wave_preview_label: Label = $StatusRow/WavePreviewPanel/WavePreviewLabel

var _fps_timer: float = 0.0
var _show_fps: bool = true
var _clock_accum: float = 0.0
var _last_phase: int = -1
var _last_weather: int = -1
var _last_mut_warn: int = -1
var _last_fps_band: int = -1


func _ready() -> void:
	theme = ThemeFactory.build_jungle_theme()
	_apply_styles()

	_camp_btn.pressed.connect(func() -> void: focus_camp_requested.emit())
	_speed_pause_btn.pressed.connect(func() -> void: _set_speed(0.0))
	_speed_1x_btn.pressed.connect(func() -> void: _set_speed(1.0))
	_speed_2x_btn.pressed.connect(func() -> void: _set_speed(2.0))
	_shifts_btn.pressed.connect(func() -> void: shifts_requested.emit())
	_expedition_btn.pressed.connect(func() -> void: expedition_requested.emit())
	_settings_btn.pressed.connect(func() -> void: settings_requested.emit())
	_goal_chip_btn.pressed.connect(func() -> void: goals_requested.emit())

	if SimManager != null:
		if SimManager.has_signal("resource_changed") and not SimManager.resource_changed.is_connected(refresh_resources):
			SimManager.resource_changed.connect(refresh_resources)
		if SimManager.has_signal("day_phase_changed") and not SimManager.day_phase_changed.is_connected(_on_phase_changed):
			SimManager.day_phase_changed.connect(_on_phase_changed)
		if SimManager.has_signal("state_ticked") and not SimManager.state_ticked.is_connected(_on_state_ticked):
			SimManager.state_ticked.connect(_on_state_ticked)
		if SimManager.has_signal("objective_updated") and not SimManager.objective_updated.is_connected(refresh_goal):
			SimManager.objective_updated.connect(refresh_goal)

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
		var fps: int = Engine.get_frames_per_second()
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
	refresh_goal()


func _on_state_ticked(_sim_time: float) -> void:
	_clock_accum += GameConstants.TICK_DT
	if _clock_accum >= 0.5:
		_clock_accum = 0.0
		refresh_clock()
		refresh_goal()


func refresh_all() -> void:
	refresh_clock()
	refresh_resources()
	refresh_goal()
	if SimManager != null:
		_update_speed_buttons(float(SimManager.sim_speed))


func refresh_clock() -> void:
	if SimManager == null or SimManager.time_light == null:
		return
	var tl: TimeLightSystem = SimManager.time_light
	var phase_name: String = _phase_to_name(int(tl.phase))
	var day_num: int = int(tl.day_number)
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

	var weather_int: int = int(tl.weather)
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

	var prog: float = clampf(float(tl.cycle_time) / GameConstants.CYCLE_SECONDS, 0.0, 1.0)
	_clock_bar.value = prog

	var mut_pct: int = int(round(GameConstants.mutation_chance(day_num, weather_int) * 100.0))
	_mutation_label.text = "Mut: %d%%" % mut_pct
	var mut_warn: int = 1 if mut_pct >= 40 else 0
	if mut_warn != _last_mut_warn:
		_last_mut_warn = mut_warn
		_mutation_label.add_theme_color_override("font_color", COL_TOXIC if mut_warn == 1 else COL_MUTED)

	# Wave preview badge visible only during DUSK / NIGHT
	var show_wave: bool = (phase_int != GameConstants.DayPhase.DAY)
	if show_wave and SimManager.spawner != null and SimManager.spawner.has_method("get_wave_preview_text"):
		var preview: String = str(SimManager.spawner.get_wave_preview_text())
		if not preview.is_empty():
			_wave_preview_label.text = preview
			_wave_preview_panel.visible = true
		else:
			_wave_preview_panel.visible = false
	else:
		_wave_preview_panel.visible = false


func refresh_goal() -> void:
	if SimManager == null or not ("objectives" in SimManager) or SimManager.objectives == null:
		return
	var ch: Dictionary = SimManager.objectives.get_active_chapter()
	if bool(ch.get("all_complete", false)):
		_goal_chip_btn.text = "★ Endless Survival • Goals & Tech"
	else:
		var idx: int = int(ch.get("index", 1))
		var title: String = str(ch.get("title", "Goal"))
		var ptxt: String = str(ch.get("progress_text", ""))
		_goal_chip_btn.text = "Ch.%d %s [%s]" % [idx, title, ptxt] if not ptxt.is_empty() else "Ch.%d %s" % [idx, title]


func refresh_resources() -> void:
	if SimManager == null or SimManager.economy == null:
		return
	var econ: EconomySystem = SimManager.economy
	_wood_label.text = "Wood: %d" % int(econ.get_count("wood"))
	_vines_label.text = "Vines: %d" % int(econ.get_count("vines"))
	_clay_label.text = "Clay: %d" % int(econ.get_count("clay"))
	_fish_label.text = "Fish: %d" % int(econ.get_count("fish"))
	_herbs_label.text = "Herbs: %d" % int(econ.get_count("herbs"))
	_water_label.text = "Water: %d" % int(econ.get_count("water"))
	_ration_label.text = "Ration: %d" % int(econ.get_count("ration"))
	_salve_label.text = "Salve: %d" % int(econ.get_count("salve"))
	var bio_total: int = (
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
	var bar_sb := ThemeFactory.make_button_style(COL_BG, COL_BORDER, 4)
	bar_sb.set_corner_radius_all(10)
	bar_sb.set_content_margin_all(0)
	_top_bar_panel.add_theme_stylebox_override("panel", bar_sb)

	var wave_sb := ThemeFactory.make_button_style(Color(0.24, 0.08, 0.08, 0.92), COL_DANGER, 2)
	wave_sb.set_content_margin_left(10)
	wave_sb.set_content_margin_right(10)
	wave_sb.set_content_margin_top(4)
	wave_sb.set_content_margin_bottom(4)
	_wave_preview_panel.add_theme_stylebox_override("panel", wave_sb)
	_wave_preview_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.72))

	for lbl: Label in [_wood_label, _vines_label, _clay_label, _fish_label, _herbs_label, _water_label, _ration_label, _salve_label]:
		lbl.add_theme_color_override("font_color", COL_TEXT)
	_bio_label.add_theme_color_override("font_color", COL_TOXIC)
	_fps_label.add_theme_color_override("font_color", Color(0.45, 0.88, 0.52))

	_style_button(_camp_btn, Color(0.32, 0.22, 0.12), COL_EMBER)
	_style_button(_shifts_btn, Color(0.17, 0.25, 0.19), COL_BORDER)
	_style_button(_expedition_btn, Color(0.16, 0.26, 0.34), Color(0.32, 0.58, 0.78))
	_style_button(_settings_btn, Color(0.18, 0.21, 0.19), COL_BORDER)
	_style_button(_goal_chip_btn, Color(0.14, 0.20, 0.14, 0.92), COL_EMBER)


func _style_button(btn: Button, bg: Color, border: Color) -> void:
	var normal := ThemeFactory.make_button_style(bg, border, 2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.16)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_hover_color", COL_TEXT)
