extends Node

## Living Realms v15.8.0 — Crash-Proof 5-Slot Atomic Save/Load & Storage Manager.
## Schema v7 persists full world state across 5 dedicated realm slots (`slot1`..`slot5`).
## Autosave and app-pause saves bind strictly to `active_slot_id` (never overwriting other slots).
## Legacy `user://lr_auto.lrs` migrates safely into the first empty slot on boot.
## Uses pure main-thread frame-sliced GZIP reads (ZERO worker Thread.new() crashes on Android!),
## atomic `.tmp` -> verify -> `.bak` -> rename commits for both `.lrs` and `.meta`,
## corrupt-slot quarantine (*.corrupt), and boot_trace.log diagnostics.

signal save_completed(ok: bool, path: String)
signal load_completed(ok: bool, data: Dictionary)

const SAVE_PATH: String = "user://savegame.json"
const SAVE_TMP_PATH: String = "user://savegame.tmp"
const SAVE_BAK_PATH: String = "user://savegame.bak"
const SAVE_SCHEMA_VERSION: int = 7

const REALM_SLOTS: Array[String] = ["slot1", "slot2", "slot3", "slot4", "slot5"]
const LEGACY_AUTO_SLOT: String = "auto"
const SLOT_PREFIX: String = "user://lr_"
const SLOT_MAGIC: String = "LRSV"

const MAX_DECOMPRESSED_BYTES: int = 67108864 # 64 MB safety cap
const BOOT_TRACE_PATH: String = "user://boot_trace.log"
const BOOT_TRACE_MAX_BYTES: int = 65536 # 64 KB cap

const REALM_ADJECTIVES: Array[String] = [
	"Ashen", "Sunken", "Gilded", "Iron", "Amber", "Verdant", "Crowned", "Frost",
	"Sovereign", "Oaken", "Storm", "Sunlit", "Hollow", "Crimson", "Briar", "Silver",
]
const REALM_NOUNS: Array[String] = [
	"March", "Vale", "Reach", "Crown", "Throne", "Expanse", "Basin", "Highlands",
	"Coast", "Dominion", "Shire", "Sanctum", "Frontier", "Keep", "Realm", "Sands",
]

var active_world_sim: RefCounted = null
var active_camera: Camera2D = null
var active_slot_id: String = ""
var _saving_in_progress: bool = false
var _loading_in_progress: bool = false


func _ready() -> void:
	cleanup_temp_files()
	migrate_legacy_auto_if_needed()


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
		# Bind app-pause saves strictly to the currently active slot (never overwrite another realm!).
		if active_world_sim != null and active_world_sim.has_method("get_save_data") and _is_valid_slot_id(active_slot_id):
			save_realm_slot(active_slot_id)
		else:
			var sim: Node = get_node_or_null("/root/SimManager")
			if sim != null and is_instance_valid(sim) and sim.get("grid") != null and sim.has_method("get_save_data"):
				save_game()


func bind_realm(world_sim: RefCounted, camera: Camera2D = null) -> void:
	active_world_sim = world_sim
	active_camera = camera if (camera != null and is_instance_valid(camera)) else null


func set_active_slot(slot_id: String) -> void:
	if _is_valid_slot_id(slot_id) or slot_id == LEGACY_AUTO_SLOT or slot_id.is_empty():
		active_slot_id = slot_id


func get_active_slot() -> String:
	return active_slot_id


func _is_valid_slot_id(slot_id: String) -> bool:
	return REALM_SLOTS.has(slot_id)


func _is_loadable_slot_id(slot_id: String) -> bool:
	return _is_valid_slot_id(slot_id) or slot_id == LEGACY_AUTO_SLOT


func has_realm_slot(slot_id: String) -> bool:
	if not _is_loadable_slot_id(slot_id):
		return false
	var path: String = get_slot_path(slot_id)
	return _get_file_size(path) >= 16 or _get_file_size(path + ".bak") >= 16


func has_any_realm_slot() -> bool:
	for sid: String in REALM_SLOTS:
		if has_realm_slot(sid):
			return true
	return has_realm_slot(LEGACY_AUTO_SLOT)


func get_first_empty_slot_id() -> String:
	for sid: String in REALM_SLOTS:
		if not has_realm_slot(sid):
			return sid
	return ""


func get_latest_slot_id() -> String:
	var best_sid: String = ""
	var best_ts: int = -1
	for sid: String in REALM_SLOTS:
		if not has_realm_slot(sid):
			continue
		var info: Dictionary = get_slot_info(sid)
		var ts: int = int(info.get("last_saved", info.get("saved_at_unix", 0)))
		if best_sid.is_empty() or ts >= best_ts:
			best_ts = ts
			best_sid = sid
	if best_sid.is_empty() and has_realm_slot(LEGACY_AUTO_SLOT):
		return LEGACY_AUTO_SLOT
	return best_sid


func get_all_slot_summaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid: String in REALM_SLOTS:
		out.append(get_slot_info(sid))
	return out


func _derive_realm_and_sovereign(sim_data: Dictionary) -> Dictionary:
	var rname: String = str(sim_data.get("realm_name", "")).strip_edges()
	var sname: String = str(sim_data.get("sovereign_name", "")).strip_edges()
	var kingdoms_v: Variant = sim_data.get("kingdoms", [])
	var top_k: Dictionary = {}
	if kingdoms_v is Array:
		var best_score: int = -1
		for kv in (kingdoms_v as Array):
			if not (kv is Dictionary):
				continue
			var kd: Dictionary = kv as Dictionary
			if not bool(kd.get("alive", true)):
				continue
			var sc: int = int(kd.get("cities_count", kd.get("kills", 0))) + 1
			if sc > best_score:
				best_score = sc
				top_k = kd
	if rname.is_empty():
		var seed_v: int = absi(int(sim_data.get("world_seed", 0)))
		var adj: String = REALM_ADJECTIVES[seed_v % REALM_ADJECTIVES.size()]
		var noun: String = REALM_NOUNS[(seed_v / 17 + 3) % REALM_NOUNS.size()]
		if seed_v == 0 and not top_k.is_empty():
			rname = "%s Realm" % str(top_k.get("name", "Eldermark"))
		else:
			rname = "%s %s" % [adj, noun]
	if sname.is_empty():
		if not top_k.is_empty():
			var leader: String = str(top_k.get("leader_name", top_k.get("king_name", ""))).strip_edges()
			sname = leader if not leader.is_empty() else ("%s Crown" % str(top_k.get("name", "Elder")))
		else:
			sname = "The Chronicler"
	return {"realm_name": rname, "sovereign_name": sname}


func _write_meta_atomic(slot_id: String, meta: Dictionary) -> bool:
	var mpath: String = get_meta_path(slot_id)
	var mtmp: String = mpath + ".tmp"
	var mf: FileAccess = FileAccess.open(mtmp, FileAccess.WRITE)
	if mf == null:
		return false
	mf.store_string(JSON.stringify(meta))
	mf.flush()
	mf.close()
	if _read_and_validate_json(mtmp).is_empty():
		_remove_if_exists(mtmp)
		return false
	var abs_tmp: String = ProjectSettings.globalize_path(mtmp)
	var abs_dst: String = ProjectSettings.globalize_path(mpath)
	var rerr: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if rerr != OK:
		if FileAccess.file_exists(mpath):
			DirAccess.remove_absolute(abs_dst)
		rerr = DirAccess.rename_absolute(abs_tmp, abs_dst)
		if rerr != OK:
			_remove_if_exists(mtmp)
			return false
	return true


func migrate_legacy_auto_if_needed() -> String:
	var auto_path: String = get_slot_path(LEGACY_AUTO_SLOT)
	var auto_bak: String = auto_path + ".bak"
	var candidates: Array[String] = []
	if _get_file_size(auto_path) >= 16:
		candidates.append(auto_path)
	if _get_file_size(auto_bak) >= 16:
		candidates.append(auto_bak)
	if candidates.is_empty():
		return ""
	var target_slot: String = get_first_empty_slot_id()
	if target_slot.is_empty():
		append_boot_trace("legacy_auto preserved (all 5 slots full)")
		return ""
	var src_path: String = ""
	var migrated_from_bak: bool = false
	for cand: String in candidates:
		if _verify_compressed_slot(cand) > 0:
			src_path = cand
			migrated_from_bak = (cand == auto_bak)
			break
	if src_path.is_empty():
		append_boot_trace("legacy_auto corrupt (primary and backup unreadable)")
		return ""
	var dst_path: String = get_slot_path(target_slot)
	var tmp_path: String = dst_path + ".tmp"
	var abs_src: String = ProjectSettings.globalize_path(src_path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_dst: String = ProjectSettings.globalize_path(dst_path)
	var cerr: Error = DirAccess.copy_absolute(abs_src, abs_tmp)
	if cerr != OK or _verify_compressed_slot(tmp_path) <= 0:
		_remove_if_exists(tmp_path)
		return ""
	var rerr: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if rerr != OK:
		if FileAccess.file_exists(dst_path):
			DirAccess.remove_absolute(abs_dst)
		rerr = DirAccess.rename_absolute(abs_tmp, abs_dst)
		if rerr != OK:
			_remove_if_exists(tmp_path)
			return ""
	var meta: Dictionary = {} if migrated_from_bak else _read_and_validate_json(get_meta_path(LEGACY_AUTO_SLOT))
	if meta.is_empty():
		var env: Dictionary = _read_compressed_slot(dst_path)
		var sd: Dictionary = env.get("data", {}) as Dictionary
		var names: Dictionary = _derive_realm_and_sovereign(sd)
		meta = {
			"schema_version": int(env.get("schema_version", SAVE_SCHEMA_VERSION)),
			"app_version": str(env.get("app_version", GameConstants.APP_VERSION)),
			"saved_at_unix": int(env.get("saved_at_unix", Time.get_unix_time_from_system())),
			"year": int(sd.get("year", 1)),
			"era": str(sd.get("era_name", "Age of Dawn")),
			"empires": int(sd.get("meta_alive_empires", 0)),
			"cities": int(sd.get("meta_cities", 0)),
			"pop": int(sd.get("meta_pop", 0)),
			"seed": int(sd.get("world_seed", 0)),
			"world_size": str(sd.get("world_size", "standard")),
			"map_size": int(sd.get("map_size", sd.get("map_w", 512))),
			"realm_name": names["realm_name"],
			"sovereign_name": names["sovereign_name"],
		}
	if str(meta.get("realm_name", "")).strip_edges().is_empty():
		var env2: Dictionary = _read_compressed_slot(dst_path)
		var names2: Dictionary = _derive_realm_and_sovereign(env2.get("data", {}) as Dictionary)
		meta["realm_name"] = names2["realm_name"]
		meta["sovereign_name"] = names2["sovereign_name"]
	meta["slot"] = target_slot
	meta["last_saved"] = int(meta.get("last_saved", meta.get("saved_at_unix", Time.get_unix_time_from_system())))
	meta["saved_at_unix"] = int(meta["last_saved"])
	meta["size_bytes"] = _get_file_size(dst_path)
	meta["migrated_from"] = LEGACY_AUTO_SLOT + (".bak" if migrated_from_bak else "")
	if not _write_meta_atomic(target_slot, meta):
		append_boot_trace("legacy_auto meta write failed for %s (rolling back dst, keeping legacy)" % target_slot)
		_remove_if_exists(dst_path)
		return ""
	# Archive legacy auto slot safely instead of deleting blindly.
	var archive_ok: bool = true
	if FileAccess.file_exists(auto_path):
		var abs_auto: String = ProjectSettings.globalize_path(auto_path)
		var abs_mig: String = ProjectSettings.globalize_path(auto_path + ".migrated")
		if FileAccess.file_exists(auto_path + ".migrated"):
			DirAccess.remove_absolute(abs_mig)
		var aerr: Error = DirAccess.rename_absolute(abs_auto, abs_mig)
		archive_ok = (aerr == OK)
		if not archive_ok:
			# Verify dst_path is intact before removing auto_path so next boot doesn't clone into another slot
			if _verify_compressed_slot(dst_path) > 0:
				DirAccess.remove_absolute(abs_auto)
				archive_ok = not FileAccess.file_exists(auto_path)
			append_boot_trace("legacy_auto archive rename failed (err %d); cleaned=%s" % [aerr, str(archive_ok)])
	if archive_ok:
		_remove_if_exists(auto_bak)
		_remove_if_exists(get_meta_path(LEGACY_AUTO_SLOT))
	append_boot_trace("migrated legacy auto%s -> %s" % [".bak" if migrated_from_bak else "", target_slot])
	return target_slot


func precheck_slot_readable(slot_id: String) -> bool:
	if not _is_loadable_slot_id(slot_id):
		return false
	var path: String = get_slot_path(slot_id)
	var bak_path: String = path + ".bak"
	var p_exists: bool = FileAccess.file_exists(path)
	var b_exists: bool = FileAccess.file_exists(bak_path)
	if not p_exists and not b_exists:
		return false
	if p_exists and _verify_compressed_slot(path) > 0:
		return true
	if b_exists and _verify_compressed_slot(bak_path) > 0:
		return true
	if p_exists:
		_quarantine_corrupt_slot(slot_id)
	if b_exists:
		_quarantine_corrupt_bak(slot_id)
	if active_slot_id == slot_id and not has_realm_slot(slot_id):
		active_slot_id = ""
	return false


func _get_effective_slot_bytes(slot_id: String) -> int:
	var p: String = get_slot_path(slot_id)
	var sz: int = _get_file_size(p)
	if sz >= 16:
		return sz
	var bsz: int = _get_file_size(p + ".bak")
	return bsz if bsz >= 16 else 0


func get_slot_meta(slot_id: String) -> Dictionary:
	if not has_realm_slot(slot_id):
		return {}
	var meta: Dictionary = _read_and_validate_json(get_meta_path(slot_id))
	meta["slot"] = slot_id
	meta["exists"] = true
	meta["size_bytes"] = _get_effective_slot_bytes(slot_id)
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
		sim_data["cam_iso"] = true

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

	# Step 5: write tiny JSON metadata sidecar atomically for instant UI display
	var names: Dictionary = _derive_realm_and_sovereign(sim_data)
	var saved_ts: int = int(envelope["saved_at_unix"])
	var meta: Dictionary = {
		"slot": slot_id,
		"realm_name": str(names["realm_name"]),
		"sovereign_name": str(names["sovereign_name"]),
		"schema_version": SAVE_SCHEMA_VERSION,
		"app_version": GameConstants.APP_VERSION,
		"saved_at_unix": saved_ts,
		"last_saved": saved_ts,
		"year": int(sim_data.get("year", 1)),
		"era": str(sim_data.get("era_name", "Age of Dawn")),
		"empires": int(sim_data.get("meta_alive_empires", 0)),
		"cities": int(sim_data.get("meta_cities", 0)),
		"pop": int(sim_data.get("meta_pop", 0)),
		"seed": int(sim_data.get("world_seed", 0)),
		"world_size": str(sim_data.get("world_size", "standard")),
		"map_w": int(sim_data.get("map_w", sim_data.get("map_size", 512))),
		"map_h": int(sim_data.get("map_h", sim_data.get("map_size", 256))),
		"chunks_x": int(sim_data.get("chunks_x", sim_data.get("chunks_per_side", 8))),
		"chunks_y": int(sim_data.get("chunks_y", sim_data.get("chunks_per_side", 4))),
		"map_size": int(sim_data.get("map_size", sim_data.get("map_w", 512))),
		"chunks_per_side": int(sim_data.get("chunks_per_side", sim_data.get("chunks_x", 8))),
		"size_bytes": _get_file_size(path),
	}
	_write_meta_atomic(slot_id, meta)
	active_slot_id = slot_id

	_saving_in_progress = false
	var kb: float = float(meta["size_bytes"]) / 1024.0
	save_completed.emit(true, path)
	return {"ok": true, "msg": "Saved %s (%s · %.0f KB)" % [str(meta["realm_name"]), slot_id.capitalize(), kb], "size_kb": kb, "meta": meta}


func _quarantine_file(path: String, label: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var abs_src: String = ProjectSettings.globalize_path(path)
	var abs_dst: String = ProjectSettings.globalize_path(path + ".corrupt")
	if FileAccess.file_exists(path + ".corrupt"):
		DirAccess.remove_absolute(abs_dst)
	DirAccess.rename_absolute(abs_src, abs_dst)
	append_boot_trace("quarantined corrupt file: " + label)


func _quarantine_corrupt_slot(slot_id: String) -> void:
	_quarantine_file(get_slot_path(slot_id), slot_id)


func _quarantine_corrupt_bak(slot_id: String) -> void:
	_quarantine_file(get_slot_path(slot_id) + ".bak", slot_id + ".bak")


func _read_all_compressed_sliced_async(rf: FileAccess, progress: Callable = Callable(), p_lo: float = 0.06, p_hi: float = 0.16) -> PackedByteArray:
	var out := PackedByteArray()
	var t0: int = Time.get_ticks_usec()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var iter: int = 0
	while out.size() <= MAX_DECOMPRESSED_BYTES:
		var chunk: PackedByteArray = rf.get_buffer(65536)
		if chunk.is_empty():
			break
		out.append_array(chunk)
		iter += 1
		if (Time.get_ticks_usec() - t0) > 7500:
			if progress.is_valid():
				var est: float = clampf(float(iter) / 64.0, 0.0, 1.0)
				progress.call(lerpf(p_lo, p_hi, est), "Reading save archive...")
			if tree != null:
				await tree.process_frame
			t0 = Time.get_ticks_usec()
	if out.size() > MAX_DECOMPRESSED_BYTES:
		return PackedByteArray()
	return out


func _read_compressed_slot_sliced_async(path: String, progress: Callable = Callable()) -> Dictionary:
	if not FileAccess.file_exists(path) or _get_file_size(path) < 16:
		return {}
	var rf: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	if rf == null:
		return {}
	var buf: PackedByteArray = await _read_all_compressed_sliced_async(rf, progress, 0.06, 0.16)
	rf.close()
	if buf.size() < 16:
		return {}
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
	var dec: Variant = bytes_to_var(buf)
	if not (dec is Dictionary):
		return {}
	var d: Dictionary = dec as Dictionary
	if str(d.get("magic", "")) != SLOT_MAGIC or not (d.get("data", null) is Dictionary):
		return {}
	return d


func save_realm_slot_async(slot_id: String, sim_override: RefCounted = null) -> Dictionary:
	# Zero worker Thread.new() — synchronous atomic write avoids Android ARM64 thread/zlib races!
	var res: Dictionary = save_realm_slot(slot_id, sim_override)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null:
		await tree.process_frame
	return res


func _has_valid_world_grids(sim_data: Dictionary) -> bool:
	var og_var: Variant = sim_data.get("owner_grid", null)
	var ou8_var: Variant = sim_data.get("owner_u8", null)
	var has_valid_owners: bool = (
		(og_var is PackedInt32Array and (og_var as PackedInt32Array).size() >= 64)
		or (ou8_var is PackedByteArray and (ou8_var as PackedByteArray).size() >= 64)
	)
	if not has_valid_owners or not (sim_data.get("kingdoms", null) is Array):
		return false
	var biomes_var: Variant = sim_data.get("biomes", null)
	if biomes_var is PackedByteArray:
		var b_len: int = (biomes_var as PackedByteArray).size()
		var mw: int = int(sim_data.get("map_w", 0))
		var mh: int = int(sim_data.get("map_h", 0))
		if mw > 0 and mh > 0:
			if b_len != mw * mh:
				return false
		else:
			var ms: int = int(sim_data.get("map_size", 0))
			if ms > 0:
				if b_len != ms * ms:
					return false
			else:
				var valid_legacy: bool = (
					b_len == 320 * 320
					or b_len == 384 * 384
					or b_len == 512 * 512
					or b_len == 768 * 768
					or b_len == 384 * 192
					or b_len == 512 * 256
					or b_len == 768 * 384
				)
				if not valid_legacy:
					return false
	return true


func load_realm_slot_async(slot_id: String, sim_override: RefCounted = null, progress: Callable = Callable()) -> Dictionary:
	if not _is_loadable_slot_id(slot_id):
		load_completed.emit(false, {})
		return {"ok": false, "msg": "Invalid save slot.", "data": {}}
	if _loading_in_progress or _saving_in_progress:
		return {"ok": false, "msg": "Save system busy.", "data": {}}
	_loading_in_progress = true
	append_boot_trace("load_slot_async start: " + slot_id)
	if progress.is_valid():
		progress.call(0.05, "Reading save archive...")

	var path: String = get_slot_path(slot_id)
	var bak_path: String = path + ".bak"
	var primary_existed: bool = FileAccess.file_exists(path)
	var bak_existed: bool = FileAccess.file_exists(bak_path)
	var env: Dictionary = await _read_compressed_slot_sliced_async(path, progress)
	var used_bak: bool = false
	var fail_msg: String = "Save slot empty or unreadable."

	# Validate primary envelope (gzip-valid primary with corrupt payload/grids must also fall back to .bak!)
	var primary_valid: bool = false
	var schema_ver: int = 2
	var sim_data: Dictionary = {}
	if not env.is_empty():
		schema_ver = int(env.get("schema_version", 2))
		var data_var: Variant = env.get("data", {})
		if schema_ver < 1 or schema_ver > SAVE_SCHEMA_VERSION:
			fail_msg = "Unsupported save schema (v%d)." % schema_ver
		elif not (data_var is Dictionary) or (data_var as Dictionary).is_empty():
			fail_msg = "Corrupt save payload."
			_quarantine_corrupt_slot(slot_id)
		elif not _has_valid_world_grids(data_var as Dictionary):
			fail_msg = "Save missing required world grids."
			_quarantine_corrupt_slot(slot_id)
		else:
			sim_data = data_var as Dictionary
			primary_valid = true
	elif primary_existed:
		_quarantine_corrupt_slot(slot_id)

	if not primary_valid and bak_existed:
		if progress.is_valid():
			progress.call(0.10, "Recovering backup save...")
		var bak_env: Dictionary = await _read_compressed_slot_sliced_async(bak_path, progress)
		if bak_env.is_empty():
			_quarantine_corrupt_bak(slot_id)
		else:
			var b_ver: int = int(bak_env.get("schema_version", 2))
			var b_data: Variant = bak_env.get("data", {})
			if b_ver < 1 or b_ver > SAVE_SCHEMA_VERSION:
				fail_msg = "Unsupported save schema (v%d)." % b_ver
			elif not (b_data is Dictionary) or (b_data as Dictionary).is_empty():
				fail_msg = "Corrupt save payload."
				_quarantine_corrupt_bak(slot_id)
			elif not _has_valid_world_grids(b_data as Dictionary):
				fail_msg = "Save missing required world grids."
				_quarantine_corrupt_bak(slot_id)
			else:
				schema_ver = b_ver
				sim_data = b_data as Dictionary
				used_bak = true
				primary_valid = true

	if not primary_valid:
		if active_slot_id == slot_id and not has_realm_slot(slot_id):
			active_slot_id = ""
		_loading_in_progress = false
		load_completed.emit(false, {})
		return {"ok": false, "msg": fail_msg, "data": {}}
	if schema_ver <= 3 and sim_data.has("cam_pos") and sim_data["cam_pos"] is Vector2:
		sim_data["cam_pos"] = (sim_data["cam_pos"] as Vector2) * 1.2

	if progress.is_valid():
		progress.call(0.18, "Restoring realm...")
	append_boot_trace("load_slot_async decoded ok (schema v%d)" % schema_ver)

	var target_sim: RefCounted = sim_override if sim_override != null else active_world_sim
	if target_sim != null:
		if target_sim is RealmWorldSim:
			var rsim: RealmWorldSim = target_sim as RealmWorldSim
			rsim.release_world_memory()
			var ok_r: bool = await rsim.load_save_async(sim_data, progress)
			if not ok_r:
				rsim.is_generating = false
				if used_bak:
					_quarantine_corrupt_bak(slot_id)
				else:
					_quarantine_corrupt_slot(slot_id)
				if active_slot_id == slot_id:
					active_slot_id = ""
				_loading_in_progress = false
				load_completed.emit(false, {})
				return {"ok": false, "msg": "World failed to restore.", "data": {}}
		elif target_sim.has_method("load_save_data"):
			var ok_v: Variant = target_sim.call("load_save_data", sim_data)
			if ok_v is bool and not bool(ok_v):
				if used_bak:
					_quarantine_corrupt_bak(slot_id)
				else:
					_quarantine_corrupt_slot(slot_id)
				if active_slot_id == slot_id:
					active_slot_id = ""
				_loading_in_progress = false
				load_completed.emit(false, {})
				return {"ok": false, "msg": "World failed to restore.", "data": {}}

	_loading_in_progress = false
	active_slot_id = slot_id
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
	var bak_existed: bool = FileAccess.file_exists(bak_path)
	var env: Dictionary = _read_compressed_slot(path)
	var used_bak: bool = false
	var fail_msg: String = "Save slot empty or unreadable."
	var primary_valid: bool = false
	var schema_ver: int = 2
	var sim_data: Dictionary = {}

	if not env.is_empty():
		schema_ver = int(env.get("schema_version", 2))
		var data_var: Variant = env.get("data", {})
		if schema_ver < 1 or schema_ver > SAVE_SCHEMA_VERSION:
			fail_msg = "Unsupported save schema (v%d)." % schema_ver
		elif not (data_var is Dictionary) or (data_var as Dictionary).is_empty():
			fail_msg = "Corrupt save payload."
			_quarantine_corrupt_slot(slot_id)
		elif not _has_valid_world_grids(data_var as Dictionary):
			fail_msg = "Save missing required world grids."
			_quarantine_corrupt_slot(slot_id)
		else:
			sim_data = data_var as Dictionary
			primary_valid = true
	elif primary_existed:
		_quarantine_corrupt_slot(slot_id)

	if not primary_valid and bak_existed:
		var bak_env: Dictionary = _read_compressed_slot(bak_path)
		if bak_env.is_empty():
			_quarantine_corrupt_bak(slot_id)
		else:
			var b_ver: int = int(bak_env.get("schema_version", 2))
			var b_data: Variant = bak_env.get("data", {})
			if b_ver < 1 or b_ver > SAVE_SCHEMA_VERSION:
				fail_msg = "Unsupported save schema (v%d)." % b_ver
			elif not (b_data is Dictionary) or (b_data as Dictionary).is_empty():
				fail_msg = "Corrupt save payload."
				_quarantine_corrupt_bak(slot_id)
			elif not _has_valid_world_grids(b_data as Dictionary):
				fail_msg = "Save missing required world grids."
				_quarantine_corrupt_bak(slot_id)
			else:
				schema_ver = b_ver
				sim_data = b_data as Dictionary
				used_bak = true
				primary_valid = true

	if not primary_valid:
		if active_slot_id == slot_id and not has_realm_slot(slot_id):
			active_slot_id = ""
		load_completed.emit(false, {})
		return {"ok": false, "msg": fail_msg, "data": {}}
	if schema_ver <= 3 and sim_data.has("cam_pos") and sim_data["cam_pos"] is Vector2:
		sim_data["cam_pos"] = (sim_data["cam_pos"] as Vector2) * 1.2

	var target_sim: RefCounted = sim_override if sim_override != null else active_world_sim
	if target_sim != null and target_sim.has_method("load_save_data"):
		var ok_apply: Variant = target_sim.call("load_save_data", sim_data)
		if ok_apply is bool and not ok_apply:
			if used_bak:
				_quarantine_corrupt_bak(slot_id)
			else:
				_quarantine_corrupt_slot(slot_id)
			if active_slot_id == slot_id:
				active_slot_id = ""
			load_completed.emit(false, {})
			return {"ok": false, "msg": "World failed to restore.", "data": {}}

	active_slot_id = slot_id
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
	meta["size_bytes"] = _get_effective_slot_bytes(slot_id)
	return meta


func delete_realm_slot(slot_id: String) -> void:
	if not _is_loadable_slot_id(slot_id):
		return
	if active_slot_id == slot_id:
		active_slot_id = ""
	var p: String = get_slot_path(slot_id)
	_remove_if_exists(p)
	_remove_if_exists(p + ".tmp")
	_remove_if_exists(p + ".bak")
	_remove_if_exists(p + ".corrupt")
	_remove_if_exists(p + ".bak.corrupt")
	_remove_if_exists(p + ".migrated")
	_remove_if_exists(get_meta_path(slot_id))
	_remove_if_exists(get_meta_path(slot_id) + ".tmp")


func get_total_storage_bytes() -> int:
	var total: int = 0
	for s: String in REALM_SLOTS:
		var p: String = get_slot_path(s)
		total += _get_file_size(p) + _get_file_size(p + ".tmp") + _get_file_size(p + ".bak") + _get_file_size(p + ".corrupt") + _get_file_size(p + ".bak.corrupt") + _get_file_size(get_meta_path(s))
	var ap: String = get_slot_path(LEGACY_AUTO_SLOT)
	total += _get_file_size(ap) + _get_file_size(ap + ".bak") + _get_file_size(ap + ".corrupt") + _get_file_size(ap + ".bak.corrupt") + _get_file_size(ap + ".migrated") + _get_file_size(get_meta_path(LEGACY_AUTO_SLOT))
	total += _get_file_size(SAVE_PATH) + _get_file_size(SAVE_BAK_PATH) + _get_file_size(SAVE_TMP_PATH)
	return total


func cleanup_temp_files() -> void:
	for s: String in REALM_SLOTS:
		_remove_if_exists(get_slot_path(s) + ".tmp")
		_remove_if_exists(get_meta_path(s) + ".tmp")
	_remove_if_exists(get_slot_path(LEGACY_AUTO_SLOT) + ".tmp")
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
	if FileAccess.file_exists(get_slot_path(LEGACY_AUTO_SLOT)) or FileAccess.file_exists(get_slot_path(LEGACY_AUTO_SLOT) + ".bak"):
		return true
	return FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(SAVE_BAK_PATH)


func delete_save() -> void:
	for s: String in REALM_SLOTS:
		delete_realm_slot(s)
	delete_realm_slot(LEGACY_AUTO_SLOT)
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
