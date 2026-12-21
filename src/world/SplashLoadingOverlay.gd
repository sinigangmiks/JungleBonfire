class_name SplashLoadingOverlay
extends CanvasLayer

## Living Realms v15.2.1 — Static Opaque Hidden-Render Shader Warmup Splash.
## Keeps splash artwork rock-steady (alpha=1.0, scale=1.0) with a slim gold hairline
## progress bar and Cinzel boot captions while the live world renders behind it to
## compile Android GLES3 shaders and upload chunk textures, then performs a silky
## 0.65s TRANS_CUBIC EASE_OUT drift (1.00 -> 1.035) + alpha crossfade straight into
## the pre-baked Illuminated Atlas title screen.

signal dismissed()

const SPLASH_PATH: String = "res://assets/branding/splash_bg.png"
const CREST_PATH: String = "res://assets/ui_frames/emblem_crest.png"
const SLOW_HINT_DELAY: float = 6.0
const WARMUP_HIDDEN_FRAMES: int = 3
const WARMUP_SMOOTH_FRAMES: int = 2
const WARMUP_SMOOTH_MAX_DT: float = 0.035
const WARMUP_MAX_WAIT_SEC: float = 0.60
const REVEAL_DURATION_SEC: float = 0.65
const REVEAL_END_SCALE: float = 1.035

const GAMEPLAY_TIPS: Array[String] = [
	"Tip: Tap Action to jump straight into live sieges & battles.",
	"Tip: Curved roads boost traveler & caravan speed by +35%.",
	"Tip: Volcanic ash enriches nearby farms for 2 golden years.",
	"Tip: Tap any city to throw a Feast, Recruit guards, or shift War.",
	"Tip: Tap any hero or villager to inspect traits & Bless them.",
	"Lore: Before the first kings quarreled, the ash-stone roads were already warm.",
	"Lore: Every Coliseum sand grain has witnessed an empire's pride fall.",
	"Dev Joke: We capped city growth because Year 30 looked like a housing crisis.",
	"Dev Joke: No villagers were permanently stranded in oceans during testing. Mostly.",
	"Dev Joke: The slime insists its Grand Final win was pure martial mastery.",
]

var _root: Control = null
var _bg_rect: TextureRect = null
var _crest: TextureRect = null
var _fill_bar: ColorRect = null
var _bar_inner: Control = null
var _status_lbl: Label = null
var _tip_lbl: Label = null
var _slow_hint_lbl: Label = null
var _pct_lbl: Label = null
var _fade_tw: Tween = null
var _target_pct: float = 0.0
var _shown_pct: float = 0.0
var _elapsed: float = 0.0
var _tip_idx: int = 0
var _tip_t: float = 0.0
var _active: bool = true
var _revealing: bool = false
var _warmup_gen: int = 0


func _init() -> void:
	layer = 40


func _exit_tree() -> void:
	_warmup_gen += 1
	_revealing = false
	_kill_fade_tween()


func _ready() -> void:
	_root = Control.new()
	_root.name = "SplashRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.clip_contents = true
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(func(ev: InputEvent) -> void:
		if _revealing and ((ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed) or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed)):
			_warmup_gen += 1
			_revealing = false
			_active = false
			_kill_fade_tween()
			visible = false
			_root.visible = false
			dismissed.emit()
	)
	add_child(_root)

	# Dark espresso base matching project.godot boot_splash/bg_color
	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = Color(0.05, 0.04, 0.04, 1.0)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(base)

	# Full-bleed static painted splash art matching project.godot boot_splash/stretch_mode=4 (covered aspect)
	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.offset_left = 0.0
	_bg_rect.offset_top = 0.0
	_bg_rect.offset_right = 0.0
	_bg_rect.offset_bottom = 0.0
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg_rect.scale = Vector2.ONE
	_bg_rect.position = Vector2.ZERO
	_bg_rect.pivot_offset = Vector2.ZERO
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SPLASH_PATH):
		_bg_rect.texture = load(SPLASH_PATH) as Texture2D
	_root.add_child(_bg_rect)

	# Atmospheric bottom gradient scrim for legible Cinzel captions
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
	grad.set_color(0, Color(0.030, 0.025, 0.020, 0.0))
	grad.add_point(0.50, Color(0.030, 0.025, 0.020, 0.58))
	grad.set_color(grad.get_point_count() - 1, Color(0.030, 0.025, 0.020, 0.92))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	scrim.texture = gtex
	_root.add_child(scrim)

	# Centered bottom hero stack
	var stack := VBoxContainer.new()
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.anchor_top = 1.0
	stack.anchor_bottom = 1.0
	stack.offset_left = -290.0
	stack.offset_right = 290.0
	stack.offset_top = -268.0
	stack.offset_bottom = -24.0
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 8)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(stack)

	if ResourceLoader.exists(CREST_PATH):
		_crest = TextureRect.new()
		_crest.texture = load(CREST_PATH) as Texture2D
		_crest.custom_minimum_size = Vector2(56, 56)
		_crest.pivot_offset = Vector2(28, 28)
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
	title.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	title.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.01, 0.90))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(title)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(180, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.color = Color(0.910, 0.722, 0.290, 0.48)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(rule)

	# Slim gold hairline progress track
	var bar_track := ColorRect.new()
	bar_track.custom_minimum_size = Vector2(420, 3)
	bar_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar_track.color = Color(0.96, 0.82, 0.46, 0.20)
	bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(bar_track)

	_bar_inner = Control.new()
	_bar_inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_inner.clip_contents = true
	_bar_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_track.add_child(_bar_inner)

	_fill_bar = ColorRect.new()
	_fill_bar.anchor_left = 0.0
	_fill_bar.anchor_top = 0.0
	_fill_bar.anchor_bottom = 1.0
	_fill_bar.anchor_right = 0.03
	_fill_bar.color = PixelTheme.COL_GOLD
	_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_inner.add_child(_fill_bar)

	# Cinzel boot caption + percentage row
	var info_row := HBoxContainer.new()
	info_row.custom_minimum_size = Vector2(420, 22)
	info_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(info_row)

	_status_lbl = Label.new()
	_status_lbl.text = "Awakening the Realm..."
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_override("font", PixelTheme.get_display_font())
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_status_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.add_theme_font_override("font", PixelTheme.get_display_font())
	_pct_lbl.add_theme_font_size_override("font_size", 12)
	_pct_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_pct_lbl)

	# Rotating concise gameplay tip (Crimson Pro)
	_tip_lbl = Label.new()
	_tip_lbl.text = GAMEPLAY_TIPS[0]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.add_theme_font_override("font", PixelTheme.get_body_font())
	_tip_lbl.add_theme_font_size_override("font_size", 12)
	_tip_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_tip_lbl)

	# Subtle slow-load patience hint (fades in after 6s)
	_slow_hint_lbl = Label.new()
	_slow_hint_lbl.text = "This can take a few seconds on first launch"
	_slow_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slow_hint_lbl.add_theme_font_override("font", PixelTheme.get_body_font())
	_slow_hint_lbl.add_theme_font_size_override("font_size", 11)
	_slow_hint_lbl.add_theme_color_override("font_color", Color(0.75, 0.72, 0.66, 0.72))
	_slow_hint_lbl.modulate.a = 0.0
	_slow_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_slow_hint_lbl)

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
	ver.add_theme_color_override("font_color", Color(0.84, 0.80, 0.74, 0.56))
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
		_shown_pct = maxf(_shown_pct, _target_pct * 0.78)
	_apply_bar()


func snap_visible(status: String = "Forging a New World...") -> void:
	_warmup_gen += 1
	_revealing = false
	_kill_fade_tween()
	_active = true
	_target_pct = 0.04
	_shown_pct = 0.04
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
	if _slow_hint_lbl != null:
		_slow_hint_lbl.modulate.a = 0.0
	if _bg_rect != null:
		_bg_rect.scale = Vector2.ONE
		_bg_rect.position = Vector2.ZERO
	_apply_bar()


func begin_reveal_after_warmup() -> void:
	await finish_with_warmup(get_tree())


func finish_with_warmup(tree: SceneTree = null) -> void:
	if not _active or _revealing:
		return
	_revealing = true
	_warmup_gen += 1
	var my_gen: int = _warmup_gen
	_target_pct = 1.0
	_shown_pct = 1.0
	if _status_lbl != null:
		_status_lbl.text = "Preparing the Atlas..."
	_apply_bar()

	var st: SceneTree = tree if tree != null else get_tree()
	if st != null:
		# 1. Render 3 full hidden frames so GLES3 compiles active shaders & uploads chunks behind opaque splash.
		var start_usec: int = Time.get_ticks_usec()
		for _i in range(WARMUP_HIDDEN_FRAMES):
			await st.process_frame
			if not is_inside_tree() or my_gen != _warmup_gen or not _active:
				return
		# 2. Wait for 2 consecutive smooth frames (delta <= 0.035s), capped at 0.6s max so slow/headless boots never hang.
		var smooth_streak: int = 0
		var last_usec: int = Time.get_ticks_usec()
		while smooth_streak < WARMUP_SMOOTH_FRAMES:
			var total_wait_sec: float = float(Time.get_ticks_usec() - start_usec) * 0.000001
			if total_wait_sec >= WARMUP_MAX_WAIT_SEC:
				break
			await st.process_frame
			if not is_inside_tree() or my_gen != _warmup_gen or not _active:
				return
			var now_usec: int = Time.get_ticks_usec()
			var frame_dt: float = float(now_usec - last_usec) * 0.000001
			last_usec = now_usec
			if frame_dt <= WARMUP_SMOOTH_MAX_DT:
				smooth_streak += 1
			else:
				smooth_streak = 0

	if not is_inside_tree() or my_gen != _warmup_gen or not _active:
		return
	_start_reveal_tween()


func dismiss() -> void:
	if not _active:
		return
	_warmup_gen += 1
	_revealing = true
	_target_pct = 1.0
	_shown_pct = 1.0
	_apply_bar()
	_start_reveal_tween()


func _start_reveal_tween() -> void:
	_kill_fade_tween()
	_active = false
	if _root == null:
		_revealing = false
		visible = false
		dismissed.emit()
		return
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _bg_rect != null:
		var bg_sz: Vector2 = _root.size if (_root != null and _root.size.x > 1.0 and _root.size.y > 1.0) else _bg_rect.size
		if bg_sz.x > 1.0 and bg_sz.y > 1.0:
			_bg_rect.pivot_offset = bg_sz * 0.5
		_bg_rect.scale = Vector2.ONE
		_bg_rect.position = Vector2.ZERO
	_fade_tw = create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade_tw.tween_property(_root, "modulate:a", 0.0, REVEAL_DURATION_SEC)
	if _bg_rect != null:
		_fade_tw.tween_property(_bg_rect, "scale", Vector2(REVEAL_END_SCALE, REVEAL_END_SCALE), REVEAL_DURATION_SEC)
	_fade_tw.chain().tween_callback(func() -> void:
		_fade_tw = null
		_revealing = false
		if _bg_rect != null:
			_bg_rect.scale = Vector2.ONE
			_bg_rect.position = Vector2.ZERO
		if _root != null:
			_root.visible = false
			_root.modulate.a = 1.0
		visible = false
		dismissed.emit()
	)


func _process(delta: float) -> void:
	if not visible:
		return
	var dt: float = minf(delta, 0.05)
	_elapsed += dt
	# Keep artwork strictly static (alpha=1.0, scale=1.0) during boot; reveal tween handles the silky drift.
	# Patience hint fade-in after 6s
	if _slow_hint_lbl != null and _elapsed >= SLOW_HINT_DELAY:
		_slow_hint_lbl.modulate.a = clampf((_elapsed - SLOW_HINT_DELAY) / 0.8, 0.0, 1.0)
	# Rotate tips every 3.0s while loading
	if not _revealing:
		_tip_t += dt
		if _tip_t >= 3.0:
			_tip_t = 0.0
			_tip_idx = posmod(_tip_idx + 1, GAMEPLAY_TIPS.size())
			if _tip_lbl != null:
				_tip_lbl.text = GAMEPLAY_TIPS[_tip_idx]
	if _shown_pct < _target_pct:
		_shown_pct = minf(_target_pct, _shown_pct + maxf(dt * 1.8, (_target_pct - _shown_pct) * dt * 8.0))
		_apply_bar()


func _apply_bar() -> void:
	if _fill_bar != null:
		_fill_bar.anchor_right = clampf(_shown_pct, 0.03, 1.0)
	if _pct_lbl != null:
		_pct_lbl.text = "%d%%" % int(round(_shown_pct * 100.0))
