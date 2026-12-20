class_name PixelTheme
extends RefCounted

## Living Realms v15.2.0 — "Royal Cartographer's Atlas" Design System.
## Warm forged espresso-oak & walnut lacquer surfaces framed in antique brushed-gold
## 9-patch beveled textures (assets/ui/v14/), painted full-color fantasy mini icons,
## 10 weapon icons, ornate gold dividers, and Cinzel + Crimson Pro + Alagard typography.

const PATH_FONT_DISPLAY: String = "res://assets/fonts/display_bold.ttf"
const PATH_FONT_BODY: String = "res://assets/fonts/body_regular.ttf"
const PATH_FONT_BODY_BOLD: String = "res://assets/fonts/body_bold.ttf"
const PATH_FONT_COMBAT: String = "res://assets/fonts/pixel_combat.ttf"
const DIR_V14: String = "res://assets/ui/v14/"
const DIR_HUD_ICONS: String = "res://assets/ui/hud/"
const DIR_UI_FRAMES: String = "res://assets/ui_frames/"
const DIR_UI_LEGACY: String = "res://assets/ui/"

# Core Royal Cartographer palette (warm walnut-obsidian, brushed gold, vellum & enamel)
const COL_BG_DARK := Color(0.082, 0.059, 0.043, 0.95)
const COL_BG_PANEL := Color(0.118, 0.086, 0.063, 0.94)
const COL_BG_CARD := Color(0.098, 0.072, 0.054, 0.92)
const COL_GLASS := Color(0.118, 0.086, 0.063, 0.93)
const COL_GLASS_DEEP := Color(0.075, 0.055, 0.040, 0.94)
const COL_BORDER_GLASS := Color(0.816, 0.612, 0.243, 0.72)
const COL_BORDER_SUBTLE := Color(0.541, 0.400, 0.212, 0.55)
const COL_HIGHLIGHT_TOP := Color(0.973, 0.831, 0.478, 0.35)
const COL_HAIRLINE_GOLD := Color(0.816, 0.612, 0.243, 0.70)
const COL_BORDER_WOOD := Color(0.541, 0.400, 0.212, 0.78)
const COL_BORDER_GOLD := Color(0.973, 0.831, 0.478, 0.98)
const COL_SHADOW := Color(0.02, 0.01, 0.005, 0.52)

const COL_TEXT := Color(0.965, 0.925, 0.824, 1.0)       # Warm vellum white
const COL_TEXT_DARK := Color(0.125, 0.078, 0.031, 1.0)  # Dark espresso on gold CTAs
const COL_GOLD_TEXT := Color(1.0, 0.935, 0.720, 1.0)
const COL_MUTED := Color(0.710, 0.635, 0.525, 1.0)      # Warm sepia parchment muted

const COL_BTN := Color(0.20, 0.145, 0.10, 0.95)
const COL_BTN_HOVER := Color(0.29, 0.21, 0.14, 0.97)
const COL_BTN_PRESSED := Color(0.10, 0.07, 0.05, 0.98)
const COL_BTN_GOLD_BG := Color(0.38, 0.24, 0.10, 0.96)
const COL_BTN_GOLD_SOLID := Color(0.90, 0.69, 0.25, 1.0)

# Semantic enamel accents
const COL_GOLD := Color(0.973, 0.831, 0.478, 1.0)       # Antique bright gold
const COL_AMBER := Color(0.965, 0.698, 0.282, 1.0)
const COL_SKY := Color(0.525, 0.784, 0.980, 1.0)
const COL_EMERALD := Color(0.365, 0.840, 0.560, 1.0)
const COL_CRIMSON := Color(0.950, 0.376, 0.353, 1.0)

# Map logical icon names -> rich full-color painted v14 mini icons
const V14_ICON_MAP: Dictionary = {
	"milestone": "ic_crown.png",
	"crown": "ic_crown.png",
	"empire": "ic_empire.png",
	"lens_pol": "ic_empire.png",
	"shield": "ic_empire.png",
	"city": "ic_city.png",
	"pop": "ic_pop.png",
	"war": "ic_war.png",
	"lens_war": "ic_war.png",
	"sword": "ic_war.png",
	"gold": "ic_gold.png",
	"action": "ic_action.png",
	"camera": "ic_camera.png",
	"follow": "ic_camera.png",
	"realms": "ic_realms.png",
	"world_new": "ic_realms.png",
	"powers": "ic_powers.png",
	"menu": "ic_menu.png",
	"pause": "ic_pause.png",
	"enter": "ic_play.png",
	"continue": "ic_play.png",
	"speed1": "ic_play.png",
	"close": "ic_close.png",
	"save": "ic_save.png",
	"load": "ic_load.png",
	"chronicle": "ic_load.png",
	"update": "ic_update.png",
	"audio_on": "ic_audio_on.png",
	"audio_off": "ic_audio_off.png",
	"heart": "ic_heart.png",
	"hp": "ic_heart.png",
	"flame": "ic_flame.png",
	"chaos": "ic_chaos.png",
	"skull": "ic_skull.png",
	"season_spring": "ic_season_spring.png",
	"season_summer": "ic_season_summer.png",
	"season_autumn": "ic_season_autumn.png",
	"season_winter": "ic_season_winter.png",
	"weather_clear": "ic_weather_clear.png",
	"weather_rain": "ic_weather_rain.png",
	"weather_snow": "ic_weather_snow.png",
	"feast": "ic_feast.png",
	"recruit": "ic_recruit.png",
	"peace": "ic_peace.png",
	"bless": "ic_bless.png",
	"sky": "ic_sky.png",
	"trophy": "ic_trophy.png",
	"target": "ic_target.png",
	"food": "ic_food.png",
	"wood": "ic_wood.png",
	"stone": "ic_stone.png",
	"labels": "ic_eye.png",
	"borders": "ic_border.png",
	"daynight": "ic_sunmoon.png",
	"perf": "ic_gauge.png",
	"lens_bio": "ic_bio.png",
	"coliseum": "ic_trophy.png",
	"grasp": "ic_target.png",
	"search": "ic_eye.png",
	"relic": "ic_trophy.png",
	"weather_cloudy": "ic_sky.png",
	"weather_overcast": "ic_sky.png",
	"weather_drought": "ic_flame.png",
}

const FALLBACK_ICON_MAP: Dictionary = {
	"empire": "ic_shield.png",
	"realms": "ic_shield.png",
	"city": "ic_grid.png",
	"pop": "ic_pop.png",
	"war": "ic_sword.png",
	"action": "ic_sword.png",
	"powers": "ic_magic.png",
	"menu": "ic_gear.png",
	"pause": "ic_pause.png",
	"close": "ic_close.png",
	"heart": "ic_heart.png",
	"gold": "ic_gold.png",
}

static var _cached: Theme = null
static var _display_font: Font = null
static var _display_font_bold: Font = null
static var _body_font: Font = null
static var _body_font_semi: Font = null
static var _body_font_bold: Font = null
static var _combat_font: Font = null
static var _tex_cache: Dictionary = {}
static var _v14_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _hud_icon_cache: Dictionary = {}


static func get_display_font() -> Font:
	if _display_font != null:
		return _display_font
	var f: Font = _load_font(PATH_FONT_DISPLAY)
	if f != null:
		var fv := FontVariation.new()
		fv.base_font = f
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
		fv.spacing_glyph = 2
		_display_font_bold = fv
	else:
		_display_font_bold = get_display_font()
	return _display_font_bold


static func get_body_font() -> Font:
	if _body_font != null:
		return _body_font
	var f: Font = _load_font(PATH_FONT_BODY)
	if f != null:
		_body_font = f
	else:
		_body_font = ThemeDB.fallback_font
	return _body_font


static func get_body_font_semi() -> Font:
	if _body_font_semi != null:
		return _body_font_semi
	var f: Font = _load_font(PATH_FONT_BODY_BOLD)
	if f != null:
		_body_font_semi = f
	else:
		_body_font_semi = get_body_font()
	return _body_font_semi


static func get_body_font_bold() -> Font:
	if _body_font_bold != null:
		return _body_font_bold
	var f: Font = _load_font(PATH_FONT_BODY_BOLD)
	if f != null:
		_body_font_bold = f
	else:
		_body_font_bold = get_body_font_semi()
	return _body_font_bold


static func get_combat_font() -> Font:
	if _combat_font != null:
		return _combat_font
	var f: Font = _load_font(PATH_FONT_COMBAT)
	if f != null:
		_combat_font = f
	else:
		_combat_font = get_display_font_bold()
	return _combat_font


static func get_v14_tex(filename: String) -> Texture2D:
	if _v14_cache.has(filename):
		return _v14_cache[filename] as Texture2D
	var path: String = DIR_V14 + filename
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_v14_cache[filename] = tex
	return tex


static func get_weapon_icon(weapon_id: String) -> Texture2D:
	var key: String = weapon_id.strip_edges().to_lower()
	var tex: Texture2D = get_v14_tex("wpn_" + key + ".png")
	if tex != null:
		return tex
	return get_v14_tex("wpn_sword.png")


static func get_hud_icon(icon_name: String) -> Texture2D:
	var key: String = icon_name.strip_edges().to_lower()
	if key.begins_with("hud_"):
		key = key.substr(4)
	if key.ends_with(".png"):
		key = key.substr(0, key.length() - 4)
	if _hud_icon_cache.has(key):
		return _hud_icon_cache[key] as Texture2D

	# Prefer rich full-color painted v14 icons first!
	var tex: Texture2D = null
	if V14_ICON_MAP.has(key):
		tex = get_v14_tex(str(V14_ICON_MAP[key]))
	if tex == null:
		tex = get_v14_tex("ic_" + key + ".png")
	if tex == null:
		var path: String = DIR_HUD_ICONS + "hud_" + key + ".png"
		if ResourceLoader.exists(path):
			tex = load(path) as Texture2D
	if tex == null and FALLBACK_ICON_MAP.has(key):
		var fb_file: String = str(FALLBACK_ICON_MAP[key])
		var fb_path: String = DIR_UI_FRAMES + fb_file
		if ResourceLoader.exists(fb_path):
			tex = load(fb_path) as Texture2D
		elif ResourceLoader.exists(DIR_UI_LEGACY + fb_file):
			tex = load(DIR_UI_LEGACY + fb_file) as Texture2D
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


static func make_9p(
	filename: String,
	margin_px: float = 16.0,
	pad_x: float = 12.0,
	pad_y: float = 8.0,
	fallback_bg: Color = COL_BG_PANEL,
	fallback_border: Color = COL_BORDER_GLASS
) -> StyleBox:
	var tex: Texture2D = get_v14_tex(filename)
	if tex == null:
		return make_glass_panel(10, fallback_bg, fallback_border, 8, pad_x, pad_y)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin_px
	sb.texture_margin_right = margin_px
	sb.texture_margin_top = margin_px
	sb.texture_margin_bottom = margin_px
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func build_atlas_theme() -> Theme:
	if _cached != null:
		return _cached
	var t := Theme.new()
	var body_f: Font = get_body_font()
	var body_semi: Font = get_body_font_semi()
	t.default_font = body_f
	t.default_font_size = 13

	# Labels (crisp subtle dark outline + shadow for Crimson Pro on warm walnut oak)
	t.set_font("font", "Label", body_f)
	t.set_color("font_color", "Label", COL_TEXT)
	t.set_color("font_shadow_color", "Label", Color(0.02, 0.01, 0.005, 0.78))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_color("font_outline_color", "Label", Color(0.03, 0.02, 0.01, 0.62))
	t.set_constant("outline_size", "Label", 1)

	# Carved-oak & antique-gold 9-patch panels
	var panel_sb: StyleBox = make_9p("frame_panel_9p.png", 20.0, 12.0, 10.0)
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel_sb)

	# Forged bronze buttons
	var btn_n: StyleBox = make_9p("btn_brass_9p.png", 10.0, 10.0, 5.0, COL_BTN, COL_BORDER_SUBTLE)
	var btn_h: StyleBox = make_9p("btn_brass_hover_9p.png", 10.0, 10.0, 5.0, COL_BTN_HOVER, COL_BORDER_GLASS)
	var btn_p: StyleBox = make_9p("btn_pressed_9p.png", 10.0, 10.0, 5.0, COL_BTN_PRESSED, COL_BORDER_GOLD)
	var btn_d: StyleBoxFlat = make_flat_btn(Color(0.10, 0.075, 0.055, 0.55), Color(0.42, 0.32, 0.18, 0.35), 8, 10.0, 5.0)
	var btn_f: StyleBoxFlat = make_flat_btn(Color(0, 0, 0, 0), COL_BORDER_GOLD, 8, 10.0, 5.0)

	t.set_font("font", "Button", body_semi)
	t.set_stylebox("normal", "Button", btn_n)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", COL_TEXT)
	t.set_color("font_hover_color", "Button", COL_GOLD_TEXT)
	t.set_color("font_pressed_color", "Button", COL_GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.48, 0.40, 0.55))
	t.set_color("font_outline_color", "Button", Color(0.03, 0.02, 0.01, 0.52))
	t.set_constant("outline_size", "Button", 1)
	# Keep full-color painted icons crisp and untinted!
	t.set_color("icon_normal_color", "Button", Color.WHITE)
	t.set_color("icon_hover_color", "Button", Color(1.08, 1.04, 0.96, 1.0))
	t.set_color("icon_pressed_color", "Button", Color(0.92, 0.85, 0.72, 1.0))
	t.set_color("icon_disabled_color", "Button", Color(0.55, 0.50, 0.44, 0.45))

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

	# TabContainer (rich gilded tabs)
	var tab_p: StyleBox = make_9p("frame_subcard_9p.png", 10.0, 8.0, 8.0, COL_GLASS_DEEP, COL_BORDER_SUBTLE)
	var tab_s: StyleBox = make_9p("btn_tab_active_9p.png", 10.0, 12.0, 6.0, COL_BTN_GOLD_BG, COL_BORDER_GOLD)
	var tab_u: StyleBox = make_9p("btn_brass_9p.png", 10.0, 12.0, 6.0, COL_BTN, COL_BORDER_SUBTLE)
	t.set_font("font", "TabContainer", body_semi)
	t.set_stylebox("panel", "TabContainer", tab_p)
	t.set_stylebox("tab_selected", "TabContainer", tab_s)
	t.set_stylebox("tab_unselected", "TabContainer", tab_u)
	t.set_stylebox("tab_hovered", "TabContainer", btn_h)
	t.set_color("font_selected_color", "TabContainer", COL_GOLD_TEXT)
	t.set_color("font_unselected_color", "TabContainer", COL_MUTED)

	# ScrollBars (slim antique brass thumb, clearly visible on mobile)
	var sc_track := StyleBoxFlat.new()
	sc_track.bg_color = Color(0.05, 0.035, 0.025, 0.70)
	sc_track.set_corner_radius_all(3)
	sc_track.content_margin_left = 3.0
	sc_track.content_margin_right = 3.0
	sc_track.content_margin_top = 2.0
	sc_track.content_margin_bottom = 2.0
	var sc_grab := StyleBoxFlat.new()
	sc_grab.bg_color = Color(0.76, 0.57, 0.27, 0.88)
	sc_grab.border_color = Color(0.973, 0.831, 0.478, 0.45)
	sc_grab.set_border_width_all(1)
	sc_grab.set_corner_radius_all(3)
	var sc_grab_h := StyleBoxFlat.new()
	sc_grab_h.bg_color = COL_GOLD
	sc_grab_h.set_corner_radius_all(3)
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

	# LineEdit (oak/gold search bars in DiploDrawer & ChronicleDrawer)
	var le_n: StyleBox = make_9p("frame_subcard_9p.png", 9.0, 10.0, 6.0, COL_GLASS_DEEP, COL_BORDER_SUBTLE)
	var le_f: StyleBox = make_9p("btn_tab_active_9p.png", 9.0, 10.0, 6.0, COL_BTN_GOLD_BG, COL_BORDER_GOLD)
	t.set_font("font", "LineEdit", body_f)
	t.set_stylebox("normal", "LineEdit", le_n)
	t.set_stylebox("focus", "LineEdit", le_f)
	t.set_stylebox("read_only", "LineEdit", le_n)
	t.set_color("font_color", "LineEdit", COL_TEXT)
	t.set_color("font_placeholder_color", "LineEdit", COL_MUTED)
	t.set_color("caret_color", "LineEdit", COL_GOLD)
	t.set_color("selection_color", "LineEdit", Color(0.816, 0.612, 0.243, 0.35))

	_cached = t
	return t


static func make_glass_panel(
	radius: int = 10,
	bg: Color = COL_GLASS,
	border: Color = COL_BORDER_GLASS,
	shadow_size: int = 10,
	pad_x: float = 10.0,
	pad_y: float = 8.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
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
	radius: int = 8,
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


static func make_pill_box(_bg: Color = COL_GLASS, _border: Color = COL_BORDER_GLASS) -> StyleBox:
	return make_9p("frame_ribbon_9p.png", 14.0, 12.0, 6.0)


static func make_unified_bar_box(_border: Color = COL_BORDER_GLASS) -> StyleBox:
	return make_9p("frame_ribbon_9p.png", 14.0, 10.0, 6.0)


static func make_subcard_box() -> StyleBox:
	return make_9p("frame_subcard_9p.png", 10.0, 10.0, 7.0)


static func make_segment_btn_box(active: bool, _idx: int, _total: int) -> StyleBox:
	return make_9p("btn_royal_gold_9p.png" if active else "btn_brass_9p.png", 9.0, 6.0, 3.0)


static func make_event_card_box(accent_color: Color) -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.118, 0.088, 0.064, 0.92)
	sb.border_color = Color(0.68, 0.52, 0.26, 0.72)
	sb.border_width_left = 4
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	var bl: Color = accent_color
	bl.a = 0.96
	sb.border_color = bl
	sb.set_corner_radius_all(8)
	sb.shadow_color = COL_SHADOW
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


static func make_card_box(accent_color: Color = Color(0, 0, 0, 0)) -> StyleBox:
	if accent_color.a > 0.05:
		var sb := make_glass_panel(8, COL_BG_CARD, COL_BORDER_SUBTLE, 0, 10.0, 7.0)
		sb.border_width_left = 3
		sb.border_color = accent_color
		return sb
	return make_9p("frame_subcard_9p.png", 10.0, 10.0, 7.0)


static func make_active_gold_btn_box() -> StyleBox:
	return make_9p("btn_tab_active_9p.png", 10.0, 10.0, 6.0, COL_BTN_GOLD_BG, COL_BORDER_GOLD)


static func make_solid_gold_btn_box() -> StyleBox:
	return make_9p("btn_royal_gold_9p.png", 10.0, 14.0, 7.0, COL_BTN_GOLD_SOLID, COL_BORDER_GOLD)


static func make_normal_btn_box() -> StyleBox:
	return make_9p("btn_brass_9p.png", 10.0, 10.0, 6.0, COL_BTN, COL_BORDER_SUBTLE)


static func make_ghost_btn_box() -> StyleBox:
	return make_9p("btn_brass_9p.png", 10.0, 14.0, 8.0, Color(0.16, 0.115, 0.08, 0.88), COL_BORDER_GLASS)


static func make_bar_fill(col: Color) -> StyleBoxFlat:
	var sf := StyleBoxFlat.new()
	sf.bg_color = col
	sf.set_corner_radius_all(3)
	return sf


static func make_bar_bg() -> StyleBoxFlat:
	var sf := StyleBoxFlat.new()
	sf.bg_color = Color(0.05, 0.035, 0.025, 0.92)
	sf.border_color = Color(0.54, 0.40, 0.21, 0.55)
	sf.set_border_width_all(1)
	sf.set_corner_radius_all(3)
	return sf


static func apply_responsive_label(lbl: Label, max_w: float = -1.0, wrap: bool = false) -> void:
	if lbl == null:
		return
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.clip_text = false
		if max_w > 0.0:
			lbl.custom_maximum_size = Vector2(max_w, 0.0)
	else:
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.clip_text = true
		if max_w > 0.0:
			lbl.custom_maximum_size = Vector2(max_w, 0.0)


static func _load_font(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Font
