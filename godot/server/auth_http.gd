extends Node

## Small HTTP/JSON authentication service hosted by the Godot dedicated server.
## This is intentionally part of the server application; there is no PHP runtime.

var listener := TCPServer.new()
var clients:Array[Dictionary] = []
var accounts:Dictionary = {}
var path := ""
var port := 8080
var credentials := preload("auth_crypto.gd").new()
const CryptoType := preload("auth_crypto.gd")
const TlsPeerType := preload("tls_peer.gd")
const PermissionsType := preload("permissions.gd")
const AuditLogType := preload("audit_log.gd")
const ProfileRulesType := preload("profile_rules.gd")
const SESSION_LIFETIME_SECONDS := 2592000
const MAX_SESSIONS := 10
const RECOVERY_CODE_COUNT := 8
const RECOVERY_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const WEAK_PASSWORDS := ["password","password1","12345678","123456789","qwertyui","iloveyou","11111111","abcd1234","letmein1"]
const MAX_DEFERRED_CLIENTS := 8
const MAX_CLIENTS := 64
const REQUEST_TIMEOUT_MS := 10000
const DEFERRED_TIMEOUT_MS := 60000
const STATUS_TEXT := {200: "OK", 204: "No Content", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 409: "Conflict", 413: "Payload Too Large", 429: "Too Many Requests", 503: "Service Unavailable"}
## Verified against when the account does not exist so timing does not reveal usernames.
const DUMMY_HASH := "pbkdf2-sha256$600000$00000000000000000000000000000000$0000000000000000000000000000000000000000000000000000000000000000"
## Fixed-window counters for abuse control, keyed by bucket name. Bounded and pruned.
var rates:Dictionary={}
## The address of the request being processed ("local" when called directly in tests).
var request_ip:="local"
## Results of password work already done on worker threads for the current request.
var precomputed:Dictionary={}
var use_worker:=true
var register_limit_per_hour:=_env_int("REGISTER_LIMIT_PER_HOUR",10)
var trust_proxy:=OS.get_environment("TRUST_PROXY")=="1"
## Set when TLS_CERT and TLS_KEY name PEM files; clients then must speak HTTPS.
var tls_options:TLSOptions
var permissions := PermissionsType.new()
var audit := AuditLogType.new()
var profile_rules := ProfileRulesType.new()
var repository
var storage_failed:=false
var update_distribution
var http_extensions:Array=[]

func start() -> bool:
	randomize()
	path = OS.get_environment("DATA_DIR") if OS.has_environment("DATA_DIR") else "user://"
	DirAccess.make_dir_recursive_absolute(path)
	audit.configure(path)
	if not _load_permission_policy(): return false
	if not _load(): return false
	if not _bootstrap_administrators(): return false
	if not load_http_extensions(): return false
	var update_dir:=OS.get_environment("UPDATE_DIR")
	if not update_dir.is_empty():
		var distribution_script=load("res://update_distribution.gd")
		if distribution_script==null: return false
		update_distribution=distribution_script.new(); update_distribution.directory=update_dir
	if not _load_tls(): return false
	port = _env_int("HTTP_PORT",8080)
	return listener.listen(port) == OK

## Integer environment variable; unset or blank values use the default.
func _env_int(name:String, default_value:int) -> int:
	var raw := OS.get_environment(name).strip_edges()
	return int(raw) if raw.is_valid_int() else default_value

## Operator-defined permission thresholds. A bad file stops the server.
func _load_permission_policy() -> bool:
	var policy_path := OS.get_environment("PERMISSIONS_FILE").strip_edges()
	if policy_path.is_empty():
		return true
	var problem := permissions.load_overrides(policy_path)
	if problem != "":
		push_error(problem)
		return false
	return true

## BOOTSTRAP_ADMIN="alice,bob" promotes those EXISTING accounts to administrator when
## the server starts. It is deliberately not done at registration: on a public server
## anyone could otherwise claim the name first. Register in the app, then restart.
func _bootstrap_administrators() -> bool:
	var changed := false
	for entry in OS.get_environment("BOOTSTRAP_ADMIN").split(",", false):
		var account_name := entry.strip_edges().to_lower()
		if not accounts.has(account_name):
			push_warning("BOOTSTRAP_ADMIN names an account that does not exist yet: " + account_name)
			continue
		if permissions.level_of(accounts[account_name]) >= PermissionsType.LEVEL_ADMINISTRATOR:
			continue
		var before := int(accounts[account_name].get("user_level", PermissionsType.LEVEL_PLAYER))
		accounts[account_name].user_level = PermissionsType.LEVEL_ADMINISTRATOR
		if not audit.record("server", "bootstrap.administrator", account_name, {"from": before, "to": PermissionsType.LEVEL_ADMINISTRATOR}):
			push_error("Could not write the audit log; refusing to promote " + account_name)
			return false
		changed = true
	return not changed or _persist()

func _process(_delta) -> void:
	_accept_connections()
	for client in clients.duplicate():
		if _service_client(client):
			clients.erase(client)

func _accept_connections() -> void:
	while listener.is_connection_available():
		var incoming := listener.take_connection()
		if clients.size() >= MAX_CLIENTS:
			incoming.disconnect_from_host()
			continue
		var peer:Variant = incoming
		if tls_options != null:
			var secured := TlsPeerType.new()
			if not secured.accept(incoming, tls_options):
				incoming.disconnect_from_host()
				continue
			peer = secured
		clients.append({
			"socket": peer,
			"buffer": PackedByteArray(),
			"started": Time.get_ticks_msec(),
			"ip": incoming.get_connected_host(),
		})

func _age_ms(client:Dictionary) -> int:
	return Time.get_ticks_msec() - int(client.started)

## Advances one connection. Returns true when it is finished and can be dropped.
func _service_client(client:Dictionary) -> bool:
	var socket = client.socket
	if socket.get_status() == StreamPeerTCP.STATUS_NONE:
		return true
	if client.has("deferred"):
		if _finish_deferred(client):
			return true
		if _age_ms(client) > DEFERRED_TIMEOUT_MS:
			socket.disconnect_from_host()
			return true
		return false
	if client.has("download"):
		if update_distribution.send(client):
			return true
		if _age_ms(client) > REQUEST_TIMEOUT_MS:
			client.download.close()
			socket.disconnect_from_host()
			return true
		return false
	if socket.get_available_bytes() > 0:
		client.buffer.append_array(socket.get_data(mini(socket.get_available_bytes(), 65537))[1])
	if client.buffer.size() > _request_limit(client):
		_reply(socket, 413, {"ok": false, "error": "Request too large."})
		return true
	if _handle(client):
		return true
	if _age_ms(client) > REQUEST_TIMEOUT_MS:
		socket.disconnect_from_host()
		return true
	return false

## Largest request (headers plus body) accepted for the endpoint being requested.
func _request_limit(client:Dictionary) -> int:
	var first_line:PackedStringArray = client.buffer.get_string_from_utf8().get_slice("\r\n", 0).split(" ")
	return body_limit_for(str(first_line[1]) if first_line.size() > 1 else "") + 4096

## Declared body length, or {"error": message} for unsupported or invalid headers.
func _read_content_length(lines:PackedStringArray, endpoint:String) -> Dictionary:
	var length := 0
	var seen := false
	for line in lines:
		var lowered := line.to_lower()
		if lowered.begins_with("transfer-encoding:"):
			return {"error": "Unsupported transfer encoding."}
		if lowered.begins_with("content-length:"):
			var value := line.substr(line.find(":") + 1).strip_edges()
			if seen or not value.is_valid_int() or int(value) < 0 or int(value) > body_limit_for(endpoint):
				return {"error": "Invalid content length."}
			seen = true
			length = int(value)
	return {"length": length}

## Parses one request once its body has fully arrived. Returns true when a reply was
## sent; false when more data is needed or the work was handed to worker threads.
func _handle(client:Dictionary) -> bool:
	var raw:String = client.buffer.get_string_from_utf8()
	var split := raw.find("\r\n\r\n")
	if split < 0:
		return false
	var lines := raw.substr(0, split).split("\r\n")
	var request := lines[0].split(" ")
	if request.size() < 2:
		return _reply(client.socket, 400, {"ok": false, "error": "bad request"})
	var method := request[0]
	var endpoint := request[1]
	if method == "GET" and update_distribution != null and update_distribution.begin(endpoint.get_slice("?", 0), client):
		return false
	var declared := _read_content_length(lines, endpoint)
	if declared.has("error"):
		return _reply(client.socket, 400, {"ok": false, "error": declared.error})
	var body := raw.substr(split + 4)
	if body.to_utf8_buffer().size() < int(declared.length):
		return false
	var json := {}
	if not body.is_empty():
		var parsed = JSON.parse_string(body)
		if not parsed is Dictionary:
			return _reply(client.socket, 400, {"ok": false, "error": "JSON object required."})
		json = parsed
	request_ip = _client_ip(client, lines)
	if use_worker and _refresh_accounts():
		var plan := _heavy_plan(method, endpoint, lines, json)
		if not plan.is_empty():
			return _defer(client, method, endpoint, lines, json, plan)
	var result := _route(method, endpoint, lines, json)
	return _reply(client.socket, int(result.code), result.body)

## Starts the password work on worker threads and parks the request until it is done.
## Returns true only if the server was too busy and replied with 503 instead.
func _defer(client:Dictionary, method:String, endpoint:String, lines:PackedStringArray, json:Dictionary, plan:Array) -> bool:
	var waiting := 0
	for other in clients:
		if other.has("deferred"):
			waiting += 1
	if waiting >= MAX_DEFERRED_CLIENTS:
		return _reply(client.socket, 503, {"ok": false, "error": "Server is busy. Try again shortly."})
	var results:Array = []
	results.resize(plan.size())
	var ids:Array = []
	for index in plan.size():
		ids.append(WorkerThreadPool.add_task(_run_job.bind(plan[index], results, index)))
	client.deferred = {
		"method": method, "endpoint": endpoint, "lines": lines, "json": json,
		"ids": ids, "jobs": plan, "results": results, "ip": request_ip,
	}
	client.started = Time.get_ticks_msec()
	return false

func _route(method:String, endpoint:String, headers:PackedStringArray, body:Dictionary) -> Dictionary:
	if not _refresh_accounts():
		return _fail(503, "Account storage unavailable.")
	# Reads never save, so only requests that may change data need a rollback copy.
	var may_write := method != "GET" and method != "OPTIONS"
	var previous := accounts.duplicate(true) if may_write else {}
	storage_failed = false
	var response := _dispatch(method, endpoint, headers, body)
	if storage_failed and may_write:
		accounts = previous
		return _fail(503, "Account storage unavailable. Try again.")
	return response

func _dispatch(method:String, endpoint:String, headers:PackedStringArray, body:Dictionary) -> Dictionary:
	var query := ""
	if endpoint.contains("?"):
		query = endpoint.get_slice("?", 1)
		endpoint = endpoint.get_slice("?", 0)
	var current_session := _find_session(_bearer_token(headers))
	var username := str(current_session.get("user", ""))
	if method == "OPTIONS":
		return {"code": 204, "body": {}}
	if method == "POST":
		match endpoint:
			"/v1/auth/register": return _handle_register(body)
			"/v1/auth/login": return _handle_login(body)
			"/v1/auth/recover": return _handle_recover(body)
	if username == "":
		return _fail(401, "Session required.")
	var account:Dictionary = accounts[username]
	var session_id := str(current_session.session.id)
	if endpoint == "/v1/auth/session":
		return {"code": 200, "body": {"ok": true, "session_id": session_id, "account": _private_account(account)}}
	for extension in http_extensions:
		if endpoint.begins_with(extension.prefix):
			var forwarded_endpoint:String = endpoint + ("?" + query if not query.is_empty() else "")
			var viewer := {
				"viewer": username,
				"friends": account.get("friends", []),
				"user_level": permissions.level_of(account),
				"permissions": permissions.effective(account),
				"can_view": _can_view_profile.bind(username),
				"rate": _rate,
			}
			return extension.provider.handle(method, forwarded_endpoint, body, viewer)
	if endpoint == "/v1/auth/logout":
		return _handle_logout(username, session_id)
	if method == "GET" and endpoint == "/v1/auth/sessions":
		return _handle_session_list(username, session_id)
	if method == "POST":
		match endpoint:
			"/v1/auth/logout_all": return _handle_logout_all(username, session_id, body)
			"/v1/auth/sessions/revoke": return _handle_revoke(username, session_id, body)
			"/v1/auth/password": return _handle_password(username, session_id, body)
			"/v1/auth/recovery/regenerate": return _handle_regenerate(username, body)
	if endpoint == "/v1/permissions" and method == "GET":
		return _handle_my_permissions(account)
	if endpoint.begins_with("/v1/admin/"):
		return _handle_admin(method, endpoint, query, username, body)
	if endpoint == "/v1/profile" and method == "GET":
		return _handle_profile_get(username, query)
	if endpoint == "/v1/profile" and method == "POST":
		return _handle_profile_update(username, body)
	if endpoint == "/v1/friends":
		return {"code": 200, "body": {"ok": true, "friends": _friend_profiles(account.friends, username), "requests": _friend_profiles(account.requests, username)}}
	if endpoint == "/v1/friends/request" and method == "POST":
		var target := _resolve_user(str(body.get("user_id", "")))
		if not accounts.has(target) or target == username: return {"code":404,"body":{"ok":false,"error":"Player not found."}}
		if username not in accounts[target].requests and username not in account.friends: accounts[target].requests.append(username); _save()
		return {"code":200,"body":{"ok":true}}
	if endpoint == "/v1/friends/respond" and method == "POST":
		var requester := _resolve_user(str(body.get("user_id", "")))
		var accept := _bool_field(body, "accept")
		if requester == "" or requester not in account.requests: return {"code":404,"body":{"ok":false,"error":"Friend request not found."}}
		account.requests.erase(requester)
		if accept:
			if requester not in account.friends: account.friends.append(requester)
			if username not in accounts[requester].friends: accounts[requester].friends.append(username)
		_save(); return {"code":200,"body":{"ok":true,"accepted":accept}}
	if endpoint == "/v1/characters":
		if method == "POST": account.characters.append({"name":str(body.get("name","")),"class":str(body.get("class","Warrior")),"payload":body.get("payload",{})}); _save()
		return {"code":200,"body":{"ok":true,"characters":account.characters}}
	return {"code":404,"body":{"ok":false,"error":"Not found."}}

func _fail(code:int, message:String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}

## Bearer token from the Authorization header ("" when absent).
func _bearer_token(headers:PackedStringArray) -> String:
	return _header(headers, "authorization").trim_prefix("Bearer ").strip_edges()

## Usernames are lowercased and capped so an attacker cannot build huge rate-limit keys.
func _username_from(body:Dictionary) -> String:
	return str(body.get("username", "")).strip_edges().to_lower().substr(0, 64)

func _valid_username(account_name:String) -> bool:
	return account_name.is_valid_ascii_identifier() and account_name.length() >= 3 and account_name.length() <= 24

func _login_pair_bucket(account_name:String) -> String:
	return "login-pair:%s|%s" % [request_ip, account_name]

func _login_allowed(account_name:String, consume:=true) -> bool:
	return _rate("login-ip:" + request_ip, 30, 60, consume) \
		and _rate("login-user:" + account_name, 20, 60, consume) \
		and _rate(_login_pair_bucket(account_name), 5, 60, consume)

func _recovery_allowed(account_name:String, consume:=true) -> bool:
	return _rate("recover-ip:" + request_ip, 10, 3600, consume) \
		and _rate("recover-user:" + account_name, 10, 3600, consume)

func _handle_register(body:Dictionary) -> Dictionary:
	if not _rate("register-ip:" + request_ip, register_limit_per_hour, 3600) \
			or not _rate("register-all", 500, 3600):
		return _fail(429, "Too many registrations. Try again later.")
	var account_name := _username_from(body)
	var password := str(body.get("password", ""))
	if not _valid_username(account_name):
		return _fail(400, "Use a valid username (3-24 letters, numbers or underscores) and an 8+ character password.")
	var problem := _password_problem(password, account_name)
	if problem != "":
		return _fail(400, problem)
	if accounts.has(account_name):
		return _fail(409, "Username is already registered.")
	accounts[account_name] = {
		"username": account_name,
		"user_id": _new_user_id(),
		"password": _hash_password(password),
		"display_name": "",
		"status": "",
		"bio": "",
		"privacy": "public",
		"friends": [],
		"requests": [],
		"characters": [],
		"sessions": [],
		"recovery": [],
		"user_level": 10,
	}
	var codes := _new_recovery_codes(account_name)
	var reply := _login(account_name, _clean_device(str(body.get("device", ""))))
	if reply.code != 200:
		accounts.erase(account_name)
		return reply
	reply.body["recovery_codes"] = codes
	return reply

func _handle_login(body:Dictionary) -> Dictionary:
	var account_name := _username_from(body)
	if not _login_allowed(account_name):
		return _fail(429, "Too many login attempts. Try again in one minute.")
	var supplied := str(body.get("password", ""))
	var known := accounts.has(account_name)
	# Unknown names are checked against a dummy hash so timing does not reveal them.
	var stored := str(accounts[account_name].get("password", "")) if known else DUMMY_HASH
	var verified := _verify_password(supplied, stored)
	if not known or not verified:
		return _fail(401, "Invalid username or password.")
	rates.erase(_login_pair_bucket(account_name))
	if not stored.begins_with("pbkdf2-sha256$"):
		accounts[account_name].password = _hash_password(supplied)
		_save()
	return _login(account_name, _clean_device(str(body.get("device", ""))))

func _handle_recover(body:Dictionary) -> Dictionary:
	var account_name := _username_from(body)
	if not _recovery_allowed(account_name):
		return _fail(429, "Too many recovery attempts. Try again later.")
	var fresh := str(body.get("new_password", ""))
	var problem := _password_problem(fresh, account_name)
	if problem != "":
		return _fail(400, problem)
	var index := _recovery_index(account_name, str(body.get("recovery_code", "")))
	if index < 0:
		return _fail(401, "Invalid username or recovery code.")
	var before:Dictionary = accounts[account_name].duplicate(true)
	accounts[account_name].recovery.remove_at(index)
	accounts[account_name].password = _hash_password(fresh)
	accounts[account_name].sessions = []
	rates.erase("recover-user:" + account_name)
	var remaining:int = accounts[account_name].recovery.size()
	return _saved_or_rollback(account_name, before, {"ok": true, "recovery_codes_remaining": remaining})

func _handle_logout(username:String, session_id:String) -> Dictionary:
	var account:Dictionary = accounts[username]
	var before := account.duplicate(true)
	account.sessions = _sessions_except(account, [session_id])
	return _saved_or_rollback(username, before, {"ok": true})

func _handle_logout_all(username:String, session_id:String, body:Dictionary) -> Dictionary:
	# A garbled request must never be read as "sign out everywhere, including me".
	if body.has("keep_current") and not body.keep_current is bool:
		return _fail(400, "keep_current must be true or false.")
	var account:Dictionary = accounts[username]
	var before := account.duplicate(true)
	var keep:Array = [session_id] if _bool_field(body, "keep_current") else []
	var removed:int = account.sessions.size() - keep.size()
	account.sessions = _sessions_only(account, keep)
	return _saved_or_rollback(username, before, {"ok": true, "revoked": maxi(0, removed)})

func _handle_session_list(username:String, session_id:String) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var rows:Array = []
	for item in accounts[username].get("sessions", []):
		if int(item.expires) <= now:
			continue
		rows.append({
			"id": str(item.id),
			"device": str(item.device),
			"created": int(item.created),
			"last_seen": int(item.last_seen),
			"expires": int(item.expires),
			"current": str(item.id) == session_id,
		})
	return {"code": 200, "body": {"ok": true, "sessions": rows}}

func _handle_revoke(username:String, session_id:String, body:Dictionary) -> Dictionary:
	var account:Dictionary = accounts[username]
	var target := str(body.get("session_id", ""))
	var remaining := _sessions_except(account, [target])
	if remaining.size() == account.sessions.size():
		return _fail(404, "Session not found.")
	var before := account.duplicate(true)
	account.sessions = remaining
	return _saved_or_rollback(username, before, {"ok": true, "signed_out_current": target == session_id})

func _handle_password(username:String, session_id:String, body:Dictionary) -> Dictionary:
	if not _rate("pw-user:" + username, 10, 3600):
		return _fail(429, "Too many password attempts. Try again later.")
	var account:Dictionary = accounts[username]
	var current := str(body.get("current_password", ""))
	var fresh := str(body.get("new_password", ""))
	if not _verify_password(current, str(account.get("password", ""))):
		return _fail(403, "Current password is incorrect.")
	var problem := _password_problem(fresh, username)
	if fresh == current:
		problem = "Choose a different password."
	if problem != "":
		return _fail(400, problem)
	var before := account.duplicate(true)
	account.password = _hash_password(fresh)
	var kept := _sessions_only(account, [session_id])
	var revoked:int = account.sessions.size() - kept.size()
	account.sessions = kept
	return _saved_or_rollback(username, before, {"ok": true, "revoked_other_sessions": revoked})

func _handle_regenerate(username:String, body:Dictionary) -> Dictionary:
	if not _rate("pw-user:" + username, 10, 3600):
		return _fail(429, "Too many password attempts. Try again later.")
	var account:Dictionary = accounts[username]
	if not _verify_password(str(body.get("password", "")), str(account.get("password", ""))):
		return _fail(403, "Password is incorrect.")
	var before := account.duplicate(true)
	var fresh_codes := _new_recovery_codes(username)
	return _saved_or_rollback(username, before, {"ok": true, "recovery_codes": fresh_codes})

## GET /v1/profile            your own profile
## GET /v1/profile?user_id=X  someone else's, if their privacy setting allows it
func _handle_profile_get(username:String, query:String) -> Dictionary:
	var lookup := _query_param(query, "user_id")
	if lookup == "" and query.contains("=") == false:
		lookup = query.uri_decode()
	if lookup == "":
		return {"code": 200, "body": {"ok": true, "profile": _private_account(accounts[username])}}
	var target := _resolve_user(lookup)
	if target == "":
		return _fail(404, "Player not found.")
	if not _can_view_profile(target, username):
		return _fail(403, profile_rules.hidden_reason(str(accounts[target].get("privacy", "public"))))
	var profile := _profile_view(accounts[target], username)
	return {"code": 200, "body": {"ok": true, "profile": profile}}

func _handle_profile_update(username:String, body:Dictionary) -> Dictionary:
	var checked := profile_rules.validate_update(body)
	if not checked.ok:
		return _fail(400, str(checked.error))
	var account:Dictionary = accounts[username]
	var before := account.duplicate(true)
	for key in checked.fields:
		account[key] = checked.fields[key]
	return _saved_or_rollback(username, before, {"ok": true, "profile": _private_account(account)})

## Whether `viewer` may see the full profile of `target` (both account names).
## Also handed to modules, so media and other profile data follow the same rule.
func _can_view_profile(target:String, viewer:String) -> bool:
	if not accounts.has(target) or not accounts.has(viewer):
		return false
	var moderator := permissions.allowed(accounts[viewer], "content.moderate")
	return profile_rules.can_view(str(accounts[target].get("privacy", "public")), target == viewer, _are_friends(target, viewer), moderator)

## Permission and level management. Every route checks a named permission against
## server-held data; changes are applied, saved and audited together or not at all.
func _handle_admin(method:String, endpoint:String, query:String, username:String, body:Dictionary) -> Dictionary:
	match [method, endpoint]:
		["GET", "/v1/admin/accounts"]:
			return _admin_list_accounts(username)
		["GET", "/v1/admin/audit"]:
			return _admin_audit(username, query)
		["POST", "/v1/admin/account/level"]:
			return _admin_set_level(username, body)
		["POST", "/v1/admin/account/permissions"]:
			return _admin_set_permission(username, body)
	return _fail(404, "Not found.")

## Returns an error response when the account lacks the permission, else {}.
## Refusals are audited, but at most 5 an hour per account so they cannot flood the log.
func _require_permission(username:String, permission:String, endpoint:String) -> Dictionary:
	if permissions.allowed(accounts[username], permission):
		return {}
	if _rate("denied-log:" + username, 5, 3600):
		audit.record(username, "permission.denied", "", {"permission": permission, "endpoint": endpoint}, request_ip)
	return _fail(403, "You do not have permission to do that.")

func _handle_my_permissions(account:Dictionary) -> Dictionary:
	var body := {
		"ok": true,
		"level": permissions.level_of(account),
		"rank": _rank_for_level(permissions.level_of(account)),
		"permissions": permissions.effective(account),
	}
	if permissions.allowed(account, "permissions.manage"):
		body["catalogue"] = permissions.required
		body["assignable_levels"] = PermissionsType.ASSIGNABLE_LEVELS
		body["locked"] = PermissionsType.LOCKED_TO_ADMINISTRATOR
	return {"code": 200, "body": body}

func _admin_list_accounts(username:String) -> Dictionary:
	var denied := _require_permission(username, "accounts.read", "/v1/admin/accounts")
	if not denied.is_empty():
		return denied
	var rows:Array = []
	for row in accounts.values():
		rows.append(_staff_account(row, username))
	return {"code": 200, "body": {"ok": true, "accounts": rows}}

func _admin_audit(username:String, query:String) -> Dictionary:
	var denied := _require_permission(username, "audit.read", "/v1/admin/audit")
	if not denied.is_empty():
		return denied
	var limit := int(_query_param(query, "limit")) if _query_param(query, "limit").is_valid_int() else 50
	return {"code": 200, "body": {"ok": true, "entries": audit.recent(limit)}}

func _admin_set_level(username:String, body:Dictionary) -> Dictionary:
	var denied := _require_permission(username, "accounts.set_level", "/v1/admin/account/level")
	if not denied.is_empty():
		return denied
	var target := _resolve_user(str(body.get("user_id", "")))
	var new_level := _int_field(body, "user_level")
	if target == "" or not permissions.is_assignable_level(new_level):
		return _fail(400, "Unknown account or reserved level.")
	var old_level := permissions.level_of(accounts[target])
	# Only administrators reach this point, so refusing self-demotion guarantees that
	# at least one administrator always remains.
	if target == username and new_level < PermissionsType.LEVEL_ADMINISTRATOR:
		return _fail(400, "An administrator cannot demote their own account.")
	var before:Dictionary = accounts[target].duplicate(true)
	accounts[target].user_level = new_level
	var detail := {"from": old_level, "to": new_level}
	return _commit_audited(username, "account.set_level", target, before, detail, {"ok": true, "account": _staff_account(accounts[target], username)})

func _admin_set_permission(username:String, body:Dictionary) -> Dictionary:
	var denied := _require_permission(username, "permissions.manage", "/v1/admin/account/permissions")
	if not denied.is_empty():
		return denied
	var target := _resolve_user(str(body.get("user_id", "")))
	var permission := str(body.get("permission", ""))
	var effect := str(body.get("effect", ""))
	if target == "" or not permissions.is_known(permission) or effect not in ["grant", "deny", "clear"]:
		return _fail(400, "Unknown account, permission or effect.")
	if permissions.is_locked(permission):
		return _fail(400, "That permission comes from the administrator level and cannot be changed here.")
	if target == username:
		return _fail(400, "You cannot change your own permissions.")
	var before:Dictionary = accounts[target].duplicate(true)
	permissions.apply_override(accounts[target], permission, effect)
	var detail := {"permission": permission, "effect": effect}
	var reply := {"ok": true, "account": _staff_account(accounts[target], username), "permission_overrides": permissions.overrides_of(accounts[target])}
	return _commit_audited(username, "account.permission", target, before, detail, reply)

## Saves an account change and records it. If either step fails the change is undone,
## so an administrative action never exists without both its record and its effect.
func _commit_audited(actor:String, action:String, target:String, before:Dictionary, detail:Dictionary, reply:Dictionary) -> Dictionary:
	if not _save():
		accounts[target] = before
		return _fail(503, "Account storage unavailable.")
	if not audit.record(actor, action, target, detail, request_ip):
		accounts[target] = before
		_save()
		return _fail(503, "Audit log unavailable. The change was not applied.")
	return {"code": 200, "body": reply}

## Typed readers for request bodies. JSON can put any type in any field, and GDScript's
## int() and bool() raise errors on some of them, so every numeric or boolean field goes
## through these and anything of the wrong type becomes the default.
func _int_field(body:Dictionary, key:String, default_value:=0) -> int:
	var value = body.get(key, default_value)
	if value is float and is_finite(value) and absf(value) < 1.0e9:
		return int(value)
	if value is int:
		return clampi(value, -1000000000, 1000000000)
	if value is String and value.is_valid_int() and value.length() < 10:
		return int(value)
	return default_value

func _bool_field(body:Dictionary, key:String, default_value:=false) -> bool:
	var value = body.get(key, default_value)
	return value if value is bool else default_value

## Value of one query-string parameter, URL-decoded ("" when absent).
func _query_param(query:String, key:String) -> String:
	for pair in query.split("&", false):
		if pair.get_slice("=", 0) == key:
			return pair.get_slice("=", 1).uri_decode()
	return ""

func _login(name:String, device:="") -> Dictionary:
	var previous=accounts[name].duplicate(true)
	var token:=_new_session(name,device)
	if not _save():
		accounts[name]=previous
		return {"code":503,"body":{"ok":false,"error":"Session storage unavailable."}}
	return {"code":200,"body":{"ok":true,"token":token,"account":_private_account(accounts[name])}}

func _new_session(account_name:String, device:String) -> String:
	var token := credentials.token()
	var now := int(Time.get_unix_time_from_system())
	var sessions:Array = []
	for item in accounts[account_name].get("sessions", []):
		if int(item.expires) > now:
			sessions.append(item)
	sessions.append({
		"id": credentials.token().substr(0, 16),
		"token_hash": token.sha256_text(),
		"created": now,
		"last_seen": now,
		"expires": now + SESSION_LIFETIME_SECONDS,
		"device": device if device != "" else "Unknown device",
	})
	while sessions.size() > MAX_SESSIONS:
		sessions.pop_front()
	accounts[account_name].sessions = sessions
	for legacy_key in ["token_hash", "token_expires", "token"]:
		accounts[account_name].erase(legacy_key)
	return token

func _find_session(token:String) -> Dictionary:
	if token.length()!=64 or not token.is_valid_hex_number(): return {}
	var digest:=token.sha256_text()
	var now:=Time.get_unix_time_from_system()
	for name in accounts:
		for item in accounts[name].get("sessions",[]):
			if str(item.get("token_hash",""))==digest and int(item.get("expires",0))>now: return {"user":name,"session":item}
	return {}

func _user_for_token(token:String) -> String:
	return str(_find_session(token).get("user",""))

func _sessions_except(row:Dictionary, ids:Array) -> Array:
	var result:Array=[]
	for item in row.get("sessions",[]):
		if str(item.id) not in ids: result.append(item)
	return result

func _sessions_only(row:Dictionary, ids:Array) -> Array:
	var result:Array=[]
	for item in row.get("sessions",[]):
		if str(item.id) in ids: result.append(item)
	return result

func _saved_or_rollback(name:String, previous:Dictionary, body:Dictionary) -> Dictionary:
	if not _save():
		accounts[name]=previous
		return {"code":503,"body":{"ok":false,"error":"Account storage unavailable."}}
	return {"code":200,"body":body}

func _clean_device(value:String) -> String:
	var cleaned:=""
	for character in value.strip_edges().substr(0,40):
		var code:int=character.unicode_at(0)
		if code>=32 and code!=127: cleaned+=character
	return cleaned if cleaned!="" else "Unknown device"

func _password_problem(password:String, name:String) -> String:
	if password.length()<8 or password.length()>128: return "Use a password of 8 to 128 characters."
	if password.to_lower()==name or password.to_lower() in WEAK_PASSWORDS: return "That password is too easy to guess."
	return ""

func _new_recovery_codes(name:String) -> Array:
	var plain:Array=[]
	var stored:Array=[]
	for _i in RECOVERY_CODE_COUNT:
		var chars:=""
		for value in credentials.crypto.generate_random_bytes(16): chars+=RECOVERY_ALPHABET[value&31]
		plain.append("%s-%s-%s-%s" % [chars.substr(0,4),chars.substr(4,4),chars.substr(8,4),chars.substr(12,4)])
		stored.append((name+":"+chars).sha256_text())
	accounts[name].recovery=stored
	return plain

func _recovery_index(name:String, code:String) -> int:
	if not accounts.has(name): return -1
	var normalized:=code.to_upper().replace("-","").replace(" ","")
	if normalized.length()!=16: return -1
	var digest:=(name+":"+normalized).sha256_text()
	var list:Array=accounts[name].get("recovery",[])
	for index in list.size():
		if str(list[index])==digest: return index
	return -1

## Fixed-window abuse counter. Returns false when the bucket is over its limit.
## With consume=false it only asks whether a request would be allowed.
func _rate(bucket:String, limit:int, window:int, consume:=true) -> bool:
	var now:=Time.get_unix_time_from_system()
	var entry:Dictionary=rates.get(bucket,{"count":0,"reset":now+window})
	if now>=float(entry.reset): entry={"count":0,"reset":now+window}
	if int(entry.count)>=limit:
		rates[bucket]=entry
		return false
	if consume:
		entry.count=int(entry.count)+1
		rates[bucket]=entry
		if rates.size()>5000: _prune_rates(now)
	return true

func _prune_rates(now:float) -> void:
	for key in rates.keys():
		if now>=float(rates[key].reset): rates.erase(key)
	if rates.size()>5000:
		var keys:Array=rates.keys()
		keys.sort_custom(func(a,b): return float(rates[a].reset)<float(rates[b].reset))
		for index in range(0,1000): rates.erase(keys[index])

## Optional TLS. Misconfiguration stops the server instead of silently serving plain HTTP.
func _load_tls() -> bool:
	var cert_path:=OS.get_environment("TLS_CERT")
	var key_path:=OS.get_environment("TLS_KEY")
	if cert_path.is_empty() and key_path.is_empty(): return true
	if cert_path.is_empty() or key_path.is_empty() or not FileAccess.file_exists(cert_path) or not FileAccess.file_exists(key_path):
		push_error("TLS_CERT and TLS_KEY must both name existing PEM files.")
		return false
	var certificate:=X509Certificate.new()
	var key:=CryptoKey.new()
	if certificate.load(cert_path)!=OK or key.load(key_path)!=OK:
		push_error("Could not read the TLS certificate or private key.")
		return false
	tls_options=TLSOptions.server(key,certificate)
	return true

func _refresh_accounts() -> bool:
	if repository!=null:
		var current:Dictionary=repository.load_accounts()
		if not current.get("ok",false): return false
		accounts=current.accounts
	return true

func _client_ip(client:Dictionary, headers:PackedStringArray) -> String:
	var address:=str(client.get("ip","unknown"))
	if trust_proxy:
		var forwarded:=_header(headers,"x-forwarded-for")
		if forwarded!="": address=forwarded.split(",")[-1].strip_edges()
	return address.substr(0,64)

func _hash_key(password:String) -> String:
	return "hash:"+password.sha256_text()

func _verify_key(password:String, encoded:String) -> String:
	return "verify:"+encoded.sha256_text()+":"+password.sha256_text()

func _hash_job(password:String) -> Dictionary:
	return {"kind": "hash", "password": password, "key": _hash_key(password)}

func _verify_job(password:String, encoded:String) -> Dictionary:
	return {"kind": "verify", "password": password, "encoded": encoded, "key": _verify_key(password, encoded)}

## Which expensive password computations a request will need, decided from a
## read-only look at the accounts so they can run on worker threads first.
## Only rate checks that do not consume the budget are made here.
func _heavy_plan(method:String, endpoint:String, headers:PackedStringArray, body:Dictionary) -> Array:
	var jobs:Array = []
	if method != "POST":
		return jobs
	match endpoint.get_slice("?", 0):
		"/v1/auth/register": _plan_register(body, jobs)
		"/v1/auth/login": _plan_login(body, jobs)
		"/v1/auth/recover": _plan_recover(body, jobs)
		"/v1/auth/password": _plan_password(headers, body, jobs)
		"/v1/auth/recovery/regenerate": _plan_regenerate(headers, body, jobs)
	return jobs

func _plan_register(body:Dictionary, jobs:Array) -> void:
	var account_name := _username_from(body)
	var password := str(body.get("password", ""))
	var worthwhile := _rate("register-ip:" + request_ip, register_limit_per_hour, 3600, false) \
		and _valid_username(account_name) \
		and not accounts.has(account_name) \
		and _password_problem(password, account_name) == ""
	if worthwhile:
		jobs.append(_hash_job(password))

func _plan_login(body:Dictionary, jobs:Array) -> void:
	var account_name := _username_from(body)
	if not _login_allowed(account_name, false):
		return
	var stored := str(accounts[account_name].get("password", "")) if accounts.has(account_name) else DUMMY_HASH
	if stored.begins_with("pbkdf2-sha256$"):
		jobs.append(_verify_job(str(body.get("password", "")), stored))

func _plan_recover(body:Dictionary, jobs:Array) -> void:
	var account_name := _username_from(body)
	var fresh := str(body.get("new_password", ""))
	var worthwhile := _recovery_allowed(account_name, false) \
		and _password_problem(fresh, account_name) == "" \
		and _recovery_index(account_name, str(body.get("recovery_code", ""))) >= 0
	if worthwhile:
		jobs.append(_hash_job(fresh))

func _plan_password(headers:PackedStringArray, body:Dictionary, jobs:Array) -> void:
	var username := _user_for_token(_bearer_token(headers))
	if username == "" or not _rate("pw-user:" + username, 10, 3600, false):
		return
	var stored := str(accounts[username].get("password", ""))
	var current := str(body.get("current_password", ""))
	var fresh := str(body.get("new_password", ""))
	if stored.begins_with("pbkdf2-sha256$"):
		jobs.append(_verify_job(current, stored))
	if _password_problem(fresh, username) == "" and fresh != current:
		jobs.append(_hash_job(fresh))

func _plan_regenerate(headers:PackedStringArray, body:Dictionary, jobs:Array) -> void:
	var username := _user_for_token(_bearer_token(headers))
	if username == "" or not _rate("pw-user:" + username, 10, 3600, false):
		return
	var stored := str(accounts[username].get("password", ""))
	if stored.begins_with("pbkdf2-sha256$"):
		jobs.append(_verify_job(str(body.get("password", "")), stored))

## Runs on a worker thread. Uses its own crypto object and writes only its own slot.
func _run_job(job:Dictionary, results:Array, slot:int) -> void:
	var worker_crypto:=CryptoType.new()
	if str(job.kind)=="hash": results[slot]=worker_crypto.hash_password(str(job.password))
	else: results[slot]=worker_crypto.verify(str(job.password),str(job.encoded))

func _finish_deferred(client:Dictionary) -> bool:
	var work:Dictionary=client.deferred
	for id in work.ids:
		if not WorkerThreadPool.is_task_completed(id): return false
	for id in work.ids: WorkerThreadPool.wait_for_task_completion(id)
	precomputed={}
	for index in work.jobs.size(): precomputed[work.jobs[index].key]=work.results[index]
	request_ip=str(work.ip)
	var result:=_route(work.method,work.endpoint,work.lines,work.json)
	precomputed={}
	return _reply(client.socket,int(result.code),result.body)

func _new_user_id() -> String:
	var used := {}
	for row in accounts.values(): used[str(row.get("user_id", ""))] = true
	for attempt in range(100000):
		var digits := []
		while digits.size() < 7:
			var digit := randi() % 10
			if digit not in digits: digits.append(digit)
		var value := "%d%d%d-%d%d%d%d" % [digits[0],digits[1],digits[2],digits[3],digits[4],digits[5],digits[6]]
		if value not in used: return value
	return "000-0000"

func _hash_password(password:String) -> String:
	var key:=_hash_key(password)
	if precomputed.has(key):
		var done:=str(precomputed[key]); precomputed.erase(key); return done
	return credentials.hash_password(password)

func _verify_password(password:String, encoded:String) -> bool:
	if encoded.begins_with("pbkdf2-sha256$"):
		var key:=_verify_key(password,encoded)
		if precomputed.has(key):
			var done:=bool(precomputed[key]); precomputed.erase(key); return done
		return credentials.verify(password,encoded)
	if encoded.contains(":"):
		var salt := encoded.get_slice(":", 0)
		return encoded == salt + ":" + (salt + password).sha256_text()
	# One-time compatibility for accounts created by the prototype. Successful login
	# is upgraded to a salted hash immediately.
	return encoded == password.sha256_text()

func _resolve_user(value:String) -> String:
	var needle := value.strip_edges().to_lower()
	for name in accounts:
		if name == needle or str(accounts[name].get("user_id", "")).to_lower() == needle: return name
	return ""

## The part of a profile anyone signed in may see, whatever its privacy setting.
func _card(row:Dictionary) -> Dictionary:
	return {
		"username": str(row.get("username", "")),
		"user_id": str(row.get("user_id", "")),
		"rank": _rank_for_level(permissions.level_of(row)),
	}

## A profile as `viewer` is allowed to see it: the full profile, or just the card
## marked `restricted` when the owner's privacy setting hides it.
func _profile_view(row:Dictionary, viewer:String) -> Dictionary:
	var view := _card(row)
	if not _can_view_profile(str(row.get("username", "")), viewer):
		view["restricted"] = true
		return view
	view["display_name"] = str(row.get("display_name", ""))
	view["status"] = str(row.get("status", ""))
	view["bio"] = str(row.get("bio", ""))
	view["online"] = _has_active_session(row)
	return view

func _has_active_session(row:Dictionary) -> bool:
	for item in row.get("sessions",[]):
		if int(item.get("expires",0))>Time.get_unix_time_from_system(): return true
	return false

## Everything about your own account, including private settings.
func _private_account(row:Dictionary) -> Dictionary:
	var value := _card(row)
	value["display_name"] = str(row.get("display_name", ""))
	value["status"] = str(row.get("status", ""))
	value["bio"] = str(row.get("bio", ""))
	value["privacy"] = str(row.get("privacy", "public"))
	value["online"] = _has_active_session(row)
	value["user_level"] = permissions.level_of(row)
	value["permissions"] = permissions.effective(row)
	value["recovery_codes_remaining"] = row.get("recovery", []).size()
	value["session_count"] = row.get("sessions", []).size()
	return value

## What staff dashboards show: the profile view plus level information.
func _staff_account(row:Dictionary, viewer:String) -> Dictionary:
	var value := _profile_view(row, viewer)
	value["user_level"] = permissions.level_of(row)
	if permissions.allowed(accounts[viewer], "permissions.manage"):
		value["permission_overrides"] = permissions.overrides_of(row)
	return value

func _are_friends(first:String, second:String) -> bool:
	return second in accounts.get(first, {}).get("friends", [])

func _rank_for_level(level:int) -> String:
	if level >= 40: return "Administrator"
	if level >= 30: return "Moderator"
	if level >= 20: return "Staff"
	return "Player"

func _friend_profiles(names:Array, viewer:String) -> Array:
	var result:Array = []
	for name in names:
		if accounts.has(name):
			result.append(_profile_view(accounts[name], viewer))
	return result

func _header(headers:PackedStringArray, name:String) -> String:
	for line in headers:
		if line.to_lower().begins_with(name + ":"): return line.substr(line.find(":") + 1).strip_edges()
	return ""

func _reply(socket, code:int, body:Dictionary) -> bool:
	var payload := "" if code == 204 else JSON.stringify(body)
	var head := "HTTP/1.1 %d %s\r\n" % [code, STATUS_TEXT.get(code, "Status")]
	head += "Content-Type: application/json\r\n"
	head += "Content-Length: %d\r\n" % payload.to_utf8_buffer().size()
	# Responses carry session tokens, so they must never be cached.
	head += "Cache-Control: no-store\r\n"
	head += "X-Content-Type-Options: nosniff\r\n"
	head += "Access-Control-Allow-Origin: *\r\n"
	head += "Access-Control-Allow-Headers: Content-Type, Authorization\r\n"
	head += "Connection: close\r\n\r\n"
	socket.put_data((head + payload).to_utf8_buffer())
	socket.disconnect_from_host()
	return true

func _load() -> bool:
	var backend:=OS.get_environment("AUTH_STORAGE")
	if backend not in ["","json"]:
		if not backend.is_valid_ascii_identifier(): return false
		var manifest_path:="res://storage/"+backend+"/manifest.json"
		if not FileAccess.file_exists(manifest_path): return false
		var manifest=JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if not manifest is Dictionary or manifest.get("core_api","")!="1": return false
		var entrypoint:=str(manifest.get("entrypoint",""))
		if not entrypoint.is_valid_filename() or not entrypoint.ends_with(".gd"): return false
		var script_path:=manifest_path.get_base_dir().path_join(entrypoint)
		if not ResourceLoader.exists(script_path): return false
		var provider_script=load(script_path)
		if not provider_script is Script or not provider_script.can_instantiate(): return false
		repository=provider_script.new()
		if not repository.has_method("load_accounts") or not repository.has_method("save_accounts"): return false
		repository.query_directory=path.path_join("auth_queries")
		var loaded:Dictionary=repository.load_accounts()
		if not loaded.get("ok",false): return false
		accounts=loaded.accounts
		if accounts.is_empty() and repository.revision==0 and FileAccess.file_exists(path.path_join("accounts.json")):
			if OS.get_environment("AUTH_IMPORT_JSON")!="1":
				push_error("Legacy accounts exist. Back them up and explicitly enable AUTH_IMPORT_JSON for import.")
				return false
			if not _load_legacy(): return false
			if not repository.save_accounts(accounts): return false
		return _normalize_accounts()
	return _load_legacy()

func _load_legacy() -> bool:
	if not FileAccess.file_exists(path.path_join("accounts.json")): return true
	var file := FileAccess.open(path.path_join("accounts.json"), FileAccess.READ)
	if not file: return false
	var parser:=JSON.new()
	if parser.parse(file.get_as_text())!=OK: return false
	var parsed=parser.data
	if not parsed is Dictionary: return false
	accounts=parsed
	return _normalize_accounts()

func _normalize_accounts() -> bool:
	for name in accounts:
		if not accounts[name] is Dictionary: return false
		if accounts[name].has("token"):
			accounts[name].erase("token"); accounts[name].token_expires=0
		if not accounts[name].has("sessions"): accounts[name].sessions=[]
		if not accounts[name].has("recovery"): accounts[name].recovery=[]
		if accounts[name].has("token_hash"):
			_import_legacy_session(accounts[name])
		permissions.sanitize(accounts[name])
		if not accounts[name].has("user_id"): accounts[name].user_id=_new_user_id()
		if not accounts[name].has("friends"): accounts[name].friends=[]
		if not accounts[name].has("requests"): accounts[name].requests=[]
		profile_rules.normalize(accounts[name])
	return true

## Converts the single-token format of older accounts into one entry in `sessions`.
func _import_legacy_session(row:Dictionary) -> void:
	var now := int(Time.get_unix_time_from_system())
	var expires := int(row.get("token_expires", 0))
	if str(row.token_hash) != "" and expires > now:
		row.sessions.append({
			"id": credentials.token().substr(0, 16),
			"token_hash": str(row.token_hash),
			"created": now,
			"last_seen": now,
			"expires": expires,
			"device": "Earlier session",
		})
	row.erase("token_hash")
	row.erase("token_expires")

func _save() -> bool:
	var success:=_persist()
	if not success: storage_failed=true
	return success

func _persist() -> bool:
	if repository!=null: return repository.save_accounts(accounts)
	var file:=FileAccess.open(path.path_join("accounts.json.tmp"),FileAccess.WRITE)
	if not file: return false
	file.store_string(JSON.stringify(accounts)); file.flush()
	var success:=file.get_error()==OK
	file.close()
	return success and DirAccess.rename_absolute(path.path_join("accounts.json.tmp"),path.path_join("accounts.json"))==OK

func load_http_extensions() -> bool:
	var catalog=OS.get_environment("HTTP_MODULE_CATALOG") if OS.has_environment("HTTP_MODULE_CATALOG") else "res://modules/catalog.json"
	if catalog.is_empty(): return true
	if not FileAccess.file_exists(catalog): return not OS.has_environment("HTTP_MODULE_CATALOG")
	var manifests=JSON.parse_string(FileAccess.get_file_as_string(catalog))
	if not manifests is Array: return false
	for source in manifests:
		if not FileAccess.file_exists(str(source)): return false
		var manifest=JSON.parse_string(FileAccess.get_file_as_string(source))
		if not manifest is Dictionary or manifest.get("core_api",0)!=1: return false
		var entry=str(manifest.get("entrypoint",""))
		if not entry.is_valid_filename(): return false
		var script=load(str(source).get_base_dir().path_join(entry))
		if script==null: return false
		var provider=script.new()
		if not provider.has_method("handle") or not provider.has_method("initialize"): return false
		var store=preload("module_document_store.gd").new()
		if not store.configure(str(manifest.id),path,repository): return false
		if not provider.initialize(path,store): return false
		var prefix=str(manifest.get("route_prefix",""))
		if not prefix.begins_with("/v1/") or not prefix.ends_with("/"): return false
		http_extensions.append({"prefix":prefix,"provider":provider,"limit":clampi(int(manifest.get("max_request_bytes",60000)),60000,1000000)})
	return true

func body_limit_for(endpoint:String) -> int:
	for extension in http_extensions:
		if endpoint.begins_with(extension.prefix): return int(extension.limit)
	return 60000
