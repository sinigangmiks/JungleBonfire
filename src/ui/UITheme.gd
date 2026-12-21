class_name UITheme
extends RefCounted

## Living Realms v15.7.0 — Master Obsidian & Warm-Brass Fantasy UI Theme.
## Mathematically calibrated to project.godot's 1280x720 landscape viewport (canvas_items/expand)
## so every font, button, icon, and panel reads comfortably on a 6-inch phone screen.

# ------------------------------------------------------------------------------
# Calibrated Typography Scale (1280x720 logical landscape baseline)
# ------------------------------------------------------------------------------
const FONT_BADGE: int = 14
const FONT_BODY: int = 16
const FONT_BUTTON: int = 17
const FONT_SECTION: int = 20
const FONT_TITLE: int = 26
const FONT_DISPLAY: int = 32

# Minimum floor enforced by automated smoke tests
const MIN_BODY_FONT: int = 14
const MIN_BUTTON_FONT: int = 15

# ------------------------------------------------------------------------------
# Component Sizing & Spacing
# ------------------------------------------------------------------------------
const BTN_MIN_H: float = 44.0
const BTN_CTA_H: float = 48.0
const PANEL_PAD: float = 18.0
const CARD_PAD: float = 14.0
const GAP_SM: float = 8.0
const GAP_MD: float = 12.0
const ICON_INLINE: float = 20.0
const ICON_BADGE: float = 28.0
const PORTRAIT_SM: float = 48.0
const PORTRAIT_LG: float = 64.0

# ------------------------------------------------------------------------------
# Obsidian + Warm-Brass Palette
# ------------------------------------------------------------------------------
const COL_OBSIDIAN_BG := Color(0.055, 0.042, 0.032, 0.94)
const COL_CARD_BG := Color(0.095, 0.072, 0.052, 0.92)
const COL_SLATE_BTN := Color(0.145, 0.118, 0.094, 0.96)
const COL_SLATE_HOVER := Color(0.20, 0.16, 0.12, 0.98)
const COL_BRASS_BORDER := Color(0.76, 0.58, 0.28, 0.88)
const COL_BRASS_SUBTLE := Color(0.46, 0.36, 0.22, 0.72)
const COL_GOLD_PRIMARY := Color(0.86, 0.65, 0.22, 1.0)
const COL_GOLD_HOVER := Color(0.95, 0.76, 0.32, 1.0)
const COL_GOLD_TEXT := Color(0.98, 0.86, 0.52, 1.0)
const COL_INK_DARK := Color(0.08, 0.05, 0.02, 1.0)
const COL_CRIMSON_DEST := Color(0.58, 0.16, 0.15, 0.96)
const COL_TEXT_BRIGHT := Color(0.96, 0.93, 0.86, 1.0)
const COL_TEXT_MUTED := Color(0.76, 0.70, 0.60, 1.0)
const COL_DISABLED_BG := Color(0.10, 0.09, 0.08, 0.65)
const COL_DISABLED_TEXT := Color(0.48, 0.44, 0.38, 0.85)


static func _make_flat(bg: Color, border: Color, bw: int = 2, radius: int = 8, px: float = 12.0, py: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = px
	sb.content_margin_right = px
	sb.content_margin_top = py
	sb.content_margin_bottom = py
	return sb


static func make_obsidian_panel(pad: float = PANEL_PAD) -> StyleBoxFlat:
	return _make_flat(COL_OBSIDIAN_BG, COL_BRASS_BORDER, 2, 12, pad, pad)


static func make_card_box(pad: float = CARD_PAD) -> StyleBoxFlat:
	return _make_flat(COL_CARD_BG, COL_BRASS_SUBTLE, 1, 8, pad, pad)


static func make_primary_btn(px: float = 14.0, py: float = 8.0) -> StyleBoxFlat:
	return _make_flat(COL_GOLD_PRIMARY, Color(1.0, 0.88, 0.56, 0.96), 2, 8, px, py)


static func make_primary_hover(px: float = 14.0, py: float = 8.0) -> StyleBoxFlat:
	return _make_flat(COL_GOLD_HOVER, Color(1.0, 0.94, 0.72, 1.0), 2, 8, px, py)


static func make_secondary_btn(px: float = 12.0, py: float = 8.0) -> StyleBoxFlat:
	return _make_flat(COL_SLATE_BTN, COL_BRASS_SUBTLE, 2, 8, px, py)


static func make_secondary_hover(px: float = 12.0, py: float = 8.0) -> StyleBoxFlat:
	return _make_flat(COL_SLATE_HOVER, COL_BRASS_BORDER, 2, 8, px, py)


static func make_destructive_btn(px: float = 12.0, py: float = 8.0) -> StyleBoxFlat:
	return _make_flat(COL_CRIMSON_DEST, Color(0.92, 0.42, 0.36, 0.92), 2, 8, px, py)


static func make_active_tab(px: float = 12.0, py: float = 8.0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = _make_flat(Color(0.24, 0.18, 0.08, 0.96), COL_GOLD_PRIMARY, 2, 8, px, py)
	sb.border_width_bottom = 4
	return sb


static func make_disabled_btn(px: float = 12.0, py: float = 8.0) -> StyleBoxFlat:
	return _make_flat(COL_DISABLED_BG, Color(0.28, 0.24, 0.18, 0.55), 1, 8, px, py)


static func style_button(btn: Button, variant: String = "secondary", font_sz: int = FONT_BUTTON, min_h: float = BTN_MIN_H) -> void:
	if btn == null:
		return
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, min_h)
	btn.add_theme_font_size_override("font_size", maxi(font_sz, MIN_BUTTON_FONT))
	btn.add_theme_stylebox_override("disabled", make_disabled_btn())
	btn.add_theme_color_override("font_disabled_color", COL_DISABLED_TEXT)
	match variant:
		"primary":
			btn.add_theme_stylebox_override("normal", make_primary_btn())
			btn.add_theme_stylebox_override("hover", make_primary_hover())
			btn.add_theme_stylebox_override("pressed", make_primary_btn())
			btn.add_theme_color_override("font_color", COL_INK_DARK)
			btn.add_theme_color_override("font_hover_color", COL_INK_DARK)
			btn.add_theme_color_override("font_pressed_color", COL_INK_DARK)
		"destructive":
			btn.add_theme_stylebox_override("normal", make_destructive_btn())
			btn.add_theme_stylebox_override("hover", make_destructive_btn())
			btn.add_theme_stylebox_override("pressed", make_destructive_btn())
			btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT)
		"tab_active":
			btn.add_theme_stylebox_override("normal", make_active_tab())
			btn.add_theme_stylebox_override("hover", make_active_tab())
			btn.add_theme_stylebox_override("pressed", make_active_tab())
			btn.add_theme_color_override("font_color", COL_GOLD_TEXT)
		_:
			btn.add_theme_stylebox_override("normal", make_secondary_btn())
			btn.add_theme_stylebox_override("hover", make_secondary_hover())
			btn.add_theme_stylebox_override("pressed", make_secondary_hover())
			btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT)
			btn.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)


static func build_shared_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = FONT_BODY
	th.set_stylebox("panel", "PanelContainer", make_obsidian_panel())
	th.set_stylebox("normal", "Button", make_secondary_btn())
	th.set_stylebox("hover", "Button", make_secondary_hover())
	th.set_stylebox("pressed", "Button", make_secondary_hover())
	th.set_stylebox("disabled", "Button", make_disabled_btn())
	th.set_color("font_color", "Button", COL_TEXT_BRIGHT)
	th.set_color("font_hover_color", "Button", COL_GOLD_TEXT)
	th.set_color("font_disabled_color", "Button", COL_DISABLED_TEXT)
	th.set_font_size("font_size", "Button", FONT_BUTTON)
	th.set_font_size("font_size", "Label", FONT_BODY)
	th.set_color("font_color", "Label", COL_TEXT_BRIGHT)
	return th
