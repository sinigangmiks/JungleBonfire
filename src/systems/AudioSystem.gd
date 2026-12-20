class_name AudioSystem
extends RefCounted

## Studio Procedural 16-bit Multi-Harmonic SFX Synthesizer (v12.0.0).
## Generates filtered multi-harmonic AudioStreamWAV clips ONCE at init and plays
## through a fixed pool of 6 AudioStreamPlayer nodes with pitch-scale jitter,
## burst-debounce throttling, freed-node guards, and zero per-play allocations.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 6
const PATH_AMB_DAY: String = "res://assets/audio/jungle_day.wav"
const PATH_AMB_NIGHT: String = "res://assets/audio/jungle_night.wav"
const PATH_AMB_RAIN: String = "res://assets/audio/rain_loop.wav"

var muted: bool = false

var _clips: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _amb_day: AudioStreamPlayer = null
var _amb_night: AudioStreamPlayer = null
var _amb_rain: AudioStreamPlayer = null
var _next_player_idx: int = 0
var _jitter_state: int = 987654321
var _attached: bool = false
var _last_play_ms: Dictionary = {}
var _dip_active: bool = false
var _dip_db: float = 0.0
var _dip_remaining: float = 0.0
var _dip_end_msec: int = 0
var _base_day_db: float = -16.0
var _base_night_db: float = -40.0
var _base_rain_db: float = -40.0

static var _configured_wavs: Dictionary = {}


func _init() -> void:
	_build_all_clips()


func attach(parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if _attached and not _players.is_empty() and is_instance_valid(_players[0]):
		return
	_attached = true
	_players.clear()
	_last_play_ms.clear()
	for i in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxPlayer%d" % i
		p.bus = "Master"
		parent.add_child(p)
		_players.append(p)
	_amb_day = _create_amb_player(parent, "AmbDay", PATH_AMB_DAY, -16.0)
	_amb_night = _create_amb_player(parent, "AmbNight", PATH_AMB_NIGHT, -40.0)
	_amb_rain = _create_amb_player(parent, "AmbRain", PATH_AMB_RAIN, -40.0)


func shutdown() -> void:
	for p: AudioStreamPlayer in _players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	_players.clear()
	for ap: AudioStreamPlayer in [_amb_day, _amb_night, _amb_rain]:
		if ap != null and is_instance_valid(ap):
			ap.stop()
			ap.stream = null
	_amb_day = null
	_amb_night = null
	_amb_rain = null
	_clips.clear()
	_last_play_ms.clear()
	_configured_wavs.clear()
	_attached = false


func _create_amb_player(parent: Node, n: String, path: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = n
	p.bus = "Master"
	p.volume_db = vol_db
	if ResourceLoader.exists(path):
		var s: AudioStream = load(path) as AudioStream
		if s is AudioStreamWAV:
			var wav := s as AudioStreamWAV
			# Configure loop ONCE — never mutate a shared Resource while another AudioStreamPlayer reads it!
			if not _configured_wavs.has(path):
				_configured_wavs[path] = true
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_end = maxi(1, int(wav.get_length() * float(wav.mix_rate)))
		p.stream = s
		parent.add_child(p)
		p.play()
	else:
		parent.add_child(p)
	return p


func update_ambience(phase: int, weather: int, dt: float) -> void:
	if muted:
		return
	var is_night: bool = (phase == GameConstants.DayPhase.NIGHT)
	var is_dusk: bool = (phase == GameConstants.DayPhase.DUSK)
	var rain_on: bool = (weather != GameConstants.Weather.CLEAR)
	var target_day: float = -40.0 if is_night else (-20.0 if is_dusk else -15.0)
	var target_night: float = -13.0 if is_night else (-20.0 if is_dusk else -40.0)
	var target_rain: float = -11.0 if weather == GameConstants.Weather.MONSOON else (-17.0 if rain_on else -40.0)
	var step: float = clampf(maxf(0.0, dt) * 2.0, 0.0, 1.0)
	if _amb_day != null and is_instance_valid(_amb_day):
		_amb_day.volume_db = lerpf(_amb_day.volume_db, target_day, step)
	if _amb_night != null and is_instance_valid(_amb_night):
		_amb_night.volume_db = lerpf(_amb_night.volume_db, target_night, step)
	if _amb_rain != null and is_instance_valid(_amb_rain):
		_amb_rain.volume_db = lerpf(_amb_rain.volume_db, target_rain, step)


func update_weather_mix(weather_state: int, camera_zoom: float, is_night: bool) -> void:
	if _dip_active and Time.get_ticks_msec() >= _dip_end_msec:
		_dip_active = false
		_dip_db = 0.0
		_dip_remaining = 0.0
	if muted:
		return
	var z_norm: float = clampf((camera_zoom - 0.35) / 1.45, 0.0, 1.0)
	var zoom_db: float = lerpf(-4.5, 1.0, z_norm)
	var st: int = clampi(weather_state, 0, 5)
	var weather_duck: float = -4.0 if st == 1 else (-2.5 if st == 4 else (-1.5 if st == 2 else 0.0))
	var drought_boost: float = 1.0 if st == 5 else 0.0
	_base_day_db = (-42.0 if is_night else (-15.0 + weather_duck + drought_boost)) + zoom_db
	_base_night_db = ((-13.0 + weather_duck) if is_night else -42.0) + zoom_db
	if st == 1:
		_base_rain_db = -10.5 + zoom_db
	elif st == 2:
		_base_rain_db = -21.5 + zoom_db
	elif st == 4:
		_base_rain_db = -31.0 + zoom_db
	else:
		_base_rain_db = -42.0
	var dip_off: float = _dip_db if _dip_active else 0.0
	if _amb_day != null and is_instance_valid(_amb_day):
		_amb_day.volume_db = lerpf(_amb_day.volume_db, clampf(_base_day_db + dip_off, -60.0, 6.0), 0.14)
	if _amb_night != null and is_instance_valid(_amb_night):
		_amb_night.volume_db = lerpf(_amb_night.volume_db, clampf(_base_night_db + dip_off, -60.0, 6.0), 0.14)
	if _amb_rain != null and is_instance_valid(_amb_rain):
		_amb_rain.volume_db = lerpf(_amb_rain.volume_db, clampf(_base_rain_db + dip_off, -60.0, 6.0), 0.14)


func trigger_impact_dip(duration_sec: float = 0.28, dip_db: float = -8.0) -> void:
	var dur: float = clampf(duration_sec, 0.05, 3.0)
	_dip_active = true
	_dip_remaining = dur
	_dip_db = clampf(dip_db, -24.0, 0.0)
	_dip_end_msec = Time.get_ticks_msec() + int(round(dur * 1000.0))
	if muted:
		return
	if _amb_day != null and is_instance_valid(_amb_day):
		_amb_day.volume_db = clampf(_base_day_db + _dip_db, -60.0, 6.0)
	if _amb_night != null and is_instance_valid(_amb_night):
		_amb_night.volume_db = clampf(_base_night_db + _dip_db, -60.0, 6.0)
	if _amb_rain != null and is_instance_valid(_amb_rain):
		_amb_rain.volume_db = clampf(_base_rain_db + _dip_db, -60.0, 6.0)


func tick_audio(dt: float) -> void:
	if _dip_active:
		_dip_remaining = maxf(0.0, _dip_remaining - maxf(0.0, dt))
		if _dip_remaining <= 0.0 or Time.get_ticks_msec() >= _dip_end_msec:
			_dip_active = false
			_dip_db = 0.0
			_dip_remaining = 0.0
	if muted:
		return
	var dip_off: float = _dip_db if _dip_active else 0.0
	var step: float = clampf(maxf(0.0, dt) * 6.0, 0.0, 1.0)
	if _amb_day != null and is_instance_valid(_amb_day):
		_amb_day.volume_db = lerpf(_amb_day.volume_db, clampf(_base_day_db + dip_off, -60.0, 6.0), step)
	if _amb_night != null and is_instance_valid(_amb_night):
		_amb_night.volume_db = lerpf(_amb_night.volume_db, clampf(_base_night_db + dip_off, -60.0, 6.0), step)
	if _amb_rain != null and is_instance_valid(_amb_rain):
		_amb_rain.volume_db = lerpf(_amb_rain.volume_db, clampf(_base_rain_db + dip_off, -60.0, 6.0), step)


func set_muted(m: bool) -> void:
	muted = m
	if muted:
		for p in _players:
			if p != null and is_instance_valid(p) and p.playing:
				p.stop()
		for ap in [_amb_day, _amb_night, _amb_rain]:
			if ap != null and is_instance_valid(ap):
				ap.stream_paused = true
	else:
		for ap in [_amb_day, _amb_night, _amb_rain]:
			if ap != null and is_instance_valid(ap):
				ap.stream_paused = false
				if ap.stream != null and not ap.playing:
					ap.play()


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func play(sfx_name: String, vol_db: float = -8.0) -> void:
	if muted or sfx_name.is_empty() or _players.is_empty():
		return
	if not _clips.has(sfx_name):
		return
	var stream: AudioStreamWAV = _clips[sfx_name] as AudioStreamWAV
	if stream == null:
		return
	var now_ms: int = Time.get_ticks_msec()
	if _last_play_ms.has(sfx_name) and (now_ms - int(_last_play_ms[sfx_name])) < 35:
		return
	_last_play_ms[sfx_name] = now_ms
	var chosen: AudioStreamPlayer = _players[posmod(_next_player_idx, _players.size())]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	if chosen == null or not is_instance_valid(chosen):
		return
	var pitch: float = 1.0
	if sfx_name == "tap" or sfx_name == "hit" or sfx_name == "build" or sfx_name == "crit":
		_jitter_state = int((_jitter_state * 1103515245 + 12345) & 0x7FFFFFFF)
		var r01: float = float(_jitter_state) / 2147483647.0
		pitch = lerpf(0.94, 1.06, r01)
	elif sfx_name == "meteor_whistle" or sfx_name == "explosion" or sfx_name == "thunder" or sfx_name == "quake" or sfx_name == "portal" or sfx_name == "plague":
		_jitter_state = int((_jitter_state * 1103515245 + 12345) & 0x7FFFFFFF)
		var r02: float = float(_jitter_state) / 2147483647.0
		pitch = lerpf(0.93, 1.07, r02)
	elif sfx_name == "bless" or sfx_name == "bloom":
		_jitter_state = int((_jitter_state * 1103515245 + 12345) & 0x7FFFFFFF)
		var r03: float = float(_jitter_state) / 2147483647.0
		pitch = lerpf(0.97, 1.03, r03)
	chosen.stream = stream
	chosen.volume_db = clampf(vol_db, -48.0, 6.0)
	chosen.pitch_scale = pitch
	chosen.play()


func _build_all_clips() -> void:
	# Tactile wood/parchment click
	_clips["tap"] = _make_wood_click(0.055, 0.34)
	# Warm wooden frame + iron anvil hammer tap
	_clips["build"] = _make_anvil_build(0.24, 0.36)
	# Resonant war-drum impacts + steel crit ring
	_clips["hit"] = _make_war_drum(162.0, 56.0, 0.17, 0.42, 0.28, false)
	_clips["crit"] = _make_war_drum(185.0, 52.0, 0.22, 0.46, 0.34, true)
	# Deep organic spore puff + sub rumble
	_clips["spore_burst"] = _make_filtered_burst(145.0, 48.0, 0.34, 0.36, 0.62)
	# Guttural brassy monster roar
	_clips["boss_roar"] = _make_boss_roar(0.56, 0.44)
	# Warm medieval brass/horn + harp triad swells
	_clips["dawn"] = _make_horn_harp_swell([261.63, 329.63, 392.00, 523.25], 0.13, 0.48, 0.29, false)
	_clips["dusk"] = _make_horn_harp_swell([220.00, 261.63, 329.63], 0.16, 0.50, 0.27, true)
	_clips["upgrade"] = _make_harp_arpeggio([392.00, 493.88, 587.33, 783.99], 0.085, 0.32)
	_clips["victory"] = _make_horn_harp_swell([261.63, 329.63, 392.00, 523.25, 659.25], 0.12, 0.60, 0.34, false)
	_clips["gameover"] = _make_horn_harp_swell([261.63, 233.08, 196.00, 146.83], 0.18, 0.55, 0.32, true)
	_clips["alert"] = _make_brass_call([587.33, 880.00, 587.33], 0.085, 0.28)
	# v7.0.0 Power VFX multi-harmonic sound cues
	_clips["meteor_whistle"] = _make_meteor_whistle(0.62, 0.28)
	_clips["explosion"] = _make_explosion_boom(0.58, 0.48)
	_clips["thunder"] = _make_thunder_crack(0.88, 0.46)
	_clips["quake"] = _make_quake_rumble(0.92, 0.44)
	_clips["bless"] = _make_horn_harp_swell([293.66, 369.99, 440.00, 587.33, 739.99], 0.08, 0.56, 0.30, false)
	_clips["bloom"] = _make_harp_arpeggio([329.63, 392.00, 493.88, 659.25, 783.99], 0.065, 0.26)
	_clips["portal"] = _make_portal_rift(0.64, 0.38)
	_clips["plague"] = _make_plague_cloud(0.46, 0.34)


func _finish_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _make_wood_click(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	var rng_s: int = 246813
	var lp: float = 0.0
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var freq: float = lerpf(420.0, 175.0, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, 0.32) # crisp damped parchment rustle
		var body: float = (sin(phase) * 0.72 + sin(phase * 2.18) * 0.28) * pow(1.0 - t, 2.8)
		var snap: float = lp * pow(1.0 - t, 5.2) * 0.65
		var env_in: float = clampf(t / 0.04, 0.0, 1.0)
		var sig: float = (body + snap) * env_in * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_anvil_build(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var p_low: float = 0.0
	var p1: float = 0.0
	var p2: float = 0.0
	var p3: float = 0.0
	var rng_s: int = 77315
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		p_low += TAU * lerpf(155.0, 72.0, minf(t * 2.5, 1.0)) * inv_sr
		p1 += TAU * 620.0 * inv_sr
		p2 += TAU * 948.0 * inv_sr
		p3 += TAU * 1492.0 * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, 0.25)
		var wood: float = sin(p_low) * pow(1.0 - t, 2.4) * 0.65
		var ring: float = (sin(p1) * 0.45 + sin(p2) * 0.32 + sin(p3) * 0.23) * pow(1.0 - t, 3.2) * 0.58
		var transient: float = lp * pow(1.0 - t, 8.0) * 0.45
		var sig: float = (wood + ring + transient) * clampf(t / 0.015, 0.0, 1.0) * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_war_drum(f0: float, f1: float, duration: float, amp: float, noise_mix: float, add_steel: bool) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var ph2: float = 0.0
	var ps: float = 0.0
	var rng_s: int = 335577
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var freq: float = lerpf(f0, f1, pow(t, 0.45))
		ph += TAU * freq * inv_sr
		ph2 += TAU * (freq * 1.58) * inv_sr
		ps += TAU * 1240.0 * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, lerpf(0.38, 0.08, t))
		var skin: float = (sin(ph) * 0.78 + sin(ph2) * 0.22) * pow(1.0 - t, 1.85)
		var thump: float = lp * noise_mix * pow(1.0 - t, 4.2)
		var steel: float = (sin(ps) * 0.30 + sin(ps * 1.41) * 0.16) * pow(1.0 - t, 3.6) if add_steel else 0.0
		var sig: float = (skin + thump + steel) * clampf(t / 0.02, 0.0, 1.0) * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_filtered_burst(f0: float, f1: float, duration: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var rng_s: int = 881122
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var freq: float = lerpf(f0, f1, t)
		ph += TAU * freq * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, lerpf(0.28, 0.05, t))
		var env: float = clampf(t / 0.06, 0.0, 1.0) * pow(1.0 - t, 1.45)
		var sig: float = lerpf(sin(ph) * 0.8 + sin(ph * 1.5) * 0.2, lp, noise_mix) * env * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_boss_roar(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var rng_s: int = 551923
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var wob: float = sin(t * TAU * 9.5) * 6.0
		var freq: float = lerpf(112.0, 42.0, t) + wob
		ph += TAU * freq * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, lerpf(0.18, 0.06, t))
		var brass: float = tanh((sin(ph) * 0.72 + sin(ph * 2.0) * 0.34 + sin(ph * 3.0) * 0.18) * 1.65)
		var env: float = clampf(t / 0.09, 0.0, 1.0) * pow(1.0 - t, 1.15)
		var sig: float = (brass * 0.62 + lp * 0.38) * env * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_harp_arpeggio(freqs: Array, note_dur: float, amp: float) -> AudioStreamWAV:
	var note_samples: int = maxi(64, int(round(note_dur * float(SAMPLE_RATE))))
	var tail_samples: int = maxi(256, int(round(0.28 * float(SAMPLE_RATE))))
	var total: int = note_samples * freqs.size() + tail_samples
	var data := PackedByteArray()
	data.resize(total * 2)
	var acc := PackedFloat32Array()
	acc.resize(total)
	acc.fill(0.0)
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var ring_dur: int = note_samples + tail_samples
	for n_idx in range(freqs.size()):
		var f: float = float(freqs[n_idx])
		var start: int = n_idx * note_samples
		var p1: float = 0.0
		var p2: float = 0.0
		var p3: float = 0.0
		for j in range(ring_dur):
			var dst: int = start + j
			if dst >= total:
				break
			var t: float = float(j) / float(ring_dur)
			p1 += TAU * f * inv_sr
			p2 += TAU * (f * 2.0) * inv_sr
			p3 += TAU * (f * 3.0) * inv_sr
			var env: float = clampf(t / 0.025, 0.0, 1.0) * pow(1.0 - t, 2.2)
			var tone: float = (sin(p1) * 0.68 + sin(p2) * 0.24 + sin(p3) * 0.08) * env
			acc[dst] = acc[dst] + tone * amp * 0.68
	for i in range(total):
		data.encode_s16(i * 2, clampi(int(round(clampf(acc[i], -0.98, 0.98) * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_horn_harp_swell(freqs: Array, stagger: float, sustain: float, amp: float, dark: bool) -> AudioStreamWAV:
	var stag_n: int = maxi(64, int(round(stagger * float(SAMPLE_RATE))))
	var sus_n: int = maxi(256, int(round(sustain * float(SAMPLE_RATE))))
	var total: int = stag_n * maxi(0, freqs.size() - 1) + sus_n
	var data := PackedByteArray()
	data.resize(total * 2)
	var acc := PackedFloat32Array()
	acc.resize(total)
	acc.fill(0.0)
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_voices: float = 1.0 / maxf(1.0, float(freqs.size()) * 0.65)
	for n_idx in range(freqs.size()):
		var f: float = float(freqs[n_idx])
		var start: int = n_idx * stag_n
		var p1: float = 0.0
		var p_det: float = 0.0
		var p2: float = 0.0
		var p3: float = 0.0
		var lp: float = 0.0
		for j in range(sus_n):
			var dst: int = start + j
			if dst >= total:
				break
			var t: float = float(j) / float(sus_n)
			p1 += TAU * f * inv_sr
			p_det += TAU * (f * 1.0035) * inv_sr # subtle warm brass ensemble detune
			p2 += TAU * (f * 2.0) * inv_sr
			p3 += TAU * (f * 3.0) * inv_sr
			var raw: float = sin(p1) * 0.56 + sin(p_det) * 0.24 + sin(p2) * 0.16 + sin(p3) * (0.04 if dark else 0.09)
			lp = lerpf(lp, raw, 0.22 if dark else 0.34)
			var env: float = clampf(t / 0.18, 0.0, 1.0) * pow(1.0 - t, 1.35)
			acc[dst] = acc[dst] + lp * env * amp * inv_voices
	for i in range(total):
		data.encode_s16(i * 2, clampi(int(round(clampf(acc[i], -0.98, 0.98) * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_brass_call(freqs: Array, note_dur: float, amp: float) -> AudioStreamWAV:
	var per_note: int = maxi(64, int(round(note_dur * float(SAMPLE_RATE))))
	var total: int = per_note * freqs.size()
	var data := PackedByteArray()
	data.resize(total * 2)
	var lp: float = 0.0
	var ph: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_note: float = 1.0 / float(per_note)
	for n_idx in range(freqs.size()):
		var f: float = float(freqs[n_idx])
		var base_i: int = n_idx * per_note
		for j in range(per_note):
			var t: float = float(j) * inv_note
			ph += TAU * f * inv_sr
			var raw: float = sin(ph) * 0.62 + sin(ph * 2.0) * 0.25 + sin(ph * 3.0) * 0.13
			lp = lerpf(lp, raw, 0.36)
			var env: float = clampf(t / 0.08, 0.0, 1.0) * pow(1.0 - t, 1.15)
			var sig: float = lp * env * amp
			data.encode_s16((base_i + j) * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_meteor_whistle(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var rng_s: int = 1122334
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var freq: float = lerpf(1420.0, 260.0, pow(t, 0.72))
		ph += TAU * freq * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, lerpf(0.08, 0.30, t))
		var env: float = clampf(t / 0.16, 0.0, 1.0) * pow(1.0 - maxf(0.0, (t - 0.65) / 0.35), 1.4)
		var tone: float = (sin(ph) * 0.45 + sin(ph * 1.5) * 0.15 + lp * 0.55) * env * amp
		data.encode_s16(i * 2, clampi(int(round(clampf(tone, -0.98, 0.98) * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_explosion_boom(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var rng_s: int = 4455667
	var lp1: float = 0.0
	var lp2: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var freq: float = lerpf(135.0, 34.0, pow(t, 0.42))
		ph += TAU * freq * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp1 = lerpf(lp1, nz, lerpf(0.45, 0.05, t))
		lp2 = lerpf(lp2, lp1, 0.16)
		var sub: float = sin(ph) * pow(1.0 - t, 1.8) * 0.72
		var crack: float = lp1 * pow(1.0 - t, 3.6) * 0.55
		var tail: float = lp2 * pow(1.0 - t, 1.3) * 0.48
		var env_in: float = clampf(t / 0.012, 0.0, 1.0)
		var sig: float = tanh((sub + crack + tail) * 1.35) * env_in * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_thunder_crack(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var rng_s: int = 9988771
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		ph += TAU * lerpf(92.0, 30.0, t) * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, lerpf(0.75, 0.04, pow(t, 0.55)))
		var snap: float = nz * pow(1.0 - minf(t * 9.0, 1.0), 2.5) * 0.65
		var swell: float = (0.72 + 0.28 * sin(t * TAU * 4.5)) * lp * pow(1.0 - t, 1.35) * 0.78
		var rumble: float = sin(ph) * pow(1.0 - t, 1.6) * 0.35
		var sig: float = tanh((snap + swell + rumble) * 1.25) * clampf(t / 0.008, 0.0, 1.0) * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_quake_rumble(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var rng_s: int = 6611442
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var freq: float = lerpf(68.0, 28.0, t) + sin(t * TAU * 11.0) * 8.0
		ph += TAU * freq * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, 0.09)
		var trem: float = 0.75 + 0.25 * sin(t * TAU * 6.5)
		var env: float = clampf(t / 0.08, 0.0, 1.0) * pow(1.0 - t, 1.2)
		var sig: float = tanh((sin(ph) * 0.65 + lp * 0.70) * trem * 1.4) * env * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_portal_rift(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var p1: float = 0.0
	var p2: float = 0.0
	var rng_s: int = 5152531
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var f: float = 98.0 + sin(t * PI) * 58.0 - t * 24.0
		p1 += TAU * f * inv_sr
		p2 += TAU * (f * 1.498) * inv_sr # eerie resonant fifth
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, 0.14)
		var env: float = clampf(t / 0.12, 0.0, 1.0) * pow(1.0 - t, 1.35)
		var drone: float = tanh((sin(p1) * 0.55 + sin(p2) * 0.38 + sin(p1 * 2.0) * 0.18) * 1.4)
		var sig: float = (drone * 0.72 + lp * 0.28) * env * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)


func _make_plague_cloud(duration: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data := PackedByteArray()
	data.resize(count * 2)
	var ph: float = 0.0
	var rng_s: int = 3141592
	var lp: float = 0.0
	var inv_sr: float = 1.0 / float(SAMPLE_RATE)
	var inv_c: float = 1.0 / float(count)
	for i in range(count):
		var t: float = float(i) * inv_c
		var bub: float = 110.0 + sin(t * TAU * 15.0) * 35.0
		ph += TAU * bub * inv_sr
		rng_s = int((rng_s * 1103515245 + 12345) & 0x7FFFFFFF)
		var nz: float = (float(rng_s) / 1073741824.0) - 1.0
		lp = lerpf(lp, nz, lerpf(0.24, 0.07, t))
		var env: float = clampf(t / 0.06, 0.0, 1.0) * pow(1.0 - t, 1.35)
		var sig: float = (sin(ph) * 0.38 + lp * 0.62) * env * amp
		data.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32767, 32767))
	return _finish_wav(data)
