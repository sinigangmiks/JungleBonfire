class_name AudioSystem
extends RefCounted

## Procedural 16-bit mono SFX synthesizer (zero external audio files).
## Generates all AudioStreamWAV clips ONCE at init and plays through a small
## fixed pool of 6 AudioStreamPlayer nodes with zero per-play allocations.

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
var _attached: bool = false


func _init() -> void:
	_build_all_clips()


func attach(parent: Node) -> void:
	if _attached or parent == null:
		return
	_attached = true
	_players.clear()
	for i in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SfxPlayer%d" % i
		p.bus = "Master"
		parent.add_child(p)
		_players.append(p)
	_amb_day = _create_amb_player(parent, "AmbDay", PATH_AMB_DAY, -16.0)
	_amb_night = _create_amb_player(parent, "AmbNight", PATH_AMB_NIGHT, -40.0)
	_amb_rain = _create_amb_player(parent, "AmbRain", PATH_AMB_RAIN, -40.0)


static var _configured_wavs: Dictionary = {}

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
	var step: float = clampf(dt * 2.0, 0.0, 1.0)
	if _amb_day != null:
		_amb_day.volume_db = lerpf(_amb_day.volume_db, target_day, step)
	if _amb_night != null:
		_amb_night.volume_db = lerpf(_amb_night.volume_db, target_night, step)
	if _amb_rain != null:
		_amb_rain.volume_db = lerpf(_amb_rain.volume_db, target_rain, step)


func set_muted(m: bool) -> void:
	muted = m
	if muted:
		for p in _players:
			if p != null and p.playing:
				p.stop()
		for ap in [_amb_day, _amb_night, _amb_rain]:
			if ap != null:
				ap.stream_paused = true
	else:
		for ap in [_amb_day, _amb_night, _amb_rain]:
			if ap != null:
				ap.stream_paused = false
				if ap.stream != null and not ap.playing:
					ap.play()


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func play(sfx_name: String, vol_db: float = -8.0) -> void:
	if muted or _players.is_empty():
		return
	if not _clips.has(sfx_name):
		return
	var stream: AudioStreamWAV = _clips[sfx_name]
	var chosen: AudioStreamPlayer = _players[_next_player_idx]
	_next_player_idx = (_next_player_idx + 1) % _players.size()
	if chosen == null:
		return
	chosen.stream = stream
	chosen.volume_db = vol_db
	chosen.play()


func _build_all_clips() -> void:
	_clips["tap"] = _make_tone(640.0, 420.0, 0.045, 0.28, 0.0)
	_clips["build"] = _make_tone(210.0, 320.0, 0.14, 0.36, 0.18)
	_clips["upgrade"] = _make_arpeggio([392.0, 523.25, 659.25], 0.08, 0.34)
	_clips["hit"] = _make_tone(180.0, 75.0, 0.075, 0.38, 0.45)
	_clips["crit"] = _make_tone(520.0, 140.0, 0.11, 0.44, 0.30)
	_clips["spore_burst"] = _make_tone(160.0, 62.0, 0.28, 0.34, 0.68)
	_clips["boss_roar"] = _make_tone(125.0, 48.0, 0.48, 0.48, 0.55)
	_clips["dawn"] = _make_arpeggio([261.63, 329.63, 392.0, 523.25], 0.11, 0.28)
	_clips["dusk"] = _make_arpeggio([329.63, 277.18, 220.0], 0.13, 0.28)
	_clips["victory"] = _make_arpeggio([392.0, 493.88, 587.33, 783.99], 0.13, 0.35)
	_clips["gameover"] = _make_arpeggio([261.63, 233.08, 196.0, 146.83], 0.16, 0.35)
	_clips["alert"] = _make_arpeggio([587.33, 880.0, 587.33], 0.07, 0.30)


func _make_tone(
	freq_start: float,
	freq_end: float,
	duration: float,
	amp: float,
	noise_mix: float
) -> AudioStreamWAV:
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)

	var phase: float = 0.0
	var rng_state: int = 1234567
	var inv_count: float = 1.0 / float(count)

	for i in range(count):
		var t: float = float(i) * inv_count
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)

		# Fast deterministic LCG noise for organic thump/burst without allocations
		rng_state = int((rng_state * 1103515245 + 12345) & 0x7FFFFFFF)
		var noise: float = (float(rng_state) / 1073741824.0) - 1.0

		var env: float = clampf(t / 0.06, 0.0, 1.0) * pow(1.0 - t, 1.45)
		var sig: float = lerpf(sin(phase), noise, noise_mix) * env * amp
		var sample_i16: int = clampi(int(round(sig * 32767.0)), -32767, 32767)
		data.encode_s16(i * 2, sample_i16)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _make_arpeggio(freqs: Array, note_dur: float, amp: float) -> AudioStreamWAV:
	var per_note: int = maxi(64, int(round(note_dur * float(SAMPLE_RATE))))
	var total: int = per_note * freqs.size()
	var data: PackedByteArray = PackedByteArray()
	data.resize(total * 2)

	var phase: float = 0.0
	var inv_note: float = 1.0 / float(per_note)

	for n_idx in range(freqs.size()):
		var freq: float = float(freqs[n_idx])
		var base_i: int = n_idx * per_note
		for j in range(per_note):
			var t: float = float(j) * inv_note
			phase += TAU * freq / float(SAMPLE_RATE)
			var env: float = clampf(t / 0.08, 0.0, 1.0) * pow(1.0 - t, 1.15)
			var sig: float = (sin(phase) * 0.8 + sin(phase * 2.0) * 0.2) * env * amp
			var sample_i16: int = clampi(int(round(sig * 32767.0)), -32767, 32767)
			data.encode_s16((base_i + j) * 2, sample_i16)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
