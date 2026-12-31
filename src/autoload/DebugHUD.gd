extends CanvasLayer

## Living Realms v15.3.2 — Toggleable Black-Box Debug Overlay & Logger Autoload.
## Zero external assets. Tied to the existing FPS Overlay toggle.
## Uses Godot 4.8 OS.add_logger() to capture runtime script/engine errors safely.

const BREADCRUMB_PATH: String = "user://debug_breadcrumbs.json"
const MAX_BREADCRUMBS: int = 10
const MAX_SEEN_ERRORS: int = 64
const ERROR_TONE_COOLDOWN_MS: int = 3000
const UNCLEAN_AUTO_HIDE_SEC: float = 10.0


class BlackBoxLogger extends Logger:
	var owner_ref: WeakRef = null

	func _log_error(
		function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING or owner_ref == null:
			return
		var target: Object = owner_ref.get_ref()
		if target == null or not is_instance_valid(target):
			return
		var msg: String = rationale if not rationale.is_empty() else code
		var short_file: String = file.get_file() if not file.is_empty() else function
		if short_file.is_empty():
			short_file = "engine"
		var loc: String = "%s:%d" % [short_file, line] if line > 0 else short_file
		target.call("_capture_error_threadsafe", msg.strip_edges(), loc, error_type)


var _logger: BlackBoxLogger = null
var _mutex: Mutex = Mutex.new()

# Thread-shared error state
var _pending_errors: Array[Dictionary] = []

# Main-thread error state
var _error_count: int = 0
var _last_error_msg: String = ""
var _last_error_loc: String = ""
var _seen_errors: Dictionary = {}
var _last_tone_ms: int = -ERROR_TONE_COOLDOWN_MS
var _banner_dismissed: bool = false

# Breadcrumb & unclean-exit state
var _breadcrumbs: Array[String] = []
var _prev_unclean_exit: bool = false
var _prev_last_action: String = ""
var _unclean_timer: float = 0.0
var _unclean_dismissed: bool = false

# Overlay state & weak refs (never keep freed worlds/arenas alive)
var _overlay_enabled: bool = false
var _arena_mode: bool = false
var _anchor_rect: Rect2 = Rect2(10.0, 92.0, 268.0, 26.0)
var _sim_ref: WeakRef = null
var _audio_ref: WeakRef = null
var _arena_ref: WeakRef = null
var _hb_phase: float = 0.0
var _text_timer: float = 0.0
var _world_frame_count: int = 0

# UI nodes
var _root: Control = null
var _err_banner: PanelContainer = null
var _err_lbl: Label = null
var _err_close_btn: Button = null
var _unclean_banner: PanelContainer = null
var _unclean_lbl: Label = null
var _unclean_close_btn: Button = null
var _strip_panel: PanelContainer = null
var _hb_dot: ColorRect = null
var _strip_lbl: Label = null
var _tone_player: AudioStreamPlayer = null


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_build_synth_tone()
	_load_and_mark_breadcrumbs_started()
	_logger = BlackBoxLogger.new()
	_logger.owner_ref = weakref(self)
	OS.add_logger(_logger)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_apply_layout):
		vp.size_changed.connect(_apply_layout)
	_apply_layout()


func _exit_tree() -> void:
	mark_clean_exit()
	if _logger != null:
		_logger.owner_ref = null
		OS.remove_logger(_logger)
		_logger = null
	if _tone_player != null and is_instance_valid(_tone_player):
		_tone_player.stop()
		_tone_player.stream = null
	_sim_ref = null
	_audio_ref = null
	_arena_ref = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		mark_clean_exit()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_write_breadcrumbs(false)


func _process(delta: float) -> void:
	_drain_pending_errors()

	if _unclean_banner != null and _unclean_banner.visible:
		_unclean_timer -= maxf(0.0, delta)
		if _unclean_timer <= 0.0:
			_unclean_banner.visible = false

	if not _overlay_enabled:
		return

	_world_frame_count += 1
	_hb_phase = fmod(_hb_phase + 0.35, 1.0)
	if _hb_dot != null:
		var pulse: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(_hb_phase * TAU))
		var base_col: Color = Color(1.0, 0.34, 0.30) if _error_count > 0 else (Color(1.0, 0.80, 0.28) if _arena_mode else Color(0.28, 0.96, 0.56))
		base_col.a = pulse
		_hb_dot.color = base_col

	_text_timer += maxf(0.0, delta)
	if _text_timer >= 0.20:
		_text_timer = 0.0
		_refresh_strip_text()


func _capture_error_threadsafe(msg: String, loc: String, error_type: int) -> void:
	_mutex.lock()
	if _pending_errors.size() < 32:
		_pending_errors.append({
			"msg": msg.left(180),
			"loc": loc.left(64),
			"type": error_type,
		})
	_mutex.unlock()


func _drain_pending_errors() -> void:
	var batch: Array[Dictionary] = []
	_mutex.lock()
	if not _pending_errors.is_empty():
		batch = _pending_errors.duplicate()
		_pending_errors.clear()
	_mutex.unlock()

	if batch.is_empty():
		return

	var play_tone: bool = false
	for item: Dictionary in batch:
		_error_count += 1
		var msg: String = str(item.get("msg", ""))
		var loc: String = str(item.get("loc", ""))
		_last_error_msg = msg
		_last_error_loc = loc
		_banner_dismissed = false
		var uniq_key: String = "%s|%s" % [loc, msg.left(80)]
		if not _seen_errors.has(uniq_key):
			if _seen_errors.size() >= MAX_SEEN_ERRORS:
				_seen_errors.clear()
			_seen_errors[uniq_key] = true
			play_tone = true

	if _err_lbl != null:
		var flat_msg: String = _last_error_msg.replace("\n", " ").replace("\r", " ")
		_err_lbl.text = "ERR #%d [%s] %s" % [_error_count, _last_error_loc, flat_msg]
	if _err_banner != null and not _banner_dismissed:
		_err_banner.visible = true
		_apply_layout()
	if play_tone:
		_try_play_error_tone()


func _try_play_error_tone() -> void:
	if _tone_player == null or _tone_player.stream == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	var now_ms: int = Time.get_ticks_msec()
	if (now_ms - _last_tone_ms) < ERROR_TONE_COOLDOWN_MS:
		return
	_last_tone_ms = now_ms
	_tone_player.play()


func _refresh_strip_text() -> void:
	if _strip_lbl == null:
		return
	var err_suffix: String = (" | E%d" % _error_count) if _error_count > 0 else ""
	var audio_blocked: int = 0
	if _audio_ref != null:
		var aud: Object = _audio_ref.get_ref()
		if aud != null and is_instance_valid(aud) and "cooldown_blocked_count" in aud:
			audio_blocked = int(aud.get("cooldown_blocked_count"))

	if _arena_mode:
		var phase_name: String = "IDLE"
		var a_frame: int = 0
		var vfx_cnt: int = 0
		var sfx_blk: int = audio_blocked
		if _arena_ref != null:
			var ar: Object = _arena_ref.get_ref()
			if ar != null and is_instance_valid(ar) and ar.has_method("get_debug_info"):
				var info: Dictionary = ar.call("get_debug_info")
				phase_name = str(info.get("phase_name", "IDLE"))
				a_frame = int(info.get("frame", 0))
				vfx_cnt = int(info.get("vfx", 0))
				sfx_blk += int(info.get("sfx_blocked", 0))
		_strip_lbl.text = "ARENA %s | F%d | VFX %d | SFXb %d%s" % [phase_name, a_frame, vfx_cnt, sfx_blk, err_suffix]
	else:
		var yr: int = 0
		var pop: int = 0
		var subs: int = 0
		var swim: int = 0
		if _sim_ref != null:
			var sm: Object = _sim_ref.get_ref()
			if sm != null and is_instance_valid(sm):
				if "year" in sm:
					yr = int(sm.get("year"))
				if sm.has_method("get_total_population"):
					pop = int(sm.call("get_total_population"))
				elif "total_population" in sm:
					pop = int(sm.get("total_population"))
				if "last_substeps" in sm:
					subs = int(sm.get("last_substeps"))
				if sm.has_method("get_swimming_agent_count"):
					swim = int(sm.call("get_swimming_agent_count"))
		_strip_lbl.text = "WORLD Y%d | P%d | Sub %d | Swim %d%s" % [yr, pop, subs, swim, err_suffix]


func set_context(sim_obj: Object, audio_obj: Object, arena_obj: Object = null) -> void:
	_sim_ref = weakref(sim_obj) if sim_obj != null else null
	_audio_ref = weakref(audio_obj) if audio_obj != null else null
	if arena_obj != null:
		_arena_ref = weakref(arena_obj)


func set_arena_ref(arena_obj: Object) -> void:
	_arena_ref = weakref(arena_obj) if arena_obj != null else null


func set_arena_mode(in_arena: bool) -> void:
	_arena_mode = in_arena
	_text_timer = 1.0
	_apply_layout()
	if _overlay_enabled:
		_refresh_strip_text()


func set_overlay_enabled(enabled: bool) -> void:
	_overlay_enabled = enabled
	if _strip_panel != null:
		_strip_panel.visible = enabled
	if enabled:
		_text_timer = 1.0
		_apply_layout()
		_refresh_strip_text()


func set_anchor_rect(rect: Rect2) -> void:
	_anchor_rect = rect
	_apply_layout()


func dismiss_error_banner() -> void:
	_banner_dismissed = true
	if _err_banner != null:
		_err_banner.visible = false
	_apply_layout()


func dismiss_unclean_banner() -> void:
	_unclean_dismissed = true
	if _unclean_banner != null:
		_unclean_banner.visible = false


func record_action(action_name: String) -> void:
	var clean_tag: String = action_name.strip_edges().left(32)
	if clean_tag.is_empty():
		return
	var entry: String = "%s@%ds" % [clean_tag, int(Time.get_ticks_msec() / 1000)]
	_breadcrumbs.append(entry)
	while _breadcrumbs.size() > MAX_BREADCRUMBS:
		_breadcrumbs.remove_at(0)
	_write_breadcrumbs(false)


func mark_clean_exit() -> void:
	_write_breadcrumbs(true)


func get_error_count() -> int:
	return _error_count


func get_last_error() -> Dictionary:
	return {"count": _error_count, "loc": _last_error_loc, "msg": _last_error_msg}


func get_breadcrumbs() -> Array[String]:
	return _breadcrumbs.duplicate()


func has_unclean_prev_exit() -> bool:
	return _prev_unclean_exit


func _load_and_mark_breadcrumbs_started() -> void:
	_prev_unclean_exit = false
	_prev_last_action = ""
	_breadcrumbs.clear()
	if FileAccess.file_exists(BREADCRUMB_PATH):
		var f: FileAccess = FileAccess.open(BREADCRUMB_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				var d: Dictionary = parsed as Dictionary
				var raw_acts: Variant = d.get("actions", [])
				if raw_acts is Array:
					for a_v in (raw_acts as Array):
						_breadcrumbs.append(str(a_v).left(48))
				while _breadcrumbs.size() > MAX_BREADCRUMBS:
					_breadcrumbs.remove_at(0)
				if not bool(d.get("clean_exit", true)):
					_prev_unclean_exit = true
					_prev_last_action = _breadcrumbs[_breadcrumbs.size() - 1] if not _breadcrumbs.is_empty() else "unknown"
	_write_breadcrumbs(false)
	if _prev_unclean_exit and _unclean_banner != null and _unclean_lbl != null and not _unclean_dismissed:
		_unclean_lbl.text = "Prev run ended uncleanly (last: %s)" % _prev_last_action
		_unclean_banner.visible = true
		_unclean_timer = UNCLEAN_AUTO_HIDE_SEC


func _write_breadcrumbs(clean_exit: bool) -> void:
	var f: FileAccess = FileAccess.open(BREADCRUMB_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"clean_exit": clean_exit, "actions": _breadcrumbs}))
	f.flush()
	f.close()


func _get_safe_insets(vp_size: Vector2) -> Dictionary:
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var pad_l: float = 10.0
	var pad_r: float = 10.0
	var pad_t: float = 8.0
	if win_sz.x > 0 and win_sz.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var sx: float = vp_size.x / float(win_sz.x)
		var sy: float = vp_size.y / float(win_sz.y)
		pad_l = maxf(pad_l, float(safe.position.x) * sx + 4.0)
		pad_t = maxf(pad_t, float(safe.position.y) * sy + 4.0)
		pad_r = maxf(pad_r, float(win_sz.x - safe.end.x) * sx + 4.0)
	return {"left": pad_l, "right": pad_r, "top": pad_t}


var _arena_strip_top_override: float = -1.0


func set_arena_strip_top(top_y: float) -> void:
	_arena_strip_top_override = top_y
	_apply_layout()


func _apply_layout() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	var insets: Dictionary = _get_safe_insets(vp_size)
	var pad_l: float = float(insets["left"])
	var pad_r: float = float(insets["right"])
	var pad_t: float = float(insets["top"])
	var banner_w: float = clampf(vp_size.x - pad_l - pad_r, 220.0, 760.0)
	var bx: float = (vp_size.x - banner_w) * 0.5
	bx = clampf(bx, pad_l, maxf(pad_l, vp_size.x - pad_r - banner_w))

	var next_y: float = pad_t
	if _err_banner != null:
		_err_banner.position = Vector2(bx, next_y)
		_err_banner.size = Vector2(banner_w, 42.0)
		if _err_banner.visible:
			next_y += 46.0
	if _unclean_banner != null:
		# Place cleanly below RealmRibbon on left (never over TopCenterPill speed controls or Arena HP/clock!)
		var ub_w: float = minf(banner_w * 0.56, 420.0)
		var ub_x: float = pad_l
		var ub_y: float = maxf(pad_t + 206.0, _arena_strip_top_override) if _arena_mode else (pad_t + 72.0)
		if _err_banner != null and _err_banner.visible:
			ub_y = maxf(ub_y, _err_banner.position.y + _err_banner.size.y + 4.0)
		ub_y = minf(ub_y, maxf(pad_t + 8.0, vp_size.y - 120.0))
		_unclean_banner.position = Vector2(clampf(ub_x, pad_l, maxf(pad_l, vp_size.x - pad_r - ub_w)), ub_y)
		_unclean_banner.size = Vector2(ub_w, 38.0)

	if _strip_panel != null:
		var sx: float = pad_l if _arena_mode else _anchor_rect.position.x
		# Keep Arena debug strip cleanly BELOW Team A HP bar & 4 stacked strips even on notched phones (pad_t >= 44px)!
		var arena_safe_y: float = maxf(_arena_strip_top_override, pad_t + 206.0)
		arena_safe_y = minf(arena_safe_y, maxf(pad_t + 8.0, vp_size.y - 104.0))
		var sy: float = arena_safe_y if _arena_mode else (_anchor_rect.position.y + _anchor_rect.size.y + 4.0)
		var sw: float = 304.0 if _arena_mode else maxf(284.0, _anchor_rect.size.x)
		if _err_banner != null and _err_banner.visible and sy < _err_banner.position.y + _err_banner.size.y + 4.0:
			sy = _err_banner.position.y + _err_banner.size.y + 4.0
		_strip_panel.position = Vector2(clampf(sx, pad_l, maxf(pad_l, vp_size.x - pad_r - sw)), sy)
		_strip_panel.size = Vector2(sw, 24.0)


func _make_box_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "DebugHUDRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var body_font: Font = PixelTheme.get_body_font() if PixelTheme != null else null

	# Thin dismissible red error banner
	_err_banner = PanelContainer.new()
	_err_banner.visible = false
	_err_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_err_banner.add_theme_stylebox_override("panel", _make_box_style(Color(0.38, 0.06, 0.06, 0.94), Color(0.95, 0.34, 0.30, 0.95)))
	var erow := HBoxContainer.new()
	erow.add_theme_constant_override("separation", 6)
	_err_lbl = Label.new()
	_err_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_err_lbl.clip_text = true
	_err_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_err_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_err_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.88))
	if body_font != null:
		_err_lbl.add_theme_font_override("font", body_font)
	erow.add_child(_err_lbl)
	_err_close_btn = Button.new()
	_err_close_btn.text = "X"
	_err_close_btn.flat = true
	_err_close_btn.custom_minimum_size = Vector2(40.0, 40.0)
	_err_close_btn.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_err_close_btn.add_theme_color_override("font_color", Color(1.0, 0.84, 0.80))
	_err_close_btn.pressed.connect(dismiss_error_banner)
	erow.add_child(_err_close_btn)
	_err_banner.add_child(erow)
	_root.add_child(_err_banner)

	# One-line unclean previous run notice (Royal Obsidian & Burnished Gold)
	_unclean_banner = PanelContainer.new()
	_unclean_banner.visible = false
	_unclean_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_unclean_banner.add_theme_stylebox_override("panel", _make_box_style(Color(0.082, 0.068, 0.055, 0.90), Color(0.84, 0.65, 0.30, 0.88)))
	var urow := HBoxContainer.new()
	urow.add_theme_constant_override("separation", 6)
	_unclean_lbl = Label.new()
	_unclean_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unclean_lbl.clip_text = true
	_unclean_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_unclean_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_unclean_lbl.add_theme_color_override("font_color", Color(0.95, 0.84, 0.56))
	if body_font != null:
		_unclean_lbl.add_theme_font_override("font", body_font)
	urow.add_child(_unclean_lbl)
	_unclean_close_btn = Button.new()
	_unclean_close_btn.text = "X"
	_unclean_close_btn.flat = true
	_unclean_close_btn.custom_minimum_size = Vector2(36.0, 32.0)
	_unclean_close_btn.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_unclean_close_btn.add_theme_color_override("font_color", Color(0.95, 0.84, 0.56))
	_unclean_close_btn.pressed.connect(dismiss_unclean_banner)
	urow.add_child(_unclean_close_btn)
	_unclean_banner.add_child(urow)
	_root.add_child(_unclean_banner)

	# Compact diagnostic strip directly under FpsChip + heartbeat dot
	_strip_panel = PanelContainer.new()
	_strip_panel.visible = false
	_strip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.082, 0.068, 0.058, 0.90), Color(0.784, 0.608, 0.294, 0.86)))
	var srow := HBoxContainer.new()
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srow.add_theme_constant_override("separation", 5)
	_hb_dot = ColorRect.new()
	_hb_dot.custom_minimum_size = Vector2(6.0, 6.0)
	_hb_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hb_dot.color = Color(0.28, 0.96, 0.56, 1.0)
	_hb_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srow.add_child(_hb_dot)
	_strip_lbl = Label.new()
	_strip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strip_lbl.clip_text = true
	_strip_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_strip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_strip_lbl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.86))
	if body_font != null:
		_strip_lbl.add_theme_font_override("font", body_font)
	_strip_lbl.text = "WORLD Y0 | P0 | Sub 0 | Swim 0"
	srow.add_child(_strip_lbl)
	_strip_panel.add_child(srow)
	_root.add_child(_strip_panel)


func _build_synth_tone() -> void:
	_tone_player = AudioStreamPlayer.new()
	_tone_player.volume_db = -14.0
	var sample_rate: int = 22050
	var num_samples: int = int(sample_rate * 0.09)
	var data := PackedByteArray()
	data.resize(num_samples * 2)
	var phase: float = 0.0
	for i in range(num_samples):
		var t: float = float(i) / float(num_samples)
		var freq: float = lerpf(520.0, 340.0, t)
		phase += TAU * freq / float(sample_rate)
		var env: float = (1.0 - t) * minf(1.0, t * 18.0)
		var s: int = clampi(int(round(sin(phase) * env * 0.22 * 32767.0)), -32768, 32767)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	_tone_player.stream = wav
	add_child(_tone_player)
