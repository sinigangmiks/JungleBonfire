extends Node

## Living Realms v11.0.0 — Lightweight audio & compatibility autoload.
## The legacy Bonfire 2 survival simulation was removed; when WorldSimMain is
## the main scene, processing is disabled immediately for zero idle CPU/thermal burn.

var sim_speed: float = 0.0
var is_paused: bool = true
var is_game_over: bool = false
var sim_time: float = 0.0
var tick_alpha: float = 0.0
var grid: Variant = null

var audio: AudioSystem = null


func _ready() -> void:
	audio = AudioSystem.new()
	audio.attach(self)
	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_scene.find("WorldSimMain") != -1:
		set_process(false)
		set_physics_process(false)
		return
	new_game(-1)


func _exit_tree() -> void:
	if audio != null:
		audio.shutdown()
		audio = null


func new_game(_seed_val: int = -1) -> void:
	sim_speed = 0.0
	is_paused = true
	is_game_over = false
	sim_time = 0.0
	tick_alpha = 0.0


func set_speed(mult: float) -> void:
	if mult <= 0.0:
		is_paused = true
		sim_speed = 0.0
	else:
		is_paused = false
		sim_speed = clampf(mult, 0.5, 4.0)


func toggle_pause() -> void:
	if is_paused or sim_speed <= 0.0:
		is_paused = false
		sim_speed = 1.0
	else:
		is_paused = true
		sim_speed = 0.0


func toggle_mute() -> bool:
	if audio == null:
		return false
	return audio.toggle_mute()


func get_save_data() -> Dictionary:
	return {}


func load_save_data(_data: Dictionary) -> bool:
	return false
