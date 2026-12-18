class_name ThemeFactory
extends RefCounted

## Cohesive dark-rainforest timber & warm-ember Theme builder for Jungle Bonfire v1.0.0.
## Pure StyleBoxFlat styling (zero texture allocations, crisp on Compatibility renderer).

const COL_BG_DEEP := Color(0.06, 0.09, 0.07, 0.95)
const COL_BG_PANEL := Color(0.09, 0.13, 0.10, 0.94)
const COL_BG_CARD := Color(0.12, 0.17, 0.13, 0.94)
const COL_BG_INPUT := Color(0.07, 0.10, 0.08, 0.96)
const COL_BORDER_MOSS := Color(0.32, 0.44, 0.28, 0.92)
const COL_BORDER_EMBER := Color(0.95, 0.60, 0.20, 0.95)
const COL_TEXT := Color(0.957, 0.937, 0.878, 1.0) # #F4EFE0 warm parchment
const COL_MUTED := Color(0.70, 0.78, 0.67, 1.0)
const COL_DISABLED_TEXT := Color(0.48, 0.54, 0.48, 0.85)
const COL_BTN_BASE := Color(0.16, 0.23, 0.18, 0.98)
const COL_BTN_HOVER := Color(0.22, 0.31, 0.24, 1.0)
const COL_BTN_PRESSED := Color(0.11, 0.16, 0.12, 1.0)
const COL_BTN_DISABLED := Color(0.12, 0.15, 0.13, 0.68)
const COL_EMBER := Color(0.95, 0.60, 0.20, 1.0)
const COL_SHADOW := Color(0.01, 0.02, 0.01, 0.50)

static var _cached_theme: Theme = null


static func build_jungle_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var t := Theme.new()
	t.default_font_size = 14

	# Labels
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_color("font_shadow_color", "Label", Color(0.02, 0.03, 0.02, 0.55))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)

	# PanelContainer / Panel
	var panel_sb := _make_box(COL_BG_PANEL, COL_BORDER_MOSS, 2, 10, 4, true)
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel_sb)

	# Buttons (beveled timber with amber focus & soft shadow)
	var btn_n := _make_box(COL_BTN_BASE, COL_BORDER_MOSS, 2, 8, 2, true)
	btn_n.set_content_margin_all(8)
	var btn_h := _make_box(COL_BTN_HOVER, COL_BORDER_EMBER, 2, 8, 2, true)
	btn_h.set_content_margin_all(8)
	var btn_p := _make_box(COL_BTN_PRESSED, COL_BORDER_EMBER, 2, 8, 0, false)
	btn_p.set_content_margin_all(8)
	var btn_d := _make_box(COL_BTN_DISABLED, Color(0.22, 0.27, 0.22, 0.55), 1, 8, 0, false)
	btn_d.set_content_margin_all(8)
	var btn_f := _make_box(Color(0, 0, 0, 0), COL_BORDER_EMBER, 2, 8, 0, false)

	t.set_stylebox("normal", "Button", btn_n)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.98, 0.92))
	t.set_color("font_pressed_color", "Button", COL_EMBER)
	t.set_color("font_disabled_color", "Button", COL_DISABLED_TEXT)

	# OptionButton inherits Button styleboxes + crisp popup panel
	t.set_stylebox("normal", "OptionButton", btn_n)
	t.set_stylebox("hover", "OptionButton", btn_h)
	t.set_stylebox("pressed", "OptionButton", btn_p)
	t.set_stylebox("disabled", "OptionButton", btn_d)
	t.set_stylebox("focus", "OptionButton", btn_f)
	t.set_color("font_color", "OptionButton", COL_TEXT)
	t.set_color("font_hover_color", "OptionButton", Color(1.0, 0.98, 0.92))

	# PopupMenu
	var popup_sb := _make_box(COL_BG_DEEP, COL_BORDER_EMBER, 2, 8, 4, true)
	popup_sb.set_content_margin_all(6)
	var popup_hover := _make_box(Color(0.22, 0.34, 0.24, 0.95), COL_BORDER_EMBER, 1, 5, 0, false)
	t.set_stylebox("panel", "PopupMenu", popup_sb)
	t.set_stylebox("hover", "PopupMenu", popup_hover)
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color(1.0, 0.98, 0.92))

	# ProgressBar (ember-filled sleek gauge)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = COL_BG_INPUT
	bar_bg.border_color = Color(0.22, 0.30, 0.22, 0.85)
	bar_bg.set_border_width_all(1)
	bar_bg.set_corner_radius_all(5)
	var bar_fg := StyleBoxFlat.new()
	bar_fg.bg_color = COL_EMBER
	bar_fg.border_color = Color(1.0, 0.82, 0.44, 0.70)
	bar_fg.border_width_top = 1
	bar_fg.set_corner_radius_all(5)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fg)

	# TabContainer
	var tab_panel := _make_box(COL_BG_CARD, COL_BORDER_MOSS, 2, 8, 2, true)
	tab_panel.set_content_margin_all(10)
	var tab_sel := _make_box(Color(0.55, 0.34, 0.14, 0.96), COL_BORDER_EMBER, 2, 6, 0, true)
	tab_sel.set_content_margin_left(12)
	tab_sel.set_content_margin_right(12)
	var tab_unsel := _make_box(Color(0.12, 0.17, 0.13, 0.90), COL_BORDER_MOSS, 1, 6, 0, false)
	tab_unsel.set_content_margin_left(12)
	tab_unsel.set_content_margin_right(12)
	t.set_stylebox("panel", "TabContainer", tab_panel)
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("tab_unselected", "TabContainer", tab_unsel)
	t.set_stylebox("tab_hovered", "TabContainer", btn_h)
	t.set_color("font_selected_color", "TabContainer", COL_TEXT)
	t.set_color("font_unselected_color", "TabContainer", COL_MUTED)

	# Scrollbars (thumb-friendly rounded timber bars)
	var scroll_track := StyleBoxFlat.new()
	scroll_track.bg_color = Color(0.05, 0.08, 0.06, 0.65)
	scroll_track.set_corner_radius_all(4)
	var scroll_grab := StyleBoxFlat.new()
	scroll_grab.bg_color = Color(0.32, 0.44, 0.30, 0.90)
	scroll_grab.set_corner_radius_all(4)
	var scroll_grab_h := StyleBoxFlat.new()
	scroll_grab_h.bg_color = COL_EMBER
	scroll_grab_h.set_corner_radius_all(4)

	t.set_stylebox("scroll", "VScrollBar", scroll_track)
	t.set_stylebox("grabber", "VScrollBar", scroll_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", scroll_grab_h)
	t.set_stylebox("grabber_pressed", "VScrollBar", scroll_grab_h)
	t.set_stylebox("scroll", "HScrollBar", scroll_track)
	t.set_stylebox("grabber", "HScrollBar", scroll_grab)
	t.set_stylebox("grabber_highlight", "HScrollBar", scroll_grab_h)
	t.set_stylebox("grabber_pressed", "HScrollBar", scroll_grab_h)

	_cached_theme = t
	return t


static func make_button_style(bg: Color, border: Color, shadow_size: int = 2) -> StyleBoxFlat:
	var sb := _make_box(bg, border, 2, 8, shadow_size, true)
	sb.set_content_margin_left(10)
	sb.set_content_margin_right(10)
	sb.set_content_margin_top(6)
	sb.set_content_margin_bottom(6)
	return sb


static func _make_box(bg: Color, border: Color, border_w: int, radius: int, shadow_sz: int, top_sheen: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	if top_sheen and border_w >= 1:
		sb.border_width_top = border_w
	sb.set_corner_radius_all(radius)
	if shadow_sz > 0:
		sb.shadow_color = COL_SHADOW
		sb.shadow_size = shadow_sz
		sb.shadow_offset = Vector2(0.0, 2.0)
	return sb
