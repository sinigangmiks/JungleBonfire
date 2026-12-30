class_name PixelTheme
extends RefCounted

## Living Realms v15.8.0 — Unified Theme Facade & Icon/Font Registry.
## Delegates the single shared Theme and 9-slice StyleBoxes directly to UITheme.gd
## (assets/ui/v158_medieval_ui.png) with the splash_bg.png obsidian/brass palette.
## Keeps all 4 curated static .ttf fonts referenced and crisp icon helpers intact.

const PATH_FONT_DISPLAY: String = "res://assets/fonts/display_bold.ttf"
const PATH_FONT_BODY: String = "res://assets/fonts/body_regular.ttf"
const PATH_FONT_BODY_BOLD: String = "res://assets/fonts/body_bold.ttf"
const PATH_FONT_COMBAT: String = "res://assets/fonts/pixel_combat.ttf"
const DIR_V14: String = "res://assets/ui/v14/"
const DIR_HUD_ICONS: String = "res://assets/ui/hud/"
const DIR_UI_FRAMES: String = "res://assets/ui_frames/"
const DIR_UI_LEGACY: String = "res://assets/ui/"

# Core Obsidian & Warm-Brass Palette (aligned to splash_bg.png)
const COL_BG_DARK := Color(0.094, 0.110, 0.067, 0.96)       # #181C11 Obsidian
const COL_BG_PANEL := Color(0.115, 0.128, 0.082, 0.95)
const COL_BG_CARD := Color(0.145, 0.149, 0.098, 0.94)
const COL_GLASS := Color(0.094, 0.110, 0.067, 0.93)
const COL_GLASS_DEEP := Color(0.078, 0.090, 0.055, 0.95)
const COL_BORDER_GLASS := Color(0.690, 0.557, 0.384, 0.88)  # #B08E62 Warm Brass
const COL_BORDER_SUBTLE := Color(0.443, 0.427, 0.325, 0.72) # #716D53 Warm Stone
const COL_HIGHLIGHT_TOP := Color(0.776, 0.643, 0.463, 0.38)
const COL_HAIRLINE_GOLD := Color(0.690, 0.557, 0.384, 0.76)
const COL_BORDER_WOOD := Color(0.443, 0.427, 0.325, 0.82)
const COL_BORDER_GOLD := Color(0.776, 0.643, 0.463, 0.98)   # #C6A476 Lantern Gold
const COL_SHADOW := Color(0.03, 0.03, 0.02, 0.56)

const COL_TEXT := Color(0.937, 0.902, 0.816, 1.0)           # #EFE6D0 Parchment
const COL_TEXT_DARK := Color(0.098, 0.082, 0.055, 1.0)      # #19150E Dark Ink
const COL_GOLD_TEXT := Color(0.937, 0.902, 0.816, 1.0)      # #EFE6D0 Parchment
const COL_MUTED := Color(0.725, 0.675, 0.569, 1.0)          # #B9AC91 Muted Sand

const COL_BTN := Color(0.247, 0.231, 0.153, 0.96)           # #3F3B27 Dark Stone
const COL_BTN_HOVER := Color(0.350, 0.330, 0.235, 0.98)
const COL_BTN_PRESSED := Color(0.145, 0.135, 0.090, 0.98)
const COL_BTN_GOLD_BG := Color(0.360, 0.290, 0.180, 0.96)
const COL_BTN_GOLD_SOLID := Color(0.776, 0.643, 0.463, 1.0) # #C6A476

# Semantic enamel accents (harmonized muted medieval tones)
const COL_GOLD := Color(0.776, 0.643, 0.463, 1.0)           # #C6A476 Lantern Gold
const COL_AMBER := Color(0.840, 0.625, 0.330, 1.0)
const COL_SKY := Color(0.505, 0.720, 0.860, 1.0)
const COL_EMERALD := Color(0.390, 0.725, 0.490, 1.0)
const COL_CRIMSON := Color(0.760, 0.300, 0.270, 1.0)        # Alert highlight (brighter than button bg #7E2C28)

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
	"shake": "ic_chaos.png",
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
	"shake": "pwr_quake.png",
}

const V158_SLICE_MAP: Dictionary = {
	"frame_panel_9p.png": "modal_frame",
	"frame_subcard_9p.png": "inset_card",
	"frame_ribbon_9p.png": "hud_strip",
	"btn_brass_9p.png": "btn_stone_normal",
	"btn_brass_hover_9p.png": "btn_stone_hover",
	"btn_pressed_9p.png": "btn_stone_pressed",
	"btn_royal_gold_9p.png": "btn_gold_normal",
	"btn_tab_active_9p.png": "tab_active",
	"event_scroll_9p.png": "inset_card",
}

static var _lore_font: Font = null
static var _lore_font_bold: Font = null
static var _tex_cache: Dictionary = {}
static var _v14_cache: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _hud_icon_cache: Dictionary = {}


static func get_display_font() -> Font:
	return UITheme.get_display_font()


static func get_display_font_bold() -> Font:
	return UITheme.get_display_font_bold()


# Clean sans-serif UI font across all buttons, labels, settings, stats, and tabs.
static func get_body_font() -> Font:
	return UITheme.get_ui_font()


static func get_body_font_semi() -> Font:
	return UITheme.get_ui_font_bold()


static func get_body_font_bold() -> Font:
	return UITheme.get_ui_font_bold()


# Optional serif chronicler font (keeps body_regular.ttf / body_bold.ttf wired for lore/audit).
static func get_lore_font() -> Font:
	if _lore_font != null:
		return _lore_font
	var f: Font = _load_font(PATH_FONT_BODY)
	_lore_font = f if f != null else UITheme.get_ui_font()
	return _lore_font


static func get_lore_font_bold() -> Font:
	if _lore_font_bold != null:
		return _lore_font_bold
	var f: Font = _load_font(PATH_FONT_BODY_BOLD)
	_lore_font_bold = f if f != null else get_lore_font()
	return _lore_font_bold


static func get_combat_font() -> Font:
	return UITheme.get_combat_font()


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
	if V158_SLICE_MAP.has(filename):
		var sk: String = str(V158_SLICE_MAP[filename])
		if UITheme.has_slice(sk):
			return UITheme.make_slice_box(sk, pad_x, pad_y)
	var tex: Texture2D = get_v14_tex(filename)
	if tex == null:
		return make_glass_panel(8, fallback_bg, fallback_border, 6, pad_x, pad_y)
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
	# Single unified Theme pipeline — always returns the exact same cached Theme as UITheme!
	return UITheme.build_shared_theme()


static func make_glass_panel(
	radius: int = 8,
	bg: Color = COL_GLASS,
	border: Color = COL_BORDER_GLASS,
	shadow_size: int = 8,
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
	radius: int = 6,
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
	return UITheme.make_hud_strip(10.0, 4.0)


static func make_unified_bar_box(_border: Color = COL_BORDER_GLASS) -> StyleBox:
	return UITheme.make_hud_strip(10.0, 4.0)


static func make_subcard_box() -> StyleBox:
	return UITheme.make_card_box(10.0)


static func make_segment_btn_box(active: bool, _idx: int, _total: int) -> StyleBox:
	return UITheme.make_primary_btn(6.0, 3.0) if active else UITheme.make_secondary_btn(6.0, 3.0)


static func make_event_card_box(accent_color: Color) -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.125, 0.133, 0.086, 0.94)
	sb.border_width_left = 4
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	var bl: Color = accent_color
	bl.a = 0.96
	sb.border_color = bl
	sb.set_corner_radius_all(6)
	sb.shadow_color = COL_SHADOW
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


static func make_card_box(accent_color: Color = Color(0, 0, 0, 0)) -> StyleBox:
	if accent_color.a > 0.05:
		var sb := make_glass_panel(6, COL_BG_CARD, COL_BORDER_SUBTLE, 0, 10.0, 7.0)
		sb.border_width_left = 3
		sb.border_color = accent_color
		return sb
	return UITheme.make_card_box(10.0)


static func make_active_gold_btn_box() -> StyleBox:
	return UITheme.make_active_tab(10.0, 6.0)


static func make_solid_gold_btn_box() -> StyleBox:
	return UITheme.make_primary_btn(14.0, 6.0)


static func make_normal_btn_box() -> StyleBox:
	return UITheme.make_secondary_btn(10.0, 6.0)


static func make_ghost_btn_box() -> StyleBox:
	return UITheme.make_secondary_btn(12.0, 6.0)


static func make_bar_fill(col: Color) -> StyleBoxFlat:
	var sf := StyleBoxFlat.new()
	sf.bg_color = col
	sf.set_corner_radius_all(2)
	return sf


static func make_bar_bg() -> StyleBox:
	return UITheme.make_bar_casing()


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
