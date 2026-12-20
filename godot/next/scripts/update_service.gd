class_name IroncladUpdateService
extends Node

## Optional content updater: downloads a newer resource pack (.pck), checks its SHA-256
## and installs it. A SHA-256 checks integrity, not publisher identity. The game
## executable (APK or .exe) is never replaced; APK updates stay installer-driven.
##
## How an update takes effect:
##   1. `check_for_updates` asks the manifest URL from project setting
##      `ironclad/update_manifest_url` first, then `<server_url>/v1/updates/manifest`.
##   2. A newer, verified pack is saved as user://updates/content-<version>.pck, older
##      packs are deleted and the version is recorded in VERSION_PREFS.
##   3. Desktop builds restart themselves. Other platforms ask the player to reopen the game.
##   4. On every launch `scenes/launcher.tscn` calls `mount_installed_pack` before the main
##      scene loads, so the updated scripts and scenes are the ones that run.
##   5. If a launch with a pack never reaches `confirm_launch`, the next launch drops that
##      pack, goes back to the built-in content and never offers that version again.
signal status_changed(message:String)
signal update_available(version:String)
signal update_applied(version:String)
signal update_failed(reason:String)
signal mandatory_update(version:String, apk_url:String)

## The content version built into this executable.
const CURRENT_VERSION := "0.3.3"
## Used when the project setting `ironclad/update_manifest_url` is missing, so an app built
## without it can still find updates.
const DEFAULT_MANIFEST_URL := "https://github.com/kingdru86/ironclad-3d/releases/download/dev-latest/update.json"
var manifest_urls:Array[String]=[]
var server_url:=""
const DOWNLOAD_DIR := "user://updates"
const VERSION_PREFS := "user://ironclad_updates.cfg"
const MAIN_SCENE := "res://scenes/main.tscn"

var request:HTTPRequest
var manifest:Dictionary = {}
var downloading := false
var manifest_request_index := 0
## Debug/editor builds may consume a package before its digest is published.
## Release exports always require the manifest SHA-256.
var development_mode := OS.is_debug_build()
var installed_version := CURRENT_VERSION

## Reads the installed content version. A recorded version that is not newer than the
## built-in one (for example after installing a newer executable) counts as the built-in one.
func _init():
	installed_version=installed_pack_version()
	if installed_version.is_empty():
		installed_version=CURRENT_VERSION

## The version of the downloaded pack that should be used, or "" when there is none:
## no record, a version not newer than CURRENT_VERSION, or the file is missing.
static func installed_pack_version() -> String:
	var cfg=ConfigFile.new()
	if cfg.load(VERSION_PREFS) != OK:
		return ""
	var version:=str(cfg.get_value("updates","content_version",""))
	if version.is_empty() or not _newer(version,CURRENT_VERSION) or not FileAccess.file_exists(_pack_path(version)):
		return ""
	return version

## Called by the launcher before the main scene loads. Mounts the installed pack so its
## files replace the built-in ones. When the previous launch with this pack did not reach
## `confirm_launch`, or Godot cannot open the pack, the pack is rejected instead: it is
## deleted, the built-in content is used and that version is never downloaded again.
## Returns the version now running.
static func mount_installed_pack() -> String:
	var version:=installed_pack_version()
	if version.is_empty():
		return CURRENT_VERSION
	var cfg=ConfigFile.new()
	cfg.load(VERSION_PREFS)
	if str(cfg.get_value("updates","launch_pending","")) == version or not ProjectSettings.load_resource_pack(_pack_path(version),true):
		_reject_pack(cfg,version)
		return CURRENT_VERSION
	cfg.set_value("updates","launch_pending",version)
	cfg.save(VERSION_PREFS)
	return version

## Called once the main scene is running: the pack mounted at launch works, so the
## rollback guard is cleared.
func confirm_launch() -> void:
	var cfg=ConfigFile.new()
	if cfg.load(VERSION_PREFS) != OK or not cfg.has_section_key("updates","launch_pending"):
		return
	cfg.erase_section_key("updates","launch_pending")
	cfg.save(VERSION_PREFS)

static func _reject_pack(cfg:ConfigFile, version:String) -> void:
	push_warning("Content pack %s did not start; using the built-in content." % version)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_pack_path(version)))
	cfg.set_value("updates","rejected_version",version)
	cfg.set_value("updates","content_version",CURRENT_VERSION)
	if cfg.has_section_key("updates","launch_pending"):
		cfg.erase_section_key("updates","launch_pending")
	cfg.save(VERSION_PREFS)

static func _pack_path(version:String) -> String:
	return "%s/content-%s.pck" % [DOWNLOAD_DIR,version]

## Asks for the manifest: the `ironclad/update_manifest_url` setting first, then the
## account server's /v1/updates/manifest. Each failure moves on to the next address.
func check_for_updates() -> void:
	if request != null and is_instance_valid(request):
		return
	manifest_urls.assign(manifest_candidates())
	if manifest_urls.is_empty():
		status_changed.emit("Set the server address to check for updates."); return
	manifest_request_index=0
	_request_manifest()

## The manifest addresses to try, in order, without duplicates: the
## `ironclad/update_manifest_url` setting, then `<server_url>/v1/updates/manifest`.
func manifest_candidates() -> Array[String]:
	var urls:Array[String]=[]
	var configured:=str(ProjectSettings.get_setting("ironclad/update_manifest_url",DEFAULT_MANIFEST_URL))
	if configured.is_empty():
		configured=DEFAULT_MANIFEST_URL
	if not configured.is_empty():
		urls.append(configured)
	if not server_url.is_empty():
		var from_server:=server_url.rstrip("/")+"/v1/updates/manifest"
		if from_server not in urls:
			urls.append(from_server)
	return urls

func _request_manifest():
	request = HTTPRequest.new()
	add_child(request)
	request.request_completed.connect(_manifest_received)
	status_changed.emit("Checking for client content updates…")
	request.timeout=15
	var result=request.request(manifest_urls[manifest_request_index]+"?cache="+str(Time.get_unix_time_from_system()))
	if result != OK:
		_try_next_manifest("Unable to contact the update service.")

func _manifest_received(result:int, response_code:int, _headers:PackedStringArray, body:PackedByteArray) -> void:
	_cleanup_request()
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_try_next_manifest("Update service returned no usable manifest (%s: %s)." % [_short_address(manifest_urls[manifest_request_index]), str(response_code) if result == HTTPRequest.RESULT_SUCCESS else "no connection, code %d" % result])
		return
	var parsed=JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary or not _valid_manifest(parsed):
		_try_next_manifest("Update manifest is invalid.")
		return
	manifest=parsed
	for key in ["content_url","apk_url"]:
		if str(manifest.get(key,"")).begins_with("/"):
			var origin:=manifest_urls[manifest_request_index].split("/")
			manifest[key]=origin[0]+"//"+origin[2]+str(manifest[key])
	var version=str(manifest.version)
	var minimum=str(manifest.get("minimum_client_version",CURRENT_VERSION))
	if _is_newer(minimum,CURRENT_VERSION):
		status_changed.emit("Required client update %s is available." % version)
		mandatory_update.emit(version,str(manifest.get("apk_url","")))
		return
	if not _is_newer(version,installed_version):
		status_changed.emit("Client content is up to date.")
		return
	if version == _rejected_version():
		status_changed.emit("Content update %s failed to start before, so it is skipped." % version)
		return
	update_available.emit(version)
	status_changed.emit("Content update %s is ready. Downloading…" % version)
	_download_pack()

## "host/path" of an address, for messages the player can read back to us.
static func _short_address(url:String) -> String:
	return url.trim_prefix("https://").trim_prefix("http://").get_slice("?",0).left(60)

func _try_next_manifest(reason:String):
	_cleanup_request()
	if manifest_request_index+1 < manifest_urls.size():
		manifest_request_index+=1
		_request_manifest()
	else:
		_fail(reason)

func _download_pack() -> void:
	var url=str(manifest.get("content_url",""))
	if url.is_empty():
		_fail("Update is available but has no content package.")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOWNLOAD_DIR))
	request=HTTPRequest.new()
	add_child(request)
	request.request_completed.connect(_pack_received)
	downloading=true
	var result=request.request(url)
	if result != OK:
		downloading=false
		_fail("Unable to download the content package.")

func _pack_received(result:int, response_code:int, _headers:PackedStringArray, body:PackedByteArray) -> void:
	_cleanup_request()
	downloading=false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_fail("Content package download failed.")
		return
	var expected=str(manifest.get("sha256",""))
	if (not development_mode and expected.is_empty()) or (not expected.is_empty() and _sha256(body) != expected.to_lower()):
		_fail("Content package verification failed.")
		return
	var version=str(manifest.version)
	if not _valid_version(version):
		_fail("Update manifest has an invalid version.")
		return
	var path:=_pack_path(version)
	# Written under a temporary name first, so a half-written file is never used.
	var file=FileAccess.open(path+".part",FileAccess.WRITE)
	if file == null:
		_fail("Unable to store the content package.")
		return
	file.store_buffer(body)
	file.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".part"),ProjectSettings.globalize_path(path)) != OK:
		_fail("Unable to store the content package.")
		return
	var cfg=ConfigFile.new()
	cfg.load(VERSION_PREFS)
	cfg.set_value("updates","content_version",version)
	if cfg.has_section_key("updates","launch_pending"):
		cfg.erase_section_key("updates","launch_pending")
	if cfg.save(VERSION_PREFS) != OK:
		_fail("Unable to record the installed update.")
		return
	installed_version=version
	_delete_other_packs(version)
	update_applied.emit(version)
	_restart_into_update(version)

## Starts the updated content. Scripts already in memory cannot be swapped safely, so
## desktop builds restart the executable with the same arguments; the launcher mounts the
## new pack on the way up. Mobile and web cannot restart themselves, so the player is asked
## to reopen the game. In the editor nothing restarts.
func _restart_into_update(version:String) -> void:
	if OS.has_feature("editor"):
		status_changed.emit("Update %s installed. Run the project again to use it." % version)
	elif OS.has_feature("pc"):
		status_changed.emit("Update %s installed. Restarting…" % version)
		OS.set_restart_on_exit(true,OS.get_cmdline_args())
		get_tree().quit()
	else:
		status_changed.emit("Update %s installed. Close and reopen the game to finish." % version)

## Removes every stored pack except `keep`, including unfinished ".part" downloads.
func _delete_other_packs(keep:String) -> void:
	var folder:=ProjectSettings.globalize_path(DOWNLOAD_DIR)
	for name in DirAccess.get_files_at(folder):
		if name.begins_with("content-") and name != "content-%s.pck" % keep:
			DirAccess.remove_absolute(folder.path_join(name))

func _rejected_version() -> String:
	var cfg=ConfigFile.new()
	return str(cfg.get_value("updates","rejected_version","")) if cfg.load(VERSION_PREFS) == OK else ""

## Only digits and dots, such as "0.2.41", so a manifest cannot steer the file name.
func _valid_version(value:String) -> bool:
	var pattern:=RegEx.new()
	pattern.compile("^v?\\d{1,6}(\\.\\d{1,6}){0,2}$")
	return pattern.search(value) != null

func _valid_manifest(value:Dictionary) -> bool:
	return str(value.get("product","")) == "ironclad-new-world" and not str(value.get("version","" )).is_empty() and value.has("content_url") and value.has("sha256")

func open_apk_update() -> void:
	var url=str(manifest.get("apk_url",""))
	if not url.is_empty():
		OS.shell_open(url)

func _is_newer(candidate:String, current:String) -> bool:
	return _newer(candidate,current)

## True when `candidate` is a higher major.minor.patch than `current`; missing parts count as 0.
static func _newer(candidate:String, current:String) -> bool:
	var a=_version_parts(candidate)
	var b=_version_parts(current)
	for index in range(3):
		if a[index] != b[index]:
			return a[index] > b[index]
	return false

static func _version_parts(value:String) -> Array:
	var result=[]
	for part in value.trim_prefix("v").split("."):
		result.append(int(part))
	while result.size()<3:
		result.append(0)
	return result.slice(0,3)

func _sha256(data:PackedByteArray) -> String:
	var hash=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish().hex_encode()

func _cleanup_request() -> void:
	if request != null and is_instance_valid(request):
		request.queue_free()
	request=null

func _fail(reason:String) -> void:
	_cleanup_request()
	status_changed.emit(reason)
	update_failed.emit(reason)
