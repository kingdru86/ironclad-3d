extends RefCounted
## Staff console part "accounts": the Accounts tab. Lists accounts (searchable, at most 40 rows),
## sets an account's level and grants, denies or clears its permissions. Shown to accounts with
## "accounts.read"; the server separately requires "accounts.set_level" and "permissions.manage"
## for the changes and records them in the audit log.

const StaffHub = preload("res://modules/staff-console/provider.gd")
const ID := "staff-console-accounts"


## Joins the staff console. Does nothing when the staff console is off.
func module_enable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves the staff console. Pages opened from now on have no Accounts tab.
func module_disable(_manager) -> bool:
	var hub = StaffHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true

## Levels an administrator may assign (the server rejects reserved levels).
const LEVELS := {"Player": 10, "Staff": 20, "Moderator": 30}
## Permissions an administrator can grant, deny or clear for one account. The two that control
## levels and permissions are locked to administrators by the server and are not listed.
const GRANTABLE := ["accounts.read", "audit.read", "reports.review", "content.moderate", "server.manage"]

var _accounts: Array = []
var _perm_target := ""
var _filter: LineEdit


func staff_tab() -> Dictionary:
	return {"id": "accounts", "title": "Accounts", "permissions": ["accounts.read"]}


func staff_open(page) -> void:
	page.ask("/v1/admin/accounts", {}, HTTPClient.METHOD_GET)


func staff_reply(page, result: Dictionary) -> bool:
	var path := str(result.get("path", ""))
	if path == "/v1/admin/accounts":
		if page.showing("accounts"):
			_accounts = page.list_of(result.get("accounts"))
			_draw_accounts(page)
		return true
	if path == "/v1/admin/account/permissions":
		page.say("Permission changed.")
		page.show_tab("accounts")
		return true
	if path == "/v1/admin/account/level":
		page.say("Level changed.")
		page.show_tab("accounts")
		return true
	return false


func _draw_accounts(page) -> void:
	page.clear(page.body)
	_filter = page.field("Search by name")
	_filter.text_changed.connect(func(_text): _draw_account_rows(page))
	page.body.add_child(_filter)
	_draw_account_rows(page)


## Draws the accounts whose name contains the search text (at most 40 rows).
func _draw_account_rows(page) -> void:
	for child in page.body.get_children():
		if child != _filter:
			child.queue_free()
	var needle := _filter.text.strip_edges().to_lower()
	var shown := 0
	for raw in _accounts:
		var account: Dictionary = page.dict_of(raw)
		var name := str(account.get("username", account.get("display_name", "")))
		if name == "" or (needle != "" and not name.to_lower().contains(needle)):
			continue
		shown += 1
		if shown > 40:
			break
		var items: Array = [page.label("%s  (level %d)" % [name, int(account.get("user_level", 0))], 13)]
		var user_id := str(account.get("user_id", account.get("id", "")))
		for level_name in LEVELS:
			items.append(page.button(level_name.to_upper(), func(): page.ask("/v1/admin/account/level", {"user_id": user_id, "user_level": LEVELS[level_name]})))
		items.append(page.button("PERMISSIONS", func():
			_perm_target = "" if _perm_target == user_id else user_id
			_draw_account_rows(page)
		))
		page.body.add_child(page.row(items))
		if user_id != "" and user_id == _perm_target:
			_draw_permissions(page, user_id, page.dict_of(account.get("permission_overrides")))
	if shown == 0:
		page.body.add_child(page.label("No accounts match.", 12, "muted"))


## One row per grantable permission with its current override (granted, denied or default) and
## buttons to change it. The server refuses changes it does not allow and audits the rest.
func _draw_permissions(page, user_id: String, overrides: Dictionary) -> void:
	for permission in GRANTABLE:
		var current := "default"
		if typeof(overrides.get("grant")) == TYPE_ARRAY and permission in overrides["grant"]:
			current = "granted"
		elif typeof(overrides.get("deny")) == TYPE_ARRAY and permission in overrides["deny"]:
			current = "denied"
		var items: Array = [page.label("  %s: %s" % [permission, current], 12, "muted")]
		for effect in ["grant", "deny", "clear"]:
			items.append(page.button(effect.to_upper(), func(): page.ask("/v1/admin/account/permissions", {"user_id": user_id, "permission": permission, "effect": effect})))
		page.body.add_child(page.row(items))
