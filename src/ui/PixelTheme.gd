class_name PixelTheme
extends RefCounted

## Living Realms v12.0.0 — Cohesive Obsidian-Glass & Brushed-Gold Studio UI Theme.
## Loads OFL Cinzel (display) & Inter (body) variable TTFs and brushed-gold /
## carved-obsidian frames with crisp hairline gold bevels & semantic status tints.
## Keeps full API compatibility with UpdateModal and legacy callers.

const PATH_FONT_DISPLAY: String = "res://assets/fonts/Cinzel-Variable.ttf"
const PATH_FONT_BODY: String = "res://assets/fonts/Inter-Variable.ttf"
const DIR_UI_FRAMES: String = "res://assets/ui_frames/"

const COL_BG_DARK := Color(0.055, 0.052, 0.065, 0.94)
const COL_BG_PANEL := Color(0.072, 0.070, 0.088, 0.92)
const COL_BG_CARD := Color(0.095, 0.092, 0.116, 0.90)
const COL_GLASS := Color(0.055, 0.055, 0.074, 0.88)
const COL_GLASS_DEEP := Color(0.040, 0.042, 0.058, 0.92)
const COL_HAIRLINE_GOLD := Color(0.86, 0.69, 0.34, 0.62)
const COL_BORDER_WOOD := Color(0.48, 0.37, 0.22, 0.94)
const COL_BORDER_GOLD := Color(0.92, 0.74, 0.34, 0.98)
const COL_TEXT := Color(0.97, 0.945, 0.88, 1.0)
const COL_MUTED := Color(0.75, 0.71, 0.62, 1.0)
const COL_BTN := Color(0.145, 0.130, 0.125, 0.96)
const COL_BTN_HOVER := Color(0.23, 0.195, 0.16, 1.0)
const COL_BTN_PRESSED := Color(0.10, 0.09, 0.09, 1.0)
const COL_GOLD := Color(0.98, 0.82, 0.36, 1.0)
const COL_AMBER := Color(1.0, 0.72, 0.28, 1.0)
const COL_SKY := Color(0.46, 0.82, 1.0, 1.0)
const COL_EMERALD := Color(0.42, 0.88, 0.56, 1.0)
const COL_CRIMSON := Color(0.95, 0.36, 0.32, 1.0)

static var _cached: Theme = null
static var _display_font: Font = null
static var _body_font: Font = null
static var _body_font_semi: Font = null
static var _display_font_bold: Font = null
static var _tex_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}


static func get_display_font() -> Font:
	if _display_font != null:
		return _display_font
	var f: Font = _load_font(PATH_FONT_DISPLAY)
	if f != null:
		var fv := FontVariation.new()
		fv.base_font = f
		fv.variation_opentype = {2003265652: 600} # 'wght' = 600
		fv.spacing_glyph = 1
		_display_font = fv
	else:
		_display_font = ThemeDB.fallback_font
	return _display_font


static func get_display_font_bold() -> Font:
	if _display_font_bold != null:
		return _display_font_bold
	var f: Font = _load_font(PATH_FONT_DISPLAY)
	if f != null:
		var fv := FontVariation.new()
		fv.base_font = f
		fv.variation_opentype = {2003265652: 700} # 'wght' = 700
		fv.spacing_glyph = 3
		_display_font_bold = fv
	else:
		_display_font_bold = get_display_font()
	return _display_font_bold


static func get_body_font() -> Font:
	if _body_font != null:
		return _body_font
	var f: Font = _load_font(PATH_FONT_BODY)
	if f != null:
		var fv := FontVariation.new()
		fv.base_font = f
		fv.variation_opentype = {2003265652: 450} # 'wght' = 450
		_body_font = fv
	else:
		_body_font = ThemeDB.fallback_font
	return _body_font


static func get_body_font_semi() -> Font:
	if _body_font_semi != null:
		return _body_font_semi
	var f: Font = _load_font(PATH_FONT_BODY)
	if f != null:
		var fv := FontVariation.new()
		fv.base_font = f
		fv.variation_opentype = {2003265652: 600} # 'wght' = 600
		_body_font_semi = fv
	else:
		_body_font_semi = get_body_font()
	return _body_font_semi


static func get_ui_frame_tex(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename] as Texture2D
	var path: String = DIR_UI_FRAMES + filename
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[filename] = tex
	return tex


static func get_ui_frame_icon(icon_name: String) -> Texture2D:
	var key: String = icon_name
	if not key.begins_with("ic_"):
		key = "ic_" + key
	if not key.ends_with(".png"):
		key += ".png"
	if _icon_cache.has(key):
		return _icon_cache[key] as Texture2D
	var tex: Texture2D = get_ui_frame_tex(key)
	_icon_cache[key] = tex
	return tex


static func build_atlas_theme() -> Theme:
	if _cached != null:
		return _cached
	var t := Theme.new()
	var body_f: Font = get_body_font()
	var body_semi: Font = get_body_font_semi()
	t.default_font = body_f
	t.default_font_size = 13

	# Labels
	t.set_font("font", "Label", body_f)
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_color("font_shadow_color", "Label", Color(0.02, 0.015, 0.02, 0.72))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)

	# Panels (9-patch brushed gold & carved obsidian)
	var panel_sb: StyleBox = _make_9p_or_flat("panel_9p.png", 12.0, 12.0, COL_BG_PANEL, COL_BORDER_WOOD, 2, 8, 4)
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel_sb)

	# Buttons (9-patch ornate frames)
	var btn_n: StyleBox = _make_9p_or_flat("btn_normal_9p.png", 8.0, 7.0, COL_BTN, COL_BORDER_WOOD, 2, 6, 2)
	var btn_h: StyleBox = _make_9p_or_flat("btn_hover_9p.png", 8.0, 7.0, COL_BTN_HOVER, COL_BORDER_GOLD, 2, 6, 2)
	var btn_p: StyleBox = _make_9p_or_flat("btn_pressed_9p.png", 8.0, 7.0, COL_BTN_PRESSED, COL_BORDER_GOLD, 2, 6, 0)
	var btn_d: StyleBox = _bevel_box(Color(0.11, 0.10, 0.10, 0.62), Color(0.26, 0.22, 0.18, 0.55), 1, 6, 0)
	btn_d.content_margin_left = 8.0
	btn_d.content_margin_right = 8.0
	btn_d.content_margin_top = 5.0
	btn_d.content_margin_bottom = 5.0
	var btn_f: StyleBox = _bevel_box(Color(0, 0, 0, 0), COL_BORDER_GOLD, 2, 6, 0)

	t.set_font("font", "Button", body_semi)
	t.set_stylebox("normal", "Button", btn_n)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.96, 0.82))
	t.set_color("font_pressed_color", "Button", COL_GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.52, 0.46, 0.8))

	# OptionButton & PopupMenu
	t.set_stylebox("normal", "OptionButton", btn_n)
	t.set_stylebox("hover", "OptionButton", btn_h)
	t.set_stylebox("pressed", "OptionButton", btn_p)
	t.set_stylebox("disabled", "OptionButton", btn_d)
	t.set_stylebox("focus", "OptionButton", btn_f)
	t.set_stylebox("panel", "PopupMenu", panel_sb)
	t.set_stylebox("hover", "PopupMenu", btn_h)
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color(1.0, 0.96, 0.82))

	# TabContainer
	var tab_p: StyleBox = _make_9p_or_flat("card_9p.png", 8.0, 8.0, COL_BG_CARD, COL_BORDER_WOOD, 2, 6, 2)
	var tab_s: StyleBox = _make_9p_or_flat("btn_active_gold_9p.png", 8.0, 6.0, Color(0.48, 0.32, 0.14, 0.98), COL_BORDER_GOLD, 2, 5, 0)
	tab_s.content_margin_left = 12.0
	tab_s.content_margin_right = 12.0
	var tab_u: StyleBox = _make_9p_or_flat("btn_normal_9p.png", 8.0, 6.0, Color(0.14, 0.12, 0.11, 0.92), COL_BORDER_WOOD, 1, 5, 0)
	tab_u.content_margin_left = 12.0
	tab_u.content_margin_right = 12.0
	t.set_font("font", "TabContainer", get_display_font())
	t.set_stylebox("panel", "TabContainer", tab_p)
	t.set_stylebox("tab_selected", "TabContainer", tab_s)
	t.set_stylebox("tab_unselected", "TabContainer", tab_u)
	t.set_stylebox("tab_hovered", "TabContainer", btn_h)
	t.set_color("font_selected_color", "TabContainer", Color(1.0, 0.96, 0.80))
	t.set_color("font_unselected_color", "TabContainer", COL_MUTED)

	# ScrollBars
	var sc_track := StyleBoxFlat.new()
	sc_track.bg_color = Color(0.05, 0.045, 0.05, 0.65)
	sc_track.set_corner_radius_all(4)
	var sc_grab := StyleBoxFlat.new()
	sc_grab.bg_color = Color(0.56, 0.44, 0.26, 0.88)
	sc_grab.set_corner_radius_all(4)
	var sc_grab_h := StyleBoxFlat.new()
	sc_grab_h.bg_color = COL_BORDER_GOLD
	sc_grab_h.set_corner_radius_all(4)
	t.set_stylebox("scroll", "VScrollBar", sc_track)
	t.set_stylebox("grabber", "VScrollBar", sc_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sc_grab_h)
	t.set_stylebox("grabber_pressed", "VScrollBar", sc_grab_h)
	t.set_stylebox("scroll", "HScrollBar", sc_track)
	t.set_stylebox("grabber", "HScrollBar", sc_grab)
	t.set_stylebox("grabber_highlight", "HScrollBar", sc_grab_h)
	t.set_stylebox("grabber_pressed", "HScrollBar", sc_grab_h)

	# ProgressBar
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.05, 0.045, 0.05, 0.9)
	pb_bg.border_color = COL_BORDER_WOOD
	pb_bg.set_border_width_all(1)
	pb_bg.set_corner_radius_all(5)
	var pb_fg := StyleBoxFlat.new()
	pb_fg.bg_color = COL_GOLD
	pb_fg.set_corner_radius_all(5)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fg)

	_cached = t
	return t


static func make_pill_box(bg: Color = COL_GLASS, border: Color = COL_HAIRLINE_GOLD) -> StyleBox:
	if border != COL_BORDER_WOOD:
		var sb := _bevel_box(bg, border, 1, 10, 4)
		sb.border_width_bottom = 2
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		return sb
	var tex: Texture2D = get_ui_frame_tex("pill_9p.png")
	if tex != null:
		var sbt := StyleBoxTexture.new()
		sbt.texture = tex
		sbt.texture_margin_left = 8.0
		sbt.texture_margin_top = 8.0
		sbt.texture_margin_right = 8.0
		sbt.texture_margin_bottom = 8.0
		sbt.content_margin_left = 10.0
		sbt.content_margin_right = 10.0
		sbt.content_margin_top = 5.0
		sbt.content_margin_bottom = 5.0
		sbt.modulate_color = Color(1.0, 1.0, 1.0, bg.a)
		return sbt
	var sb2 := _bevel_box(bg, border, 1, 10, 3)
	sb2.content_margin_left = 10.0
	sb2.content_margin_right = 10.0
	sb2.content_margin_top = 4.0
	sb2.content_margin_bottom = 4.0
	return sb2


static func make_unified_bar_box(accent: Color = COL_HAIRLINE_GOLD) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_GLASS
	sb.border_color = accent
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0.015, 0.012, 0.018, 0.62)
	sb.shadow_size = 5
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


static func make_subcard_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_GLASS_DEEP
	sb.border_color = Color(0.62, 0.50, 0.28, 0.36)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


static func make_segment_btn_box(active: bool, idx: int, total: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.54, 0.38, 0.14, 0.96) if active else Color(0.10, 0.095, 0.12, 0.86)
	sb.border_color = COL_BORDER_GOLD if active else Color(0.62, 0.50, 0.28, 0.42)
	sb.set_border_width_all(1)
	var r_left: int = 7 if idx == 0 else 0
	var r_right: int = 7 if idx == total - 1 else 0
	sb.corner_radius_top_left = r_left
	sb.corner_radius_bottom_left = r_left
	sb.corner_radius_top_right = r_right
	sb.corner_radius_bottom_right = r_right
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb


static func make_event_card_box(accent_color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.055, 0.072, 0.88)
	sb.border_color = Color(0.56, 0.44, 0.26, 0.40)
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_width_left = 3
	sb.set_corner_radius_all(7)
	sb.shadow_color = Color(0.015, 0.012, 0.018, 0.52)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 1)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var border_l: Color = accent_color
	border_l.a = clampf(accent_color.a, 0.72, 1.0)
	sb.border_color = border_l
	return sb


static func make_card_box(accent_color: Color = Color(0, 0, 0, 0)) -> StyleBox:
	if accent_color.a > 0.05:
		var sb := _bevel_box(Color(0.08, 0.075, 0.09, 0.86), Color(0.36, 0.30, 0.22, 0.72), 1, 6, 2)
		sb.border_width_left = 3
		sb.border_color = accent_color
		sb.content_margin_left = 10.0
		sb.content_margin_right = 9.0
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		return sb
	return _make_9p_or_flat("card_9p.png", 8.0, 8.0, COL_BG_CARD, COL_BORDER_WOOD, 1, 7, 2)


static func make_active_gold_btn_box() -> StyleBox:
	var sb: StyleBox = _make_9p_or_flat("btn_active_gold_9p.png", 8.0, 7.0, Color(0.58, 0.39, 0.14, 0.98), COL_BORDER_GOLD, 2, 6, 3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb


static func make_normal_btn_box() -> StyleBox:
	var sb: StyleBox = _make_9p_or_flat("btn_normal_9p.png", 8.0, 7.0, COL_BTN, COL_BORDER_WOOD, 2, 6, 2)
	sb.content_margin_left = 9.0
	sb.content_margin_right = 9.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	return sb


static func make_ghost_btn_box() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.075, 0.09, 0.56)
	sb.border_color = Color(0.84, 0.68, 0.36, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb


static func _make_9p_or_flat(
	filename: String,
	margin: float,
	pad: float,
	bg: Color,
	border: Color,
	bw: int,
	rad: int,
	sh: int
) -> StyleBox:
	var tex: Texture2D = get_ui_frame_tex(filename)
	if tex != null:
		var sbt := StyleBoxTexture.new()
		sbt.texture = tex
		sbt.texture_margin_left = margin
		sbt.texture_margin_top = margin
		sbt.texture_margin_right = margin
		sbt.texture_margin_bottom = margin
		sbt.content_margin_left = pad
		sbt.content_margin_right = pad
		sbt.content_margin_top = maxf(pad - 2.0, 4.0)
		sbt.content_margin_bottom = maxf(pad - 2.0, 4.0)
		return sbt
	var sb := _bevel_box(bg, border, bw, rad, sh)
	sb.set_content_margin_all(pad)
	return sb


static func _load_font(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Font


static func _bevel_box(bg: Color, border: Color, bw: int, rad: int, sh: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.shadow_color = Color(0.02, 0.015, 0.015, 0.56)
	sb.shadow_size = sh
	sb.shadow_offset = Vector2(0, 2) if sh > 0 else Vector2.ZERO
	return sb


static func make_bar_fill(col: Color) -> StyleBoxFlat:
	var sf := StyleBoxFlat.new()
	sf.bg_color = col
	sf.set_corner_radius_all(4)
	return sf


static func make_bar_bg() -> StyleBoxFlat:
	var sf := StyleBoxFlat.new()
	sf.bg_color = Color(0.04, 0.04, 0.055, 0.92)
	sf.border_color = Color(0.46, 0.36, 0.22, 0.72)
	sf.set_border_width_all(1)
	sf.set_corner_radius_all(4)
	return sf
