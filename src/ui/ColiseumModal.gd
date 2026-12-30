class_name ColiseumModal
extends Control

## Living Realms v15.2.0 — Royal Cartographer Grand Coliseum Modal.
## Full-screen PRESET_FULL_RECT overlay displaying a detached 640x360 SubViewport
## via a full-bleed TextureRect (STRETCH_KEEP_ASPECT_COVERED, NEAREST) with smart
## per-edge cutout clearance, tap-to-aim hazard casting, hero cycling, Alagard
## combat numerals with crisp dark outlines, and a pooled 4/8-Empire bracket ladder.

signal coliseum_opened()
signal coliseum_closed(last_results: Array)
signal fallout_applied(result: Dictionary)
signal draft_mode_changed(draft_mode: String)

const ARENA_SCENE_PATH: String = "res://src/world/ColiseumArena.tscn"
const STAGE_W: int = 640
const STAGE_H: int = 360
const MAX_LOBBY_W: float = 920.0
const MAX_FALLOUT_W: float = 720.0
const MAX_DOCK_W: float = 980.0

var _sim: RealmWorldSim = null
var _atlas: AssetAtlas = null
var _audio: AudioSystem = null
var _built: bool = false
var _is_open: bool = false
var _in_arena: bool = false
var _speed_mult: float = 1.0
var _target_side: int = 1 # Default god intervention targets Fighter B (rival)
var _armed_tap_hazard: String = "lightning"
var _selected_mode: String = "1v1"
var _selected_stake: String = "relic_trophy"
var _draft_mode: String = "auto" # "auto" or "manual"
var _shake_mult: float = 0.4
var _draft_toggle_btn: Button = null
var _quick_start_btn: Button = null
var _pick_idx_a: int = 0
var _pick_idx_b: int = 1
var _hero_offset_a: int = 0
var _hero_offset_b: int = 0
var _kingdom_choices: Array[int] = []
var _bracket: Dictionary = {}
var _active_match: Dictionary = {}
var _arena_node: ColiseumArena = null
var _last_results: Array[Dictionary] = []
var _arena_scene_res: PackedScene = null
var _last_fallout_summary: Dictionary = {}
var _last_fallout_result: Dictionary = {}
var _last_tap_msec: int = 0
var _last_tap_pos: Vector2 = Vector2.ZERO

# Detached SubViewport & Full-Bleed Stage
var _sub_vp: SubViewport = null
var _stage_rect: TextureRect = null

# Views & Margin Wrappers
var _dimmer: ColorRect = null
var _lobby_view: Control = null
var _lobby_margin: MarginContainer = null
var _lobby_panel: PanelContainer = null
var _lobby_scroll: ScrollContainer = null
var _sticky_cta_bar: PanelContainer = null
var _lobby_tab_setup_btn: Button = null
var _lobby_tab_bracket_btn: Button = null
var _lobby_setup_section: VBoxContainer = null
var _lobby_tab_mode: String = "setup"
var _tow_panel: PanelContainer = null
var _tow_wrap: VBoxContainer = null
var _tow_bar_a: ColorRect = null
var _tow_bar_b: ColorRect = null
var _tow_pips_a: Label = null
var _tow_pips_b: Label = null
var _view_tweens: Dictionary = {}
var _last_tow_state: Dictionary = {}
var _arena_view: Control = null
var _arena_hud_margin: MarginContainer = null
var _bottom_dock_wrap: HBoxContainer = null
var _fallout_view: Control = null
var _fallout_margin: MarginContainer = null
var _fallout_panel: PanelContainer = null
var _fallout_sticky_bar: PanelContainer = null

# Lobby widgets
var _mode_btns: Dictionary = {}
var _stake_btns: Dictionary = {}
var _stake_desc_lbl: Label = null
var _lobby_note_lbl: Label = null
var _lobby_ladder_wrap: VBoxContainer = null
var _lobby_ladder_pool: Dictionary = {}
var _lobby_bracket_section: VBoxContainer = null
var _pit_history_panel: PanelContainer = null
var _pit_history_lbl: Label = null
var _card_a_port: TextureRect = null
var _card_a_bar: ColorRect = null
var _card_a_name: Label = null
var _card_a_arch_icon: TextureRect = null
var _card_a_meta: Label = null
var _card_b_port: TextureRect = null
var _card_b_bar: ColorRect = null
var _card_b_name: Label = null
var _card_b_arch_icon: TextureRect = null
var _card_b_meta: Label = null
var _hero_prev_a: Button = null
var _hero_next_a: Button = null
var _hero_prev_b: Button = null
var _hero_next_b: Button = null

# Live Arena floating HUD widgets
var _hud_a_port: TextureRect = null
var _hud_a_arch_icon: TextureRect = null
var _hud_a_name: Label = null
var _hud_a_empire: Label = null
var _hud_a_hp: ProgressBar = null
var _hud_a_hp_lbl: Label = null
var _hud_a_fury: ProgressBar = null
var _hud_b_port: TextureRect = null
var _hud_b_arch_icon: TextureRect = null
var _hud_b_name: Label = null
var _hud_b_empire: Label = null
var _hud_b_hp: ProgressBar = null
var _hud_b_hp_lbl: Label = null
var _hud_b_fury: ProgressBar = null
var _graphics_quality: int = 1
var _round_lbl: Label = null
var _round_lbl_sd_state: int = -1
var _base_round_text: String = "1v1 DUEL"
var _hp_fill_hi: StyleBoxFlat = null
var _hp_fill_mid: StyleBoxFlat = null
var _hp_fill_lo: StyleBoxFlat = null
var _hud_a_hp_tier: int = -1
var _hud_b_hp_tier: int = -1
var _ladder_box_active: StyleBoxFlat = null
var _ladder_box_idle: StyleBoxFlat = null
var _ladder_box_tbd: StyleBoxFlat = null
var _team_a_strip_wrap: VBoxContainer = null
var _team_b_strip_wrap: VBoxContainer = null
var _team_a_strips: Array[Dictionary] = []
var _team_b_strips: Array[Dictionary] = []
var _timer_lbl: Label = null
var _speed_btn: Button = null
var _target_btn: Button = null
var _bless_btn: Button = null
var _bolt_btn: Button = null
var _lava_btn: Button = null
var _ticker_panel: PanelContainer = null
var _ticker_lbl: Label = null

# Fallout widgets
var _fallout_title: Label = null
var _fallout_port: TextureRect = null
var _fallout_winner_lbl: Label = null
var _fallout_tag_lbl: Label = null
var _fallout_details_lbl: Label = null
var _fallout_bracket_lbl: Label = null
var _fallout_ladder_wrap: VBoxContainer = null
var _fallout_ladder_pool: Dictionary = {}
var _fallout_stats_lbl: Label = null
var _fallout_countdown_lbl: Label = null
var _pause_stats_btn: Button = null
var _next_bout_btn: Button = null
var _auto_next_active: bool = false
var _auto_next_paused: bool = false
var _auto_next_remaining: float = 0.0
var _stats_expanded: bool = false
const AUTO_NEXT_SECONDS: float = 4.5
const CURTAIN_SECONDS: float = 1.5
const ARENA_TIPS: Array[String] = [
	"Tip: Marksmen & Arcanists hold range and kite along the oval sand.",
	"Tip: Shadow Lurkers vanish in smoke to ambush from behind.",
	"Tip: Tap the sand while a power is armed to call divine strikes!",
	"Lore: Seven empires have rebuilt this amphitheater across three ages.",
	"Lore: Even the slime defeated a Grand Marshal once. Nobody talks about it.",
	"Dev Note: The braziers are unionized. They burn at 12 FPS sharp.",
]
var _curtain_view: Control = null
var _curtain_tip_lbl: Label = null
var _curtain_t: float = 0.0
var _curtain_active: bool = false
var _walkout_bar: PanelContainer = null
var _walkout_round_lbl: Label = null
var _walkout_vs_lbl: Label = null
var _walkout_flavor_lbl: Label = null
var _arena_signals_wired: bool = false


func _ready() -> void:
	_enforce_full_rect()
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	_ensure_built()


func _exit_tree() -> void:
	_auto_next_active = false
	_auto_next_paused = false
	_curtain_active = false
	_destroy_arena_node()


func _process(delta: float) -> void:
	if _curtain_active:
		_curtain_t -= maxf(0.0, delta)
		if _curtain_t <= 0.0:
			_finish_curtain_to_arena()
		return
	if _in_arena and _arena_node != null and is_instance_valid(_arena_node):
		_refresh_arena_hud()
		if _walkout_bar != null:
			var st_w: Dictionary = _arena_node.get_hud_state()
			_walkout_bar.visible = (int(st_w.get("phase", 2)) == 1)
	elif _auto_next_active and not _auto_next_paused and _fallout_view != null and _fallout_view.visible:
		_auto_next_remaining = maxf(0.0, _auto_next_remaining - maxf(0.0, delta))
		_refresh_countdown_label()
		if _auto_next_remaining <= 0.0:
			_auto_next_active = false
			_launch_auto_next_bout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_enforce_full_rect()
		if _built:
			_apply_safe_margins()


func _enforce_full_rect() -> void:
	if anchor_left != 0.0 or anchor_top != 0.0 or anchor_right != 1.0 or anchor_bottom != 1.0 \
		or offset_left != 0.0 or offset_top != 0.0 or offset_right != 0.0 or offset_bottom != 0.0:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func setup(sim: RealmWorldSim, atlas: AssetAtlas, audio: AudioSystem) -> void:
	_sim = sim
	_atlas = atlas
	_audio = audio
	_ensure_built()
	_refresh_kingdom_choices()


func set_graphics_quality(q: int) -> void:
	_graphics_quality = clampi(q, 0, 2)
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_graphics_quality(_graphics_quality)


func set_shake_mult(mult: float) -> void:
	_shake_mult = clampf(mult, 0.0, 1.0)
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_shake_mult(_shake_mult)


func set_draft_mode(mode: String) -> void:
	_draft_mode = "manual" if mode.strip_edges().to_lower() == "manual" else "auto"
	_update_draft_btn_label()


func get_draft_mode() -> String:
	return _draft_mode


func quick_start() -> bool:
	_ensure_built()
	_refresh_kingdom_choices()
	# Strictly preserve user's selected mode, bracket size, stake, draft mode, and chosen empires.
	# Only auto-fill missing/unassigned slots before launching cleanly.
	var m: String = _selected_mode if not _selected_mode.is_empty() else "1v1"
	var stk: String = _selected_stake if not _selected_stake.is_empty() else "relic_trophy"
	var ka: int = 0
	var kb: int = -100
	if _kingdom_choices.size() > 0:
		ka = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
	if _kingdom_choices.size() > 1:
		var bi: int = posmod(_pick_idx_b, _kingdom_choices.size())
		if bi == posmod(_pick_idx_a, _kingdom_choices.size()):
			bi = posmod(bi + 1, _kingdom_choices.size())
		kb = _kingdom_choices[bi]
	var oa: int = _hero_offset_a
	var ob: int = _hero_offset_b
	if _draft_mode == "auto" and oa == 0 and ob == 0:
		var seed_t: int = posmod(int(Time.get_ticks_msec() / 100), 6)
		oa = seed_t
		ob = posmod(seed_t + 2, 6)
	return launch_bout(m, ka, kb, stk, oa, ob)


func is_open() -> bool:
	return _is_open


func is_in_arena() -> bool:
	return _in_arena


func get_active_arena() -> ColiseumArena:
	if _arena_node != null and is_instance_valid(_arena_node):
		return _arena_node
	return null


## Maps a local point inside ArenaStageRect into clamped [0..640, 0..360] arena coords,
## matching TextureRect.STRETCH_KEEP_ASPECT_COVERED exactly across 16:9 / 20:9 / 4:3 screens.
func map_stage_touch_to_arena(local_pos: Vector2) -> Vector2:
	var rs: Vector2 = Vector2.ZERO
	if _stage_rect != null:
		rs = _stage_rect.size
	if rs.x <= 1.0 or rs.y <= 1.0:
		rs = size
	if rs.x <= 1.0 or rs.y <= 1.0:
		var vp: Viewport = get_viewport()
		if vp != null:
			rs = vp.get_visible_rect().size
	if rs.x <= 1.0 or rs.y <= 1.0:
		return Vector2(float(STAGE_W) * 0.5, float(STAGE_H) * 0.5)

	var scale_f: float = maxf(rs.x / float(STAGE_W), rs.y / float(STAGE_H))
	if scale_f <= 0.0001:
		return Vector2(float(STAGE_W) * 0.5, float(STAGE_H) * 0.5)
	var drawn_sz := Vector2(float(STAGE_W) * scale_f, float(STAGE_H) * scale_f)
	var crop_off: Vector2 = (drawn_sz - rs) * 0.5
	var mapped: Vector2 = (local_pos + crop_off) / scale_f
	return Vector2(
		clampf(mapped.x, 0.0, float(STAGE_W)),
		clampf(mapped.y, 0.0, float(STAGE_H))
	)


func _dbg_hud() -> Node:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("DebugHUD")


func open_lobby() -> void:
	_ensure_built()
	_enforce_full_rect()
	_refresh_kingdom_choices()
	_auto_next_active = false
	var dh: Node = _dbg_hud()
	if dh != null:
		dh.call("record_action", "open_arena")
		dh.call("set_arena_mode", false)
	_auto_next_paused = false
	_curtain_active = false
	_park_arena()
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


## Opens the Coliseum Lobby pre-loaded with a specific Empire (+ optional Hero) in Slot A
## and their sworn Nemesis or active War rival in Slot B (one-tap Overworld-to-Coliseum bridge!).
func open_lobby_for(kid: int, agent_id: int = -1) -> void:
	_ensure_built()
	_enforce_full_rect()
	_refresh_kingdom_choices()
	if not _kingdom_choices.is_empty():
		var idx_a: int = _kingdom_choices.find(kid)
		if idx_a >= 0:
			_pick_idx_a = idx_a
		var chosen_kid_a: int = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
		_hero_offset_a = 0
		var nem_kid: int = -1
		if agent_id >= 0 and _sim != null:
			var roster_a: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, chosen_kid_a)
			for ri in range(roster_a.size()):
				if int(roster_a[ri].get("id", -1)) == agent_id:
					_hero_offset_a = ri
					break
			var ag: Dictionary = _sim.get_agent_by_id(agent_id)
			if not ag.is_empty():
				var nem_id: int = int(ag.get("nemesis_id", -1))
				if nem_id >= 0:
					var nem_a: Dictionary = _sim.get_agent_by_id(nem_id)
					if not nem_a.is_empty() and float(nem_a.get("hp", 0.0)) > 0.0:
						nem_kid = int(nem_a.get("kingdom_id", -1))
		# Pick Slot B: Nemesis's empire -> active WAR rival -> next distinct empire
		var idx_b: int = -1
		if nem_kid >= 0 and nem_kid != chosen_kid_a:
			idx_b = _kingdom_choices.find(nem_kid)
		if idx_b < 0 and _sim != null and chosen_kid_a >= 0:
			for ci in range(_kingdom_choices.size()):
				var ok_id: int = _kingdom_choices[ci]
				if ok_id != chosen_kid_a and ok_id >= 0 and _sim.get_relation(chosen_kid_a, ok_id) == RealmWorldSim.Relation.WAR:
					idx_b = ci
					break
		if idx_b < 0 and _kingdom_choices.size() > 1:
			idx_b = posmod(_pick_idx_a + 1, _kingdom_choices.size())
		if idx_b >= 0:
			_pick_idx_b = idx_b
			_hero_offset_b = 0
		if agent_id >= 0:
			_selected_mode = "1v1"
			if _draft_mode != "manual":
				_draft_mode = "manual"
				_update_draft_btn_label()
				draft_mode_changed.emit(_draft_mode)
	_lobby_tab_mode = "setup"
	open_lobby()


func close_coliseum() -> void:
	_auto_next_active = false
	_auto_next_paused = false
	_curtain_active = false
	_park_arena()
	if _atlas != null:
		_atlas.release_arena_cache()
	var results_copy: Array = _last_results.duplicate(true)
	var was_open: bool = _is_open
	_is_open = false
	_in_arena = false
	visible = false
	if _audio != null:
		if _audio.has_method("reset_music_duck"):
			_audio.reset_music_duck()
		if _audio.has_method("play_sfx"):
			_audio.play_sfx("ui_back", 0.0, -7.0)
	if was_open:
		coliseum_closed.emit(results_copy)


func launch_bout(mode: String, kid_a: int, kid_b: int, stake_id: String, hero_off_a: int = 0, hero_off_b: int = 0) -> bool:
	_ensure_built()
	_enforce_full_rect()
	_refresh_kingdom_choices()
	_apply_safe_margins()

	var norm_mode: String = mode.strip_edges().to_lower()
	var valid_modes: Array[String] = [
		"1v1", "2v2", "3v3", "4v4", "emp_clash",
		"4emp", "8emp",
		"2v2_4", "2v2_8", "3v3_4", "3v3_8", "4v4_4", "4v4_8",
	]
	if not (norm_mode in valid_modes):
		norm_mode = "1v1"
	_selected_mode = norm_mode
	_selected_stake = stake_id if ColiseumSystem.STAKES.has(stake_id) else "relic_trophy"

	var seeds: Array[int] = _build_seed_order(kid_a, kid_b)
	if norm_mode in ["2v2_4", "2v2_8", "3v3_4", "3v3_8", "4v4_4", "4v4_8"]:
		var parts: PackedStringArray = norm_mode.split("_")
		var t_sz: int = int(parts[0].left(1))
		var c_slots: int = int(parts[1])
		_bracket = ColiseumSystem.build_team_bracket(_sim, t_sz, c_slots, seeds, _selected_stake, hero_off_a)
	elif norm_mode in ["2v2", "3v3", "4v4", "emp_clash"]:
		var tm: Dictionary = ColiseumSystem.build_team_match(_sim, norm_mode, kid_a, kid_b, _selected_stake, hero_off_a, hero_off_b)
		_bracket = {
			"mode": norm_mode,
			"stake_id": _selected_stake,
			"current_round": 0,
			"current_match_idx": 0,
			"rounds": 1,
			"matches": [tm],
			"champion": {},
			"champion_team_name": "",
			"completed": false,
		}
	else:
		_bracket = ColiseumSystem.build_bracket(_sim, _selected_mode, seeds, _selected_stake, kid_a, kid_b, hero_off_a, hero_off_b)
	_last_results.clear()

	var was_open: bool = _is_open
	_is_open = true
	visible = true
	if not was_open:
		coliseum_opened.emit()

	return _start_current_bracket_match()


func _build_seed_order(kid_a: int, kid_b: int) -> Array[int]:
	var seeds: Array[int] = []
	if kid_a >= 0:
		seeds.append(kid_a)
	if kid_b >= 0 and not seeds.has(kid_b):
		seeds.append(kid_b)
	for kc: int in _kingdom_choices:
		if not seeds.has(kc):
			seeds.append(kc)
	return seeds


func _ensure_arena_node() -> bool:
	if _arena_node != null and is_instance_valid(_arena_node):
		return true
	if _arena_scene_res == null and ResourceLoader.exists(ARENA_SCENE_PATH):
		_arena_scene_res = load(ARENA_SCENE_PATH) as PackedScene
	if _arena_scene_res == null or _sub_vp == null:
		return false
	var inst: Node = _arena_scene_res.instantiate()
	if not (inst is ColiseumArena):
		if inst != null:
			inst.queue_free()
		return false
	_arena_node = inst as ColiseumArena
	_sub_vp.add_child(_arena_node)
	if not _arena_signals_wired:
		if not _arena_node.match_finished.is_connected(_on_arena_match_finished):
			_arena_node.match_finished.connect(_on_arena_match_finished)
		if not _arena_node.intervention_triggered.is_connected(_on_arena_intervention):
			_arena_node.intervention_triggered.connect(_on_arena_intervention)
		if not _arena_node.arena_log_event.is_connected(_on_arena_log_event):
			_arena_node.arena_log_event.connect(_on_arena_log_event)
		if not _arena_node.arena_sfx_event.is_connected(_on_arena_sfx_event):
			_arena_node.arena_sfx_event.connect(_on_arena_sfx_event)
		_arena_signals_wired = true
	if _stage_rect != null:
		_stage_rect.texture = _sub_vp.get_texture()
	return true


func _start_current_bracket_match() -> bool:
	if _bracket.is_empty():
		return false
	var matches: Array = _bracket.get("matches", []) as Array
	var midx: int = int(_bracket.get("current_match_idx", 0))
	if midx < 0 or midx >= matches.size():
		return false

	_active_match = (matches[midx] as Dictionary).duplicate(true)
	_active_match["mode"] = str(_bracket.get("mode", "1v1"))

	if not _ensure_arena_node():
		return false

	if _audio != null and _audio.has_method("reset_cooldowns"):
		_audio.reset_cooldowns()
	if _audio != null and _audio.has_method("reset_music_duck"):
		_audio.reset_music_duck()
	if _sub_vp != null:
		_sub_vp.process_mode = Node.PROCESS_MODE_INHERIT
		_sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	_arena_node.set_graphics_quality(_graphics_quality)
	_arena_node.set_shake_mult(_shake_mult)
	var vp_cur: Viewport = get_viewport()
	var vp_sz_cur: Vector2 = size if (size.x > 1.0 and size.y > 1.0) else (vp_cur.get_visible_rect().size if vp_cur != null else Vector2(1280.0, 720.0))
	_arena_node.set_viewport_aspect(vp_sz_cur.x / maxf(1.0, vp_sz_cur.y))
	var cur_r_gf: int = int(_bracket.get("current_round", 0)) + 1
	var tot_r_gf: int = maxi(1, int(_bracket.get("rounds", 1)))
	var is_gf: bool = (tot_r_gf > 1 and cur_r_gf == tot_r_gf)
	_arena_node.set_is_grand_final(is_gf)
	_arena_node.set_speed_mult(_speed_mult)
	_arena_node.set_live_tick_enabled(false)
	_arena_node.setup_match(_active_match, _atlas, str(_active_match.get("stake_id", _selected_stake)))

	if _audio != null and _audio.has_method("set_music_context"):
		_audio.set_music_context("coliseum_final" if is_gf else ("coliseum_2" if (midx % 2 == 1) else "coliseum"))

	_populate_walkout_card(is_gf, cur_r_gf, tot_r_gf)
	_auto_next_active = false
	_auto_next_paused = false
	_in_arena = false
	_curtain_active = true
	_curtain_t = CURTAIN_SECONDS
	if _curtain_tip_lbl != null:
		_curtain_tip_lbl.text = ARENA_TIPS[posmod(midx + int(_elapsed_tip_idx()), ARENA_TIPS.size())]
	_show_view("curtain")
	_prepare_arena_hud()
	_refresh_arena_hud()
	_apply_safe_margins()
	return true


func _elapsed_tip_idx() -> int:
	return int(Time.get_ticks_msec() / 1000)


func _finish_curtain_to_arena() -> void:
	_curtain_active = false
	_in_arena = true
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_live_tick_enabled(true)
	_apply_safe_margins()
	var dh: Node = _dbg_hud()
	if dh != null:
		dh.call("set_arena_ref", _arena_node)
		dh.call("set_arena_mode", true)
		dh.call("record_action", "fight_start")
	_show_view("arena")
	if _walkout_bar != null:
		_walkout_bar.visible = true
	_play_sfx("walkout_confirm")


func _park_arena() -> void:
	_in_arena = false
	_curtain_active = false
	var dh: Node = _dbg_hud()
	if dh != null:
		dh.call("set_arena_mode", false)
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_live_tick_enabled(false)
		_arena_node.park_arena()
	if _sub_vp != null:
		_sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_sub_vp.process_mode = Node.PROCESS_MODE_DISABLED


func _destroy_arena_node() -> void:
	_park_arena()
	_arena_signals_wired = false
	if _arena_node != null and is_instance_valid(_arena_node):
		if _arena_node.match_finished.is_connected(_on_arena_match_finished):
			_arena_node.match_finished.disconnect(_on_arena_match_finished)
		if _arena_node.intervention_triggered.is_connected(_on_arena_intervention):
			_arena_node.intervention_triggered.disconnect(_on_arena_intervention)
		if _arena_node.arena_log_event.is_connected(_on_arena_log_event):
			_arena_node.arena_log_event.disconnect(_on_arena_log_event)
		if _arena_node.arena_sfx_event.is_connected(_on_arena_sfx_event):
			_arena_node.arena_sfx_event.disconnect(_on_arena_sfx_event)
		_arena_node.cleanup_arena()
		if _arena_node.get_parent() != null:
			_arena_node.get_parent().remove_child(_arena_node)
		_arena_node.queue_free()
	_arena_node = null
	if _sub_vp != null:
		for ch: Node in _sub_vp.get_children():
			_sub_vp.remove_child(ch)
			ch.queue_free()


func _teardown_arena() -> void:
	_park_arena()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	theme = PixelTheme.build_atlas_theme()
	_hp_fill_hi = PixelTheme.make_bar_fill(PixelTheme.COL_EMERALD)
	_hp_fill_mid = PixelTheme.make_bar_fill(PixelTheme.COL_AMBER)
	_hp_fill_lo = PixelTheme.make_bar_fill(PixelTheme.COL_CRIMSON)
	_ladder_box_active = PixelTheme.make_glass_panel(4, Color(0.14, 0.095, 0.05, 0.94), PixelTheme.COL_BORDER_GOLD, 0, 6.0, 2.0)
	_ladder_box_idle = PixelTheme.make_glass_panel(4, Color(0.07, 0.05, 0.036, 0.90), PixelTheme.COL_BORDER_SUBTLE, 0, 6.0, 2.0)
	_ladder_box_tbd = PixelTheme.make_glass_panel(4, Color(0.06, 0.045, 0.032, 0.72), PixelTheme.COL_BORDER_SUBTLE, 0, 6.0, 2.0)

	# Detached ArenaSubViewport (live direct child of ColiseumModal, NOT inside SubViewportContainer)
	_sub_vp = SubViewport.new()
	_sub_vp.name = "ArenaSubViewport"
	_sub_vp.size = Vector2i(STAGE_W, STAGE_H)
	_sub_vp.disable_3d = true
	_sub_vp.transparent_bg = false
	_sub_vp.handle_input_locally = false
	_sub_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_sub_vp)

	# Full-screen dark espresso dimmer for Lobby / Fallout backdrops
	_dimmer = ColorRect.new()
	_dimmer.name = "BackdropDimmer"
	_dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dimmer.color = Color(0.035, 0.024, 0.016, 0.94)
	_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dimmer)

	_build_arena_view()
	_build_lobby_view()
	_build_fallout_view()
	_build_curtain_view()
	_apply_safe_margins()
	_show_view("lobby")


func _apply_safe_margins() -> void:
	var vp: Viewport = get_viewport()
	var vp_sz: Vector2 = size
	if (vp_sz.x <= 1.0 or vp_sz.y <= 1.0) and vp != null:
		vp_sz = vp.get_visible_rect().size
	if vp_sz.x <= 1.0 or vp_sz.y <= 1.0:
		vp_sz = Vector2(1280.0, 720.0)

	var win_sz: Vector2i = DisplayServer.window_get_size()
	var sx: float = vp_sz.x / float(maxi(1, win_sz.x)) if win_sz.x > 0 else 1.0
	var sy: float = vp_sz.y / float(maxi(1, win_sz.y)) if win_sz.y > 0 else 1.0

	var cut_l: int = 0
	var cut_r: int = 0
	var cut_t: int = 0
	var cut_b: int = 0
	if win_sz.x > 0 and win_sz.y > 0:
		var cutouts: Array[Rect2] = DisplayServer.get_display_cutouts()
		for c_phys: Rect2 in cutouts:
			var cv := Rect2(c_phys.position.x * sx, c_phys.position.y * sy, c_phys.size.x * sx, c_phys.size.y * sy)
			if cv.size.x <= 0.0 or cv.size.y <= 0.0:
				continue
			if cv.position.x <= vp_sz.x * 0.20 and cv.end.x < vp_sz.x * 0.35:
				cut_l = maxi(cut_l, int(ceilf(cv.end.x)) + 8)
			elif cv.end.x >= vp_sz.x * 0.80 and cv.position.x > vp_sz.x * 0.65:
				cut_r = maxi(cut_r, int(ceilf(vp_sz.x - cv.position.x)) + 8)
			elif cv.position.y <= vp_sz.y * 0.20 and cv.end.y < vp_sz.y * 0.30:
				cut_t = maxi(cut_t, int(ceilf(cv.end.y)) + 6)
			elif cv.end.y >= vp_sz.y * 0.80 and cv.position.y > vp_sz.y * 0.70:
				cut_b = maxi(cut_b, int(ceilf(vp_sz.y - cv.position.y)) + 6)

		var safe: Rect2i = DisplayServer.get_display_safe_area()
		if safe.size.x > 0 and safe.size.y > 0:
			var safe_l: int = int(ceilf(float(safe.position.x) * sx))
			var safe_t: int = int(ceilf(float(safe.position.y) * sy))
			var safe_r: int = int(ceilf(float(win_sz.x - safe.end.x) * sx))
			var safe_b: int = int(ceilf(float(win_sz.y - safe.end.y) * sy))
			# Only fold in non-trivial inset edges so smart per-edge clearance stays tight
			if safe_l > 8 and safe_l < int(vp_sz.x * 0.25):
				cut_l = maxi(cut_l, safe_l + 6)
			if safe_r > 8 and safe_r < int(vp_sz.x * 0.25):
				cut_r = maxi(cut_r, safe_r + 6)
			if safe_t > 6 and safe_t < int(vp_sz.y * 0.20):
				cut_t = maxi(cut_t, safe_t + 4)
			if safe_b > 6 and safe_b < int(vp_sz.y * 0.20):
				cut_b = maxi(cut_b, safe_b + 4)

	var a_l: int = maxi(14, cut_l)
	var a_r: int = maxi(14, cut_r)
	var a_t: int = maxi(20, cut_t) # Guarantee clearance below Android status bar!
	var a_b: int = maxi(10, cut_b)
	if _arena_hud_margin != null:
		_arena_hud_margin.add_theme_constant_override("margin_left", a_l)
		_arena_hud_margin.add_theme_constant_override("margin_right", a_r)
		_arena_hud_margin.add_theme_constant_override("margin_top", a_t)
		_arena_hud_margin.add_theme_constant_override("margin_bottom", a_b)

	var m_l: int = maxi(16, cut_l)
	var m_r: int = maxi(16, cut_r)
	var m_t: int = maxi(10, cut_t)
	var m_b: int = maxi(10, cut_b)
	if _lobby_margin != null:
		_lobby_margin.add_theme_constant_override("margin_left", m_l)
		_lobby_margin.add_theme_constant_override("margin_right", m_r)
		_lobby_margin.add_theme_constant_override("margin_top", m_t)
		_lobby_margin.add_theme_constant_override("margin_bottom", m_b)
	if _fallout_margin != null:
		_fallout_margin.add_theme_constant_override("margin_left", m_l)
		_fallout_margin.add_theme_constant_override("margin_right", m_r)
		_fallout_margin.add_theme_constant_override("margin_top", m_t)
		_fallout_margin.add_theme_constant_override("margin_bottom", m_b)

	var usable_w: float = maxf(480.0, vp_sz.x - float(m_l + m_r) - 16.0)
	if _lobby_panel != null:
		_lobby_panel.custom_minimum_size = Vector2(minf(usable_w, MAX_LOBBY_W), 0.0)
	if _fallout_panel != null:
		_fallout_panel.custom_minimum_size = Vector2(minf(usable_w, MAX_FALLOUT_W), 0.0)
	var arena_usable_w: float = maxf(480.0, vp_sz.x - float(a_l + a_r))
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_viewport_aspect(vp_sz.x / maxf(1.0, vp_sz.y))
	if _bottom_dock_wrap != null:
		_bottom_dock_wrap.custom_minimum_size = Vector2(minf(arena_usable_w, MAX_DOCK_W), 48.0)
	if _walkout_bar != null:
		var wb_half_w: float = minf(310.0, maxf(180.0, (arena_usable_w - 24.0) * 0.5))
		_walkout_bar.offset_left = -wb_half_w
		_walkout_bar.offset_right = wb_half_w
		_walkout_bar.offset_top = -88.0
		_walkout_bar.offset_bottom = 88.0
	var dh_m: Node = _dbg_hud()
	if dh_m != null and dh_m.has_method("set_arena_strip_top"):
		dh_m.call("set_arena_strip_top", float(a_t) + 196.0)


func _cancel_view_tween(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		return
	var nid: int = node.get_instance_id()
	if _view_tweens.has(nid):
		var old_tw: Tween = _view_tweens[nid] as Tween
		if old_tw != null and is_instance_valid(old_tw):
			old_tw.kill()
		_view_tweens.erase(nid)


func _soft_fade_node(node: Control, slide_y: float = 10.0, dur: float = 0.18) -> void:
	if node == null or not is_instance_valid(node):
		return
	_cancel_view_tween(node)
	var nid: int = node.get_instance_id()
	if not is_inside_tree():
		node.modulate.a = 1.0
		return
	node.modulate.a = 0.0
	var tw: Tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(node, "modulate:a", 1.0, dur)
	if absf(slide_y) > 0.1 and node is PanelContainer:
		var base_y: float = node.position.y
		node.position.y = base_y + slide_y
		tw.set_parallel(true)
		tw.tween_property(node, "position:y", base_y, dur + 0.02)
	_view_tweens[nid] = tw


func get_active_view_tween_count() -> int:
	var alive: int = 0
	for k in _view_tweens.keys():
		var tw: Tween = _view_tweens[k] as Tween
		if tw != null and is_instance_valid(tw) and tw.is_running():
			alive += 1
	return alive


func get_sticky_bar_info() -> Dictionary:
	var outside_scroll: bool = false
	if _sticky_cta_bar != null and _lobby_scroll != null:
		outside_scroll = not _lobby_scroll.is_ancestor_of(_sticky_cta_bar)
	var rect: Rect2 = _sticky_cta_bar.get_global_rect() if _sticky_cta_bar != null else Rect2()
	return {
		"exists": _sticky_cta_bar != null,
		"outside_scroll": outside_scroll,
		"rect": rect,
		"visible": _sticky_cta_bar.visible if _sticky_cta_bar != null else false,
	}


func get_tug_of_war_state() -> Dictionary:
	return _last_tow_state.duplicate(true)


func _show_view(which: String) -> void:
	var show_arena: bool = (which == "arena")
	var show_fallout: bool = (which == "fallout")
	var show_curtain: bool = (which == "curtain")
	var show_lobby: bool = (which == "lobby")
	# Keep dimmed vignetted arena visible behind Fallout instead of opaque black void!
	if _dimmer != null:
		_dimmer.visible = not show_arena and not show_curtain
		_dimmer.color = Color(0.035, 0.022, 0.015, 0.56) if show_fallout else Color(0.035, 0.024, 0.016, 0.92)
	if _lobby_view != null:
		var was_l: bool = _lobby_view.visible
		_lobby_view.visible = show_lobby
		if show_lobby and not was_l:
			_soft_fade_node(_lobby_panel, 0.0, 0.18)
		elif not show_lobby:
			_cancel_view_tween(_lobby_panel)
			if _lobby_panel != null:
				_lobby_panel.modulate.a = 1.0
	if _arena_view != null:
		_arena_view.visible = show_arena or show_fallout
	if _arena_hud_margin != null:
		_arena_hud_margin.visible = show_arena
	if _fallout_view != null:
		var was_f: bool = _fallout_view.visible
		_fallout_view.visible = show_fallout
		if show_fallout and not was_f:
			_soft_fade_node(_fallout_panel, 0.0, 0.20)
		elif not show_fallout:
			_cancel_view_tween(_fallout_panel)
			if _fallout_panel != null:
				_fallout_panel.modulate.a = 1.0
	if _curtain_view != null:
		var was_c: bool = _curtain_view.visible
		_curtain_view.visible = show_curtain
		if show_curtain and not was_c:
			_soft_fade_node(_curtain_view, 0.0, 0.16)
		elif not show_curtain:
			_cancel_view_tween(_curtain_view)
			_curtain_view.modulate.a = 1.0


func _make_heading_label(text: String, font_sz: int, col: Color = PixelTheme.COL_GOLD_TEXT, bold: bool = true) -> Label:
	var lbl := Label.new()
	lbl.text = text
	if font_sz >= 22:
		lbl.add_theme_font_override("font", UITheme.get_display_font_bold() if bold else UITheme.get_display_font())
	else:
		lbl.add_theme_font_override("font", UITheme.get_ui_font_bold() if bold else UITheme.get_ui_font())
	lbl.add_theme_font_size_override("font_size", maxi(font_sz, UITheme.FONT_BADGE))
	lbl.add_theme_color_override("font_color", col)
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return lbl


func _make_btn(text: String, min_w: float = 84.0, min_h: float = UITheme.BTN_MIN_H, gold: bool = false, font_sz: int = UITheme.MIN_BUTTON_FONT) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(min_w, maxf(min_h, UITheme.BTN_MIN_H))
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	UITheme.style_button(btn, "primary" if gold else "secondary", maxi(font_sz, UITheme.MIN_BUTTON_FONT), maxf(min_h, UITheme.BTN_MIN_H))
	return btn


# ------------------------------------------------------------------------------
# Arena View (Full-Bleed TextureRect + Floating Non-Blocking HUD Overlay)
# ------------------------------------------------------------------------------

func _build_arena_view() -> void:
	_arena_view = Control.new()
	_arena_view.name = "ArenaView"
	_arena_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arena_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_arena_view)

	# Full-bleed edge-to-edge stage TextureRect (zero letterboxing, zero oak border void)
	_stage_rect = TextureRect.new()
	_stage_rect.name = "ArenaStageRect"
	_stage_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stage_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_stage_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_stage_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage_rect.texture = _sub_vp.get_texture()
	_stage_rect.gui_input.connect(_on_stage_rect_gui_input)
	_arena_view.add_child(_stage_rect)

	# Floating HUD margin wrapper (smart per-edge cutout clearance; empty areas IGNORE input!)
	_arena_hud_margin = MarginContainer.new()
	_arena_hud_margin.name = "ArenaHudMargin"
	_arena_hud_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arena_hud_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arena_view.add_child(_arena_hud_margin)

	var overlay := VBoxContainer.new()
	overlay.name = "ArenaHudOverlay"
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_theme_constant_override("separation", 6)
	_arena_hud_margin.add_child(overlay)

	# Floating Top HP / Round HUD bar
	var top_bar := HBoxContainer.new()
	top_bar.name = "TopHudRow"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 8)
	overlay.add_child(top_bar)

	var hud_a: Dictionary = _build_fighter_hud(top_bar, true)
	_hud_a_port = hud_a["port"] as TextureRect
	_hud_a_arch_icon = hud_a["arch_icon"] as TextureRect
	_hud_a_name = hud_a["name"] as Label
	_hud_a_empire = hud_a["empire"] as Label
	_hud_a_hp = hud_a["bar"] as ProgressBar
	_hud_a_hp_lbl = hud_a["hp_lbl"] as Label
	_hud_a_fury = hud_a["fury_bar"] as ProgressBar

	# Generous center Round / Timer pill (zero "ROU" truncation)
	var mid_box := PanelContainer.new()
	mid_box.name = "CenterRoundPanel"
	mid_box.custom_minimum_size = Vector2(154.0, 56.0)
	mid_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_box.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(8, Color(0.08, 0.055, 0.038, 0.84), PixelTheme.COL_BORDER_GLASS, 4, 10.0, 5.0))
	top_bar.add_child(mid_box)

	var mid_v := VBoxContainer.new()
	mid_v.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_v.add_theme_constant_override("separation", 1)
	mid_box.add_child(mid_v)

	_round_lbl = _make_heading_label("1v1 DUEL", 11, PixelTheme.COL_GOLD, false)
	_round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_lbl.clip_text = false
	_round_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_round_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_v.add_child(_round_lbl)

	_timer_lbl = Label.new()
	_timer_lbl.text = "00:00"
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_timer_lbl.add_theme_font_size_override("font_size", 16)
	_timer_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_timer_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.005, 1.0))
	_timer_lbl.add_theme_constant_override("outline_size", 3)
	_timer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_v.add_child(_timer_lbl)

	var hud_b: Dictionary = _build_fighter_hud(top_bar, false)
	_hud_b_port = hud_b["port"] as TextureRect
	_hud_b_arch_icon = hud_b["arch_icon"] as TextureRect
	_hud_b_name = hud_b["name"] as Label
	_hud_b_empire = hud_b["empire"] as Label
	_hud_b_hp = hud_b["bar"] as ProgressBar
	_hud_b_hp_lbl = hud_b["hp_lbl"] as Label
	_hud_b_fury = hud_b["fury_bar"] as ProgressBar

	# Compact stacked Team HP/Fury strips + Top-Center Tug-of-War Team HP Bar
	var strips_row := HBoxContainer.new()
	strips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strips_row.add_theme_constant_override("separation", 10)
	overlay.add_child(strips_row)
	_team_a_strip_wrap = _build_team_strips(strips_row, true, _team_a_strips)

	var tow_center := CenterContainer.new()
	tow_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tow_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strips_row.add_child(tow_center)

	_tow_panel = PanelContainer.new()
	_tow_panel.name = "TugOfWarPanel"
	_tow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tow_panel.add_theme_stylebox_override("panel", UITheme.make_compact_panel(10.0, 4.0))
	_tow_panel.visible = false
	tow_center.add_child(_tow_panel)

	_tow_wrap = VBoxContainer.new()
	_tow_wrap.name = "TugOfWarWrap"
	_tow_wrap.custom_minimum_size = Vector2(210.0, 0.0)
	_tow_wrap.add_theme_constant_override("separation", 2)
	_tow_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tow_wrap.visible = true
	_tow_panel.add_child(_tow_wrap)

	var tow_pips_row := HBoxContainer.new()
	tow_pips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tow_wrap.add_child(tow_pips_row)
	_tow_pips_a = Label.new()
	_tow_pips_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_pips_a.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_tow_pips_a.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
	_tow_pips_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_pips_row.add_child(_tow_pips_a)
	_tow_pips_b = Label.new()
	_tow_pips_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_pips_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tow_pips_b.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_tow_pips_b.add_theme_color_override("font_color", PixelTheme.COL_SKY)
	_tow_pips_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_pips_row.add_child(_tow_pips_b)

	var tow_bar_bg := PanelContainer.new()
	tow_bar_bg.custom_minimum_size = Vector2(210.0, 12.0)
	tow_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_bar_bg.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(4, Color(0.05, 0.035, 0.024, 0.90), PixelTheme.COL_BORDER_SUBTLE, 0, 2.0, 2.0))
	_tow_wrap.add_child(tow_bar_bg)

	var tow_hbox := HBoxContainer.new()
	tow_hbox.add_theme_constant_override("separation", 2)
	tow_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_bar_bg.add_child(tow_hbox)
	_tow_bar_a = ColorRect.new()
	_tow_bar_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_bar_a.size_flags_stretch_ratio = 1.0
	_tow_bar_a.color = PixelTheme.COL_GOLD
	_tow_bar_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_hbox.add_child(_tow_bar_a)
	_tow_bar_b = ColorRect.new()
	_tow_bar_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_bar_b.size_flags_stretch_ratio = 1.0
	_tow_bar_b.color = PixelTheme.COL_SKY
	_tow_bar_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_hbox.add_child(_tow_bar_b)

	_team_b_strip_wrap = _build_team_strips(strips_row, false, _team_b_strips)

	# Open middle spacer (MOUSE_FILTER_IGNORE so tap-to-aim goes straight to ArenaStageRect!)
	var mid_spacer := Control.new()
	mid_spacer.name = "MiddleTapSpacer"
	mid_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(mid_spacer)

	# Compact translucent live event ticker pill
	var ticker_center := CenterContainer.new()
	ticker_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(ticker_center)

	_ticker_panel = PanelContainer.new()
	_ticker_panel.name = "TickerPanel"
	_ticker_panel.custom_minimum_size = Vector2(360.0, 26.0)
	_ticker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticker_panel.add_theme_stylebox_override("panel", UITheme.make_hud_strip(12.0, 3.0))
	ticker_center.add_child(_ticker_panel)

	_ticker_lbl = Label.new()
	_ticker_lbl.text = "Tap the sand pit to strike · Choose hazard below"
	_ticker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ticker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticker_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_ticker_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_ticker_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	_ticker_lbl.clip_text = false
	_ticker_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticker_panel.add_child(_ticker_lbl)

	# Floating Bottom Intervention Dock (centered readable bar, >= 48px touch targets)
	var dock_center := CenterContainer.new()
	dock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dock_center)

	_bottom_dock_wrap = HBoxContainer.new()
	_bottom_dock_wrap.name = "BottomDockRow"
	_bottom_dock_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_bottom_dock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_dock_wrap.add_theme_constant_override("separation", 6)
	dock_center.add_child(_bottom_dock_wrap)

	_target_btn = _make_btn("Target: B", 88.0, 48.0)
	_target_btn.pressed.connect(_on_toggle_target)
	_bottom_dock_wrap.add_child(_target_btn)

	_bless_btn = _make_btn("Bless", 76.0, 48.0)
	_bless_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bless_btn.pressed.connect(_on_intervention_pressed.bind("bless"))
	_bottom_dock_wrap.add_child(_bless_btn)

	_bolt_btn = _make_btn("Lightning", 92.0, 48.0)
	_bolt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bolt_btn.pressed.connect(_on_intervention_pressed.bind("lightning"))
	_bottom_dock_wrap.add_child(_bolt_btn)

	_lava_btn = _make_btn("Lava Vent", 92.0, 48.0)
	_lava_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lava_btn.pressed.connect(_on_intervention_pressed.bind("lava_vent"))
	_bottom_dock_wrap.add_child(_lava_btn)

	var beast_btn: Button = _make_btn("Beast", 78.0, 48.0)
	beast_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	beast_btn.pressed.connect(_on_intervention_pressed.bind("unleash_beast"))
	_bottom_dock_wrap.add_child(beast_btn)

	_speed_btn = _make_btn("1x", 56.0, 48.0)
	_speed_btn.pressed.connect(_on_toggle_speed)
	_bottom_dock_wrap.add_child(_speed_btn)

	var skip_btn: Button = _make_btn("Skip", 62.0, 48.0)
	skip_btn.pressed.connect(_on_skip_bout)
	_bottom_dock_wrap.add_child(skip_btn)

	var exit_btn: Button = _make_btn("Exit", 60.0, 48.0)
	exit_btn.pressed.connect(close_coliseum)
	_bottom_dock_wrap.add_child(exit_btn)

	_refresh_hazard_highlights()


func _build_fighter_hud(parent: HBoxContainer, is_left: bool) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(8, Color(0.08, 0.055, 0.038, 0.80), PixelTheme.COL_BORDER_SUBTLE, 3, 8.0, 4.0))
	parent.add_child(panel)

	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	panel.add_child(row)

	var port := TextureRect.new()
	port.custom_minimum_size = Vector2(44.0, 44.0)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	port.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 1)

	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_BEGIN if is_left else BoxContainer.ALIGNMENT_END
	name_row.add_theme_constant_override("separation", 4)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_row)

	var arch_icon := TextureRect.new()
	arch_icon.custom_minimum_size = Vector2(16.0, 16.0)
	arch_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arch_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arch_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arch_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	arch_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var name_lbl := _make_heading_label("Fighter", 13, PixelTheme.COL_GOLD_TEXT, false)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if is_left:
		name_row.add_child(arch_icon)
		name_row.add_child(name_lbl)
	else:
		name_row.add_child(name_lbl)
		name_row.add_child(arch_icon)

	var empire_lbl := Label.new()
	empire_lbl.text = "Empire"
	empire_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	empire_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	empire_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	empire_lbl.clip_text = true
	empire_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	empire_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(empire_lbl)

	var hp_bar := ProgressBar.new()
	hp_bar.custom_minimum_size = Vector2(0, 18.0)
	hp_bar.show_percentage = false
	hp_bar.min_value = 0.0
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_theme_stylebox_override("background", PixelTheme.make_bar_bg())
	hp_bar.add_theme_stylebox_override("fill", PixelTheme.make_bar_fill(PixelTheme.COL_EMERALD))
	vb.add_child(hp_bar)

	var hp_lbl := Label.new()
	hp_lbl.text = "100 / 100"
	hp_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	hp_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	hp_lbl.add_theme_color_override("font_color", Color.WHITE)
	hp_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.005, 1.0))
	hp_lbl.add_theme_constant_override("outline_size", 4)
	hp_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	hp_lbl.add_theme_constant_override("shadow_offset_x", 1)
	hp_lbl.add_theme_constant_override("shadow_offset_y", 1)
	hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_child(hp_lbl)

	var fury_gap := Control.new()
	fury_gap.custom_minimum_size = Vector2(0, 3.0)
	vb.add_child(fury_gap)

	var fury_bar := ProgressBar.new()
	fury_bar.custom_minimum_size = Vector2(0, 8.0)
	fury_bar.show_percentage = false
	fury_bar.min_value = 0.0
	fury_bar.max_value = 100.0
	fury_bar.value = 0.0
	fury_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fbg := StyleBoxFlat.new()
	fbg.bg_color = Color(0.06, 0.04, 0.025, 0.95)
	fbg.border_color = Color(0.28, 0.20, 0.10, 1.0)
	fbg.set_border_width_all(1)
	fbg.set_corner_radius_all(3)
	fury_bar.add_theme_stylebox_override("background", fbg)
	var ffill := StyleBoxFlat.new()
	ffill.bg_color = Color(1.0, 0.80, 0.16, 1.0)
	ffill.set_corner_radius_all(2)
	fury_bar.add_theme_stylebox_override("fill", ffill)
	vb.add_child(fury_bar)

	if is_left:
		row.add_child(port)
		row.add_child(vb)
	else:
		row.add_child(vb)
		row.add_child(port)

	return {"port": port, "arch_icon": arch_icon, "name": name_lbl, "empire": empire_lbl, "bar": hp_bar, "hp_lbl": hp_lbl, "fury_bar": fury_bar}


# ------------------------------------------------------------------------------
# Lobby View (Centered Readable Card + Hero Cycling + Bracket Ladder Preview)
# ------------------------------------------------------------------------------

func _build_lobby_view() -> void:
	_lobby_view = Control.new()
	_lobby_view.name = "LobbyView"
	_lobby_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lobby_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_lobby_view)

	_lobby_margin = MarginContainer.new()
	_lobby_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lobby_view.add_child(_lobby_margin)

	var lobby_outer_vb := VBoxContainer.new()
	lobby_outer_vb.name = "LobbyOuterVBox"
	lobby_outer_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lobby_outer_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lobby_outer_vb.add_theme_constant_override("separation", 8)
	_lobby_margin.add_child(lobby_outer_vb)

	var scroll := ScrollContainer.new()
	scroll.name = "LobbyScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone = 12
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lobby_outer_vb.add_child(scroll)
	_lobby_scroll = scroll

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	_lobby_panel = PanelContainer.new()
	_lobby_panel.name = "LobbyPanel"
	_lobby_panel.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 18.0, 14.0))
	center.add_child(_lobby_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_lobby_panel.add_child(vb)

	# Header row with compact Setup / Bracket tab pills
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)
	var title := _make_heading_label("THE GRAND COLISEUM", UITheme.FONT_TITLE, UITheme.COL_GOLD_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	_lobby_tab_setup_btn = _make_btn("Setup", 78.0, 40.0, true, 12)
	_lobby_tab_setup_btn.pressed.connect(func() -> void:
		_lobby_tab_mode = "setup"
		_apply_lobby_tab_visibility()
		_play_sfx("tab")
	)
	hdr.add_child(_lobby_tab_setup_btn)
	_lobby_tab_bracket_btn = _make_btn("Bracket", 84.0, 40.0, false, 12)
	_lobby_tab_bracket_btn.pressed.connect(func() -> void:
		_lobby_tab_mode = "bracket"
		_apply_lobby_tab_visibility()
		_play_sfx("tab")
	)
	hdr.add_child(_lobby_tab_bracket_btn)
	var close_top: Button = _make_btn("Close", 74.0, 40.0, false, 12)
	close_top.pressed.connect(close_coliseum)
	hdr.add_child(close_top)

	_lobby_setup_section = VBoxContainer.new()
	_lobby_setup_section.add_theme_constant_override("separation", 8)
	vb.add_child(_lobby_setup_section)
	var setup_vb: VBoxContainer = _lobby_setup_section

	# Mode selector (wrapped cleanly for phone landscape safe areas)
	var mode_row := HFlowContainer.new()
	mode_row.add_theme_constant_override("h_separation", 6)
	mode_row.add_theme_constant_override("v_separation", 6)
	mode_row.alignment = FlowContainer.ALIGNMENT_CENTER
	setup_vb.add_child(mode_row)
	for pair in [
		["1v1", "1v1"], ["2v2", "2v2"], ["3v3", "3v3"], ["4v4", "4v4"], ["emp_clash", "Emp Clash"],
		["4emp", "4-Emp Cup"], ["8emp", "8-Emp Cup"],
		["2v2_4", "2v2 4T"], ["2v2_8", "2v2 8T"], ["3v3_4", "3v3 4T"], ["3v3_8", "3v3 8T"], ["4v4_4", "4v4 4T"], ["4v4_8", "4v4 8T"],
	]:
		var m_id: String = str(pair[0])
		var min_bw: float = 68.0 if m_id.length() <= 3 else 88.0
		var btn: Button = _make_btn(str(pair[1]), min_bw, 40.0, false, 11)
		btn.pressed.connect(_on_select_mode.bind(m_id))
		mode_row.add_child(btn)
		_mode_btns[m_id] = btn

	# VS Fighter Cards
	var vs_row := HBoxContainer.new()
	vs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vs_row.add_theme_constant_override("separation", 10)
	setup_vb.add_child(vs_row)

	var card_a: Dictionary = _build_fighter_card(vs_row, 0)
	_card_a_port = card_a["port"] as TextureRect
	_card_a_bar = card_a["bar"] as ColorRect
	_card_a_name = card_a["name"] as Label
	_card_a_arch_icon = card_a["arch_icon"] as TextureRect
	_card_a_meta = card_a["meta"] as Label
	_hero_prev_a = card_a["hero_prev"] as Button
	_hero_next_a = card_a["hero_next"] as Button

	var vs_lbl := Label.new()
	vs_lbl.text = "VS"
	vs_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	vs_lbl.add_theme_font_size_override("font_size", 28)
	vs_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
	vs_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 1.0))
	vs_lbl.add_theme_constant_override("outline_size", 4)
	vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_lbl.custom_minimum_size = Vector2(48.0, 44.0)
	vs_lbl.clip_text = false
	vs_row.add_child(vs_lbl)

	var card_b: Dictionary = _build_fighter_card(vs_row, 1)
	_card_b_port = card_b["port"] as TextureRect
	_card_b_bar = card_b["bar"] as ColorRect
	_card_b_name = card_b["name"] as Label
	_card_b_arch_icon = card_b["arch_icon"] as TextureRect
	_card_b_meta = card_b["meta"] as Label
	_hero_prev_b = card_b["hero_prev"] as Button
	_hero_next_b = card_b["hero_next"] as Button

	_lobby_note_lbl = Label.new()
	_lobby_note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_note_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
	_lobby_note_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_lobby_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	setup_vb.add_child(_lobby_note_lbl)

	# 5 Divine Decree stake buttons
	var stake_hdr := _make_heading_label("DIVINE DECREE STAKE", 13, PixelTheme.COL_GOLD_TEXT, false)
	stake_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stake_hdr.clip_text = false
	setup_vb.add_child(stake_hdr)

	var stake_row := HBoxContainer.new()
	stake_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stake_row.add_theme_constant_override("separation", 6)
	setup_vb.add_child(stake_row)
	for sid: String in ColiseumSystem.get_stake_ids():
		var sd: Dictionary = ColiseumSystem.get_stake_def(sid)
		var sbtn: Button = _make_btn(str(sd["label"]), 92.0, 42.0, false, 12)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(_on_select_stake.bind(sid))
		stake_row.add_child(sbtn)
		_stake_btns[sid] = sbtn

	_stake_desc_lbl = Label.new()
	_stake_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stake_desc_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
	_stake_desc_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_stake_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	setup_vb.add_child(_stake_desc_lbl)

	# Bracket & Recent Pit History tab container (keeps Setup uncluttered on 960x540!)
	_lobby_bracket_section = VBoxContainer.new()
	_lobby_bracket_section.name = "LobbyBracketSection"
	_lobby_bracket_section.add_theme_constant_override("separation", 8)
	_lobby_bracket_section.visible = false
	vb.add_child(_lobby_bracket_section)

	var lobby_ladder: Dictionary = _build_ladder_widget(_lobby_bracket_section)
	_lobby_ladder_wrap = lobby_ladder["wrap"] as VBoxContainer
	_lobby_ladder_pool = lobby_ladder

	_pit_history_panel = PanelContainer.new()
	_pit_history_panel.name = "RecentPitHistoryPanel"
	_pit_history_panel.add_theme_stylebox_override("panel", PixelTheme.make_subcard_box())
	_pit_history_panel.visible = false
	_lobby_bracket_section.add_child(_pit_history_panel)

	var hist_vb := VBoxContainer.new()
	hist_vb.add_theme_constant_override("separation", 4)
	_pit_history_panel.add_child(hist_vb)

	var hist_hdr: Label = _make_heading_label("RECENT PIT HISTORY", 13, PixelTheme.COL_GOLD, false)
	hist_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hist_vb.add_child(hist_hdr)

	_pit_history_lbl = Label.new()
	_pit_history_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pit_history_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pit_history_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_pit_history_lbl.add_theme_constant_override("line_spacing", 3)
	_pit_history_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	hist_vb.add_child(_pit_history_lbl)

	# Sticky bottom action bar strictly OUTSIDE ScrollContainer — always visible & tappable!
	_sticky_cta_bar = PanelContainer.new()
	_sticky_cta_bar.name = "StickyActionBar"
	_sticky_cta_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sticky_cta_bar.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(10, Color(0.06, 0.04, 0.026, 0.94), PixelTheme.COL_BORDER_GLASS, 4, 12.0, 8.0))
	lobby_outer_vb.add_child(_sticky_cta_bar)

	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.add_theme_constant_override("separation", 10)
	_sticky_cta_bar.add_child(cta_row)

	_draft_toggle_btn = _make_btn("Draft: Auto", 124.0, 44.0, false, 13)
	_draft_toggle_btn.pressed.connect(_on_toggle_draft_mode)
	cta_row.add_child(_draft_toggle_btn)

	_quick_start_btn = _make_btn("Quick Start", 128.0, 44.0, false, 13)
	_quick_start_btn.pressed.connect(func() -> void:
		_play_sfx("tap")
		quick_start()
	)
	cta_row.add_child(_quick_start_btn)

	var enter_btn: Button = _make_btn("ENTER ARENA", 180.0, 44.0, true, 15)
	enter_btn.pressed.connect(_on_enter_arena_pressed)
	cta_row.add_child(enter_btn)

	var close_bot: Button = _make_btn("Cancel", 94.0, 44.0, false, 13)
	close_bot.pressed.connect(close_coliseum)
	cta_row.add_child(close_bot)


func _build_fighter_card(parent: HBoxContainer, side: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", PixelTheme.make_subcard_box())
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 7)
	panel.add_child(vbox)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0, 4)
	bar.color = PixelTheme.COL_GOLD if side == 0 else PixelTheme.COL_SKY
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	var port_frame := PanelContainer.new()
	port_frame.custom_minimum_size = Vector2(68.0, 68.0)
	port_frame.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(6, Color(0.06, 0.04, 0.03, 0.95), PixelTheme.COL_BORDER_SUBTLE, 0, 3.0, 3.0))
	top_row.add_child(port_frame)

	var port := TextureRect.new()
	port.custom_minimum_size = Vector2(60.0, 60.0)
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	port_frame.add_child(port)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.alignment = BoxContainer.ALIGNMENT_CENTER
	info_box.add_theme_constant_override("separation", 2)
	top_row.add_child(info_box)

	var cname_row := HBoxContainer.new()
	cname_row.add_theme_constant_override("separation", 5)
	info_box.add_child(cname_row)

	var arch_ic := TextureRect.new()
	arch_ic.custom_minimum_size = Vector2(18.0, 18.0)
	arch_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arch_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arch_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arch_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cname_row.add_child(arch_ic)

	var name_lbl := _make_heading_label("Champion", 16, PixelTheme.COL_GOLD_TEXT, false)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cname_row.add_child(name_lbl)

	var meta_lbl := Label.new()
	meta_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	meta_lbl.add_theme_constant_override("line_spacing", 3)
	meta_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_child(meta_lbl)

	var emp_row := HBoxContainer.new()
	emp_row.add_theme_constant_override("separation", 6)
	vbox.add_child(emp_row)

	var prev_emp: Button = _make_btn("< Prev Empire", 90.0, 40.0, false, 12)
	prev_emp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_emp.pressed.connect(_on_cycle_kingdom.bind(side, -1))
	emp_row.add_child(prev_emp)

	var next_emp: Button = _make_btn("Next Empire >", 90.0, 40.0, false, 12)
	next_emp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_emp.pressed.connect(_on_cycle_kingdom.bind(side, 1))
	emp_row.add_child(next_emp)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 6)
	vbox.add_child(hero_row)

	var prev_hero: Button = _make_btn("< Prev Hero", 94.0, UITheme.BTN_MIN_H, false, UITheme.MIN_BUTTON_FONT)
	prev_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_hero.pressed.connect(_on_cycle_hero.bind(side, -1))
	hero_row.add_child(prev_hero)

	var next_hero: Button = _make_btn("Next Hero >", 94.0, UITheme.BTN_MIN_H, false, UITheme.MIN_BUTTON_FONT)
	next_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_hero.pressed.connect(_on_cycle_hero.bind(side, 1))
	hero_row.add_child(next_hero)

	return {
		"port": port,
		"bar": bar,
		"name": name_lbl,
		"arch_icon": arch_ic,
		"meta": meta_lbl,
		"hero_prev": prev_hero,
		"hero_next": next_hero,
	}


# ------------------------------------------------------------------------------
# Pooled Compact Visual Bracket Ladder (Max 8emp = 3 cols: 4 + 2 + 1 = 7 slots)
# ------------------------------------------------------------------------------

func _build_ladder_widget(parent: VBoxContainer) -> Dictionary:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 3)
	wrap.visible = false
	parent.add_child(wrap)

	var hdr := Label.new()
	hdr.text = "TOURNAMENT BRACKET"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	wrap.add_child(hdr)

	var cols_row := HBoxContainer.new()
	cols_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cols_row.add_theme_constant_override("separation", 8)
	wrap.add_child(cols_row)

	var slot_counts: Array[int] = [4, 2, 1]
	var cols: Array[Dictionary] = []
	for ci in range(slot_counts.size()):
		var col_v := VBoxContainer.new()
		col_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_v.alignment = BoxContainer.ALIGNMENT_CENTER
		col_v.add_theme_constant_override("separation", 4)
		cols_row.add_child(col_v)

		var col_hdr := Label.new()
		col_hdr.text = "R%d" % (ci + 1)
		col_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col_hdr.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		col_hdr.add_theme_font_size_override("font_size", 14)
		col_hdr.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
		col_v.add_child(col_hdr)

		var slots: Array[Dictionary] = []
		for _si in range(slot_counts[ci]):
			var box := PanelContainer.new()
			box.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(4, Color(0.07, 0.05, 0.036, 0.90), PixelTheme.COL_BORDER_SUBTLE, 0, 8.0, 3.0))
			col_v.add_child(box)

			var sv := VBoxContainer.new()
			sv.add_theme_constant_override("separation", 1)
			box.add_child(sv)

			var la := Label.new()
			la.add_theme_font_size_override("font_size", 14)
			la.clip_text = true
			la.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sv.add_child(la)

			var lb := Label.new()
			lb.add_theme_font_size_override("font_size", 14)
			lb.clip_text = true
			lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sv.add_child(lb)

			slots.append({"panel": box, "a": la, "b": lb})

		cols.append({"root": col_v, "header": col_hdr, "slots": slots})

	return {"wrap": wrap, "cols": cols}


func _populate_ladder_widget(pool: Dictionary, bracket: Dictionary) -> void:
	if pool.is_empty():
		return
	var wrap: VBoxContainer = pool["wrap"] as VBoxContainer
	var cols: Array = pool["cols"] as Array
	var tot_rounds: int = int(bracket.get("rounds", 1))
	if bracket.is_empty() or tot_rounds <= 1:
		wrap.visible = false
		return

	wrap.visible = true
	var rows: Array[Dictionary] = ColiseumSystem.get_bracket_ladder_rows(bracket)
	var by_round: Array = []
	for r_i in range(tot_rounds):
		by_round.append([])
	for rd: Dictionary in rows:
		var r_idx: int = int(rd.get("round", 0))
		if r_idx >= 0 and r_idx < tot_rounds:
			(by_round[r_idx] as Array).append(rd)

	var expected_per_round: int = int(pow(2.0, float(tot_rounds - 1)))
	for ci in range(cols.size()):
		var cd: Dictionary = cols[ci] as Dictionary
		var col_root: VBoxContainer = cd["root"] as VBoxContainer
		if ci >= tot_rounds:
			col_root.visible = false
			continue
		col_root.visible = true
		var col_hdr: Label = cd["header"] as Label
		if tot_rounds == 2:
			col_hdr.text = "SEMIS" if ci == 0 else "FINAL"
		else:
			if ci == 0:
				col_hdr.text = "QUARTERS"
			elif ci == 1:
				col_hdr.text = "SEMIS"
			else:
				col_hdr.text = "FINAL"

		var slots: Array = cd["slots"] as Array
		var r_matches: Array = by_round[ci] as Array
		var need_slots: int = maxi(1, expected_per_round >> ci)
		for si in range(slots.size()):
			var sl: Dictionary = slots[si] as Dictionary
			var box: PanelContainer = sl["panel"] as PanelContainer
			var la: Label = sl["a"] as Label
			var lb: Label = sl["b"] as Label
			if si >= need_slots:
				box.visible = false
				continue
			box.visible = true
			if si < r_matches.size():
				var md: Dictionary = r_matches[si] as Dictionary
				var ws: int = int(md.get("winner_side", -1))
				var is_act: bool = bool(md.get("active", false))
				var na: String = str(md.get("name_a", "TBD"))
				var nb: String = str(md.get("name_b", "TBD"))
				la.text = ("★ " if ws == 0 else "") + na
				lb.text = ("★ " if ws == 1 else "") + nb
				if ws == 0:
					la.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
					lb.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
				elif ws == 1:
					la.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
					lb.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
				else:
					la.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT if is_act else PixelTheme.COL_TEXT)
					lb.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT if is_act else PixelTheme.COL_TEXT)
				box.add_theme_stylebox_override("panel", _ladder_box_active if is_act else _ladder_box_idle)
			else:
				if tot_rounds >= 3 and ci == 1:
					la.text = "Winner Q%d" % (si * 2 + 1)
					lb.text = "Winner Q%d" % (si * 2 + 2)
				elif ci == tot_rounds - 1:
					la.text = "Winner SF%d" % (si * 2 + 1)
					lb.text = "Winner SF%d" % (si * 2 + 2)
				else:
					la.text = "Winner R%d-%d" % [ci, si * 2 + 1]
					lb.text = "Winner R%d-%d" % [ci, si * 2 + 2]
				la.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
				lb.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
				box.add_theme_stylebox_override("panel", _ladder_box_tbd)


# ------------------------------------------------------------------------------
# Fallout / Round Complete View (Centered Readable Card + Bracket Ladder)
# ------------------------------------------------------------------------------

func _build_fallout_view() -> void:
	_fallout_view = Control.new()
	_fallout_view.name = "FalloutView"
	_fallout_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fallout_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_fallout_view)

	_fallout_margin = MarginContainer.new()
	_fallout_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fallout_view.add_child(_fallout_margin)

	var fallout_outer_vb := VBoxContainer.new()
	fallout_outer_vb.name = "FalloutOuterVBox"
	fallout_outer_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fallout_outer_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fallout_outer_vb.add_theme_constant_override("separation", 8)
	_fallout_margin.add_child(fallout_outer_vb)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone = 12
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fallout_outer_vb.add_child(scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	_fallout_panel = PanelContainer.new()
	_fallout_panel.name = "FalloutPanel"
	_fallout_panel.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 22.0, 18.0))
	center.add_child(_fallout_panel)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 12)
	_fallout_panel.add_child(fv)

	var f_title_center := CenterContainer.new()
	fv.add_child(f_title_center)
	var f_title_ribbon := PanelContainer.new()
	f_title_ribbon.add_theme_stylebox_override("panel", UITheme.make_ribbon_header(20.0, 6.0))
	f_title_center.add_child(f_title_ribbon)
	_fallout_title = _make_heading_label("BOUT CONCLUDED", 23, PixelTheme.COL_GOLD, true)
	_fallout_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_title.clip_text = false
	f_title_ribbon.add_child(_fallout_title)

	var f_div_center := CenterContainer.new()
	fv.add_child(f_div_center)
	f_div_center.add_child(UITheme.make_divider(240.0))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", PixelTheme.make_subcard_box())
	fv.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	card.add_child(cv)

	var win_row := HBoxContainer.new()
	win_row.alignment = BoxContainer.ALIGNMENT_CENTER
	win_row.add_theme_constant_override("separation", 14)
	cv.add_child(win_row)

	_fallout_port = TextureRect.new()
	_fallout_port.custom_minimum_size = Vector2(68.0, 68.0)
	_fallout_port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fallout_port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_fallout_port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	win_row.add_child(_fallout_port)

	var w_info := VBoxContainer.new()
	w_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_info.alignment = BoxContainer.ALIGNMENT_CENTER
	w_info.add_theme_constant_override("separation", 3)
	win_row.add_child(w_info)

	_fallout_winner_lbl = _make_heading_label("VICTOR", 19, PixelTheme.COL_GOLD_TEXT, false)
	_fallout_winner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_winner_lbl.clip_text = false
	w_info.add_child(_fallout_winner_lbl)

	_fallout_tag_lbl = Label.new()
	_fallout_tag_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_fallout_tag_lbl.add_theme_font_size_override("font_size", 15)
	_fallout_tag_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
	_fallout_tag_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 1.0))
	_fallout_tag_lbl.add_theme_constant_override("outline_size", 3)
	_fallout_tag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w_info.add_child(_fallout_tag_lbl)

	_fallout_details_lbl = Label.new()
	_fallout_details_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_details_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_details_lbl.add_theme_font_size_override("font_size", 15)
	_fallout_details_lbl.add_theme_constant_override("line_spacing", 4)
	_fallout_details_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	cv.add_child(_fallout_details_lbl)

	_fallout_bracket_lbl = Label.new()
	_fallout_bracket_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_bracket_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_bracket_lbl.add_theme_font_size_override("font_size", 14)
	_fallout_bracket_lbl.add_theme_color_override("font_color", PixelTheme.COL_SKY)
	cv.add_child(_fallout_bracket_lbl)

	var fallout_ladder: Dictionary = _build_ladder_widget(cv)
	_fallout_ladder_wrap = fallout_ladder["wrap"] as VBoxContainer
	_fallout_ladder_pool = fallout_ladder

	_fallout_stats_lbl = Label.new()
	_fallout_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_stats_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
	_fallout_stats_lbl.add_theme_constant_override("line_spacing", 3)
	_fallout_stats_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	_fallout_stats_lbl.visible = false
	cv.add_child(_fallout_stats_lbl)

	_fallout_countdown_lbl = Label.new()
	_fallout_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_countdown_lbl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	_fallout_countdown_lbl.add_theme_font_size_override("font_size", 14)
	_fallout_countdown_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
	fv.add_child(_fallout_countdown_lbl)

	# Sticky footer strictly OUTSIDE ScrollContainer so primary CTAs stay reachable on 960x540!
	_fallout_sticky_bar = PanelContainer.new()
	_fallout_sticky_bar.name = "FalloutStickyActionBar"
	_fallout_sticky_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fallout_sticky_bar.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(10, Color(0.06, 0.04, 0.026, 0.94), PixelTheme.COL_BORDER_GLASS, 4, 12.0, 8.0))
	fallout_outer_vb.add_child(_fallout_sticky_bar)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 8)
	_fallout_sticky_bar.add_child(btn_row)

	_next_bout_btn = _make_btn("Next Bout Now", 158.0, 48.0, true, 14)
	_next_bout_btn.name = "NextBoutBtn"
	_next_bout_btn.pressed.connect(_on_next_bout_pressed)
	btn_row.add_child(_next_bout_btn)

	_pause_stats_btn = _make_btn("Pause / Fight Stats", 164.0, 48.0, false, 13)
	_pause_stats_btn.pressed.connect(_on_pause_stats_pressed)
	btn_row.add_child(_pause_stats_btn)

	var lobby_btn: Button = _make_btn("New Match", 118.0, 48.0, false, 13)
	lobby_btn.pressed.connect(open_lobby)
	btn_row.add_child(lobby_btn)

	var ret_btn: Button = _make_btn("Return to Realm", 150.0, 48.0, false, 13)
	ret_btn.pressed.connect(close_coliseum)
	btn_row.add_child(ret_btn)
	_fallout_view.visible = false


func _build_curtain_view() -> void:
	_curtain_view = Control.new()
	_curtain_view.name = "ColiseumCurtainView"
	_curtain_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_curtain_view.visible = false
	_curtain_view.gui_input.connect(func(ev: InputEvent) -> void:
		if _curtain_active and ((ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed) or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed)):
			_finish_curtain_to_arena()
			_curtain_view.accept_event()
	)
	add_child(_curtain_view)

	var cbg := ColorRect.new()
	cbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cbg.color = Color(0.06, 0.036, 0.024, 1.0)
	cbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_view.add_child(cbg)

	# Warm-graded existing splash art so the Arena loading curtain is never blank!
	var art_rect := TextureRect.new()
	art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art_rect.modulate = Color(0.92, 0.72, 0.50, 0.82)
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/branding/splash_bg.png"):
		art_rect.texture = load("res://assets/branding/splash_bg.png") as Texture2D
	elif _atlas != null and _atlas.get_v1531_stage_tex() != null:
		var st_at := AtlasTexture.new()
		st_at.atlas = _atlas.get_v1531_stage_tex()
		st_at.region = _atlas.get_v1531_stage_rect("sky_mountains_bg")
		art_rect.texture = st_at
	_curtain_view.add_child(art_rect)

	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.08, 0.044, 0.024, 0.52)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_view.add_child(scrim)

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_view.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460.0, 0.0)
	card.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 18.0, 16.0))
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var hdr: Label = _make_heading_label("THE GRAND COLISEUM", 22, PixelTheme.COL_GOLD, true)
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	var sub := Label.new()
	sub.text = "Raising the iron gates & warming the crowd..."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	sub.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
	vb.add_child(sub)

	_curtain_tip_lbl = Label.new()
	_curtain_tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_curtain_tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_curtain_tip_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_curtain_tip_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	vb.add_child(_curtain_tip_lbl)

	var hint := Label.new()
	hint.text = "Tap anywhere to enter immediately"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	vb.add_child(hint)

	# Skippable per-match walkout banner inside ArenaView!
	if _arena_view != null:
		_walkout_bar = PanelContainer.new()
		_walkout_bar.anchor_left = 0.5
		_walkout_bar.anchor_right = 0.5
		_walkout_bar.anchor_top = 0.5
		_walkout_bar.anchor_bottom = 0.5
		_walkout_bar.offset_left = -310.0
		_walkout_bar.offset_right = 310.0
		_walkout_bar.offset_top = -88.0
		_walkout_bar.offset_bottom = 88.0
		_walkout_bar.visible = false
		_walkout_bar.mouse_filter = Control.MOUSE_FILTER_STOP
		_walkout_bar.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(8, Color(0.06, 0.036, 0.022, 0.90), PixelTheme.COL_GOLD, 2, 18.0, 14.0))
		_walkout_bar.gui_input.connect(func(ev: InputEvent) -> void:
			if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed) or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
				if _arena_node != null and is_instance_valid(_arena_node):
					_arena_node.skip_walkout()
				_walkout_bar.visible = false
				_walkout_bar.accept_event()
		)
		_arena_view.add_child(_walkout_bar)

		var wv := VBoxContainer.new()
		wv.add_theme_constant_override("separation", 7)
		_walkout_bar.add_child(wv)
		_walkout_round_lbl = _make_heading_label("EXHIBITION DUEL", 16, PixelTheme.COL_GOLD, true)
		_walkout_round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wv.add_child(_walkout_round_lbl)
		_walkout_vs_lbl = _make_heading_label("A VS B", 20, PixelTheme.COL_GOLD_TEXT, false)
		_walkout_vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_walkout_vs_lbl.clip_text = false
		_walkout_vs_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wv.add_child(_walkout_vs_lbl)
		_walkout_flavor_lbl = Label.new()
		_walkout_flavor_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_walkout_flavor_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_walkout_flavor_lbl.add_theme_font_size_override("font_size", 14)
		_walkout_flavor_lbl.add_theme_constant_override("line_spacing", 3)
		_walkout_flavor_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
		wv.add_child(_walkout_flavor_lbl)


func _populate_walkout_card(is_gf: bool, cur_r: int, tot_r: int) -> void:
	if _walkout_bar == null:
		return
	var fa: Dictionary = _active_match.get("fighter_a", {}) as Dictionary
	var fb: Dictionary = _active_match.get("fighter_b", {}) as Dictionary
	var rlbl: String = "EXHIBITION DUEL"
	if tot_r > 1:
		rlbl = "GRAND FINAL" if is_gf else ("SEMIFINAL" if (tot_r - cur_r == 1) else "QUARTERFINAL")
	var arch_a: String = str(ColiseumSystem.pick_archetype(fa).get("label", "FIGHTER"))
	var arch_b: String = str(ColiseumSystem.pick_archetype(fb).get("label", "FIGHTER"))
	var t_sz: int = int(_active_match.get("team_size", 1))
	if t_sz > 1:
		rlbl = "%dv%d %s" % [t_sz, t_sz, "EMPIRE CLASH" if str(_active_match.get("mode", "")) == "emp_clash" else "SQUAD BOUT"]
		var syn_a: String = str(_active_match.get("synergy_a", "Warband"))
		var syn_b: String = str(_active_match.get("synergy_b", "Warband"))
		var tn_a: String = str(_active_match.get("team_name_a", fa.get("kingdom_name", "A")))
		var tn_b: String = str(_active_match.get("team_name_b", fb.get("kingdom_name", "B")))
		_walkout_round_lbl.text = rlbl
		_walkout_vs_lbl.text = "%s (%s)\nVS\n%s (%s)" % [tn_a, syn_a, tn_b, syn_b]
	else:
		_walkout_round_lbl.text = rlbl
		_walkout_vs_lbl.text = "%s (%s)\nVS\n%s (%s)" % [str(fa.get("name", "A")), arch_a, str(fb.get("name", "B")), arch_b]
	_walkout_flavor_lbl.text = ColiseumSystem.build_walkout_flavor(str(_active_match.get("stake_id", _selected_stake)), fa, fb, rlbl)


# ------------------------------------------------------------------------------
# State Refresh & Interactions
# ------------------------------------------------------------------------------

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
	var roster_a: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_a)
	var roster_b: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_b)
	_hero_offset_a = posmod(_hero_offset_a, maxi(1, roster_a.size()))
	_hero_offset_b = posmod(_hero_offset_b, maxi(1, roster_b.size()))
	var ca: Dictionary = roster_a[_hero_offset_a]
	var cb: Dictionary = roster_b[_hero_offset_b]
	_populate_fighter_card(ca, _card_a_port, _card_a_bar, _card_a_name, _card_a_meta, _hero_offset_a, roster_a.size())
	_populate_fighter_card(cb, _card_b_port, _card_b_bar, _card_b_name, _card_b_meta, _hero_offset_b, roster_b.size())

	if _hero_prev_a != null:
		_hero_prev_a.disabled = (roster_a.size() <= 1)
	if _hero_next_a != null:
		_hero_next_a.disabled = (roster_a.size() <= 1)
	if _hero_prev_b != null:
		_hero_prev_b.disabled = (roster_b.size() <= 1)
	if _hero_next_b != null:
		_hero_next_b.disabled = (roster_b.size() <= 1)

	if _selected_mode == "1v1":
		_lobby_note_lbl.text = "Single duel between your two chosen empire champions."
		if _lobby_ladder_wrap != null:
			_lobby_ladder_wrap.visible = false
	elif _selected_mode in ["2v2", "3v3", "4v4", "emp_clash"]:
		var lbl_m: String = "4v4 Empire vs Empire Clash" if _selected_mode == "emp_clash" else ("%s Squad Skirmish" % _selected_mode.to_upper())
		_lobby_note_lbl.text = "%s · Weighted by each empire's Martial Tradition & banner crest." % lbl_m
		if _lobby_ladder_wrap != null:
			_lobby_ladder_wrap.visible = false
	elif _selected_mode in ["2v2_4", "2v2_8", "3v3_4", "3v3_8", "4v4_4", "4v4_8"]:
		var mp: PackedStringArray = _selected_mode.split("_")
		_lobby_note_lbl.text = "%s %s-Team Knockout Cup · Named warbands & living MVP tracking." % [mp[0].to_upper(), mp[1]]
		var tseeds: Array[int] = _build_seed_order(kid_a, kid_b)
		var tpreview: Dictionary = ColiseumSystem.build_team_bracket(_sim, int(mp[0].left(1)), int(mp[1]), tseeds, _selected_stake, _hero_offset_a + _hero_offset_b)
		_populate_ladder_widget(_lobby_ladder_pool, tpreview)
	else:
		if _selected_mode == "4emp":
			_lobby_note_lbl.text = "4-Empire knockout cup: additional empires join automatically."
		else:
			_lobby_note_lbl.text = "8-Empire grand tournament: 3 rounds to crown the realm's supreme champion."
		var seeds: Array[int] = _build_seed_order(kid_a, kid_b)
		var preview: Dictionary = ColiseumSystem.build_bracket(_sim, _selected_mode, seeds, _selected_stake, kid_a, kid_b, _hero_offset_a, _hero_offset_b)
		_populate_ladder_widget(_lobby_ladder_pool, preview)
	_update_draft_btn_label()
	_refresh_pit_history()
	_apply_lobby_tab_visibility()


func _populate_fighter_card(
	ch: Dictionary,
	port: TextureRect,
	bar: ColorRect,
	name_l: Label,
	meta_l: Label,
	hero_idx: int,
	roster_sz: int
) -> void:
	var fid: String = str(ch.get("fighter_id", "hero_knight_1"))
	var arch_d: Dictionary = ColiseumSystem.pick_archetype(ch)
	if _atlas != null:
		port.texture = _atlas.get_arena_portrait_tex(fid)
		var is_side_a: bool = (port == _card_a_port)
		var target_arch_ic: TextureRect = _card_a_arch_icon if is_side_a else _card_b_arch_icon
		if target_arch_ic != null:
			var a_tex: Texture2D = _atlas.get_archetype_icon(str(arch_d.get("id", "spellblade")))
			target_arch_ic.texture = a_tex
			target_arch_ic.visible = (a_tex != null)
	var col: Color = ch.get("color", PixelTheme.COL_GOLD) as Color
	bar.color = col
	name_l.text = str(ch.get("name", "Champion"))
	var relic_tag: String = " | Relic" if int(ch.get("relic_id", -1)) >= 0 else ""
	var syn_tag: String = " (Stand-in)" if bool(ch.get("is_synthetic", false)) else ""
	var hero_tag: String = (" · Hero %d/%d" % [hero_idx + 1, roster_sz]) if roster_sz > 1 else ""
	var trad_str: String = str(ch.get("tradition_label", ""))
	var trad_tag: String = (" · " + trad_str) if not trad_str.is_empty() else ""
	meta_l.text = "%s%s%s%s\nLv.%d %s · %s\nHP %.0f · DMG %.0f · %dW-%dL%s" % [
		str(ch.get("kingdom_name", "Empire")),
		trad_tag,
		syn_tag,
		hero_tag,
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
		var aa_id: String = str(ColiseumSystem.pick_archetype(fa).get("id", "spellblade"))
		var ab_id: String = str(ColiseumSystem.pick_archetype(fb).get("id", "spellblade"))
		if _hud_a_arch_icon != null:
			var ta_ic: Texture2D = _atlas.get_archetype_icon(aa_id)
			_hud_a_arch_icon.texture = ta_ic
			_hud_a_arch_icon.visible = (ta_ic != null)
		if _hud_b_arch_icon != null:
			var tb_ic: Texture2D = _atlas.get_archetype_icon(ab_id)
			_hud_b_arch_icon.texture = tb_ic
			_hud_b_arch_icon.visible = (tb_ic != null)
	_hud_a_name.text = str(fa.get("name", "Champion A"))
	_hud_a_empire.text = str(fa.get("kingdom_name", "Empire"))
	_hud_b_name.text = str(fb.get("name", "Champion B"))
	_hud_b_empire.text = str(fb.get("kingdom_name", "Empire"))

	var cur_r: int = int(_bracket.get("current_round", 0)) + 1
	var tot_r: int = maxi(1, int(_bracket.get("rounds", 1)))
	var t_sz_h: int = int(_active_match.get("team_size", 1))
	if t_sz_h > 1:
		_base_round_text = "%dv%d CLASH" % [t_sz_h, t_sz_h]
	elif tot_r == 1:
		_base_round_text = "1v1 DUEL"
	elif cur_r == tot_r:
		_base_round_text = "GRAND FINAL"
	else:
		_base_round_text = "ROUND %d/%d" % [cur_r, tot_r]
	_round_lbl.text = _base_round_text
	_round_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_round_lbl_sd_state = 0
	_hud_a_hp_tier = -1
	_hud_b_hp_tier = -1
	_speed_btn.text = "%.0fx" % _speed_mult
	_target_btn.text = "Target: A" if _target_side == 0 else "Target: B"
	_refresh_hazard_highlights()


func _refresh_hazard_highlights() -> void:
	if _bless_btn != null:
		var is_bless: bool = (_armed_tap_hazard == "bless")
		_bless_btn.add_theme_stylebox_override("normal", PixelTheme.make_active_gold_btn_box() if is_bless else PixelTheme.make_normal_btn_box())
		_bless_btn.add_theme_color_override("font_color", PixelTheme.COL_GOLD if is_bless else PixelTheme.COL_TEXT)
	if _bolt_btn != null:
		var is_bolt: bool = (_armed_tap_hazard == "lightning")
		_bolt_btn.add_theme_stylebox_override("normal", PixelTheme.make_active_gold_btn_box() if is_bolt else PixelTheme.make_normal_btn_box())
		_bolt_btn.add_theme_color_override("font_color", PixelTheme.COL_GOLD if is_bolt else PixelTheme.COL_TEXT)
	if _lava_btn != null:
		var is_lava: bool = (_armed_tap_hazard == "lava_vent")
		_lava_btn.add_theme_stylebox_override("normal", PixelTheme.make_active_gold_btn_box() if is_lava else PixelTheme.make_normal_btn_box())
		_lava_btn.add_theme_color_override("font_color", PixelTheme.COL_GOLD if is_lava else PixelTheme.COL_TEXT)


func _refresh_arena_hud() -> void:
	if _arena_node == null or not is_instance_valid(_arena_node):
		return
	var st: Dictionary = _arena_node.get_hud_state()
	var a_hp: float = float(st.get("a_hp", 0.0))
	var a_max: float = maxf(1.0, float(st.get("a_max_hp", 1.0)))
	var b_hp: float = float(st.get("b_hp", 0.0))
	var b_max: float = maxf(1.0, float(st.get("b_max_hp", 1.0)))
	var a_max_i: int = maxi(1, int(roundf(a_max)))
	var a_hp_i: int = clampi(int(roundf(a_hp)), 0, a_max_i)
	if a_hp > 0.0 and a_hp_i == 0:
		a_hp_i = 1
	var b_max_i: int = maxi(1, int(roundf(b_max)))
	var b_hp_i: int = clampi(int(roundf(b_hp)), 0, b_max_i)
	if b_hp > 0.0 and b_hp_i == 0:
		b_hp_i = 1
	_hud_a_hp.max_value = float(a_max_i)
	_hud_a_hp.value = float(a_hp_i)
	_hud_a_hp_lbl.text = "%d / %d" % [a_hp_i, a_max_i]
	_hud_b_hp.max_value = float(b_max_i)
	_hud_b_hp.value = float(b_hp_i)
	_hud_b_hp_lbl.text = "%d / %d" % [b_hp_i, b_max_i]
	var tier_a: int = _hp_tier(float(a_hp_i) / float(a_max_i))
	if tier_a != _hud_a_hp_tier:
		_hud_a_hp_tier = tier_a
		_hud_a_hp.add_theme_stylebox_override("fill", _hp_fill_for_tier(tier_a))
	var tier_b: int = _hp_tier(float(b_hp_i) / float(b_max_i))
	if tier_b != _hud_b_hp_tier:
		_hud_b_hp_tier = tier_b
		_hud_b_hp.add_theme_stylebox_override("fill", _hp_fill_for_tier(tier_b))
	if _hud_a_fury != null:
		_hud_a_fury.value = float(st.get("a_fury", 0.0))
	if _hud_b_fury != null:
		_hud_b_fury.value = float(st.get("b_fury", 0.0))
	_update_team_strips(st.get("team_a", []) as Array, _team_a_strip_wrap, _team_a_strips)
	_update_team_strips(st.get("team_b", []) as Array, _team_b_strip_wrap, _team_b_strips)
	var tow: Dictionary = st.get("tug_of_war", {}) as Dictionary
	_last_tow_state = tow
	if _tow_wrap != null:
		var a_tot: int = int(tow.get("team_a_total", 0))
		var b_tot: int = int(tow.get("team_b_total", 0))
		var show_tow: bool = (a_tot > 1 or b_tot > 1)
		if _tow_panel != null:
			_tow_panel.visible = show_tow
		_tow_wrap.visible = show_tow
		if show_tow:
			var ta_hp: float = maxf(0.0, float(tow.get("team_a_hp", 0.0)))
			var tb_hp: float = maxf(0.0, float(tow.get("team_b_hp", 0.0)))
			var ta_max_i: int = maxi(1, int(roundf(float(tow.get("team_a_max", ta_hp)))))
			var tb_max_i: int = maxi(1, int(roundf(float(tow.get("team_b_max", tb_hp)))))
			var ta_hp_i: int = clampi(int(roundf(ta_hp)), 0, ta_max_i)
			var tb_hp_i: int = clampi(int(roundf(tb_hp)), 0, tb_max_i)
			var ta_col: Color = tow.get("team_a_color", PixelTheme.COL_GOLD) as Color
			var tb_col: Color = tow.get("team_b_color", PixelTheme.COL_SKY) as Color
			if _tow_bar_a != null:
				_tow_bar_a.color = ta_col
				_tow_bar_a.size_flags_stretch_ratio = maxf(0.05, ta_hp)
			if _tow_bar_b != null:
				_tow_bar_b.color = tb_col
				_tow_bar_b.size_flags_stretch_ratio = maxf(0.05, tb_hp)
			var a_alive: int = int(tow.get("team_a_alive", 0))
			var b_alive: int = int(tow.get("team_b_alive", 0))
			if _tow_pips_a != null:
				_tow_pips_a.text = "%s%s  %d" % ["●".repeat(a_alive), "○".repeat(maxi(0, a_tot - a_alive)), ta_hp_i]
			if _tow_pips_b != null:
				_tow_pips_b.text = "%d  %s%s" % [tb_hp_i, "○".repeat(maxi(0, b_tot - b_alive)), "●".repeat(b_alive)]

	var secs: int = maxi(0, int(floor(float(st.get("timer", 0.0)))))
	_timer_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]
	if _round_lbl != null:
		var sd_state: int = 1 if bool(st.get("sudden_death", false)) else 0
		if sd_state != _round_lbl_sd_state:
			_round_lbl_sd_state = sd_state
			if sd_state == 1:
				_round_lbl.text = "SUDDEN DEATH"
				_round_lbl.add_theme_color_override("font_color", Color(1.0, 0.34, 0.28))
			else:
				_round_lbl.text = _base_round_text
				_round_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)


func _build_team_strips(parent: HBoxContainer, is_left: bool, out_arr: Array[Dictionary]) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.custom_minimum_size = Vector2(184.0, 0.0)
	vb.add_theme_constant_override("separation", 2)
	vb.visible = false
	parent.add_child(vb)
	out_arr.clear()
	# Only 3 squadmate strips (indices 1..3); slot-0 captain is already displayed in the top Captain HUD card!
	for _i in range(3):
		var box := PanelContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(4, Color(0.06, 0.04, 0.028, 0.72), PixelTheme.COL_BORDER_SUBTLE, 0, 5.0, 2.0))
		box.visible = false
		vb.add_child(box)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		var nm := Label.new()
		nm.custom_minimum_size = Vector2(68.0, 0.0)
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(76.0, 8.0)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", PixelTheme.make_bar_bg())
		bar.add_theme_stylebox_override("fill", _hp_fill_hi)
		if is_left:
			row.add_child(nm)
			row.add_child(bar)
		else:
			row.add_child(bar)
			row.add_child(nm)
		out_arr.append({"box": box, "name": nm, "bar": bar, "hp_tier": 2})
	return vb


func _update_team_strips(list: Array, wrap: VBoxContainer, pool: Array[Dictionary]) -> void:
	if wrap == null:
		return
	var sub_count: int = maxi(0, list.size() - 1)
	var show_team: bool = (sub_count > 0)
	wrap.visible = show_team
	if not show_team:
		return
	# Skip index 0 (already shown in the large top Captain HUD card) to reclaim vertical arena sightline!
	for i in range(pool.size()):
		var slot: Dictionary = pool[i]
		var box: Control = slot["box"] as Control
		var src_idx: int = i + 1
		if src_idx >= list.size():
			box.visible = false
			continue
		var td: Dictionary = list[src_idx] as Dictionary
		box.visible = true
		var nm: Label = slot["name"] as Label
		var bar: ProgressBar = slot["bar"] as ProgressBar
		var dead: bool = bool(td.get("dead", false))
		var raw_nm: String = str(td.get("name", "Unit")).strip_edges()
		var short_nm: String = raw_nm.split(" ", false)[0] if not raw_nm.is_empty() else "Unit"
		nm.text = ("KO " if dead else "") + short_nm
		nm.modulate = Color(0.6, 0.55, 0.5, 0.65) if dead else Color.WHITE
		var mx: float = maxf(1.0, float(td.get("max_hp", 1.0)))
		var hp: float = maxf(0.0, float(td.get("hp", 0.0)))
		bar.max_value = mx
		bar.value = hp
		var s_tier: int = _hp_tier(hp / mx)
		if s_tier != int(slot.get("hp_tier", -1)):
			slot["hp_tier"] = s_tier
			bar.add_theme_stylebox_override("fill", _hp_fill_for_tier(s_tier))


func _hp_tier(ratio: float) -> int:
	if ratio > 0.55:
		return 2
	if ratio > 0.25:
		return 1
	return 0


func _hp_fill_for_tier(tier: int) -> StyleBoxFlat:
	if tier == 2:
		return _hp_fill_hi
	if tier == 1:
		return _hp_fill_mid
	return _hp_fill_lo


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
		_hero_offset_a = 0
	else:
		_pick_idx_b = posmod(_pick_idx_b + delta, _kingdom_choices.size())
		_hero_offset_b = 0
	_play_sfx("tap")
	_refresh_lobby()


func _on_cycle_hero(side: int, delta: int) -> void:
	if _kingdom_choices.is_empty():
		return
	var kid: int = _kingdom_choices[posmod(_pick_idx_a if side == 0 else _pick_idx_b, _kingdom_choices.size())]
	var roster: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid)
	if roster.size() <= 1:
		return
	if side == 0:
		_hero_offset_a = posmod(_hero_offset_a + delta, roster.size())
	else:
		_hero_offset_b = posmod(_hero_offset_b + delta, roster.size())
	# Explicitly preserve manual hero pick when user cycles heroes!
	if _draft_mode != "manual":
		_draft_mode = "manual"
		_update_draft_btn_label()
		draft_mode_changed.emit(_draft_mode)
	_play_sfx("tap")
	_refresh_lobby()


func _refresh_pit_history() -> void:
	if _pit_history_panel == null or _pit_history_lbl == null:
		return
	if _sim == null or _sim.weather_creed == null or _sim.weather_creed.coliseum_history.is_empty():
		_pit_history_panel.visible = false
		_pit_history_lbl.text = ""
		return
	var hist: Array = _sim.weather_creed.coliseum_history
	var lines: Array[String] = []
	var start_i: int = maxi(0, hist.size() - 4)
	for i in range(hist.size() - 1, start_i - 1, -1):
		var h: Dictionary = hist[i] as Dictionary
		var yr: int = int(h.get("year", 1))
		var w_kid: int = int(h.get("winner_kid", -1))
		var l_kid: int = int(h.get("loser_kid", -1))
		var w_k: Dictionary = _sim.get_kingdom(w_kid) if w_kid >= 0 else {}
		var l_k: Dictionary = _sim.get_kingdom(l_kid) if l_kid >= 0 else {}
		var w_nm: String = str(w_k.get("name", "Champion")) if not w_k.is_empty() else "Champion"
		var l_nm: String = str(l_k.get("name", "Rival")) if not l_k.is_empty() else "Rival"
		var diplo: String = str(h.get("diplomacy_outcome", ""))
		var tag_s: String = (" · " + diplo.replace("_", " ").capitalize()) if not diplo.is_empty() else (" · Lethal" if bool(h.get("lethal", false)) else "")
		lines.append("• Y%d [%s]: %s def. %s%s" % [yr, str(h.get("mode", "1v1")).to_upper(), w_nm, l_nm, tag_s])
	_pit_history_lbl.text = "\n".join(lines)
	_pit_history_panel.visible = not lines.is_empty()


func _apply_lobby_tab_visibility() -> void:
	var has_bracket: bool = (_selected_mode in ["4emp", "8emp", "2v2_4", "2v2_8", "3v3_4", "3v3_8", "4v4_4", "4v4_8"])
	var has_history: bool = (_pit_history_panel != null and _pit_history_panel.visible)
	var allow_second_tab: bool = has_bracket or has_history
	if _lobby_tab_bracket_btn != null:
		_lobby_tab_bracket_btn.text = "Bracket" if has_bracket else "History"
		_lobby_tab_bracket_btn.visible = allow_second_tab
		_lobby_tab_bracket_btn.disabled = not allow_second_tab
	if not allow_second_tab:
		_lobby_tab_mode = "setup"
	var show_bracket: bool = (allow_second_tab and _lobby_tab_mode == "bracket")
	if _lobby_setup_section != null:
		_lobby_setup_section.visible = not show_bracket
	if _lobby_bracket_section != null:
		_lobby_bracket_section.visible = show_bracket
	if _lobby_ladder_wrap != null:
		_lobby_ladder_wrap.visible = show_bracket and has_bracket
	if _lobby_tab_setup_btn != null:
		_lobby_tab_setup_btn.add_theme_stylebox_override("normal", PixelTheme.make_solid_gold_btn_box() if (not show_bracket) else PixelTheme.make_normal_btn_box())
		_lobby_tab_setup_btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK if (not show_bracket) else PixelTheme.COL_TEXT)
	if _lobby_tab_bracket_btn != null:
		_lobby_tab_bracket_btn.add_theme_stylebox_override("normal", PixelTheme.make_solid_gold_btn_box() if show_bracket else PixelTheme.make_normal_btn_box())
		_lobby_tab_bracket_btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK if show_bracket else PixelTheme.COL_TEXT)


func _update_draft_btn_label() -> void:
	if _draft_toggle_btn != null:
		_draft_toggle_btn.text = "Draft: Auto" if _draft_mode == "auto" else "Draft: Manual"


func _on_toggle_draft_mode() -> void:
	_draft_mode = "manual" if _draft_mode == "auto" else "auto"
	_update_draft_btn_label()
	draft_mode_changed.emit(_draft_mode)
	_play_sfx("tap")


func _on_enter_arena_pressed() -> void:
	if _kingdom_choices.is_empty():
		_refresh_kingdom_choices()
	var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
	var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, _kingdom_choices.size())]
	var oa: int = _hero_offset_a
	var ob: int = _hero_offset_b
	if _draft_mode == "auto":
		var tseed: int = int(Time.get_ticks_msec() / 50)
		oa = posmod(tseed, maxi(1, 6))
		ob = posmod(tseed * 3 + 1, maxi(1, 6))
	launch_bout(_selected_mode, kid_a, kid_b, _selected_stake, oa, ob)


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
	if kind == "bless" or kind == "lightning" or kind == "lava_vent":
		_armed_tap_hazard = kind
		_refresh_hazard_highlights()
	if _arena_node == null or not is_instance_valid(_arena_node):
		return
	if _arena_node.trigger_intervention(kind, _target_side):
		_play_intervention_sfx(kind)


func _on_stage_rect_gui_input(event: InputEvent) -> void:
	if not _in_arena or _arena_node == null or not is_instance_valid(_arena_node):
		return
	var tap_pos := Vector2(-1.0, -1.0)
	var is_tap: bool = false
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			tap_pos = te.position
			is_tap = true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			tap_pos = mb.position
			is_tap = true
	if not is_tap:
		return

	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_tap_msec < 60 and (tap_pos - _last_tap_pos).length() < 12.0:
		return
	_last_tap_msec = now_ms
	_last_tap_pos = tap_pos

	if _in_arena and _arena_node != null and is_instance_valid(_arena_node):
		var st_skip: Dictionary = _arena_node.get_hud_state()
		if int(st_skip.get("phase", 2)) == 1:
			_arena_node.skip_walkout()
			if _walkout_bar != null:
				_walkout_bar.visible = false
			return
	var arena_pos: Vector2 = map_stage_touch_to_arena(tap_pos)
	if _arena_node.trigger_intervention(_armed_tap_hazard, _target_side, arena_pos):
		_play_intervention_sfx(_armed_tap_hazard)
	if _stage_rect != null:
		_stage_rect.accept_event()


func _play_intervention_sfx(kind: String) -> void:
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
	_arena_node.fast_forward_to_finish(2400)


func _on_arena_intervention(_kind: String, _info: Dictionary) -> void:
	pass


func _on_arena_log_event(text: String, color: Color) -> void:
	if _ticker_lbl != null:
		_ticker_lbl.text = text
		_ticker_lbl.add_theme_color_override("font_color", color)
	if _ticker_panel != null:
		_ticker_panel.visible = not text.strip_edges().is_empty()


func _on_arena_sfx_event(sfx_key: String, world_x: float, vol_db: float) -> void:
	if _audio == null:
		return
	var pan: float = clampf((world_x - 320.0) / 260.0, -0.85, 0.85)
	if sfx_key == "ko_boom":
		if _audio.has_method("set_music_duck"):
			_audio.set_music_duck(-6.0, 0.55)
		if _audio.has_method("play_sfx"):
			_audio.play_sfx("ko_boom", pan, vol_db, true)
		else:
			_audio.play("ko_boom")
		return
	if sfx_key == "coliseum_victory":
		if _audio.has_method("play_sfx"):
			_audio.play_sfx("coliseum_victory", pan, vol_db, true)
		else:
			_audio.play("coliseum_victory")
		return
	if sfx_key == "ko_cheer":
		if _audio.has_method("play_sfx"):
			_audio.play_sfx("crowd_cheer", pan, vol_db, true)
		else:
			_audio.play("crowd_cheer")
		return
	if _audio.has_method("play_sfx"):
		_audio.play_sfx(sfx_key, pan, vol_db)
	else:
		_audio.play(sfx_key)


func _on_arena_match_finished(summary: Dictionary) -> void:
	var w_side: int = int(summary.get("winner_side", 0))
	var stake_id: String = str(_active_match.get("stake_id", _selected_stake))
	var payload: Dictionary = ColiseumSystem.build_result_payload(_active_match, stake_id, w_side, _sim, summary)
	var result: Dictionary = ColiseumSystem.apply_match_fallout(_sim, payload)
	var win_mvp: Dictionary = summary.get("winner", {}) as Dictionary
	var lose_mvp: Dictionary = summary.get("loser", {}) as Dictionary
	var dead_w_ids: Array = summary.get("dead_winner_ids", []) as Array
	_bracket = ColiseumSystem.advance_bracket(_bracket, w_side, win_mvp, lose_mvp, bool(payload.get("lethal", false)), dead_w_ids)
	_last_results.append(result)
	_last_fallout_summary = summary.duplicate(true)
	_last_fallout_result = result.duplicate(true)

	_in_arena = false
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_live_tick_enabled(false)
	if _sub_vp != null:
		_sub_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var dh: Node = _dbg_hud()
	if dh != null:
		dh.call("record_action", "bout_end")
	_apply_safe_margins()
	_populate_fallout_view(summary, payload, result)
	_show_view("fallout")
	if _audio != null and _audio.has_method("set_music_context"):
		_audio.set_music_context("victory")
		if _audio.has_method("set_music_duck"):
			_audio.set_music_duck(-2.5, 0.30)
	fallout_applied.emit(result)


func _populate_fallout_view(summary: Dictionary, payload: Dictionary, result: Dictionary) -> void:
	var winner: Dictionary = summary.get("winner", {}) as Dictionary
	var loser: Dictionary = summary.get("loser", {}) as Dictionary
	if _atlas != null:
		_fallout_port.texture = _atlas.get_arena_portrait_tex(str(winner.get("fighter_id", "hero_knight_1")))
	var w_team_nm: String = str(payload.get("winner_team_name", ""))
	var l_team_nm: String = str(payload.get("loser_team_name", ""))
	if not w_team_nm.is_empty():
		_fallout_winner_lbl.text = "VICTOR: %s (MVP: %s)" % [w_team_nm, str(winner.get("name", "Champion"))]
	else:
		_fallout_winner_lbl.text = "VICTOR: %s (%s)" % [str(winner.get("name", "Champion")), str(winner.get("kingdom_name", "Empire"))]

	var ko_tag: String = "LETHAL K.O." if bool(payload.get("lethal", false)) else "PIT VICTORY"
	var dur: float = float(summary.get("duration_sec", 0.0))
	_fallout_tag_lbl.text = "%s  ·  %.1fs  ·  %d God Interventions" % [ko_tag, dur, int(summary.get("interventions_used", 0))]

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
	var defeated_str: String = ("%s (%s)" % [l_team_nm, str(loser.get("name", "Rival"))]) if not l_team_nm.is_empty() else ("%s (%s)" % [str(loser.get("name", "Rival")), str(loser.get("kingdom_name", "Empire"))])
	_fallout_details_lbl.text = "Defeated: %s\nGold Wager: %dg  ·  Morale Swing: %.0f  ·  Devotion: %+.0f  ·  Dread: %+.0f\nRelic Trophy: %s  ·  Diplomacy: %s" % [
		defeated_str,
		int(payload.get("wager_gold", 0)),
		float(payload.get("morale_swing", 0.0)),
		float(payload.get("devotion_delta", 0.0)),
		float(payload.get("dread_delta", 0.0)),
		relic_txt,
		diplo_txt,
	]

	var completed: bool = bool(_bracket.get("completed", true))
	_next_bout_btn.visible = true
	if completed:
		var champ: Dictionary = _bracket.get("champion", winner) as Dictionary
		if str(_bracket.get("mode", "1v1")) != "1v1":
			_fallout_title.text = "TOURNAMENT CHAMPION CROWNED"
			var champ_team: String = str(_bracket.get("champion_team_name", ""))
			if not champ_team.is_empty():
				_fallout_bracket_lbl.text = "%s (MVP: %s) wins the %s!" % [
					champ_team,
					str(champ.get("name", "Champion")),
					str(_bracket.get("mode", "cup")).to_upper(),
				]
			else:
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

	_populate_stats_breakdown(summary)
	_populate_ladder_widget(_fallout_ladder_pool, _bracket)

	# Stop 4.5s auto-next completely after Grand Final crowns a tournament champion!
	var is_tournament_done: bool = completed and str(_bracket.get("mode", "1v1")) != "1v1"
	_stats_expanded = false
	if _fallout_stats_lbl != null:
		_fallout_stats_lbl.visible = false
	if _next_bout_btn != null:
		_next_bout_btn.visible = not is_tournament_done
	_auto_next_paused = false
	if is_tournament_done:
		_auto_next_active = false
		_auto_next_remaining = 0.0
		if _pause_stats_btn != null:
			_pause_stats_btn.text = "View Stats"
	else:
		_auto_next_active = true
		_auto_next_remaining = AUTO_NEXT_SECONDS
		if _pause_stats_btn != null:
			_pause_stats_btn.text = "Pause / Fight Stats"
	_refresh_countdown_label()


func _populate_stats_breakdown(summary: Dictionary) -> void:
	if _fallout_stats_lbl == null:
		return
	var sa: Dictionary = summary.get("stats_a", {}) as Dictionary
	var sb: Dictionary = summary.get("stats_b", {}) as Dictionary
	_fallout_stats_lbl.text = (
		"FIGHT STATS BREAKDOWN\n"
		+ "%s — DMG %d · Crits %d · Dodges %d · Parries %d · Specials %d\n" % [
			str(sa.get("name", "Fighter A")),
			int(sa.get("dmg", 0)),
			int(sa.get("crits", 0)),
			int(sa.get("dodges", 0)),
			int(sa.get("parries", 0)),
			int(sa.get("specials", 0)),
		]
		+ "%s — DMG %d · Crits %d · Dodges %d · Parries %d · Specials %d" % [
			str(sb.get("name", "Fighter B")),
			int(sb.get("dmg", 0)),
			int(sb.get("crits", 0)),
			int(sb.get("dodges", 0)),
			int(sb.get("parries", 0)),
			int(sb.get("specials", 0)),
		]
	)


func _refresh_countdown_label() -> void:
	if _fallout_countdown_lbl == null:
		return
	if _auto_next_paused:
		if _next_bout_btn != null and not _next_bout_btn.visible:
			_fallout_countdown_lbl.text = "Tournament complete — inspect stats or start a New Match"
		else:
			_fallout_countdown_lbl.text = "Countdown paused — inspect stats or tap Next Bout Now"
	elif _auto_next_active:
		var lbl: String = "next duel" if bool(_bracket.get("completed", true)) else "next bout"
		_fallout_countdown_lbl.text = "Auto-starting %s in %.1fs..." % [lbl, _auto_next_remaining]
	else:
		_fallout_countdown_lbl.text = ""


func _on_pause_stats_pressed() -> void:
	_play_sfx("tap")
	_auto_next_paused = true
	_stats_expanded = not _stats_expanded
	if _fallout_stats_lbl != null:
		_fallout_stats_lbl.visible = _stats_expanded
	if _pause_stats_btn != null:
		_pause_stats_btn.text = "Hide Stats" if _stats_expanded else "Show Fight Stats"
	_refresh_countdown_label()


func _launch_auto_next_bout() -> void:
	if not bool(_bracket.get("completed", true)):
		_start_current_bracket_match()
		return
	# Cycle to a fresh matchup for continuous 1v1 / post-cup arena spectacle
	if _kingdom_choices.size() >= 2:
		_pick_idx_b = posmod(_pick_idx_b + 1, _kingdom_choices.size())
		if _pick_idx_b == _pick_idx_a:
			_pick_idx_b = posmod(_pick_idx_b + 1, _kingdom_choices.size())
	var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, maxi(1, _kingdom_choices.size()))]
	var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, maxi(1, _kingdom_choices.size()))]
	launch_bout(_selected_mode, kid_a, kid_b, _selected_stake, _hero_offset_a, _hero_offset_b)


func _on_next_bout_pressed() -> void:
	_play_sfx("tap")
	_auto_next_active = false
	_auto_next_paused = false
	_launch_auto_next_bout()


func _play_sfx(cue: String) -> void:
	if _audio != null:
		if _audio.has_method("play_sfx"):
			_audio.play_sfx(cue, 0.0, -6.0)
		else:
			_audio.play(cue)
