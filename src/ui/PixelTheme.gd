class_name PixelTheme
extends RefCounted

## Living Realms v16.1.0 — Unified Theme Facade & Icon/Font Registry.
## Delegates the single shared Theme and 9-slice StyleBoxes directly to UITheme.gd
## (assets/ui/v161_cinematic_ui.png) with the Royal Obsidian & Burnished Gold palette.
## Keeps all 4 curated static .ttf fonts referenced and crisp icon helpers intact.

const PATH_FONT_DISPLAY: String = "res://assets/fonts/display_bold.ttf"
const PATH_FONT_BODY: String = "res://assets/fonts/body_regular.ttf"
const PATH_FONT_BODY_BOLD: String = "res://assets/fonts/body_bold.ttf"
const PATH_FONT_COMBAT: String = "res://assets/fonts/pixel_combat.ttf"
const DIR_V14: String = "res://assets/ui/v14/"
const DIR_HUD_ICONS: String = "res://assets/ui/hud/"
const DIR_UI_FRAMES: String = "res://assets/ui_frames/"
const DIR_UI_LEGACY: String = "res://assets/ui/"
const V170_ICONS_PNG_PATH: String = "res://assets/ui/v170_icons_48.png"
const V170_ICONS_JSON_PATH: String = "res://assets/ui/v170_icons_48.json"

const V170_ICON_MAP: Dictionary = {
	"milestone": "crown",
	"crown": "crown",
	"empire": "shield",
	"lens_pol": "map",
	"shield": "shield",
	"city": "build",
	"pop": "pop",
	"war": "spark_war",
	"lens_war": "spark_war",
	"sword": "sword",
	"gold": "gold",
	"action": "spark_war",
	"camera": "map",
	"follow": "map",
	"realms": "map",
	"world_new": "map",
	"powers": "lightning",
	"menu": "gear",
	"pause": "pause",
	"enter": "play",
	"continue": "play",
	"speed1": "play",
	"fast_forward": "fast_forward",
	"close": "close",
	"save": "book",
	"load": "scroll",
	"chronicle": "book",
	"update": "update",
	"audio_on": "audio",
	"audio_off": "audio",
	"heart": "heart",
	"hp": "heart",
	"flame": "erupt",
	"chaos": "quake",
	"shake": "quake",
	"skull": "skull",
	"feast": "festival",
	"recruit": "spawn_champion",
	"peace": "shield",
	"bless": "star",
	"trophy": "coliseum",
	"target": "grasp",
	"labels": "star",
	"borders": "map",
	"daynight": "golden_age",
	"perf": "gear",
	"lens_bio": "bloom",
	"coliseum": "coliseum",
	"grasp": "grasp",
	"search": "scroll",
	"relic": "gem",
	"beast": "apex_raid",
	"dagger": "daggers",
	"lock": "lock",
	"key": "key",
	"gem": "gem",
	"boots": "boots",
	"armor": "armor",
	"bow": "bow",
	"staff": "staff",
	"axe": "axe",
	"potion": "potion",
	"trap": "trap",
	"weather_rain": "storm",
	"weather_drought": "golden_age",
}

# Core Royal Obsidian & Burnished Gold Palette (harmonized with splash_bg & coliseum)
const COL_BG_DARK := Color(0.082, 0.071, 0.063, 0.95)       # #151210 Obsidian
const COL_BG_PANEL := Color(0.098, 0.082, 0.071, 0.95)
const COL_BG_CARD := Color(0.110, 0.090, 0.078, 0.94)
const COL_GLASS := Color(0.082, 0.071, 0.063, 0.86)
const COL_GLASS_DEEP := Color(0.055, 0.045, 0.038, 0.92)
const COL_BORDER_GLASS := Color(0.784, 0.608, 0.294, 0.90)  # #C89B4B Burnished Brass
const COL_BORDER_SUBTLE := Color(0.478, 0.384, 0.251, 0.72) # #7A6240 Antique Bronze
const COL_HIGHLIGHT_TOP := Color(0.902, 0.745, 0.416, 0.44)
const COL_HAIRLINE_GOLD := Color(0.784, 0.608, 0.294, 0.82)
const COL_BORDER_WOOD := Color(0.478, 0.384, 0.251, 0.84)
const COL_BORDER_GOLD := Color(0.902, 0.745, 0.416, 0.98)   # #E6BE6A Specular Gold
const COL_SHADOW := Color(0.02, 0.015, 0.01, 0.62)

const COL_TEXT := Color(0.957, 0.925, 0.878, 1.0)           # #F4ECE0 Parchment
const COL_TEXT_DARK := Color(0.078, 0.063, 0.043, 1.0)      # #14100B Dark Ink
const COL_GOLD_TEXT := Color(0.957, 0.925, 0.878, 1.0)      # #F4ECE0 Parchment
const COL_MUTED := Color(0.722, 0.663, 0.580, 1.0)          # #B8A994 Muted Sand

const COL_BTN := Color(0.141, 0.122, 0.106, 0.96)           # #241F1B Dark Bronze
const COL_BTN_HOVER := Color(0.240, 0.200, 0.160, 0.98)
const COL_BTN_PRESSED := Color(0.095, 0.080, 0.068, 0.98)
const COL_BTN_GOLD_BG := Color(0.320, 0.240, 0.140, 0.96)
const COL_BTN_GOLD_SOLID := Color(0.902, 0.745, 0.416, 1.0) # #E6BE6A

# Semantic enamel accents (crisp royal medieval tones)
const COL_GOLD := Color(0.902, 0.745, 0.416, 1.0)           # #E6BE6A Specular Gold
const COL_AMBER := Color(0.920, 0.690, 0.310, 1.0)
const COL_SKY := Color(0.329, 0.659, 0.800, 1.0)            # #54A8CC Arcane Sky
const COL_EMERALD := Color(0.247, 0.651, 0.392, 1.0)        # #3FA664 Emerald
const COL_CRIMSON := Color(0.780, 0.240, 0.235, 1.0)        # Alert highlight (brighter than button bg #8E2728)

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
	"beast": "ic_beast.png",
	"dagger": "ic_dagger.png",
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
static var _v170_icons_loaded: bool = false
static var _v170_icons_tex: Texture2D = null
static var _v170_icons_cache: Dictionary = {}


static func _get_v170_icon(key: String) -> Texture2D:
	if not _v170_icons_loaded:
		_v170_icons_loaded = true
		if ResourceLoader.exists(V170_ICONS_PNG_PATH) and FileAccess.file_exists(V170_ICONS_JSON_PATH):
			_v170_icons_tex = load(V170_ICONS_PNG_PATH) as Texture2D
			var f: FileAccess = FileAccess.open(V170_ICONS_JSON_PATH, FileAccess.READ)
			if f != null and _v170_icons_tex != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if parsed is Dictionary:
					var ents: Dictionary = (parsed as Dictionary).get("entries", {}) as Dictionary
					for ek_v in ents.keys():
						var ek: String = str(ek_v)
						var ed: Dictionary = ents[ek_v] as Dictionary
						var at := AtlasTexture.new()
						at.atlas = _v170_icons_tex
						at.region = Rect2(float(ed["x"]), float(ed["y"]), float(ed["w"]), float(ed["h"]))
						at.filter_clip = true
						_v170_icons_cache[ek] = at
	return _v170_icons_cache.get(key, null) as Texture2D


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
	if V170_ICON_MAP.has(key):
		tex = _get_v170_icon(str(V170_ICON_MAP[key]))
	if tex == null:
		tex = _get_v170_icon(key)
	if tex == null and V14_ICON_MAP.has(key):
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
	_radius: int = 8,
	bg: Color = COL_GLASS,
	border: Color = COL_BORDER_GLASS,
	_shadow_size: int = 8,
	pad_x: float = 10.0,
	pad_y: float = 8.0
) -> StyleBox:
	# Always route to textured v164_royal_ui.png slices (zero flat solid-color panels!)
	if bg.r > bg.g * 1.6 and bg.r > 0.16:
		return UITheme.make_slice_box("btn_crimson_normal", pad_x, pad_y)
	if border.r > 0.80 and border.g > 0.65 and border.b < 0.48:
		return UITheme.make_bezel_gold(pad_x, pad_y)
	if bg.a < 0.82:
		return UITheme.make_hud_glass(pad_x, pad_y)
	var tint: Color = Color.WHITE.lerp(border, 0.16)
	tint.a = 1.0
	return UITheme.make_slice_box("inset_card", pad_x, pad_y, tint)


static func make_flat_btn(
	bg: Color,
	_border: Color,
	_radius: int = 6,
	pad_x: float = 10.0,
	pad_y: float = 6.0
) -> StyleBox:
	if bg.r > bg.g * 1.6 and bg.r > 0.18:
		return UITheme.make_destructive_btn(pad_x, pad_y)
	if bg.r > 0.55 and bg.g > 0.45 and bg.b < 0.35:
		return UITheme.make_primary_btn(pad_x, pad_y)
	return UITheme.make_secondary_btn(pad_x, pad_y)


static func make_pill_box(_bg: Color = COL_GLASS, _border: Color = COL_BORDER_GLASS) -> StyleBox:
	return UITheme.make_hud_glass(10.0, 4.0)


static func make_unified_bar_box(_border: Color = COL_BORDER_GLASS) -> StyleBox:
	return UITheme.make_hud_glass(10.0, 4.0)


static func make_subcard_box() -> StyleBox:
	return UITheme.make_card_box(10.0)


static func make_segment_btn_box(active: bool, _idx: int, _total: int) -> StyleBox:
	return UITheme.make_primary_btn(6.0, 3.0) if active else UITheme.make_secondary_btn(6.0, 3.0)


static func make_event_card_box(accent_color: Color) -> StyleBox:
	return UITheme.make_accent_card(accent_color, 10.0, 6.0)


static func make_card_box(accent_color: Color = Color(0, 0, 0, 0)) -> StyleBox:
	if accent_color.a > 0.05:
		return UITheme.make_accent_card(accent_color, 10.0, 7.0)
	return UITheme.make_card_box(10.0)


static func make_active_gold_btn_box() -> StyleBox:
	return UITheme.make_slice_box("inset_card_selected", 10.0, 5.0)


static func make_solid_gold_btn_box() -> StyleBox:
	return UITheme.make_primary_btn(14.0, 6.0)


static func make_normal_btn_box() -> StyleBox:
	return UITheme.make_secondary_btn(10.0, 6.0)


static func make_ghost_btn_box() -> StyleBox:
	return UITheme.make_secondary_btn(12.0, 6.0)


static func make_bar_fill(col: Color) -> StyleBox:
	return UITheme.make_bar_fill(col)


static func make_bar_bg() -> StyleBox:
	return UITheme.make_bar_casing()


static func apply_responsive_label(lbl: Label, max_w: float = -1.0, wrap: bool = false) -> void:
	if lbl == null:
		return
	if wrap:
		lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.clip_text = false
		if max_w > 0.0:
			lbl.custom_maximum_size = Vector2(max_w, -1.0)
	else:
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.clip_text = true
		if max_w > 0.0:
			lbl.custom_maximum_size = Vector2(max_w, -1.0)


static func _load_font(path: String) -> Font:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Font
