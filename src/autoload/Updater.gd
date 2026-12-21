extends Node

signal check_started()
signal update_available(info: Dictionary)
signal up_to_date(current_version: String)
signal check_failed(error_message: String)

const RELEASES_LATEST_TEMPLATE: String = "https://github.com/%s/%s/releases/latest"
const RELEASES_DOWNLOAD_TEMPLATE: String = "https://github.com/%s/%s/releases/download/%s/jungle-bonfire-%s.apk"
const RELEASES_API_TEMPLATE: String = "https://api.github.com/repos/%s/%s/releases/latest"
const USER_AGENT_HEADER: String = "User-Agent: JungleBonfire-Godot-Updater"
const CACHE_PATH: String = "user://updater_cache.json"
const REQUEST_TIMEOUT_SECONDS: float = 12.0
const MANUAL_RETRY_GUARD_SEC: int = 10
const API_FALLBACK_COOLDOWN_SEC: int = 900 # 15 min guard on unauthenticated api.github.com

const MODE_IDLE: int = 0
const MODE_REDIRECT: int = 1
const MODE_API_FALLBACK: int = 2

var _http: HTTPRequest = null
var _mode: int = MODE_IDLE
var _owner: String = ""
var _repo: String = ""
var _cached_etag: String = ""
var _last_check_unix: int = 0
var _last_api_check_unix: int = 0
var _last_tag: String = ""
var _last_notes: String = ""
var _last_size_bytes: int = 0

var is_checking: bool = false
var last_info: Dictionary = {}
var last_error: String = ""


func _ready() -> void:
	_load_cache()
	_http = HTTPRequest.new()
	_http.name = "UpdaterHTTPRequest"
	_http.timeout = REQUEST_TIMEOUT_SECONDS
	_http.accept_gzip = true
	_http.max_redirects = 0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	# Manual trigger ONLY: never auto-check GitHub on startup.


## Manually checks GitHub Releases via zero-quota redirect header first,
## falling back to api.github.com (with ETag + 15m cooldown) only if needed.
func check_for_updates(force_ignore_guard: bool = false) -> void:
	if is_checking:
		return

	last_error = ""
	_owner = GameConstants.GITHUB_OWNER.strip_edges()
	_repo = GameConstants.GITHUB_REPO.strip_edges()
	if _owner.is_empty() or _repo.is_empty() or _owner == "<OWNER>" or _repo == "<REPO>":
		_emit_failure("Update repository is not configured yet. Set GITHUB_OWNER and GITHUB_REPO in GameConstants.gd.")
		return

	var now_unix: int = int(Time.get_unix_time_from_system())
	if (not force_ignore_guard) and _last_check_unix > 0 and (now_unix - _last_check_unix) < MANUAL_RETRY_GUARD_SEC:
		var wait_s: int = MANUAL_RETRY_GUARD_SEC - (now_unix - _last_check_unix)
		_emit_failure("Please wait %ds before checking again." % maxi(1, wait_s))
		return

	if _http == null:
		_emit_failure("Update client is not initialized.")
		return

	is_checking = true
	_last_check_unix = now_unix
	_save_cache()
	check_started.emit()
	_start_redirect_request()


func _start_redirect_request() -> void:
	_mode = MODE_REDIRECT
	_http.max_redirects = 0
	_http.timeout = REQUEST_TIMEOUT_SECONDS
	var url: String = RELEASES_LATEST_TEMPLATE % [_owner, _repo]
	var headers: PackedStringArray = PackedStringArray([
		USER_AGENT_HEADER,
		"Accept: text/html",
	])
	var err: Error = _http.request(url, headers, HTTPClient.METHOD_HEAD)
	if err != OK:
		is_checking = false
		_mode = MODE_IDLE
		_emit_failure("Could not start update check (error %d). Verify internet connectivity." % err)


func _start_api_fallback_request(prior_reason: String) -> void:
	var now_unix: int = int(Time.get_unix_time_from_system())
	if _last_api_check_unix > 0 and (now_unix - _last_api_check_unix) < API_FALLBACK_COOLDOWN_SEC:
		var rem_min: int = maxi(1, int(ceilf(float(API_FALLBACK_COOLDOWN_SEC - (now_unix - _last_api_check_unix)) / 60.0)))
		is_checking = false
		_mode = MODE_IDLE
		_emit_failure("%s (API fallback paused for %dm to avoid rate limits.)" % [prior_reason, rem_min])
		return

	_mode = MODE_API_FALLBACK
	_last_api_check_unix = now_unix
	_save_cache()
	_http.max_redirects = 4
	_http.timeout = REQUEST_TIMEOUT_SECONDS
	var url: String = RELEASES_API_TEMPLATE % [_owner, _repo]
	var headers: PackedStringArray = PackedStringArray([
		USER_AGENT_HEADER,
		"Accept: application/vnd.github+json",
	])
	if not _cached_etag.is_empty():
		headers.append("If-None-Match: %s" % _cached_etag)
	var err: Error = _http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		is_checking = false
		_mode = MODE_IDLE
		_emit_failure("%s (fallback request error %d)" % [prior_reason, err])


## Opens the APK download URL in the system browser as a guaranteed zero-plugin fallback.
func start_update(apk_url: String) -> bool:
	var cleaned: String = apk_url.strip_edges()
	if cleaned.is_empty() or not cleaned.begins_with("https://"):
		_emit_failure("Invalid APK download URL (HTTPS required).")
		return false

	var err: Error = OS.shell_open(cleaned)
	if err != OK:
		_emit_failure("Failed to open update download link (error %d)." % err)
		return false
	return true


func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	var active_mode: int = _mode
	_mode = MODE_IDLE

	if active_mode == MODE_REDIRECT:
		var location: String = get_header_ci(headers, "location")
		var tag_from_loc: String = parse_tag_from_redirect_url(location)
		if (result == HTTPRequest.RESULT_SUCCESS or result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED) and not tag_from_loc.is_empty():
			is_checking = false
			_handle_resolved_tag(tag_from_loc, build_apk_download_url(_owner, _repo, tag_from_loc), "", 0, "")
			return
		# If repo is private or no releases exist, surface HTTP 404 clearly without burning API quota.
		if response_code == 404:
			is_checking = false
			_emit_failure(format_http_error(result, response_code, headers))
			return
		var redirect_err: String = format_http_error(result, response_code, headers)
		# Only try REST API fallback when redirect header wasn't returned on a reachable connection.
		if result == HTTPRequest.RESULT_TIMEOUT or result == HTTPRequest.RESULT_CANT_RESOLVE or result == HTTPRequest.RESULT_CANT_CONNECT:
			is_checking = false
			_emit_failure(redirect_err)
			return
		_start_api_fallback_request(redirect_err)
		return

	# MODE_API_FALLBACK
	is_checking = false
	if response_code == 304 and not _last_tag.is_empty():
		_handle_resolved_tag(_last_tag, build_apk_download_url(_owner, _repo, _last_tag), _last_notes, _last_size_bytes, "")
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_emit_failure(format_http_error(result, response_code, headers))
		return

	var new_etag: String = get_header_ci(headers, "etag")
	if not new_etag.is_empty():
		_cached_etag = new_etag

	if body.is_empty():
		_emit_failure("HTTP %d: Received empty response from GitHub." % response_code)
		return
	var parser: JSON = JSON.new()
	if parser.parse(body.get_string_from_utf8()) != OK or not (parser.data is Dictionary):
		_emit_failure("HTTP %d: Received malformed release metadata from GitHub." % response_code)
		return

	var payload: Dictionary = parser.data
	var tag_name: String = str(payload.get("tag_name", "")).strip_edges()
	if tag_name.is_empty():
		_emit_failure("HTTP %d: Release metadata is missing tag_name." % response_code)
		return

	var apk_asset: Dictionary = _find_apk_asset(payload.get("assets", []))
	var apk_url: String = str(apk_asset.get("browser_download_url", "")).strip_edges()
	if apk_url.is_empty() or not apk_url.begins_with("https://"):
		apk_url = build_apk_download_url(_owner, _repo, tag_name)
	var size_bytes: int = maxi(0, int(apk_asset.get("size", 0)))
	var notes: String = str(payload.get("body", ""))
	_last_tag = tag_name
	_last_notes = notes
	_last_size_bytes = size_bytes
	_save_cache()
	_handle_resolved_tag(tag_name, apk_url, notes, size_bytes, str(payload.get("published_at", "")))


func _handle_resolved_tag(tag_name: String, apk_url: String, notes: String, size_bytes: int, published_at: String) -> void:
	var latest_version: String = strip_tag_prefix(tag_name)
	var current_version: String = GameConstants.APP_VERSION
	_last_tag = tag_name
	_save_cache()

	if GameConstants.compare_semver(latest_version, current_version) <= 0:
		last_info = {}
		up_to_date.emit(current_version)
		return

	if apk_url.is_empty() or not apk_url.begins_with("https://"):
		_emit_failure("Release %s APK URL is invalid." % tag_name)
		return

	last_info = {
		"current_version": current_version,
		"latest_version": latest_version,
		"tag_name": tag_name,
		"release_notes": notes if not notes.is_empty() else "Download %s directly from GitHub Releases." % tag_name,
		"apk_name": "jungle-bonfire-%s.apk" % tag_name,
		"apk_url": apk_url,
		"apk_size_bytes": size_bytes,
		"apk_size_mb": snappedf(float(size_bytes) / 1048576.0, 0.01),
		"published_at": published_at,
	}
	update_available.emit(last_info)


static func strip_tag_prefix(tag_name: String) -> String:
	var s: String = tag_name.strip_edges()
	if s.begins_with("v") or s.begins_with("V"):
		return s.substr(1)
	return s


static func parse_tag_from_redirect_url(location: String) -> String:
	var loc: String = location.strip_edges()
	if loc.is_empty():
		return ""
	var marker: String = "/releases/tag/"
	var idx: int = loc.find(marker)
	if idx < 0:
		return ""
	var tail: String = loc.substr(idx + marker.length())
	var q_idx: int = tail.find("?")
	if q_idx >= 0:
		tail = tail.substr(0, q_idx)
	var h_idx: int = tail.find("#")
	if h_idx >= 0:
		tail = tail.substr(0, h_idx)
	return tail.strip_edges().trim_suffix("/")


static func build_apk_download_url(owner: String, repo: String, tag_name: String) -> String:
	var t: String = tag_name.strip_edges()
	return RELEASES_DOWNLOAD_TEMPLATE % [owner.strip_edges(), repo.strip_edges(), t, t]


static func get_header_ci(headers: PackedStringArray, key_lower: String) -> String:
	var target: String = key_lower.to_lower() + ":"
	for raw: String in headers:
		var trimmed: String = raw.strip_edges()
		if trimmed.to_lower().begins_with(target):
			return trimmed.substr(target.length()).strip_edges()
	return ""


static func format_http_error(result: int, response_code: int, headers: PackedStringArray) -> String:
	if result != HTTPRequest.RESULT_SUCCESS and result != HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
		return _describe_request_error(result)

	if response_code == 403 or response_code == 429:
		var retry_after: String = get_header_ci(headers, "retry-after")
		var remaining: String = get_header_ci(headers, "x-ratelimit-remaining")
		var reset_str: String = get_header_ci(headers, "x-ratelimit-reset")
		var wait_note: String = ""
		if retry_after.is_valid_int():
			var ra_s: int = maxi(1, int(retry_after))
			wait_note = " Retry in %ds." % ra_s if ra_s < 120 else " Retry in %dm." % maxi(1, int(ceilf(float(ra_s) / 60.0)))
		elif reset_str.is_valid_int():
			var reset_unix: int = int(reset_str)
			var delta_s: int = reset_unix - int(Time.get_unix_time_from_system())
			if delta_s > 0:
				wait_note = " Resets in %dm." % maxi(1, int(ceilf(float(delta_s) / 60.0)))
		var rem_note: String = (" (remaining=%s)" % remaining) if not remaining.is_empty() else ""
		return "HTTP %d rate limit exceeded%s.%s" % [response_code, rem_note, wait_note]

	if response_code == 404:
		return "HTTP 404: No public release found (repository may be private or have no releases)."
	if response_code >= 300 and response_code < 400:
		return "HTTP %d: Redirect missing release tag (result=%d)." % [response_code, result]
	return "HTTP %d: Update server error (result=%d)." % [response_code, result]


func _find_apk_asset(raw_assets: Variant) -> Dictionary:
	if not (raw_assets is Array):
		return {}
	for entry in raw_assets:
		if entry is Dictionary:
			var asset_name: String = str(entry.get("name", "")).to_lower()
			if asset_name.ends_with(".apk"):
				return entry
	return {}


static func _describe_request_error(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "Network error (result=%d): Offline or DNS lookup failed." % result
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Network error (result=%d): Could not connect to GitHub." % result
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Network error (result=%d): Connection interrupted." % result
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Network error (result=%d): TLS handshake failed." % result
		HTTPRequest.RESULT_TIMEOUT:
			return "Network error (result=%d): Update check timed out (%.0fs)." % [result, REQUEST_TIMEOUT_SECONDS]
		HTTPRequest.RESULT_NO_RESPONSE:
			return "Network error (result=%d): No response from GitHub." % result
		_:
			return "Network error (result=%d): Failed to check for updates." % result


func _load_cache() -> void:
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var f: FileAccess = FileAccess.open(CACHE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		var d: Dictionary = parsed as Dictionary
		_cached_etag = str(d.get("etag", ""))
		_last_check_unix = int(d.get("last_check_unix", 0))
		_last_api_check_unix = int(d.get("last_api_check_unix", 0))
		_last_tag = str(d.get("last_tag", ""))
		_last_notes = str(d.get("last_notes", ""))
		_last_size_bytes = int(d.get("last_size_bytes", 0))


func _save_cache() -> void:
	var f: FileAccess = FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"etag": _cached_etag,
		"last_check_unix": _last_check_unix,
		"last_api_check_unix": _last_api_check_unix,
		"last_tag": _last_tag,
		"last_notes": _last_notes,
		"last_size_bytes": _last_size_bytes,
	}))
	f.flush()
	f.close()


func _emit_failure(message: String) -> void:
	last_error = message
	check_failed.emit(message)
