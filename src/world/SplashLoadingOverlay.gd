class_name SplashLoadingOverlay
extends CanvasLayer

## Living Realms v6.1.0 — Studio Opening Splash & Staged Loading Screen.
## Renders the full-bleed painted splash art with gentle Ken Burns slow zoom,
## drifting golden dust motes, gilded Cinzel title, brass-framed loading bar,
## and smooth fade-out into the live orbiting Title Screen.

signal dismissed()

const SPLASH_PATH: String = "res://assets/branding/splash_bg.png"
const CREST_PATH: String = "res://assets/ui_frames/emblem_crest.png"
const DIVIDER_PATH: String = "res://assets/ui_frames/divider_gold.png"

var _root: Control = null
var _bg_rect: TextureRect = null
var _motes: _DustMotes = null
var _fill_bar: ColorRect = null
var _bar_inner: Control = null
var _status_lbl: Label = null
var _pct_lbl: Label = null
var _target_pct: float = 0.0
var _shown_pct: float = 0.0
var _elapsed: float = 0.0
var _active: bool = true


func _init() -> void:
	layer = 40


func _ready() -> void:
	_root = Control.new()
	_root.name = "SplashRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Dark obsidian base (zero flash on non-16:9 phones)
	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = Color(0.05, 0.04, 0.04, 1.0)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(base)

	# Full-bleed painted splash illustration (LINEAR filter so art stays silky smooth!)
	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SPLASH_PATH):
		_bg_rect.texture = load(SPLASH_PATH) as Texture2D
	_root.add_child(_bg_rect)

	# Atmospheric bottom gradient scrim for razor-sharp gilded UI legibility
	var scrim := TextureRect.new()
	scrim.anchor_left = 0.0
	scrim.anchor_right = 1.0
	scrim.anchor_top = 1.0
	scrim.anchor_bottom = 1.0
	scrim.offset_top = -340.0
	scrim.offset_bottom = 0.0
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.set_color(0, Color(0.03, 0.03, 0.04, 0.0))
	grad.add_point(0.55, Color(0.03, 0.03, 0.04, 0.56))
	grad.set_color(grad.get_point_count() - 1, Color(0.03, 0.03, 0.04, 0.88))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	scrim.texture = gtex
	_root.add_child(scrim)

	# Lightweight drifting golden dust motes (22 circles, 1 CanvasItem)
	_motes = _DustMotes.new()
	_motes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_motes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_motes)

	# Centered bottom hero stack: crest + Cinzel title + gold divider + progress bar + status
	var stack := VBoxContainer.new()
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.anchor_top = 1.0
	stack.anchor_bottom = 1.0
	stack.offset_left = -280.0
	stack.offset_right = 280.0
	stack.offset_top = -228.0
	stack.offset_bottom = -28.0
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 6)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(stack)

	if ResourceLoader.exists(CREST_PATH):
		var crest := TextureRect.new()
		crest.texture = load(CREST_PATH) as Texture2D
		crest.custom_minimum_size = Vector2(58, 58)
		crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(crest)

	var title := Label.new()
	title.text = "LIVING REALMS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", PixelTheme.get_display_font_bold())
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.99, 0.87, 0.46, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.01, 0.90))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(title)

	if ResourceLoader.exists(DIVIDER_PATH):
		var div := TextureRect.new()
		div.texture = load(DIVIDER_PATH) as Texture2D
		div.custom_minimum_size = Vector2(240, 12)
		div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		div.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(div)

	# Ornate brass-rimmed loading bar
	var bar_frame := PanelContainer.new()
	bar_frame.custom_minimum_size = Vector2(460, 16)
	bar_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.08, 0.06, 0.05, 0.92)
	frame_sb.border_color = Color(0.90, 0.72, 0.30, 0.98)
	frame_sb.set_border_width_all(2)
	frame_sb.set_corner_radius_all(4)
	frame_sb.content_margin_left = 3
	frame_sb.content_margin_right = 3
	frame_sb.content_margin_top = 3
	frame_sb.content_margin_bottom = 3
	bar_frame.add_theme_stylebox_override("panel", frame_sb)
	bar_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(bar_frame)

	_bar_inner = Control.new()
	_bar_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bar_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_frame.add_child(_bar_inner)

	_fill_bar = ColorRect.new()
	_fill_bar.anchor_left = 0.0
	_fill_bar.anchor_top = 0.0
	_fill_bar.anchor_bottom = 1.0
	_fill_bar.anchor_right = 0.04
	_fill_bar.color = Color(0.96, 0.78, 0.32, 1.0)
	_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_inner.add_child(_fill_bar)

	# Status + percentage row
	var info_row := HBoxContainer.new()
	info_row.custom_minimum_size = Vector2(460, 22)
	info_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(info_row)

	_status_lbl = Label.new()
	_status_lbl.text = "Awakening the Realm..."
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_override("font", PixelTheme.get_body_font())
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.76, 0.92))
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_status_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	_pct_lbl.add_theme_font_size_override("font_size", 12)
	_pct_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42, 0.96))
	_pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_pct_lbl)

	# Subtle version corner watermark
	var ver := Label.new()
	ver.text = "v" + GameConstants.APP_VERSION
	ver.anchor_left = 1.0
	ver.anchor_right = 1.0
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = -80.0
	ver.offset_top = -26.0
	ver.offset_right = -14.0
	ver.offset_bottom = -8.0
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_font_override("font", PixelTheme.get_body_font())
	ver.add_theme_font_size_override("font_size", 11)
	ver.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66, 0.58))
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(ver)


func set_progress(pct: float, status: String) -> void:
	_target_pct = clampf(pct, 0.0, 1.0)
	if _status_lbl != null:
		_status_lbl.text = status
	if pct >= _shown_pct:
		_shown_pct = maxf(_shown_pct, _target_pct * 0.65)
	_apply_bar()


func snap_visible(status: String = "Forging a New World...") -> void:
	_active = true
	_target_pct = 0.05
	_shown_pct = 0.05
	_elapsed = 0.0
	visible = true
	if _root != null:
		_root.visible = true
		_root.modulate.a = 1.0
		_root.mouse_filter = Control.MOUSE_FILTER_STOP
	if _status_lbl != null:
		_status_lbl.text = status
	_apply_bar()


func dismiss() -> void:
	if not _active:
		return
	_active = false
	_target_pct = 1.0
	_shown_pct = 1.0
	_apply_bar()
	if _root != null:
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(_root, "modulate:a", 0.0, 0.60)
		tw.tween_callback(func() -> void:
			_root.visible = false
			visible = false
			dismissed.emit()
		)


func _process(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	if _bg_rect != null:
		_bg_rect.pivot_offset = _bg_rect.size * 0.5
		var kb: float = 1.0 + clampf(_elapsed * 0.012, 0.0, 0.07)
		_bg_rect.scale = Vector2(kb, kb)
	if _shown_pct < _target_pct:
		_shown_pct = minf(_target_pct, _shown_pct + maxf(delta * 1.4, (_target_pct - _shown_pct) * delta * 7.0))
		_apply_bar()
	if _motes != null:
		_motes.step_motes(delta)


func _apply_bar() -> void:
	if _fill_bar != null:
		_fill_bar.anchor_right = clampf(_shown_pct, 0.02, 1.0)
	if _pct_lbl != null:
		_pct_lbl.text = "%d%%" % int(round(_shown_pct * 100.0))


class _DustMotes extends Control:
	var _t: float = 0.0

	func step_motes(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var w: float = maxf(size.x, 1.0)
		var h: float = maxf(size.y, 1.0)
		for i in range(22):
			var fi: float = float(i)
			var sx: float = fmod(fi * 0.381966 + _t * (0.008 + fmod(fi * 0.003, 0.014)), 1.0) * w
			var sy: float = fmod(1.0 - fmod(fi * 0.271828 + _t * (0.016 + fmod(fi * 0.004, 0.018)), 1.0), 1.0) * h
			var twinkle: float = 0.45 + 0.55 * sin(_t * (1.8 + fmod(fi, 2.5)) + fi * 1.9)
			var r: float = 1.4 + fmod(fi, 2.4)
			draw_circle(Vector2(sx, sy), r, Color(1.0, 0.88, 0.54, 0.26 * twinkle))
