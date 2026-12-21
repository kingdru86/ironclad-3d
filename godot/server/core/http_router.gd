extends "res://core/service_base.gd"
## Maps requests to services. Contains no business logic: it identifies the
## caller, then hands the request to the service that owns the endpoint.
##
## Order matters: public endpoints first, then everything that needs a session.
## Optional modules are reached through the module service by URL prefix, so
## adding a module never requires editing this file.


## Runs one request with account storage checks and rollback on a failed save.
func route(method: String, endpoint: String, headers: PackedStringArray, body: Dictionary) -> Dictionary:
	if not ctx.store.refresh():
		return _fail(503, "Account storage unavailable.")
	# Reads never save, so only requests that may change data need a rollback copy.
	var may_write := method != "GET" and method != "OPTIONS"
	var previous := accounts.duplicate(true) if may_write else {}
	ctx.store.storage_failed = false
	var response := dispatch(method, endpoint, headers, body)
	if ctx.store.storage_failed and may_write:
		accounts = previous
		return _fail(503, "Account storage unavailable. Try again.")
	return response


func dispatch(method: String, endpoint: String, headers: PackedStringArray, body: Dictionary) -> Dictionary:
	var query := ""
	if endpoint.contains("?"):
		query = endpoint.get_slice("?", 1)
		endpoint = endpoint.get_slice("?", 0)
	if method == "OPTIONS":
		return {"code": 204, "body": {}}
	var public_reply := _public_route(method, endpoint, body)
	if not public_reply.is_empty():
		return public_reply
	var current_session: Dictionary = ctx.sessions.find(_bearer_token(headers))
	var username := str(current_session.get("user", ""))
	if username == "":
		# Unknown tokens cost a scan of every account, so guessing them is rate limited.
		if _bearer_token(headers) != "" and not _rate("bad-token-ip:" + request_ip, 120, 60):
			return _fail(429, "Too many invalid sessions. Try again shortly.")
		return _fail(401, "Session required.")
	return _signed_in_route(method, endpoint, query, username, str(current_session.session.id), body)


## Endpoints that work without a session. Returns {} when `endpoint` is not one.
func _public_route(method: String, endpoint: String, body: Dictionary) -> Dictionary:
	if method == "GET" and endpoint == "/v1/modules":
		return {"code": 200, "body": ctx.modules.public_report()}
	if method == "POST":
		match endpoint:
			"/v1/auth/register": return ctx.auth.handle_register(body)
			"/v1/auth/login": return ctx.auth.handle_login(body)
			"/v1/auth/recover": return ctx.auth.handle_recover(body)
	return {}


func _signed_in_route(method: String, endpoint: String, query: String, username: String, session_id: String, body: Dictionary) -> Dictionary:
	var account: Dictionary = accounts[username]
	if endpoint == "/v1/auth/session":
		return {"code": 200, "body": {"ok": true, "session_id": session_id, "account": ctx.profiles.private_account(account)}}
	var module_id: String = ctx.modules.module_for(endpoint)
	if not module_id.is_empty():
		return _forward_to_module(module_id, method, endpoint, query, username, account, body)
	if endpoint.begins_with("/v1/auth/"):
		return _auth_route(method, endpoint, username, session_id, body)
	if endpoint == "/v1/permissions" and method == "GET":
		return ctx.admin.my_permissions(account)
	if endpoint.begins_with("/v1/admin/"):
		return ctx.admin.handle(method, endpoint, query, username, body)
	if endpoint == "/v1/profile" and method == "GET":
		return ctx.profiles.handle_get(username, query)
	if endpoint == "/v1/profile" and method == "POST":
		return ctx.profiles.handle_update(username, body)
	if endpoint.begins_with("/v1/friends"):
		return ctx.friends.handle(method, endpoint, username, body)
	if endpoint == "/v1/characters":
		return ctx.characters.handle(method, username, body)
	if endpoint == "/v1/characters/delete" and method == "POST":
		return ctx.characters.delete(username, body)
	return _fail(404, "Not found.")


func _auth_route(method: String, endpoint: String, username: String, session_id: String, body: Dictionary) -> Dictionary:
	if endpoint == "/v1/auth/logout":
		return ctx.auth.handle_logout(username, session_id)
	if method == "GET" and endpoint == "/v1/auth/sessions":
		return ctx.auth.handle_session_list(username, session_id)
	if method == "POST":
		match endpoint:
			"/v1/auth/logout_all": return ctx.auth.handle_logout_all(username, session_id, body)
			"/v1/auth/sessions/revoke": return ctx.auth.handle_revoke(username, session_id, body)
			"/v1/auth/password": return ctx.auth.handle_password(username, session_id, body)
			"/v1/auth/recovery/regenerate": return ctx.auth.handle_regenerate(username, body)
	return _fail(404, "Not found.")


## The context a module receives with each request: who is asking and the
## core rules it may use, never the raw account store. Everything is a copy or a
## wrapper, so a module cannot change core state or touch core rate limits.
func _forward_to_module(module_id: String, method: String, endpoint: String, query: String, username: String, account: Dictionary, body: Dictionary) -> Dictionary:
	var forwarded := endpoint + ("?" + query if not query.is_empty() else "")
	var viewer := {
		"viewer": username,
		"friends": account.get("friends", []).duplicate(),
		"user_level": permissions.level_of(account),
		"permissions": permissions.effective(account),
		"can_view": ctx.profiles.can_view.bind(username),
		"is_blocked": ctx.friends.is_blocked_between.bind(username),
		"rate": func(bucket: String, limit: int, window: int, consume := true) -> bool:
			return _rate("module:%s:%s" % [module_id, bucket], limit, window, consume),
	}
	return ctx.modules.handle(module_id, method, forwarded, body, viewer)
