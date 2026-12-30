class_name UpdateModal
extends Control

## Living Realms v15.8.1 — Unified Medieval 9-Slice Update Modal.

signal closed

@onready var _dimmer: ColorRect = $Dimmer
@onready var _panel: PanelContainer = $Center/Panel
@onready var _title_label: Label = $Center/Panel/Margin/VBox/HeaderRow/TitleLabel
@onready var _status_badge: Label = $Center/Panel/Margin/VBox/HeaderRow/StatusBadge
@onready var _current_box: PanelContainer = $Center/Panel/Margin/VBox/VersionRow/CurrentBox
@onready var _latest_box: PanelContainer = $Center/Panel/Margin/VBox/VersionRow/LatestBox
@onready var _size_box: PanelContainer = $Center/Panel/Margin/VBox/VersionRow/SizeBox
@onready var _current_version_label: Label = $Center/Panel/Margin/VBox/VersionRow/CurrentBox/CurrentVBox/CurrentVersionLabel
@onready var _latest_version_label: Label = $Center/Panel/Margin/VBox/VersionRow/LatestBox/LatestVBox/LatestVersionLabel
@onready var _size_label: Label = $Center/Panel/Margin/VBox/VersionRow/SizeBox/SizeVBox/SizeLabel
@onready var _status_label: Label = $Center/Panel/Margin/VBox/StatusLabel
@onready var _notes_title: Label = $Center/Panel/Margin/VBox/NotesTitle
@onready var _notes_panel: PanelContainer = $Center/Panel/Margin/VBox/NotesPanel
@onready var _release_notes_label: Label = $Center/Panel/Margin/VBox/NotesPanel/NotesScroll/ReleaseNotesLabel
@onready var _retry_button: Button = $Center/Panel/Margin/VBox/ButtonRow/RetryButton
@onready var _later_button: Button = $Center/Panel/Margin/VBox/ButtonRow/LaterButton
@onready var _update_now_button: Button = $Center/Panel/Margin/VBox/ButtonRow/UpdateNowButton

var _pending_apk_url: String = ""
var _is_checking: bool = false
var _modal_open: bool = false
var _fade_tw: Tween = null


func _ready() -> void:
	_apply_styles()
	_apply_responsive_layout()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_apply_responsive_layout):
		vp.size_changed.connect(_apply_responsive_layout)
	_current_version_label.text = "v%s" % GameConstants.APP_VERSION

	_retry_button.pressed.connect(_on_retry_pressed)
	_later_button.pressed.connect(_on_later_pressed)
	_update_now_button.pressed.connect(_on_update_now_pressed)

	if Updater != null:
		if not Updater.check_started.is_connected(_on_check_started):
			Updater.check_started.connect(_on_check_started)
		if not Updater.update_available.is_connected(_on_update_available):
			Updater.update_available.connect(_on_update_available)
		if not Updater.up_to_date.is_connected(_on_up_to_date):
			Updater.up_to_date.connect(_on_up_to_date)
		if not Updater.check_failed.is_connected(_on_check_failed):
			Updater.check_failed.connect(_on_check_failed)


func _apply_responsive_layout() -> void:
	var vp: Viewport = get_viewport()
	if vp == null or _panel == null:
		return
	var vp_sz: Vector2 = vp.get_visible_rect().size
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
		return
	var w: float = clampf(vp_sz.x - 32.0, 320.0, 620.0)
	var h: float = clampf(vp_sz.y - 32.0, 300.0, 440.0)
	_panel.custom_minimum_size = Vector2(w, h)


func open_modal(trigger_check: bool = false) -> void:
	if _fade_tw != null and is_instance_valid(_fade_tw):
		_fade_tw.kill()
		_fade_tw = null
	_modal_open = true
	_apply_responsive_layout()
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _dimmer != null:
		_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	if _panel != null:
		_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	modulate.a = 0.0
	_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade_tw.tween_property(self, "modulate:a", 1.0, 0.18)
	_current_version_label.text = "v%s" % GameConstants.APP_VERSION
	if trigger_check and Updater != null and not _is_checking:
		Updater.check_for_updates()


func close_modal() -> void:
	if _fade_tw != null and is_instance_valid(_fade_tw):
		_fade_tw.kill()
		_fade_tw = null
	_modal_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _dimmer != null:
		_dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _panel != null:
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not is_inside_tree():
		visible = false
		modulate.a = 1.0
		closed.emit()
		return
	_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade_tw.tween_property(self, "modulate:a", 0.0, 0.16)
	_fade_tw.finished.connect(func() -> void:
		_fade_tw = null
		visible = false
		modulate.a = 1.0
		closed.emit()
	)


func _on_check_started() -> void:
	_is_checking = true
	_pending_apk_url = ""
	if _modal_open:
		visible = true
	_title_label.text = "Checking for Updates..."
	_status_badge.text = "CHECKING"
	_status_badge.modulate = PixelTheme.COL_AMBER
	_latest_version_label.text = "..."
	_size_label.text = "..."
	_status_label.text = "Checking GitHub Releases..."
	_status_label.modulate = PixelTheme.COL_MUTED
	_release_notes_label.text = "Fetching release notes..."
	_update_now_button.disabled = true
	_retry_button.disabled = true
	_later_button.text = "Close"


func _on_update_available(info: Dictionary) -> void:
	_is_checking = false
	var current_ver: String = str(info.get("current_version", GameConstants.APP_VERSION))
	var latest_ver: String = str(info.get("latest_version", ""))
	var apk_size_mb: float = float(info.get("apk_size_mb", 0.0))
	var release_notes: String = str(info.get("release_notes", "")).strip_edges()
	var apk_name: String = str(info.get("apk_name", "update.apk"))
	_pending_apk_url = str(info.get("apk_url", ""))

	if _modal_open:
		visible = true
	_title_label.text = "Update Available"
	_status_badge.text = "NEW BUILD"
	_status_badge.modulate = PixelTheme.COL_EMERALD
	_current_version_label.text = "v%s" % current_ver
	_latest_version_label.text = "v%s" % latest_ver
	_latest_version_label.modulate = PixelTheme.COL_EMERALD
	_size_label.text = "%.1f MB" % apk_size_mb if apk_size_mb > 0.0 else "Unknown"
	_status_label.text = "New APK ready: %s (v%s -> v%s)" % [apk_name, current_ver, latest_ver]
	_status_label.modulate = PixelTheme.COL_TEXT
	_release_notes_label.text = release_notes if not release_notes.is_empty() else "No release notes provided."

	_update_now_button.disabled = _pending_apk_url.is_empty()
	_retry_button.disabled = false
	_later_button.text = "Later"


func _on_up_to_date(current_version: String) -> void:
	_is_checking = false
	_pending_apk_url = ""
	if _modal_open:
		visible = true
	_title_label.text = "Up to Date"
	_status_badge.text = "CURRENT"
	_status_badge.modulate = PixelTheme.COL_EMERALD
	_current_version_label.text = "v%s" % current_version
	_latest_version_label.text = "v%s" % current_version
	_latest_version_label.modulate = PixelTheme.COL_TEXT
	_size_label.text = "—"
	_status_label.text = "You are already running the latest release (v%s)." % current_version
	_status_label.modulate = PixelTheme.COL_EMERALD
	_release_notes_label.text = "No newer APK release is available."
	_update_now_button.disabled = true
	_retry_button.disabled = false
	_later_button.text = "Close"


func _on_check_failed(error_message: String) -> void:
	_is_checking = false
	_pending_apk_url = ""
	if _modal_open:
		visible = true
	_title_label.text = "Update Check Failed"
	_status_badge.text = "ERROR"
	_status_badge.modulate = PixelTheme.COL_CRIMSON
	_latest_version_label.text = "—"
	_latest_version_label.modulate = PixelTheme.COL_CRIMSON
	_size_label.text = "—"
	_status_label.text = error_message if not error_message.is_empty() else "Unable to check for updates."
	_status_label.modulate = PixelTheme.COL_CRIMSON
	_release_notes_label.text = "Verify your internet connection or try again later.\n\nDetails:\n%s" % _status_label.text
	_update_now_button.disabled = true
	_retry_button.disabled = false
	_later_button.text = "Close"


func _on_retry_pressed() -> void:
	if Updater != null and not _is_checking:
		Updater.check_for_updates()


func _on_later_pressed() -> void:
	close_modal()


func _on_update_now_pressed() -> void:
	if _pending_apk_url.is_empty():
		_status_label.text = "Download URL missing. Please retry the update check."
		_status_label.modulate = PixelTheme.COL_CRIMSON
		return
	if Updater != null:
		var ok: bool = Updater.start_update(_pending_apk_url)
		if ok:
			_status_label.text = "Opening APK download in browser/installer..."
			_status_label.modulate = PixelTheme.COL_EMERALD
			_update_now_button.disabled = true
		else:
			_status_label.text = "Failed to launch APK download URL."
			_status_label.modulate = PixelTheme.COL_CRIMSON


func _apply_styles() -> void:
	theme = UITheme.build_shared_theme()
	_panel.add_theme_stylebox_override("panel", UITheme.make_obsidian_panel(UITheme.PANEL_PAD))

	var card_sb: StyleBox = UITheme.make_card_box(UITheme.CARD_PAD)
	_current_box.add_theme_stylebox_override("panel", card_sb)
	_latest_box.add_theme_stylebox_override("panel", card_sb)
	_size_box.add_theme_stylebox_override("panel", card_sb)
	_notes_panel.add_theme_stylebox_override("panel", card_sb)

	_title_label.add_theme_font_override("font", PixelTheme.get_display_font())
	_title_label.add_theme_font_size_override("font_size", UITheme.FONT_TITLE)
	_title_label.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
	_status_badge.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_notes_title.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	_notes_title.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_notes_title.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)
	_release_notes_label.add_theme_font_override("font", PixelTheme.get_body_font())
	_release_notes_label.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
	_release_notes_label.add_theme_color_override("font_color", UITheme.COL_TEXT_BRIGHT)
	for vl: Label in [_current_version_label, _latest_version_label, _size_label]:
		vl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		vl.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
		vl.add_theme_color_override("font_color", UITheme.COL_TEXT_BRIGHT)
	_status_label.add_theme_font_override("font", PixelTheme.get_body_font())
	_status_label.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_status_label.add_theme_color_override("font_color", UITheme.COL_TEXT_MUTED)

	UITheme.style_button(_update_now_button, "primary", UITheme.FONT_BUTTON, UITheme.BTN_CTA_H)
	for btn: Button in [_retry_button, _later_button]:
		UITheme.style_button(btn, "secondary", UITheme.FONT_BUTTON, UITheme.BTN_MIN_H)
