class_name WorldLoader
extends Node

## Living Realms v16.0.0 — Crash-Proof Time-Sliced Async World Loader.
## Safely releases old GPU/CPU world memory (yielding 2 frames for GLES3 RID teardown),
## runs pure main-thread sliced loads/generation (zero Thread.new() crashes on Android),
## prevents ANRs, falls back gracefully on unreadable saves, and logs boot_trace.log.

signal progress(frac: float, label: String)
signal finished(ok: bool, msg: String, was_load: bool)
signal context_changed(ctx: String)

const BOOT_LOCK_PATH: String = "user://boot.lock"

var busy: bool = false
var recovered_from_crash: bool = false
var active_context: String = "new_world"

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


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not busy:
			clear_boot_lock()


func _detect_previous_crash() -> void:
	recovered_from_crash = FileAccess.file_exists(BOOT_LOCK_PATH)


func _write_boot_lock() -> void:
	var f: FileAccess = FileAccess.open(BOOT_LOCK_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("booting:%d" % Time.get_ticks_msec())
		f.flush()
		f.close()


func clear_boot_lock() -> void:
	if FileAccess.file_exists(BOOT_LOCK_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BOOT_LOCK_PATH))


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
	var target_slot: String = ""
	if SaveManager != null and SaveManager.has_method("get_first_empty_slot_id"):
		target_slot = str(SaveManager.get_first_empty_slot_id())
	_run_new_world("Forging a new realm...", target_slot)


func start_new_world_in_slot(slot_id: String) -> void:
	if busy:
		return
	_run_new_world("Forging a new realm...", slot_id)


func start_continue(slot_id: String = "") -> void:
	if busy:
		return
	var sid: String = slot_id
	if sid.is_empty() and SaveManager != null and SaveManager.has_method("get_latest_slot_id"):
		sid = str(SaveManager.get_latest_slot_id())
	if sid.is_empty():
		sid = "slot1"
	_run_load_slot(sid, false)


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


func _finalize_attach(msg: String, was_load: bool, preserve_camera: bool = false, saved_cam: Dictionary = {}) -> void:
	_trace("loader:attach_sim")
	progress.emit(0.90, "Preparing view...")
	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
	if _sim != null:
		_sim.is_generating = false
	if _renderer != null and is_instance_valid(_renderer) and _sim != null:
		_renderer.attach_sim(_sim, preserve_camera)
		if preserve_camera and _camera != null and is_instance_valid(_camera) and not saved_cam.is_empty():
			if saved_cam.has("pos"):
				var cp_vec: Vector2 = saved_cam["pos"] as Vector2
				if not bool(saved_cam.get("cam_iso", false)) and _renderer.has_method("sim_to_diorama"):
					cp_vec = _renderer.call("sim_to_diorama", cp_vec, false) as Vector2
				_camera.position = cp_vec
			if saved_cam.has("zoom"):
				var cz_apply: float = float(saved_cam["zoom"])
				if is_finite(cz_apply) and cz_apply > 0.05:
					_camera.zoom = Vector2(cz_apply, cz_apply)
			if _renderer.has_method("clamp_camera"):
				_renderer.call("clamp_camera")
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
	clear_boot_lock()
	progress.emit(1.0, "Ready")
	busy = false
	finished.emit(true, msg, was_load)


func _run_boot(prefer_save: bool) -> void:
	busy = true
	_write_boot_lock()
	_trace("boot_start prefer_save=%s" % str(prefer_save))
	if SaveManager != null and SaveManager.has_method("migrate_legacy_auto_if_needed"):
		SaveManager.migrate_legacy_auto_if_needed()
	var latest: String = str(SaveManager.get_latest_slot_id()) if (SaveManager != null and SaveManager.has_method("get_latest_slot_id")) else ""
	if prefer_save and not latest.is_empty() and _has_valid_slot(latest):
		await _exec_load_slot(latest, false)
		return
	var empty_s: String = str(SaveManager.get_first_empty_slot_id()) if (SaveManager != null and SaveManager.has_method("get_first_empty_slot_id")) else "slot1"
	await _exec_new_world("Awakening a new continent...", empty_s)


func _run_new_world(initial_label: String, target_slot: String = "") -> void:
	busy = true
	active_context = "new_world"
	context_changed.emit(active_context)
	_write_boot_lock()
	_trace("new_world_start slot=%s" % target_slot)
	await _exec_new_world(initial_label, target_slot)


func _run_load_slot(slot_id: String, fallback_to_new: bool) -> void:
	busy = true
	active_context = "load_world"
	context_changed.emit(active_context)
	_write_boot_lock()
	_trace("load_start slot=%s" % slot_id)
	await _exec_load_slot(slot_id, fallback_to_new)


func _exec_new_world(initial_label: String, target_slot: String = "") -> void:
	if _sim == null:
		clear_boot_lock()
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

	# Bind the new realm strictly to target_slot and persist its initial snapshot safely.
	if SaveManager != null and not target_slot.is_empty():
		if SaveManager.has_method("set_active_slot"):
			SaveManager.set_active_slot(target_slot)
		SaveManager.save_realm_slot(target_slot, _sim)

	await _finalize_attach("New realm forged!", false)


func _exec_load_slot(slot_id: String, fallback_to_new: bool) -> void:
	if _sim == null or SaveManager == null:
		clear_boot_lock()
		busy = false
		finished.emit(false, "Save system unavailable.", false)
		return
	# Validate target slot readability BEFORE releasing an active in-memory realm!
	if not fallback_to_new and SaveManager.has_method("precheck_slot_readable"):
		if not bool(SaveManager.call("precheck_slot_readable", slot_id)):
			_trace("loader:precheck_failed slot=%s" % slot_id)
			clear_boot_lock()
			busy = false
			finished.emit(false, "Save slot empty or unreadable.", true)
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
		var has_saved_cam: bool = false
		var saved_cam: Dictionary = {}
		var data_var: Variant = res.get("data", {})
		if data_var is Dictionary:
			var ldata: Dictionary = data_var as Dictionary
			if ldata.has("cam_pos"):
				var cp_var: Variant = ldata["cam_pos"]
				if cp_var is Vector2 and is_finite((cp_var as Vector2).x) and is_finite((cp_var as Vector2).y):
					saved_cam["pos"] = cp_var as Vector2
					saved_cam["cam_iso"] = bool(ldata.get("cam_iso", false))
					has_saved_cam = true
				var cz: float = float(ldata.get("cam_zoom", 0.72))
				if is_finite(cz) and cz > 0.05:
					saved_cam["zoom"] = cz
		_sim.is_generating = false
		await _finalize_attach(str(res.get("msg", "Realm restored!")), true, has_saved_cam, saved_cam)
		return

	var err_msg: String = str(res.get("msg", "Save unreadable"))
	_trace("loader:load_failed msg=%s" % err_msg)
	_sim.is_generating = false
	if fallback_to_new:
		active_context = "new_world"
		context_changed.emit(active_context)
		await _exec_new_world("%s — forging a new realm..." % err_msg)
		return
	clear_boot_lock()
	busy = false
	finished.emit(false, err_msg, true)
