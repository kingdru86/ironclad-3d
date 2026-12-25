extends "res://core/service_base.gd"
## Staff features: permission checks, account administration, the audit trail and the module switch.


## Permission and level management. Every route checks a named permission against
## server-held data; changes are applied, saved and audited together or not at all.
func handle(method: String, endpoint: String, query: String, username: String, body: Dictionary) -> Dictionary:
	match [method, endpoint]:
		["GET", "/v1/admin/accounts"]:
			return _admin_list_accounts(username)
		["GET", "/v1/admin/audit"]:
			return _admin_audit(username, query)
		["POST", "/v1/admin/account/level"]:
			return _admin_set_level(username, body)
		["POST", "/v1/admin/account/permissions"]:
			return _admin_set_permission(username, body)
		["GET", "/v1/admin/modules"]:
			return _admin_modules(username)
		["POST", "/v1/admin/modules"]:
			return _admin_set_module(username, body)
		["POST", "/v1/admin/items/give"]:
			return _admin_give_gear(username, body)
	return _fail(404, "Not found.")


## Returns an error response when the account lacks the permission, else {}.
## Refusals are audited, but at most 5 an hour per account so they cannot flood the log.
func _require_permission(username: String, permission: String, endpoint: String) -> Dictionary:
	if permissions.allowed(accounts[username], permission):
		return {}
	if _rate("denied-log:" + username, 5, 3600):
		audit.record(username, "permission.denied", "", {"permission": permission, "endpoint": endpoint}, request_ip)
	return _fail(403, "You do not have permission to do that.")


func my_permissions(account: Dictionary) -> Dictionary:
	var body := {
		"ok": true,
		"level": permissions.level_of(account),
		"rank": ctx.profiles.rank_for_level(permissions.level_of(account)),
		"permissions": permissions.effective(account),
	}
	if permissions.allowed(account, "permissions.manage"):
		body["catalogue"] = permissions.required
		body["assignable_levels"] = PermissionsType.ASSIGNABLE_LEVELS
		body["locked"] = PermissionsType.LOCKED_TO_ADMINISTRATOR
	return {"code": 200, "body": body}


func _admin_modules(username: String) -> Dictionary:
	var denied := _require_permission(username, "server.manage", "/v1/admin/modules")
	if not denied.is_empty():
		return denied
	return {"code": 200, "body": ctx.modules.admin_report()}


## Switches an optional module on or off. The choice is saved and survives restarts;
## the module's data is never touched.
func _admin_set_module(username: String, body: Dictionary) -> Dictionary:
	var denied := _require_permission(username, "server.manage", "/v1/admin/modules")
	if not denied.is_empty():
		return denied
	var id := str(body.get("id", ""))
	if not body.get("enabled") is bool or not ctx.modules.host.has_module(id):
		return _fail(400, "Provide a module id and enabled true or false.")
	var wanted: bool = body["enabled"]
	if not ctx.modules.set_enabled(id, wanted) and wanted:
		return _fail(409, "Module could not start: " + ctx.modules.host.reason_of(id))
	if not audit.record(username, "module.enable" if wanted else "module.disable", id, {}, request_ip):
		return _fail(503, "Audit log unavailable.")
	return {"code": 200, "body": ctx.modules.admin_report()}


func _admin_list_accounts(username: String) -> Dictionary:
	var denied := _require_permission(username, "accounts.read", "/v1/admin/accounts")
	if not denied.is_empty():
		return denied
	var rows: Array = []
	for row in accounts.values():
		rows.append(ctx.profiles.staff_account(row, username))
	return {"code": 200, "body": {"ok": true, "accounts": rows}}


func _admin_audit(username: String, query: String) -> Dictionary:
	var denied := _require_permission(username, "audit.read", "/v1/admin/audit")
	if not denied.is_empty():
		return denied
	var limit := int(_query_param(query, "limit")) if _query_param(query, "limit").is_valid_int() else 50
	return {"code": 200, "body": {"ok": true, "entries": audit.recent(limit)}}


## Puts a new piece of gear (weapon or off-hand kind, level, rarity) in an online player's bag:
## {user (name or User ID; blank = yourself), kind, level, rarity}. Audited as items.give.
func _admin_give_gear(username: String, body: Dictionary) -> Dictionary:
	var denied := _require_permission(username, "items.manage", "/v1/admin/items/give")
	if not denied.is_empty():
		return denied
	var lookup := str(body.get("user", "")).strip_edges()
	var target: String = username if lookup.is_empty() else ctx.store.resolve_user(lookup)
	if target == "":
		return _fail(400, "No account has that name or User ID.")
	var items: Object = ctx.modules.host.services.get_service("items.core")
	if items == null or not items.has_method("staff_give"):
		return _fail(503, "The items module is not running.")
	var given: Dictionary = items.staff_give(target, str(body.get("kind", "")), _int_field(body, "level"), _int_field(body, "rarity"))
	if not given.get("ok", false):
		return _fail(400, str(given.get("message", "That could not be given.")))
	var detail := {"item": given["name"], "kind": given["kind"], "level": given["level"], "rarity": given["rarity"]}
	if not audit.record(username, "items.give", target, detail, request_ip):
		return _fail(500, "The audit log could not be written, so nothing was recorded.")
	return {"code": 200, "body": {"ok": true, "user": target, "item": given["name"], "waiting": given.get("waiting", false)}}


func _admin_set_level(username: String, body: Dictionary) -> Dictionary:
	var denied := _require_permission(username, "accounts.set_level", "/v1/admin/account/level")
	if not denied.is_empty():
		return denied
	var target: String = ctx.store.resolve_user(str(body.get("user_id", "")))
	var new_level := _int_field(body, "user_level")
	if target == "" or not permissions.is_assignable_level(new_level):
		return _fail(400, "Unknown account or reserved level.")
	var old_level := permissions.level_of(accounts[target])
	# Only administrators reach this point, so refusing self-demotion guarantees that
	# at least one administrator always remains.
	if target == username and new_level < PermissionsType.LEVEL_ADMINISTRATOR:
		return _fail(400, "An administrator cannot demote their own account.")
	var before: Dictionary = accounts[target].duplicate(true)
	accounts[target].user_level = new_level
	var detail := {"from": old_level, "to": new_level}
	return _commit_audited(username, "account.set_level", target, before, detail, {"ok": true, "account": ctx.profiles.staff_account(accounts[target], username)})


func _admin_set_permission(username: String, body: Dictionary) -> Dictionary:
	var denied := _require_permission(username, "permissions.manage", "/v1/admin/account/permissions")
	if not denied.is_empty():
		return denied
	var target: String = ctx.store.resolve_user(str(body.get("user_id", "")))
	var permission := str(body.get("permission", ""))
	var effect := str(body.get("effect", ""))
	if target == "" or not permissions.is_known(permission) or effect not in ["grant", "deny", "clear"]:
		return _fail(400, "Unknown account, permission or effect.")
	if permissions.is_locked(permission):
		return _fail(400, "That permission comes from the administrator level and cannot be changed here.")
	if target == username:
		return _fail(400, "You cannot change your own permissions.")
	var before: Dictionary = accounts[target].duplicate(true)
	permissions.apply_override(accounts[target], permission, effect)
	var detail := {"permission": permission, "effect": effect}
	var reply := {"ok": true, "account": ctx.profiles.staff_account(accounts[target], username), "permission_overrides": permissions.overrides_of(accounts[target])}
	return _commit_audited(username, "account.permission", target, before, detail, reply)


## Saves an account change and records it. If either step fails the change is undone,
## so an administrative action never exists without both its record and its effect.
func _commit_audited(actor: String, action: String, target: String, before: Dictionary, detail: Dictionary, reply: Dictionary) -> Dictionary:
	if not ctx.store.save():
		accounts[target] = before
		return _fail(503, "Account storage unavailable.")
	if not audit.record(actor, action, target, detail, request_ip):
		accounts[target] = before
		ctx.store.save()
		return _fail(503, "Audit log unavailable. The change was not applied.")
	return {"code": 200, "body": reply}


## BOOTSTRAP_ADMIN="alice,bob" promotes those EXISTING accounts to administrator when
## the server starts. It is deliberately not done at registration: on a public server
## anyone could otherwise claim the name first. Register in the app, then restart.
func bootstrap_administrators() -> bool:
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
	return not changed or ctx.store.persist()


## Operator-defined permission thresholds. A bad file stops the server.
func load_permission_policy() -> bool:
	var policy_path := OS.get_environment("PERMISSIONS_FILE").strip_edges()
	if policy_path.is_empty():
		return true
	var problem := permissions.load_overrides(policy_path)
	if problem != "":
		push_error(problem)
		return false
	return true
