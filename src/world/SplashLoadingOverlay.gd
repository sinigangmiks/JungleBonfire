class_name SplashLoadingOverlay
extends CanvasLayer

## Living Realms v12.0.0 — Instant Animated Opening Splash & Loading Screen.
## Runs silky Ken Burns zoom + subtle drift from frame 1, gilded shimmer progress bar,
## softly pulsing compass crest, drifting dust motes, and rotating gameplay tips.
## Kills any prior fade tween before starting a new one (zero snap/dismiss race!).

signal dismissed()

const SPLASH_PATH: String = "res://assets/branding/splash_bg.png"
const CREST_PATH: String = "res://assets/ui_frames/emblem_crest.png"
const DIVIDER_PATH: String = "res://assets/ui_frames/divider_gold.png"

const GAMEPLAY_TIPS: Array[String] = [
	"Tip: Tap Action to jump straight into live sieges & battles",
	"Tip: Curved roads boost traveler & caravan speed by +35%",
	"Tip: Volcanic ash enriches nearby farms for 2 golden years",
	"Tip: Tap any city to throw a Feast, Recruit guards, or shift War",
	"Tip: Tap any hero or villager to inspect traits & Bless them",
]

var _root: Control = null
var _bg_rect: TextureRect = null
var _crest: TextureRect = null
var _motes: _DustMotes = null
var _fill_bar: ColorRect = null
var _shimmer: ColorRect = null
var _bar_inner: Control = null
var _status_lbl: Label = null
var _tip_lbl: Label = null
var _pct_lbl: Label = null
var _fade_tw: Tween = null
var _target_pct: float = 0.0
var _shown_pct: float = 0.0
var _elapsed: float = 0.0
var _tip_idx: int = 0
var _tip_t: float = 0.0
var _active: bool = true


func _init() -> void:
	layer = 40


func _ready() -> void:
	_root = Control.new()
	_root.name = "SplashRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Dark obsidian base (matches project.godot boot_splash/bg_color #0D0B0A)
	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = Color(0.05, 0.04, 0.04, 1.0)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(base)

	# Full-bleed painted splash art (LINEAR filter for silky smooth Ken Burns motion!)
	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SPLASH_PATH):
		_bg_rect.texture = load(SPLASH_PATH) as Texture2D
	_root.add_child(_bg_rect)

	# Atmospheric bottom gradient scrim for razor-sharp gilded legibility
	var scrim := TextureRect.new()
	scrim.anchor_left = 0.0
	scrim.anchor_right = 1.0
	scrim.anchor_top = 1.0
	scrim.anchor_bottom = 1.0
	scrim.offset_top = -360.0
	scrim.offset_bottom = 0.0
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.set_color(0, Color(0.03, 0.025, 0.035, 0.0))
	grad.add_point(0.50, Color(0.03, 0.025, 0.035, 0.56))
	grad.set_color(grad.get_point_count() - 1, Color(0.03, 0.025, 0.035, 0.90))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	scrim.texture = gtex
	_root.add_child(scrim)

	# Lightweight drifting golden dust motes (24 circles, 1 CanvasItem)
	_motes = _DustMotes.new()
	_motes.set_anchors_preset(Control.PRESET_FULL_RECT)
	_motes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_motes)

	# Centered bottom hero stack: pulsing crest + Cinzel title + gold divider + shimmer bar + tip
	var stack := VBoxContainer.new()
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.anchor_top = 1.0
	stack.anchor_bottom = 1.0
	stack.offset_left = -290.0
	stack.offset_right = 290.0
	stack.offset_top = -256.0
	stack.offset_bottom = -24.0
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 6)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(stack)

	if ResourceLoader.exists(CREST_PATH):
		_crest = TextureRect.new()
		_crest.texture = load(CREST_PATH) as Texture2D
		_crest.custom_minimum_size = Vector2(60, 60)
		_crest.pivot_offset = Vector2(30, 30)
		_crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_crest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(_crest)

	var title := Label.new()
	title.text = "LIVING REALMS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", PixelTheme.get_display_font_bold())
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.99, 0.87, 0.46, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.01, 0.92))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(title)

	if ResourceLoader.exists(DIVIDER_PATH):
		var div := TextureRect.new()
		div.texture = load(DIVIDER_PATH) as Texture2D
		div.custom_minimum_size = Vector2(248, 12)
		div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		div.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(div)

	# Ornate brass-rimmed loading bar with clipped moving gilded shimmer highlight
	var bar_frame := PanelContainer.new()
	bar_frame.custom_minimum_size = Vector2(468, 16)
	bar_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.07, 0.055, 0.048, 0.94)
	frame_sb.border_color = Color(0.92, 0.74, 0.32, 0.98)
	frame_sb.set_border_width_all(2)
	frame_sb.set_corner_radius_all(5)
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
	_bar_inner.clip_contents = true
	_bar_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_frame.add_child(_bar_inner)

	_fill_bar = ColorRect.new()
	_fill_bar.anchor_left = 0.0
	_fill_bar.anchor_top = 0.0
	_fill_bar.anchor_bottom = 1.0
	_fill_bar.anchor_right = 0.05
	_fill_bar.clip_contents = true
	_fill_bar.color = Color(0.94, 0.74, 0.28, 1.0)
	_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_inner.add_child(_fill_bar)

	_shimmer = ColorRect.new()
	_shimmer.anchor_top = 0.0
	_shimmer.anchor_bottom = 1.0
	_shimmer.anchor_left = 0.0
	_shimmer.anchor_right = 0.22
	_shimmer.color = Color(1.0, 0.96, 0.78, 0.56)
	_shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_bar.add_child(_shimmer)

	# Status + percentage row
	var info_row := HBoxContainer.new()
	info_row.custom_minimum_size = Vector2(468, 20)
	info_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(info_row)

	_status_lbl = Label.new()
	_status_lbl.text = "Awakening the Realm..."
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_override("font", PixelTheme.get_body_font())
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.94, 0.90, 0.78, 0.94))
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_status_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	_pct_lbl.add_theme_font_size_override("font_size", 12)
	_pct_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42, 0.98))
	_pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_pct_lbl)

	# Rotating concise gameplay tip
	_tip_lbl = Label.new()
	_tip_lbl.text = GAMEPLAY_TIPS[0]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.add_theme_font_override("font", PixelTheme.get_body_font())
	_tip_lbl.add_theme_font_size_override("font_size", 11)
	_tip_lbl.add_theme_color_override("font_color", Color(0.84, 0.78, 0.64, 0.76))
	_tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_tip_lbl)

	# Subtle version corner watermark
	var ver := Label.new()
	ver.text = "v" + GameConstants.APP_VERSION
	ver.anchor_left = 1.0
	ver.anchor_right = 1.0
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = -84.0
	ver.offset_top = -26.0
	ver.offset_right = -14.0
	ver.offset_bottom = -8.0
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_font_override("font", PixelTheme.get_body_font())
	ver.add_theme_font_size_override("font_size", 11)
	ver.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66, 0.60))
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(ver)


func _kill_fade_tween() -> void:
	if _fade_tw != null and is_instance_valid(_fade_tw):
		_fade_tw.kill()
	_fade_tw = null


func set_progress(pct: float, status: String) -> void:
	_target_pct = clampf(pct, 0.0, 1.0)
	if _status_lbl != null:
		_status_lbl.text = status
	if pct >= _shown_pct:
		_shown_pct = maxf(_shown_pct, _target_pct * 0.72)
	_apply_bar()


func snap_visible(status: String = "Forging a New World...") -> void:
	_kill_fade_tween()
	_active = true
	_target_pct = 0.05
	_shown_pct = 0.05
	_elapsed = 0.0
	_tip_t = 0.0
	_tip_idx = posmod(_tip_idx + 1, GAMEPLAY_TIPS.size())
	visible = true
	if _root != null:
		_root.visible = true
		_root.modulate.a = 1.0
		_root.mouse_filter = Control.MOUSE_FILTER_STOP
	if _status_lbl != null:
		_status_lbl.text = status
	if _tip_lbl != null:
		_tip_lbl.text = GAMEPLAY_TIPS[_tip_idx]
	_apply_bar()


func dismiss() -> void:
	if not _active:
		return
	_kill_fade_tween()
	_active = false
	_target_pct = 1.0
	_shown_pct = 1.0
	_apply_bar()
	if _root != null:
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_fade_tw.tween_property(_root, "modulate:a", 0.0, 0.52)
		_fade_tw.tween_callback(func() -> void:
			_fade_tw = null
			if _root != null:
				_root.visible = false
			visible = false
			dismissed.emit()
		)


func _process(delta: float) -> void:
	if not visible:
		return
	var dt: float = minf(delta, 0.05)
	_elapsed += dt
	# Immediate silky ease-out Ken Burns zoom (1.0 -> 1.09) + gentle diagonal drift from frame 1
	if _bg_rect != null and _bg_rect.size.x > 1.0:
		_bg_rect.pivot_offset = _bg_rect.size * 0.5
		var kb_t: float = clampf(_elapsed / 3.2, 0.0, 1.0)
		var kb_ease: float = 1.0 - pow(1.0 - kb_t, 2.2)
		var kb: float = 1.0 + kb_ease * 0.09
		_bg_rect.scale = Vector2(kb, kb)
		_bg_rect.position = Vector2(sin(_elapsed * 0.35) * 10.0 * kb_ease, -6.0 * kb_ease)
	# Softly pulsing compass crest
	if _crest != null:
		var pulse_sc: float = 1.0 + 0.045 * sin(_elapsed * 3.0)
		_crest.scale = Vector2(pulse_sc, pulse_sc)
		_crest.modulate.a = 0.90 + 0.10 * sin(_elapsed * 3.0)
	# Moving gilded shimmer sweep across the progress fill bar
	if _shimmer != null:
		var sh_u: float = fposmod(_elapsed * 0.85, 1.4) - 0.25
		_shimmer.anchor_left = clampf(sh_u, -0.25, 1.15)
		_shimmer.anchor_right = _shimmer.anchor_left + 0.22
	# Rotate tips every 2.8s
	_tip_t += dt
	if _tip_t >= 2.8:
		_tip_t = 0.0
		_tip_idx = posmod(_tip_idx + 1, GAMEPLAY_TIPS.size())
		if _tip_lbl != null:
			_tip_lbl.text = GAMEPLAY_TIPS[_tip_idx]
	if _shown_pct < _target_pct:
		_shown_pct = minf(_target_pct, _shown_pct + maxf(dt * 1.6, (_target_pct - _shown_pct) * dt * 8.0))
		_apply_bar()
	if _motes != null:
		_motes.step_motes(dt)


func _apply_bar() -> void:
	if _fill_bar != null:
		_fill_bar.anchor_right = clampf(_shown_pct, 0.03, 1.0)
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
		for i in range(24):
			var fi: float = float(i)
			var sx: float = fmod(fi * 0.381966 + _t * (0.010 + fmod(fi * 0.003, 0.016)), 1.0) * w
			var sy: float = fmod(1.0 - fmod(fi * 0.271828 + _t * (0.020 + fmod(fi * 0.005, 0.020)), 1.0), 1.0) * h
			var twinkle: float = 0.42 + 0.58 * sin(_t * (2.1 + fmod(fi, 2.8)) + fi * 1.9)
			var r: float = 1.4 + fmod(fi, 2.5)
			draw_circle(Vector2(sx, sy), r, Color(1.0, 0.88, 0.54, 0.28 * twinkle))
