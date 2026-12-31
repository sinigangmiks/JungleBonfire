class_name SplashLoadingOverlay
extends CanvasLayer

## Living Realms v16.0.0 — Contextual Cinematic Loading Overlay & Scene Curtains.
## Supports 4 painted splash contexts ("title", "new_world", "load_world", "coliseum") with
## contextual chronicler tip pools, rising golden embers (single Control._draw() batch),
## rotating brass crest, beveled 9-slice progress bar, and crisp 0.22s fade transitions.

signal dismissed()

const SPLASH_PATH: String = "res://assets/branding/splash_bg.png"
const CONTEXT_SPLASH_PATHS: Dictionary = {
	"title": "res://assets/branding/splash_bg.png",
	"new_world": "res://assets/branding/splash_worldgen.png",
	"load_world": "res://assets/branding/splash_voyage.png",
	"coliseum": "res://assets/branding/splash_coliseum.png",
	"war": "res://assets/branding/splash_war_realm.png",
}
const CREST_PATH: String = "res://assets/ui_frames/emblem_crest.png"
const SLOW_HINT_DELAY: float = 6.0
const WARMUP_HIDDEN_FRAMES: int = 3
const WARMUP_SMOOTH_FRAMES: int = 2
const WARMUP_SMOOTH_MAX_DT: float = 0.035
const WARMUP_MAX_WAIT_SEC: float = 0.55
const REVEAL_DURATION_SEC: float = 0.24
const CURTAIN_IN_DURATION_SEC: float = 0.22
const REVEAL_END_SCALE: float = 1.0
const EMBER_COUNT: int = 18

const GAMEPLAY_TIPS: Array[String] = [
	"The Chronicler sharpens the quill as new borders are inked...",
	"Tap Action in the realm to leap straight into live sieges & battles.",
	"Curved roads boost traveler & caravan speed across the continent.",
	"Volcanic ash enriches nearby farmland for two golden years.",
	"Before the first kings quarreled, the ash-stone roads were already warm.",
	"Every grain of Coliseum sand remembers an empire's pride falling.",
	"Tap any hero or villager to inspect traits, ambitions & relics.",
]

const NEW_WORLD_TIPS: Array[String] = [
	"Every empire awakens with a Cultural Doctrine shaping its politics & warcraft.",
	"Sovereigns guide stability and loyalty — watch council moods as realms expand.",
	"Tap any empire or hero to inspect doctrines, ranks, traits & relics.",
	"Ascend promising captains into champions to tip the balance of a continent.",
	"Volcanic ash enriches nearby farmland for two golden years after an eruption.",
	"Curved roads accelerate caravans, messengers & marching armies across realms.",
]

const LOAD_WORLD_TIPS: Array[String] = [
	"Open the Chronicle Archive to search wars, wonders & fallen dynasties.",
	"Trade fleets and coastal ships link distant ports across sunlit seas.",
	"Tap any active War in the Realms drawer to leap straight to the war front.",
	"Each passing Era shifts growth, warfare, diplomacy & hero ascension rates.",
	"Realms auto-save cleanly to your active slot so every chronicle endures.",
]

const COLISEUM_TIPS: Array[String] = [
	"Timed parries shatter incoming strikes and expose foes to devastating counters.",
	"Breaking an opponent's poise opens a golden window for heavy finishers.",
	"Empire Cultural Doctrines grant distinct fighting styles inside the Grand Arena.",
	"In squad clashes, surviving captains rally behind their banner when allies fall.",
	"Victory decrees echo back into the living continent as prestige, peace or war.",
]

class _EmberField extends Control:
	var particles: Array[Dictionary] = []
	var elapsed: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in range(EMBER_COUNT):
			var seed_f: float = float(i) * 1.6180339
			particles.append({
				"x": fmod(seed_f * 0.73, 1.0),
				"y": fmod(seed_f * 0.41, 1.0),
				"spd": 0.032 + fmod(seed_f * 0.19, 0.048),
				"sway": 0.008 + fmod(seed_f * 0.11, 0.014),
				"r": 1.3 + fmod(seed_f * 0.9, 1.7),
				"phase": seed_f * 3.1,
			})

	func step(dt: float) -> void:
		elapsed += dt
		for p: Dictionary in particles:
			var ny: float = float(p["y"]) - float(p["spd"]) * dt
			if ny < -0.04:
				ny = 1.04
			p["y"] = ny
		queue_redraw()

	func _draw() -> void:
		var w: float = maxf(1.0, size.x)
		var h: float = maxf(1.0, size.y)
		for p: Dictionary in particles:
			var y_f: float = float(p["y"])
			var ph: float = float(p["phase"])
			# Calm steady diagonal drift with gentle alpha fade (zero jitter wobble!)
			var x_f: float = fposmod(float(p["x"]) + (1.0 - y_f) * 0.04, 1.0)
			var fade: float = clampf(sin(clampf(y_f, 0.0, 1.0) * PI), 0.0, 1.0) * 0.62
			var col := Color(0.90, 0.72, 0.42, fade * 0.54)
			var r: float = float(p["r"])
			draw_circle(Vector2(x_f * w, y_f * h), r, col)

var _root: Control = null
var _bg_rect: TextureRect = null
var _embers: _EmberField = null
var _crest: TextureRect = null
var _stack: VBoxContainer = null
var _bar_case: PanelContainer = null
var _info_row: HBoxContainer = null
var _fill_bar: TextureRect = null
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
var _has_shown_once: bool = false
var _active: bool = false
var _revealing: bool = false
var _warmup_gen: int = 0
var _context: String = "title"
var _tex_cache: Dictionary = {}


func _init() -> void:
	layer = 40
	visible = false


func _exit_tree() -> void:
	_warmup_gen += 1
	_revealing = false
	_kill_fade_tween()
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_apply_responsive_layout):
		vp.size_changed.disconnect(_apply_responsive_layout)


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

	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = UITheme.COL_OBSIDIAN
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(base)

	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_context_art()
	_root.add_child(_bg_rect)

	_embers = _EmberField.new()
	_embers.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_embers)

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
	grad.set_color(0, Color(0.06, 0.07, 0.04, 0.0))
	grad.add_point(0.50, Color(0.06, 0.07, 0.04, 0.62))
	grad.set_color(grad.get_point_count() - 1, Color(0.06, 0.07, 0.04, 0.94))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	scrim.texture = gtex
	_root.add_child(scrim)

	var stack := VBoxContainer.new()
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.anchor_top = 1.0
	stack.anchor_bottom = 1.0
	stack.offset_left = -310.0
	stack.offset_right = 310.0
	stack.offset_top = -420.0
	stack.offset_bottom = -28.0
	stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 8)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack = stack
	_root.add_child(stack)

	var crest_tex: Texture2D = UITheme.get_royal_crest_tex()
	if crest_tex == null and ResourceLoader.exists(CREST_PATH):
		crest_tex = load(CREST_PATH) as Texture2D
	if crest_tex != null:
		_crest = TextureRect.new()
		_crest.texture = crest_tex
		_crest.custom_minimum_size = Vector2(72, 72)
		_crest.pivot_offset = Vector2(36, 36)
		_crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_crest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(_crest)

	var title := Label.new()
	title.text = "LIVING REALMS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UITheme.get_display_font_bold())
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
	title.add_theme_color_override("font_shadow_color", Color(0.03, 0.03, 0.02, 0.92))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(title)

	var div: TextureRect = UITheme.make_divider(200.0)
	div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(div)

	# Clean 4-sided stone & gold inset plate framing loading bar, status, percentage & tip
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UITheme.make_slice_box("inset_card", 22.0, 14.0))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(plate)

	var plate_vb := VBoxContainer.new()
	plate_vb.add_theme_constant_override("separation", 6)
	plate_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(plate_vb)

	# Beveled 9-slice progress bar casing with textured gold enamel fill
	var bar_case := PanelContainer.new()
	bar_case.custom_minimum_size = Vector2(440, 40)
	bar_case.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_case.add_theme_stylebox_override("panel", UITheme.make_loading_bar_casing())
	bar_case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_case = bar_case
	plate_vb.add_child(bar_case)

	_bar_inner = Control.new()
	_bar_inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_inner.clip_contents = true
	_bar_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_case.add_child(_bar_inner)

	_fill_bar = TextureRect.new()
	_fill_bar.anchor_left = 0.0
	_fill_bar.anchor_top = 0.0
	_fill_bar.anchor_bottom = 1.0
	_fill_bar.anchor_right = 0.03
	_fill_bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fill_bar.stretch_mode = TextureRect.STRETCH_SCALE
	_fill_bar.texture = UITheme.get_slice_tex("fury_fill_gold")
	_fill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_inner.add_child(_fill_bar)

	var info_row := HBoxContainer.new()
	info_row.custom_minimum_size = Vector2(440, 24)
	info_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_row = info_row
	plate_vb.add_child(info_row)

	_status_lbl = Label.new()
	_status_lbl.text = "Awakening the Realm..."
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_status_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_status_lbl.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_status_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_pct_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_pct_lbl.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
	_pct_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_row.add_child(_pct_lbl)

	_tip_lbl = Label.new()
	var init_tips: Array[String] = _get_active_tips()
	_tip_lbl.text = init_tips[0] if not init_tips.is_empty() else GAMEPLAY_TIPS[0]
	_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_lbl.add_theme_font_override("font", UITheme.get_ui_font())
	_tip_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_tip_lbl.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
	_tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_vb.add_child(_tip_lbl)

	_slow_hint_lbl = Label.new()
	_slow_hint_lbl.text = "This can take a few seconds on first launch"
	_slow_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slow_hint_lbl.add_theme_font_override("font", UITheme.get_ui_font())
	_slow_hint_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_slow_hint_lbl.add_theme_color_override("font_color", Color(0.73, 0.68, 0.57, 0.72))
	_slow_hint_lbl.modulate.a = 0.0
	_slow_hint_lbl.visible = false
	_slow_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_vb.add_child(_slow_hint_lbl)

	var ver := Label.new()
	ver.text = "v" + GameConstants.APP_VERSION
	ver.anchor_left = 1.0
	ver.anchor_right = 1.0
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = -96.0
	ver.offset_top = -30.0
	ver.offset_right = -14.0
	ver.offset_bottom = -8.0
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.add_theme_font_override("font", UITheme.get_ui_font())
	ver.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	ver.add_theme_color_override("font_color", Color(0.84, 0.79, 0.69, 0.60))
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(ver)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_apply_responsive_layout):
		vp.size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func _apply_responsive_layout() -> void:
	if _stack == null:
		return
	var vp_w: float = 960.0
	var vp: Viewport = get_viewport()
	if vp != null:
		var vs: Vector2 = vp.get_visible_rect().size
		if vs.x > 1.0:
			vp_w = vs.x
	var stack_w: float = clampf(minf(620.0, vp_w - 48.0), 220.0, 620.0)
	_stack.offset_left = -stack_w * 0.5
	_stack.offset_right = stack_w * 0.5
	var bar_w: float = clampf(minf(440.0, stack_w - 16.0), 180.0, 440.0)
	if _bar_case != null:
		_bar_case.custom_minimum_size = Vector2(bar_w, 40.0)
	if _info_row != null:
		_info_row.custom_minimum_size = Vector2(bar_w, 24.0)


func _kill_fade_tween() -> void:
	if _fade_tw != null and is_instance_valid(_fade_tw):
		_fade_tw.kill()
	_fade_tw = null


func _normalize_context(ctx: String) -> String:
	var norm: String = ctx.strip_edges().to_lower()
	if CONTEXT_SPLASH_PATHS.has(norm):
		return norm
	return "title"


func _get_active_tips() -> Array[String]:
	match _context:
		"new_world":
			return NEW_WORLD_TIPS
		"load_world":
			return LOAD_WORLD_TIPS
		"coliseum":
			return COLISEUM_TIPS
		_:
			return GAMEPLAY_TIPS


func _load_context_tex(ctx: String) -> Texture2D:
	if _tex_cache.has(ctx):
		return _tex_cache[ctx] as Texture2D
	var path: String = str(CONTEXT_SPLASH_PATHS.get(ctx, SPLASH_PATH))
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and path != SPLASH_PATH and ResourceLoader.exists(SPLASH_PATH):
		tex = load(SPLASH_PATH) as Texture2D
	_tex_cache[ctx] = tex
	return tex


func _apply_context_art() -> void:
	if _bg_rect == null:
		return
	var tex: Texture2D = _load_context_tex(_context)
	if tex != null:
		_bg_rect.texture = tex


func set_context(ctx: String) -> void:
	var norm: String = _normalize_context(ctx)
	var changed: bool = (norm != _context)
	_context = norm
	_apply_context_art()
	var tips: Array[String] = _get_active_tips()
	if changed:
		_tip_idx = 0
		_tip_t = 0.0
	elif not tips.is_empty():
		_tip_idx = posmod(_tip_idx, tips.size())
	if _tip_lbl != null and not tips.is_empty():
		_tip_lbl.text = tips[_tip_idx]


func get_context() -> String:
	return _context


func set_progress(pct: float, status: String) -> void:
	_target_pct = maxf(_target_pct, clampf(pct, 0.0, 1.0))
	if _status_lbl != null:
		_status_lbl.text = status
	_apply_bar()


func snap_visible(status: String = "Forging a New Realm...", ctx: String = "") -> void:
	_warmup_gen += 1
	_revealing = false
	_kill_fade_tween()
	if not ctx.is_empty():
		set_context(ctx)
	else:
		_apply_context_art()
	_active = true
	_target_pct = 0.04
	_shown_pct = 0.04
	_elapsed = 0.0
	_tip_t = 0.0
	var tips: Array[String] = _get_active_tips()
	if _has_shown_once and not tips.is_empty():
		_tip_idx = posmod(_tip_idx + 1, tips.size())
	else:
		_tip_idx = 0
		_has_shown_once = true
	visible = true
	_apply_responsive_layout()
	if _root != null:
		_root.visible = true
		_root.modulate.a = 1.0
		_root.mouse_filter = Control.MOUSE_FILTER_STOP
	if _status_lbl != null:
		_status_lbl.text = status
	if _tip_lbl != null and not tips.is_empty():
		_tip_lbl.text = tips[_tip_idx]
	if _slow_hint_lbl != null:
		_slow_hint_lbl.modulate.a = 0.0
	if _bg_rect != null:
		_bg_rect.scale = Vector2.ONE
		_bg_rect.position = Vector2.ZERO
	if _crest != null:
		_crest.rotation = 0.0
	_apply_bar()


func play_curtain(ctx: String, status: String, on_midpoint: Callable = Callable(), hold_sec: float = 0.06) -> void:
	_warmup_gen += 1
	var my_gen: int = _warmup_gen
	_revealing = false
	_kill_fade_tween()
	set_context(ctx)
	_active = true
	_target_pct = 0.55
	_shown_pct = 0.55
	_elapsed = 0.0
	_tip_t = 0.0
	var tips: Array[String] = _get_active_tips()
	if not tips.is_empty():
		_tip_idx = posmod(_tip_idx + 1, tips.size())
		if _tip_lbl != null:
			_tip_lbl.text = tips[_tip_idx]
	visible = true
	_apply_responsive_layout()
	if _status_lbl != null:
		_status_lbl.text = status
	if _slow_hint_lbl != null:
		_slow_hint_lbl.modulate.a = 0.0
	if _bg_rect != null:
		_bg_rect.scale = Vector2.ONE
		_bg_rect.position = Vector2.ZERO
	if _crest != null:
		_crest.rotation = 0.0
	_apply_bar()
	if _root == null or not is_inside_tree():
		if on_midpoint.is_valid():
			on_midpoint.call()
		_active = false
		visible = false
		dismissed.emit()
		return
	_root.visible = true
	_root.modulate.a = 0.0
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade_tw.tween_property(_root, "modulate:a", 1.0, CURTAIN_IN_DURATION_SEC)
	_fade_tw.tween_callback(func() -> void:
		if not is_inside_tree() or my_gen != _warmup_gen:
			return
		_fade_tw = null
		_target_pct = 1.0
		_shown_pct = 1.0
		_apply_bar()
		if on_midpoint.is_valid():
			on_midpoint.call()
		if not is_inside_tree() or my_gen != _warmup_gen:
			return
		_revealing = true
		if hold_sec > 0.005:
			_fade_tw = create_tween()
			_fade_tw.tween_interval(hold_sec)
			_fade_tw.tween_callback(func() -> void:
				if not is_inside_tree() or my_gen != _warmup_gen:
					return
				_fade_tw = null
				_start_reveal_tween()
			)
		else:
			_start_reveal_tween()
	)


func snap_curtain_reveal(ctx: String, status: String, hold_frames: int = 2) -> void:
	snap_visible(status, ctx)
	_target_pct = 1.0
	_shown_pct = 1.0
	_apply_bar()
	var my_gen: int = _warmup_gen
	_revealing = true
	var st: SceneTree = get_tree()
	if st != null and is_inside_tree():
		for _i in range(maxi(1, hold_frames)):
			await st.process_frame
			if not is_inside_tree() or my_gen != _warmup_gen or not _active:
				return
	if not is_inside_tree() or my_gen != _warmup_gen or not _active:
		return
	_start_reveal_tween()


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
		var start_usec: int = Time.get_ticks_usec()
		for _i in range(WARMUP_HIDDEN_FRAMES):
			await st.process_frame
			if not is_inside_tree() or my_gen != _warmup_gen or not _active:
				return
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
	_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade_tw.tween_property(_root, "modulate:a", 0.0, REVEAL_DURATION_SEC)
	_fade_tw.tween_callback(func() -> void:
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
	# Serene steady painted backdrop & royal crest (zero scale wobble or rotation!)
	if _bg_rect != null:
		_bg_rect.scale = Vector2.ONE
	if _crest != null:
		_crest.rotation = 0.0
		_crest.modulate.a = 0.88 + 0.12 * (0.5 + 0.5 * sin(_elapsed * 1.4))
	if _embers != null:
		_embers.step(dt)
	if _slow_hint_lbl != null and _elapsed >= SLOW_HINT_DELAY:
		_slow_hint_lbl.visible = true
		_slow_hint_lbl.modulate.a = clampf((_elapsed - SLOW_HINT_DELAY) / 0.8, 0.0, 1.0)
	if not _revealing:
		_tip_t += dt
		if _tip_t >= 3.2:
			_tip_t = 0.0
			var tips: Array[String] = _get_active_tips()
			if not tips.is_empty():
				_tip_idx = posmod(_tip_idx + 1, tips.size())
				if _tip_lbl != null:
					_tip_lbl.text = tips[_tip_idx]
	if _shown_pct < _target_pct:
		_shown_pct = minf(_target_pct, _shown_pct + maxf(dt * 1.8, (_target_pct - _shown_pct) * dt * 8.0))
		_apply_bar()


func _apply_bar() -> void:
	if _fill_bar != null:
		_fill_bar.anchor_right = clampf(_shown_pct, 0.03, 1.0)
	if _pct_lbl != null:
		_pct_lbl.text = "%d%%" % int(round(_shown_pct * 100.0))
