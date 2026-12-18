class_name IroncladUpdateService
extends Node

## Optional content updater. A SHA-256 checks integrity, not publisher identity.
## without replacing the Android executable. APK updates remain installer-driven.
signal status_changed(message:String)
signal update_available(version:String)
signal update_applied(version:String)
signal update_failed(reason:String)
signal mandatory_update(version:String, apk_url:String)

const CURRENT_VERSION := "0.3.3"
var manifest_urls:Array[String]=[]
var server_url:=""
const DOWNLOAD_DIR := "user://updates"
const VERSION_PREFS := "user://ironclad_updates.cfg"

var request:HTTPRequest
var manifest:Dictionary = {}
var downloading := false
var manifest_request_index := 0
## Debug/editor builds may consume a package before its digest is published.
## Release exports always require the manifest SHA-256.
var development_mode := OS.is_debug_build()
var installed_version := CURRENT_VERSION

func _init():
	var cfg=ConfigFile.new()
	if cfg.load(VERSION_PREFS) == OK:
		installed_version=str(cfg.get_value("updates","content_version",CURRENT_VERSION))

func check_for_updates() -> void:
	if request != null and is_instance_valid(request):
		return
	var configured:=str(ProjectSettings.get_setting("ironclad/update_manifest_url",""))
	manifest_urls.assign([configured] if not configured.is_empty() else [server_url.rstrip("/")+"/v1/updates/manifest"] if not server_url.is_empty() else [])
	if manifest_urls.is_empty():
		status_changed.emit("Set the server address to check for updates."); return
	manifest_request_index=0
	_request_manifest()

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
		_try_next_manifest("Update service returned no usable manifest.")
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
	update_available.emit(version)
	status_changed.emit("Content update %s is ready. Downloading…" % version)
	_download_pack()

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
	var path="%s/content-%s.pck" % [DOWNLOAD_DIR,version]
	var file=FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		_fail("Unable to store the content package.")
		return
	file.store_buffer(body)
	file.close()
	if not ProjectSettings.load_resource_pack(path,true):
		_fail("Godot rejected the content package.")
		return
	var cfg=ConfigFile.new(); cfg.set_value("updates","content_version",version); cfg.save(VERSION_PREFS); installed_version=version
	status_changed.emit("Update installed. Restarting client…")
	update_applied.emit(version)
	get_tree().reload_current_scene()

func _valid_manifest(value:Dictionary) -> bool:
	return str(value.get("product","")) == "ironclad-new-world" and not str(value.get("version","" )).is_empty() and value.has("content_url") and value.has("sha256")

func open_apk_update() -> void:
	var url=str(manifest.get("apk_url",""))
	if not url.is_empty():
		OS.shell_open(url)

func _is_newer(candidate:String, current:String) -> bool:
	var a=_version_parts(candidate)
	var b=_version_parts(current)
	for index in range(3):
		if a[index] != b[index]:
			return a[index] > b[index]
	return false

func _version_parts(value:String) -> Array:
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
