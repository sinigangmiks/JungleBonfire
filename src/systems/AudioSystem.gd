class_name AudioSystem
extends RefCounted

## Curated File-Backed Audio Director (v15.2.0).
## Replaces procedural AudioStreamWAV synthesis with 44.1kHz mono .ogg Vorbis assets:
## - Dedicated Music / SFX / SFX_L / SFX_R buses + idempotent Master soft limiter
## - Fixed 8-voice SFX pool with priority stealing, non-repeating variation pick,
##   subtle pitch/volume jitter, burst-debounce throttling, and bus-routed panning
## - Dual-deck crossfading music director (title, overworld, war, coliseum, victory)
## - Zoom-reactive looping ambience (wind, ocean, town) with smooth ducking

const POOL_SIZE: int = 8

const BUS_MUSIC: String = "Music"
const BUS_SFX: String = "SFX"
const BUS_SFX_L: String = "SFX_L"
const BUS_SFX_R: String = "SFX_R"

const PATH_MUSIC_PEACE_1: String = "res://assets/audio/music/overworld_peace_1.ogg"
const PATH_MUSIC_PEACE_2: String = "res://assets/audio/music/overworld_peace_2.ogg"
const PATH_MUSIC_WAR: String = "res://assets/audio/music/world_war.ogg"
const PATH_MUSIC_COLISEUM: String = "res://assets/audio/music/coliseum_battle_1.ogg"
const PATH_MUSIC_COLISEUM_2: String = "res://assets/audio/music/coliseum_battle_2.ogg"
const PATH_MUSIC_COLISEUM_FINAL: String = "res://assets/audio/music/coliseum_grand_final.ogg"
const PATH_MUSIC_VICTORY: String = "res://assets/audio/music/coliseum_victory.ogg"

const PATH_AMB_WIND: String = "res://assets/audio/ambience/amb_wind.ogg"
const PATH_AMB_OCEAN: String = "res://assets/audio/ambience/amb_ocean.ogg"
const PATH_AMB_TOWN: String = "res://assets/audio/ambience/amb_town.ogg"

const OVERWORLD_ROTATE_SEC: float = 150.0
const MUSIC_FADE_RATE: float = 1.85
const AMBIENCE_THROTTLE_MS: int = 80
const SILENT_DB: float = -60.0
const WORLD_EVENT_THROTTLE_MS: int = 1500
const MAX_CONCURRENT_WORLD_VOICES: int = 2
const DEFAULT_MAX_VOICES_PER_KEY: int = 2
const SINGLE_VOICE_SFX_KEYS: Dictionary = {
	"meteor": true,
	"lightning": true,
	"quake": true,
	"war_horn": true,
	"city_founded": true,
	"era_chime": true,
	"crowd_cheer": true,
	"crowd_gasp": true,
	"ko_boom": true,
	"bout_horn": true,
	"coliseum_victory": true,
}

## Per-SFX cooldowns (ms) to prevent overlapping spam and audio distortion.
const SFX_COOLDOWN_MS: Dictionary = {
	# UI SFX (80-120ms)
	"click": 90,
	"hover": 110,
	"tab": 100,
	"drawer_open": 120,
	"drawer_close": 120,
	"grasp_pick": 100,
	"grasp_drop": 100,
	"coin": 85,
	"save": 120,
	# Critical cues (200ms)
	"era_chime": 200,
	"ko_boom": 200,
	# World & combat SFX (250-400ms)
	"war_horn": 400,
	"city_founded": 380,
	"bless": 320,
	"quake": 380,
	"lightning": 350,
	"meteor": 350,
	"sword_hit": 320,
	"arrow_hit": 280,
	"bow_release": 300,
	"spell_cast": 300,
	"spell_hit": 320,
	"parry_clang": 350,
	"heavy_hit": 420,
	"lava_vent": 350,
	"crowd_cheer": 9000,
	"crowd_gasp": 3800,
	"crit_impact": 380,
	"dodge_whoosh": 350,
	"special_charge": 3500,
	"body_thud": 850,
	"walkout_confirm": 160,
	"ui_back": 100,
	"bout_horn": 350,
	"coliseum_victory": 400,
}

## World-event category SFX capped at MAX_CONCURRENT_WORLD_VOICES simultaneous voices.
const WORLD_EVENT_SFX: Dictionary = {
	"war_horn": true,
	"city_founded": true,
	"bless": true,
	"quake": true,
	"lightning": true,
	"meteor": true,
}

## Routine world chimes throttled to at most once per WORLD_EVENT_THROTTLE_MS at >2x speed.
const WORLD_SPEED_THROTTLED_SFX: Dictionary = {
	"city_founded": true,
	"bless": true,
	"quake": true,
	"war_horn": true,
}

## Maps canonical SFX keys to arrays of curated .ogg resource paths.
const SFX_MANIFEST: Dictionary = {
	# UI SFX
	"click": [
		"res://assets/audio/sfx/ui/click_1.ogg",
		"res://assets/audio/sfx/ui/click_2.ogg",
	],
	"hover": ["res://assets/audio/sfx/ui/hover.ogg"],
	"drawer_open": ["res://assets/audio/sfx/ui/drawer_open.ogg"],
	"drawer_close": ["res://assets/audio/sfx/ui/drawer_close.ogg"],
	"tab": ["res://assets/audio/sfx/ui/tab.ogg"],
	"coin": ["res://assets/audio/sfx/ui/coin.ogg"],
	"save": ["res://assets/audio/sfx/ui/save.ogg"],
	"era_chime": ["res://assets/audio/sfx/ui/era_chime.ogg"],
	"grasp_pick": ["res://assets/audio/sfx/ui/grasp_pick.ogg"],
	"grasp_drop": ["res://assets/audio/sfx/ui/grasp_drop.ogg"],
	# World SFX
	"meteor": ["res://assets/audio/sfx/world/meteor.ogg"],
	"lightning": ["res://assets/audio/sfx/world/lightning.ogg"],
	"quake": ["res://assets/audio/sfx/world/quake.ogg"],
	"bless": ["res://assets/audio/sfx/world/bless.ogg"],
	"war_horn": ["res://assets/audio/sfx/world/war_horn.ogg"],
	"city_founded": ["res://assets/audio/sfx/world/city_founded.ogg"],
	# Arena SFX
	"sword_hit": [
		"res://assets/audio/sfx/arena/sword_hit_1.ogg",
		"res://assets/audio/sfx/arena/sword_hit_2.ogg",
		"res://assets/audio/sfx/arena/sword_hit_3.ogg",
	],
	"heavy_hit": [
		"res://assets/audio/sfx/arena/heavy_hit_1.ogg",
		"res://assets/audio/sfx/arena/heavy_hit_2.ogg",
	],
	"parry_clang": [
		"res://assets/audio/sfx/arena/parry_clang_1.ogg",
		"res://assets/audio/sfx/arena/parry_clang_2.ogg",
	],
	"bow_release": [
		"res://assets/audio/sfx/arena/bow_release_1.ogg",
		"res://assets/audio/sfx/arena/bow_release_2.ogg",
	],
	"arrow_hit": [
		"res://assets/audio/sfx/arena/arrow_hit_1.ogg",
		"res://assets/audio/sfx/arena/arrow_hit_2.ogg",
	],
	"spell_cast": [
		"res://assets/audio/sfx/arena/spell_cast_1.ogg",
		"res://assets/audio/sfx/arena/spell_cast_2.ogg",
	],
	"spell_hit": [
		"res://assets/audio/sfx/arena/spell_hit_1.ogg",
		"res://assets/audio/sfx/arena/spell_hit_2.ogg",
	],
	"dodge_whoosh": ["res://assets/audio/sfx/arena/dodge_whoosh.ogg"],
	"crit_impact": ["res://assets/audio/sfx/arena/crit_impact.ogg"],
	"ko_boom": ["res://assets/audio/sfx/arena/ko_boom.ogg"],
	"bout_horn": ["res://assets/audio/sfx/arena/bout_horn.ogg"],
	"crowd_cheer": [
		"res://assets/audio/sfx/arena/crowd_cheer_1.ogg",
		"res://assets/audio/sfx/arena/crowd_cheer_2.ogg",
	],
	"crowd_gasp": ["res://assets/audio/sfx/arena/crowd_gasp.ogg"],
	"lava_vent": ["res://assets/audio/sfx/arena/lava_vent.ogg"],
	"special_charge": ["res://assets/audio/sfx/arena/special_charge.ogg"],
	"body_thud": ["res://assets/audio/sfx/arena/body_thud.ogg"],
	"walkout_confirm": ["res://assets/audio/sfx/ui/walkout_confirm.ogg"],
	"ui_back": ["res://assets/audio/sfx/ui/ui_back.ogg"],
}

## Legacy and convenience aliases mapped to canonical keys.
const SFX_ALIASES: Dictionary = {
	"tap": "click",
	"build": "city_founded",
	"hit": "sword_hit",
	"sword": "sword_hit",
	"heavy": "heavy_hit",
	"crit": "crit_impact",
	"parry": "parry_clang",
	"bow": "bow_release",
	"arrow": "arrow_hit",
	"spell": "spell_cast",
	"dodge": "dodge_whoosh",
	"ko": "ko_boom",
	"horn": "bout_horn",
	"cheer": "crowd_cheer",
	"gasp": "crowd_gasp",
	"lava": "lava_vent",
	"thunder": "lightning",
	"explosion": "meteor",
	"meteor_whistle": "meteor",
	"bloom": "bless",
	"portal": "spell_cast",
	"plague": "lava_vent",
	"dawn": "era_chime",
	"dusk": "era_chime",
	"upgrade": "coin",
	"victory": "coliseum_victory",
	"gameover": "war_horn",
	"alert": "war_horn",
	"war": "war_horn",
	"spore_burst": "lava_vent",
	"boss_roar": "war_horn",
}

## Priority tiers for voice stealing (0 = low, 1 = normal, 2 = medium-high, 3 = high).
const SFX_PRIORITY: Dictionary = {
	"hover": 0,
	"click": 0,
	"tab": 0,
	"drawer_open": 0,
	"drawer_close": 0,
	"grasp_pick": 0,
	"grasp_drop": 0,
	"sword_hit": 1,
	"arrow_hit": 1,
	"bow_release": 1,
	"dodge_whoosh": 1,
	"spell_cast": 1,
	"spell_hit": 1,
	"parry_clang": 1,
	"heavy_hit": 1,
	"body_thud": 1,
	"special_charge": 2,
	"walkout_confirm": 1,
	"ui_back": 0,
	"lava_vent": 1,
	"crowd_gasp": 1,
	"coin": 1,
	"save": 1,
	"crit_impact": 2,
	"crowd_cheer": 2,
	"bless": 2,
	"quake": 2,
	"city_founded": 2,
	"ko_boom": 3,
	"bout_horn": 3,
	"war_horn": 3,
	"lightning": 3,
	"meteor": 3,
	"era_chime": 3,
	"coliseum_victory": 3,
}

var muted: bool = false
var music_enabled: bool = true
var sfx_enabled: bool = true
var music_volume: float = 0.75
var sfx_volume: float = 0.85
var sim_speed: float = 1.0

var _sfx_groups: Dictionary = {}
var _music_streams: Dictionary = {}
var _last_variant_idx: Dictionary = {}
var _last_play_ms: Dictionary = {}
var cooldown_blocked_count: int = 0
var _last_world_event_ms: int = -WORLD_EVENT_THROTTLE_MS

var _players: Array[AudioStreamPlayer] = []
var _player_priorities: Array[int] = []
var _player_start_ms: Array[int] = []
var _player_is_world_event: Array[bool] = []
var _player_canon_key: Array[String] = []

var _music_a: AudioStreamPlayer = null
var _music_b: AudioStreamPlayer = null
var _music_active_is_a: bool = true
var _music_gain_a: float = 0.0
var _music_gain_b: float = 0.0
var _music_target_a: float = 0.0
var _music_target_b: float = 0.0
var _music_crossfade_gen: int = 0
var _music_duck_db: float = 0.0
var _music_duck_remaining: float = 0.0
var _music_duck_end_msec: int = 0
var _music_context: String = ""
var _last_overworld_idx: int = -1
var _overworld_elapsed: float = 0.0

var _amb_wind: AudioStreamPlayer = null
var _amb_ocean: AudioStreamPlayer = null
var _amb_town: AudioStreamPlayer = null
var _amb_target_wind_db: float = SILENT_DB
var _amb_target_ocean_db: float = SILENT_DB
var _amb_target_town_db: float = SILENT_DB
var _amb_last_update_ms: int = -1000
var _amb_muted_override: bool = false

var _dip_active: bool = false
var _dip_db: float = 0.0
var _dip_remaining: float = 0.0
var _dip_end_msec: int = 0

var _rng_state: int = 987654321
var _attached: bool = false

static var _configured_loops: Dictionary = {}


func _init() -> void:
	_load_all_streams()


func attach(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if _attached and not _players.is_empty() and is_instance_valid(_players[0]) and _players[0].get_parent() == parent:
		return
	if _sfx_groups.is_empty() or _music_streams.is_empty():
		_load_all_streams()
	_ensure_audio_buses()
	_apply_bus_states()
	_attached = true

	_players.clear()
	_player_priorities.clear()
	_player_start_ms.clear()
	_player_is_world_event.clear()
	_player_canon_key.clear()
	_last_play_ms.clear()
	_last_world_event_ms = -WORLD_EVENT_THROTTLE_MS

	for i in range(POOL_SIZE):
		var sfx_name: String = "SfxPlayer%d" % i
		var p: AudioStreamPlayer = _get_or_create_player(parent, sfx_name, BUS_SFX)
		_players.append(p)
		_player_priorities.append(0)
		_player_start_ms.append(0)
		_player_is_world_event.append(false)
		_player_canon_key.append("")

	_music_a = _create_music_player(parent, "MusicDeckA")
	_music_b = _create_music_player(parent, "MusicDeckB")
	_music_active_is_a = true
	_music_gain_a = 0.0
	_music_gain_b = 0.0
	_music_target_a = 0.0
	_music_target_b = 0.0

	_amb_wind = _create_amb_player(parent, "AmbWind", PATH_AMB_WIND, SILENT_DB)
	_amb_ocean = _create_amb_player(parent, "AmbOcean", PATH_AMB_OCEAN, SILENT_DB)
	_amb_town = _create_amb_player(parent, "AmbTown", PATH_AMB_TOWN, SILENT_DB)
	_amb_target_wind_db = SILENT_DB
	_amb_target_ocean_db = SILENT_DB
	_amb_target_town_db = SILENT_DB

	if not _music_context.is_empty():
		var saved_ctx: String = _music_context
		_music_context = ""
		set_music_context(saved_ctx)


func shutdown() -> void:
	for p: AudioStreamPlayer in _players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	_players.clear()
	_player_priorities.clear()
	_player_start_ms.clear()
	_player_is_world_event.clear()
	_player_canon_key.clear()

	for mp: AudioStreamPlayer in [_music_a, _music_b]:
		if mp != null and is_instance_valid(mp):
			mp.stop()
			mp.stream = null
	_music_a = null
	_music_b = null
	_music_gain_a = 0.0
	_music_gain_b = 0.0
	_music_target_a = 0.0
	_music_target_b = 0.0
	_music_crossfade_gen += 1
	_music_duck_db = 0.0
	_music_duck_remaining = 0.0
	_music_duck_end_msec = 0
	_music_context = ""
	_last_overworld_idx = -1
	_overworld_elapsed = 0.0

	for ap: AudioStreamPlayer in [_amb_wind, _amb_ocean, _amb_town]:
		if ap != null and is_instance_valid(ap):
			ap.stop()
			ap.stream = null
	_amb_wind = null
	_amb_ocean = null
	_amb_town = null
	_amb_target_wind_db = SILENT_DB
	_amb_target_ocean_db = SILENT_DB
	_amb_target_town_db = SILENT_DB
	_amb_last_update_ms = -1000
	_amb_muted_override = false

	_dip_active = false
	_dip_db = 0.0
	_dip_remaining = 0.0
	_dip_end_msec = 0

	_sfx_groups.clear()
	_music_streams.clear()
	_last_variant_idx.clear()
	_last_play_ms.clear()
	_configured_loops.clear()
	_last_world_event_ms = -WORLD_EVENT_THROTTLE_MS
	sim_speed = 1.0
	_attached = false


static func _ensure_audio_buses() -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		var has_limiter: bool = false
		var eff_count: int = AudioServer.get_bus_effect_count(master_idx)
		for i in range(eff_count):
			if AudioServer.get_bus_effect(master_idx, i) is AudioEffectLimiter:
				has_limiter = true
				break
		if not has_limiter:
			var limiter := AudioEffectLimiter.new()
			limiter.ceiling_db = -1.0
			limiter.threshold_db = -6.0
			AudioServer.add_bus_effect(master_idx, limiter)

	_ensure_bus(BUS_MUSIC, "Master")
	_ensure_bus(BUS_SFX, "Master")
	_ensure_panned_bus(BUS_SFX_L, BUS_SFX, -0.62)
	_ensure_panned_bus(BUS_SFX_R, BUS_SFX, 0.62)


static func _ensure_bus(bus_name: String, send_to: String) -> int:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, send_to)
	return idx


static func _ensure_panned_bus(bus_name: String, send_to: String, pan_val: float) -> int:
	var idx: int = _ensure_bus(bus_name, send_to)
	var has_panner: bool = false
	var eff_count: int = AudioServer.get_bus_effect_count(idx)
	for i in range(eff_count):
		if AudioServer.get_bus_effect(idx, i) is AudioEffectPanner:
			has_panner = true
			break
	if not has_panner:
		var panner := AudioEffectPanner.new()
		panner.pan = clampf(pan_val, -1.0, 1.0)
		AudioServer.add_bus_effect(idx, panner)
	return idx


func _apply_bus_states() -> void:
	var music_idx: int = AudioServer.get_bus_index(BUS_MUSIC)
	if music_idx >= 0:
		AudioServer.set_bus_volume_db(music_idx, linear_to_db(maxf(music_volume, 0.0001)))
		AudioServer.set_bus_mute(music_idx, muted or (not music_enabled) or music_volume <= 0.0001)
	var sfx_idx: int = AudioServer.get_bus_index(BUS_SFX)
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(maxf(sfx_volume, 0.0001)))
		AudioServer.set_bus_mute(sfx_idx, muted or (not sfx_enabled) or sfx_volume <= 0.0001)


func _load_all_streams() -> void:
	_sfx_groups.clear()
	_music_streams.clear()

	for key_var in SFX_MANIFEST.keys():
		var key: String = str(key_var)
		var paths: Array = SFX_MANIFEST[key_var] as Array
		var loaded: Array[AudioStream] = []
		for path_var in paths:
			var path: String = str(path_var)
			var stream: AudioStream = _load_stream_safe(path, false)
			if stream != null:
				loaded.append(stream)
		if not loaded.is_empty():
			_sfx_groups[key] = loaded

	_music_streams["overworld_peace_1"] = _load_stream_safe(PATH_MUSIC_PEACE_1, true)
	_music_streams["overworld_peace_2"] = _load_stream_safe(PATH_MUSIC_PEACE_2, true)
	_music_streams["world_war"] = _load_stream_safe(PATH_MUSIC_WAR, true)
	_music_streams["coliseum_battle_1"] = _load_stream_safe(PATH_MUSIC_COLISEUM, true)
	_music_streams["coliseum_battle_2"] = _load_stream_safe(PATH_MUSIC_COLISEUM_2, true)
	_music_streams["coliseum_grand_final"] = _load_stream_safe(PATH_MUSIC_COLISEUM_FINAL, true)
	_music_streams["coliseum_victory"] = _load_stream_safe(PATH_MUSIC_VICTORY, true)

	# Provide a non-looping one-shot copy for SFX cue "victory" -> "coliseum_victory"
	var vic_music: AudioStream = _music_streams.get("coliseum_victory", null) as AudioStream
	if vic_music is AudioStreamOggVorbis:
		var vic_sfx: AudioStreamOggVorbis = vic_music.duplicate() as AudioStreamOggVorbis
		if vic_sfx != null:
			vic_sfx.loop = false
			var vic_arr: Array[AudioStream] = [vic_sfx]
			_sfx_groups["coliseum_victory"] = vic_arr


func _load_stream_safe(path: String, loop_enabled: bool) -> AudioStream:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res: AudioStream = load(path) as AudioStream
	if res == null:
		return null
	if loop_enabled and (res is AudioStreamOggVorbis):
		# Configure loop ONCE — avoid mutating a shared Resource while a player reads it.
		if not _configured_loops.has(path):
			_configured_loops[path] = true
			(res as AudioStreamOggVorbis).loop = true
	return res


func _get_or_create_player(parent: Node, node_name: String, bus_name: String) -> AudioStreamPlayer:
	var existing: Node = parent.get_node_or_null(NodePath(node_name))
	if existing is AudioStreamPlayer and is_instance_valid(existing):
		var ep: AudioStreamPlayer = existing as AudioStreamPlayer
		ep.stop()
		ep.bus = bus_name
		return ep
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name
	parent.add_child(p)
	return p


func _create_music_player(parent: Node, node_name: String) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = _get_or_create_player(parent, node_name, BUS_MUSIC)
	p.volume_db = SILENT_DB
	return p


func _create_amb_player(parent: Node, node_name: String, path: String, vol_db: float) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = _get_or_create_player(parent, node_name, BUS_SFX)
	p.volume_db = vol_db
	var s: AudioStream = _load_stream_safe(path, true)
	p.stream = s
	# Lazy-start inside _step_ambience_players() only when target volume rises above silence.
	return p


func set_music_context(ctx: String) -> void:
	var norm: String = ctx.strip_edges().to_lower()
	if norm.is_empty():
		return
	var same_ctx: bool = (norm == _music_context)
	if same_ctx and norm != "overworld":
		return
	if same_ctx and norm == "overworld" and _overworld_elapsed < OVERWORLD_ROTATE_SEC:
		return

	var target_key: String = ""
	match norm:
		"title":
			target_key = "overworld_peace_1"
		"overworld":
			_overworld_elapsed = 0.0
			var next_idx: int = 0 if _last_overworld_idx != 0 else 1
			if _last_overworld_idx == -1:
				next_idx = 0 if _rand01() < 0.5 else 1
			var candidate: String = "overworld_peace_1" if next_idx == 0 else "overworld_peace_2"
			if _music_streams.get(candidate, null) == null:
				next_idx = 1 - next_idx
				candidate = "overworld_peace_1" if next_idx == 0 else "overworld_peace_2"
			_last_overworld_idx = next_idx
			target_key = candidate
		"war":
			target_key = "world_war"
		"coliseum":
			target_key = "coliseum_battle_2" if (_rand01() < 0.5 and _music_streams.get("coliseum_battle_2", null) != null) else "coliseum_battle_1"
		"coliseum_2":
			target_key = "coliseum_battle_2" if _music_streams.get("coliseum_battle_2", null) != null else "coliseum_battle_1"
		"coliseum_final":
			target_key = "coliseum_grand_final" if _music_streams.get("coliseum_grand_final", null) != null else "coliseum_battle_1"
		"victory":
			target_key = "coliseum_victory"
		_:
			return

	_music_context = norm
	var next_stream: AudioStream = _music_streams.get(target_key, null) as AudioStream
	if next_stream == null:
		return
	if _music_a == null or _music_b == null:
		return
	if not is_instance_valid(_music_a) or not is_instance_valid(_music_b):
		return

	var cur_player: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	if cur_player.stream == next_stream and cur_player.playing:
		if _music_active_is_a:
			_music_target_a = 1.0
			_music_target_b = 0.0
		else:
			_music_target_a = 0.0
			_music_target_b = 1.0
		return

	# Enforce strict single-track crossfade ownership: if a prior crossfade was still active,
	# hard-stop the stale outgoing deck before starting the new incoming stream.
	_music_crossfade_gen += 1
	_music_duck_db = 0.0
	_music_duck_remaining = 0.0
	_music_duck_end_msec = 0
	var prev_deck: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	var other_deck: AudioStreamPlayer = _music_b if _music_active_is_a else _music_a
	if other_deck != null and is_instance_valid(other_deck) and other_deck.playing:
		other_deck.stop()
		other_deck.volume_db = SILENT_DB
	_music_active_is_a = not _music_active_is_a
	var incoming: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
	incoming.stream = next_stream
	incoming.volume_db = SILENT_DB
	if _music_active_is_a:
		_music_gain_a = 0.0
		_music_target_a = 1.0
		_music_target_b = 0.0
		_music_gain_b = minf(_music_gain_b, 0.45 if (prev_deck != null and prev_deck.playing) else 0.0)
	else:
		_music_gain_b = 0.0
		_music_target_a = 0.0
		_music_target_b = 1.0
		_music_gain_a = minf(_music_gain_a, 0.45 if (prev_deck != null and prev_deck.playing) else 0.0)

	if not muted and music_enabled:
		incoming.stream_paused = false
		incoming.play()


func set_music_duck(duck_db: float = -4.0, duration_sec: float = 0.45) -> void:
	_music_duck_db = clampf(duck_db, -18.0, 0.0)
	_music_duck_remaining = clampf(duration_sec, 0.05, 5.0)
	_music_duck_end_msec = Time.get_ticks_msec() + int(round(_music_duck_remaining * 1000.0))


func reset_music_duck() -> void:
	_music_duck_db = 0.0
	_music_duck_remaining = 0.0
	_music_duck_end_msec = 0


func get_active_music_count() -> int:
	var cnt: int = 0
	for mp: AudioStreamPlayer in [_music_a, _music_b]:
		if mp != null and is_instance_valid(mp) and mp.playing:
			cnt += 1
	return cnt


func get_music_crossfade_gen() -> int:
	return _music_crossfade_gen


func get_active_sfx_count_for_key(id: String) -> int:
	var canon: String = str(SFX_ALIASES.get(id, id))
	var cnt: int = 0
	for i in range(mini(_players.size(), _player_canon_key.size())):
		var p: AudioStreamPlayer = _players[i]
		if p != null and is_instance_valid(p) and p.playing and _player_canon_key[i] == canon:
			cnt += 1
	return cnt


func update_world_ambience(zoom_tier: float, water_ratio: float, city_proximity: float, is_muted: bool = false, weather_state: int = 0, is_night: bool = false) -> void:
	var now_ms: int = Time.get_ticks_msec()
	if is_muted == _amb_muted_override and (now_ms - _amb_last_update_ms) < AMBIENCE_THROTTLE_MS:
		return
	_amb_last_update_ms = now_ms
	_amb_muted_override = is_muted

	if is_muted or muted or not sfx_enabled:
		_amb_target_wind_db = SILENT_DB
		_amb_target_ocean_db = SILENT_DB
		_amb_target_town_db = SILENT_DB
		return

	var z: float = clampf(zoom_tier, 0.0, 2.5)
	var wr: float = clampf(water_ratio, 0.0, 1.0)
	var cp: float = clampf(city_proximity, 0.0, 1.0)
	var ws: int = clampi(weather_state, 0, 5)

	# Soft wind prominent at Atlas zoom, audibly swelling during rainstorms / blizzards / snow
	var wind_amt: float = clampf((0.85 - z) / 0.55, 0.12, 1.0) if z < 0.75 else 0.10
	var weather_wind_boost: float = 5.5 if ws == 1 else (3.0 if ws == 2 else (4.0 if ws == 4 else (1.5 if ws == 3 else 0.0)))
	var night_wind_delta: float = -2.0 if is_night else 0.0
	_amb_target_wind_db = clampf(lerpf(-34.0, -17.0, wind_amt) + weather_wind_boost + night_wind_delta, SILENT_DB, -12.0)

	# Ocean surf proportional to visible water ratio (gentle swell in storms)
	if wr > 0.04:
		var storm_surf_boost: float = 2.0 if (ws == 1 or ws == 4) else 0.0
		_amb_target_ocean_db = clampf(lerpf(-36.0, -16.5, pow(wr, 0.72)) + storm_surf_boost, SILENT_DB, -13.0)
	else:
		_amb_target_ocean_db = SILENT_DB

	# Faint town murmur when zoomed into cities (softens at night)
	var close_factor: float = clampf((z - 0.65) / 0.75, 0.0, 1.0)
	var town_amt: float = cp * close_factor
	if town_amt > 0.04:
		var night_town_delta: float = -5.5 if is_night else 0.0
		_amb_target_town_db = clampf(lerpf(-38.0, -18.5, town_amt) + night_town_delta, SILENT_DB, -16.0)
	else:
		_amb_target_town_db = SILENT_DB


func update_ambience(phase: int, weather: int, dt: float) -> void:
	if muted or not sfx_enabled:
		return
	var is_night: bool = (phase == GameConstants.DayPhase.NIGHT)
	var rain_on: bool = (weather != GameConstants.Weather.CLEAR)
	_amb_target_wind_db = -15.0 if weather == GameConstants.Weather.MONSOON else (-19.0 if rain_on else (-26.0 if is_night else -29.0))
	if _amb_target_ocean_db < -34.0:
		_amb_target_ocean_db = -30.0 if rain_on else SILENT_DB
	_amb_target_town_db = -31.0 if is_night else -26.0
	var step: float = clampf(maxf(0.0, dt) * 2.0, 0.0, 1.0)
	_step_ambience_players(step, _dip_db if _dip_active else 0.0)


func update_weather_mix(weather_state: int, camera_zoom: float, is_night: bool) -> void:
	if _dip_active and Time.get_ticks_msec() >= _dip_end_msec:
		_dip_active = false
		_dip_db = 0.0
		_dip_remaining = 0.0
	if muted or not sfx_enabled:
		return
	var st: int = clampi(weather_state, 0, 5)
	var z_norm: float = clampf((camera_zoom - 0.35) / 1.45, 0.0, 1.0)
	var atlas_wind_boost: float = lerpf(4.0, -5.0, z_norm)
	var storm_boost: float = 5.5 if st == 1 else (3.0 if st == 2 else (1.5 if st == 4 else 0.0))
	var night_soft: float = -2.0 if is_night else 0.0
	_amb_target_wind_db = clampf(-24.0 + atlas_wind_boost + storm_boost + night_soft, SILENT_DB, -11.0)
	_step_ambience_players(0.14, _dip_db if _dip_active else 0.0)


func trigger_impact_dip(duration_sec: float = 0.28, dip_db: float = -8.0) -> void:
	var dur: float = clampf(duration_sec, 0.05, 3.0)
	_dip_active = true
	_dip_remaining = dur
	_dip_db = clampf(dip_db, -24.0, 0.0)
	_dip_end_msec = Time.get_ticks_msec() + int(round(dur * 1000.0))
	if muted or not sfx_enabled:
		return
	_step_ambience_players(1.0, _dip_db)


func tick_audio(dt: float) -> void:
	var cdt: float = maxf(0.0, dt)
	if _dip_active:
		_dip_remaining = maxf(0.0, _dip_remaining - cdt)
		if _dip_remaining <= 0.0 or Time.get_ticks_msec() >= _dip_end_msec:
			_dip_active = false
			_dip_db = 0.0
			_dip_remaining = 0.0

	if _music_duck_remaining > 0.0 or _music_duck_db < 0.0:
		_music_duck_remaining = maxf(0.0, _music_duck_remaining - cdt)
		if _music_duck_remaining <= 0.0 or Time.get_ticks_msec() >= _music_duck_end_msec:
			_music_duck_db = 0.0
			_music_duck_remaining = 0.0
			_music_duck_end_msec = 0

	if not muted and music_enabled:
		if _music_context == "overworld":
			_overworld_elapsed += cdt
			if _overworld_elapsed >= OVERWORLD_ROTATE_SEC:
				set_music_context("overworld")

		var fade_step: float = cdt * MUSIC_FADE_RATE
		_music_gain_a = move_toward(_music_gain_a, _music_target_a, fade_step)
		_music_gain_b = move_toward(_music_gain_b, _music_target_b, fade_step)
		var music_dip_db: float = ((_dip_db * 0.65) if _dip_active else 0.0) + _music_duck_db
		_apply_music_deck(_music_a, _music_gain_a, music_dip_db)
		_apply_music_deck(_music_b, _music_gain_b, music_dip_db)

	if not muted and sfx_enabled:
		var amb_step: float = clampf(cdt * 3.5, 0.0, 1.0)
		_step_ambience_players(amb_step, _dip_db if _dip_active else 0.0)


func _apply_music_deck(player: AudioStreamPlayer, gain: float, dip_db: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if gain <= 0.001:
		player.volume_db = SILENT_DB
		if player.playing:
			player.stop()
		return
	if player.stream != null and not player.playing:
		player.stream_paused = false
		player.play()
	player.volume_db = clampf(linear_to_db(maxf(gain, 0.0001)) + dip_db, SILENT_DB, 6.0)


func _step_ambience_players(step: float, dip_off: float) -> void:
	var targets: Array[float] = [_amb_target_wind_db, _amb_target_ocean_db, _amb_target_town_db]
	var nodes: Array[AudioStreamPlayer] = [_amb_wind, _amb_ocean, _amb_town]
	for i in range(3):
		var ap: AudioStreamPlayer = nodes[i]
		if ap == null or not is_instance_valid(ap) or ap.stream == null:
			continue
		var tgt: float = clampf(targets[i] + dip_off, SILENT_DB, 6.0)
		if tgt <= SILENT_DB + 1.0 and ap.volume_db <= SILENT_DB + 1.5:
			ap.volume_db = SILENT_DB
			if ap.playing:
				ap.stop()
			continue
		if not ap.playing:
			ap.stream_paused = false
			ap.play()
		ap.volume_db = lerpf(ap.volume_db, tgt, step)


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	_apply_bus_states()
	if not music_enabled:
		for mp: AudioStreamPlayer in [_music_a, _music_b]:
			if mp != null and is_instance_valid(mp):
				mp.stream_paused = true
	elif not muted:
		var active: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
		if active != null and is_instance_valid(active) and active.stream != null:
			active.stream_paused = false
			if not active.playing:
				active.play()


func _resume_active_ambience() -> void:
	if _amb_muted_override:
		return
	var targets: Array[float] = [_amb_target_wind_db, _amb_target_ocean_db, _amb_target_town_db]
	var nodes: Array[AudioStreamPlayer] = [_amb_wind, _amb_ocean, _amb_town]
	for i in range(3):
		var ap: AudioStreamPlayer = nodes[i]
		if ap == null or not is_instance_valid(ap) or ap.stream == null:
			continue
		if targets[i] > SILENT_DB + 1.0:
			ap.stream_paused = false
			if not ap.playing:
				ap.play()
		else:
			ap.volume_db = SILENT_DB
			ap.stream_paused = false
			if ap.playing:
				ap.stop()


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	_apply_bus_states()
	if not sfx_enabled:
		for p: AudioStreamPlayer in _players:
			if p != null and is_instance_valid(p) and p.playing:
				p.stop()
		for ap: AudioStreamPlayer in [_amb_wind, _amb_ocean, _amb_town]:
			if ap != null and is_instance_valid(ap):
				ap.stream_paused = true
	elif not muted:
		_resume_active_ambience()


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_bus_states()
	if music_enabled and not muted and music_volume > 0.0001:
		var active: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
		if active != null and is_instance_valid(active) and active.stream != null and active.stream_paused:
			active.stream_paused = false
			if not active.playing:
				active.play()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_bus_states()


func set_muted(m: bool) -> void:
	muted = m
	_apply_bus_states()
	if muted:
		for p: AudioStreamPlayer in _players:
			if p != null and is_instance_valid(p) and p.playing:
				p.stop()
		for mp: AudioStreamPlayer in [_music_a, _music_b]:
			if mp != null and is_instance_valid(mp):
				mp.stream_paused = true
		for ap: AudioStreamPlayer in [_amb_wind, _amb_ocean, _amb_town]:
			if ap != null and is_instance_valid(ap):
				ap.stream_paused = true
	else:
		if music_enabled:
			var active: AudioStreamPlayer = _music_a if _music_active_is_a else _music_b
			if active != null and is_instance_valid(active) and active.stream != null:
				active.stream_paused = false
				if not active.playing:
					active.play()
		if sfx_enabled:
			_resume_active_ambience()


func set_sim_speed(spd: float) -> void:
	sim_speed = maxf(0.0, spd)


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func reset_cooldowns() -> void:
	_last_play_ms.clear()
	cooldown_blocked_count = 0


func play(sfx_name: String, vol_db: float = -8.0) -> void:
	play_sfx(sfx_name, 0.0, vol_db)


func play_sfx(id: String, pan: float = 0.0, vol_db: float = 0.0, force: bool = false) -> void:
	if muted or not sfx_enabled or id.is_empty() or _players.is_empty():
		return
	var canon: String = str(SFX_ALIASES.get(id, id))
	if not _sfx_groups.has(canon):
		return
	var group: Array = _sfx_groups[canon] as Array
	if group.is_empty():
		return

	var now_ms: int = Time.get_ticks_msec()
	var cooldown_ms: int = int(SFX_COOLDOWN_MS.get(canon, 250))
	if (not force) and _last_play_ms.has(canon) and (now_ms - int(_last_play_ms[canon])) < cooldown_ms:
		cooldown_blocked_count += 1
		return

	var is_world_event: bool = WORLD_EVENT_SFX.has(canon)
	# At high sim speeds (>2x), allow critical era_chime/ko_boom normally,
	# but throttle routine world chimes unless >= 1.5s elapsed since last world-event SFX.
	if sim_speed > 2.0 and WORLD_SPEED_THROTTLED_SFX.has(canon):
		if (now_ms - _last_world_event_ms) < WORLD_EVENT_THROTTLE_MS:
			cooldown_blocked_count += 1
			return

	# Cap concurrent voices per key so simultaneous disasters/builds/hits never stack into mud.
	var key_cap: int = 1 if SINGLE_VOICE_SFX_KEYS.has(canon) else DEFAULT_MAX_VOICES_PER_KEY
	if (not force) and get_active_sfx_count_for_key(canon) >= key_cap:
		cooldown_blocked_count += 1
		return

	# Cap concurrent world-tier SFX voices (max 2 playing simultaneously); force evicts oldest.
	if is_world_event:
		var active_world_voices: int = 0
		var oldest_world_idx: int = -1
		var oldest_world_ms: int = 0
		for i in range(mini(_players.size(), _player_is_world_event.size())):
			var p: AudioStreamPlayer = _players[i]
			if p != null and is_instance_valid(p) and p.playing and _player_is_world_event[i]:
				active_world_voices += 1
				if oldest_world_idx == -1 or _player_start_ms[i] < oldest_world_ms:
					oldest_world_idx = i
					oldest_world_ms = _player_start_ms[i]
		if active_world_voices >= MAX_CONCURRENT_WORLD_VOICES:
			if not force:
				cooldown_blocked_count += 1
				return
			if oldest_world_idx >= 0:
				var op: AudioStreamPlayer = _players[oldest_world_idx]
				if op != null and is_instance_valid(op):
					op.stop()

	var priority: int = int(SFX_PRIORITY.get(canon, 1))
	var slot_idx: int = -1
	if force and SINGLE_VOICE_SFX_KEYS.has(canon):
		# Replace any active single-voice slot for this key (e.g. ko_cheer overrides routine crowd_cheer)
		for ri in range(mini(_players.size(), _player_canon_key.size())):
			var rp: AudioStreamPlayer = _players[ri]
			if rp != null and is_instance_valid(rp) and rp.playing and _player_canon_key[ri] == canon:
				rp.stop()
				slot_idx = ri
				break
	if slot_idx < 0:
		slot_idx = _pick_voice_slot(priority)
	if slot_idx < 0:
		return
	var chosen: AudioStreamPlayer = _players[slot_idx]
	if chosen == null or not is_instance_valid(chosen):
		return

	var stream: AudioStream = _pick_variation(canon, group)
	if stream == null:
		return

	_last_play_ms[canon] = now_ms
	if is_world_event:
		_last_world_event_ms = now_ms
	_player_priorities[slot_idx] = priority
	_player_start_ms[slot_idx] = now_ms
	if slot_idx < _player_is_world_event.size():
		_player_is_world_event[slot_idx] = is_world_event
	if slot_idx < _player_canon_key.size():
		_player_canon_key[slot_idx] = canon

	var p_clamped: float = clampf(pan, -1.0, 1.0)
	if p_clamped < -0.25:
		chosen.bus = BUS_SFX_L
	elif p_clamped > 0.25:
		chosen.bus = BUS_SFX_R
	else:
		chosen.bus = BUS_SFX

	var pitch: float = lerpf(0.92, 1.04, _rand01()) if canon == "crowd_cheer" else lerpf(0.88, 1.12, _rand01())
	var vol_jitter: float = lerpf(-1.5, 0.8, _rand01())
	chosen.stream = stream
	chosen.pitch_scale = pitch
	chosen.volume_db = clampf(vol_db + vol_jitter, SILENT_DB, 6.0)
	chosen.play()


func _pick_voice_slot(new_priority: int) -> int:
	var best_idx: int = -1
	var best_prio: int = 0
	var best_start: int = 0
	var count: int = _players.size()
	for i in range(count):
		var p: AudioStreamPlayer = _players[i]
		if p == null or not is_instance_valid(p):
			continue
		if not p.playing:
			return i
		var prio: int = _player_priorities[i]
		var started: int = _player_start_ms[i]
		if best_idx == -1 or prio < best_prio or (prio == best_prio and started < best_start):
			best_prio = prio
			best_start = started
			best_idx = i
	if best_idx >= 0 and new_priority >= best_prio:
		return best_idx
	return -1


func _pick_variation(canon: String, group: Array) -> AudioStream:
	var n: int = group.size()
	if n == 1:
		return group[0] as AudioStream
	var last_i: int = int(_last_variant_idx.get(canon, -1))
	var idx: int = int(floor(_rand01() * float(n))) % n
	if idx == last_i:
		idx = (idx + 1 + (int(floor(_rand01() * float(n - 1))) % (n - 1))) % n
	_last_variant_idx[canon] = idx
	return group[idx] as AudioStream


func _rand01() -> float:
	_rng_state = int((_rng_state * 1103515245 + 12345) & 0x7FFFFFFF)
	return float(_rng_state) / 2147483647.0
