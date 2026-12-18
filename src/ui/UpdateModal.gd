class_name UpdateModal
extends Control

signal closed

const COL_BG := Color(0.08, 0.11, 0.09, 0.96)
const COL_CARD := Color(0.12, 0.16, 0.13, 0.95)
const COL_BORDER := Color(0.32, 0.42, 0.28, 0.90)
const COL_EMBER := Color(0.95, 0.60, 0.20, 1.0)
const COL_GREEN := Color(0.34, 0.78, 0.46, 1.0)
const COL_ERROR := Color(0.92, 0.36, 0.34, 1.0)
const COL_TEXT := Color(0.95, 0.93, 0.87, 1.0)
const COL_MUTED := Color(0.68, 0.75, 0.64, 1.0)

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


func _ready() -> void:
	_apply_styles()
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


func open_modal(trigger_check: bool = false) -> void:
	visible = true
	_current_version_label.text = "v%s" % GameConstants.APP_VERSION
	if trigger_check and Updater != null and not _is_checking:
		Updater.check_for_updates()


func close_modal() -> void:
	visible = false
	closed.emit()


func _on_check_started() -> void:
	_is_checking = true
	_pending_apk_url = ""
	visible = true
	_title_label.text = "Checking for Updates..."
	_status_badge.text = "CHECKING"
	_status_badge.modulate = COL_EMBER
	_latest_version_label.text = "..."
	_size_label.text = "..."
	_status_label.text = "Contacting GitHub Releases API..."
	_status_label.modulate = COL_MUTED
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

	visible = true
	_title_label.text = "Update Available"
	_status_badge.text = "NEW BUILD"
	_status_badge.modulate = COL_GREEN
	_current_version_label.text = "v%s" % current_ver
	_latest_version_label.text = "v%s" % latest_ver
	_latest_version_label.modulate = COL_GREEN
	_size_label.text = "%.1f MB" % apk_size_mb if apk_size_mb > 0.0 else "Unknown"
	_status_label.text = "New APK ready: %s (v%s -> v%s)" % [apk_name, current_ver, latest_ver]
	_status_label.modulate = COL_TEXT
	_release_notes_label.text = release_notes if not release_notes.is_empty() else "No release notes provided."

	_update_now_button.disabled = _pending_apk_url.is_empty()
	_retry_button.disabled = false
	_later_button.text = "Later"


func _on_up_to_date(current_version: String) -> void:
	_is_checking = false
	_pending_apk_url = ""
	visible = true
	_title_label.text = "Up to Date"
	_status_badge.text = "CURRENT"
	_status_badge.modulate = COL_GREEN
	_current_version_label.text = "v%s" % current_version
	_latest_version_label.text = "v%s" % current_version
	_latest_version_label.modulate = COL_TEXT
	_size_label.text = "—"
	_status_label.text = "You are already running the latest release (v%s)." % current_version
	_status_label.modulate = COL_GREEN
	_release_notes_label.text = "No newer APK release is available."
	_update_now_button.disabled = true
	_retry_button.disabled = false
	_later_button.text = "Close"


func _on_check_failed(error_message: String) -> void:
	_is_checking = false
	_pending_apk_url = ""
	visible = true
	_title_label.text = "Update Check Failed"
	_status_badge.text = "ERROR"
	_status_badge.modulate = COL_ERROR
	_latest_version_label.text = "—"
	_latest_version_label.modulate = COL_ERROR
	_size_label.text = "—"
	_status_label.text = error_message if not error_message.is_empty() else "Unable to check for updates."
	_status_label.modulate = COL_ERROR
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
		_status_label.modulate = COL_ERROR
		return
	if Updater != null:
		var ok: bool = Updater.start_update(_pending_apk_url)
		if ok:
			_status_label.text = "Opening APK download in browser/installer..."
			_status_label.modulate = COL_GREEN
			_update_now_button.disabled = true
		else:
			_status_label.text = "Failed to launch APK download URL."
			_status_label.modulate = COL_ERROR


func _apply_styles() -> void:
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = COL_BG
	panel_sb.border_color = COL_BORDER
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(12)
	_panel.add_theme_stylebox_override("panel", panel_sb)

	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = COL_CARD
	card_sb.border_color = Color(0.24, 0.32, 0.22, 0.8)
	card_sb.set_border_width_all(1)
	card_sb.set_corner_radius_all(8)
	card_sb.set_content_margin_all(10)
	_current_box.add_theme_stylebox_override("panel", card_sb)
	_latest_box.add_theme_stylebox_override("panel", card_sb)
	_size_box.add_theme_stylebox_override("panel", card_sb)
	_notes_panel.add_theme_stylebox_override("panel", card_sb)

	_title_label.add_theme_color_override("font_color", COL_TEXT)
	_notes_title.add_theme_color_override("font_color", COL_MUTED)
	_release_notes_label.add_theme_color_override("font_color", COL_TEXT)
	_current_version_label.add_theme_color_override("font_color", COL_TEXT)
	_latest_version_label.add_theme_color_override("font_color", COL_TEXT)
	_size_label.add_theme_color_override("font_color", COL_TEXT)
	_status_label.add_theme_color_override("font_color", COL_MUTED)

	_style_button(_update_now_button, Color(0.76, 0.45, 0.14), Color(0.95, 0.60, 0.20), COL_TEXT)
	_style_button(_retry_button, Color(0.18, 0.25, 0.20), COL_BORDER, COL_TEXT)
	_style_button(_later_button, Color(0.16, 0.20, 0.17), Color(0.30, 0.35, 0.30), COL_TEXT)


func _style_button(btn: Button, bg: Color, border: Color, fg: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.set_content_margin_all(8)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.15)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.14, 0.16, 0.15, 0.65)
	disabled.border_color = Color(0.24, 0.28, 0.24, 0.5)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.50))
