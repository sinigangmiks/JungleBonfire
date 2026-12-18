extends Node

signal save_completed(ok: bool, path: String)
signal load_completed(ok: bool, data: Dictionary)

const SAVE_PATH: String = "user://savegame.json"
const SAVE_TMP_PATH: String = "user://savegame.tmp"
const SAVE_BAK_PATH: String = "user://savegame.bak"
const SAVE_SCHEMA_VERSION: int = 1


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		var sim: Node = get_node_or_null("/root/SimManager")
		if sim != null and sim.get("grid") != null and sim.has_method("get_save_data"):
			save_game()


## Atomically writes game state:
## 1) Write JSON to user://savegame.tmp
## 2) Re-read and validate JSON syntax with JSON.new().parse()
## 3) Backup existing user://savegame.json to user://savegame.bak
## 4) Rename tmp -> savegame.json using DirAccess.rename_absolute()
func save_game(override_data: Dictionary = {}) -> bool:
	var sim_data: Dictionary = override_data
	if sim_data.is_empty():
		var sim: Node = get_node_or_null("/root/SimManager")
		if sim == null or not sim.has_method("get_save_data"):
			push_warning("SaveManager: SimManager missing or lacks get_save_data().")
			save_completed.emit(false, SAVE_PATH)
			return false
		var fetched: Variant = sim.call("get_save_data")
		if not (fetched is Dictionary):
			push_warning("SaveManager: get_save_data() did not return a Dictionary.")
			save_completed.emit(false, SAVE_PATH)
			return false
		sim_data = fetched

	var envelope: Dictionary = {
		"schema_version": SAVE_SCHEMA_VERSION,
		"app_version": GameConstants.APP_VERSION,
		"saved_at_unix": Time.get_unix_time_from_system(),
		"data": sim_data,
	}

	var serialized: String = JSON.stringify(envelope, "\t")
	if serialized.is_empty():
		push_error("SaveManager: Failed to serialize save envelope.")
		save_completed.emit(false, SAVE_PATH)
		return false

	# Step 1: write temp file.
	var tmp_file: FileAccess = FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if tmp_file == null:
		push_error("SaveManager: Unable to open temp save file for writing: %s" % str(FileAccess.get_open_error()))
		save_completed.emit(false, SAVE_PATH)
		return false
	tmp_file.store_string(serialized)
	tmp_file.flush()
	tmp_file.close()

	# Step 2: validate written temp file parses cleanly as a JSON Dictionary.
	var validated: Dictionary = _read_and_validate_json(SAVE_TMP_PATH)
	if validated.is_empty():
		push_error("SaveManager: Temp save validation failed; aborting commit.")
		_remove_if_exists(SAVE_TMP_PATH)
		save_completed.emit(false, SAVE_PATH)
		return false

	# Step 3: rotate previous primary save into .bak fallback.
	var abs_tmp: String = ProjectSettings.globalize_path(SAVE_TMP_PATH)
	var abs_save: String = ProjectSettings.globalize_path(SAVE_PATH)
	var abs_bak: String = ProjectSettings.globalize_path(SAVE_BAK_PATH)

	if FileAccess.file_exists(SAVE_PATH):
		var copy_err: Error = DirAccess.copy_absolute(abs_save, abs_bak)
		if copy_err != OK:
			push_warning("SaveManager: Failed to update backup file (%s); proceeding cautiously." % str(copy_err))

	# Step 4: atomically rename temp file over primary save.
	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_save)
	if rename_err != OK:
		# On Windows, rename_absolute can fail if the destination already exists.
		if FileAccess.file_exists(SAVE_BAK_PATH):
			var rm_err: Error = DirAccess.remove_absolute(abs_save)
			if rm_err == OK:
				rename_err = DirAccess.rename_absolute(abs_tmp, abs_save)
		if rename_err != OK:
			push_error("SaveManager: Atomic rename failed with error %s" % str(rename_err))
			save_completed.emit(false, SAVE_PATH)
			return false

	save_completed.emit(true, SAVE_PATH)
	return true


## Loads savegame.json (falling back to savegame.bak if primary is missing/corrupt),
## migrates older schemas via _migrate(), and pushes data into SimManager when present.
func load_game() -> Dictionary:
	var envelope: Dictionary = {}
	if FileAccess.file_exists(SAVE_PATH):
		envelope = _read_and_validate_json(SAVE_PATH)
	if envelope.is_empty() and FileAccess.file_exists(SAVE_BAK_PATH):
		push_warning("SaveManager: Primary save unreadable; attempting backup recovery.")
		envelope = _read_and_validate_json(SAVE_BAK_PATH)

	if envelope.is_empty():
		load_completed.emit(false, {})
		return {}

	var migrated: Dictionary = _migrate(envelope)
	var payload: Variant = migrated.get("data", {})
	if not (payload is Dictionary):
		load_completed.emit(false, {})
		return {}

	var sim_data: Dictionary = payload
	var sim: Node = get_node_or_null("/root/SimManager")
	if sim != null and sim.has_method("load_save_data"):
		var applied: Variant = sim.call("load_save_data", sim_data)
		if applied is bool and not applied:
			push_warning("SaveManager: SimManager rejected loaded save payload.")
			load_completed.emit(false, sim_data)
			return {}

	load_completed.emit(true, sim_data)
	return sim_data


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH) or FileAccess.file_exists(SAVE_BAK_PATH)


func delete_save() -> void:
	_remove_if_exists(SAVE_PATH)
	_remove_if_exists(SAVE_TMP_PATH)
	_remove_if_exists(SAVE_BAK_PATH)


## Schema migration hook. Future schema versions transform envelopes sequentially here.
func _migrate(envelope: Dictionary) -> Dictionary:
	var result: Dictionary = envelope.duplicate(true)
	var ver: int = int(result.get("schema_version", 0))

	if ver < 1:
		# Legacy unversioned payload wrapped directly without envelope.
		if not result.has("data"):
			result = {
				"schema_version": 1,
				"app_version": GameConstants.APP_VERSION,
				"saved_at_unix": Time.get_unix_time_from_system(),
				"data": result,
			}
		else:
			result["schema_version"] = 1
		ver = 1

	# Add sequential migration blocks below when SAVE_SCHEMA_VERSION increases:
	# if ver == 1:
	#     ... transform result["data"] ...
	#     result["schema_version"] = 2
	#     ver = 2

	result["schema_version"] = SAVE_SCHEMA_VERSION
	return result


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
	var parse_err: Error = parser.parse(text)
	if parse_err != OK:
		push_warning("SaveManager: JSON parse error in %s at line %d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return {}
	if not (parser.data is Dictionary):
		return {}
	return parser.data


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
