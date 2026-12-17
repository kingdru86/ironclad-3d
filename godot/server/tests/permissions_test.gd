extends SceneTree

# Server permission checks: level policy, granular overrides, escalation and lockout
# protection, operator bootstrap, and the audit trail.
# Run: AUTH_TEST_DIR=<empty dir> AUTH_STORAGE=json godot --headless --path godot/server --script tests/permissions_test.gd

const PermissionsType := preload("res://permissions.gd")

var failures := 0
var service
var tokens := {}


func _initialize() -> void:
	var directory := OS.get_environment("AUTH_TEST_DIR")
	if directory.is_empty():
		printerr("AUTH_TEST_DIR is required; refusing to write into the source project")
		quit(1)
		return
	service = load("res://auth_http.gd").new()
	service.path = directory
	service.use_worker = false
	service.audit.configure(directory)
	DirAccess.make_dir_recursive_absolute(directory)
	run()
	service.free()
	if failures == 0:
		print("PASS: permission policy, escalation protection and audit checks")
	quit(0 if failures == 0 else 1)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


## Creates an account directly (no password hashing) and signs it in.
func add_account(account_name: String, level: int) -> void:
	service.accounts[account_name] = {
		"username": account_name, "user_id": service._new_user_id(), "password": "unused",
		"status": "", "bio": "", "privacy": "public", "friends": [], "requests": [],
		"characters": [], "sessions": [], "recovery": [], "user_level": level,
	}
	tokens[account_name] = service._new_session(account_name, "test")


func call_api(account_name: String, method: String, path: String, body := {}) -> Dictionary:
	service.request_ip = "10.0.0.1"
	var headers := PackedStringArray(["Authorization: Bearer " + tokens[account_name]])
	return service._route(method, path, headers, body)


func level_of(account_name: String) -> int:
	return int(service.accounts[account_name].user_level)


func run() -> void:
	add_account("admin", 40)
	add_account("boss", 40)
	add_account("mod", 30)
	add_account("staff", 20)
	add_account("player", 10)
	add_account("friend", 10)
	test_policy()
	test_clients_cannot_choose_levels()
	test_read_access()
	test_level_changes()
	test_permission_overrides()
	test_audit_trail()
	test_audit_failure_blocks_changes()
	test_configuration()
	test_bootstrap()


func test_policy() -> void:
	var policy = PermissionsType.new()
	check(policy.allowed({"user_level": 40}, "accounts.set_level"), "administrators can change levels")
	check(not policy.allowed({"user_level": 30}, "accounts.set_level"), "moderators cannot change levels")
	check(policy.allowed({"user_level": 30}, "audit.read") and not policy.allowed({"user_level": 20}, "audit.read"), "audit needs moderator level")
	check(not policy.allowed({"user_level": 40}, "not.a.real.permission"), "unknown permissions are never granted, even to administrators")
	check(policy.level_of({"user_level": 35}) == 35 and policy.level_of({"user_level": 99}) == 10, "reserved levels are kept, invalid levels fall back to player")
	check(not policy.allowed({"user_level": 10, "permissions": {"grant": ["permissions.manage"]}}, "permissions.manage"), "a grant can never unlock a locked permission")
	check(not policy.allowed({"user_level": 40, "permissions": {"deny": ["audit.read"]}}, "audit.read"), "a deny removes a permission even from administrators")
	check(policy.allowed({"user_level": 10, "permissions": {"grant": ["reports.review"]}}, "reports.review"), "a grant lets a player hold a lower-level permission")
	check(policy.effective({"user_level": 10}).is_empty(), "a plain player holds no staff permissions")
	var damaged := {"user_level": 20.0, "permissions": {"grant": ["reports.review", "made.up", 7], "deny": "oops"}}
	check(policy.sanitize(damaged) and damaged.permissions == {"grant": ["reports.review"], "deny": []}, "malformed stored permissions are cleaned")


func test_clients_cannot_choose_levels() -> void:
	service.request_ip = "10.0.0.2"
	var registered: Dictionary = service._handle_register({"username": "sneaky", "password": "Sneaky-pass-123", "user_level": 40, "permissions": {"grant": ["audit.read"]}})
	check(registered.code == 200 and registered.body.account.user_level == 10, "registration ignores a client-supplied level")
	check(registered.body.account.permissions.is_empty(), "registration ignores client-supplied permissions")
	tokens["sneaky"] = registered.body.token
	var profile := call_api("sneaky", "POST", "/v1/profile", {"status": "hi", "user_level": 40, "rank": "Administrator", "permissions": {"grant": ["audit.read"]}})
	check(profile.code == 200 and level_of("sneaky") == 10, "profile updates cannot raise the level")
	check(service.permissions.overrides_of(service.accounts.sneaky).grant.is_empty(), "profile updates cannot grant permissions")
	var character := call_api("sneaky", "POST", "/v1/characters", {"name": "X", "class": "Warrior", "user_level": 40})
	check(character.code == 200 and level_of("sneaky") == 10, "character creation cannot raise the level")
	check(call_api("sneaky", "POST", "/v1/admin/account/level", {"user_id": "sneaky", "user_level": 40}).code == 403, "a player cannot promote themselves")


func test_read_access() -> void:
	var mine := call_api("player", "GET", "/v1/permissions")
	check(mine.code == 200 and mine.body.permissions.is_empty() and not mine.body.has("catalogue"), "players see their own empty permission list and no catalogue")
	var staff_view := call_api("staff", "GET", "/v1/permissions")
	check(staff_view.body.permissions == ["accounts.read"], "staff hold exactly accounts.read")
	var admin_view := call_api("admin", "GET", "/v1/permissions")
	check(admin_view.body.has("catalogue") and admin_view.body.locked.has("permissions.manage"), "administrators also see the policy catalogue")
	check(call_api("player", "GET", "/v1/admin/accounts").code == 403, "players cannot list accounts")
	check(call_api("staff", "GET", "/v1/admin/accounts").code == 200, "staff can list accounts")
	check(not call_api("staff", "GET", "/v1/admin/accounts").body.accounts[0].has("permission_overrides"), "staff do not see permission overrides")
	check(call_api("admin", "GET", "/v1/admin/accounts").body.accounts[0].has("permission_overrides"), "administrators see permission overrides")
	check(call_api("staff", "GET", "/v1/admin/audit").code == 403, "staff cannot read the audit log")
	check(call_api("mod", "GET", "/v1/admin/audit").code == 200, "moderators can read the audit log")
	check(call_api("player", "GET", "/v1/admin/nothing").code == 404 or call_api("player", "GET", "/v1/admin/nothing").code == 403, "unknown admin routes reveal nothing")
	var anonymous: Dictionary = service._route("GET", "/v1/admin/accounts", PackedStringArray(), {})
	check(anonymous.code == 401, "admin routes need a signed-in session")


func test_level_changes() -> void:
	var promote := call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "friend", "user_level": 30})
	check(promote.code == 200 and level_of("friend") == 30, "an administrator can promote a player to moderator")
	check(call_api("friend", "GET", "/v1/admin/audit").code == 200, "the new level takes effect on the next request")
	check(call_api("mod", "POST", "/v1/admin/account/level", {"user_id": "player", "user_level": 20}).code == 403, "a moderator cannot change levels")
	check(call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "player", "user_level": 35}).code == 400, "reserved levels cannot be assigned")
	check(call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "player", "user_level": 99}).code == 400, "arbitrary levels cannot be assigned")
	check(call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "nobody", "user_level": 20}).code == 400, "unknown accounts are rejected")
	check(call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "admin", "user_level": 30}).code == 400, "an administrator cannot demote themselves")
	check(call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "boss", "user_level": 30}).code == 200, "an administrator can demote another administrator")
	check(call_api("boss", "POST", "/v1/admin/account/level", {"user_id": "admin", "user_level": 10}).code == 403, "a demoted administrator can no longer demote anyone")
	check(level_of("admin") == 40, "one administrator always remains")
	service.accounts.boss.user_level = 40
	service.accounts.friend.user_level = 10


func test_permission_overrides() -> void:
	var grant := call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "player", "permission": "reports.review", "effect": "grant"})
	check(grant.code == 200 and grant.body.permission_overrides.grant == ["reports.review"], "an administrator can grant a granular permission")
	check(call_api("player", "GET", "/v1/permissions").body.permissions == ["reports.review"], "the granted permission is effective immediately")
	check(call_api("player", "GET", "/v1/admin/audit").code == 403, "a granular grant does not unlock other permissions")
	var deny := call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "mod", "permission": "audit.read", "effect": "deny"})
	check(deny.code == 200 and call_api("mod", "GET", "/v1/admin/audit").code == 403, "a deny removes a permission from a moderator")
	check(call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "mod", "permission": "audit.read", "effect": "clear"}).code == 200 and call_api("mod", "GET", "/v1/admin/audit").code == 200, "clearing an override restores the level default")
	check(call_api("mod", "POST", "/v1/admin/account/permissions", {"user_id": "player", "permission": "audit.read", "effect": "grant"}).code == 403, "moderators cannot grant permissions")
	check(call_api("player", "POST", "/v1/admin/account/permissions", {"user_id": "player", "permission": "audit.read", "effect": "grant"}).code == 403, "players cannot grant themselves permissions")
	check(call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "player", "permission": "permissions.manage", "effect": "grant"}).code == 400, "locked permissions cannot be granted")
	check(call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "boss", "permission": "accounts.set_level", "effect": "deny"}).code == 400, "locked permissions cannot be denied, so administrators cannot be locked out")
	check(call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "admin", "permission": "audit.read", "effect": "deny"}).code == 400, "nobody changes their own permissions")
	check(call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "player", "permission": "made.up", "effect": "grant"}).code == 400, "unknown permission names are rejected")
	check(call_api("admin", "POST", "/v1/admin/account/permissions", {"user_id": "player", "permission": "audit.read", "effect": "maybe"}).code == 400, "unknown effects are rejected")


func test_audit_trail() -> void:
	var entries: Array = call_api("admin", "GET", "/v1/admin/audit?limit=200").body.entries
	var actions := []
	for entry in entries:
		actions.append(entry.action)
	check("account.set_level" in actions and "account.permission" in actions, "level and permission changes are in the audit log")
	check("permission.denied" in actions, "refused attempts are in the audit log")
	var promotion := {}
	for entry in entries:
		if entry.action == "account.set_level" and entry.target == "friend":
			promotion = entry
	check(promotion.get("actor", "") == "admin" and promotion.detail.from == "10" and promotion.detail.to == "30" and promotion.ip == "10.0.0.1", "audit entries record actor, target, before/after and address")
	check(entries[0].at >= entries[-1].at, "audit entries are returned newest first")
	var log_text := FileAccess.get_file_as_string(service.audit.path)
	check(not log_text.contains("Sneaky-pass-123") and not log_text.contains(tokens.admin), "the audit log never contains passwords or tokens")
	for index in 12:
		call_api("player", "GET", "/v1/admin/audit")
	var denied := 0
	for entry in call_api("admin", "GET", "/v1/admin/audit?limit=200").body.entries:
		if entry.action == "permission.denied" and entry.actor == "player":
			denied += 1
	check(denied <= 5, "refused attempts are rate limited in the log (%d recorded)" % denied)
	check(call_api("admin", "GET", "/v1/admin/audit?limit=1").body.entries.size() == 1, "the audit limit parameter is honoured")


func test_audit_failure_blocks_changes() -> void:
	var healthy_path: String = service.audit.path
	service.audit.path = "/nonexistent-directory/audit.jsonl"
	var before := level_of("player")
	var blocked := call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "player", "user_level": 20})
	check(blocked.code == 503 and level_of("player") == before, "a change is refused and undone when it cannot be audited")
	service.audit.path = healthy_path
	var retried := call_api("admin", "POST", "/v1/admin/account/level", {"user_id": "player", "user_level": 20})
	check(retried.code == 200 and level_of("player") == 20, "the same change succeeds once auditing works")
	service.accounts.player.user_level = 10


func test_configuration() -> void:
	var policy = PermissionsType.new()
	var directory: String = OS.get_environment("AUTH_TEST_DIR")
	var good := directory.path_join("policy_good.json")
	FileAccess.open(good, FileAccess.WRITE).store_string('{"audit.read": 20, "reports.review": 40}')
	check(policy.load_overrides(good) == "" and policy.allowed({"user_level": 20}, "audit.read") and not policy.allowed({"user_level": 30}, "reports.review"), "operators can retune permission levels")
	var cases := {
		"policy_unknown.json": '{"typo.permission": 20}',
		"policy_locked.json": '{"permissions.manage": 10}',
		"policy_level.json": '{"audit.read": 35}',
		"policy_type.json": '{"audit.read": "low"}',
		"policy_shape.json": '[1, 2]',
		"policy_broken.json": '{not json',
	}
	for file_name in cases:
		var bad := directory.path_join(file_name)
		FileAccess.open(bad, FileAccess.WRITE).store_string(cases[file_name])
		var fresh = PermissionsType.new()
		check(fresh.load_overrides(bad) != "" and fresh.required == PermissionsType.DEFAULT_REQUIRED_LEVEL, "%s is refused and leaves the defaults intact" % file_name)
	check(PermissionsType.new().load_overrides(directory.path_join("missing.json")) != "", "a missing policy file is refused")


func test_bootstrap() -> void:
	service.accounts.clear()
	add_account("owner", 10)
	add_account("other", 10)
	OS.set_environment("BOOTSTRAP_ADMIN", "owner, ghost")
	check(service._bootstrap_administrators(), "bootstrap succeeds even when a named account does not exist yet")
	check(level_of("owner") == 40 and level_of("other") == 10, "bootstrap promotes only the named, existing accounts")
	var logged := false
	for entry in service.audit.recent(50):
		if entry.action == "bootstrap.administrator" and entry.target == "owner":
			logged = true
	check(logged, "bootstrap promotions are audited")
	OS.set_environment("BOOTSTRAP_ADMIN", "")
