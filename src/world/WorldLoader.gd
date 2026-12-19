class_name WorldLoader
extends Node

## Living Realms v14.0.0 — Crash-Proof Time-Sliced Async World Loader.
## Safely releases old GPU/CPU world memory (yielding 2 frames for GLES3 RID teardown),
## runs pure main-thread sliced loads/generation (zero Thread.new() crashes on Android),
## prevents ANRs, falls back gracefully on unreadable saves, and logs boot_trace.log.

signal progress(frac: float, label: String)
signal finished(ok: bool, msg: String, was_load: bool)

var busy: bool = false
var recovered_from_crash: bool = false

var _sim: RealmWorldSim = null
var _renderer: WorldObserverRenderer = null
var _minimap: MinimapWidget = null
var _camera: Camera2D = null
var _checked_crash: bool = false


func setup(
	sim: RealmWorldSim,
	renderer: WorldObserverRenderer,
	minimap: MinimapWidget,
	camera: Camera2D
) -> void:
	_sim = sim
	_renderer = renderer
	_minimap = minimap
	_camera = camera
	if not _checked_crash:
		_checked_crash = true
		_detect_previous_crash()


func _detect_previous_crash() -> void:
	if SaveManager == null or not SaveManager.has_method("read_boot_trace"):
		return
	var trace: String = str(SaveManager.call("read_boot_trace")).strip_edges()
	if trace.is_empty():
		return
	var lines: PackedStringArray = trace.split("\n", false)
	if lines.is_empty():
		return
	var last_line: String = lines[lines.size() - 1].strip_edges()
	if not last_line.contains("boot_ok"):
		recovered_from_crash = true


func _trace(line: String) -> void:
	if SaveManager != null and SaveManager.has_method("append_boot_trace"):
		SaveManager.call("append_boot_trace", line)


func start_boot(prefer_save: bool = true) -> void:
	if busy:
		return
	_run_boot(prefer_save)


func start_new_world() -> void:
	if busy:
		return
	_run_new_world("Forging a new realm...")


func start_continue(slot_id: String = "auto") -> void:
	if busy:
		return
	_run_load_slot(slot_id, true)


func _has_valid_slot(slot_id: String) -> bool:
	if SaveManager == null:
		return false
	if SaveManager.has_method("has_realm_slot"):
		if not bool(SaveManager.call("has_realm_slot", slot_id)):
			return false
	else:
		var info: Dictionary = SaveManager.get_slot_info(slot_id)
		if not bool(info.get("exists", false)):
			return false
	if SaveManager.has_method("get_slot_meta"):
		var meta: Variant = SaveManager.call("get_slot_meta", slot_id)
		if meta is Dictionary and not (meta as Dictionary).is_empty():
			return int((meta as Dictionary).get("year", 0)) >= 1
	return true


func _release_old_world() -> void:
	if _renderer != null and is_instance_valid(_renderer) and _renderer.has_method("release_world_textures"):
		_renderer.release_world_textures()
	if _sim != null:
		_sim.release_world_memory()
	if _minimap != null and is_instance_valid(_minimap) and _minimap.has_method("invalidate"):
		_minimap.invalidate()


func _finalize_attach(msg: String, was_load: bool) -> void:
	_trace("loader:attach_sim")
	progress.emit(0.90, "Preparing view...")
	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
	if _sim != null:
		_sim.is_generating = false
	if _renderer != null and is_instance_valid(_renderer) and _sim != null:
		_renderer.attach_sim(_sim)
		if _renderer.has_method("preupload_center_chunks"):
			var passes: int = 0
			while passes < 12:
				var up: int = _renderer.preupload_center_chunks(6)
				passes += 1
				if up <= 0:
					break
				progress.emit(minf(0.98, 0.90 + float(passes) * 0.015), "Streaming map chunks...")
				if tree != null:
					await tree.process_frame
	if _minimap != null and is_instance_valid(_minimap):
		_minimap.sim = _sim
		_minimap.camera = _camera
		if _minimap.has_method("invalidate"):
			_minimap.invalidate()
	_trace("boot_ok")
	progress.emit(1.0, "Ready")
	busy = false
	finished.emit(true, msg, was_load)


func _run_boot(prefer_save: bool) -> void:
	busy = true
	_trace("boot_start prefer_save=%s" % str(prefer_save))
	if prefer_save and _has_valid_slot("auto"):
		await _exec_load_slot("auto", true)
		return
	await _exec_new_world("Awakening a new continent...")


func _run_new_world(initial_label: String) -> void:
	busy = true
	_trace("new_world_start")
	await _exec_new_world(initial_label)


func _run_load_slot(slot_id: String, fallback_to_new: bool) -> void:
	busy = true
	_trace("load_start slot=%s" % slot_id)
	await _exec_load_slot(slot_id, fallback_to_new)


func _exec_new_world(initial_label: String) -> void:
	if _sim == null:
		busy = false
		finished.emit(false, "Simulation unavailable.", false)
		return
	progress.emit(0.03, "Releasing old realm...")
	_sim.is_generating = true
	_release_old_world()
	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	_trace("loader:new_world_async")
	progress.emit(0.06, initial_label)
	var on_prog := func(frac: float, lbl: String) -> void:
		progress.emit(clampf(0.06 + frac * 0.82, 0.0, 0.88), lbl)
	await _sim.new_world_async(-1, on_prog)
	_sim.is_generating = false

	await _finalize_attach("New realm forged!", false)


func _exec_load_slot(slot_id: String, fallback_to_new: bool) -> void:
	if _sim == null or SaveManager == null:
		busy = false
		finished.emit(false, "Save system unavailable.", false)
		return
	progress.emit(0.03, "Releasing old realm...")
	_sim.is_generating = true
	_release_old_world()
	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
		await tree.process_frame

	_trace("loader:load_realm_slot_async slot=%s" % slot_id)
	progress.emit(0.06, "Reading save archive...")
	var on_prog := func(frac: float, lbl: String) -> void:
		progress.emit(clampf(0.06 + frac * 0.82, 0.0, 0.88), lbl)

	var res: Dictionary = await SaveManager.load_realm_slot_async(slot_id, _sim, on_prog)
	if bool(res.get("ok", false)):
		var data_var: Variant = res.get("data", {})
		if data_var is Dictionary:
			var ldata: Dictionary = data_var as Dictionary
			if ldata.has("cam_pos") and _camera != null and is_instance_valid(_camera):
				var cp_var: Variant = ldata["cam_pos"]
				if cp_var is Vector2 and is_finite((cp_var as Vector2).x) and is_finite((cp_var as Vector2).y):
					_camera.position = cp_var as Vector2
				var cz: float = float(ldata.get("cam_zoom", 0.72))
				if is_finite(cz) and cz > 0.05:
					_camera.zoom = Vector2(cz, cz)
		_sim.is_generating = false
		await _finalize_attach(str(res.get("msg", "Realm restored!")), true)
		return

	var err_msg: String = str(res.get("msg", "Save unreadable"))
	_trace("loader:load_failed msg=%s" % err_msg)
	_sim.is_generating = false
	if fallback_to_new:
		await _exec_new_world("%s — forging a new realm..." % err_msg)
		return
	busy = false
	finished.emit(false, err_msg, true)
