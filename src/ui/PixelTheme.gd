class_name PixelTheme
extends RefCounted

## Warm Gilded-Brass & Carved-Walnut RPG Pixel Theme for Living Realms v3.0.0.
## Replaces generic flat dark-green UI with tactile fantasy atlas framing,
## warm parchment typography, and crisp amber/gold active highlights.

const COL_BG_DARK := Color(0.09, 0.07, 0.06, 0.94)
const COL_BG_PANEL := Color(0.14, 0.11, 0.09, 0.93)
const COL_BG_CARD := Color(0.19, 0.15, 0.12, 0.95)
const COL_BORDER_WOOD := Color(0.46, 0.34, 0.22, 0.96)
const COL_BORDER_GOLD := Color(0.92, 0.72, 0.30, 0.98)
const COL_TEXT := Color(0.98, 0.94, 0.84, 1.0)
const COL_MUTED := Color(0.76, 0.69, 0.56, 1.0)
const COL_BTN := Color(0.24, 0.18, 0.13, 0.98)
const COL_BTN_HOVER := Color(0.34, 0.25, 0.17, 1.0)
const COL_BTN_PRESSED := Color(0.16, 0.12, 0.09, 1.0)
const COL_GOLD := Color(0.98, 0.80, 0.32, 1.0)

static var _cached: Theme = null


static func build_atlas_theme() -> Theme:
	if _cached != null:
		return _cached
	var t := Theme.new()
	t.default_font_size = 13

	t.set_color("font_color", "Label", COL_TEXT)
	t.set_color("font_shadow_color", "Label", Color(0.03, 0.02, 0.02, 0.75))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)

	var panel_sb := _bevel_box(COL_BG_PANEL, COL_BORDER_WOOD, 2, 6, 4)
	var btn_n := _bevel_box(COL_BTN, COL_BORDER_WOOD, 2, 5, 2)
	btn_n.set_content_margin_all(6)
	var btn_h := _bevel_box(COL_BTN_HOVER, COL_BORDER_GOLD, 2, 5, 2)
	btn_h.set_content_margin_all(6)
	var btn_p := _bevel_box(COL_BTN_PRESSED, COL_BORDER_GOLD, 2, 5, 0)
	btn_p.set_content_margin_all(6)
	var btn_d := _bevel_box(Color(0.14, 0.12, 0.10, 0.65), Color(0.28, 0.22, 0.16, 0.6), 1, 5, 0)
	btn_d.set_content_margin_all(6)
	var btn_f := _bevel_box(Color(0, 0, 0, 0), COL_BORDER_GOLD, 2, 5, 0)

	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel_sb)
	t.set_stylebox("normal", "Button", btn_n)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.96, 0.80))
	t.set_color("font_pressed_color", "Button", COL_GOLD)

	var tab_p := _bevel_box(COL_BG_CARD, COL_BORDER_WOOD, 2, 5, 2)
	tab_p.set_content_margin_all(8)
	var tab_s := _bevel_box(Color(0.46, 0.30, 0.14, 0.98), COL_BORDER_GOLD, 2, 4, 0)
	var tab_u := _bevel_box(Color(0.16, 0.13, 0.10, 0.92), COL_BORDER_WOOD, 1, 4, 0)
	t.set_stylebox("panel", "TabContainer", tab_p)
	t.set_stylebox("tab_selected", "TabContainer", tab_s)
	t.set_stylebox("tab_unselected", "TabContainer", tab_u)
	t.set_color("font_selected_color", "TabContainer", Color(1.0, 0.94, 0.72))
	t.set_color("font_unselected_color", "TabContainer", COL_MUTED)

	var sc_track := StyleBoxFlat.new()
	sc_track.bg_color = Color(0.06, 0.05, 0.04, 0.6)
	sc_track.set_corner_radius_all(3)
	var sc_grab := StyleBoxFlat.new()
	sc_grab.bg_color = COL_BORDER_WOOD
	sc_grab.set_corner_radius_all(3)
	t.set_stylebox("scroll", "VScrollBar", sc_track)
	t.set_stylebox("grabber", "VScrollBar", sc_grab)

	_cached = t
	return t


static func make_pill_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := _bevel_box(bg, border, 1, 5, 2)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func _bevel_box(bg: Color, border: Color, bw: int, rad: int, sh: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.shadow_color = Color(0.02, 0.01, 0.01, 0.55)
	sb.shadow_size = sh
	sb.shadow_offset = Vector2(0, 2) if sh > 0 else Vector2.ZERO
	return sb
