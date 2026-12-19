extends Node

signal check_started()
signal update_available(info: Dictionary)
signal up_to_date(current_version: String)
signal check_failed(error_message: String)

const RELEASES_API_TEMPLATE: String = "https://api.github.com/repos/%s/%s/releases/latest"
const USER_AGENT_HEADER: String = "User-Agent: JungleBonfire-Godot-Updater"
const REQUEST_TIMEOUT_SECONDS: float = 15.0

var _http: HTTPRequest = null
var is_checking: bool = false
var last_info: Dictionary = {}
var last_error: String = ""


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.name = "UpdaterHTTPRequest"
	_http.timeout = REQUEST_TIMEOUT_SECONDS
	_http.accept_gzip = true
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	# Manual trigger ONLY: never auto-check GitHub on startup.


## Manually checks GitHub Releases for a newer signed ARM64 APK.
func check_for_updates() -> void:
	if is_checking:
		return

	last_error = ""
	var owner: String = GameConstants.GITHUB_OWNER.strip_edges()
	var repo: String = GameConstants.GITHUB_REPO.strip_edges()
	if owner.is_empty() or repo.is_empty() or owner == "<OWNER>" or repo == "<REPO>":
		_emit_failure("Update repository is not configured yet. Set GITHUB_OWNER and GITHUB_REPO in GameConstants.gd.")
		return

	var url: String = RELEASES_API_TEMPLATE % [owner, repo]
	var headers: PackedStringArray = PackedStringArray([
		USER_AGENT_HEADER,
		"Accept: application/vnd.github+json",
	])

	is_checking = true
	check_started.emit()

	if _http == null:
		is_checking = false
		_emit_failure("Update client is not initialized.")
		return

	var err: Error = _http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		is_checking = false
		_emit_failure("Could not start update check (error %d). Verify internet connectivity." % err)


## Opens the APK download URL in the system browser as a guaranteed zero-plugin fallback.
##
## OPTIONAL NATIVE ANDROID EXTENSION POINT:
## If a custom Godot Android plugin is later bundled that provides FileProvider and
## android.permission.REQUEST_INSTALL_PACKAGES, hook it right here before OS.shell_open():
##   if Engine.has_singleton("AndroidApkInstaller"):
##       var installer = Engine.get_singleton("AndroidApkInstaller")
##       # Expected plugin flow: download APK to app cache via DownloadManager/HTTP,
##       # wrap URI with androidx.core.content.FileProvider, and launch ACTION_VIEW
##       # with application/vnd.android.package-archive + FLAG_GRANT_READ_URI_PERMISSION.
##       installer.call("download_and_install", apk_url)
##       return true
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


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	is_checking = false

	if result != HTTPRequest.RESULT_SUCCESS:
		_emit_failure(_describe_request_error(result))
		return

	if response_code == 403 or response_code == 429:
		_emit_failure("GitHub API rate limit exceeded (HTTP %d). Please try again later." % response_code)
		return
	if response_code == 404:
		_emit_failure("No published release was found for this repository (HTTP 404).")
		return
	if response_code < 200 or response_code >= 300:
		_emit_failure("Update server returned HTTP %d. Please try again later." % response_code)
		return

	if body.is_empty():
		_emit_failure("Received empty response from GitHub.")
		return
	var body_text: String = body.get_string_from_utf8()
	var parser: JSON = JSON.new()
	var parse_err: Error = parser.parse(body_text)
	if parse_err != OK or not (parser.data is Dictionary):
		_emit_failure("Received malformed release metadata from GitHub.")
		return

	var payload: Dictionary = parser.data
	var tag_name: String = str(payload.get("tag_name", "")).strip_edges()
	if tag_name.is_empty():
		_emit_failure("Release metadata is missing tag_name.")
		return

	var latest_version: String = tag_name
	if latest_version.begins_with("v") or latest_version.begins_with("V"):
		latest_version = latest_version.substr(1)

	var current_version: String = GameConstants.APP_VERSION
	var cmp: int = GameConstants.compare_semver(latest_version, current_version)
	if cmp <= 0:
		last_info = {}
		up_to_date.emit(current_version)
		return

	var apk_asset: Dictionary = _find_apk_asset(payload.get("assets", []))
	if apk_asset.is_empty():
		_emit_failure("Release %s does not include an Android .apk asset." % tag_name)
		return

	var apk_url: String = str(apk_asset.get("browser_download_url", "")).strip_edges()
	if apk_url.is_empty() or not apk_url.begins_with("https://"):
		_emit_failure("Release %s APK asset has an invalid download URL." % tag_name)
		return

	var size_bytes: int = maxi(0, int(apk_asset.get("size", 0)))
	var size_mb: float = float(size_bytes) / 1048576.0

	last_info = {
		"current_version": current_version,
		"latest_version": latest_version,
		"tag_name": tag_name,
		"release_notes": str(payload.get("body", "")),
		"apk_name": str(apk_asset.get("name", "")),
		"apk_url": apk_url,
		"apk_size_bytes": size_bytes,
		"apk_size_mb": snappedf(size_mb, 0.01),
		"published_at": str(payload.get("published_at", "")),
	}
	update_available.emit(last_info)


func _find_apk_asset(raw_assets: Variant) -> Dictionary:
	if not (raw_assets is Array):
		return {}
	for entry in raw_assets:
		if entry is Dictionary:
			var asset_name: String = str(entry.get("name", "")).to_lower()
			if asset_name.ends_with(".apk"):
				return entry
	return {}


func _describe_request_error(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "Offline or DNS error. Could not reach GitHub."
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Could not connect to GitHub. Check your internet connection."
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Connection interrupted while checking for updates."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Secure TLS connection to GitHub failed."
		HTTPRequest.RESULT_TIMEOUT:
			return "Update check timed out. Please try again."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response from GitHub. Please try again later."
		_:
			return "Network error while checking for updates (code %d)." % result


func _emit_failure(message: String) -> void:
	last_error = message
	check_failed.emit(message)
