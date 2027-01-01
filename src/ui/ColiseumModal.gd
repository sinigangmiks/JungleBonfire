class_name ColiseumModal
extends Control

## Living Realms v16.0.0 — Royal Cartographer Grand Coliseum Modal.
## Full-screen PRESET_FULL_RECT overlay displaying a detached 640x360 SubViewport
## via a full-bleed TextureRect (STRETCH_KEEP_ASPECT_COVERED, NEAREST) with smart
## per-edge cutout clearance, 2-row lobby mode matrix, WYSIWYG auto draft with
## Empire Doctrine badges, lower-third cinematic card, live Pause/Speed/Cooldown
## dock, and expandable per-unit Fight Stats.

signal coliseum_opened()
signal coliseum_closed(last_results: Array)
signal fallout_applied(result: Dictionary)
signal draft_mode_changed(draft_mode: String)

const ARENA_SCENE_PATH: String = "res://src/world/ColiseumArena.tscn"
const EMPIRE_DOCTRINE_PATH: String = "res://src/world/EmpireDoctrine.gd"
const CURTAIN_SPLASH_PATH: String = "res://assets/branding/splash_coliseum.png"
const CURTAIN_FALLBACK_SPLASH_PATH: String = "res://assets/branding/splash_bg.png"
const STAGE_W: int = 640
const STAGE_H: int = 360
const MAX_LOBBY_W: float = 820.0
const MAX_FALLOUT_W: float = 700.0
const MAX_DOCK_W: float = 740.0
const INTERVENTION_COOLDOWN: float = 5.5
const MAX_STATS_ROWS: int = 10

var _sim: RealmWorldSim = null
var _atlas: AssetAtlas = null
var _audio: AudioSystem = null
var _doctrine_script: Script = null
var _doctrine_checked: bool = false
var _built: bool = false
var _is_open: bool = false
var _in_arena: bool = false
var _arena_paused: bool = false
var _speed_mult: float = 1.0
var _target_side: int = 1 # Multi-target scope: 1 = ALL FOES (Team B), -2 = ALL FIGHTERS, 0 = ALLIES (Team A)
var _target_scope_idx: int = 0 # 0=FOES(1), 1=ALL(-2), 2=ALLIES(0)
var _armed_tap_hazard: String = "lightning"
var _power_cooldowns: Dictionary = {
	"bless": 0.0,
	"lightning": 0.0,
	"lava_vent": 0.0,
	"unleash_beast": 0.0,
}
var _selected_squad: String = "1v1" # "1v1" | "2v2" | "3v3" | "4v4" | "emp_clash"
var _selected_format: String = "skirmish" # "skirmish" | "cup4" | "cup8"
var _selected_mode: String = "1v1"
var _selected_stake: String = "relic_trophy"
var _draft_mode: String = "auto" # "auto" or "manual"
var _draft_seed: int = 0
var _drafted_preview_bracket: Dictionary = {}
var _last_launch_bracket_snapshot: Dictionary = {}
var _shake_mult: float = 0.4
var _draft_toggle_btn: Button = null
var _reroll_btn: Button = null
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
var _last_cinematic_key: String = ""
var _last_bottom_inset: int = 10
var _last_arena_usable_w: float = 960.0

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
var _tow_bar_a: TextureRect = null
var _tow_bar_b: TextureRect = null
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
var _squad_btns: Dictionary = {}
var _format_btns: Dictionary = {}
var _stake_btns: Dictionary = {}
var _stake_desc_lbl: Label = null
var _blood_feud_warn_panel: PanelContainer = null
var _blood_feud_warn_lbl: Label = null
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
var _card_a_doctrine_panel: PanelContainer = null
var _card_a_doctrine_lbl: Label = null
var _card_a_meta: Label = null
var _card_a_squad_lbl: Label = null
var _card_a_emp_lbl: Label = null
var _card_a_hero_lbl: Label = null
var _card_b_port: TextureRect = null
var _card_b_bar: ColorRect = null
var _card_b_name: Label = null
var _card_b_arch_icon: TextureRect = null
var _card_b_doctrine_panel: PanelContainer = null
var _card_b_doctrine_lbl: Label = null
var _card_b_meta: Label = null
var _card_b_squad_lbl: Label = null
var _card_b_emp_lbl: Label = null
var _card_b_hero_lbl: Label = null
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
var _hud_a_hp_trail: TextureRect = null
var _hud_a_trail_ratio: float = 1.0
var _hud_a_hp_lbl: Label = null
var _hud_a_fury: ProgressBar = null
var _hud_a_fury_full: bool = false
var _hud_b_port: TextureRect = null
var _hud_b_arch_icon: TextureRect = null
var _hud_b_name: Label = null
var _hud_b_empire: Label = null
var _hud_b_hp: ProgressBar = null
var _hud_b_hp_trail: TextureRect = null
var _hud_b_trail_ratio: float = 1.0
var _hud_b_hp_lbl: Label = null
var _hud_b_fury: ProgressBar = null
var _hud_b_fury_full: bool = false
var _fury_fill_norm: StyleBox = null
var _fury_fill_max: StyleBox = null
var _graphics_quality: int = 1
var _round_lbl: Label = null
var _round_lbl_sd_state: int = -1
var _base_round_text: String = "1v1 DUEL"
var _hp_fill_hi: StyleBox = null
var _hp_fill_mid: StyleBox = null
var _hp_fill_lo: StyleBox = null
var _hud_a_hp_tier: int = -1
var _hud_b_hp_tier: int = -1
var _ladder_box_active: StyleBox = null
var _ladder_box_idle: StyleBox = null
var _ladder_box_tbd: StyleBox = null
var _doctrine_style_cache: Dictionary = {}
var _hero_row_a: HBoxContainer = null
var _hero_row_b: HBoxContainer = null
var _team_a_strip_wrap: VBoxContainer = null
var _team_b_strip_wrap: VBoxContainer = null
var _team_a_strips: Array[Dictionary] = []
var _team_b_strips: Array[Dictionary] = []
var _timer_lbl: Label = null
var _pause_btn: Button = null
var _speed_btn: Button = null
var _target_btn: Button = null
var _bless_btn: Button = null
var _bolt_btn: Button = null
var _lava_btn: Button = null
var _beast_btn: Button = null
var _ticker_panel: PanelContainer = null
var _ticker_lbl: Label = null
var _ticker_hide_t: float = 0.0

# Fallout widgets
var _fallout_title: Label = null
var _fallout_banner_rect: TextureRect = null
var _fallout_port: TextureRect = null
var _fallout_winner_lbl: Label = null
var _fallout_tag_lbl: Label = null
var _fallout_details_lbl: Label = null
var _fallout_bracket_lbl: Label = null
var _fallout_ladder_wrap: VBoxContainer = null
var _fallout_ladder_pool: Dictionary = {}
var _fallout_stats_panel: PanelContainer = null
var _fallout_stats_rows: Array[Dictionary] = []
var _fallout_stats_lbl: Label = null
var _fallout_countdown_lbl: Label = null
var _pause_countdown_btn: Button = null
var _pause_stats_btn: Button = null
var _rematch_btn: Button = null
var _next_bout_btn: Button = null
var _auto_next_active: bool = false
var _auto_next_paused: bool = false
var _auto_next_remaining: float = 0.0
var _stats_expanded: bool = false
const AUTO_NEXT_SECONDS: float = 4.5
const CURTAIN_FIRST_SECONDS: float = 0.45
const CURTAIN_ROUND_SECONDS: float = 0.25
const CURTAIN_SECONDS: float = 0.45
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
var _walkout_accent_bar: ColorRect = null
var _walkout_round_lbl: Label = null
var _walkout_doctrine_lbl: Label = null
var _walkout_vs_lbl: Label = null
var _walkout_flavor_lbl: Label = null
var _walkout_default_round: String = "EXHIBITION DUEL"
var _walkout_default_vs: String = "A VS B"
var _walkout_default_flavor: String = ""
var _arena_signals_wired: bool = false


func _ready() -> void:
	_enforce_full_rect()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	_ensure_built()


func _exit_tree() -> void:
	_auto_next_active = false
	_auto_next_paused = false
	_curtain_active = false
	for k in _view_tweens.keys():
		var tw: Tween = _view_tweens[k] as Tween
		if tw != null and is_instance_valid(tw):
			tw.kill()
	_view_tweens.clear()
	_destroy_arena_node()


func _process(delta: float) -> void:
	if _curtain_active:
		_curtain_t -= maxf(0.0, delta)
		if _curtain_t <= 0.0:
			_finish_curtain_to_arena()
		return
	if _in_arena and _arena_node != null and is_instance_valid(_arena_node):
		if not _arena_paused:
			_tick_power_cooldowns(maxf(0.0, delta))
		_refresh_arena_hud()
		_step_hp_damage_trails(maxf(0.0, delta))
		_refresh_cinematic_card()
		if _ticker_hide_t > 0.0:
			_ticker_hide_t = maxf(0.0, _ticker_hide_t - maxf(0.0, delta))
			if _ticker_hide_t <= 0.0 and _ticker_panel != null:
				_ticker_panel.visible = false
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


func _normalize_mode_key(mode: String) -> String:
	var m: String = mode.strip_edges().to_lower()
	match m:
		"cup4", "4emp", "4":
			return "4emp"
		"cup8", "8emp", "8":
			return "8emp"
		"2v2_cup4", "2v2_4":
			return "2v2_4"
		"2v2_cup8", "2v2_8":
			return "2v2_8"
		"3v3_cup4", "3v3_4":
			return "3v3_4"
		"3v3_cup8", "3v3_8":
			return "3v3_8"
		"4v4_cup4", "4v4_4":
			return "4v4_4"
		"4v4_cup8", "4v4_8":
			return "4v4_8"
		"empire_clash", "emp_clash":
			return "emp_clash"
		"1v1", "2v2", "3v3", "4v4":
			return m
		_:
			return "1v1"


func _compose_mode_key(squad: String, fmt: String) -> String:
	var sq: String = squad.strip_edges().to_lower()
	var fm: String = fmt.strip_edges().to_lower()
	if sq == "emp_clash" or sq == "empire_clash":
		return "emp_clash"
	if sq == "1v1":
		if fm == "cup4":
			return "4emp"
		if fm == "cup8":
			return "8emp"
		return "1v1"
	if sq in ["2v2", "3v3", "4v4"]:
		if fm == "cup4":
			return "%s_4" % sq
		if fm == "cup8":
			return "%s_8" % sq
		return sq
	return "1v1"


func _decompose_mode_key(mode: String) -> void:
	var nm: String = _normalize_mode_key(mode)
	_selected_mode = nm
	match nm:
		"1v1":
			_selected_squad = "1v1"
			_selected_format = "skirmish"
		"4emp":
			_selected_squad = "1v1"
			_selected_format = "cup4"
		"8emp":
			_selected_squad = "1v1"
			_selected_format = "cup8"
		"2v2":
			_selected_squad = "2v2"
			_selected_format = "skirmish"
		"2v2_4":
			_selected_squad = "2v2"
			_selected_format = "cup4"
		"2v2_8":
			_selected_squad = "2v2"
			_selected_format = "cup8"
		"3v3":
			_selected_squad = "3v3"
			_selected_format = "skirmish"
		"3v3_4":
			_selected_squad = "3v3"
			_selected_format = "cup4"
		"3v3_8":
			_selected_squad = "3v3"
			_selected_format = "cup8"
		"4v4":
			_selected_squad = "4v4"
			_selected_format = "skirmish"
		"4v4_4":
			_selected_squad = "4v4"
			_selected_format = "cup4"
		"4v4_8":
			_selected_squad = "4v4"
			_selected_format = "cup8"
		"emp_clash":
			_selected_squad = "emp_clash"
			_selected_format = "skirmish"
		_:
			_selected_squad = "1v1"
			_selected_format = "skirmish"


func _is_tournament(mode: String = "") -> bool:
	var nm: String = _normalize_mode_key(mode if not mode.is_empty() else _selected_mode)
	return nm in ["4emp", "8emp", "2v2_4", "2v2_8", "3v3_4", "3v3_8", "4v4_4", "4v4_8"]


func _is_active_bracket_tournament() -> bool:
	if _bracket.is_empty():
		return _is_tournament(_selected_mode)
	if int(_bracket.get("rounds", 1)) > 1:
		return true
	return _is_tournament(str(_bracket.get("mode", _selected_mode)))


func _ensure_doctrine_script() -> Script:
	if not _doctrine_checked:
		_doctrine_checked = true
		if ResourceLoader.exists(EMPIRE_DOCTRINE_PATH):
			var loaded: Variant = load(EMPIRE_DOCTRINE_PATH)
			if loaded is Script:
				_doctrine_script = loaded as Script
	return _doctrine_script


func _get_fighter_doctrine_info(ch: Dictionary) -> Dictionary:
	var did: String = str(ch.get("doctrine_id", "")).strip_edges()
	var dname: String = str(ch.get("doctrine_name", "")).strip_edges()
	if did.is_empty() and _sim != null:
		var kid: int = int(ch.get("kingdom_id", -1))
		if kid >= 0 and _sim.has_method("get_kingdom_politics"):
			var pol_v: Variant = _sim.call("get_kingdom_politics", kid)
			if pol_v is Dictionary:
				var pol: Dictionary = pol_v as Dictionary
				did = str(pol.get("doctrine_id", "")).strip_edges()
				if dname.is_empty():
					dname = str(pol.get("doctrine_name", "")).strip_edges()
	if did.is_empty():
		did = str(ch.get("tradition_id", "")).strip_edges()
	var summary: String = ""
	var accent: Color = PixelTheme.COL_AMBER
	var dscript: Script = _ensure_doctrine_script()
	if dscript != null and not did.is_empty():
		if dscript.has_method("get_doctrine"):
			var dv: Variant = dscript.call("get_doctrine", did)
			if dv is Dictionary:
				var dd: Dictionary = dv as Dictionary
				if dname.is_empty():
					dname = str(dd.get("name", "")).strip_edges()
				if dd.has("color_accent") and dd["color_accent"] is Color:
					accent = dd["color_accent"] as Color
		if dscript.has_method("get_doctrine_summary"):
			summary = str(dscript.call("get_doctrine_summary", did)).strip_edges()
	if dname.is_empty():
		dname = str(ch.get("tradition_label", "")).strip_edges()
	if dname.is_empty():
		dname = "Free Banner"
	return {
		"id": did,
		"name": dname,
		"summary": summary,
		"accent": accent,
	}


func _reset_power_cooldowns() -> void:
	_power_cooldowns["bless"] = 0.0
	_power_cooldowns["lightning"] = 0.0
	_power_cooldowns["lava_vent"] = 0.0
	_power_cooldowns["unleash_beast"] = 0.0


func _tick_power_cooldowns(dt: float) -> void:
	if dt <= 0.0:
		return
	for k in _power_cooldowns.keys():
		var rem: float = float(_power_cooldowns[k])
		if rem > 0.0:
			_power_cooldowns[k] = maxf(0.0, rem - dt)


func quick_start() -> bool:
	_ensure_built()
	_refresh_kingdom_choices()
	# Strictly preserve user's selected mode, format, stake, draft mode, and drafted roster.
	var m: String = _normalize_mode_key(_selected_mode if not _selected_mode.is_empty() else "1v1")
	var stk: String = _selected_stake if ColiseumSystem.STAKES.has(_selected_stake) else "relic_trophy"
	if not _drafted_preview_bracket.is_empty() \
		and str(_drafted_preview_bracket.get("mode", "")) == m \
		and str(_drafted_preview_bracket.get("stake_id", "")) == stk:
		return _launch_prepared_bracket(_drafted_preview_bracket)
	var ka: int = 0
	var kb: int = -100
	if _kingdom_choices.size() > 0:
		ka = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
	if _kingdom_choices.size() > 1:
		var bi: int = posmod(_pick_idx_b, _kingdom_choices.size())
		if bi == posmod(_pick_idx_a, _kingdom_choices.size()):
			bi = posmod(bi + 1, _kingdom_choices.size())
		kb = _kingdom_choices[bi]
	var preview_b: Dictionary = _build_bracket_for_params(m, ka, kb, stk, _hero_offset_a, _hero_offset_b, _draft_seed)
	return _launch_prepared_bracket(preview_b)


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
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_show_view("lobby")
	_refresh_lobby()
	_play_sfx("tap")
	if not was_open:
		coliseum_opened.emit()


## Pre-selects an Empire (+ optional Hero) in Slot A and their Nemesis / War rival in Slot B
## WITHOUT opening the Coliseum modal (so overworld Duel! actions can prime picks cleanly).
func preselect_empire(kid: int, agent_id: int = -1) -> void:
	_ensure_built()
	_refresh_kingdom_choices()
	_draft_seed = 0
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
			_decompose_mode_key("1v1")
			if _draft_mode != "manual":
				_draft_mode = "manual"
				_update_draft_btn_label()
				draft_mode_changed.emit(_draft_mode)
	_drafted_preview_bracket = {}
	if _is_open and _lobby_view != null and _lobby_view.visible:
		_refresh_lobby()


## Opens the Coliseum Lobby pre-loaded with a specific Empire (+ optional Hero) in Slot A
## and their sworn Nemesis or active War rival in Slot B (one-tap Overworld-to-Coliseum bridge!).
func open_lobby_for(kid: int, agent_id: int = -1) -> void:
	preselect_empire(kid, agent_id)
	_lobby_tab_mode = "setup"
	open_lobby()


func close_coliseum() -> void:
	_auto_next_active = false
	_auto_next_paused = false
	_curtain_active = false
	_arena_paused = false
	_park_arena()
	if _atlas != null:
		_atlas.release_arena_cache()
	var results_copy: Array = _last_results.duplicate(true)
	var was_open: bool = _is_open
	_is_open = false
	_in_arena = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _lobby_view != null:
		_lobby_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _fallout_view != null:
		_fallout_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _curtain_view != null:
		_curtain_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _dimmer != null:
		_dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _audio != null:
		if _audio.has_method("reset_music_duck"):
			_audio.reset_music_duck()
		if _audio.has_method("play_sfx"):
			_audio.play_sfx("ui_back", 0.0, -7.0)
	if was_open:
		coliseum_closed.emit(results_copy)


func _build_bracket_for_params(
	mode: String,
	kid_a: int,
	kid_b: int,
	stake_id: String,
	hero_off_a: int = 0,
	hero_off_b: int = 0,
	seed_salt: int = 0
) -> Dictionary:
	var norm_mode: String = _normalize_mode_key(mode)
	var clean_stake: String = stake_id if ColiseumSystem.STAKES.has(stake_id) else "relic_trophy"
	var seeds: Array[int] = _build_seed_order(kid_a, kid_b)
	if norm_mode in ["2v2_4", "2v2_8", "3v3_4", "3v3_8", "4v4_4", "4v4_8"]:
		var parts: PackedStringArray = norm_mode.split("_")
		var t_sz: int = int(parts[0].left(1))
		var c_slots: int = int(parts[1])
		return ColiseumSystem.build_team_bracket(_sim, t_sz, c_slots, seeds, clean_stake, hero_off_a + seed_salt * 5)
	if norm_mode in ["2v2", "3v3", "4v4", "emp_clash"]:
		var roster_a: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_a)
		var roster_b: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_b)
		var team_off_a: int = hero_off_a + seed_salt * maxi(1, roster_a.size())
		var team_off_b: int = hero_off_b + seed_salt * maxi(1, roster_b.size())
		var tm: Dictionary = ColiseumSystem.build_team_match(_sim, norm_mode, kid_a, kid_b, clean_stake, team_off_a, team_off_b)
		return {
			"mode": norm_mode,
			"stake_id": clean_stake,
			"current_round": 0,
			"current_match_idx": 0,
			"rounds": 1,
			"matches": [tm],
			"champion": {},
			"champion_team_name": "",
			"completed": false,
		}
	return ColiseumSystem.build_bracket(_sim, norm_mode, seeds, clean_stake, kid_a, kid_b, hero_off_a, hero_off_b)


func _launch_prepared_bracket(prepared: Dictionary) -> bool:
	if prepared.is_empty():
		return false
	_ensure_built()
	_enforce_full_rect()
	_refresh_kingdom_choices()
	_apply_safe_margins()

	var norm_mode: String = _normalize_mode_key(str(prepared.get("mode", _selected_mode)))
	_decompose_mode_key(norm_mode)
	var clean_stake: String = str(prepared.get("stake_id", _selected_stake))
	_selected_stake = clean_stake if ColiseumSystem.STAKES.has(clean_stake) else "relic_trophy"

	_bracket = prepared.duplicate(true)
	_last_launch_bracket_snapshot = prepared.duplicate(true)
	_last_results.clear()

	var was_open: bool = _is_open
	_is_open = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	if not was_open:
		coliseum_opened.emit()

	return _start_current_bracket_match(false)


func launch_bout(mode: String, kid_a: int, kid_b: int, stake_id: String, hero_off_a: int = 0, hero_off_b: int = 0) -> bool:
	_ensure_built()
	_enforce_full_rect()
	_refresh_kingdom_choices()
	_apply_safe_margins()

	var norm_mode: String = _normalize_mode_key(mode)
	_decompose_mode_key(norm_mode)
	_selected_stake = stake_id if ColiseumSystem.STAKES.has(stake_id) else "relic_trophy"
	var built_bracket: Dictionary = _build_bracket_for_params(norm_mode, kid_a, kid_b, _selected_stake, hero_off_a, hero_off_b, 0)
	return _launch_prepared_bracket(built_bracket)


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


func _start_current_bracket_match(between_rounds: bool = false) -> bool:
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

	_arena_paused = false
	_reset_power_cooldowns()
	_last_cinematic_key = ""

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
	var use_short_curtain: bool = between_rounds or midx > 0
	_curtain_t = CURTAIN_ROUND_SECONDS if use_short_curtain else CURTAIN_FIRST_SECONDS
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
	_arena_paused = false
	if _pause_btn != null:
		_pause_btn.text = "||"
		UITheme.style_button(_pause_btn, "secondary", UITheme.MIN_BUTTON_FONT, UITheme.BTN_MIN_H)
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_live_tick_enabled(true)
	_apply_safe_margins()
	var dh: Node = _dbg_hud()
	if dh != null:
		dh.call("set_arena_ref", _arena_node)
		dh.call("set_arena_mode", true)
		dh.call("record_action", "fight_start")
	_show_view("arena")
	_soft_fade_node(_arena_hud_margin, 0.0, 0.18)
	_last_cinematic_key = ""
	_refresh_cinematic_card()
	_play_sfx("walkout_confirm")


func _park_arena() -> void:
	_in_arena = false
	_curtain_active = false
	_arena_paused = false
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
	_hp_fill_hi = UITheme.make_bar_fill_tex("hp_fill_emerald")
	_hp_fill_mid = UITheme.make_bar_fill_tex("hp_fill_amber")
	_hp_fill_lo = UITheme.make_bar_fill_tex("hp_fill_crimson")
	_fury_fill_norm = UITheme.make_bar_fill_tex("fury_fill_gold")
	_fury_fill_max = UITheme.make_bar_fill_tex("fury_fill_blazing")
	_ladder_box_active = UITheme.make_card_selected(6.0)
	_ladder_box_idle = UITheme.make_slice_box("inset_card", 8.0, 4.0)
	_ladder_box_tbd = UITheme.make_mini_pill(8.0, 4.0)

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
	_last_bottom_inset = a_b
	_last_arena_usable_w = arena_usable_w
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_viewport_aspect(vp_sz.x / maxf(1.0, vp_sz.y))
	if _bottom_dock_wrap != null:
		_bottom_dock_wrap.custom_minimum_size = Vector2(minf(arena_usable_w, MAX_DOCK_W), 48.0)
	if _walkout_bar != null:
		var wb_half_w: float = minf(280.0, maxf(180.0, (arena_usable_w - 28.0) * 0.5))
		var lower_bottom: float = -float(a_b + 60)
		_walkout_bar.offset_left = -wb_half_w
		_walkout_bar.offset_right = wb_half_w
		_walkout_bar.offset_bottom = lower_bottom
		_walkout_bar.offset_top = lower_bottom - 88.0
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
		_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP if _dimmer.visible else Control.MOUSE_FILTER_IGNORE
		_dimmer.color = Color(0.035, 0.022, 0.015, 0.56) if show_fallout else Color(0.035, 0.024, 0.016, 0.92)
	if _lobby_view != null:
		var was_l: bool = _lobby_view.visible
		_lobby_view.visible = show_lobby
		_lobby_view.mouse_filter = Control.MOUSE_FILTER_STOP if show_lobby else Control.MOUSE_FILTER_IGNORE
		if show_lobby and not was_l:
			_soft_fade_node(_lobby_panel, 0.0, 0.18)
		elif not show_lobby:
			_cancel_view_tween(_lobby_panel)
			if _lobby_panel != null:
				_lobby_panel.modulate.a = 1.0
	if _arena_view != null:
		_arena_view.visible = show_arena or show_fallout
	if _stage_rect != null:
		_stage_rect.mouse_filter = Control.MOUSE_FILTER_STOP if show_arena else Control.MOUSE_FILTER_IGNORE
	if _arena_hud_margin != null:
		_arena_hud_margin.visible = show_arena
	if _walkout_bar != null and not show_arena:
		_walkout_bar.visible = false
		_walkout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _fallout_view != null:
		var was_f: bool = _fallout_view.visible
		_fallout_view.visible = show_fallout
		_fallout_view.mouse_filter = Control.MOUSE_FILTER_STOP if show_fallout else Control.MOUSE_FILTER_IGNORE
		if show_fallout and not was_f:
			_soft_fade_node(_fallout_panel, 0.0, 0.20)
		elif not show_fallout:
			_cancel_view_tween(_fallout_panel)
			if _fallout_panel != null:
				_fallout_panel.modulate.a = 1.0
	if _curtain_view != null:
		var was_c: bool = _curtain_view.visible
		_curtain_view.visible = show_curtain
		_curtain_view.mouse_filter = Control.MOUSE_FILTER_STOP if show_curtain else Control.MOUSE_FILTER_IGNORE
		if show_curtain and not was_c:
			_soft_fade_node(_curtain_view, 0.0, 0.14)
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
	_hud_a_hp_trail = hud_a["hp_trail"] as TextureRect
	_hud_a_hp_lbl = hud_a["hp_lbl"] as Label
	_hud_a_fury = hud_a["fury_bar"] as ProgressBar

	# Slim sculpted center Round / Match Clock badge
	var mid_box := PanelContainer.new()
	mid_box.name = "CenterRoundPanel"
	mid_box.custom_minimum_size = Vector2(138.0, 50.0)
	mid_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_box.add_theme_stylebox_override("panel", UITheme.make_hud_glass(8.0, 3.0))
	top_bar.add_child(mid_box)

	var mid_v := VBoxContainer.new()
	mid_v.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_v.add_theme_constant_override("separation", 0)
	mid_box.add_child(mid_v)

	_round_lbl = _make_heading_label("1v1 DUEL", 13, PixelTheme.COL_GOLD, false)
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
	_timer_lbl.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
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
	_hud_b_hp_trail = hud_b["hp_trail"] as TextureRect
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
	_tow_panel.add_theme_stylebox_override("panel", UITheme.make_mini_pill(8.0, 3.0))
	_tow_panel.visible = false
	tow_center.add_child(_tow_panel)

	_tow_wrap = VBoxContainer.new()
	_tow_wrap.name = "TugOfWarWrap"
	_tow_wrap.custom_minimum_size = Vector2(174.0, 0.0)
	_tow_wrap.add_theme_constant_override("separation", 2)
	_tow_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tow_wrap.visible = true
	_tow_panel.add_child(_tow_wrap)

	var tow_pips_row := HBoxContainer.new()
	tow_pips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tow_wrap.add_child(tow_pips_row)
	_tow_pips_a = Label.new()
	_tow_pips_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_pips_a.add_theme_font_size_override("font_size", 12)
	_tow_pips_a.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
	_tow_pips_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_pips_row.add_child(_tow_pips_a)
	_tow_pips_b = Label.new()
	_tow_pips_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_pips_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tow_pips_b.add_theme_font_size_override("font_size", 12)
	_tow_pips_b.add_theme_color_override("font_color", PixelTheme.COL_SKY)
	_tow_pips_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_pips_row.add_child(_tow_pips_b)

	var tow_bar_bg := PanelContainer.new()
	tow_bar_bg.custom_minimum_size = Vector2(174.0, 12.0)
	tow_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_bar_bg.add_theme_stylebox_override("panel", UITheme.make_tow_bar_casing())
	_tow_wrap.add_child(tow_bar_bg)

	var tow_hbox := HBoxContainer.new()
	tow_hbox.add_theme_constant_override("separation", 2)
	tow_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_bar_bg.add_child(tow_hbox)
	_tow_bar_a = TextureRect.new()
	_tow_bar_a.texture = UITheme.get_slice_tex("trail_fill_cream")
	_tow_bar_a.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tow_bar_a.stretch_mode = TextureRect.STRETCH_SCALE
	_tow_bar_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_bar_a.size_flags_stretch_ratio = 1.0
	_tow_bar_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tow_hbox.add_child(_tow_bar_a)
	_tow_bar_b = TextureRect.new()
	_tow_bar_b.texture = UITheme.get_slice_tex("trail_fill_cream")
	_tow_bar_b.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tow_bar_b.stretch_mode = TextureRect.STRETCH_SCALE
	_tow_bar_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tow_bar_b.size_flags_stretch_ratio = 1.0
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

	# Auto-quiet transient event ticker pill (hidden during routine combat!)
	var ticker_center := CenterContainer.new()
	ticker_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(ticker_center)

	_ticker_panel = PanelContainer.new()
	_ticker_panel.name = "TickerPanel"
	_ticker_panel.custom_minimum_size = Vector2(240.0, 22.0)
	_ticker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticker_panel.add_theme_stylebox_override("panel", UITheme.make_hud_glass(10.0, 2.0))
	_ticker_panel.visible = false
	ticker_center.add_child(_ticker_panel)

	_ticker_lbl = Label.new()
	_ticker_lbl.text = ""
	_ticker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ticker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticker_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_ticker_lbl.add_theme_font_size_override("font_size", 12)
	_ticker_lbl.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
	_ticker_lbl.clip_text = false
	_ticker_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ticker_panel.add_child(_ticker_lbl)

	# Unified Minimal Single-Bar Floating Bottom Dock (Powers + Utility merged cleanly)
	var dock_center := CenterContainer.new()
	dock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dock_center)

	_bottom_dock_wrap = HBoxContainer.new()
	_bottom_dock_wrap.name = "BottomDockRow"
	_bottom_dock_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	_bottom_dock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_dock_wrap.add_theme_constant_override("separation", 4)
	dock_center.add_child(_bottom_dock_wrap)

	var dock_glass := PanelContainer.new()
	dock_glass.name = "PowersCluster"
	dock_glass.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dock_glass.add_theme_stylebox_override("panel", UITheme.make_hud_glass(10.0, 6.0))
	_bottom_dock_wrap.add_child(dock_glass)

	var dock_row := HBoxContainer.new()
	dock_row.add_theme_constant_override("separation", 4)
	dock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_glass.add_child(dock_row)

	_target_btn = _make_btn("Aim: FOES", 76.0, 38.0, false, 13)
	_target_btn.icon = PixelTheme.get_hud_icon("target")
	_target_btn.add_theme_constant_override("icon_max_width", 16)
	_target_btn.pressed.connect(_on_toggle_target)
	dock_row.add_child(_target_btn)

	_bless_btn = _make_btn("Bless", 66.0, 38.0, false, 13)
	_bless_btn.icon = PixelTheme.get_hud_icon("bless")
	_bless_btn.add_theme_constant_override("icon_max_width", 16)
	_bless_btn.pressed.connect(_on_intervention_pressed.bind("bless"))
	dock_row.add_child(_bless_btn)

	_bolt_btn = _make_btn("Storm", 68.0, UITheme.BTN_MIN_H, false, 13)
	_bolt_btn.icon = PixelTheme.get_hud_icon("powers")
	_bolt_btn.add_theme_constant_override("icon_max_width", 16)
	_bolt_btn.pressed.connect(_on_intervention_pressed.bind("lightning"))
	dock_row.add_child(_bolt_btn)

	_lava_btn = _make_btn("Magma", 68.0, 38.0, false, 13)
	_lava_btn.icon = PixelTheme.get_hud_icon("flame")
	_lava_btn.add_theme_constant_override("icon_max_width", 16)
	_lava_btn.pressed.connect(_on_intervention_pressed.bind("lava_vent"))
	dock_row.add_child(_lava_btn)

	_beast_btn = _make_btn("Beast", 66.0, 38.0, false, 13)
	_beast_btn.icon = PixelTheme.get_hud_icon("beast")
	_beast_btn.add_theme_constant_override("icon_max_width", 16)
	_beast_btn.pressed.connect(_on_intervention_pressed.bind("unleash_beast"))
	dock_row.add_child(_beast_btn)

	var dock_sep := ColorRect.new()
	dock_sep.custom_minimum_size = Vector2(1.0, 24.0)
	dock_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dock_sep.color = Color(0.76, 0.62, 0.36, 0.35)
	dock_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_row.add_child(dock_sep)

	_pause_btn = _make_btn("||", 38.0, 38.0, false, 13)
	_pause_btn.pressed.connect(_on_toggle_pause)
	dock_row.add_child(_pause_btn)

	_speed_btn = _make_btn("1x", 42.0, 38.0, false, 13)
	_speed_btn.pressed.connect(_on_toggle_speed)
	dock_row.add_child(_speed_btn)

	var skip_btn: Button = _make_btn("Skip", 48.0, 38.0, false, 13)
	skip_btn.pressed.connect(_on_skip_bout)
	dock_row.add_child(skip_btn)

	var exit_btn: Button = _make_btn("Exit", 48.0, 38.0, false, 13)
	UITheme.style_button(exit_btn, "destructive", 13, 38.0)
	exit_btn.pressed.connect(close_coliseum)
	dock_row.add_child(exit_btn)

	_refresh_hazard_highlights()


func _build_fighter_hud(parent: HBoxContainer, is_left: bool) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", UITheme.make_hud_glass(10.0, 5.0))
	parent.add_child(panel)

	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)

	var port_wrap := PanelContainer.new()
	port_wrap.custom_minimum_size = Vector2(46.0, 46.0)
	port_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	port_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	port_wrap.add_theme_stylebox_override("panel", UITheme.make_portrait_frame(false, 4.0))

	var port := TextureRect.new()
	port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	port.mouse_filter = Control.MOUSE_FILTER_IGNORE
	port_wrap.add_child(port)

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
	arch_icon.custom_minimum_size = Vector2(14.0, 14.0)
	arch_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arch_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arch_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arch_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	arch_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var name_lbl := _make_heading_label("Fighter", 14, UITheme.COL_PARCHMENT, false)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	empire_lbl.add_theme_font_size_override("font_size", 11)
	empire_lbl.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
	empire_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	empire_lbl.clip_text = true
	empire_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	empire_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(empire_lbl)

	# Crisp dark-stone HP bar casing (mini_pill_dark never crushes 17px fill or 12px text!)
	var hp_holder := PanelContainer.new()
	hp_holder.custom_minimum_size = Vector2(0, 21.0)
	hp_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_holder.add_theme_stylebox_override("panel", UITheme.make_mini_pill(3.0, 2.0))
	vb.add_child(hp_holder)

	var hp_inner := Control.new()
	hp_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hp_inner.clip_contents = true
	hp_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_holder.add_child(hp_inner)

	var hp_trail := TextureRect.new()
	hp_trail.anchor_left = 0.0
	hp_trail.anchor_top = 0.0
	hp_trail.anchor_right = 1.0
	hp_trail.anchor_bottom = 1.0
	hp_trail.texture = UITheme.get_slice_tex("trail_fill_cream")
	hp_trail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hp_trail.stretch_mode = TextureRect.STRETCH_SCALE
	hp_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_inner.add_child(hp_trail)

	var hp_bar := ProgressBar.new()
	hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_bar.show_percentage = false
	hp_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_left else ProgressBar.FILL_END_TO_BEGIN
	hp_bar.min_value = 0.0
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	hp_bar.add_theme_stylebox_override("fill", _hp_fill_hi if _hp_fill_hi != null else UITheme.make_bar_fill_tex("hp_fill_emerald"))
	hp_inner.add_child(hp_bar)

	var hp_lbl := Label.new()
	hp_lbl.text = "100 / 100"
	hp_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	hp_lbl.add_theme_font_size_override("font_size", 12)
	hp_lbl.add_theme_color_override("font_color", Color.WHITE)
	hp_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.005, 1.0))
	hp_lbl.add_theme_constant_override("outline_size", 3)
	hp_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	hp_lbl.add_theme_constant_override("shadow_offset_x", 1)
	hp_lbl.add_theme_constant_override("shadow_offset_y", 1)
	hp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_child(hp_lbl)

	var fury_bar := ProgressBar.new()
	fury_bar.custom_minimum_size = Vector2(0, 6.0)
	fury_bar.show_percentage = false
	fury_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_left else ProgressBar.FILL_END_TO_BEGIN
	fury_bar.min_value = 0.0
	fury_bar.max_value = 100.0
	fury_bar.value = 0.0
	fury_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fury_bar.add_theme_stylebox_override("background", UITheme.make_fury_casing())
	fury_bar.add_theme_stylebox_override("fill", _fury_fill_norm if _fury_fill_norm != null else UITheme.make_bar_fill_tex("fury_fill_gold"))
	vb.add_child(fury_bar)

	if is_left:
		row.add_child(port_wrap)
		row.add_child(vb)
	else:
		row.add_child(vb)
		row.add_child(port_wrap)

	return {"port": port, "arch_icon": arch_icon, "name": name_lbl, "empire": empire_lbl, "bar": hp_bar, "hp_trail": hp_trail, "hp_lbl": hp_lbl, "fury_bar": fury_bar}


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
	_lobby_panel.add_theme_stylebox_override("panel", UITheme.make_slice_box("modal_frame", 28.0, 22.0))
	center.add_child(_lobby_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_lobby_panel.add_child(vb)

	# Header row with compact Setup / Bracket tab pills
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)
	var title := _make_heading_label("THE GRAND COLISEUM", 20, UITheme.COL_GOLD_TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	_lobby_tab_setup_btn = _make_btn("Setup", 72.0, 36.0, true, 13)
	_lobby_tab_setup_btn.pressed.connect(func() -> void:
		_lobby_tab_mode = "setup"
		_apply_lobby_tab_visibility()
		_play_sfx("tab")
	)
	hdr.add_child(_lobby_tab_setup_btn)
	_lobby_tab_bracket_btn = _make_btn("Bracket", 80.0, 36.0, false, 13)
	_lobby_tab_bracket_btn.pressed.connect(func() -> void:
		_lobby_tab_mode = "bracket"
		_apply_lobby_tab_visibility()
		_play_sfx("tab")
	)
	hdr.add_child(_lobby_tab_bracket_btn)
	var close_top: Button = _make_btn("Close", 68.0, 36.0, false, 13)
	close_top.pressed.connect(close_coliseum)
	hdr.add_child(close_top)

	_lobby_setup_section = VBoxContainer.new()
	_lobby_setup_section.add_theme_constant_override("separation", 6)
	vb.add_child(_lobby_setup_section)
	var setup_vb: VBoxContainer = _lobby_setup_section

	# 2-Row Lobby Mode Matrix: Row 1 Squad Size, Row 2 Format (compact 36px buttons)
	var mode_matrix_vb := VBoxContainer.new()
	mode_matrix_vb.name = "LobbyModeMatrix"
	mode_matrix_vb.add_theme_constant_override("separation", 4)
	setup_vb.add_child(mode_matrix_vb)

	var squad_row := HFlowContainer.new()
	squad_row.name = "SquadSizeRow"
	squad_row.add_theme_constant_override("h_separation", 5)
	squad_row.add_theme_constant_override("v_separation", 4)
	squad_row.alignment = FlowContainer.ALIGNMENT_CENTER
	mode_matrix_vb.add_child(squad_row)

	var squad_lbl := _make_heading_label("SQUAD", 12, PixelTheme.COL_MUTED, false)
	squad_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	squad_lbl.custom_minimum_size = Vector2(58.0, 36.0)
	squad_row.add_child(squad_lbl)

	for spair in [
		["1v1", "1v1"],
		["2v2", "2v2"],
		["3v3", "3v3"],
		["4v4", "4v4"],
		["emp_clash", "Emp Clash"],
	]:
		var sq_id: String = str(spair[0])
		var sq_w: float = 110.0 if sq_id == "emp_clash" else 74.0
		var s_btn: Button = _make_btn(str(spair[1]), sq_w, 36.0, false, 13)
		var seal_t: AtlasTexture = UITheme.get_mode_seal_tex(sq_id)
		if seal_t != null:
			s_btn.icon = seal_t
			s_btn.add_theme_constant_override("icon_max_width", 18)
		s_btn.pressed.connect(_on_select_squad.bind(sq_id))
		squad_row.add_child(s_btn)
		_squad_btns[sq_id] = s_btn

	var fmt_row := HFlowContainer.new()
	fmt_row.name = "FormatRow"
	fmt_row.add_theme_constant_override("h_separation", 5)
	fmt_row.add_theme_constant_override("v_separation", 4)
	fmt_row.alignment = FlowContainer.ALIGNMENT_CENTER
	mode_matrix_vb.add_child(fmt_row)

	var fmt_lbl := _make_heading_label("FORMAT", 12, PixelTheme.COL_MUTED, false)
	fmt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fmt_lbl.custom_minimum_size = Vector2(58.0, 36.0)
	fmt_row.add_child(fmt_lbl)

	for fpair in [
		["skirmish", "Skirmish"],
		["cup4", "4-Team Cup"],
		["cup8", "8-Team Cup"],
	]:
		var fm_id: String = str(fpair[0])
		var fm_w: float = 108.0 if fm_id == "skirmish" else 124.0
		var f_btn: Button = _make_btn(str(fpair[1]), fm_w, 36.0, false, 13)
		var fseal_t: AtlasTexture = UITheme.get_mode_seal_tex("1v1" if fm_id == "skirmish" else "cup")
		if fseal_t != null:
			f_btn.icon = fseal_t
			f_btn.add_theme_constant_override("icon_max_width", 18)
		f_btn.pressed.connect(_on_select_format.bind(fm_id))
		fmt_row.add_child(f_btn)
		_format_btns[fm_id] = f_btn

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
	_card_a_doctrine_panel = card_a["doctrine_panel"] as PanelContainer
	_card_a_doctrine_lbl = card_a["doctrine_lbl"] as Label
	_card_a_meta = card_a["meta"] as Label
	_card_a_squad_lbl = card_a["squad_lbl"] as Label
	_card_a_emp_lbl = card_a["emp_lbl"] as Label
	_card_a_hero_lbl = card_a["hero_lbl"] as Label
	_hero_row_a = card_a["hero_row"] as HBoxContainer
	_hero_prev_a = card_a["hero_prev"] as Button
	_hero_next_a = card_a["hero_next"] as Button

	var vs_lbl := Label.new()
	vs_lbl.text = "VS"
	vs_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	vs_lbl.add_theme_font_size_override("font_size", 22)
	vs_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
	vs_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.015, 0.008, 1.0))
	vs_lbl.add_theme_constant_override("outline_size", 3)
	vs_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vs_lbl.custom_minimum_size = Vector2(36.0, 36.0)
	vs_lbl.clip_text = false
	vs_row.add_child(vs_lbl)

	var card_b: Dictionary = _build_fighter_card(vs_row, 1)
	_card_b_port = card_b["port"] as TextureRect
	_card_b_bar = card_b["bar"] as ColorRect
	_card_b_name = card_b["name"] as Label
	_card_b_arch_icon = card_b["arch_icon"] as TextureRect
	_card_b_doctrine_panel = card_b["doctrine_panel"] as PanelContainer
	_card_b_doctrine_lbl = card_b["doctrine_lbl"] as Label
	_card_b_meta = card_b["meta"] as Label
	_card_b_squad_lbl = card_b["squad_lbl"] as Label
	_card_b_emp_lbl = card_b["emp_lbl"] as Label
	_card_b_hero_lbl = card_b["hero_lbl"] as Label
	_hero_row_b = card_b["hero_row"] as HBoxContainer
	_hero_prev_b = card_b["hero_prev"] as Button
	_hero_next_b = card_b["hero_next"] as Button

	_lobby_note_lbl = Label.new()
	_lobby_note_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_note_lbl.add_theme_font_size_override("font_size", 13)
	_lobby_note_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_lobby_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	setup_vb.add_child(_lobby_note_lbl)

	# 5 Divine Decree stake buttons in wrapping HFlowContainer
	var stake_hdr := _make_heading_label("DIVINE DECREE STAKE", 12, PixelTheme.COL_GOLD_TEXT, false)
	stake_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stake_hdr.clip_text = false
	setup_vb.add_child(stake_hdr)

	var stake_row := HFlowContainer.new()
	stake_row.name = "StakeFlowRow"
	stake_row.alignment = FlowContainer.ALIGNMENT_CENTER
	stake_row.add_theme_constant_override("h_separation", 5)
	stake_row.add_theme_constant_override("v_separation", 4)
	setup_vb.add_child(stake_row)
	for sid: String in ColiseumSystem.get_stake_ids():
		var sd: Dictionary = ColiseumSystem.get_stake_def(sid)
		var sbtn: Button = _make_btn(str(sd["label"]), 108.0, 36.0, false, 13)
		sbtn.pressed.connect(_on_select_stake.bind(sid))
		stake_row.add_child(sbtn)
		_stake_btns[sid] = sbtn

	_stake_desc_lbl = Label.new()
	_stake_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stake_desc_lbl.add_theme_font_size_override("font_size", 13)
	_stake_desc_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_stake_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	setup_vb.add_child(_stake_desc_lbl)

	# Dedicated crimson warning banner when Blood Feud is selected
	_blood_feud_warn_panel = PanelContainer.new()
	_blood_feud_warn_panel.name = "BloodFeudWarningPanel"
	_blood_feud_warn_panel.add_theme_stylebox_override("panel", UITheme.make_accent_card(PixelTheme.COL_CRIMSON, 12.0, 6.0))
	_blood_feud_warn_panel.visible = false
	setup_vb.add_child(_blood_feud_warn_panel)

	_blood_feud_warn_lbl = Label.new()
	_blood_feud_warn_lbl.text = "LETHAL WARNING: Defeated heroes are permanently slain — igniting War, Dread, and Sworn Nemesis rivalries!"
	_blood_feud_warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blood_feud_warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blood_feud_warn_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_blood_feud_warn_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_blood_feud_warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.74, 1.0))
	_blood_feud_warn_panel.add_child(_blood_feud_warn_lbl)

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

	var hist_hdr: Label = _make_heading_label("RECENT PIT HISTORY", UITheme.FONT_BADGE, PixelTheme.COL_GOLD, false)
	hist_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hist_vb.add_child(hist_hdr)

	_pit_history_lbl = Label.new()
	_pit_history_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pit_history_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pit_history_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_pit_history_lbl.add_theme_constant_override("line_spacing", 3)
	_pit_history_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	hist_vb.add_child(_pit_history_lbl)

	# Shrink-centered sticky bottom action bar strictly OUTSIDE ScrollContainer!
	var sticky_center := CenterContainer.new()
	sticky_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lobby_outer_vb.add_child(sticky_center)

	_sticky_cta_bar = PanelContainer.new()
	_sticky_cta_bar.name = "StickyActionBar"
	_sticky_cta_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sticky_cta_bar.add_theme_stylebox_override("panel", UITheme.make_hud_glass(10.0, 6.0))
	sticky_center.add_child(_sticky_cta_bar)

	var cta_row := HBoxContainer.new()
	cta_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cta_row.add_theme_constant_override("separation", 6)
	_sticky_cta_bar.add_child(cta_row)

	_draft_toggle_btn = _make_btn("Draft: Auto", 104.0, 38.0, false, 14)
	_draft_toggle_btn.pressed.connect(_on_toggle_draft_mode)
	cta_row.add_child(_draft_toggle_btn)

	_reroll_btn = _make_btn("Reroll", 76.0, 38.0, false, 14)
	_reroll_btn.pressed.connect(_on_reroll_draft_pressed)
	cta_row.add_child(_reroll_btn)

	_quick_start_btn = _make_btn("Quick Start", 106.0, 38.0, false, 14)
	_quick_start_btn.pressed.connect(func() -> void:
		_play_sfx("tap")
		quick_start()
	)
	cta_row.add_child(_quick_start_btn)

	var enter_btn: Button = _make_btn("ENTER ARENA", 144.0, 38.0, true, 14)
	enter_btn.pressed.connect(_on_enter_arena_pressed)
	cta_row.add_child(enter_btn)


func _build_fighter_card(parent: HBoxContainer, side: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", PixelTheme.make_subcard_box())
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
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
	port_frame.add_theme_stylebox_override("panel", UITheme.make_portrait_frame(false, 5.0))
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

	var doctrine_panel := PanelContainer.new()
	doctrine_panel.custom_minimum_size = Vector2(0.0, 22.0)
	doctrine_panel.add_theme_stylebox_override("panel", UITheme.make_mini_pill(8.0, 3.0))
	info_box.add_child(doctrine_panel)

	var doctrine_lbl := Label.new()
	doctrine_lbl.text = "Free Banner"
	doctrine_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	doctrine_lbl.add_theme_font_size_override("font_size", 12)
	doctrine_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
	doctrine_lbl.clip_text = true
	doctrine_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	doctrine_panel.add_child(doctrine_lbl)

	var meta_lbl := Label.new()
	meta_lbl.add_theme_font_size_override("font_size", 13)
	meta_lbl.add_theme_constant_override("line_spacing", 2)
	meta_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_child(meta_lbl)

	var squad_lbl := Label.new()
	squad_lbl.add_theme_font_size_override("font_size", 12)
	squad_lbl.add_theme_constant_override("line_spacing", 2)
	squad_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	squad_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	squad_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_lbl.visible = false
	vbox.add_child(squad_lbl)

	var emp_row := HBoxContainer.new()
	emp_row.add_theme_constant_override("separation", 4)
	vbox.add_child(emp_row)

	var prev_emp: Button = _make_btn("<", 32.0, 30.0, false, 13)
	prev_emp.pressed.connect(_on_cycle_kingdom.bind(side, -1))
	emp_row.add_child(prev_emp)

	var emp_pill := PanelContainer.new()
	emp_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emp_pill.add_theme_stylebox_override("panel", UITheme.make_mini_pill(8.0, 2.0))
	emp_row.add_child(emp_pill)

	var emp_lbl := Label.new()
	emp_lbl.text = "Empire"
	emp_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	emp_lbl.clip_text = true
	emp_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	emp_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	emp_lbl.add_theme_font_size_override("font_size", 13)
	emp_lbl.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
	emp_pill.add_child(emp_lbl)

	var next_emp: Button = _make_btn(">", 32.0, 30.0, false, 13)
	next_emp.pressed.connect(_on_cycle_kingdom.bind(side, 1))
	emp_row.add_child(next_emp)

	var hero_row := HBoxContainer.new()
	hero_row.add_theme_constant_override("separation", 4)
	vbox.add_child(hero_row)

	var prev_hero: Button = _make_btn("<", 32.0, 30.0, false, 13)
	prev_hero.pressed.connect(_on_cycle_hero.bind(side, -1))
	hero_row.add_child(prev_hero)

	var hero_pill := PanelContainer.new()
	hero_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_pill.add_theme_stylebox_override("panel", UITheme.make_mini_pill(8.0, 2.0))
	hero_row.add_child(hero_pill)

	var hero_lbl := Label.new()
	hero_lbl.text = "Hero"
	hero_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hero_lbl.clip_text = true
	hero_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hero_lbl.add_theme_font_size_override("font_size", 12)
	hero_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	hero_pill.add_child(hero_lbl)

	var next_hero: Button = _make_btn(">", 32.0, 30.0, false, 13)
	next_hero.pressed.connect(_on_cycle_hero.bind(side, 1))
	hero_row.add_child(next_hero)

	return {
		"port": port,
		"bar": bar,
		"name": name_lbl,
		"arch_icon": arch_ic,
		"doctrine_panel": doctrine_panel,
		"doctrine_lbl": doctrine_lbl,
		"meta": meta_lbl,
		"squad_lbl": squad_lbl,
		"emp_lbl": emp_lbl,
		"hero_lbl": hero_lbl,
		"hero_row": hero_row,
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
			box.add_theme_stylebox_override("panel", UITheme.make_compact_panel(8.0, 3.0))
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
				la.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
				lb.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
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
	_fallout_panel.add_theme_stylebox_override("panel", UITheme.make_slice_box("modal_frame", 28.0, 22.0))
	center.add_child(_fallout_panel)

	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 8)
	_fallout_panel.add_child(fv)

	# Single integrated Victory/Defeat banner header (title overlaid cleanly inside red ribbon!)
	var f_title_center := CenterContainer.new()
	fv.add_child(f_title_center)
	var f_banner_stack := Control.new()
	f_banner_stack.custom_minimum_size = Vector2(320.0, 88.0)
	f_banner_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_title_center.add_child(f_banner_stack)
	var vb_tex: AtlasTexture = UITheme.get_victory_banner_tex()
	if vb_tex != null:
		_fallout_banner_rect = TextureRect.new()
		_fallout_banner_rect.texture = vb_tex
		_fallout_banner_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fallout_banner_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_fallout_banner_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_fallout_banner_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_fallout_banner_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		f_banner_stack.add_child(_fallout_banner_rect)
	_fallout_title = _make_heading_label("BOUT CONCLUDED", 14, UITheme.COL_PARCHMENT, true)
	_fallout_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fallout_title.offset_top = 4.0
	_fallout_title.offset_bottom = 0.0
	_fallout_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fallout_title.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01, 1.0))
	_fallout_title.add_theme_constant_override("outline_size", 3)
	_fallout_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_fallout_title.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_fallout_title.clip_text = false
	_fallout_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_banner_stack.add_child(_fallout_title)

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

	var f_port_frame := PanelContainer.new()
	f_port_frame.custom_minimum_size = Vector2(76.0, 76.0)
	f_port_frame.add_theme_stylebox_override("panel", UITheme.make_portrait_frame(true, 6.0))
	win_row.add_child(f_port_frame)

	_fallout_port = TextureRect.new()
	_fallout_port.custom_minimum_size = Vector2(64.0, 64.0)
	_fallout_port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fallout_port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_fallout_port.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	f_port_frame.add_child(_fallout_port)

	var w_info := VBoxContainer.new()
	w_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_info.alignment = BoxContainer.ALIGNMENT_CENTER
	w_info.add_theme_constant_override("separation", 3)
	win_row.add_child(w_info)

	_fallout_winner_lbl = _make_heading_label("VICTOR", 19, PixelTheme.COL_GOLD_TEXT, false)
	_fallout_winner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_winner_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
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

	# Expandable pooled per-unit Fight Stats table (zero per-bout allocations, ORPHAN_NODE_COUNT=0)
	_fallout_stats_panel = PanelContainer.new()
	_fallout_stats_panel.name = "FalloutStatsPanel"
	_fallout_stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fallout_stats_panel.add_theme_stylebox_override("panel", UITheme.make_card_box(10.0))
	_fallout_stats_panel.visible = false
	cv.add_child(_fallout_stats_panel)

	var st_vb := VBoxContainer.new()
	st_vb.add_theme_constant_override("separation", 3)
	_fallout_stats_panel.add_child(st_vb)

	var st_hdr := HBoxContainer.new()
	st_hdr.add_theme_constant_override("separation", 4)
	st_vb.add_child(st_hdr)
	for hpair in [
		["FIGHTER", 110.0, HORIZONTAL_ALIGNMENT_LEFT],
		["TEAM", 50.0, HORIZONTAL_ALIGNMENT_CENTER],
		["DMG", 52.0, HORIZONTAL_ALIGNMENT_RIGHT],
		["KILLS", 48.0, HORIZONTAL_ALIGNMENT_RIGHT],
		["PARRY", 52.0, HORIZONTAL_ALIGNMENT_RIGHT],
		["HEALS", 52.0, HORIZONTAL_ALIGNMENT_RIGHT],
		["STATUS", 58.0, HORIZONTAL_ALIGNMENT_RIGHT],
	]:
		var hl := Label.new()
		hl.text = str(hpair[0])
		hl.custom_minimum_size = Vector2(float(hpair[1]), 0.0)
		if str(hpair[0]) == "FIGHTER":
			hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl.horizontal_alignment = int(hpair[2]) as HorizontalAlignment
		hl.add_theme_font_override("font", UITheme.get_ui_font_bold())
		hl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		hl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
		st_hdr.add_child(hl)

	_fallout_stats_rows.clear()
	var row_ws: Array[float] = [110.0, 50.0, 52.0, 48.0, 52.0, 52.0, 58.0]
	for _ri in range(MAX_STATS_ROWS):
		var r_row := HBoxContainer.new()
		r_row.add_theme_constant_override("separation", 4)
		r_row.visible = false
		st_vb.add_child(r_row)

		var l_nm := Label.new()
		l_nm.custom_minimum_size = Vector2(row_ws[0], 0.0)
		l_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l_nm.clip_text = true
		l_nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l_nm.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		l_nm.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
		r_row.add_child(l_nm)

		var l_tm := Label.new()
		l_tm.custom_minimum_size = Vector2(row_ws[1], 0.0)
		l_tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l_tm.add_theme_font_override("font", UITheme.get_ui_font_bold())
		l_tm.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		r_row.add_child(l_tm)

		var l_dmg := Label.new()
		l_dmg.custom_minimum_size = Vector2(row_ws[2], 0.0)
		l_dmg.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l_dmg.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		l_dmg.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
		r_row.add_child(l_dmg)

		var l_k := Label.new()
		l_k.custom_minimum_size = Vector2(row_ws[3], 0.0)
		l_k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l_k.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		l_k.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
		r_row.add_child(l_k)

		var l_p := Label.new()
		l_p.custom_minimum_size = Vector2(row_ws[4], 0.0)
		l_p.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l_p.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		l_p.add_theme_color_override("font_color", PixelTheme.COL_SKY)
		r_row.add_child(l_p)

		var l_h := Label.new()
		l_h.custom_minimum_size = Vector2(row_ws[5], 0.0)
		l_h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l_h.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		l_h.add_theme_color_override("font_color", PixelTheme.COL_EMERALD)
		r_row.add_child(l_h)

		var l_st := Label.new()
		l_st.custom_minimum_size = Vector2(row_ws[6], 0.0)
		l_st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l_st.add_theme_font_override("font", UITheme.get_ui_font_bold())
		l_st.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		r_row.add_child(l_st)

		_fallout_stats_rows.append({
			"row": r_row,
			"name": l_nm,
			"team": l_tm,
			"dmg": l_dmg,
			"kills": l_k,
			"parries": l_p,
			"heals": l_h,
			"status": l_st,
		})

	_fallout_stats_lbl = Label.new()
	_fallout_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallout_stats_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_fallout_stats_lbl.add_theme_constant_override("line_spacing", 3)
	_fallout_stats_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_fallout_stats_lbl.visible = false
	st_vb.add_child(_fallout_stats_lbl)

	_fallout_countdown_lbl = Label.new()
	_fallout_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallout_countdown_lbl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	_fallout_countdown_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_fallout_countdown_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
	fv.add_child(_fallout_countdown_lbl)

	# Shrink-centered sticky footer strictly OUTSIDE ScrollContainer!
	var f_sticky_center := CenterContainer.new()
	f_sticky_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallout_outer_vb.add_child(f_sticky_center)

	_fallout_sticky_bar = PanelContainer.new()
	_fallout_sticky_bar.name = "FalloutStickyActionBar"
	_fallout_sticky_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fallout_sticky_bar.add_theme_stylebox_override("panel", UITheme.make_hud_glass(10.0, 6.0))
	f_sticky_center.add_child(_fallout_sticky_bar)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 6)
	_fallout_sticky_bar.add_child(btn_row)

	_rematch_btn = _make_btn("Rematch", 92.0, 38.0, true, 14)
	_rematch_btn.name = "RematchBtn"
	_rematch_btn.pressed.connect(_on_rematch_pressed)
	btn_row.add_child(_rematch_btn)

	_next_bout_btn = _make_btn("Next Bout", 104.0, 38.0, true, 14)
	_next_bout_btn.name = "NextBoutBtn"
	_next_bout_btn.pressed.connect(_on_next_bout_pressed)
	btn_row.add_child(_next_bout_btn)

	_pause_countdown_btn = _make_btn("Pause", 78.0, 38.0, false, 14)
	_pause_countdown_btn.name = "PauseCountdownBtn"
	_pause_countdown_btn.pressed.connect(_on_pause_countdown_pressed)
	btn_row.add_child(_pause_countdown_btn)

	_pause_stats_btn = _make_btn("Stats", 72.0, 38.0, false, 14)
	_pause_stats_btn.name = "FightStatsBtn"
	_pause_stats_btn.pressed.connect(_on_pause_stats_pressed)
	btn_row.add_child(_pause_stats_btn)

	var lobby_btn: Button = _make_btn("Lobby", 74.0, 38.0, false, 14)
	lobby_btn.pressed.connect(open_lobby)
	btn_row.add_child(lobby_btn)

	var ret_btn: Button = _make_btn("Exit", 68.0, 38.0, false, 14)
	ret_btn.pressed.connect(close_coliseum)
	btn_row.add_child(ret_btn)
	_fallout_view.visible = false


func _build_curtain_view() -> void:
	_curtain_view = Control.new()
	_curtain_view.name = "ColiseumCurtainView"
	_curtain_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_view.visible = false
	_curtain_view.gui_input.connect(func(ev: InputEvent) -> void:
		if not _curtain_active:
			return
		var pressed_tap: bool = false
		if ev is InputEventMouseButton:
			var mb_c := ev as InputEventMouseButton
			if mb_c.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if mb_c.pressed and mb_c.button_index == MOUSE_BUTTON_LEFT:
				pressed_tap = true
		elif ev is InputEventScreenTouch:
			var st_c := ev as InputEventScreenTouch
			if st_c.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if st_c.pressed:
				pressed_tap = true
		if pressed_tap:
			_finish_curtain_to_arena()
			_curtain_view.accept_event()
	)
	add_child(_curtain_view)

	var cbg := ColorRect.new()
	cbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cbg.color = Color(0.06, 0.036, 0.024, 1.0)
	cbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_view.add_child(cbg)

	# Dedicated Coliseum branding splash curtain (fast 0.45s / 0.25s transition)
	var art_rect := TextureRect.new()
	art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art_rect.modulate = Color(0.96, 0.84, 0.68, 0.90)
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(CURTAIN_SPLASH_PATH):
		art_rect.texture = load(CURTAIN_SPLASH_PATH) as Texture2D
	elif ResourceLoader.exists(CURTAIN_FALLBACK_SPLASH_PATH):
		art_rect.texture = load(CURTAIN_FALLBACK_SPLASH_PATH) as Texture2D
	elif _atlas != null and _atlas.has_method("get_v170_coliseum_stage_tex") and _atlas.get_v170_coliseum_stage_tex() != null:
		art_rect.texture = _atlas.get_v170_coliseum_stage_tex()
	_curtain_view.add_child(art_rect)

	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.07, 0.038, 0.020, 0.46)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_view.add_child(scrim)

	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_view.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460.0, 0.0)
	card.add_theme_stylebox_override("panel", UITheme.make_obsidian_panel(18.0))
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var hdr: Label = _make_heading_label("THE GRAND COLISEUM", 22, PixelTheme.COL_GOLD, true)
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	var sub := Label.new()
	sub.text = "Raising the iron gates..."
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
	hint.text = "Tap anywhere to enter"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	hint.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	vb.add_child(hint)

	# Ornate gilded movie-style lower-third title plate (safe-area inset, never blocks center arena!)
	if _arena_view != null:
		_walkout_bar = PanelContainer.new()
		_walkout_bar.name = "CinematicLowerThird"
		_walkout_bar.anchor_left = 0.5
		_walkout_bar.anchor_right = 0.5
		_walkout_bar.anchor_top = 1.0
		_walkout_bar.anchor_bottom = 1.0
		_walkout_bar.offset_left = -280.0
		_walkout_bar.offset_right = 280.0
		_walkout_bar.offset_top = -158.0
		_walkout_bar.offset_bottom = -70.0
		_walkout_bar.visible = false
		_walkout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_walkout_bar.add_theme_stylebox_override("panel", UITheme.make_slice_box("hud_strip", 14.0, 8.0))
		_walkout_bar.gui_input.connect(func(ev: InputEvent) -> void:
			var pressed_w: bool = false
			if ev is InputEventMouseButton:
				var mb_w := ev as InputEventMouseButton
				if mb_w.device == InputEvent.DEVICE_ID_EMULATION:
					return
				if mb_w.pressed and mb_w.button_index == MOUSE_BUTTON_LEFT:
					pressed_w = true
			elif ev is InputEventScreenTouch:
				var st_w := ev as InputEventScreenTouch
				if st_w.device == InputEvent.DEVICE_ID_EMULATION:
					return
				if st_w.pressed:
					pressed_w = true
			if pressed_w:
				if _try_skip_active_cinematic():
					_walkout_bar.accept_event()
		)
		_arena_view.add_child(_walkout_bar)

		var w_root := HBoxContainer.new()
		w_root.add_theme_constant_override("separation", 10)
		w_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_walkout_bar.add_child(w_root)

		_walkout_accent_bar = ColorRect.new()
		_walkout_accent_bar.custom_minimum_size = Vector2(5.0, 0.0)
		_walkout_accent_bar.color = PixelTheme.COL_GOLD
		_walkout_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w_root.add_child(_walkout_accent_bar)

		var wv := VBoxContainer.new()
		wv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wv.alignment = BoxContainer.ALIGNMENT_CENTER
		wv.add_theme_constant_override("separation", 2)
		wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w_root.add_child(wv)

		var w_top := HBoxContainer.new()
		w_top.add_theme_constant_override("separation", 8)
		w_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wv.add_child(w_top)

		_walkout_round_lbl = _make_heading_label("EXHIBITION DUEL", 16, PixelTheme.COL_GOLD, true)
		_walkout_round_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_walkout_round_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w_top.add_child(_walkout_round_lbl)

		_walkout_doctrine_lbl = Label.new()
		_walkout_doctrine_lbl.text = ""
		_walkout_doctrine_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
		_walkout_doctrine_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		_walkout_doctrine_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
		_walkout_doctrine_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_walkout_doctrine_lbl.visible = false
		w_top.add_child(_walkout_doctrine_lbl)

		_walkout_vs_lbl = _make_heading_label("A VS B", 15, PixelTheme.COL_GOLD_TEXT, false)
		_walkout_vs_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_walkout_vs_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wv.add_child(_walkout_vs_lbl)

		_walkout_flavor_lbl = Label.new()
		_walkout_flavor_lbl.text = "Tap anywhere to skip"
		_walkout_flavor_lbl.clip_text = true
		_walkout_flavor_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_walkout_flavor_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		_walkout_flavor_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
		_walkout_flavor_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		var tn_a: String = str(_active_match.get("team_name_a", fa.get("kingdom_name", "A")))
		var tn_b: String = str(_active_match.get("team_name_b", fb.get("kingdom_name", "B")))
		_walkout_default_round = rlbl
		_walkout_default_vs = "%s  VS  %s" % [tn_a, tn_b]
	else:
		_walkout_default_round = rlbl
		_walkout_default_vs = "%s (%s)  VS  %s (%s)" % [str(fa.get("name", "A")), arch_a, str(fb.get("name", "B")), arch_b]
	var q_a: String = InconvenientPowers.format_badge(str(fa.get("quirk_id", "")))
	var q_b: String = InconvenientPowers.format_badge(str(fb.get("quirk_id", "")))
	var q_tag: String = ""
	if not q_a.is_empty() and not q_b.is_empty():
		q_tag = " · [%s vs %s]" % [q_a, q_b]
	elif not q_a.is_empty():
		q_tag = " · [%s]" % q_a
	elif not q_b.is_empty():
		q_tag = " · [%s]" % q_b
	_walkout_default_flavor = ColiseumSystem.build_walkout_flavor(str(_active_match.get("stake_id", _selected_stake)), fa, fb, rlbl) + q_tag
	_walkout_round_lbl.text = _walkout_default_round
	_walkout_vs_lbl.text = _walkout_default_vs
	_walkout_flavor_lbl.text = "Tap anywhere to skip · %s" % _walkout_default_flavor
	if _walkout_doctrine_lbl != null:
		_walkout_doctrine_lbl.visible = false


func _get_arena_cinematic_state() -> Dictionary:
	if _arena_node == null or not is_instance_valid(_arena_node):
		return {"phase": "done", "beat": 0, "speaker_name": "", "speaker_title": "", "doctrine_name": "", "side": -1, "can_skip": false}
	if _arena_node.has_method("get_cinematic_state"):
		var cv: Variant = _arena_node.call("get_cinematic_state")
		if cv is Dictionary:
			return cv as Dictionary
	var st_w: Dictionary = _arena_node.get_hud_state()
	var ph_i: int = int(st_w.get("phase", 2))
	if ph_i == 1:
		return {
			"phase": "intro",
			"beat": 0,
			"speaker_name": "",
			"speaker_title": "",
			"doctrine_name": "",
			"side": -1,
			"can_skip": true,
		}
	if ph_i == 3:
		return {
			"phase": "outro",
			"beat": 0,
			"speaker_name": "",
			"speaker_title": "",
			"doctrine_name": "",
			"side": -1,
			"can_skip": true,
		}
	return {
		"phase": "done" if ph_i == 4 else "combat",
		"beat": 0,
		"speaker_name": "",
		"speaker_title": "",
		"doctrine_name": "",
		"side": -1,
		"can_skip": false,
	}


func _refresh_cinematic_card() -> void:
	if _walkout_bar == null:
		return
	var cst: Dictionary = _get_arena_cinematic_state()
	var phase: String = str(cst.get("phase", "combat")).strip_edges().to_lower()
	var show_card: bool = (phase == "intro" or phase == "outro")
	_walkout_bar.visible = show_card
	_walkout_bar.mouse_filter = Control.MOUSE_FILTER_STOP if show_card else Control.MOUSE_FILTER_IGNORE
	if _ticker_panel != null:
		if show_card:
			_ticker_panel.visible = false
		elif _ticker_hide_t <= 0.0:
			_ticker_panel.visible = false
	if not show_card:
		_last_cinematic_key = ""
		return
	var beat: int = int(cst.get("beat", 0))
	var sp_name: String = str(cst.get("speaker_name", "")).strip_edges()
	var sp_title: String = str(cst.get("speaker_title", "")).strip_edges()
	var doc_name: String = str(cst.get("doctrine_name", "")).strip_edges()
	var side_i: int = int(cst.get("side", -1))
	var can_skip: bool = bool(cst.get("can_skip", true))
	var ckey: String = "%s|%d|%s|%s|%s|%d|%s" % [phase, beat, sp_name, sp_title, doc_name, side_i, str(can_skip)]
	if ckey == _last_cinematic_key:
		return
	_last_cinematic_key = ckey

	if _walkout_accent_bar != null:
		if side_i == 0:
			_walkout_accent_bar.color = PixelTheme.COL_GOLD
		elif side_i == 1:
			_walkout_accent_bar.color = PixelTheme.COL_SKY
		else:
			_walkout_accent_bar.color = PixelTheme.COL_AMBER

	if not sp_name.is_empty():
		var prefix: String = "VICTOR · " if phase == "outro" else ""
		_walkout_round_lbl.text = "%s%s" % [prefix, sp_name.to_upper()]
		_walkout_vs_lbl.text = sp_title if not sp_title.is_empty() else _walkout_default_vs
	else:
		_walkout_round_lbl.text = "MATCH CONCLUDED" if phase == "outro" else _walkout_default_round
		_walkout_vs_lbl.text = _walkout_default_vs

	if _walkout_doctrine_lbl != null:
		_walkout_doctrine_lbl.visible = not doc_name.is_empty()
		if not doc_name.is_empty():
			_walkout_doctrine_lbl.text = "[%s]" % doc_name

	if can_skip:
		if phase == "outro":
			_walkout_flavor_lbl.text = "Tap anywhere to skip outro"
		elif not _walkout_default_flavor.is_empty() and sp_name.is_empty():
			_walkout_flavor_lbl.text = "Tap anywhere to skip · %s" % _walkout_default_flavor
		else:
			_walkout_flavor_lbl.text = "Tap anywhere to skip"
	else:
		_walkout_flavor_lbl.text = _walkout_default_flavor


func _try_skip_active_cinematic() -> bool:
	if not _in_arena or _arena_node == null or not is_instance_valid(_arena_node):
		return false
	var cst: Dictionary = _get_arena_cinematic_state()
	var phase: String = str(cst.get("phase", "combat")).strip_edges().to_lower()
	var can_skip: bool = bool(cst.get("can_skip", true))
	if phase == "intro":
		if can_skip and _arena_node.has_method("skip_walkout"):
			_arena_node.skip_walkout()
			if _walkout_bar != null:
				_walkout_bar.visible = false
				_walkout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_last_cinematic_key = ""
		return true
	if phase == "outro":
		if can_skip and _arena_node.has_method("skip_outro"):
			_arena_node.call("skip_outro")
			if _walkout_bar != null:
				_walkout_bar.visible = false
				_walkout_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_last_cinematic_key = ""
		return true
	return false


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
	_decompose_mode_key(_selected_mode)
	var is_emp_clash: bool = (_selected_squad == "emp_clash")
	for sq_id_v in _squad_btns.keys():
		var sq_id: String = str(sq_id_v)
		var btn: Button = _squad_btns[sq_id] as Button
		var active: bool = (sq_id == _selected_squad)
		UITheme.style_button(btn, "primary" if active else "secondary", 13, 36.0)

	for fm_id_v in _format_btns.keys():
		var fm_id: String = str(fm_id_v)
		var fbtn: Button = _format_btns[fm_id] as Button
		var disable_fmt: bool = is_emp_clash and (fm_id != "skirmish")
		fbtn.disabled = disable_fmt
		var active_f: bool = (fm_id == _selected_format) and not disable_fmt
		UITheme.style_button(fbtn, "primary" if active_f else "secondary", 13, 36.0)

	for s_id_v in _stake_btns.keys():
		var s_id: String = str(s_id_v)
		var sbtn: Button = _stake_btns[s_id] as Button
		var active_s: bool = (s_id == _selected_stake)
		if s_id == "blood_feud":
			if active_s:
				UITheme.style_button(sbtn, "destructive", 13, 36.0)
				sbtn.add_theme_color_override("font_color", Color(1.0, 0.90, 0.88, 1.0))
			else:
				UITheme.style_button(sbtn, "secondary", 13, 36.0)
				sbtn.add_theme_color_override("font_color", Color(0.96, 0.50, 0.46))
		else:
			UITheme.style_button(sbtn, "primary" if active_s else "secondary", 13, 36.0)

	var stake: Dictionary = ColiseumSystem.get_stake_def(_selected_stake)
	var is_blood_feud: bool = (_selected_stake == "blood_feud")
	var tag: String = "LETHAL" if bool(stake["lethal"]) else "Safe"
	_stake_desc_lbl.text = "%s · %dg wager · %+.0f Devotion · %+.0f Dread" % [
		tag,
		int(stake["wager_gold"]),
		float(stake["devotion_delta"]),
		float(stake["dread_delta"]),
	]
	_stake_desc_lbl.add_theme_color_override("font_color", Color(1.0, 0.64, 0.60, 1.0) if is_blood_feud else PixelTheme.COL_TEXT)
	if _blood_feud_warn_panel != null:
		_blood_feud_warn_panel.visible = is_blood_feud

	var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
	var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, _kingdom_choices.size())]
	var roster_a: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_a)
	var roster_b: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_b)
	_hero_offset_a = posmod(_hero_offset_a, maxi(1, roster_a.size()))
	_hero_offset_b = posmod(_hero_offset_b, maxi(1, roster_b.size()))

	# WYSIWYG: build and store the exact bracket/roster that Enter Arena will launch!
	_drafted_preview_bracket = _build_bracket_for_params(
		_selected_mode, kid_a, kid_b, _selected_stake, _hero_offset_a, _hero_offset_b, _draft_seed
	)
	var preview_matches: Array = _drafted_preview_bracket.get("matches", []) as Array
	var m0: Dictionary = (preview_matches[0] as Dictionary) if not preview_matches.is_empty() else {}
	var ca: Dictionary = m0.get("fighter_a", roster_a[_hero_offset_a]) as Dictionary
	var cb: Dictionary = m0.get("fighter_b", roster_b[_hero_offset_b]) as Dictionary
	var team_a_prev: Array = m0.get("team_a", []) as Array
	var team_b_prev: Array = m0.get("team_b", []) as Array
	var syn_a: String = str(m0.get("synergy_a", ""))
	var syn_b: String = str(m0.get("synergy_b", ""))

	_populate_fighter_card(
		ca, _card_a_port, _card_a_bar, _card_a_name, _card_a_doctrine_panel,
		_card_a_doctrine_lbl, _card_a_meta, _card_a_squad_lbl,
		_hero_offset_a, roster_a.size(), team_a_prev, syn_a
	)
	_populate_fighter_card(
		cb, _card_b_port, _card_b_bar, _card_b_name, _card_b_doctrine_panel,
		_card_b_doctrine_lbl, _card_b_meta, _card_b_squad_lbl,
		_hero_offset_b, roster_b.size(), team_b_prev, syn_b
	)

	var is_auto_draft: bool = (_draft_mode == "auto")
	if _hero_row_a != null:
		_hero_row_a.visible = (not is_auto_draft) and (roster_a.size() > 1)
	if _hero_row_b != null:
		_hero_row_b.visible = (not is_auto_draft) and (roster_b.size() > 1)
	if _hero_prev_a != null:
		_hero_prev_a.disabled = is_auto_draft or (roster_a.size() <= 1)
	if _hero_next_a != null:
		_hero_next_a.disabled = is_auto_draft or (roster_a.size() <= 1)
	if _hero_prev_b != null:
		_hero_prev_b.disabled = is_auto_draft or (roster_b.size() <= 1)
	if _hero_next_b != null:
		_hero_next_b.disabled = is_auto_draft or (roster_b.size() <= 1)

	if _selected_mode == "1v1":
		_lobby_note_lbl.text = ""
		_lobby_note_lbl.visible = false
		if _lobby_ladder_wrap != null:
			_lobby_ladder_wrap.visible = false
	elif _selected_mode in ["2v2", "3v3", "4v4", "emp_clash"]:
		_lobby_note_lbl.visible = true
		var lbl_m: String = "4v4 Empire Clash" if _selected_mode == "emp_clash" else ("%s Skirmish" % _selected_mode.to_upper())
		_lobby_note_lbl.text = "%s · Tap Reroll to redraft" % lbl_m
		if _lobby_ladder_wrap != null:
			_lobby_ladder_wrap.visible = false
	elif _selected_mode in ["2v2_4", "2v2_8", "3v3_4", "3v3_8", "4v4_4", "4v4_8"]:
		_lobby_note_lbl.visible = true
		var mp: PackedStringArray = _selected_mode.split("_")
		_lobby_note_lbl.text = "%s %s-Team Knockout Cup" % [mp[0].to_upper(), mp[1]]
		_populate_ladder_widget(_lobby_ladder_pool, _drafted_preview_bracket)
	else:
		_lobby_note_lbl.visible = true
		if _selected_mode == "4emp":
			_lobby_note_lbl.text = "4-Team Knockout Cup"
		else:
			_lobby_note_lbl.text = "8-Team Grand Tournament"
		_populate_ladder_widget(_lobby_ladder_pool, _drafted_preview_bracket)
	_update_draft_btn_label()
	_refresh_pit_history()
	_apply_lobby_tab_visibility()


func _populate_fighter_card(
	ch: Dictionary,
	port: TextureRect,
	bar: ColorRect,
	name_l: Label,
	doctrine_panel: PanelContainer,
	doctrine_l: Label,
	meta_l: Label,
	squad_l: Label,
	hero_idx: int,
	roster_sz: int,
	team_list: Array,
	synergy_tag: String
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

	var doc_info: Dictionary = _get_fighter_doctrine_info(ch)
	var doc_name: String = str(doc_info.get("name", "Free Banner"))
	var doc_accent: Color = doc_info.get("accent", PixelTheme.COL_AMBER) as Color
	var doc_summary: String = str(doc_info.get("summary", ""))
	if doctrine_l != null:
		doctrine_l.text = doc_name
		doctrine_l.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT.lerp(doc_accent, 0.35))
		doctrine_l.tooltip_text = doc_summary if not doc_summary.is_empty() else doc_name
	if doctrine_panel != null:
		doctrine_panel.tooltip_text = doc_summary if not doc_summary.is_empty() else doc_name
		var dkey: String = "dark|" + doc_accent.to_html(false)
		if not _doctrine_style_cache.has(dkey):
			_doctrine_style_cache[dkey] = UITheme.make_mini_pill(8.0, 3.0)
		doctrine_panel.add_theme_stylebox_override("panel", _doctrine_style_cache[dkey] as StyleBox)

	var is_side_a_lbl: bool = (port == _card_a_port)
	var emp_step_lbl: Label = _card_a_emp_lbl if is_side_a_lbl else _card_b_emp_lbl
	var hero_step_lbl: Label = _card_a_hero_lbl if is_side_a_lbl else _card_b_hero_lbl
	if emp_step_lbl != null:
		emp_step_lbl.text = str(ch.get("kingdom_name", "Empire"))
	if hero_step_lbl != null:
		hero_step_lbl.text = ("Hero %d/%d" % [hero_idx + 1, roster_sz]) if roster_sz > 1 else "Champion"

	var relic_tag: String = " · Relic" if int(ch.get("relic_id", -1)) >= 0 else ""
	var syn_tag: String = " (Stand-in)" if bool(ch.get("is_synthetic", false)) else ""
	var q_badge: String = InconvenientPowers.format_badge(str(ch.get("quirk_id", "")))
	var q_short: String = str(ch.get("quirk_short", ""))
	var q_line: String = ("\n[%s] %s" % [q_badge, q_short]) if not q_badge.is_empty() else ""
	meta_l.text = "Lv.%d %s · %s%s\nHP %.0f · DMG %.0f · %dW-%dL%s%s" % [
		int(ch.get("level", 1)),
		str(ch.get("title", "Fighter")),
		str(ch.get("weapon_id", "sword")).capitalize(),
		syn_tag,
		float(ch.get("max_hp", 90.0)),
		float(ch.get("dmg", 12.0)),
		int(ch.get("arena_wins", 0)),
		int(ch.get("arena_losses", 0)),
		relic_tag,
		q_line,
	]

	if squad_l != null:
		if team_list.size() > 1:
			var member_parts: Array[String] = []
			for mv in team_list:
				if mv is Dictionary:
					var md: Dictionary = mv as Dictionary
					var mn: String = str(md.get("name", "Fighter")).strip_edges()
					var m_arch: String = str(ColiseumSystem.pick_archetype(md).get("label", "Fighter")).capitalize()
					member_parts.append("%s (%s)" % [mn, m_arch])
			var syn_suffix: String = (" · %s" % synergy_tag) if not synergy_tag.is_empty() else ""
			squad_l.text = "Drafted Squad%s: %s" % [syn_suffix, ", ".join(member_parts)]
			squad_l.visible = true
		else:
			squad_l.text = ""
			squad_l.visible = false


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
	_hud_a_trail_ratio = 1.0
	_hud_b_trail_ratio = 1.0
	_hud_a_fury_full = false
	_hud_b_fury_full = false
	if _pause_btn != null:
		_pause_btn.text = ">" if _arena_paused else "||"
		UITheme.style_button(_pause_btn, "primary" if _arena_paused else "secondary", UITheme.MIN_BUTTON_FONT, UITheme.BTN_MIN_H)
	_speed_btn.text = "%.0fx" % _speed_mult
	_update_target_btn_label()
	_refresh_hazard_highlights()
	_refresh_power_buttons()


func _update_target_btn_label() -> void:
	if _target_btn == null:
		return
	if _target_side == -2:
		_target_btn.text = "Aim: ALL"
		_target_btn.add_theme_color_override("font_color", Color(1.0, 0.48, 0.36))
	elif _target_side == 0:
		_target_btn.text = "Aim: ALLY"
		_target_btn.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
	else:
		_target_btn.text = "Aim: FOES"
		_target_btn.add_theme_color_override("font_color", Color(0.68, 0.92, 1.0))


func _style_god_slot_btn(btn: Button, is_armed: bool, on_cd: bool) -> void:
	if btn == null:
		return
	var state_k: String = "cooldown" if on_cd else ("armed" if is_armed else "normal")
	btn.add_theme_stylebox_override("normal", UITheme.make_god_slot(state_k, 8.0, 5.0))
	btn.add_theme_stylebox_override("hover", UITheme.make_god_slot("armed" if not on_cd else "cooldown", 8.0, 5.0))
	btn.add_theme_stylebox_override("pressed", UITheme.make_god_slot("armed", 8.0, 6.0))
	btn.add_theme_stylebox_override("disabled", UITheme.make_god_slot("cooldown", 8.0, 5.0))
	btn.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD if (is_armed and not on_cd) else (UITheme.COL_TEXT_BRIGHT if not on_cd else UITheme.COL_DISABLED_TEXT))


func _is_arena_beast_active() -> bool:
	return _arena_node != null and _arena_node.is_beast_active()


func _refresh_power_buttons() -> void:
	var cd_bless: float = float(_power_cooldowns.get("bless", 0.0))
	var cd_bolt: float = float(_power_cooldowns.get("lightning", 0.0))
	var cd_lava: float = float(_power_cooldowns.get("lava_vent", 0.0))
	var cd_beast: float = float(_power_cooldowns.get("unleash_beast", 0.0))
	var beast_on: bool = _is_arena_beast_active()
	var walkout_lock: bool = (_arena_node != null and int(_arena_node.get_hud_state().get("phase", 0)) == 1)

	if _bless_btn != null:
		var bl_dis: bool = walkout_lock or (cd_bless > 0.0)
		_bless_btn.disabled = bl_dis
		_bless_btn.text = ("%.1fs" % cd_bless) if cd_bless > 0.0 else "Bless"
		_style_god_slot_btn(_bless_btn, (not walkout_lock) and _armed_tap_hazard == "bless", bl_dis)
	if _bolt_btn != null:
		var bt_dis: bool = walkout_lock or (cd_bolt > 0.0)
		_bolt_btn.disabled = bt_dis
		_bolt_btn.text = ("%.1fs" % cd_bolt) if cd_bolt > 0.0 else "Storm"
		_style_god_slot_btn(_bolt_btn, (not walkout_lock) and _armed_tap_hazard == "lightning", bt_dis)
	if _lava_btn != null:
		var lv_dis: bool = walkout_lock or (cd_lava > 0.0)
		_lava_btn.disabled = lv_dis
		_lava_btn.text = ("%.1fs" % cd_lava) if cd_lava > 0.0 else "Magma"
		_style_god_slot_btn(_lava_btn, (not walkout_lock) and _armed_tap_hazard == "lava_vent", lv_dis)
	if _beast_btn != null:
		var b_dis: bool = walkout_lock or beast_on or (cd_beast > 0.0)
		_beast_btn.disabled = b_dis
		_beast_btn.text = "Active" if beast_on else (("%.1fs" % cd_beast) if cd_beast > 0.0 else "Beast")
		_style_god_slot_btn(_beast_btn, false, b_dis)


func _refresh_hazard_highlights() -> void:
	_refresh_power_buttons()


func _step_hp_damage_trails(dt: float) -> void:
	if _hud_a_hp != null and _hud_a_hp_trail != null:
		var ta: float = clampf(_hud_a_hp.value / maxf(1.0, _hud_a_hp.max_value), 0.0, 1.0)
		if ta >= _hud_a_trail_ratio:
			_hud_a_trail_ratio = ta
		else:
			_hud_a_trail_ratio = move_toward(_hud_a_trail_ratio, ta, dt * 0.42)
		_hud_a_hp_trail.anchor_left = 0.0
		_hud_a_hp_trail.anchor_right = _hud_a_trail_ratio
	if _hud_b_hp != null and _hud_b_hp_trail != null:
		var tb: float = clampf(_hud_b_hp.value / maxf(1.0, _hud_b_hp.max_value), 0.0, 1.0)
		if tb >= _hud_b_trail_ratio:
			_hud_b_trail_ratio = tb
		else:
			_hud_b_trail_ratio = move_toward(_hud_b_trail_ratio, tb, dt * 0.42)
		# Symmetrically mirror Team B trail from right edge inward!
		_hud_b_hp_trail.anchor_left = 1.0 - _hud_b_trail_ratio
		_hud_b_hp_trail.anchor_right = 1.0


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
		var fa_v: float = float(st.get("a_fury", 0.0))
		_hud_a_fury.value = fa_v
		var fa_full: bool = fa_v >= 95.0
		if fa_full != _hud_a_fury_full:
			_hud_a_fury_full = fa_full
			_hud_a_fury.add_theme_stylebox_override("fill", _fury_fill_max if fa_full else _fury_fill_norm)
	if _hud_b_fury != null:
		var fb_v: float = float(st.get("b_fury", 0.0))
		_hud_b_fury.value = fb_v
		var fb_full: bool = fb_v >= 95.0
		if fb_full != _hud_b_fury_full:
			_hud_b_fury_full = fb_full
			_hud_b_fury.add_theme_stylebox_override("fill", _fury_fill_max if fb_full else _fury_fill_norm)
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
				_tow_bar_a.visible = (ta_hp > 0.0)
				_tow_bar_a.self_modulate = ta_col.lightened(0.28)
				_tow_bar_a.size_flags_stretch_ratio = maxf(0.001, ta_hp)
			if _tow_bar_b != null:
				_tow_bar_b.visible = (tb_hp > 0.0)
				_tow_bar_b.self_modulate = tb_col.lightened(0.28)
				_tow_bar_b.size_flags_stretch_ratio = maxf(0.001, tb_hp)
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
	_refresh_power_buttons()


func _build_team_strips(parent: HBoxContainer, is_left: bool, out_arr: Array[Dictionary]) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.custom_minimum_size = Vector2(150.0, 0.0)
	vb.add_theme_constant_override("separation", 2)
	vb.visible = false
	parent.add_child(vb)
	out_arr.clear()
	# Only 3 squadmate strips (indices 1..3); slot-0 captain is already displayed in the top Captain HUD card!
	for _i in range(3):
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(150.0, 18.0)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_stylebox_override("panel", UITheme.make_mini_pill(6.0, 2.0))
		box.visible = false
		vb.add_child(box)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		var nm := Label.new()
		nm.custom_minimum_size = Vector2(58.0, 0.0)
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.add_theme_font_size_override("font_size", 12)
		nm.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(62.0, 7.0)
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
		var nm_parts: PackedStringArray = raw_nm.split(" ", false)
		var short_nm: String = "Unit"
		if nm_parts.size() >= 2 and nm_parts[1] in ["II", "III", "IV", "V", "VI", "VII", "VIII"]:
			short_nm = "%s %s" % [nm_parts[0], nm_parts[1]]
		elif not nm_parts.is_empty():
			short_nm = nm_parts[0]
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


func _hp_fill_for_tier(tier: int) -> StyleBox:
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


func _on_select_squad(sq_id: String) -> void:
	_selected_squad = sq_id.strip_edges().to_lower()
	if _selected_squad == "emp_clash":
		_selected_format = "skirmish"
	_selected_mode = _compose_mode_key(_selected_squad, _selected_format)
	_play_sfx("tap")
	_refresh_lobby()


func _on_select_format(fm_id: String) -> void:
	if _selected_squad == "emp_clash":
		_selected_format = "skirmish"
	else:
		_selected_format = fm_id.strip_edges().to_lower()
	_selected_mode = _compose_mode_key(_selected_squad, _selected_format)
	_play_sfx("tap")
	_refresh_lobby()


func _on_select_mode(m_id: String) -> void:
	_decompose_mode_key(m_id)
	_play_sfx("tap")
	_refresh_lobby()


func _on_select_stake(s_id: String) -> void:
	_selected_stake = s_id if ColiseumSystem.STAKES.has(s_id) else "relic_trophy"
	_play_sfx("tap")
	_refresh_lobby()


func _on_reroll_draft_pressed() -> void:
	_draft_seed += 1
	if not _kingdom_choices.is_empty():
		var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
		var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, _kingdom_choices.size())]
		var ra: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_a)
		var rb: Array[Dictionary] = ColiseumSystem.get_empire_fighters(_sim, kid_b)
		if ra.size() > 1:
			_hero_offset_a = posmod(_hero_offset_a + 1, ra.size())
		if rb.size() > 1:
			_hero_offset_b = posmod(_hero_offset_b + 1, rb.size())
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
	var has_bracket: bool = _is_tournament(_selected_mode)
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
		_lobby_tab_setup_btn.visible = allow_second_tab
		UITheme.style_button(_lobby_tab_setup_btn, "primary" if (not show_bracket) else "secondary", UITheme.MIN_BUTTON_FONT, 36.0)
	if _lobby_tab_bracket_btn != null:
		UITheme.style_button(_lobby_tab_bracket_btn, "primary" if show_bracket else "secondary", UITheme.MIN_BUTTON_FONT, UITheme.BTN_MIN_H)


func _update_draft_btn_label() -> void:
	if _draft_toggle_btn != null:
		_draft_toggle_btn.text = "Draft: Auto" if _draft_mode == "auto" else "Draft: Manual"


func _on_toggle_draft_mode() -> void:
	_draft_mode = "manual" if _draft_mode == "auto" else "auto"
	_update_draft_btn_label()
	draft_mode_changed.emit(_draft_mode)
	_play_sfx("tap")
	_refresh_lobby()


func _on_enter_arena_pressed() -> void:
	if _kingdom_choices.is_empty():
		_refresh_kingdom_choices()
	# WYSIWYG: launch the exact drafted roster & bracket shown in the lobby!
	if not _drafted_preview_bracket.is_empty() \
		and str(_drafted_preview_bracket.get("mode", "")) == _selected_mode \
		and str(_drafted_preview_bracket.get("stake_id", "")) == _selected_stake:
		_launch_prepared_bracket(_drafted_preview_bracket)
		return
	var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, _kingdom_choices.size())]
	var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, _kingdom_choices.size())]
	var built_b: Dictionary = _build_bracket_for_params(_selected_mode, kid_a, kid_b, _selected_stake, _hero_offset_a, _hero_offset_b, _draft_seed)
	_launch_prepared_bracket(built_b)


func _on_toggle_target() -> void:
	_target_scope_idx = (_target_scope_idx + 1) % 3
	if _target_scope_idx == 0:
		_target_side = 1 # ALL FOES (Team B)
	elif _target_scope_idx == 1:
		_target_side = -2 # ALL FIGHTERS
	else:
		_target_side = 0 # ALLIES (Team A)
	_update_target_btn_label()
	_play_sfx("tap")


func _on_toggle_pause() -> void:
	if not _in_arena or _arena_node == null or not is_instance_valid(_arena_node):
		return
	_arena_paused = not _arena_paused
	_arena_node.set_live_tick_enabled(not _arena_paused)
	if _pause_btn != null:
		_pause_btn.text = ">" if _arena_paused else "||"
		UITheme.style_button(_pause_btn, "primary" if _arena_paused else "secondary", UITheme.MIN_BUTTON_FONT, UITheme.BTN_MIN_H)
	if _ticker_lbl != null:
		if _arena_paused:
			_ticker_lbl.text = "Paused — tap > to resume"
			_ticker_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
			_ticker_hide_t = 999.0
		else:
			_ticker_lbl.text = "Resumed"
			_ticker_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
			_ticker_hide_t = 1.6
		if _ticker_panel != null:
			_ticker_panel.visible = true
	_play_sfx("tap")


func _on_toggle_speed() -> void:
	if _speed_mult < 1.5:
		_speed_mult = 2.0
	elif _speed_mult < 2.5:
		_speed_mult = 3.0
	else:
		_speed_mult = 1.0
	if _speed_btn != null:
		_speed_btn.text = "%.0fx" % _speed_mult
	if _arena_node != null and is_instance_valid(_arena_node):
		_arena_node.set_speed_mult(_speed_mult)
	_play_sfx("tap")


func _on_intervention_pressed(kind: String) -> void:
	if kind == "bless" or kind == "lightning" or kind == "lava_vent":
		_armed_tap_hazard = kind
		_refresh_hazard_highlights()
	if _arena_node == null or not is_instance_valid(_arena_node) or _arena_paused:
		return
	if float(_power_cooldowns.get(kind, 0.0)) > 0.0:
		return
	if kind == "unleash_beast" and _is_arena_beast_active():
		_refresh_power_buttons()
		return
	# Bless defaults to Team A unless player explicitly targets ALL (-2) or ALLIES (0)
	var eff_side: int = _target_side
	if kind == "bless" and _target_side == 1:
		eff_side = 0
	if _arena_node.trigger_intervention(kind, eff_side):
		_power_cooldowns[kind] = INTERVENTION_COOLDOWN
		_refresh_power_buttons()


func _on_stage_rect_gui_input(event: InputEvent) -> void:
	if not _in_arena or _arena_node == null or not is_instance_valid(_arena_node):
		return
	var tap_pos := Vector2(-1.0, -1.0)
	var is_tap: bool = false
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if te.pressed:
			tap_pos = te.position
			is_tap = true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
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

	if _try_skip_active_cinematic():
		if _stage_rect != null:
			_stage_rect.accept_event()
		return

	if _arena_paused:
		return
	if float(_power_cooldowns.get(_armed_tap_hazard, 0.0)) > 0.0:
		return

	var triggered: bool = false
	if _armed_tap_hazard == "bless":
		var bless_side: int = _target_side if (_target_side == -2 or _target_side == 0) else 0
		triggered = _arena_node.trigger_intervention("bless", bless_side, Vector2(-1.0, -1.0))
	else:
		var vp_pos: Vector2 = map_stage_touch_to_arena(tap_pos)
		var arena_pos: Vector2 = _arena_node.screen_to_arena_world(vp_pos) if _arena_node.has_method("screen_to_arena_world") else vp_pos
		triggered = _arena_node.trigger_intervention(_armed_tap_hazard, _target_side, arena_pos)
	if triggered:
		_power_cooldowns[_armed_tap_hazard] = INTERVENTION_COOLDOWN
		_refresh_power_buttons()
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
	_arena_paused = false
	_play_sfx("tap")
	_arena_node.fast_forward_to_finish(2400)


func _on_arena_intervention(_kind: String, _info: Dictionary) -> void:
	pass


func _on_arena_log_event(text: String, color: Color) -> void:
	if _ticker_lbl != null:
		_ticker_lbl.text = text
		_ticker_lbl.add_theme_color_override("font_color", color)
	var has_txt: bool = not text.strip_edges().is_empty()
	_ticker_hide_t = 2.4 if has_txt else 0.0
	if _ticker_panel != null:
		_ticker_panel.visible = has_txt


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
	var is_cup: bool = _is_active_bracket_tournament()
	var has_more_cup_bouts: bool = is_cup and not completed
	if _fallout_banner_rect != null:
		var vbt: AtlasTexture = UITheme.get_victory_banner_tex()
		_fallout_banner_rect.texture = vbt if vbt != null else UITheme.get_defeat_banner_tex()
	if completed:
		var champ: Dictionary = _bracket.get("champion", winner) as Dictionary
		if is_cup:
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

	# Solo auto-next fix: 4.5s countdown ONLY when in an active tournament cup with bouts remaining!
	_stats_expanded = false
	if _fallout_stats_panel != null:
		_fallout_stats_panel.visible = false
	if _rematch_btn != null:
		_rematch_btn.visible = not is_cup
	if _next_bout_btn != null:
		_next_bout_btn.visible = has_more_cup_bouts or (not is_cup)
		UITheme.style_button(_next_bout_btn, "primary" if has_more_cup_bouts else "secondary", UITheme.MIN_BUTTON_FONT, UITheme.BTN_MIN_H)
	if _pause_countdown_btn != null:
		_pause_countdown_btn.visible = has_more_cup_bouts
		_pause_countdown_btn.text = "Pause"
	if _pause_stats_btn != null:
		_pause_stats_btn.text = "Stats"
	_auto_next_paused = false
	if has_more_cup_bouts:
		_auto_next_active = true
		_auto_next_remaining = AUTO_NEXT_SECONDS
	else:
		_auto_next_active = false
		_auto_next_remaining = 0.0
	_refresh_countdown_label()


func _collect_unit_stats(summary: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var src_v: Variant = summary.get("unit_stats", null)
	if src_v is Array and not (src_v as Array).is_empty():
		for item in (src_v as Array):
			if item is Dictionary:
				out.append(item as Dictionary)
	elif _arena_node != null and is_instance_valid(_arena_node) and _arena_node.has_method("get_unit_stats"):
		var av: Variant = _arena_node.call("get_unit_stats")
		if av is Array:
			for item2 in (av as Array):
				if item2 is Dictionary:
					out.append(item2 as Dictionary)
	if out.is_empty():
		var sa: Dictionary = summary.get("stats_a", {}) as Dictionary
		var sb: Dictionary = summary.get("stats_b", {}) as Dictionary
		var w_side: int = int(summary.get("winner_side", 0))
		if not sa.is_empty():
			out.append({
				"name": str(sa.get("name", "Fighter A")),
				"fighter_id": "",
				"team": 0,
				"damage": int(sa.get("dmg", 0)),
				"kills": 1 if w_side == 0 else 0,
				"parries": int(sa.get("parries", 0)),
				"heals": int(sa.get("heals", 0)),
				"alive": (w_side == 0),
			})
		if not sb.is_empty():
			out.append({
				"name": str(sb.get("name", "Fighter B")),
				"fighter_id": "",
				"team": 1,
				"damage": int(sb.get("dmg", 0)),
				"kills": 1 if w_side == 1 else 0,
				"parries": int(sb.get("parries", 0)),
				"heals": int(sb.get("heals", 0)),
				"alive": (w_side == 1),
			})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: int = int(a.get("team", 0))
		var tb: int = int(b.get("team", 0))
		if ta != tb:
			return ta < tb
		return float(a.get("damage", 0.0)) > float(b.get("damage", 0.0))
	)
	return out


func _populate_stats_breakdown(summary: Dictionary) -> void:
	var rows_data: Array[Dictionary] = _collect_unit_stats(summary)
	for ri in range(_fallout_stats_rows.size()):
		var slot: Dictionary = _fallout_stats_rows[ri]
		var r_ctrl: HBoxContainer = slot["row"] as HBoxContainer
		if ri >= rows_data.size():
			r_ctrl.visible = false
			continue
		r_ctrl.visible = true
		var ud: Dictionary = rows_data[ri]
		var team_i: int = int(ud.get("team", 0))
		var alive_b: bool = bool(ud.get("alive", false))
		var l_nm: Label = slot["name"] as Label
		var l_tm: Label = slot["team"] as Label
		var l_dmg: Label = slot["dmg"] as Label
		var l_k: Label = slot["kills"] as Label
		var l_p: Label = slot["parries"] as Label
		var l_h: Label = slot["heals"] as Label
		var l_st: Label = slot["status"] as Label
		l_nm.text = str(ud.get("name", "Fighter"))
		l_nm.add_theme_color_override("font_color", PixelTheme.COL_TEXT if alive_b else PixelTheme.COL_MUTED)
		l_tm.text = "A" if team_i == 0 else "B"
		l_tm.add_theme_color_override("font_color", PixelTheme.COL_GOLD if team_i == 0 else PixelTheme.COL_SKY)
		l_dmg.text = "%d" % int(roundf(float(ud.get("damage", 0.0))))
		l_k.text = "%d" % int(ud.get("kills", 0))
		l_p.text = "%d" % int(ud.get("parries", 0))
		l_h.text = "%d" % int(roundf(float(ud.get("heals", 0.0))))
		l_st.text = "ALIVE" if alive_b else "K.O."
		l_st.add_theme_color_override("font_color", PixelTheme.COL_EMERALD if alive_b else PixelTheme.COL_CRIMSON)

	if _fallout_stats_lbl != null:
		var sa: Dictionary = summary.get("stats_a", {}) as Dictionary
		var sb: Dictionary = summary.get("stats_b", {}) as Dictionary
		if not sa.is_empty() or not sb.is_empty():
			_fallout_stats_lbl.text = "Crits: %d vs %d · Dodges: %d vs %d · Specials: %d vs %d" % [
				int(sa.get("crits", 0)),
				int(sb.get("crits", 0)),
				int(sa.get("dodges", 0)),
				int(sb.get("dodges", 0)),
				int(sa.get("specials", 0)),
				int(sb.get("specials", 0)),
			]
			_fallout_stats_lbl.visible = true
		else:
			_fallout_stats_lbl.visible = false


func _refresh_countdown_label() -> void:
	if _fallout_countdown_lbl == null:
		return
	var is_cup: bool = _is_active_bracket_tournament()
	var completed: bool = bool(_bracket.get("completed", true))
	if is_cup and not completed:
		if _auto_next_paused:
			_fallout_countdown_lbl.text = "Cup countdown paused — inspect stats or tap Next Bout Now"
		elif _auto_next_active:
			_fallout_countdown_lbl.text = "Next cup bout in %.1fs..." % _auto_next_remaining
		else:
			_fallout_countdown_lbl.text = ""
	elif is_cup and completed:
		_fallout_countdown_lbl.text = "Tournament complete — review Fight Stats or return to Lobby"
	else:
		_fallout_countdown_lbl.text = "Bout finished — tap Rematch, Fight Stats, or Return to Realm"


func _on_pause_countdown_pressed() -> void:
	if not _auto_next_active:
		return
	_play_sfx("tap")
	_auto_next_paused = not _auto_next_paused
	if _pause_countdown_btn != null:
		_pause_countdown_btn.text = "Resume" if _auto_next_paused else "Pause"
	_refresh_countdown_label()


func _on_pause_stats_pressed() -> void:
	_play_sfx("tap")
	if _auto_next_active and not _auto_next_paused:
		_auto_next_paused = true
		if _pause_countdown_btn != null:
			_pause_countdown_btn.text = "Resume"
	_stats_expanded = not _stats_expanded
	if _fallout_stats_panel != null:
		_fallout_stats_panel.visible = _stats_expanded
	if _pause_stats_btn != null:
		_pause_stats_btn.text = "Hide" if _stats_expanded else "Stats"
	_refresh_countdown_label()


func _on_rematch_pressed() -> void:
	_play_sfx("tap")
	_auto_next_active = false
	_auto_next_paused = false
	var stake_id_r: String = str(_last_launch_bracket_snapshot.get("stake_id", _selected_stake))
	if not _last_launch_bracket_snapshot.is_empty() and stake_id_r != "blood_feud":
		_launch_prepared_bracket(_last_launch_bracket_snapshot)
		return
	var kid_a: int = _kingdom_choices[posmod(_pick_idx_a, maxi(1, _kingdom_choices.size()))]
	var kid_b: int = _kingdom_choices[posmod(_pick_idx_b, maxi(1, _kingdom_choices.size()))]
	launch_bout(_selected_mode, kid_a, kid_b, _selected_stake, _hero_offset_a, _hero_offset_b)


func _launch_auto_next_bout() -> void:
	if not bool(_bracket.get("completed", true)):
		_start_current_bracket_match(true)
		return
	# Cycle to a fresh rival matchup when player explicitly taps Next Bout Now after a skirmish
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
