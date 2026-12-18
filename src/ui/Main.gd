extends Node2D

const COL_BG := Color(0.08, 0.11, 0.09, 0.96)
const COL_BORDER := Color(0.32, 0.44, 0.28, 0.92)
const COL_TEXT := Color(0.957, 0.937, 0.878, 1.0)
const COL_MUTED := Color(0.70, 0.78, 0.67, 1.0)
const COL_EMBER := Color(0.95, 0.60, 0.20, 1.0)
const COL_GREEN := Color(0.34, 0.78, 0.46, 1.0)
const COL_DANGER := Color(0.92, 0.34, 0.32, 1.0)
const COL_WARN := Color(0.95, 0.78, 0.28, 1.0)

@onready var _ambient_tint: CanvasModulate = $WorldCanvas/AmbientTint
@onready var _world_renderer: WorldRenderer = $WorldCanvas/WorldRenderer
@onready var _camera: Camera2D = $WorldCanvas/Camera

@onready var _hud: GameHUD = $HUDLayer/HUD
@onready var _telegraph_banner: PanelContainer = $HUDLayer/TelegraphBanner
@onready var _telegraph_label: Label = $HUDLayer/TelegraphBanner/TelegraphLabel
@onready var _toast_strip: PanelContainer = $HUDLayer/ToastStrip
@onready var _toast_label: Label = $HUDLayer/ToastStrip/ToastLabel
@onready var _inspector_sheet: InspectorSheet = $HUDLayer/InspectorSheet
@onready var _shift_sheet: ShiftSheet = $HUDLayer/ShiftSheet

@onready var _settings_panel: Control = $HUDLayer/SettingsPanel
@onready var _menu_card: PanelContainer = $HUDLayer/SettingsPanel/Center/MenuCard
@onready var _version_label: Label = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/VersionLabel
@onready var _check_updates_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/CheckUpdatesBtn
@onready var _save_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/SaveBtn
@onready var _load_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/LoadBtn
@onready var _open_shifts_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/OpenShiftsBtn
@onready var _toggle_mute_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/ToggleMuteBtn
@onready var _toggle_fps_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/ToggleFpsBtn
@onready var _close_settings_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/CloseSettingsBtn

@onready var _title_overlay: Control = $HUDLayer/TitleOverlay
@onready var _title_card: PanelContainer = $HUDLayer/TitleOverlay/Center/TitleCard
@onready var _title_label: Label = $HUDLayer/TitleOverlay/Center/TitleCard/Margin/VBox/TitleLabel
@onready var _subtitle_label: Label = $HUDLayer/TitleOverlay/Center/TitleCard/Margin/VBox/SubtitleLabel
@onready var _play_btn: Button = $HUDLayer/TitleOverlay/Center/TitleCard/Margin/VBox/PlayBtn
@onready var _continue_btn: Button = $HUDLayer/TitleOverlay/Center/TitleCard/Margin/VBox/ContinueBtn
@onready var _title_updates_btn: Button = $HUDLayer/TitleOverlay/Center/TitleCard/Margin/VBox/TitleUpdatesBtn

@onready var _end_modal: Control = $HUDLayer/EndModal
@onready var _end_card: PanelContainer = $HUDLayer/EndModal/Center/EndCard
@onready var _end_title_label: Label = $HUDLayer/EndModal/Center/EndCard/Margin/VBox/EndTitleLabel
@onready var _end_stats_label: Label = $HUDLayer/EndModal/Center/EndCard/Margin/VBox/EndStatsLabel
@onready var _endless_btn: Button = $HUDLayer/EndModal/Center/EndCard/Margin/VBox/EndlessBtn
@onready var _new_run_btn: Button = $HUDLayer/EndModal/Center/EndCard/Margin/VBox/NewRunBtn

@onready var _update_modal: UpdateModal = $HUDLayer/UpdateModal

var _toast_timer: float = 0.0
var _telegraph_timer: float = 0.0


func _ready() -> void:
	_apply_styles()
	_version_label.text = "Jungle Bonfire v%s" % GameConstants.APP_VERSION
	_subtitle_label.text = "Uncharted Canopy • v%s" % GameConstants.APP_VERSION

	# Wire WorldRenderer camera/ambient tint references
	_world_renderer.camera = _camera
	_world_renderer.ambient_tint = _ambient_tint
	_world_renderer.tile_tapped.connect(_on_world_tile_tapped)

	# Wire HUD signals
	_hud.shifts_requested.connect(func() -> void:
		_settings_panel.visible = false
		_shift_sheet.open_sheet("shifts")
	)
	_hud.expedition_requested.connect(func() -> void:
		_settings_panel.visible = false
		_shift_sheet.open_sheet("expedition")
	)
	_hud.goals_requested.connect(func() -> void:
		_settings_panel.visible = false
		_shift_sheet.open_sheet("goals")
	)
	_hud.focus_camp_requested.connect(_focus_camp)
	_hud.settings_requested.connect(_toggle_settings)

	# Wire InspectorSheet shortcuts
	_inspector_sheet.open_crafting_requested.connect(func() -> void:
		_shift_sheet.open_sheet("craft")
	)
	_inspector_sheet.open_expedition_requested.connect(func() -> void:
		_shift_sheet.open_sheet("expedition")
	)

	# Wire Settings Menu buttons
	_check_updates_btn.pressed.connect(_on_check_updates_pressed)
	_save_btn.pressed.connect(_on_save_pressed)
	_load_btn.pressed.connect(_on_load_pressed)
	_open_shifts_btn.pressed.connect(func() -> void:
		_settings_panel.visible = false
		_shift_sheet.open_sheet("shifts")
	)
	_toggle_mute_btn.pressed.connect(_on_toggle_mute_pressed)
	_toggle_fps_btn.pressed.connect(func() -> void:
		var shown: bool = _hud.toggle_fps()
		_show_toast("FPS counter %s." % ("enabled" if shown else "hidden"), "info")
	)
	_close_settings_btn.pressed.connect(func() -> void:
		_settings_panel.visible = false
	)

	# Wire Title Screen buttons
	_play_btn.pressed.connect(_on_title_play_pressed)
	_continue_btn.pressed.connect(_on_title_continue_pressed)
	_title_updates_btn.pressed.connect(func() -> void:
		_update_modal.open_modal(true)
	)
	_continue_btn.visible = (SaveManager != null and SaveManager.has_save())

	# Wire End Modal buttons
	_endless_btn.pressed.connect(_on_continue_endless_pressed)
	_new_run_btn.pressed.connect(_on_new_run_pressed)

	# Wire SimManager signals
	if SimManager != null:
		if SimManager.has_signal("log_message") and not SimManager.log_message.is_connected(_on_log_message):
			SimManager.log_message.connect(_on_log_message)
		if SimManager.has_signal("day_phase_changed") and not SimManager.day_phase_changed.is_connected(_on_day_phase_changed):
			SimManager.day_phase_changed.connect(_on_day_phase_changed)
		if SimManager.has_signal("game_over") and not SimManager.game_over.is_connected(_on_game_over):
			SimManager.game_over.connect(_on_game_over)
		if SimManager.has_signal("victory_reached") and not SimManager.victory_reached.is_connected(_on_victory_reached):
			SimManager.victory_reached.connect(_on_victory_reached)

		# Pause simulation gently behind the title screen showcase
		SimManager.set_speed(0.0)
		_hud.visible = false
		_focus_camp()

	if SaveManager != null:
		if SaveManager.has_signal("save_completed") and not SaveManager.save_completed.is_connected(_on_save_completed):
			SaveManager.save_completed.connect(_on_save_completed)
		if SaveManager.has_signal("load_completed") and not SaveManager.load_completed.is_connected(_on_load_completed):
			SaveManager.load_completed.connect(_on_load_completed)

	_update_mute_button_text()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_strip.visible = false

	if _telegraph_timer > 0.0:
		_telegraph_timer -= delta
		if _telegraph_timer <= 0.0:
			_telegraph_banner.visible = false


func _focus_camp() -> void:
	if SimManager != null:
		var camp := SimManager.get_campfire()
		if camp != null:
			_world_renderer.focus_tile(camp.tile_pos)
			return
	var mid := Vector2i(GameConstants.GRID_SIZE / 2, GameConstants.GRID_SIZE / 2)
	_world_renderer.focus_tile(mid)


func _on_title_play_pressed() -> void:
	_title_overlay.visible = false
	_hud.visible = true
	if SimManager != null:
		SimManager.set_speed(1.0)
	_hud.refresh_all()
	_show_toast("Tap villagers, buildings, corpses, or tiles to inspect.", "info")


func _on_title_continue_pressed() -> void:
	if SaveManager != null and SaveManager.has_save():
		SaveManager.load_game()
	_title_overlay.visible = false
	_hud.visible = true
	if SimManager != null:
		SimManager.set_speed(1.0)
	_hud.refresh_all()
	_focus_camp()


func _on_continue_endless_pressed() -> void:
	_end_modal.visible = false
	if SimManager != null and SimManager.has_method("continue_endless"):
		SimManager.continue_endless()
	if SimManager != null:
		SimManager.set_speed(1.0)
	_hud.refresh_all()
	_show_toast("Endless survival begins!", "good")


func _on_new_run_pressed() -> void:
	_end_modal.visible = false
	_hud.visible = true
	if SimManager != null:
		SimManager.new_game(-1)
		SimManager.set_speed(1.0)
	_focus_camp()
	_hud.refresh_all()
	_show_toast("A new clearing awakens.", "info")


func _toggle_settings() -> void:
	_update_mute_button_text()
	_settings_panel.visible = not _settings_panel.visible


func _on_toggle_mute_pressed() -> void:
	if SimManager != null and SimManager.has_method("toggle_mute"):
		SimManager.toggle_mute()
	_update_mute_button_text()


func _update_mute_button_text() -> void:
	var muted: bool = false
	if SimManager != null and "audio" in SimManager and SimManager.audio != null:
		muted = bool(SimManager.audio.muted)
	_toggle_mute_btn.text = "SFX: OFF" if muted else "SFX: ON"


func _on_world_tile_tapped(world_pos: Vector2, _tile_pos: Vector2i) -> void:
	if _title_overlay.visible or _end_modal.visible or _settings_panel.visible or _shift_sheet.visible or _update_modal.visible:
		return
	if SimManager != null and SimManager.has_method("select_at_world_pos"):
		SimManager.select_at_world_pos(world_pos)


func _on_check_updates_pressed() -> void:
	_settings_panel.visible = false
	_update_modal.open_modal(true)


func _on_save_pressed() -> void:
	if SaveManager != null and SaveManager.has_method("save_game"):
		SaveManager.save_game()
	_settings_panel.visible = false


func _on_load_pressed() -> void:
	if SaveManager != null and SaveManager.has_method("load_game"):
		if SaveManager.has_save():
			SaveManager.load_game()
		else:
			_show_toast("No saved game found.", "warn")
	_settings_panel.visible = false


func _on_save_completed(ok: bool, _path: String) -> void:
	_show_toast("Game saved." if ok else "Save failed!", "good" if ok else "error")


func _on_load_completed(ok: bool, _data: Dictionary) -> void:
	if ok:
		_hud.refresh_all()
		_show_toast("Save loaded.", "good")
	else:
		_show_toast("Failed to load save.", "error")


func _on_log_message(text: String, severity: String) -> void:
	_show_toast(text, severity)


func _on_day_phase_changed(phase: int, day_number: int) -> void:
	if _title_overlay.visible:
		return
	if phase == GameConstants.DayPhase.DUSK and SimManager != null and SimManager.time_light != null:
		var msg: String = ""
		if SimManager.time_light.has_method("get_dusk_telegraph"):
			msg = str(SimManager.time_light.get_dusk_telegraph(day_number))
		if msg.is_empty():
			msg = "Dusk falls on Day %d. Light the bonfires!" % day_number
		var is_boss: bool = (day_number % 7 == 0)
		_show_telegraph(msg, is_boss)


func _on_game_over(reason: String) -> void:
	_show_telegraph("COLONY LOST: %s" % reason, true)
	var stats: Dictionary = SimManager.get_stats_summary() if SimManager != null and SimManager.has_method("get_stats_summary") else {}
	_show_end_modal("COLONY LOST", reason, stats, false)


func _on_victory_reached(stats: Dictionary) -> void:
	if SimManager != null:
		SimManager.set_speed(0.0)
	_show_end_modal("HEART OF THE CANOPY PURGED!", "The Apex Alpha has fallen. Victory is yours!", stats, true)


func _show_end_modal(title_text: String, subtitle: String, stats: Dictionary, is_victory: bool) -> void:
	_end_title_label.text = title_text
	_end_title_label.add_theme_color_override("font_color", COL_GREEN if is_victory else COL_DANGER)
	var days: int = int(stats.get("day", stats.get("days_survived", SimManager.time_light.day_number if SimManager != null and SimManager.time_light != null else 1)))
	var best_day: int = int(stats.get("best_day_ever", stats.get("best_day", days)))
	var beasts: int = int(stats.get("beasts_slain", 0))
	var mutants_h: int = int(stats.get("mutants_harvested", 0))
	var exps: int = int(stats.get("expeditions_completed", 0))
	_end_stats_label.text = "%s\n\nDays Survived: %d  |  Best Day: %d\nBeasts Slain: %d  |  Mutants Harvested: %d\nExpeditions Completed: %d" % [
		subtitle, days, best_day, beasts, mutants_h, exps
	]
	_endless_btn.visible = is_victory
	_end_modal.visible = true


func _show_telegraph(text: String, urgent: bool) -> void:
	_telegraph_label.text = text
	_telegraph_label.add_theme_color_override("font_color", COL_DANGER if urgent else COL_EMBER)
	var sb := ThemeFactory.make_button_style(
		Color(0.16, 0.06, 0.06, 0.94) if urgent else Color(0.10, 0.13, 0.09, 0.90),
		COL_DANGER if urgent else COL_EMBER,
		3
	)
	_telegraph_banner.add_theme_stylebox_override("panel", sb)
	_telegraph_banner.visible = true
	_telegraph_timer = 10.0 if urgent else 6.0


func _show_toast(text: String, severity: String = "info") -> void:
	_toast_label.text = text
	var col: Color = COL_TEXT
	match severity:
		"ok", "good", "success": col = COL_GREEN
		"warn", "warning": col = COL_WARN
		"error", "danger": col = COL_DANGER
	_toast_label.add_theme_color_override("font_color", col)
	_toast_strip.visible = true
	_toast_timer = 4.5


func _apply_styles() -> void:
	var jtheme: Theme = ThemeFactory.build_jungle_theme()
	_hud.theme = jtheme
	_inspector_sheet.theme = jtheme
	_shift_sheet.theme = jtheme
	_settings_panel.theme = jtheme
	_title_overlay.theme = jtheme
	_end_modal.theme = jtheme
	_update_modal.theme = jtheme

	var menu_sb := ThemeFactory.make_button_style(COL_BG, COL_BORDER, 4)
	menu_sb.set_corner_radius_all(12)
	_menu_card.add_theme_stylebox_override("panel", menu_sb)

	var title_sb := ThemeFactory.make_button_style(Color(0.06, 0.09, 0.07, 0.88), COL_EMBER, 6)
	title_sb.set_corner_radius_all(14)
	_title_card.add_theme_stylebox_override("panel", title_sb)
	_title_label.add_theme_color_override("font_color", COL_EMBER)
	_subtitle_label.add_theme_color_override("font_color", COL_MUTED)

	var end_sb := ThemeFactory.make_button_style(COL_BG, COL_EMBER, 6)
	end_sb.set_corner_radius_all(14)
	_end_card.add_theme_stylebox_override("panel", end_sb)
	_end_stats_label.add_theme_color_override("font_color", COL_TEXT)

	var toast_sb := ThemeFactory.make_button_style(Color(0.07, 0.10, 0.08, 0.90), COL_BORDER, 2)
	toast_sb.set_content_margin_left(12)
	toast_sb.set_content_margin_right(12)
	toast_sb.set_content_margin_top(6)
	toast_sb.set_content_margin_bottom(6)
	_toast_strip.add_theme_stylebox_override("panel", toast_sb)

	_version_label.add_theme_color_override("font_color", COL_MUTED)
	_style_button(_check_updates_btn, Color(0.55, 0.34, 0.14), COL_EMBER)
	_style_button(_save_btn, Color(0.18, 0.32, 0.22), COL_GREEN)
	_style_button(_load_btn, Color(0.16, 0.28, 0.38), Color(0.42, 0.76, 0.96))
	_style_button(_open_shifts_btn, Color(0.18, 0.24, 0.19), COL_BORDER)
	_style_button(_toggle_mute_btn, Color(0.18, 0.24, 0.19), COL_BORDER)
	_style_button(_toggle_fps_btn, Color(0.16, 0.20, 0.17), COL_BORDER)
	_style_button(_close_settings_btn, Color(0.22, 0.24, 0.22), COL_BORDER)

	_style_button(_play_btn, Color(0.68, 0.40, 0.12), COL_EMBER)
	_style_button(_continue_btn, Color(0.18, 0.34, 0.22), COL_GREEN)
	_style_button(_title_updates_btn, Color(0.16, 0.22, 0.18), COL_BORDER)
	_style_button(_endless_btn, Color(0.18, 0.36, 0.22), COL_GREEN)
	_style_button(_new_run_btn, Color(0.58, 0.34, 0.12), COL_EMBER)


func _style_button(btn: Button, bg: Color, border: Color) -> void:
	var sb := ThemeFactory.make_button_style(bg, border, 2)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_color_override("font_color", COL_TEXT)
