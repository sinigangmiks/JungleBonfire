class_name UITheme
extends RefCounted

## Living Realms v16.4.0 — Unified Royal Obsidian & Burnished Gold Theme.
## Single cached Theme shared by UITheme.build_shared_theme() and PixelTheme.build_atlas_theme()
## backed by assets/ui/v164_royal_ui.png (45 textured 9-slice/3-slice assets: frames, cards,
## portrait bezels, god slots, scrollbars, metallic bar casings & shaded enamel fills).

const ATLAS_PNG_PATH: String = "res://assets/ui/v164_royal_ui.png"
const ATLAS_JSON_PATH: String = "res://assets/ui/v164_royal_ui.json"
const PATH_FONT_DISPLAY: String = "res://assets/fonts/display_bold.ttf"
const PATH_FONT_COMBAT: String = "res://assets/fonts/pixel_combat.ttf"

# ------------------------------------------------------------------------------
# Calibrated Typography Scale (1280x720 logical landscape baseline)
# ------------------------------------------------------------------------------
const FONT_BADGE: int = 14
const FONT_BODY: int = 16
const FONT_BUTTON: int = 17
const FONT_SECTION: int = 20
const FONT_TITLE: int = 26
const FONT_DISPLAY: int = 32

# Minimum floors enforced by automated smoke tests
const MIN_BODY_FONT: int = 14
const MIN_BUTTON_FONT: int = 15

# ------------------------------------------------------------------------------
# Component Sizing & Spacing
# ------------------------------------------------------------------------------
const BTN_MIN_H: float = 44.0
const BTN_CTA_H: float = 48.0
const PANEL_PAD: float = 16.0
const CARD_PAD: float = 12.0
const GAP_SM: float = 8.0
const GAP_MD: float = 12.0
const ICON_INLINE: int = 20
const ICON_BADGE: float = 28.0
const PORTRAIT_SM: float = 48.0
const PORTRAIT_LG: float = 64.0

# ------------------------------------------------------------------------------
# Royal Obsidian & Burnished Gold Palette (harmonized with splash_bg & coliseum)
# ------------------------------------------------------------------------------
const COL_OBSIDIAN := Color("#151210")
const COL_DARK_STONE := Color("#241F1B")
const COL_WARM_STONE := Color("#443B31")
const COL_WARM_BRASS := Color("#C89B4B")
const COL_LANTERN_GOLD := Color("#E6BE6A")
const COL_PARCHMENT := Color("#F4ECE0")
const COL_MUTED_SAND := Color("#B8A994")
const COL_DARK_INK := Color("#14100B")
const COL_MUTED_CRIMSON := Color("#8E2728")

# Semantic aliases (used across modals & widgets)
const COL_OBSIDIAN_BG := Color(0.082, 0.071, 0.063, 0.95)   # #151210
const COL_CARD_BG := Color(0.110, 0.090, 0.078, 0.94)       # deep warm espresso
const COL_SLATE_BTN := Color(0.141, 0.122, 0.106, 0.96)     # #241F1B
const COL_SLATE_HOVER := Color(0.240, 0.200, 0.160, 0.98)
const COL_BRASS_BORDER := Color(0.784, 0.608, 0.294, 0.95)  # #C89B4B
const COL_BRASS_SUBTLE := Color(0.478, 0.384, 0.251, 0.78)  # #7A6240
const COL_GOLD_PRIMARY := Color(0.902, 0.745, 0.416, 1.0)   # #E6BE6A
const COL_GOLD_HOVER := Color(0.965, 0.871, 0.612, 1.0)
const COL_GOLD_TEXT := Color(0.957, 0.925, 0.878, 1.0)      # #F4ECE0
const COL_INK_DARK := Color(0.078, 0.063, 0.043, 1.0)       # #14100B
const COL_CRIMSON_DEST := Color(0.557, 0.153, 0.157, 0.96)  # #8E2728
const COL_TEXT_BRIGHT := Color(0.957, 0.925, 0.878, 1.0)    # #F4ECE0
const COL_TEXT_MUTED := Color(0.722, 0.663, 0.580, 1.0)     # #B8A994
const COL_DISABLED_BG := Color(0.102, 0.090, 0.078, 0.72)
const COL_DISABLED_TEXT := Color(0.486, 0.443, 0.388, 0.82)
const COL_SCRIM := Color(0.035, 0.025, 0.020, 0.72)

static var _atlas_tex: Texture2D = null
static var _atlas_slices: Dictionary = {}
static var _atlas_loaded: bool = false
static var _atlas_tex_cache: Dictionary = {}
static var _style_cache: Dictionary = {}
static var _shared_theme: Theme = null
static var _display_font: Font = null
static var _display_font_bold: Font = null
static var _ui_font: Font = null
static var _ui_font_bold: Font = null
static var _combat_font: Font = null


static func _ensure_atlas_loaded() -> void:
	if _atlas_loaded:
		return
	_atlas_loaded = true
	if ResourceLoader.exists(ATLAS_PNG_PATH):
		_atlas_tex = load(ATLAS_PNG_PATH) as Texture2D
	if FileAccess.file_exists(ATLAS_JSON_PATH):
		var f: FileAccess = FileAccess.open(ATLAS_JSON_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				var sv: Variant = (parsed as Dictionary).get("slices", {})
				if sv is Dictionary:
					_atlas_slices = sv as Dictionary


static func get_atlas_tex() -> Texture2D:
	_ensure_atlas_loaded()
	return _atlas_tex


static func has_slice(slice_key: String) -> bool:
	_ensure_atlas_loaded()
	return _atlas_tex != null and _atlas_slices.has(slice_key)


static func get_slice_tex(slice_key: String) -> AtlasTexture:
	_ensure_atlas_loaded()
	if _atlas_tex_cache.has(slice_key):
		return _atlas_tex_cache[slice_key] as AtlasTexture
	if _atlas_tex == null or not _atlas_slices.has(slice_key):
		return null
	var sd: Dictionary = _atlas_slices[slice_key] as Dictionary
	var r: Array = sd.get("rect", [0, 0, 16, 16]) as Array
	var at := AtlasTexture.new()
	at.atlas = _atlas_tex
	at.region = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	_atlas_tex_cache[slice_key] = at
	return at


static func get_divider_tex() -> AtlasTexture:
	return get_slice_tex("divider_brass")


static func get_display_font() -> Font:
	if _display_font != null:
		return _display_font
	if ResourceLoader.exists(PATH_FONT_DISPLAY):
		var f: Font = load(PATH_FONT_DISPLAY) as Font
		if f != null:
			var fv := FontVariation.new()
			fv.base_font = f
			fv.spacing_glyph = 1
			_display_font = fv
	if _display_font == null:
		_display_font = ThemeDB.fallback_font
	return _display_font


static func get_display_font_bold() -> Font:
	if _display_font_bold != null:
		return _display_font_bold
	if ResourceLoader.exists(PATH_FONT_DISPLAY):
		var f: Font = load(PATH_FONT_DISPLAY) as Font
		if f != null:
			var fv := FontVariation.new()
			fv.base_font = f
			fv.spacing_glyph = 2
			_display_font_bold = fv
	if _display_font_bold == null:
		_display_font_bold = get_display_font()
	return _display_font_bold


static func get_ui_font() -> Font:
	# Clean legible sans-serif UI font matching the crisp HUD numerals (not pinched serif).
	if _ui_font == null:
		_ui_font = ThemeDB.fallback_font
	return _ui_font


static func get_ui_font_bold() -> Font:
	if _ui_font_bold != null:
		return _ui_font_bold
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.42
	_ui_font_bold = fv
	return _ui_font_bold


static func get_combat_font() -> Font:
	if _combat_font != null:
		return _combat_font
	if ResourceLoader.exists(PATH_FONT_COMBAT):
		_combat_font = load(PATH_FONT_COMBAT) as Font
	if _combat_font == null:
		_combat_font = get_display_font_bold()
	return _combat_font


static func _make_flat(bg: Color, border: Color, bw: int = 2, radius: int = 6, px: float = 12.0, py: float = 8.0) -> StyleBoxFlat:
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


static func make_slice_box(
	slice_key: String,
	pad_x_override: float = -1.0,
	pad_y_override: float = -1.0,
	modulate: Color = Color.WHITE
) -> StyleBox:
	var cache_key: String = "%s|%.1f|%.1f|%s" % [slice_key, pad_x_override, pad_y_override, modulate.to_html(true)]
	if _style_cache.has(cache_key):
		return _style_cache[cache_key] as StyleBox
	var at: AtlasTexture = get_slice_tex(slice_key)
	var out: StyleBox = null
	if at != null:
		var sd: Dictionary = _atlas_slices[slice_key] as Dictionary
		var mg: Array = sd.get("margin", [6, 6, 6, 6]) as Array
		var cm: Array = sd.get("content", [8, 6, 8, 6]) as Array
		var sb := StyleBoxTexture.new()
		sb.texture = at
		sb.texture_margin_left = float(mg[0])
		sb.texture_margin_top = float(mg[1])
		sb.texture_margin_right = float(mg[2])
		sb.texture_margin_bottom = float(mg[3])
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		sb.content_margin_left = pad_x_override if pad_x_override >= 0.0 else float(cm[0])
		sb.content_margin_top = pad_y_override if pad_y_override >= 0.0 else float(cm[1])
		sb.content_margin_right = pad_x_override if pad_x_override >= 0.0 else float(cm[2])
		sb.content_margin_bottom = pad_y_override if pad_y_override >= 0.0 else float(cm[3])
		sb.modulate_color = modulate
		out = sb
	else:
		var px: float = pad_x_override if pad_x_override >= 0.0 else 10.0
		var py: float = pad_y_override if pad_y_override >= 0.0 else 6.0
		out = _make_flat(COL_OBSIDIAN_BG, COL_BRASS_BORDER, 2, 6, px, py)
	_style_cache[cache_key] = out
	return out


static func make_obsidian_panel(pad: float = PANEL_PAD) -> StyleBox:
	return make_slice_box("modal_frame", pad, pad)


static func make_card_box(pad: float = CARD_PAD) -> StyleBox:
	return make_slice_box("inset_card", pad, pad)


static func make_hud_glass(px: float = 10.0, py: float = 5.0, modulate: Color = Color(1.0, 1.0, 1.0, 0.90)) -> StyleBox:
	if has_slice("hud_glass"):
		return make_slice_box("hud_glass", px, py, modulate)
	return make_slice_box("hud_strip", px, py, modulate)


static func make_hud_strip(px: float = 10.0, py: float = 5.0) -> StyleBox:
	return make_slice_box("hud_strip", px, py)


static func make_mini_pill(px: float = 6.0, py: float = 2.0, modulate: Color = Color(1.0, 1.0, 1.0, 0.94)) -> StyleBox:
	if has_slice("mini_pill_dark"):
		return make_slice_box("mini_pill_dark", px, py, modulate)
	return make_hud_glass(px, py, modulate)


static func make_compact_panel(px: float = 8.0, py: float = 4.0) -> StyleBox:
	return make_slice_box("panel_compact", px, py)


static func make_ribbon_header(px: float = 20.0, py: float = 5.0) -> StyleBox:
	return make_slice_box("ribbon_header", px, py)


static func make_bar_casing() -> StyleBox:
	return make_slice_box("bar_casing", 4.0, 3.0)


static func make_tow_bar_casing() -> StyleBox:
	if has_slice("tow_bar_casing"):
		return make_slice_box("tow_bar_casing", 8.0, 5.0)
	return make_bar_casing()


static func make_loading_bar_casing() -> StyleBox:
	if has_slice("loading_bar_casing"):
		return make_slice_box("loading_bar_casing", 34.0, 14.0)
	return make_bar_casing()


static func get_victory_banner_tex() -> AtlasTexture:
	return get_slice_tex("victory_banner")


static func get_defeat_banner_tex() -> AtlasTexture:
	return get_slice_tex("defeat_banner")


static func get_mode_seal_tex(mode_key: String) -> AtlasTexture:
	match mode_key.strip_edges().to_lower():
		"1v1", "duel":
			return get_slice_tex("seal_1v1")
		"squad", "2v2", "3v3", "4v4":
			return get_slice_tex("seal_squad")
		"cup", "cup4", "cup8", "tournament":
			return get_slice_tex("seal_cup")
		"empire", "emp_clash":
			return get_slice_tex("seal_empire")
	return get_slice_tex("seal_1v1")


static func get_royal_crest_tex() -> AtlasTexture:
	return get_slice_tex("royal_emblem_crest")


static func get_compass_rose_tex() -> AtlasTexture:
	return get_slice_tex("brass_compass_rose")


static func make_fury_casing() -> StyleBox:
	if has_slice("fury_casing"):
		return make_slice_box("fury_casing", 4.0, 3.0)
	return make_bar_casing()


static func make_portrait_frame(is_gold: bool = false, pad: float = 5.0) -> StyleBox:
	var sk: String = "portrait_frame"
	if is_gold and has_slice("portrait_frame_gold"):
		sk = "portrait_frame_gold"
	if has_slice(sk):
		var cache_key: String = "%s|port|%.1f" % [sk, pad]
		if _style_cache.has(cache_key):
			return _style_cache[cache_key] as StyleBox
		var sb_p: StyleBox = make_slice_box(sk, pad, pad).duplicate() as StyleBox
		if is_gold and sb_p is StyleBoxTexture:
			(sb_p as StyleBoxTexture).content_margin_top = maxf(pad, 6.0)
			(sb_p as StyleBoxTexture).content_margin_bottom = maxf(pad, 6.0)
		_style_cache[cache_key] = sb_p
		return sb_p
	return make_card_box(pad)


static func make_god_slot(state: String = "normal", px: float = 6.0, py: float = 5.0) -> StyleBox:
	var sk: String = "god_slot_normal"
	match state:
		"armed":
			sk = "god_slot_armed"
		"cooldown":
			sk = "god_slot_cooldown"
	if has_slice(sk):
		return make_slice_box(sk, px, py)
	return make_secondary_btn(px, py)


static func make_bezel_gold(px: float = 10.0, py: float = 6.0) -> StyleBox:
	if has_slice("hud_bezel_gold"):
		return make_slice_box("hud_bezel_gold", px, py)
	return make_hud_strip(px, py)


static func make_card_selected(pad: float = CARD_PAD) -> StyleBox:
	if has_slice("inset_card_selected"):
		return make_slice_box("inset_card_selected", pad, pad)
	return make_card_box(pad)


static func make_parchment_card(px: float = 12.0, py: float = 8.0) -> StyleBox:
	if has_slice("parchment_card"):
		return make_slice_box("parchment_card", px, py)
	return make_card_box(px)


static func make_bar_fill_tex(slice_key: String, modulate: Color = Color.WHITE) -> StyleBox:
	if has_slice(slice_key):
		return make_slice_box(slice_key, 0.0, 0.0, modulate)
	return _make_flat(COL_GOLD_PRIMARY.lerp(modulate, 0.5), COL_BRASS_BORDER, 0, 2, 0.0, 0.0)


static func make_bar_fill(col: Color) -> StyleBox:
	return make_bar_fill_glossy(col)


static func make_bar_fill_glossy(col: Color) -> StyleBox:
	# Map semantic bar colors onto shaded metallic enamel fills in v164_royal_ui.png
	if col.r > 0.72 and col.g < 0.45:
		return make_bar_fill_tex("hp_fill_crimson", Color.WHITE)
	if col.r > 0.85 and col.g > 0.78 and col.b > 0.35:
		return make_bar_fill_tex("fury_fill_blazing", Color.WHITE)
	if col.r > 0.78 and col.g > 0.55 and col.b < 0.40:
		return make_bar_fill_tex("fury_fill_gold", Color.WHITE)
	if col.g > 0.52 and col.r < 0.48:
		return make_bar_fill_tex("hp_fill_emerald", Color.WHITE)
	if col.r > 0.70 and col.g > 0.50:
		return make_bar_fill_tex("hp_fill_amber", Color.WHITE)
	return make_bar_fill_tex("trail_fill_cream", col)


static func make_pill_badge(px: float = 8.0, py: float = 3.0) -> StyleBox:
	return make_slice_box("panel_compact", px, py)


static func make_accent_card(accent_color: Color, px: float = 10.0, py: float = 6.0) -> StyleBox:
	var tint: Color = Color.WHITE.lerp(accent_color, 0.14)
	tint.a = 1.0
	if has_slice("inset_card"):
		return make_slice_box("inset_card", px, py, tint)
	return make_card_box(px)


static func make_primary_btn(px: float = 14.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_gold_normal", px, py)


static func make_primary_hover(px: float = 14.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_gold_hover", px, py)


static func make_primary_pressed(px: float = 14.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_gold_pressed", px, py)


static func make_secondary_btn(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_stone_normal", px, py)


static func make_secondary_hover(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_stone_hover", px, py)


static func make_secondary_pressed(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_stone_pressed", px, py)


static func make_destructive_btn(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_crimson_normal", px, py)


static func make_destructive_hover(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_crimson_hover", px, py)


static func make_destructive_pressed(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_crimson_pressed", px, py)


static func make_active_tab(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("tab_active", px, py)


static func make_inactive_tab(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("tab_inactive", px, py)


static func make_hover_tab(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("tab_hover", px, py)


static func make_disabled_btn(px: float = 12.0, py: float = 6.0) -> StyleBox:
	return make_slice_box("btn_stone_disabled", px, py)


static func make_divider(max_w: float = 240.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = get_divider_tex()
	tr.custom_minimum_size = Vector2(minf(max_w, 96.0), 8.0)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func style_button(btn: Button, variant: String = "secondary", font_sz: int = FONT_BUTTON, min_h: float = BTN_MIN_H) -> void:
	if btn == null:
		return
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, min_h)
	btn.add_theme_font_override("font", get_ui_font_bold())
	btn.add_theme_font_size_override("font_size", maxi(font_sz, MIN_BUTTON_FONT))
	btn.add_theme_constant_override("icon_max_width", ICON_INLINE)
	btn.add_theme_stylebox_override("disabled", make_disabled_btn())
	btn.add_theme_color_override("font_disabled_color", COL_DISABLED_TEXT)
	btn.add_theme_color_override("icon_normal_color", Color.WHITE)
	btn.add_theme_color_override("icon_hover_color", Color(1.06, 1.04, 0.96, 1.0))
	btn.add_theme_color_override("icon_pressed_color", Color(0.90, 0.85, 0.72, 1.0))
	btn.add_theme_color_override("icon_disabled_color", Color(0.50, 0.48, 0.40, 0.45))
	match variant:
		"primary":
			btn.add_theme_stylebox_override("normal", make_primary_btn())
			btn.add_theme_stylebox_override("hover", make_primary_hover())
			btn.add_theme_stylebox_override("pressed", make_primary_pressed())
			btn.add_theme_stylebox_override("disabled", make_slice_box("btn_gold_disabled"))
			btn.add_theme_color_override("font_color", COL_INK_DARK)
			btn.add_theme_color_override("font_hover_color", COL_INK_DARK)
			btn.add_theme_color_override("font_pressed_color", COL_INK_DARK)
			btn.add_theme_constant_override("outline_size", 0)
		"destructive":
			btn.add_theme_stylebox_override("normal", make_destructive_btn())
			btn.add_theme_stylebox_override("hover", make_destructive_hover())
			btn.add_theme_stylebox_override("pressed", make_destructive_pressed())
			btn.add_theme_stylebox_override("disabled", make_slice_box("btn_crimson_disabled"))
			btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT)
			btn.add_theme_color_override("font_hover_color", COL_TEXT_BRIGHT)
			btn.add_theme_color_override("font_pressed_color", COL_TEXT_BRIGHT)
		"tab_active":
			btn.add_theme_stylebox_override("normal", make_active_tab())
			btn.add_theme_stylebox_override("hover", make_active_tab())
			btn.add_theme_stylebox_override("pressed", make_active_tab())
			btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT)
			btn.add_theme_color_override("font_hover_color", COL_GOLD_PRIMARY)
		_:
			btn.add_theme_stylebox_override("normal", make_secondary_btn())
			btn.add_theme_stylebox_override("hover", make_secondary_hover())
			btn.add_theme_stylebox_override("pressed", make_secondary_pressed())
			btn.add_theme_color_override("font_color", COL_TEXT_BRIGHT)
			btn.add_theme_color_override("font_hover_color", COL_GOLD_TEXT)
			btn.add_theme_color_override("font_pressed_color", COL_GOLD_PRIMARY)


static func build_shared_theme() -> Theme:
	if _shared_theme != null:
		return _shared_theme
	var t := Theme.new()
	var ui_f: Font = get_ui_font()
	var ui_b: Font = get_ui_font_bold()

	# Clean sans-serif everywhere by default (Cinzel ONLY on explicit >=22px titles, Alagard ONLY on Arena popups)
	t.default_font = ui_f
	t.default_font_size = FONT_BODY

	# Labels
	t.set_font("font", "Label", ui_f)
	t.set_font_size("font_size", "Label", FONT_BODY)
	t.set_color("font_color", "Label", COL_TEXT_BRIGHT)
	t.set_color("font_shadow_color", "Label", Color(0.03, 0.03, 0.02, 0.80))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_color("font_outline_color", "Label", Color(0.04, 0.04, 0.02, 0.55))
	t.set_constant("outline_size", "Label", 1)

	# Ornate riveted iron/brass 9-slice panels
	var panel_sb: StyleBox = make_obsidian_panel(12.0)
	t.set_stylebox("panel", "PanelContainer", panel_sb)
	t.set_stylebox("panel", "Panel", panel_sb)

	# 4-state beveled Stone buttons (default) + crisp 20px icon cap
	var btn_n: StyleBox = make_secondary_btn()
	var btn_h: StyleBox = make_secondary_hover()
	var btn_p: StyleBox = make_secondary_pressed()
	var btn_d: StyleBox = make_disabled_btn()
	var btn_f: StyleBox = make_bezel_gold(12.0, 6.0) if has_slice("hud_bezel_gold") else _make_flat(Color(0, 0, 0, 0), COL_GOLD_PRIMARY, 2, 4, 12.0, 6.0)

	t.set_font("font", "Button", ui_b)
	t.set_font_size("font_size", "Button", FONT_BUTTON)
	t.set_constant("icon_max_width", "Button", ICON_INLINE)
	t.set_constant("h_separation", "Button", 6)
	t.set_stylebox("normal", "Button", btn_n)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", COL_TEXT_BRIGHT)
	t.set_color("font_hover_color", "Button", COL_GOLD_TEXT)
	t.set_color("font_pressed_color", "Button", COL_GOLD_PRIMARY)
	t.set_color("font_disabled_color", "Button", COL_DISABLED_TEXT)
	t.set_color("font_outline_color", "Button", Color(0.04, 0.04, 0.02, 0.50))
	t.set_constant("outline_size", "Button", 1)
	t.set_color("icon_normal_color", "Button", Color.WHITE)
	t.set_color("icon_hover_color", "Button", Color(1.06, 1.04, 0.96, 1.0))
	t.set_color("icon_pressed_color", "Button", Color(0.90, 0.85, 0.72, 1.0))
	t.set_color("icon_disabled_color", "Button", Color(0.50, 0.48, 0.40, 0.45))

	# OptionButton & PopupMenu
	t.set_font("font", "OptionButton", ui_b)
	t.set_font_size("font_size", "OptionButton", FONT_BODY)
	t.set_constant("icon_max_width", "OptionButton", ICON_INLINE)
	t.set_stylebox("normal", "OptionButton", btn_n)
	t.set_stylebox("hover", "OptionButton", btn_h)
	t.set_stylebox("pressed", "OptionButton", btn_p)
	t.set_stylebox("disabled", "OptionButton", btn_d)
	t.set_stylebox("focus", "OptionButton", btn_f)
	t.set_stylebox("panel", "PopupMenu", panel_sb)
	t.set_stylebox("hover", "PopupMenu", btn_h)
	t.set_color("font_color", "PopupMenu", COL_TEXT_BRIGHT)
	t.set_color("font_hover_color", "PopupMenu", COL_GOLD_TEXT)

	# Connected open-bottom TabContainer
	var tab_panel: StyleBox = make_card_box(10.0)
	t.set_font("font", "TabContainer", ui_b)
	t.set_font_size("font_size", "TabContainer", FONT_BODY)
	t.set_stylebox("panel", "TabContainer", tab_panel)
	t.set_stylebox("tab_selected", "TabContainer", make_active_tab())
	t.set_stylebox("tab_unselected", "TabContainer", make_inactive_tab())
	t.set_stylebox("tab_hovered", "TabContainer", make_hover_tab())
	t.set_stylebox("tab_focus", "TabContainer", btn_f)
	t.set_color("font_selected_color", "TabContainer", COL_TEXT_BRIGHT)
	t.set_color("font_unselected_color", "TabContainer", COL_TEXT_MUTED)
	t.set_color("font_hovered_color", "TabContainer", COL_GOLD_TEXT)
	t.set_constant("side_margin", "TabContainer", 6)

	# Textured brass ScrollBars (v164_royal_ui.png)
	var sc_track: StyleBox = make_slice_box("scroll_track", 2.0, 2.0) if has_slice("scroll_track") else _make_flat(Color(0.06, 0.07, 0.04, 0.72), COL_BRASS_SUBTLE, 1, 3, 2.0, 2.0)
	var sc_grab: StyleBox = make_slice_box("scroll_grabber", 2.0, 2.0) if has_slice("scroll_grabber") else _make_flat(COL_WARM_BRASS, COL_LANTERN_GOLD, 1, 3, 2.0, 2.0)
	var sc_grab_h: StyleBox = make_slice_box("scroll_grabber_hover", 2.0, 2.0) if has_slice("scroll_grabber_hover") else _make_flat(COL_GOLD_PRIMARY, COL_GOLD_HOVER, 1, 3, 2.0, 2.0)
	for sb_cls: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_cls, sc_track)
		t.set_stylebox("grabber", sb_cls, sc_grab)
		t.set_stylebox("grabber_highlight", sb_cls, sc_grab_h)
		t.set_stylebox("grabber_pressed", sb_cls, sc_grab_h)

	# Framed metallic ProgressBar casing & textured gold fill
	t.set_stylebox("background", "ProgressBar", make_bar_casing())
	t.set_stylebox("fill", "ProgressBar", make_bar_fill_tex("fury_fill_gold"))

	# LineEdit (recessed stone inset)
	var le_n: StyleBox = make_slice_box("inset_card", 10.0, 6.0)
	var le_f: StyleBox = make_slice_box("panel_compact", 10.0, 6.0)
	t.set_font("font", "LineEdit", ui_f)
	t.set_font_size("font_size", "LineEdit", FONT_BODY)
	t.set_stylebox("normal", "LineEdit", le_n)
	t.set_stylebox("focus", "LineEdit", le_f)
	t.set_stylebox("read_only", "LineEdit", le_n)
	t.set_color("font_color", "LineEdit", COL_TEXT_BRIGHT)
	t.set_color("font_placeholder_color", "LineEdit", COL_TEXT_MUTED)
	t.set_color("caret_color", "LineEdit", COL_GOLD_PRIMARY)
	t.set_color("selection_color", "LineEdit", Color(0.690, 0.557, 0.384, 0.35))

	_shared_theme = t
	return t
