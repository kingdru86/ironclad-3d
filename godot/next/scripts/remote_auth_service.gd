class_name RemoteAuthService
extends Node
## Signs in, registers and keeps the session with the game server's HTTP API.

signal completed(result:Dictionary)

var api_url := str(ProjectSettings.get_setting("ironclad/api_url","http://127.0.0.1:8080"))
const SESSION_PREFS := "user://ironclad_remote_session.cfg"
var account:Dictionary={}
var session_token := ""
var request:HTTPRequest
var pending_path := ""
var queued_requests:Array[Dictionary]=[]
var pending_bearer:=""
var pending_body:Dictionary={}
var pending_method:=HTTPClient.METHOD_POST
## How many times the request now in flight has already been retried.
var pending_retries:=0
## Connection failures of reads (GET) are retried this many times, waiting a little longer
## each time, so a brief loss of signal on a phone does not show an error.
const MAX_READ_RETRIES:=2
const RETRYABLE_RESULTS:=[HTTPRequest.RESULT_CANT_CONNECT,HTTPRequest.RESULT_CONNECTION_ERROR,HTTPRequest.RESULT_TIMEOUT,HTTPRequest.RESULT_CANT_RESOLVE]
var _retry_not_before_ms:=0
var pending_authorized:=false
## When false the session token is kept in memory only and is gone after the app closes.
var remember_device:=true

func _init() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SESSION_PREFS) == OK:
		session_token = str(cfg.get_value("session", "token", ""))
		api_url = str(cfg.get_value("session", "api_url", api_url))

func request_register(username:String,password:String):
	_request("/v1/auth/register",{"username":username,"password":password,"device":device_name()})

func request_login(username:String,password:String):
	_request("/v1/auth/login",{"username":username,"password":password,"device":device_name()})

## Shown in the account's device list so you can tell your phone from your PC.
func device_name() -> String:
	var model:=OS.get_model_name()
	return "%s (%s)" % [model,OS.get_name()] if model!="" and model!="GenericDevice" else OS.get_name()

func request_recover(username:String,recovery_code:String,new_password:String):
	_request("/v1/auth/recover",{"username":username,"recovery_code":recovery_code,"new_password":new_password})

func change_password(current_password:String,new_password:String):
	_request("/v1/auth/password",{"current_password":current_password,"new_password":new_password},true)

func regenerate_recovery_codes(password:String):
	_request("/v1/auth/recovery/regenerate",{"password":password},true)

func list_sessions():
	_request("/v1/auth/sessions",{},true,HTTPClient.METHOD_GET)

func revoke_session(session_id:String):
	_request("/v1/auth/sessions/revoke",{"session_id":session_id},true)

func sign_out_other_devices():
	_request("/v1/auth/logout_all",{"keep_current":true},true)

## Asks the server which optional modules it runs (no sign-in needed).
func load_server_modules():
	_request("/v1/modules",{},false,HTTPClient.METHOD_GET)

func restore_session():
	if session_token.is_empty(): return
	_request("/v1/auth/session",{},true)

func logout():
	if session_token.is_empty(): return
	_request("/v1/auth/logout",{},true)

func load_profile():
	_request("/v1/profile",{},true,HTTPClient.METHOD_GET)

func load_public_profile(user_id:String):
	_request("/v1/profile?user_id="+user_id.uri_encode(),{},true,HTTPClient.METHOD_GET)

## `fields` may hold display_name, status, bio and privacy ("public", "friends", "private").
func update_profile(fields:Dictionary):
	_request("/v1/profile",fields,true)

func list_friends():
	_request("/v1/friends",{},true,HTTPClient.METHOD_GET)

func send_friend_request(user_id:String):
	_request("/v1/friends/request",{"user_id":user_id},true)

func respond_friend_request(user_id:String, accept:bool):
	_request("/v1/friends/respond",{"user_id":user_id,"accept":accept},true)

## Friend actions. Each answers with the usual result; the app refreshes the lists afterwards.
func cancel_friend_request(user_id:String):
	_request("/v1/friends/cancel",{"user_id":user_id},true)

func remove_friend(user_id:String):
	_request("/v1/friends/remove",{"user_id":user_id},true)

func block_user(user_id:String):
	_request("/v1/friends/block",{"user_id":user_id},true)

func unblock_user(user_id:String):
	_request("/v1/friends/unblock",{"user_id":user_id},true)

## Presence (needs the server's presence module).
func send_presence(state:String):
	_request("/v1/presence/heartbeat",{"state":state},true)

func list_presence():
	_request("/v1/presence/friends",{},true,HTTPClient.METHOD_GET)

## Messenger (needs the server's messenger module). `peer` is a User ID or a name.
func list_conversations():
	_request("/v1/messages/conversations",{},true,HTTPClient.METHOD_GET)

func open_thread(peer:String):
	_request("/v1/messages/thread?user_id=%s" % peer.uri_encode(),{},true,HTTPClient.METHOD_GET)

func send_chat_message(peer:String, body:String):
	_request("/v1/messages/send",{"user_id":peer,"body":body},true)

func delete_chat_message(peer:String, id:int):
	_request("/v1/messages/delete",{"user_id":peer,"id":id},true)

func report_chat_message(peer:String, id:int, reason:String):
	_request("/v1/messages/report",{"user_id":peer,"id":id,"reason":reason},true)

## Chat rooms (needs the server's chatrooms module).
func list_rooms():
	_request("/v1/rooms/list",{},true,HTTPClient.METHOD_GET)

func create_room(name:String):
	_request("/v1/rooms/create",{"name":name},true)

func join_room(id:String):
	_request("/v1/rooms/join",{"id":id},true)

func leave_room(id:String):
	_request("/v1/rooms/leave",{"id":id},true)

func poll_room(id:String, after:int):
	_request("/v1/rooms/messages?id=%s&after=%d" % [id.uri_encode(),after],{},true,HTTPClient.METHOD_GET)

func say_in_room(id:String, body:String):
	_request("/v1/rooms/say",{"id":id,"body":body},true)

func set_room_topic(id:String, topic:String):
	_request("/v1/rooms/topic",{"id":id,"topic":topic},true)

func kick_from_room(id:String, user:String):
	_request("/v1/rooms/kick",{"id":id,"user_id":user},true)

func close_room(id:String):
	_request("/v1/rooms/close",{"id":id},true)

func list_characters():
	_request("/v1/characters",{},true,HTTPClient.METHOD_GET)

func create_character(name:String,character_class:String,payload:Dictionary={}):
	_request("/v1/characters",{"name":name,"class":character_class,"payload":payload},true)

func list_admin_accounts():
	_request("/v1/admin/accounts",{},true,HTTPClient.METHOD_GET)

func set_account_level(user_id:String, user_level:int):
	_request("/v1/admin/account/level",{"user_id":user_id,"user_level":user_level},true)

## Lets an optional module send a signed-in request to its own server routes without core
## knowing about them. The answer arrives through `completed` like every other reply.
func call_module(path:String, body:Dictionary={}, method:=HTTPClient.METHOD_POST) -> void:
	if session_token.is_empty():
		return
	_request(path, body, true, method)

func _request(path:String, body:Dictionary, authorized:=false, method:=HTTPClient.METHOD_POST, bearer_override:Variant=null, retries:=0) -> void:
	var bearer := session_token if bearer_override == null else str(bearer_override)
	if request != null and is_instance_valid(request):
		queued_requests.append({"path": path, "body": body, "authorized": authorized, "method": method, "bearer": bearer, "retries": retries})
		return
	request = HTTPRequest.new()
	add_child(request)
	request.request_completed.connect(_response)
	request.timeout = 30.0
	var tls_options := _tls_options()
	if tls_options != null:
		request.set_tls_options(tls_options)
	pending_path = path
	pending_bearer = bearer
	pending_authorized = authorized
	pending_body = body
	pending_method = method
	pending_retries = retries
	var headers := PackedStringArray(["Content-Type: application/json"])
	if authorized:
		headers.append("Authorization: Bearer " + bearer)
	var payload := JSON.stringify(body) if method != HTTPClient.METHOD_GET else ""
	if request.request(api_url + path, headers, method, payload) != OK:
		request.queue_free()
		request = null
		completed.emit({"ok": false, "path": path, "message": "Authentication server is unavailable."})
		call_deferred("_next_request")

## True when passwords and session tokens would cross the network unencrypted to a
## server that is not on this device or a private network. Used to warn the player.
func is_insecure_transport() -> bool:
	if not api_url.begins_with("http://"):
		return false
	var host := api_url.trim_prefix("http://").get_slice("/", 0).get_slice(":", 0).to_lower()
	if host in ["localhost", "127.0.0.1", "::1"] or host.ends_with(".local"):
		return false
	if host.begins_with("10.") or host.begins_with("192.168."):
		return false
	if host.begins_with("172."):
		var second := int(host.get_slice(".", 1))
		return second < 16 or second > 31
	return true

## HTTPS normally uses the system trust store. A self-hosted server with its own
## certificate authority can be trusted by placing that certificate (PEM) at
## `ironclad/tls_ca_path` (default user://ironclad_server_ca.crt).
func _tls_options() -> TLSOptions:
	var ca_path:=str(ProjectSettings.get_setting("ironclad/tls_ca_path","user://ironclad_server_ca.crt"))
	if not api_url.begins_with("https://") or not FileAccess.file_exists(ca_path): return null
	var authority:=X509Certificate.new()
	if authority.load(ca_path)!=OK: return null
	return TLSOptions.client(authority)

func request_json(path:String,body:Dictionary={},authorized:=true,method:=HTTPClient.METHOD_POST):
	_request(path,body,authorized,method)

func _response(result:int, status:int, _headers:PackedStringArray, body:PackedByteArray) -> void:
	if request != null:
		request.queue_free()
		request = null
	call_deferred("_next_request")
	# A reply to a request made under an older token must not touch the current session.
	if pending_authorized and pending_bearer != session_token:
		return
	if should_retry(pending_method, result, pending_retries):
		_retry_not_before_ms = Time.get_ticks_msec() + int(1000 * 1.5 * (pending_retries + 1))
		queued_requests.push_front({"path": pending_path, "body": pending_body, "authorized": pending_authorized, "method": pending_method, "bearer": pending_bearer, "retries": pending_retries + 1})
		get_tree().create_timer(1.5 * (pending_retries + 1)).timeout.connect(_next_request)
		return
	# A failed connection has no body; parsing "" would only log noise.
	var text := body.get_string_from_utf8()
	var parsed = JSON.parse_string(text) if not text.is_empty() else null
	if status == 401:
		_clear_session()
	var failed := result != HTTPRequest.RESULT_SUCCESS or status < 200 or status >= 300 or not parsed is Dictionary
	if failed:
		var fallback := "Authentication server request failed (%s)." % status
		var message := str(parsed.get("error", fallback)) if parsed is Dictionary else fallback
		completed.emit({"ok": false, "path": pending_path, "status": status, "message": message})
		return
	var succeeded := bool(parsed.get("ok", false))
	if pending_path == "/v1/auth/session" and not succeeded:
		_clear_session()
	if parsed.get("token", "") != "":
		session_token = str(parsed.token)
		account = parsed.get("account", {})
		_save_session()
	elif parsed.has("account") and pending_path == "/v1/auth/session":
		account = parsed.account
	if pending_path == "/v1/auth/logout":
		_clear_session()
	var payload := {
		"ok": succeeded,
		"message": "Server authentication complete." if succeeded else str(parsed.get("error", "Authentication failed.")),
		"account": account,
		"path": pending_path,
	}
	for key in parsed:
		if not payload.has(key):
			payload[key] = parsed[key]
	completed.emit(payload)

func _clear_session() -> void:
	session_token = ""
	account = {}
	_save_session()

## True when a failed request should be tried again: only reads (GET, which change nothing),
## only for connection-level failures (not server answers), and at most MAX_READ_RETRIES times.
static func should_retry(method:int, result:int, retries:int) -> bool:
	return method==HTTPClient.METHOD_GET and result in RETRYABLE_RESULTS and retries<MAX_READ_RETRIES

func _next_request():
	if request!=null or queued_requests.is_empty() or Time.get_ticks_msec()<_retry_not_before_ms: return
	var next:Dictionary=queued_requests.pop_front()
	_request(next.path,next.body,next.authorized,next.method,next.bearer,int(next.get("retries",0)))

func _save_session() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("session", "token", session_token if remember_device else "")
	cfg.set_value("session", "api_url", api_url)
	cfg.save(SESSION_PREFS)
