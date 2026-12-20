class_name ColiseumModal
extends Control

## Living Realms v15.0.0 — Royal Cartographer Grand Coliseum Modal.
## Owns instantiating/freeing res://src/world/ColiseumArena.tscn inside an isolated
## 640x360 SubViewport so Coliseum camera zoom/shake never fights the main map camera.

signal coliseum_opened()
signal coliseum_closed(last_results: Array)
signal fallout_applied(result: Dictionary)

const ARENA_SCENE_PATH: String = "res://src/world/ColiseumArena.tscn"
const STAGE_W: int = 640
const STAGE_H: int = 360

var _sim: RealmWorldSim = null
var _atlas: AssetAtlas = null
var _audio: AudioSystem = null
var _built: bool = false
var _is_open: bool = false
var _in_arena: bool = false
var _speed_mult: float = 1.0
var _target_side: int = 1 # Default god intervention targets Fighter B (rival)
var _selected_mode: String = "1v1"
var _selected_stake: String = "relic_trophy"
var _pick_idx_a: int = 0
var _pick_idx_b: int = 1
var _kingdom_choices: Array[int] = []
var _bracket: Dictionary = {}
var _active_match: Dictionary = {}
var _arena_node: ColiseumArena = null
var _last_results: Array[Dictionary] = []
var _arena_scene_res: PackedScene = null
var _last_fallout_summary: Dictionary = {}
var _last_fallout_result: Dictionary = {}

# UI chrome refs
var _margin_wrap: MarginContainer = null
var _main_panel: PanelContainer = null
var _lobby_view: VBoxContainer = null
var _arena_view: VBoxContainer = null
var _fallout_view: VBoxContainer = null

# Lobby widgets
var _mode_btns: Dictionary = {}
var _stake_btns: Dictionary = {}
var _stake_desc_lbl: Label = null
var _lobby_note_lbl: Label = null
var _card_a_port: TextureRect = null
var _card_a_bar: ColorRect = null
var _card_a_name: Label = null
var _card_a_meta: Label = null
var _card_b_port: TextureRect = null
var _card_b_bar: ColorRect = null
var _card_b_name: Label = null
var _card_b_meta: Label = null

# Live Arena widgets
var _hud_a_port: TextureRect = null
var _hud_a_name: Label = null
var _hud_a_hp: ProgressBar = null
var _hud_a_hp_lbl: Label = null
var _hud_b_port: TextureRect = null
var _hud_b_name: Label = null
var _hud_b_hp: ProgressBar = null
var _hud_b_hp_lbl: Label = null
var _round_lbl: Label = null
var _timer_lbl: Label = null
var _speed_btn: Button = null
var _target_btn: Button = null
var _ticker_lbl: Label = null
var _sub_vp: SubViewport = null
var _sub_vpc: SubViewportContainer = null

# Fallout widgets
var _fallout_title: Label = null
var _fallout_port: TextureRect = null
var _fallout_bar: ColorRect = null
var _fallout_winner_lbl: Label = null
var _fallout_tag_lbl: Label = null
var _fallout_details_lbl: Label = null
var _fallout_bracket_lbl: Label = null
var _next_bout_btn: Button = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	_ensure_built()


func _process(_delta: float) -> void:
	if _in_arena and _arena_node != null and is_instance_valid(_arena_node):
		_refresh_arena_hud()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _built:
		_apply_safe_margins()


func setup(sim: RealmWorldSim, atlas: AssetAtlas, audio: AudioSystem) -> void:
	_sim = sim
	_atlas = atlas
	_audio = audio
	_ensure_built()
	_refresh_kingdom_choices()


func is_open() -> bool:
	return _is_open


func is_in_arena() -> bool:
	return _in_arena


func get_active_arena() -> ColiseumArena:
	if _arena_node != null and is_instance_valid(_arena_node):
		return _arena_node
	return null


func open_lobby() -> void:
	_ensure_built()
	_refresh_kingdom_choices()
	_teardown_arena()
	_apply_safe_margins()

	var was_open: bool = _is_open
	_is_open = true
	_in_arena = false
	visible = true
	_show_view("lobby")
	_refresh_lobby()
	_play_sfx("tap")
	if not was_open:
		coliseum_opened.emit()


func close_coliseum() -> void:
	_teardown_arena()
	if _atlas != null:
		_atlas.release_arena_cache()
	var results_copy: Array = _last_results.duplicate(true)
	var was_open: bool = _is_open
	_is_open = false
	_in_arena = false
	visible = false
	_play_sfx("tap")
	if was_open:
		coliseum_closed.emit(results_copy)


func launch_bout(mode: String, kid_a: int, kid_b: int, stake_id: String) -> bool:
	_ensure_built()
	_refresh_kingdom_choices()
	_apply_safe_margins()

	var norm_mode: String = mode.strip_edges().to_lower()
	if norm_mode != "1v1" and norm_mode != "4emp" and norm_mode != "8emp":
		norm_mode = "1v1"
	_selected_mode = norm_mode
	_selected_stake = stake_id if ColiseumSystem.STAKES.has(stake_id) else "relic_trophy"

	var seeds: Array[int] = []
	if kid_a >= 0:
		seeds.append(kid_a)
	if kid_b >= 0 and not seeds.has(kid_b):
		seeds.append(kid_b)
	for kc: int in _kingdom_choices:
		if not seeds.has(kc):
			seeds.append(kc)

	_bracket = ColiseumSystem.build_bracket(_sim, _selected_mode, seeds, _selected_stake, kid_a, kid_b)
	_last_results.clear()

	var was_open: bool = _is_open
	_is_open = true
	visible = true
	if not was_open:
		coliseum_opened.emit()

	return _start_current_bracket_match()


func _start_current_bracket_match() -> bool:
	if _bracket.is_empty():
		return false
	var matches: Array = _bracket.get("matches", []) as Array
	var midx: int = int(_bracket.get("current_match_idx", 0))
	if midx < 0 or midx >= matches.size():
		return false

	_active_match = (matches[midx] as Dictionary).duplicate(true)
	_active_match["mode"] = str(_bracket.get("mode", "1v1"))

	_teardown_arena()
	if _arena_scene_res == null and ResourceLoader.exists(ARENA_SCENE_PATH):
		_arena_scene_res = load(ARENA_SCENE_PATH) as PackedScene
	if _arena_scene_res == null:
		return false

	var inst: Node = _arena_scene_res.instantiate()
	if not (inst is ColiseumArena):
		if inst != null:
			inst.queue_free()
		return false

	_arena_node = inst as ColiseumArena
	_sub_vp.add_child(_arena_node)
	_arena_node.match_finished.connect(_on_arena_match_finished)
	_arena_node.intervention_triggered.connect(_on_arena_intervention)
	_arena_node.arena_log_event.connect(_on_arena_log_event)
	_arena_node.set_speed_mult(_speed_mult)
	_arena_node.setup_match(_active_match, _atlas, str(_active_match.get("stake_id", _selected_stake)))

	_in_arena = true
	_show_view("arena")
	_prepare_arena_hud()
	_refresh_arena_hud()
	_play_sfx("alert")
	return true


func _teardown_arena() -> void:
	_in_arena = false
	if _arena_node != null and is_instance_valid(_arena_node):
		if _arena_node.match_finished.is_connected(_on_arena_match_finished):
			_arena_node.match_finished.disconnect(_on_arena_match_finished)
		if _arena_node.intervention_triggered.is_connected(_on_arena_intervention):
			_arena_node.intervention_triggered.disconnect(_on_arena_intervention)
		if _arena_node.arena_log_event.is_connected(_on_arena_log_event):
			_arena_node.arena_log_event.disconnect(_on_arena_log_event)
		_arena_node.cleanup_arena()
		if _arena_node.get_parent() != null:
			_arena_node.get_parent().remove_child(_arena_node)
		_arena_node.queue_free()
	_arena_node = null
	if _sub_vp != null:
		for ch: Node in _sub_vp.get_children():
			_sub_vp.remove_child(ch)
			ch.queue_free()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	theme = PixelTheme.build_atlas_theme()

	# Full-screen dark espresso dimmer blocking map touch input
	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.035, 0.024, 0.016, 0.94)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dimmer)

	_margin_wrap = MarginContainer.new()
	_margin_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_margin_wrap)
	_apply_safe_margins()

	_main_panel = PanelContainer.new()
	_main_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_panel.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 14.0, 12.0))
	_margin_wrap.add_child(_main_panel)

	var root_stack := VBoxContainer.new()
	root_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_stack.add_theme_constant_override("separation", 8)
	_main_panel.add_child(root_stack)

	_build_lobby_view(root_stack)
	_build_arena_view(root_stack)
	_build_fallout_view(root_stack)
	_show_view("lobby")


func _apply_safe_margins() -> void:
	if _margin_wrap == null:
		return
	var pad_l: int = 16
	var pad_r: int = 16
	var pad_t: int = 12
	var pad_b: int = 12
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var vp: Viewport = get_viewport()
	if vp != null and win_sz.x > 0 and win_sz.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var vp_sz: Vector2 = vp.get_visible_rect().size
		var sx: float = vp_sz.x / float(win_sz.x)
		var sy: float = vp_sz.y / float(win_sz.y)
		pad_l = maxi(pad_l, int(ceilf(float(safe.position.x) * sx)) + 8)
		pad_t = maxi(pad_t, int(ceilf(float(safe.position.y) * sy)) + 6)
		pad_r = maxi(pad_r, int(ceilf(float(win_sz.x - safe.end.x) * sx)) + 8)
		pad_b = maxi(pad_b, int(ceilf(float(win_sz.y - safe.end.y) * sy)) + 6)
	_margin_wrap.add_theme_constant_override("margin_left", pad_l)
	_margin_wrap.add_theme_constant_override("margin_right", pad_r)
	_margin_wrap.add_theme_constant_override("margin_top", pad_t)
	_margin_wrap.add_theme_constant_override("margin_bottom", pad_b)


func _show_view(which: String) -> void:
	if _lobby_view != null:
		_lobby_view.visible = (which == "lobby")
	if _arena_view != null:
		_arena_view.visible = (which == "arena")
	if _fallout_view != null:
		_fallout_view.visible = (which == "fallout")


func _make_heading_label(text: String, font_sz: int, col: Color = PixelTheme.COL_GOLD_TEXT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", PixelTheme.get_display_font_bold())
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return lbl


func _make_btn(text: String, min_w: float = 96.0, min_h: float = 48.0, gold: bool = false) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(min_w, min_h)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	btn.add_theme_font_size_override("font_size", 13)
	if gold:
		btn.add_theme_stylebox_override("normal", PixelTheme.make_solid_gold_btn_box())
		btn.add_theme_stylebox_override("hover", PixelTheme.make_solid_gold_btn_box())
		btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK)
		btn.add_theme_color_override("font_hover_color", PixelTheme.COL_TEXT_DARK)
	return btn


func _build_lobby_view(parent: VBoxContainer) -> void:
	_lobby_view = VBoxContainer.new()
	_lobby_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_view.add_theme_constant_override("separation", 10)
	parent.add_child(_lobby_view)

	# Header row
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	_lobby_view.add_child(hdr)
	var title := _make_heading_label("THE GRAND COLISEUM", 20, PixelTheme.COL_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_top: Button = _make_btn("Close", 84.0, 48.0)
	close_top.pressed.connect(close_coliseum)
	hdr.add_child(close_top)

	# Mode selector
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_lobby_view.add_child(mode_row)
	for pair in [["1v1", "1v1 Duel"], ["4emp", "4-Empire Cup"], ["8emp", "8-Empire Cup"]]:
		var m_id: String = str(pair[0])
		var btn: Button = _make_btn(str(pair[1]), 136.0, 48.0)
		btn.pressed.connect(_on_select_mode.bind(m_id))
		mode_row.add_child(btn)
		_mode_btns[m_id] = btn

	# VS Fighter Cards
	var vs_row := HBoxContainer.new()
	vs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vs_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vs_row.add_theme_constant_override("separation", 12)
	_lobby_view.add_child(vs_row)

	var card_a: Dictionary = _build_fighter_card(vs_row, 0)
	_card_a_port = card_a["port"] as TextureRect
	_card_a_bar = card_a["bar"] as ColorRect
	_card_a_name = card_a["name"] as Label
	_card_a_meta = card_a["meta"] as Label

	var vs_lbl := _make_heading_label("VS", 24, PixelTheme.COL_AMBER)
	vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_lbl.custom_minimum_size = Vector2(46.0, 48.0)
	vs_row.add_child(vs_lbl)

	var card_b: Dictionary = _build_fighter_card(vs_row, 1)
	_card_b_port = card_b["port"] as TextureRect
	_card_b_bar = card_b["bar"] as ColorRect
	_card_b_name = card_b["name"] as Label
	_card_b_meta = card_b["meta"] as Label

	_lobby_note_lbl = Label.new()
	_lobby_note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_note_lbl.add_theme_font_size_override("font_size", 12)
	_lobby_note_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_lobby_note_lbl.clip_text = true
	_lobby_note_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lobby_view.add_child(_lobby_note_lbl)

	# 5 Divine Decree stake buttons
	var stake_hdr := _make_heading_label("DIVINE DECREE STAKE", 13, PixelTheme.COL_GOLD_TEXT)
	stake_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_view.add_child(stake_hdr)

	var stake_row := HBoxContainer.new()
	stake_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stake_row.add_theme_constant_override("separation", 6)
	_lobby_view.add_child(stake_row)
	for sid: String in ColiseumSystem.get_stake_ids():
		var sd: Dictionary = ColiseumSystem.get_stake_def(sid)
		var sbtn: Button = _make_btn(str(sd["label"]), 116.0, 48.0)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(_on_select_stake.bind(sid))
		stake_row.add_child(sbtn)
		_stake_btns[sid] = sbtn

	_stake_desc_lbl = Label.new()
	_stake_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stake_desc_lbl.add_theme_font_size_override("font_size", 12)
	_stake_desc_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_stake_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stake_desc_lbl.custom_minimum_size = Vector2(0, 22)
	_lobby_view.add_child(_stake_desc_lbl)

	# Launch CTA row
	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.add_theme_constant_override("separation", 14)
	_lobby_view.add_child(cta_row)

	var enter_btn: Button = _make_btn("ENTER ARENA", 220.0, 52.0, true)
	enter_btn.add_theme_font_override("font", PixelTheme.get_display_font_bold())
	enter_btn.add_theme_font_size_override("font_size", 15)
	enter_btn.pressed.connect(_on_enter_arena_pressed)
	cta_row.add_child(enter_btn)

	var close_bot: Button = _make_btn("Cancel", 120.0, 52.0)
	close_bot.pressed.connect(close_coliseum)
	cta_row.add_child(close_bot)


func _build_fighter_card(parent: HBoxContainer, side: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", PixelTheme.make_subcard_box())
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0, 5)
	bar.color = PixelTheme.COL_GOLD if side == 0 else PixelTheme.COL_SKY
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vbox.add_child(top_row)

	var port_frame := PanelContainer.new()
	port_frame.custom_minimum_size = Vector2(76.0, 76.0)
	port_frame.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(6, Color(0.06, 0.04, 0.03, 0.95), PixelTheme.COL_BORDER_SUBTLE, 0, 4.0, 4.0))
	top_row.add_child(port_frame)

	var port := TextureRect.new()
	port.custom_minimum_size = Vector2(64.0, 64.0)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	port_frame.add_child(port)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.alignment = BoxContainer.ALIGNMENT_CENTER
	info_box.add_theme_constant_override("separation", 3)
	top_row.add_child(info_box)

	var name_lbl := _make_heading_label("Champion", 15, PixelTheme.COL_GOLD_TEXT)
	info_box.add_child(name_lbl)

	var meta_lbl := Label.new()
	meta_lbl.add_theme_font_size_override("font_size", 12)
	meta_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_child(meta_lbl)

	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 8)
	vbox.add_child(pick_row)

	var prev_btn: Button = _make_btn("< Prev Empire", 104.0, 48.0)
	prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_btn.pressed.connect(_on_cycle_kingdom.bind(side, -1))
	pick_row.add_child(prev_btn)

	var next_btn: Button = _make_btn("Next Empire >", 104.0, 48.0)
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.pressed.connect(_on_cycle_kingdom.bind(side, 1))
	pick_row.add_child(next_btn)

	return {"port": port, "bar": bar, "name": name_lbl, "meta": meta_lbl}


func _build_arena_view(parent: VBoxContainer) -> void:
	_arena_view = VBoxContainer.new()
	_arena_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arena_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena_view.add_theme_constant_override("separation", 6)
	parent.add_child(_arena_view)

	# Top fighter HP overlay bar
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	_arena_view.add_child(top_bar)

	var hud_a: Dictionary = _build_fighter_hud(top_bar, true)
	_hud_a_port = hud_a["port"] as TextureRect
	_hud_a_name = hud_a["name"] as Label
	_hud_a_hp = hud_a["bar"] as ProgressBar
	_hud_a_hp_lbl = hud_a["hp_lbl"] as Label

	# Center round/timer/speed/skip block
	var mid_box := PanelContainer.new()
	mid_box.add_theme_stylebox_override("panel", PixelTheme.make_subcard_box())
	top_bar.add_child(mid_box)
	var mid_v := VBoxContainer.new()
	mid_v.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_v.add_theme_constant_override("separation", 2)
	mid_box.add_child(mid_v)
	_round_lbl = _make_heading_label("1v1 DUEL", 11, PixelTheme.COL_GOLD)
	_round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid_v.add_child(_round_lbl)
	_timer_lbl = Label.new()
	_timer_lbl.text = "00:00"
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lbl.add_theme_font_size_override("font_size", 14)
	mid_v.add_child(_timer_lbl)

	var hud_b: Dictionary = _build_fighter_hud(top_bar, false)
	_hud_b_port = hud_b["port"] as TextureRect
	_hud_b_name = hud_b["name"] as Label
	_hud_b_hp = hud_b["bar"] as ProgressBar
	_hud_b_hp_lbl = hud_b["hp_lbl"] as Label

	# Isolated SubViewport stage framed cleanly for 16:9 / 20:9 / 16:10 screens
	var aspect := AspectRatioContainer.new()
	aspect.ratio = float(STAGE_W) / float(STAGE_H)
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena_view.add_child(aspect)

	var stage_frame := PanelContainer.new()
	stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_frame.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(6, Color(0.05, 0.035, 0.025, 1.0), PixelTheme.COL_BORDER_GOLD, 0, 3.0, 3.0))
	aspect.add_child(stage_frame)

	_sub_vpc = SubViewportContainer.new()
	_sub_vpc.stretch = true
	_sub_vpc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sub_vpc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_vpc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_frame.add_child(_sub_vpc)

	_sub_vp = SubViewport.new()
	_sub_vp.size = Vector2i(STAGE_W, STAGE_H)
	_sub_vp.disable_3d = true
	_sub_vp.handle_input_locally = false
	_sub_vp.transparent_bg = false
	_sub_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub_vpc.add_child(_sub_vp)

	# Compact live bout ticker
	_ticker_lbl = Label.new()
	_ticker_lbl.text = "Champions enter the sand pit..."
	_ticker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ticker_lbl.add_theme_font_size_override("font_size", 12)
	_ticker_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	_ticker_lbl.clip_text = true
	_ticker_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_arena_view.add_child(_ticker_lbl)

	# Bottom God Intervention + Controls bar (>=48px touch targets)
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 6)
	ctrl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_arena_view.add_child(ctrl_row)

	_target_btn = _make_btn("Target: B", 96.0, 48.0)
	_target_btn.pressed.connect(_on_toggle_target)
	ctrl_row.add_child(_target_btn)

	var bless_btn: Button = _make_btn("Bless", 92.0, 48.0)
	bless_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bless_btn.pressed.connect(_on_intervention_pressed.bind("bless"))
	ctrl_row.add_child(bless_btn)

	var bolt_btn: Button = _make_btn("Lightning", 104.0, 48.0)
	bolt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bolt_btn.pressed.connect(_on_intervention_pressed.bind("lightning"))
	ctrl_row.add_child(bolt_btn)

	var lava_btn: Button = _make_btn("Lava Vent", 104.0, 48.0)
	lava_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lava_btn.pressed.connect(_on_intervention_pressed.bind("lava_vent"))
	ctrl_row.add_child(lava_btn)

	var beast_btn: Button = _make_btn("Unleash Beast", 126.0, 48.0)
	beast_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	beast_btn.pressed.connect(_on_intervention_pressed.bind("unleash_beast"))
	ctrl_row.add_child(beast_btn)

	_speed_btn = _make_btn("1x", 64.0, 48.0)
	_speed_btn.pressed.connect(_on_toggle_speed)
	ctrl_row.add_child(_speed_btn)

	var skip_btn: Button = _make_btn("Skip", 72.0, 48.0)
	skip_btn.pressed.connect(_on_skip_bout)
	ctrl_row.add_child(skip_btn)


func _build_fighter_hud(parent: HBoxContainer, is_left: bool) -> Dictionary:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var port := TextureRect.new()
	port.custom_minimum_size = Vector2(46.0, 46.0)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 3)

	var name_lbl := _make_heading_label("Fighter", 13, PixelTheme.COL_TEXT)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	vb.add_child(name_lbl)

	var hp_bar := ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(0, 16.0)
	hp_bar.show_percentage = false
	hp_bar.min_value = 0.0
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.add_theme_stylebox_override("background", PixelTheme.make_bar_bg())
	hp_bar.add_theme_stylebox_override("fill", PixelTheme.make_bar_fill(PixelTheme.COL_EMERALD))
	vb.add_child(hp_bar)

	var hp_lbl := Label.new()
	hp_lbl.text = "100 / 100"
	hp_lbl.add_theme_font_size_override("font_size", 11)
	hp_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	vb.add_child(hp_lbl)

	if is_left:
		row.add_child(port)
		row.add_child(vb)
	else:
		row.add_child(vb)
		row.add_child(port)

	return {"port": port, "name": name_lbl, "bar": hp_bar, "hp_lbl": hp_lbl}


func _build_fallout_view(parent: VBoxContainer) -> void:
	_fallout_view = VBoxContainer.new()
	_fallout_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fallout_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fallout_view.alignment = BoxContainer.ALIGNMENT_CENTER
	_fallout_view.add_theme_constant_override("separation", 12)
	parent.add_child(_fallout_view)

	_fallout_title = _make_heading_label("BOUT CONCLUDED", 22, PixelTheme.COL_GOLD)
	_fallout_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_view.add_child(_fallout_title)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", PixelTheme.make_subcard_box())
	_fallout_view.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	card.add_child(cv)

	_fallout_bar = ColorRect.new()
	_fallout_bar.custom_minimum_size = Vector2(0, 6)
	_fallout_bar.color = PixelTheme.COL_GOLD
	cv.add_child(_fallout_bar)

	var win_row := HBoxContainer.new()
	win_row.alignment = BoxContainer.ALIGNMENT_CENTER
	win_row.add_theme_constant_override("separation", 14)
	cv.add_child(win_row)

	_fallout_port = TextureRect.new()
	_fallout_port.custom_minimum_size = Vector2(72.0, 72.0)
	_fallout_port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fallout_port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_fallout_port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	win_row.add_child(_fallout_port)

	var w_info := VBoxContainer.new()
	w_info.alignment = BoxContainer.ALIGNMENT_CENTER
	w_info.add_theme_constant_override("separation", 4)
	win_row.add_child(w_info)
	_fallout_winner_lbl = _make_heading_label("VICTOR", 18, PixelTheme.COL_GOLD_TEXT)
	w_info.add_child(_fallout_winner_lbl)
	_fallout_tag_lbl = Label.new()
	_fallout_tag_lbl.add_theme_font_size_override("font_size", 12)
	_fallout_tag_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
	w_info.add_child(_fallout_tag_lbl)

	_fallout_details_lbl = Label.new()
	_fallout_details_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_details_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_details_lbl.add_theme_font_size_override("font_size", 13)
	_fallout_details_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	cv.add_child(_fallout_details_lbl)

	_fallout_bracket_lbl = Label.new()
	_fallout_bracket_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_bracket_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_bracket_lbl.add_theme_font_size_override("font_size", 12)
	_fallout_bracket_lbl.add_theme_color_override("font_color", PixelTheme.COL_SKY)
	cv.add_child(_fallout_bracket_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	_fallout_view.add_child(btn_row)

	_next_bout_btn = _make_btn("NEXT BOUT", 160.0, 50.0, true)
	_next_bout_btn.pressed.connect(_on_next_bout_pressed)
	btn_row.add_child(_next_bout_btn)

	var lobby_btn: Button = _make_btn("New Match", 136.0, 50.0)
	lobby_btn.pressed.connect(open_lobby)
	btn_row.add_child(lobby_btn)

	var ret_btn: Button = _make_btn("Return to Realm", 168.0, 50.0)
	ret_btn.pressed.connect(close_coliseum)
	btn_row.add_child(ret_btn)


func _refresh_kingdom_choices() -> void:
	_kingdom_choices.clear()
	if _sim != null:
		for k: Dictionary in _sim.kingdoms:
			if bool(k.get("alive", false)):
				_kingdom_choices.append(int(k.get("id", -1)))
	if _kingdom_choices.is_empty():
		_kingdom_choices.append(0)
		_kingdom_choices.append(1)
	elif _kingdom_choices.size() == 1:
		_kingdom_choices.append(-100)
	_pick_idx_a = posmod(_pick_idx_a, _kingdom_choices.size())
	_pick_idx_b = posmod(_pick_idx_b, _kingdom_choices.size())
	if _pick_idx_a == _pick_idx_b and _kingdom_choices.size() > 1:
		_pick_idx_b = posmod(_pick_idx_a + 1, _kingdom_choices.size())


func _refresh_lobby() -> void:
	for m_id_v in _mode_btns.keys():
		var m_id: String = str(m_id_v)
		var btn: Button = _mode_btns[m_id] as Button
		var active: bool = (m_id == _selected_mode)
		btn.add_theme_stylebox_override("normal", PixelTheme.make_solid_gold_btn_box() if active else PixelTheme.make_normal_btn_box())
		btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK if active else PixelTheme.COL_TEXT)

	for s_id_v in _stake_btns.keys():
		var s_id: String = str(s_id_v)
		var sbtn: Button = _stake_btns[s_id] as Button
		var active_s: bool = (s_id == _selected_stake)
		sbtn.add_theme_stylebox_override("normal", PixelTheme.make_active_gold_btn_box() if active_s else PixelTheme.make_normal_btn_box())
		sbtn.add_theme_color_override("font_color", PixelTheme.COL_GOLD if active_s else PixelTheme.COL_TEXT)

	var stake: Dictionary = ColiseumSystem.get_stake_def(_selected_stake)
	var tag: String = "LETHAL" if bool(stake["lethal"]) else "Safe"
	_stake_desc_lbl.text = "%s (%s, %dg wager, %+.0f Devotion, %+.0f Dread): %s" % [
		str(stake["label"]),
		tag,
		int(stake["wager_gold"]),
		float(stake["devotion_delta"]),
		float(stake["dread_delta"]),
		str(stake["desc"]),
	]

	var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
	var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, _kingdom_choices.size())]
	var ca: Dictionary = ColiseumSystem.nominate_champion(_sim, kid_a)
	var cb: Dictionary = ColiseumSystem.nominate_champion(_sim, kid_b)
	_populate_fighter_card(ca, _card_a_port, _card_a_bar, _card_a_name, _card_a_meta)
	_populate_fighter_card(cb, _card_b_port, _card_b_bar, _card_b_name, _card_b_meta)

	if _selected_mode == "1v1":
		_lobby_note_lbl.text = "Single duel between your two chosen empire champions."
	elif _selected_mode == "4emp":
		_lobby_note_lbl.text = "4-Empire knockout cup: additional empires join automatically."
	else:
		_lobby_note_lbl.text = "8-Empire grand tournament: 3 rounds to crown the realm's supreme champion."


func _populate_fighter_card(ch: Dictionary, port: TextureRect, bar: ColorRect, name_l: Label, meta_l: Label) -> void:
	var fid: String = str(ch.get("fighter_id", "hero_knight_1"))
	if _atlas != null:
		port.texture = _atlas.get_arena_portrait_tex(fid)
	var col: Color = ch.get("color", PixelTheme.COL_GOLD) as Color
	bar.color = col
	name_l.text = str(ch.get("name", "Champion"))
	var relic_tag: String = " | Relic Carrier" if int(ch.get("relic_id", -1)) >= 0 else ""
	var syn_tag: String = " (Stand-in)" if bool(ch.get("is_synthetic", false)) else ""
	meta_l.text = "%s%s\nLv.%d %s | %s\nHP %.0f | DMG %.0f | %dW-%dL%s" % [
		str(ch.get("kingdom_name", "Empire")),
		syn_tag,
		int(ch.get("level", 1)),
		str(ch.get("title", "Fighter")),
		str(ch.get("weapon_id", "sword")).capitalize(),
		float(ch.get("max_hp", 90.0)),
		float(ch.get("dmg", 12.0)),
		int(ch.get("arena_wins", 0)),
		int(ch.get("arena_losses", 0)),
		relic_tag,
	]


func _prepare_arena_hud() -> void:
	var fa: Dictionary = _active_match.get("fighter_a", {}) as Dictionary
	var fb: Dictionary = _active_match.get("fighter_b", {}) as Dictionary
	if _atlas != null:
		_hud_a_port.texture = _atlas.get_arena_portrait_tex(str(fa.get("fighter_id", "hero_knight_1")))
		_hud_b_port.texture = _atlas.get_arena_portrait_tex(str(fb.get("fighter_id", "hero_knight_1")))
	_hud_a_name.text = "%s (%s)" % [str(fa.get("name", "A")), str(fa.get("kingdom_name", "Empire"))]
	_hud_b_name.text = "%s (%s)" % [str(fb.get("name", "B")), str(fb.get("kingdom_name", "Empire"))]
	var cur_r: int = int(_bracket.get("current_round", 0)) + 1
	var tot_r: int = maxi(1, int(_bracket.get("rounds", 1)))
	if tot_r == 1:
		_round_lbl.text = "1v1 DUEL"
	elif cur_r == tot_r:
		_round_lbl.text = "GRAND FINAL"
	else:
		_round_lbl.text = "ROUND %d/%d" % [cur_r, tot_r]
	_speed_btn.text = "%.0fx" % _speed_mult
	_target_btn.text = "Target: A" if _target_side == 0 else "Target: B"


func _refresh_arena_hud() -> void:
	if _arena_node == null or not is_instance_valid(_arena_node):
		return
	var st: Dictionary = _arena_node.get_hud_state()
	var a_hp: float = float(st.get("a_hp", 0.0))
	var a_max: float = maxf(1.0, float(st.get("a_max_hp", 1.0)))
	var b_hp: float = float(st.get("b_hp", 0.0))
	var b_max: float = maxf(1.0, float(st.get("b_max_hp", 1.0)))
	_hud_a_hp.max_value = a_max
	_hud_a_hp.value = a_hp
	_hud_a_hp_lbl.text = "%d / %d" % [int(ceilf(a_hp)), int(roundf(a_max))]
	_hud_b_hp.max_value = b_max
	_hud_b_hp.value = b_hp
	_hud_b_hp_lbl.text = "%d / %d" % [int(ceilf(b_hp)), int(roundf(b_max))]
	_hud_a_hp.add_theme_stylebox_override("fill", PixelTheme.make_bar_fill(_hp_color(a_hp / a_max)))
	_hud_b_hp.add_theme_stylebox_override("fill", PixelTheme.make_bar_fill(_hp_color(b_hp / b_max)))

	var secs: int = maxi(0, int(floor(float(st.get("timer", 0.0)))))
	_timer_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]


func _hp_color(ratio: float) -> Color:
	if ratio > 0.55:
		return PixelTheme.COL_EMERALD
	if ratio > 0.25:
		return PixelTheme.COL_AMBER
	return PixelTheme.COL_CRIMSON


func _on_select_mode(m_id: String) -> void:
	_selected_mode = m_id
	_play_sfx("tap")
	_refresh_lobby()


func _on_select_stake(s_id: String) -> void:
	_selected_stake = s_id
	_play_sfx("tap")
	_refresh_lobby()


func _on_cycle_kingdom(side: int, delta: int) -> void:
	if _kingdom_choices.is_empty():
		return
	if side == 0:
		_pick_idx_a = posmod(_pick_idx_a + delta, _kingdom_choices.size())
	else:
		_pick_idx_b = posmod(_pick_idx_b + delta, _kingdom_choices.size())
	_play_sfx("tap")
	_refresh_lobby()


func _on_enter_arena_pressed() -> void:
	if _kingdom_choices.is_empty():
		_refresh_kingdom_choices()
	var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
	var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, _kingdom_choices.size())]
	launch_bout(_selected_mode, kid_a, kid_b, _selected_stake)


func _on_toggle_target() -> void:
	_target_side = 1 - _target_side
	_target_btn.text = "Target: A" if _target_side == 0 else "Target: B"
	_play_sfx("tap")


func _on_toggle_speed() -> void:
	_speed_mult = 2.0 if _speed_mult < 1.5 else 1.0
	_speed_btn.text = "%.0fx" % _speed_mult
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_speed_mult(_speed_mult)
	_play_sfx("tap")


func _on_intervention_pressed(kind: String) -> void:
	if _arena_node == null or not is_instance_valid(_arena_node):
		return
	if _arena_node.trigger_intervention(kind, _target_side):
		if kind == "bless":
			_play_sfx("bless")
		elif kind == "lightning":
			_play_sfx("thunder")
		elif kind == "lava_vent":
			_play_sfx("explosion")
		elif kind == "unleash_beast":
			_play_sfx("boss_roar")


func _on_skip_bout() -> void:
	if _arena_node == null or not is_instance_valid(_arena_node):
		return
	_play_sfx("tap")
	var guard: int = 0
	while not _arena_node.is_match_done() and guard < 2400:
		_arena_node.step_sim(0.05)
		guard += 1


func _on_arena_intervention(_kind: String, _info: Dictionary) -> void:
	pass


func _on_arena_log_event(text: String, color: Color) -> void:
	if _ticker_lbl != null:
		_ticker_lbl.text = text
		_ticker_lbl.add_theme_color_override("font_color", color)


func _on_arena_match_finished(summary: Dictionary) -> void:
	var w_side: int = int(summary.get("winner_side", 0))
	var stake_id: String = str(_active_match.get("stake_id", _selected_stake))
	var payload: Dictionary = ColiseumSystem.build_result_payload(_active_match, stake_id, w_side, _sim)
	var result: Dictionary = ColiseumSystem.apply_match_fallout(_sim, payload)
	_bracket = ColiseumSystem.advance_bracket(_bracket, w_side)
	_last_results.append(result)
	_last_fallout_summary = summary.duplicate(true)
	_last_fallout_result = result.duplicate(true)

	_in_arena = false
	_populate_fallout_view(summary, payload, result)
	_show_view("fallout")
	_play_sfx("victory")
	fallout_applied.emit(result)


func _populate_fallout_view(summary: Dictionary, payload: Dictionary, result: Dictionary) -> void:
	var winner: Dictionary = summary.get("winner", {}) as Dictionary
	var loser: Dictionary = summary.get("loser", {}) as Dictionary
	if _atlas != null:
		_fallout_port.texture = _atlas.get_arena_portrait_tex(str(winner.get("fighter_id", "hero_knight_1")))
	var w_col: Color = winner.get("color", PixelTheme.COL_GOLD) as Color
	_fallout_bar.color = w_col
	_fallout_winner_lbl.text = "VICTOR: %s (%s)" % [str(winner.get("name", "Champion")), str(winner.get("kingdom_name", "Empire"))]

	var ko_tag: String = "LETHAL K.O." if bool(payload.get("lethal", false)) else "PIT VICTORY"
	var dur: float = float(summary.get("duration_sec", 0.0))
	_fallout_tag_lbl.text = "%s  |  %.1fs  |  %d God Interventions" % [ko_tag, dur, int(summary.get("interventions_used", 0))]

	var diplo: String = str(result.get("diplomacy_outcome", ""))
	var diplo_txt: String = "Honored Duel"
	match diplo:
		"truce":
			diplo_txt = "Forced Truce (4 Years)"
		"blood_feud":
			diplo_txt = "Blood Feud (War & Sworn Nemeses)"
		"border_cession":
			diplo_txt = "Border Cession (Frontier Tile Transferred)"
		"war":
			diplo_txt = "War Declared"
	var relic_txt: String = "Relic Claimed!" if int(payload.get("relic_stake_id", -1)) >= 0 else "None"
	_fallout_details_lbl.text = "Defeated: %s (%s)\nGold Wager: %dg   |   Morale Swing: %.0f   |   Devotion: %+.0f   |   Dread: %+.0f\nRelic Trophy: %s   |   Diplomacy: %s" % [
		str(loser.get("name", "Rival")),
		str(loser.get("kingdom_name", "Empire")),
		int(payload.get("wager_gold", 0)),
		float(payload.get("morale_swing", 0.0)),
		float(payload.get("devotion_delta", 0.0)),
		float(payload.get("dread_delta", 0.0)),
		relic_txt,
		diplo_txt,
	]

	var completed: bool = bool(_bracket.get("completed", true))
	_next_bout_btn.visible = not completed
	if completed:
		var champ: Dictionary = _bracket.get("champion", winner) as Dictionary
		if str(_bracket.get("mode", "1v1")) != "1v1":
			_fallout_title.text = "TOURNAMENT CHAMPION CROWNED"
			_fallout_bracket_lbl.text = "%s of %s wins the %s!" % [
				str(champ.get("name", "Champion")),
				str(champ.get("kingdom_name", "Empire")),
				str(_bracket.get("mode", "cup")).to_upper(),
			]
		else:
			_fallout_title.text = "BOUT CONCLUDED"
			_fallout_bracket_lbl.text = "Realm fallout applied and recorded in the Chronicle."
	else:
		_fallout_title.text = "ROUND COMPLETE"
		var matches: Array = _bracket.get("matches", []) as Array
		var next_idx: int = int(_bracket.get("current_match_idx", 0))
		if next_idx >= 0 and next_idx < matches.size():
			var nm: Dictionary = matches[next_idx] as Dictionary
			var nfa: Dictionary = nm.get("fighter_a", {}) as Dictionary
			var nfb: Dictionary = nm.get("fighter_b", {}) as Dictionary
			_fallout_bracket_lbl.text = "Next Match: %s vs %s" % [str(nfa.get("name", "A")), str(nfb.get("name", "B"))]
		else:
			_fallout_bracket_lbl.text = "Ready for the next bout."


func _on_next_bout_pressed() -> void:
	_play_sfx("tap")
	_start_current_bracket_match()


func _play_sfx(cue: String) -> void:
	if _audio != null:
		_audio.play(cue)
