extends "res://core/service_base.gd"
## Accounts and sign-in: registration, login, recovery codes, password changes and sessions.

const PasswordServiceType := preload("res://core/password_service.gd")
const RECOVERY_CODE_COUNT := 8
const RECOVERY_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


func _login_pair_bucket(account_name: String) -> String:
	return "login-pair:%s|%s" % [request_ip, account_name]


func _login_allowed(account_name: String, consume := true) -> bool:
	return _rate("login-ip:" + request_ip, 30, 60, consume) \
		and _rate("login-user:" + account_name, 20, 60, consume) \
		and _rate(_login_pair_bucket(account_name), 5, 60, consume)


func _recovery_allowed(account_name: String, consume := true) -> bool:
	return _rate("recover-ip:" + request_ip, 10, 3600, consume) \
		and _rate("recover-user:" + account_name, 10, 3600, consume)


func handle_register(body: Dictionary) -> Dictionary:
	if not _rate("register-ip:" + request_ip, ctx.register_limit_per_hour, 3600) \
			or not _rate("register-all", 500, 3600):
		return _fail(429, "Too many registrations. Try again later.")
	var account_name := _username_from(body)
	var password := _string_field(body, "password")
	if not _valid_username(account_name):
		return _fail(400, "Use a valid username (3-24 letters, numbers or underscores) and an 8+ character password.")
	var problem: String = ctx.passwords.problem_with(password, account_name)
	if problem != "":
		return _fail(400, problem)
	if accounts.has(account_name):
		return _fail(409, "Username is already registered.")
	accounts[account_name] = {
		"username": account_name, 
		"user_id": ctx.store.new_user_id(), 
		"password": ctx.passwords.hash_password(password), 
		"display_name": "", 
		"status": "", 
		"bio": "", 
		"privacy": "public", 
		"friends": [], 
		"requests": [], "blocked": [], 
		"characters": [], 
		"sessions": [], 
		"recovery": [], 
		"user_level": 10, 
	}
	var codes := _new_recovery_codes(account_name)
	var reply := login(account_name, _clean_device(_string_field(body, "device")))
	if reply.code != 200:
		accounts.erase(account_name)
		return reply
	reply.body["recovery_codes"] = codes
	_announce("account.registered", {"username": account_name, "user_id": str(accounts[account_name].user_id)})
	return reply


func handle_login(body: Dictionary) -> Dictionary:
	var account_name := _username_from(body)
	if not _login_allowed(account_name):
		return _fail(429, "Too many login attempts. Try again in one minute.")
	var supplied := _string_field(body, "password")
	var known := accounts.has(account_name)
	# Unknown names are checked against a dummy hash so timing does not reveal them.
	var stored: String = str(accounts[account_name].get("password", "")) if known else ctx.passwords.dummy_hash()
	var verified: bool = ctx.passwords.verify_password(supplied, stored)
	if not known or not verified:
		return _fail(401, "Invalid username or password.")
	ctx.rates.forget(_login_pair_bucket(account_name))
	# Old formats, and hashes made at another work factor (a Single Player world from before
	# it used light work), are re-saved at this server's work factor after a good sign-in.
	if not stored.begins_with("pbkdf2-sha256$%d$" % ctx.passwords.rounds):
		accounts[account_name].password = ctx.passwords.hash_password(supplied)
		ctx.store.save()
	return login(account_name, _clean_device(_string_field(body, "device")))


func handle_recover(body: Dictionary) -> Dictionary:
	var account_name := _username_from(body)
	if not _recovery_allowed(account_name):
		return _fail(429, "Too many recovery attempts. Try again later.")
	var fresh := _string_field(body, "new_password")
	var problem: String = ctx.passwords.problem_with(fresh, account_name)
	if problem != "":
		return _fail(400, problem)
	var index := _recovery_index(account_name, _string_field(body, "recovery_code"))
	if index < 0:
		return _fail(401, "Invalid username or recovery code.")
	var before: Dictionary = accounts[account_name].duplicate(true)
	accounts[account_name].recovery.remove_at(index)
	accounts[account_name].password = ctx.passwords.hash_password(fresh)
	accounts[account_name].sessions = []
	ctx.rates.forget("recover-user:" + account_name)
	var remaining: int = accounts[account_name].recovery.size()
	return _saved_or_rollback(account_name, before, {"ok": true, "recovery_codes_remaining": remaining})


func handle_logout(username: String, session_id: String) -> Dictionary:
	var account: Dictionary = accounts[username]
	var before := account.duplicate(true)
	account.sessions = ctx.sessions.except_ids(account, [session_id])
	return _saved_or_rollback(username, before, {"ok": true})


func handle_logout_all(username: String, session_id: String, body: Dictionary) -> Dictionary:
	# A garbled request must never be read as "sign out everywhere, including me".
	if body.has("keep_current") and not body.keep_current is bool:
		return _fail(400, "keep_current must be true or false.")
	var account: Dictionary = accounts[username]
	var before := account.duplicate(true)
	var keep: Array = [session_id] if _bool_field(body, "keep_current") else []
	var removed: int = account.sessions.size() - keep.size()
	account.sessions = ctx.sessions.only_ids(account, keep)
	return _saved_or_rollback(username, before, {"ok": true, "revoked": maxi(0, removed)})


func handle_session_list(username: String, session_id: String) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var rows: Array = []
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


func handle_revoke(username: String, session_id: String, body: Dictionary) -> Dictionary:
	var account: Dictionary = accounts[username]
	var target := str(body.get("session_id", ""))
	var remaining: Array = ctx.sessions.except_ids(account, [target])
	if remaining.size() == account.sessions.size():
		return _fail(404, "Session not found.")
	var before := account.duplicate(true)
	account.sessions = remaining
	return _saved_or_rollback(username, before, {"ok": true, "signed_out_current": target == session_id})


func handle_password(username: String, session_id: String, body: Dictionary) -> Dictionary:
	if not _rate("pw-user:" + username, 10, 3600):
		return _fail(429, "Too many password attempts. Try again later.")
	var account: Dictionary = accounts[username]
	var current := _string_field(body, "current_password")
	var fresh := _string_field(body, "new_password")
	if not ctx.passwords.verify_password(current, str(account.get("password", ""))):
		return _fail(403, "Current password is incorrect.")
	var problem: String = ctx.passwords.problem_with(fresh, username)
	if fresh == current:
		problem = "Choose a different password."
	if problem != "":
		return _fail(400, problem)
	var before := account.duplicate(true)
	account.password = ctx.passwords.hash_password(fresh)
	var kept: Array = ctx.sessions.only_ids(account, [session_id])
	var revoked: int = account.sessions.size() - kept.size()
	account.sessions = kept
	return _saved_or_rollback(username, before, {"ok": true, "revoked_other_sessions": revoked})


func handle_regenerate(username: String, body: Dictionary) -> Dictionary:
	if not _rate("pw-user:" + username, 10, 3600):
		return _fail(429, "Too many password attempts. Try again later.")
	var account: Dictionary = accounts[username]
	if not ctx.passwords.verify_password(_string_field(body, "password"), str(account.get("password", ""))):
		return _fail(403, "Password is incorrect.")
	var before := account.duplicate(true)
	var fresh_codes := _new_recovery_codes(username)
	return _saved_or_rollback(username, before, {"ok": true, "recovery_codes": fresh_codes})


func login(name: String, device := "") -> Dictionary:
	var previous = accounts[name].duplicate(true)
	var token: String = ctx.sessions.create(name, device)
	if not ctx.store.save():
		accounts[name] = previous
		return _fail(503, "Session storage unavailable.")
	_announce("account.signed_in", {"username": name, "user_id": str(accounts[name].user_id)})
	return {"code": 200, "body": {
		"ok": true, 
		"token": token, 
		"account": ctx.profiles.private_account(accounts[name]), 
	}}


func _new_recovery_codes(name: String) -> Array:
	var plain: Array = []
	var stored: Array = []
	for _i in RECOVERY_CODE_COUNT:
		var chars := ""
		for value in ctx.passwords.credentials.crypto.generate_random_bytes(16):
			chars += RECOVERY_ALPHABET[value&31]
		plain.append("%s-%s-%s-%s" % [chars.substr(0, 4), chars.substr(4, 4), chars.substr(8, 4), chars.substr(12, 4)])
		stored.append((name + ":" + chars).sha256_text())
	accounts[name].recovery = stored
	return plain


func _recovery_index(name: String, code: String) -> int:
	if not accounts.has(name):
		return -1
	var normalized := code.to_upper().replace("-", "").replace(" ", "")
	if normalized.length() != 16:
		return -1
	var digest := (name + ":" + normalized).sha256_text()
	var list: Array = accounts[name].get("recovery", [])
	for index in list.size():
		if str(list[index]) == digest:
			return index
	return -1


## Which expensive password computations a request will need, decided from a
## read-only look at the accounts so they can run on worker threads first.
## Only rate checks that do not consume the budget are made here.
func heavy_plan(method: String, endpoint: String, headers: PackedStringArray, body: Dictionary) -> Array:
	var jobs: Array = []
	if method != "POST":
		return jobs
	match endpoint.get_slice("?", 0):
		"/v1/auth/register": _plan_register(body, jobs)
		"/v1/auth/login": _plan_login(body, jobs)
		"/v1/auth/recover": _plan_recover(body, jobs)
		"/v1/auth/password": _plan_password(headers, body, jobs)
		"/v1/auth/recovery/regenerate": _plan_regenerate(headers, body, jobs)
	return jobs


func _plan_register(body: Dictionary, jobs: Array) -> void:
	var account_name := _username_from(body)
	var password := _string_field(body, "password")
	var worthwhile: bool = _rate("register-ip:" + request_ip, ctx.register_limit_per_hour, 3600, false) \
		and _valid_username(account_name) \
		and not accounts.has(account_name) \
		and ctx.passwords.problem_with(password, account_name) == ""
	if worthwhile:
		jobs.append(ctx.passwords.hash_job(password))


func _plan_login(body: Dictionary, jobs: Array) -> void:
	var account_name := _username_from(body)
	if not _login_allowed(account_name, false):
		return
	var stored: String = str(accounts[account_name].get("password", "")) if accounts.has(account_name) else ctx.passwords.dummy_hash()
	if stored.begins_with("pbkdf2-sha256$"):
		jobs.append(ctx.passwords.verify_job(_string_field(body, "password"), stored))


func _plan_recover(body: Dictionary, jobs: Array) -> void:
	var account_name := _username_from(body)
	var fresh := _string_field(body, "new_password")
	var worthwhile: bool = _recovery_allowed(account_name, false) \
		and ctx.passwords.problem_with(fresh, account_name) == "" \
		and _recovery_index(account_name, _string_field(body, "recovery_code")) >= 0
	if worthwhile:
		jobs.append(ctx.passwords.hash_job(fresh))


func _plan_password(headers: PackedStringArray, body: Dictionary, jobs: Array) -> void:
	var username: String = ctx.sessions.user_for_token(_bearer_token(headers))
	if username == "" or not _rate("pw-user:" + username, 10, 3600, false):
		return
	var stored := str(accounts[username].get("password", ""))
	var current := _string_field(body, "current_password")
	var fresh := _string_field(body, "new_password")
	if stored.begins_with("pbkdf2-sha256$"):
		jobs.append(ctx.passwords.verify_job(current, stored))
	if ctx.passwords.problem_with(fresh, username) == "" and fresh != current:
		jobs.append(ctx.passwords.hash_job(fresh))


func _plan_regenerate(headers: PackedStringArray, body: Dictionary, jobs: Array) -> void:
	var username: String = ctx.sessions.user_for_token(_bearer_token(headers))
	if username == "" or not _rate("pw-user:" + username, 10, 3600, false):
		return
	var stored := str(accounts[username].get("password", ""))
	if stored.begins_with("pbkdf2-sha256$"):
		jobs.append(ctx.passwords.verify_job(_string_field(body, "password"), stored))
