extends Node2D

const COL_BG := Color(0.08, 0.11, 0.09, 0.96)
const COL_BORDER := Color(0.32, 0.42, 0.28, 0.92)
const COL_TEXT := Color(0.95, 0.93, 0.87, 1.0)
const COL_MUTED := Color(0.68, 0.76, 0.65, 1.0)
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
@onready var _toggle_fps_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/ToggleFpsBtn
@onready var _close_settings_btn: Button = $HUDLayer/SettingsPanel/Center/MenuCard/Margin/VBox/CloseSettingsBtn
@onready var _update_modal: UpdateModal = $HUDLayer/UpdateModal

var _toast_timer: float = 0.0
var _telegraph_timer: float = 0.0


func _ready() -> void:
	_apply_styles()
	_version_label.text = "Jungle Bonfire v%s" % GameConstants.APP_VERSION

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
	_toggle_fps_btn.pressed.connect(func() -> void:
		var shown := _hud.toggle_fps()
		_show_toast("FPS counter %s." % ("enabled" if shown else "hidden"), "info")
	)
	_close_settings_btn.pressed.connect(func() -> void:
		_settings_panel.visible = false
	)

	# Wire SimManager signals
	if SimManager != null:
		if SimManager.has_signal("log_message") and not SimManager.log_message.is_connected(_on_log_message):
			SimManager.log_message.connect(_on_log_message)
		if SimManager.has_signal("day_phase_changed") and not SimManager.day_phase_changed.is_connected(_on_day_phase_changed):
			SimManager.day_phase_changed.connect(_on_day_phase_changed)
		if SimManager.has_signal("game_over") and not SimManager.game_over.is_connected(_on_game_over):
			SimManager.game_over.connect(_on_game_over)

		# Center camera on central campfire/clearing
		var mid := Vector2i(GameConstants.GRID_SIZE / 2, GameConstants.GRID_SIZE / 2)
		_world_renderer.focus_tile(mid)

	if SaveManager != null:
		if SaveManager.has_signal("save_completed") and not SaveManager.save_completed.is_connected(_on_save_completed):
			SaveManager.save_completed.connect(_on_save_completed)
		if SaveManager.has_signal("load_completed") and not SaveManager.load_completed.is_connected(_on_load_completed):
			SaveManager.load_completed.connect(_on_load_completed)

	_show_toast("Tap villagers, buildings, corpses, or tiles to inspect.", "info")


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_strip.visible = false

	if _telegraph_timer > 0.0:
		_telegraph_timer -= delta
		if _telegraph_timer <= 0.0:
			_telegraph_banner.visible = false


func _toggle_settings() -> void:
	_settings_panel.visible = not _settings_panel.visible


func _on_world_tile_tapped(world_pos: Vector2, _tile_pos: Vector2i) -> void:
	if _settings_panel.visible or _shift_sheet.visible or _update_modal.visible:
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
	if phase == GameConstants.DayPhase.DUSK and SimManager != null and SimManager.time_light != null:
		var msg := ""
		if SimManager.time_light.has_method("get_dusk_telegraph"):
			msg = str(SimManager.time_light.get_dusk_telegraph(day_number))
		if msg.is_empty():
			msg = "Dusk falls on Day %d. Light the bonfires!" % day_number
		var is_boss := (day_number % 7 == 0)
		_show_telegraph(msg, is_boss)


func _on_game_over(reason: String) -> void:
	_show_telegraph("COLONY LOST: %s" % reason, true)
	_show_toast("Game Over: %s" % reason, "error")


func _show_telegraph(text: String, urgent: bool) -> void:
	_telegraph_label.text = text
	_telegraph_label.add_theme_color_override("font_color", COL_DANGER if urgent else COL_EMBER)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.06, 0.06, 0.92) if urgent else Color(0.10, 0.12, 0.09, 0.88)
	sb.border_color = COL_DANGER if urgent else COL_EMBER
	sb.set_border_width_all(2 if urgent else 1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	_telegraph_banner.add_theme_stylebox_override("panel", sb)
	_telegraph_banner.visible = true
	_telegraph_timer = 10.0 if urgent else 6.0


func _show_toast(text: String, severity: String = "info") -> void:
	_toast_label.text = text
	var col := COL_TEXT
	match severity:
		"ok", "good", "success": col = COL_GREEN
		"warn", "warning": col = COL_WARN
		"error", "danger": col = COL_DANGER
	_toast_label.add_theme_color_override("font_color", col)
	_toast_strip.visible = true
	_toast_timer = 4.5


func _apply_styles() -> void:
	var menu_sb := StyleBoxFlat.new()
	menu_sb.bg_color = COL_BG
	menu_sb.border_color = COL_BORDER
	menu_sb.set_border_width_all(2)
	menu_sb.set_corner_radius_all(12)
	_menu_card.add_theme_stylebox_override("panel", menu_sb)

	var toast_sb := StyleBoxFlat.new()
	toast_sb.bg_color = Color(0.07, 0.10, 0.08, 0.88)
	toast_sb.border_color = COL_BORDER
	toast_sb.set_border_width_all(1)
	toast_sb.set_corner_radius_all(8)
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
	_style_button(_toggle_fps_btn, Color(0.16, 0.20, 0.17), COL_BORDER)
	_style_button(_close_settings_btn, Color(0.22, 0.24, 0.22), COL_BORDER)


func _style_button(btn: Button, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_color_override("font_color", COL_TEXT)
