extends SceneTree

# Account lifecycle regression checks: multi-device sessions, password change,
# recovery codes, abuse limits and the worker-thread planning contract.
# Run: AUTH_TEST_DIR=<empty dir> AUTH_STORAGE=json godot --headless --path godot/server --script tests/auth_sessions_test.gd
var failures := 0
var service

func _initialize():
	var directory := OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty():
		printerr("AUTH_TEST_DIR is required; refusing to write into the source project")
		quit(1); return
	service = load("res://auth_http.gd").new()
	service.path = directory
	DirAccess.make_dir_recursive_absolute(directory)
	run()
	service.free()
	if failures == 0: print("PASS: account sessions, recovery and abuse-limit checks")
	quit(0 if failures == 0 else 1)

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		printerr("FAIL: " + message)

func call_api(method: String, path: String, body: Dictionary = {}, token: String = "", ip: String = "10.0.0.1") -> Dictionary:
	service.request_ip = ip
	var headers := PackedStringArray()
	if token != "": headers.append("Authorization: Bearer " + token)
	return service._route(method, path, headers, body)

func run():
	# ---- registration, recovery codes, weak passwords
	check(call_api("POST", "/v1/auth/register", {"username": "bob", "password": "short"}).code == 400, "short password rejected")
	check(call_api("POST", "/v1/auth/register", {"username": "bob", "password": "password"}).code == 400, "common password rejected")
	check(call_api("POST", "/v1/auth/register", {"username": "bobbybob", "password": "BobbyBob"}).code == 400, "password equal to username rejected")
	check(call_api("POST", "/v1/auth/register", {"username": "bob", "password": "x".repeat(129)}).code == 400, "overlong password rejected")
	var registered := call_api("POST", "/v1/auth/register", {"username": "bob", "password": "first-password-1", "device": "Phone"})
	check(registered.code == 200, "registration succeeds")
	var phone: String = registered.body.token
	var codes: Array = registered.body.get("recovery_codes", [])
	check(codes.size() == 8, "eight recovery codes issued")
	check(codes.size() > 0 and str(codes[0]).length() == 19 and str(codes[0]).count("-") == 3, "recovery codes are formatted XXXX-XXXX-XXXX-XXXX")
	check(not JSON.stringify(service.accounts.bob).contains(str(codes[0]).replace("-", "")), "plain recovery code is never stored")
	check(registered.body.account.recovery_codes_remaining == 8, "account reports remaining recovery codes")
	check(not registered.body.account.has("password"), "password hash never returned")

	# ---- multiple device sessions
	var pc: String = service._login("bob", "PC").body.token
	check(service._user_for_token(phone) == "bob" and service._user_for_token(pc) == "bob", "two devices stay signed in together")
	var listing := call_api("GET", "/v1/auth/sessions", {}, phone)
	check(listing.code == 200 and listing.body.sessions.size() == 2, "session list shows both devices")
	var current_flags := 0
	for row in listing.body.sessions:
		if row.current: current_flags += 1
		check(not row.has("token_hash"), "session list never exposes token hashes")
	check(current_flags == 1, "exactly one session is marked current")
	var pc_id := ""
	for row in listing.body.sessions:
		if row.device == "PC": pc_id = row.id
	check(call_api("POST", "/v1/auth/sessions/revoke", {"session_id": "nope"}, phone).code == 404, "unknown session id rejected")
	check(call_api("POST", "/v1/auth/sessions/revoke", {"session_id": pc_id}, phone).code == 200, "another device can be signed out")
	check(service._user_for_token(pc) == "" and service._user_for_token(phone) == "bob", "revoked device loses access, current stays")
	check(call_api("GET", "/v1/auth/session", {}, pc).code == 401, "revoked token gets 401")

	# ---- session cap evicts the oldest
	for index in 12: service._login("bob", "Device %d" % index)
	check(service.accounts.bob.sessions.size() == service.MAX_SESSIONS, "session count is capped")
	check(service._user_for_token(phone) == "", "oldest session evicted at the cap")

	# ---- logout everywhere
	var fresh: String = service._login("bob", "Tablet").body.token
	var wipe := call_api("POST", "/v1/auth/logout_all", {"keep_current": true}, fresh)
	check(wipe.code == 200 and service.accounts.bob.sessions.size() == 1 and service._user_for_token(fresh) == "bob", "logout_all can keep the current device")
	check(call_api("POST", "/v1/auth/logout_all", {}, fresh).code == 200 and service._user_for_token(fresh) == "", "logout_all can sign out everything")
	check(not service._public_account(service.accounts.bob).online, "no sessions means offline")

	# ---- password change
	var session: String = service._login("bob", "Phone").body.token
	var other: String = service._login("bob", "PC").body.token
	check(call_api("POST", "/v1/auth/password", {"current_password": "wrong-password", "new_password": "second-password-2"}, session).code == 403, "wrong current password rejected (403 so clients keep the session)")
	check(call_api("POST", "/v1/auth/password", {"current_password": "first-password-1", "new_password": "short"}, session).code == 400, "weak new password rejected")
	check(call_api("POST", "/v1/auth/password", {"current_password": "first-password-1", "new_password": "first-password-1"}, session).code == 400, "unchanged password rejected")
	check(call_api("POST", "/v1/auth/password", {"current_password": "first-password-1", "new_password": "second-password-2"}).code == 401, "password change needs a session")
	var changed := call_api("POST", "/v1/auth/password", {"current_password": "first-password-1", "new_password": "second-password-2"}, session)
	check(changed.code == 200 and changed.body.revoked_other_sessions == 1, "password change succeeds and reports revoked sessions")
	check(service._user_for_token(other) == "" and service._user_for_token(session) == "bob", "other devices signed out after password change")
	check(call_api("POST", "/v1/auth/login", {"username": "bob", "password": "first-password-1"}, "", "10.0.0.2").code == 401, "old password no longer works")
	check(call_api("POST", "/v1/auth/login", {"username": "bob", "password": "second-password-2"}, "", "10.0.0.3").code == 200, "new password works")

	# ---- recovery codes
	check(call_api("POST", "/v1/auth/recover", {"username": "bob", "recovery_code": "AAAA-BBBB-CCCC-DDDD", "new_password": "third-password-3"}, "", "10.0.1.1").code == 401, "wrong recovery code rejected")
	check(call_api("POST", "/v1/auth/recover", {"username": "nobody", "recovery_code": str(codes[0]), "new_password": "third-password-3"}, "", "10.0.1.1").code == 401, "unknown user gets the same rejection")
	check(call_api("POST", "/v1/auth/recover", {"username": "bob", "recovery_code": str(codes[0]), "new_password": "weak"}, "", "10.0.1.1").code == 400, "recovery enforces password rules")
	check(service.accounts.bob.recovery.size() == 8, "failed recovery does not consume a code")
	var messy := " " + str(codes[0]).to_lower().replace("-", " ") + " "
	var recovered := call_api("POST", "/v1/auth/recover", {"username": "BOB", "recovery_code": messy, "new_password": "third-password-3"}, "", "10.0.1.2")
	check(recovered.code == 200 and recovered.body.recovery_codes_remaining == 7, "recovery accepts case/spacing variations and consumes the code")
	check(service._user_for_token(session) == "", "recovery signs out every device")
	check(call_api("POST", "/v1/auth/recover", {"username": "bob", "recovery_code": str(codes[0]), "new_password": "fourth-password-4"}, "", "10.0.1.3").code == 401, "a recovery code works only once")
	check(call_api("POST", "/v1/auth/login", {"username": "bob", "password": "third-password-3"}, "", "10.0.1.4").code == 200, "login works with the recovered password")
	var login_token: String = service._login("bob", "Phone").body.token
	check(call_api("POST", "/v1/auth/recovery/regenerate", {"password": "wrong"}, login_token).code == 403, "regenerating codes needs the password")
	var regenerated := call_api("POST", "/v1/auth/recovery/regenerate", {"password": "third-password-3"}, login_token)
	check(regenerated.code == 200 and regenerated.body.recovery_codes.size() == 8, "recovery codes can be regenerated")
	check(call_api("POST", "/v1/auth/recover", {"username": "bob", "recovery_code": str(codes[1]), "new_password": "fifth-password-5"}, "", "10.0.1.5").code == 401, "old codes die when regenerated")

	# ---- abuse limits
	service.rates.clear()
	var now := Time.get_unix_time_from_system()
	service.rates["login-pair:6.6.6.6|bob"] = {"count": 5, "reset": now + 60}
	check(call_api("POST", "/v1/auth/login", {"username": "bob", "password": "third-password-3"}, "", "6.6.6.6").code == 429, "attacker address is throttled after repeated failures")
	check(call_api("POST", "/v1/auth/login", {"username": "bob", "password": "third-password-3"}, "", "7.7.7.7").code == 200, "legitimate owner on another address is not locked out")
	service.register_limit_per_hour = 3
	var statuses: Array = []
	for index in 4: statuses.append(call_api("POST", "/v1/auth/register", {"username": "x", "password": "p"}, "", "8.8.8.8").code)
	check(statuses == [400, 400, 400, 429], "registration attempts are limited per address (%s)" % str(statuses))
	service.rates.clear()
	for index in 6000: service._rate("flood:%d" % index, 5, 3600)
	check(service.rates.size() <= 5000, "abuse counters stay bounded (%d)" % service.rates.size())

	# ---- attacker-controlled usernames must not become huge rate-limit keys
	service.rates.clear()
	call_api("POST", "/v1/auth/login", {"username": "x".repeat(50000), "password": "nope"}, "", "7.7.7.7")
	call_api("POST", "/v1/auth/recover", {"username": "y".repeat(50000), "recovery_code": "A", "new_password": "long-enough-1"}, "", "7.7.7.7")
	var longest := 0
	for key in service.rates: longest = maxi(longest, str(key).length())
	check(longest < 200, "rate-limit keys stay short even for 50 KB usernames (longest %d)" % longest)

	# ---- worker-thread planning contract
	service.rates.clear()
	service.request_ip = "9.9.9.9"
	var login_plan: Array = service._heavy_plan("POST", "/v1/auth/login", PackedStringArray(), {"username": "bob", "password": "x"})
	check(login_plan.size() == 1 and login_plan[0].kind == "verify", "login plans one verification")
	var missing_plan: Array = service._heavy_plan("POST", "/v1/auth/login", PackedStringArray(), {"username": "ghost", "password": "x"})
	check(missing_plan.size() == 1 and missing_plan[0].encoded == service.DUMMY_HASH, "unknown users cost the same work (no timing leak)")
	check(service._heavy_plan("GET", "/v1/profile", PackedStringArray(), {}).is_empty(), "ordinary requests need no password work")
	check(service._heavy_plan("POST", "/v1/auth/register", PackedStringArray(), {"username": "!!", "password": "long-enough-1"}).is_empty(), "invalid registrations spend no CPU")
	service.rates["login-pair:9.9.9.9|bob"] = {"count": 5, "reset": now + 60}
	check(service._heavy_plan("POST", "/v1/auth/login", PackedStringArray(), {"username": "bob", "password": "x"}).is_empty(), "throttled logins spend no CPU")
	var key: String = service._verify_key("pw", "encoded-x")
	service.precomputed = {key: true}
	check(service._verify_password("pw", service.DUMMY_HASH) == false, "precomputed result is only used for the exact password/hash pair")
	service.precomputed = {service._verify_key("pw", service.DUMMY_HASH): true}
	check(service._verify_password("pw", service.DUMMY_HASH) == true and service.precomputed.is_empty(), "precomputed result is used once and consumed")

	# ---- legacy single-token accounts migrate
	var legacy_token: String = service.credentials.token()
	service.accounts["old"] = {"username": "old", "user_id": "123-4567", "password": "x", "token_hash": legacy_token.sha256_text(), "token_expires": int(now) + 1000}
	service._normalize_accounts()
	check(service._user_for_token(legacy_token) == "old" and not service.accounts.old.has("token_hash"), "legacy session migrates to the sessions list")
