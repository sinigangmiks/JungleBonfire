class_name PixelTheme
extends RefCounted

## Living Realms v13.0.0 — "Aetherial Glass" Design System.
## Flat translucent glass StyleBoxFlat surfaces (no 9-patch textures), 1px white/10% borders,
## soft drop shadows, #E8B84A gold accents, semantic tints, Inter + Cinzel typography,
## and cached LINEAR HUD icon lookup with graceful fallback.

const PATH_FONT_DISPLAY: String = "res://assets/fonts/Cinzel-Variable.ttf"
const PATH_FONT_BODY: String = "res://assets/fonts/Inter-Variable.ttf"
const DIR_HUD_ICONS: String = "res://assets/ui/hud/"
const DIR_UI_FRAMES: String = "res://assets/ui_frames/"
const DIR_UI_LEGACY: String = "res://assets/ui/"

# Core Aetherial Glass tokens
const COL_BG_DARK := Color(0.042, 0.048, 0.064, 0.92)
const COL_BG_PANEL := Color(0.055, 0.062, 0.080, 0.82)
const COL_BG_CARD := Color(0.086, 0.102, 0.133, 0.86)
const COL_GLASS := Color(0.055, 0.062, 0.080, 0.80)
const COL_GLASS_DEEP := Color(0.035, 0.043, 0.058, 0.88)
const COL_BORDER_GLASS := Color(1.0, 1.0, 1.0, 0.11)
const COL_BORDER_SUBTLE := Color(1.0, 1.0, 1.0, 0.07)
const COL_HIGHLIGHT_TOP := Color(1.0, 1.0, 1.0, 0.16)
const COL_HAIRLINE_GOLD := Color(0.910, 0.722, 0.290, 0.48)
const COL_BORDER_WOOD := Color(1.0, 1.0, 1.0, 0.12)
const COL_BORDER_GOLD := Color(0.910, 0.722, 0.290, 0.95)
const COL_SHADOW := Color(0.0, 0.0, 0.0, 0.38)

const COL_TEXT := Color(0.949, 0.957, 0.973, 1.0)
const COL_TEXT_DARK := Color(0.078, 0.063, 0.040, 1.0)
const COL_GOLD_TEXT := Color(1.0, 0.960, 0.840, 1.0)
const COL_MUTED := Color(0.651, 0.682, 0.737, 1.0)

const COL_BTN := Color(1.0, 1.0, 1.0, 0.055)
const COL_BTN_HOVER := Color(1.0, 1.0, 1.0, 0.105)
const COL_BTN_PRESSED := Color(1.0, 1.0, 1.0, 0.035)
const COL_BTN_GOLD_BG := Color(0.910, 0.722, 0.290, 0.22)
const COL_BTN_GOLD_SOLID := Color(0.910, 0.722, 0.290, 1.0)

# Semantic accents
const COL_GOLD := Color(0.910, 0.722, 0.290, 1.0)     # #E8B84A
const COL_AMBER := Color(0.961, 0.698, 0.282, 1.0)    # #F5B248
const COL_SKY := Color(0.408, 0.776, 0.980, 1.0)      # #68C6FA
const COL_EMERALD := Color(0.290, 0.831, 0.573, 1.0)  # #4AD492
const COL_CRIMSON := Color(0.949, 0.361, 0.361, 1.0)  # #F25C5C

const FALLBACK_ICON_MAP: Dictionary = {
	"empire": "ic_shield.png",
	"realms": "ic_shield.png",
	"shield": "ic_shield.png",
	"city": "ic_grid.png",
	"pop": "ic_pop.png",
	"war": "ic_sword.png",
	"sword": "ic_sword.png",
	"action": "ic_sword.png",
	"camera": "ic_grid.png",
	"powers": "ic_magic.png",
	"menu": "ic_gear.png",
	"pause": "ic_pause.png",
	"speed1": "ic_play.png",
	"close": "ic_close.png",
	"heart": "ic_heart.png",
	"bless": "ic_star.png",
	"chaos": "ic_skull.png",
	"milestone": "ic_trophy.png",
	"gold": "ic_gold.png",
	"audio_on": "ic_audio.png",
	"audio_off": "ic_audio.png",
	"continue": "ic_play.png",
	"enter": "ic_play.png",
	"chronicle": "ic_chat.png",
	"chat": "ic_chat.png",
	"flame": "ic_star.png",
	"skull": "ic_skull.png",
	"crown": "ic_trophy.png",
	"gem": "ic_gem.png",
	"food": "ic_leaf.png",
	"lock": "ic_lock.png",
}

static var _cached: Theme = null
static var _display_font: Font = null
static var _display_font_bold: Font = null
static var _body_font: Font = null
static var _body_font_semi: Font = null
static var _tex_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _hud_icon_cache: Dictionary = {}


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


## Loads a supersampled white line-icon from res://assets/ui/hud/hud_<name>.png
## with caching and graceful fallback to legacy assets/ui_frames or assets/ui.
static func get_hud_icon(icon_name: String) -> Texture2D:
	var key: String = icon_name.strip_edges().to_lower()
	if key.begins_with("hud_"):
		key = key.substr(4)
	if key.ends_with(".png"):
		key = key.substr(0, key.length() - 4)
	if _hud_icon_cache.has(key):
		return _hud_icon_cache[key] as Texture2D

	var path: String = DIR_HUD_ICONS + "hud_" + key + ".png"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FALLBACK_ICON_MAP.has(key):
		var fb_file: String = str(FALLBACK_ICON_MAP[key])
		var fb_path: String = DIR_UI_FRAMES + fb_file
		if ResourceLoader.exists(fb_path):
			tex = load(fb_path) as Texture2D
		elif ResourceLoader.exists(DIR_UI_LEGACY + fb_file):
			tex = load(DIR_UI_LEGACY + fb_file) as Texture2D
	if tex == null:
		var leg_path: String = DIR_UI_LEGACY + "ic_" + key + ".png"
		if ResourceLoader.exists(leg_path):
			tex = load(leg_path) as Texture2D
	_hud_icon_cache[key] = tex
	return tex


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
	var hud_tex: Texture2D = get_hud_icon(icon_name)
	if hud_tex != null:
		return hud_tex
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
	t.set_color("font_shadow_color", "Label", Color(0.0, 0.0, 0.0, 0.35))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 1)

	# Flat Aetherial Glass Panels
	var panel_sb: StyleBoxFlat = make_glass_panel(14, COL_BG_PANEL, COL_BORDER_GLASS, 10, 12.0, 10.0)
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel_sb)

	# Flat Glass Buttons
	var btn_n: StyleBoxFlat = make_flat_btn(COL_BTN, COL_BORDER_GLASS, 9, 10.0, 6.0)
	var btn_h: StyleBoxFlat = make_flat_btn(COL_BTN_HOVER, Color(1.0, 1.0, 1.0, 0.20), 9, 10.0, 6.0)
	var btn_p: StyleBoxFlat = make_flat_btn(COL_BTN_PRESSED, COL_BORDER_GOLD, 9, 10.0, 6.0)
	var btn_d: StyleBoxFlat = make_flat_btn(Color(1.0, 1.0, 1.0, 0.025), Color(1.0, 1.0, 1.0, 0.06), 9, 10.0, 6.0)
	var btn_f: StyleBoxFlat = make_flat_btn(Color(0, 0, 0, 0), COL_BORDER_GOLD, 9, 10.0, 6.0)

	t.set_font("font", "Button", body_semi)
	t.set_stylebox("normal", "Button", btn_n)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", COL_GOLD_TEXT)
	t.set_color("font_pressed_color", "Button", COL_GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.58, 0.64, 0.55))
	t.set_color("icon_normal_color", "Button", COL_TEXT)
	t.set_color("icon_hover_color", "Button", COL_GOLD_TEXT)
	t.set_color("icon_pressed_color", "Button", COL_GOLD)
	t.set_color("icon_disabled_color", "Button", Color(0.55, 0.58, 0.64, 0.45))

	# OptionButton & PopupMenu
	t.set_stylebox("normal", "OptionButton", btn_n)
	t.set_stylebox("hover", "OptionButton", btn_h)
	t.set_stylebox("pressed", "OptionButton", btn_p)
	t.set_stylebox("disabled", "OptionButton", btn_d)
	t.set_stylebox("focus", "OptionButton", btn_f)
	t.set_stylebox("panel", "PopupMenu", panel_sb)
	t.set_stylebox("hover", "PopupMenu", btn_h)
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", COL_GOLD_TEXT)

	# TabContainer (clean segmented glass tabs)
	var tab_p: StyleBoxFlat = make_glass_panel(12, COL_GLASS_DEEP, COL_BORDER_SUBTLE, 0, 8.0, 8.0)
	var tab_s: StyleBoxFlat = make_flat_btn(COL_BTN_GOLD_BG, COL_BORDER_GOLD, 8, 12.0, 6.0)
	var tab_u: StyleBoxFlat = make_flat_btn(Color(1.0, 1.0, 1.0, 0.04), COL_BORDER_SUBTLE, 8, 12.0, 6.0)
	t.set_font("font", "TabContainer", body_semi)
	t.set_stylebox("panel", "TabContainer", tab_p)
	t.set_stylebox("tab_selected", "TabContainer", tab_s)
	t.set_stylebox("tab_unselected", "TabContainer", tab_u)
	t.set_stylebox("tab_hovered", "TabContainer", btn_h)
	t.set_color("font_selected_color", "TabContainer", COL_GOLD_TEXT)
	t.set_color("font_unselected_color", "TabContainer", COL_MUTED)

	# ScrollBars (minimal translucent pills)
	var sc_track := StyleBoxFlat.new()
	sc_track.bg_color = Color(1.0, 1.0, 1.0, 0.04)
	sc_track.set_corner_radius_all(4)
	var sc_grab := StyleBoxFlat.new()
	sc_grab.bg_color = Color(1.0, 1.0, 1.0, 0.22)
	sc_grab.set_corner_radius_all(4)
	var sc_grab_h := StyleBoxFlat.new()
	sc_grab_h.bg_color = COL_GOLD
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
	t.set_stylebox("background", "ProgressBar", make_bar_bg())
	t.set_stylebox("fill", "ProgressBar", make_bar_fill(COL_GOLD))

	_cached = t
	return t


static func make_glass_panel(
	radius: int = 12,
	bg: Color = COL_GLASS,
	border: Color = COL_BORDER_GLASS,
	shadow_size: int = 10,
	pad_x: float = 10.0,
	pad_y: float = 8.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(radius)
	if shadow_size > 0:
		sb.shadow_color = COL_SHADOW
		sb.shadow_size = shadow_size
		sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func make_flat_btn(
	bg: Color,
	border: Color,
	radius: int = 9,
	pad_x: float = 10.0,
	pad_y: float = 6.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func make_pill_box(bg: Color = COL_GLASS, border: Color = COL_BORDER_GLASS) -> StyleBoxFlat:
	var sb := make_glass_panel(16, bg, border, 8, 12.0, 6.0)
	return sb


static func make_unified_bar_box(border: Color = COL_BORDER_GLASS) -> StyleBoxFlat:
	return make_glass_panel(13, COL_GLASS, border, 10, 8.0, 5.0)


static func make_subcard_box() -> StyleBoxFlat:
	return make_glass_panel(10, COL_GLASS_DEEP, COL_BORDER_SUBTLE, 0, 10.0, 8.0)


static func make_segment_btn_box(active: bool, idx: int, total: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_BTN_GOLD_BG if active else Color(0.0, 0.0, 0.0, 0.0)
	sb.border_color = COL_BORDER_GOLD if active else Color(0.0, 0.0, 0.0, 0.0)
	sb.set_border_width_all(1 if active else 0)
	var r: int = 8
	sb.corner_radius_top_left = r if active or idx == 0 else 4
	sb.corner_radius_bottom_left = r if active or idx == 0 else 4
	sb.corner_radius_top_right = r if active or idx == total - 1 else 4
	sb.corner_radius_bottom_right = r if active or idx == total - 1 else 4
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


static func make_event_card_box(accent_color: Color) -> StyleBoxFlat:
	var sb := make_glass_panel(10, Color(0.055, 0.062, 0.080, 0.84), COL_BORDER_SUBTLE, 6, 10.0, 7.0)
	sb.border_width_left = 3
	var border_l: Color = accent_color
	border_l.a = clampf(accent_color.a, 0.82, 1.0)
	sb.border_color = border_l
	return sb


static func make_card_box(accent_color: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	if accent_color.a > 0.05:
		var sb := make_glass_panel(10, COL_BG_CARD, COL_BORDER_SUBTLE, 0, 10.0, 7.0)
		sb.border_width_left = 3
		sb.border_color = accent_color
		return sb
	return make_glass_panel(10, COL_BG_CARD, COL_BORDER_SUBTLE, 0, 10.0, 7.0)


static func make_active_gold_btn_box() -> StyleBoxFlat:
	var sb := make_flat_btn(COL_BTN_GOLD_BG, COL_BORDER_GOLD, 9, 10.0, 6.0)
	sb.shadow_color = Color(0.910, 0.722, 0.290, 0.22)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2.ZERO
	return sb


static func make_solid_gold_btn_box() -> StyleBoxFlat:
	var sb := make_flat_btn(COL_BTN_GOLD_SOLID, COL_BORDER_GOLD, 11, 16.0, 8.0)
	sb.shadow_color = Color(0.910, 0.722, 0.290, 0.30)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 2)
	return sb


static func make_normal_btn_box() -> StyleBoxFlat:
	return make_flat_btn(COL_BTN, COL_BORDER_GLASS, 9, 10.0, 6.0)


static func make_ghost_btn_box() -> StyleBoxFlat:
	return make_flat_btn(Color(1.0, 1.0, 1.0, 0.06), Color(1.0, 1.0, 1.0, 0.16), 10, 14.0, 8.0)


static func make_bar_fill(col: Color) -> StyleBoxFlat:
	var sf := StyleBoxFlat.new()
	sf.bg_color = col
	sf.set_corner_radius_all(4)
	return sf


static func make_bar_bg() -> StyleBoxFlat:
	var sf := StyleBoxFlat.new()
	sf.bg_color = Color(1.0, 1.0, 1.0, 0.11)
	sf.set_corner_radius_all(4)
	return sf


static func _load_font(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Font
