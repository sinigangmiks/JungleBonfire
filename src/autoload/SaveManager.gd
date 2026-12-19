extends Node

## Living Realms v13.0.0 — Atomic Multi-Slot Compressed Save/Load & Storage Manager.
## Schema v5 persists A* road_paths, milestones_unlocked, fertility_years, farm_meta & volcano calderas
## and loads legacy v1..v4 saves seamlessly (auto-rescaling 320x320 -> 768x768).
## Adds Thread-offloaded load_realm_slot_async(), corrupt-slot quarantine (*.corrupt),
## autosave/generation guards, and crash breadcrumb logging (user://boot_trace.log).
## Stores compact GZIP-compressed binary world snapshots (`user://lr_slot_<name>.lrs`)
## with tiny JSON metadata sidecars (`user://lr_slot_<name>.meta`) so slot menus open
## instantaneously with exact Year/Empires/Cities/Pop/KB info!
## Preserves legacy save_game() / load_game() API for compatibility.

signal save_completed(ok: bool, path: String)
signal load_completed(ok: bool, data: Dictionary)

const SAVE_PATH: String = "user://savegame.json"
const SAVE_TMP_PATH: String = "user://savegame.tmp"
const SAVE_BAK_PATH: String = "user://savegame.bak"
const SAVE_SCHEMA_VERSION: int = 5

const REALM_SLOTS: Array[String] = ["auto", "slot1", "slot2", "slot3"]
const SLOT_PREFIX: String = "user://lr_"
const SLOT_MAGIC: String = "LRSV"

const MAX_DECOMPRESSED_BYTES: int = 67108864 # 64 MB safety cap
const BOOT_TRACE_PATH: String = "user://boot_trace.log"
const BOOT_TRACE_MAX_BYTES: int = 65536 # 64 KB cap

var active_world_sim: RefCounted = null
var active_camera: Camera2D = null
var _saving_in_progress: bool = false
var _loading_in_progress: bool = false


func _ready() -> void:
	cleanup_temp_files()


func append_boot_trace(line: String) -> void:
	var stamp: String = "[%d] %s\n" % [Time.get_ticks_msec(), line]
	var cur_size: int = _get_file_size(BOOT_TRACE_PATH)
	if cur_size > BOOT_TRACE_MAX_BYTES:
		var rf: FileAccess = FileAccess.open(BOOT_TRACE_PATH, FileAccess.READ)
		var tail: String = ""
		if rf != null:
			var full: String = rf.get_as_text()
			rf.close()
			var keep_len: int = mini(full.length(), BOOT_TRACE_MAX_BYTES / 2)
			tail = full.substr(full.length() - keep_len, keep_len)
		var wf: FileAccess = FileAccess.open(BOOT_TRACE_PATH, FileAccess.WRITE)
		if wf != null:
			wf.store_string("[truncated]\n" + tail + stamp)
			wf.flush()
			wf.close()
		return
	var f: FileAccess = null
	if FileAccess.file_exists(BOOT_TRACE_PATH):
		f = FileAccess.open(BOOT_TRACE_PATH, FileAccess.READ_WRITE)
	else:
		f = FileAccess.open(BOOT_TRACE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_string(stamp)
	f.flush()
	f.close()


func read_boot_trace() -> String:
	if not FileAccess.file_exists(BOOT_TRACE_PATH):
		return ""
	var f: FileAccess = FileAccess.open(BOOT_TRACE_PATH, FileAccess.READ)
	if f == null:
		return ""
	var text: String = f.get_as_text()
	f.close()
	return text


func _is_sim_generating(sim: RefCounted) -> bool:
	if sim == null:
		return false
	var gen_var: Variant = sim.get("is_generating")
	return gen_var is bool and bool(gen_var)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _saving_in_progress or _loading_in_progress or _is_sim_generating(active_world_sim):
			return
		if active_world_sim != null and active_world_sim.has_method("get_save_data"):
			save_realm_slot("auto")
		else:
			var sim: Node = get_node_or_null("/root/SimManager")
			if sim != null and is_instance_valid(sim) and sim.get("grid") != null and sim.has_method("get_save_data"):
				save_game()


func bind_realm(world_sim: RefCounted, camera: Camera2D = null) -> void:
	active_world_sim = world_sim
	active_camera = camera if (camera != null and is_instance_valid(camera)) else null


func _is_valid_slot_id(slot_id: String) -> bool:
	return REALM_SLOTS.has(slot_id)


func has_realm_slot(slot_id: String) -> bool:
	if not _is_valid_slot_id(slot_id):
		return false
	var path: String = get_slot_path(slot_id)
	return _get_file_size(path) >= 16 or _get_file_size(path + ".bak") >= 16


func get_slot_meta(slot_id: String) -> Dictionary:
	if not has_realm_slot(slot_id):
		return {}
	var meta: Dictionary = _read_and_validate_json(get_meta_path(slot_id))
	meta["slot"] = slot_id
	meta["exists"] = true
	meta["size_bytes"] = _get_file_size(get_slot_path(slot_id))
	return meta


func get_slot_path(slot_id: String) -> String:
	return "%s%s.lrs" % [SLOT_PREFIX, slot_id]


func get_meta_path(slot_id: String) -> String:
	return "%s%s.meta" % [SLOT_PREFIX, slot_id]


func save_realm_slot(slot_id: String, sim_override: RefCounted = null) -> Dictionary:
	if not _is_valid_slot_id(slot_id):
		save_completed.emit(false, "")
		return {"ok": false, "msg": "Invalid save slot.", "size_kb": 0.0}
	if _saving_in_progress:
		return {"ok": false, "msg": "Save already in progress.", "size_kb": 0.0}
	if _loading_in_progress:
		return {"ok": false, "msg": "Cannot save while loading.", "size_kb": 0.0}
	var target_sim: RefCounted = sim_override if sim_override != null else active_world_sim
	if target_sim == null or not target_sim.has_method("get_save_data"):
		save_completed.emit(false, get_slot_path(slot_id))
		return {"ok": false, "msg": "No active world to save.", "size_kb": 0.0}
	if _is_sim_generating(target_sim):
		return {"ok": false, "msg": "Cannot save while world is generating.", "size_kb": 0.0}
	if target_sim.has_method("is_ready_to_save") and not bool(target_sim.call("is_ready_to_save")):
		return {"ok": false, "msg": "World is not ready to save.", "size_kb": 0.0}
	_saving_in_progress = true

	var fetched: Variant = target_sim.call("get_save_data")
	if not (fetched is Dictionary) or (fetched as Dictionary).is_empty():
		_saving_in_progress = false
		save_completed.emit(false, get_slot_path(slot_id))
		return {"ok": false, "msg": "Failed to capture world state.", "size_kb": 0.0}
	var sim_data: Dictionary = fetched as Dictionary
	if active_camera != null and is_instance_valid(active_camera):
		sim_data["cam_pos"] = active_camera.position
		sim_data["cam_zoom"] = active_camera.zoom.x

	var envelope: Dictionary = {
		"magic": SLOT_MAGIC,
		"schema_version": SAVE_SCHEMA_VERSION,
		"app_version": GameConstants.APP_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"data": sim_data,
	}

	var raw_bytes: PackedByteArray = var_to_bytes(envelope)
	if raw_bytes.is_empty():
		_saving_in_progress = false
		save_completed.emit(false, get_slot_path(slot_id))
		return {"ok": false, "msg": "Serialization failed.", "size_kb": 0.0}

	var path: String = get_slot_path(slot_id)
	var tmp_path: String = path + ".tmp"
	var bak_path: String = path + ".bak"

	# Step 1: write GZIP-compressed snapshot to .tmp
	var wf: FileAccess = FileAccess.open_compressed(tmp_path, FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
	if wf == null:
		_saving_in_progress = false
		save_completed.emit(false, path)
		return {"ok": false, "msg": "Storage write error.", "size_kb": 0.0}
	wf.store_buffer(raw_bytes)
	wf.flush()
	wf.close()

	# Step 2: verify compressed file can reopen and header/payload match!
	var check_bytes: int = _verify_compressed_slot(tmp_path)
	if check_bytes <= 0:
		_remove_if_exists(tmp_path)
		_saving_in_progress = false
		save_completed.emit(false, path)
		return {"ok": false, "msg": "Save verification failed.", "size_kb": 0.0}

	# Step 3: rotate previous valid primary into .bak fallback
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_dst: String = ProjectSettings.globalize_path(path)
	var abs_bak: String = ProjectSettings.globalize_path(bak_path)
	if _get_file_size(path) >= 16:
		var cerr: Error = DirAccess.copy_absolute(abs_dst, abs_bak)
		if cerr != OK:
			push_warning("SaveManager: backup copy failed for %s (err %d)" % [slot_id, cerr])

	# Step 4: atomic rename .tmp -> .lrs (remove dst on Windows if rename fails)
	var rerr: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if rerr != OK:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(abs_dst)
		rerr = DirAccess.rename_absolute(abs_tmp, abs_dst)
		if rerr != OK:
			_remove_if_exists(tmp_path)
			_saving_in_progress = false
			save_completed.emit(false, path)
			return {"ok": false, "msg": "Could not commit save file.", "size_kb": 0.0}

	# Step 5: write tiny JSON metadata sidecar for instant UI display
	var meta: Dictionary = {
		"slot": slot_id,
		"schema_version": SAVE_SCHEMA_VERSION,
		"app_version": GameConstants.APP_VERSION,
		"saved_at_unix": int(envelope["saved_at_unix"]),
		"year": int(sim_data.get("year", 1)),
		"era": str(sim_data.get("era_name", "Age of Dawn")),
		"empires": int(sim_data.get("meta_alive_empires", 0)),
		"cities": int(sim_data.get("meta_cities", 0)),
		"pop": int(sim_data.get("meta_pop", 0)),
		"seed": int(sim_data.get("world_seed", 0)),
		"size_bytes": _get_file_size(path),
	}
	var mf: FileAccess = FileAccess.open(get_meta_path(slot_id), FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(meta))
		mf.close()

	_saving_in_progress = false
	var kb: float = float(meta["size_bytes"]) / 1024.0
	save_completed.emit(true, path)
	return {"ok": true, "msg": "Saved (%s · %.0f KB)" % [slot_id.capitalize(), kb], "size_kb": kb, "meta": meta}


func _quarantine_corrupt_slot(slot_id: String) -> void:
	var path: String = get_slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return
	var abs_src: String = ProjectSettings.globalize_path(path)
	var abs_dst: String = ProjectSettings.globalize_path(path + ".corrupt")
	if FileAccess.file_exists(path + ".corrupt"):
		DirAccess.remove_absolute(abs_dst)
	DirAccess.rename_absolute(abs_src, abs_dst)
	append_boot_trace("quarantined corrupt slot: " + slot_id)


func _thread_decode_slot(job: Dictionary) -> Dictionary:
	# Pure data only: NO SceneTree/Node access, NO signals!
	var path: String = str(job.get("path", ""))
	var bak_path: String = str(job.get("bak_path", ""))
	var env: Dictionary = _read_compressed_slot_pure(path)
	var used_bak: bool = false
	var primary_failed: bool = false
	if env.is_empty():
		if str(job.get("has_primary", "0")) == "1":
			primary_failed = true
		if FileAccess.file_exists(bak_path):
			env = _read_compressed_slot_pure(bak_path)
			used_bak = not env.is_empty()
	if env.is_empty():
		return {"ok": false, "msg": "Save slot empty or unreadable.", "used_bak": false, "primary_failed": primary_failed, "env": {}}
	return {"ok": true, "msg": "", "used_bak": used_bak, "primary_failed": primary_failed, "env": env}


func _read_compressed_slot_pure(path: String) -> Dictionary:
	if not FileAccess.file_exists(path) or _get_file_size(path) < 16:
		return {}
	var rf: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if rf == null:
		return {}
	var buf: PackedByteArray = _read_all_compressed(rf)
	rf.close()
	if buf.size() < 16:
		return {}
	var dec: Variant = bytes_to_var(buf)
	if not (dec is Dictionary):
		return {}
	var d: Dictionary = dec as Dictionary
	if str(d.get("magic", "")) != SLOT_MAGIC or not (d.get("data", null) is Dictionary):
		return {}
	return d


func _thread_write_slot(job: Dictionary) -> Dictionary:
	# Pure data only: NO SceneTree/Node access, NO signals!
	var envelope: Dictionary = job["envelope"] as Dictionary
	var tmp_path: String = str(job["tmp_path"])
	var abs_tmp: String = str(job["abs_tmp"])
	var abs_dst: String = str(job["abs_dst"])
	var abs_bak: String = str(job["abs_bak"])
	var path: String = str(job["path"])
	var meta_path: String = str(job["meta_path"])
	var meta: Dictionary = job["meta"] as Dictionary

	var raw_bytes: PackedByteArray = var_to_bytes(envelope)
	if raw_bytes.is_empty():
		return {"ok": false, "msg": "Serialization failed.", "size_bytes": 0}

	var wf: FileAccess = FileAccess.open_compressed(tmp_path, FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
	if wf == null:
		return {"ok": false, "msg": "Storage write error.", "size_bytes": 0}
	wf.store_buffer(raw_bytes)
	wf.flush()
	wf.close()

	var check_bytes: int = _verify_compressed_slot(tmp_path)
	if check_bytes <= 0:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(abs_tmp)
		return {"ok": false, "msg": "Save verification failed.", "size_bytes": 0}

	if _get_file_size(path) >= 16:
		DirAccess.copy_absolute(abs_dst, abs_bak)

	var rerr: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if rerr != OK:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(abs_dst)
		rerr = DirAccess.rename_absolute(abs_tmp, abs_dst)
		if rerr != OK:
			if FileAccess.file_exists(tmp_path):
				DirAccess.remove_absolute(abs_tmp)
			return {"ok": false, "msg": "Could not commit save file.", "size_bytes": 0}

	var final_size: int = _get_file_size(path)
	meta["size_bytes"] = final_size
	var mf: FileAccess = FileAccess.open(meta_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string(JSON.stringify(meta))
		mf.close()
	return {"ok": true, "msg": "", "size_bytes": final_size, "meta": meta}


func save_realm_slot_async(slot_id: String, sim_override: RefCounted = null) -> Dictionary:
	if not _is_valid_slot_id(slot_id):
		save_completed.emit(false, "")
		return {"ok": false, "msg": "Invalid save slot.", "size_kb": 0.0}
	if _saving_in_progress:
		return {"ok": false, "msg": "Save already in progress.", "size_kb": 0.0}
	if _loading_in_progress:
		return {"ok": false, "msg": "Cannot save while loading.", "size_kb": 0.0}
	var target_sim: RefCounted = sim_override if sim_override != null else active_world_sim
	if target_sim == null or not target_sim.has_method("get_save_data"):
		save_completed.emit(false, get_slot_path(slot_id))
		return {"ok": false, "msg": "No active world to save.", "size_kb": 0.0}
	if _is_sim_generating(target_sim):
		return {"ok": false, "msg": "Cannot save while world is generating.", "size_kb": 0.0}
	if target_sim.has_method("is_ready_to_save") and not bool(target_sim.call("is_ready_to_save")):
		return {"ok": false, "msg": "World is not ready to save.", "size_kb": 0.0}
	_saving_in_progress = true
	var fetched: Variant = target_sim.call("get_save_data")
	if not (fetched is Dictionary) or (fetched as Dictionary).is_empty():
		_saving_in_progress = false
		save_completed.emit(false, get_slot_path(slot_id))
		return {"ok": false, "msg": "Failed to capture world state.", "size_kb": 0.0}
	var sim_data: Dictionary = fetched as Dictionary
	if active_camera != null and is_instance_valid(active_camera):
		sim_data["cam_pos"] = active_camera.position
		sim_data["cam_zoom"] = active_camera.zoom.x
	var saved_at: int = int(Time.get_unix_time_from_system())
	var path: String = get_slot_path(slot_id)
	var tmp_path: String = path + ".tmp"
	var bak_path: String = path + ".bak"
	var envelope: Dictionary = {
		"magic": SLOT_MAGIC,
		"schema_version": SAVE_SCHEMA_VERSION,
		"app_version": GameConstants.APP_VERSION,
		"saved_at_unix": saved_at,
		"data": sim_data,
	}
	var meta: Dictionary = {
		"slot": slot_id,
		"schema_version": SAVE_SCHEMA_VERSION,
		"app_version": GameConstants.APP_VERSION,
		"saved_at_unix": saved_at,
		"year": int(sim_data.get("year", 1)),
		"era": str(sim_data.get("era_name", "Age of Dawn")),
		"empires": int(sim_data.get("meta_alive_empires", 0)),
		"cities": int(sim_data.get("meta_cities", 0)),
		"pop": int(sim_data.get("meta_pop", 0)),
		"seed": int(sim_data.get("world_seed", 0)),
		"size_bytes": 0,
	}
	var job: Dictionary = {
		"envelope": envelope,
		"path": path,
		"tmp_path": tmp_path,
		"meta_path": get_meta_path(slot_id),
		"abs_tmp": ProjectSettings.globalize_path(tmp_path),
		"abs_dst": ProjectSettings.globalize_path(path),
		"abs_bak": ProjectSettings.globalize_path(bak_path),
		"meta": meta,
	}
	var th := Thread.new()
	var start_err: Error = th.start(_thread_write_slot.bind(job))
	if start_err != OK:
		_saving_in_progress = false
		return save_realm_slot(slot_id, target_sim)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	while th.is_alive():
		if tree != null:
			await tree.process_frame
		else:
			OS.delay_msec(2)
	var res_var: Variant = th.wait_to_finish()
	_saving_in_progress = false
	if not (res_var is Dictionary) or not bool((res_var as Dictionary).get("ok", false)):
		var emsg: String = str((res_var as Dictionary).get("msg", "Save failed.")) if (res_var is Dictionary) else "Save failed."
		save_completed.emit(false, path)
		return {"ok": false, "msg": emsg, "size_kb": 0.0}
	var res: Dictionary = res_var as Dictionary
	var kb: float = float(int(res.get("size_bytes", 0))) / 1024.0
	save_completed.emit(true, path)
	return {"ok": true, "msg": "Saved (%s · %.0f KB)" % [slot_id.capitalize(), kb], "size_kb": kb, "meta": res.get("meta", meta)}


func load_realm_slot_async(slot_id: String, sim_override: RefCounted = null, progress: Callable = Callable()) -> Dictionary:
	if not _is_valid_slot_id(slot_id):
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Invalid save slot.", "data": {}}
	if _loading_in_progress:
		return {"ok": false, "msg": "Load already in progress.", "data": {}}
	_loading_in_progress = true
	append_boot_trace("load_slot_async start: " + slot_id)
	if progress.is_valid():
		progress.call(0.05, "Reading save file...")

	var path: String = get_slot_path(slot_id)
	var bak_path: String = path + ".bak"
	var job: Dictionary = {
		"path": path,
		"bak_path": bak_path,
		"has_primary": "1" if FileAccess.file_exists(path) else "0",
	}
	var th := Thread.new()
	var start_err: Error = th.start(_thread_decode_slot.bind(job))
	var res: Dictionary = {}
	if start_err == OK:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		while th.is_alive():
			if tree != null:
				await tree.process_frame
			else:
				OS.delay_msec(2)
		var res_var: Variant = th.wait_to_finish()
		res = res_var as Dictionary if (res_var is Dictionary) else {"ok": false, "msg": "Decode thread error."}
	else:
		res = _thread_decode_slot(job)

	if not bool(res.get("ok", false)):
		if bool(res.get("primary_failed", false)):
			_quarantine_corrupt_slot(slot_id)
		_loading_in_progress = false
		load_completed.emit(false, {})
		return {"ok": false, "msg": str(res.get("msg", "Save slot empty or unreadable.")), "data": {}}

	var env: Dictionary = res["env"] as Dictionary
	var used_bak: bool = bool(res.get("used_bak", false))
	var schema_ver: int = int(env.get("schema_version", 2))
	if schema_ver < 1 or schema_ver > SAVE_SCHEMA_VERSION:
		_loading_in_progress = false
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Unsupported save schema (v%d)." % schema_ver, "data": {}}

	var data_var: Variant = env.get("data", {})
	if not (data_var is Dictionary) or (data_var as Dictionary).is_empty():
		_quarantine_corrupt_slot(slot_id)
		_loading_in_progress = false
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Corrupt save payload.", "data": {}}
	var sim_data: Dictionary = data_var as Dictionary
	if not sim_data.has("owner_grid") or not (sim_data["owner_grid"] is PackedInt32Array) or not sim_data.has("kingdoms"):
		_quarantine_corrupt_slot(slot_id)
		_loading_in_progress = false
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Save missing required world grids.", "data": {}}
	if schema_ver <= 3 and sim_data.has("cam_pos") and sim_data["cam_pos"] is Vector2:
		sim_data["cam_pos"] = (sim_data["cam_pos"] as Vector2) * 1.2

	if progress.is_valid():
		progress.call(0.18, "Restoring realm...")
	append_boot_trace("load_slot_async decoded ok (schema v%d)" % schema_ver)

	var target_sim: RefCounted = sim_override if sim_override != null else active_world_sim
	if target_sim != null:
		if target_sim.has_method("release_world_memory"):
			target_sim.call("release_world_memory")
		var ok_apply: bool = true
		if target_sim.has_method("load_save_async"):
			var ok_async_v: Variant = await target_sim.call("load_save_async", sim_data, progress)
			ok_apply = bool(ok_async_v) if (ok_async_v is bool) else true
		elif target_sim.has_method("load_save_data"):
			var ok_v: Variant = target_sim.call("load_save_data", sim_data)
			ok_apply = bool(ok_v) if (ok_v is bool) else true
		if not ok_apply:
			_quarantine_corrupt_slot(slot_id)
			_loading_in_progress = false
			load_completed.emit(false, {})
			return {"ok": false, "msg": "World failed to restore.", "data": {}}

	_loading_in_progress = false
	append_boot_trace("load_slot_async applied ok: " + slot_id)
	load_completed.emit(true, sim_data)
	var suffix: String = " (recovered backup)" if used_bak else ""
	return {
		"ok": true,
		"msg": "Loaded %s Y%d%s" % [slot_id.capitalize(), int(sim_data.get("year", 1)), suffix],
		"data": sim_data,
	}


func load_realm_slot(slot_id: String, sim_override: RefCounted = null) -> Dictionary:
	if _loading_in_progress:
		return {"ok": false, "msg": "Load already in progress.", "data": {}}
	var path: String = get_slot_path(slot_id)
	var bak_path: String = path + ".bak"
	var primary_existed: bool = FileAccess.file_exists(path)
	var env: Dictionary = _read_compressed_slot(path)
	var used_bak: bool = false
	if env.is_empty() and FileAccess.file_exists(bak_path):
		env = _read_compressed_slot(bak_path)
		used_bak = not env.is_empty()
	if env.is_empty():
		if primary_existed:
			_quarantine_corrupt_slot(slot_id)
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Save slot empty or unreadable.", "data": {}}

	var schema_ver: int = int(env.get("schema_version", 2))
	if schema_ver < 1 or schema_ver > SAVE_SCHEMA_VERSION:
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Unsupported save schema (v%d)." % schema_ver, "data": {}}

	var data_var: Variant = env.get("data", {})
	if not (data_var is Dictionary):
		_quarantine_corrupt_slot(slot_id)
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Corrupt save payload.", "data": {}}
	var sim_data: Dictionary = data_var as Dictionary
	if schema_ver <= 3 and sim_data.has("cam_pos") and sim_data["cam_pos"] is Vector2:
		sim_data["cam_pos"] = (sim_data["cam_pos"] as Vector2) * 1.2

	var target_sim: RefCounted = sim_override if sim_override != null else active_world_sim
	if target_sim != null and target_sim.has_method("load_save_data"):
		var ok_apply: Variant = target_sim.call("load_save_data", sim_data)
		if ok_apply is bool and not ok_apply:
			_quarantine_corrupt_slot(slot_id)
			load_completed.emit(false, {})
			return {"ok": false, "msg": "World failed to restore.", "data": {}}

	load_completed.emit(true, sim_data)
	var suffix: String = " (recovered backup)" if used_bak else ""
	return {
		"ok": true,
		"msg": "Loaded %s Y%d%s" % [slot_id.capitalize(), int(sim_data.get("year", 1)), suffix],
		"data": sim_data,
	}


func get_slot_info(slot_id: String) -> Dictionary:
	if not has_realm_slot(slot_id):
		return {"slot": slot_id, "exists": false, "size_bytes": 0}
	var path: String = get_slot_path(slot_id)
	var mpath: String = get_meta_path(slot_id)
	var meta: Dictionary = _read_and_validate_json(mpath)
	var total_b: int = _get_file_size(path) + _get_file_size(path + ".bak") + _get_file_size(mpath)
	meta["slot"] = slot_id
	meta["exists"] = true
	meta["total_bytes"] = total_b
	meta["size_bytes"] = _get_file_size(path)
	return meta


func delete_realm_slot(slot_id: String) -> void:
	if not _is_valid_slot_id(slot_id):
		return
	var p: String = get_slot_path(slot_id)
	_remove_if_exists(p)
	_remove_if_exists(p + ".tmp")
	_remove_if_exists(p + ".bak")
	_remove_if_exists(p + ".corrupt")
	_remove_if_exists(get_meta_path(slot_id))


func get_total_storage_bytes() -> int:
	var total: int = 0
	for s: String in REALM_SLOTS:
		var p: String = get_slot_path(s)
		total += _get_file_size(p) + _get_file_size(p + ".tmp") + _get_file_size(p + ".bak") + _get_file_size(get_meta_path(s))
	total += _get_file_size(SAVE_PATH) + _get_file_size(SAVE_BAK_PATH) + _get_file_size(SAVE_TMP_PATH)
	return total


func cleanup_temp_files() -> void:
	for s: String in REALM_SLOTS:
		_remove_if_exists(get_slot_path(s) + ".tmp")
	_remove_if_exists(SAVE_TMP_PATH)


func _read_all_compressed(rf: FileAccess) -> PackedByteArray:
	var out := PackedByteArray()
	while out.size() <= MAX_DECOMPRESSED_BYTES:
		var chunk: PackedByteArray = rf.get_buffer(65536)
		if chunk.is_empty():
			break
		out.append_array(chunk)
	if out.size() > MAX_DECOMPRESSED_BYTES:
		return PackedByteArray()
	return out


func _verify_compressed_slot(path: String) -> int:
	var rf: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if rf == null:
		return 0
	var buf: PackedByteArray = _read_all_compressed(rf)
	rf.close()
	if buf.size() < 16:
		return 0
	var dec: Variant = bytes_to_var(buf)
	if not (dec is Dictionary):
		return 0
	var d: Dictionary = dec as Dictionary
	if str(d.get("magic", "")) != SLOT_MAGIC or not (d.get("data", null) is Dictionary):
		return 0
	return buf.size()


func _read_compressed_slot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path) or _get_file_size(path) < 16:
		return {}
	var rf: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if rf == null:
		return {}
	var buf: PackedByteArray = _read_all_compressed(rf)
	rf.close()
	if buf.size() < 16:
		return {}
	var dec: Variant = bytes_to_var(buf)
	if not (dec is Dictionary):
		return {}
	var d: Dictionary = dec as Dictionary
	if str(d.get("magic", "")) != SLOT_MAGIC or not (d.get("data", null) is Dictionary):
		return {}
	return d


func _get_file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var sz: int = f.get_length()
	f.close()
	return sz


# --- Legacy JSON API (kept intact for compatibility) ---

func save_game(override_data: Dictionary = {}) -> bool:
	var sim_data: Dictionary = override_data
	if sim_data.is_empty():
		var sim: Node = get_node_or_null("/root/SimManager")
		if sim == null or not sim.has_method("get_save_data"):
			save_completed.emit(false, SAVE_PATH)
			return false
		var fetched: Variant = sim.call("get_save_data")
		if not (fetched is Dictionary):
			save_completed.emit(false, SAVE_PATH)
			return false
		sim_data = fetched
	var envelope: Dictionary = {
		"schema_version": 1,
		"app_version": GameConstants.APP_VERSION,
		"saved_at_unix": Time.get_unix_time_from_system(),
		"data": sim_data,
	}
	var serialized: String = JSON.stringify(envelope)
	if serialized.is_empty():
		save_completed.emit(false, SAVE_PATH)
		return false
	var tmp_file: FileAccess = FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if tmp_file == null:
		save_completed.emit(false, SAVE_PATH)
		return false
	tmp_file.store_string(serialized)
	tmp_file.flush()
	tmp_file.close()
	if _read_and_validate_json(SAVE_TMP_PATH).is_empty():
		_remove_if_exists(SAVE_TMP_PATH)
		save_completed.emit(false, SAVE_PATH)
		return false
	var abs_tmp: String = ProjectSettings.globalize_path(SAVE_TMP_PATH)
	var abs_save: String = ProjectSettings.globalize_path(SAVE_PATH)
	var abs_bak: String = ProjectSettings.globalize_path(SAVE_BAK_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(abs_save, abs_bak)
	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_save)
	if rename_err != OK:
		if FileAccess.file_exists(SAVE_BAK_PATH):
			DirAccess.remove_absolute(abs_save)
		rename_err = DirAccess.rename_absolute(abs_tmp, abs_save)
		if rename_err != OK:
			save_completed.emit(false, SAVE_PATH)
			return false
	save_completed.emit(true, SAVE_PATH)
	return true


func load_game() -> Dictionary:
	var envelope: Dictionary = _read_and_validate_json(SAVE_PATH) if FileAccess.file_exists(SAVE_PATH) else {}
	if envelope.is_empty() and FileAccess.file_exists(SAVE_BAK_PATH):
		envelope = _read_and_validate_json(SAVE_BAK_PATH)
	if envelope.is_empty():
		load_completed.emit(false, {})
		return {}
	var payload: Variant = envelope.get("data", {})
	if not (payload is Dictionary):
		load_completed.emit(false, {})
		return {}
	load_completed.emit(true, payload as Dictionary)
	return payload as Dictionary


func has_save() -> bool:
	for s: String in REALM_SLOTS:
		if FileAccess.file_exists(get_slot_path(s)) or FileAccess.file_exists(get_slot_path(s) + ".bak"):
			return true
	return FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(SAVE_BAK_PATH)


func delete_save() -> void:
	for s: String in REALM_SLOTS:
		delete_realm_slot(s)
	_remove_if_exists(SAVE_PATH)
	_remove_if_exists(SAVE_TMP_PATH)
	_remove_if_exists(SAVE_BAK_PATH)


func _read_and_validate_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text: String = f.get_as_text()
	f.close()
	if text.strip_edges().is_empty():
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return {}
	return parser.data as Dictionary


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
