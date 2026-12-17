extends "res://core/service_base.gd"
## Profiles: the single visibility rule, the views built from it, and profile endpoints.


## GET /v1/profile            your own profile
## GET /v1/profile?user_id=X  someone else's, if their privacy setting allows it
func handle_get(username: String, query: String) -> Dictionary:
	var lookup := _query_param(query, "user_id")
	if lookup == "" and query.contains("=") == false:
		lookup = query.uri_decode()
	if lookup == "":
		return {"code": 200, "body": {"ok": true, "profile": private_account(accounts[username])}}
	var target: String = ctx.store.resolve_user(lookup)
	if target == "":
		return _fail(404, "Player not found.")
	if not can_view(target, username):
		# A block gives the same answer as a private profile, so it is not revealed.
		var reason_privacy := "private" if ctx.friends.has_blocked(target, username) else str(accounts[target].get("privacy", "public"))
		return _fail(403, profile_rules.hidden_reason(reason_privacy))
	var profile := view_for(accounts[target], username)
	return {"code": 200, "body": {"ok": true, "profile": profile}}


func handle_update(username: String, body: Dictionary) -> Dictionary:
	var checked := profile_rules.validate_update(body)
	if not checked.ok:
		return _fail(400, str(checked.error))
	var account: Dictionary = accounts[username]
	var before := account.duplicate(true)
	for key in checked.fields:
		account[key] = checked.fields[key]
	var reply := _saved_or_rollback(username, before, {"ok": true, "profile": private_account(account)})
	if reply.code == 200:
		_announce("profile.updated", {"username": username, "user_id": str(account.user_id)})
	return reply


## Whether `viewer` may see the full profile of `target` (both account names).
## Also handed to modules, so media and other profile data follow the same rule.
func can_view(target: String, viewer: String) -> bool:
	if not accounts.has(target) or not accounts.has(viewer):
		return false
	var moderator := permissions.allowed(accounts[viewer], "content.moderate")
	if ctx.friends.has_blocked(target, viewer) and not moderator:
		return false
	return profile_rules.can_view(str(accounts[target].get("privacy", "public")), target == viewer, ctx.friends.are_friends(target, viewer), moderator)


## The part of a profile anyone signed in may see, whatever its privacy setting.
func card(row: Dictionary) -> Dictionary:
	return {
		"username": str(row.get("username", "")),
		"user_id": str(row.get("user_id", "")),
		"rank": rank_for_level(permissions.level_of(row)),
	}


## A profile as `viewer` is allowed to see it: the full profile, or just the card
## marked `restricted` when the owner's privacy setting hides it.
func view_for(row: Dictionary, viewer: String) -> Dictionary:
	var view := card(row)
	if not can_view(str(row.get("username", "")), viewer):
		view["restricted"] = true
		return view
	view["display_name"] = str(row.get("display_name", ""))
	view["status"] = str(row.get("status", ""))
	view["bio"] = str(row.get("bio", ""))
	# A live session is never shown to ordinary players: presence is the optional
	# presence module's job, and it honors invisible mode. Staff and the owner may see it.
	var username := str(row.get("username", ""))
	if viewer == username or permissions.allowed(accounts[viewer], "content.moderate"):
		view["online"] = ctx.sessions.has_active(row)
	return view


## Everything about your own account, including private settings.
func private_account(row: Dictionary) -> Dictionary:
	var value := card(row)
	value["display_name"] = str(row.get("display_name", ""))
	value["status"] = str(row.get("status", ""))
	value["bio"] = str(row.get("bio", ""))
	value["privacy"] = str(row.get("privacy", "public"))
	value["online"] = ctx.sessions.has_active(row)
	value["user_level"] = permissions.level_of(row)
	value["permissions"] = permissions.effective(row)
	value["recovery_codes_remaining"] = row.get("recovery", []).size()
	value["session_count"] = row.get("sessions", []).size()
	return value


## What staff dashboards show: the profile view plus level information.
func staff_account(row: Dictionary, viewer: String) -> Dictionary:
	var value := view_for(row, viewer)
	value["user_level"] = permissions.level_of(row)
	if permissions.allowed(accounts[viewer], "permissions.manage"):
		value["permission_overrides"] = permissions.overrides_of(row)
	return value


func rank_for_level(level: int) -> String:
	if level >= 40:
		return "Administrator"
	if level >= 30:
		return "Moderator"
	if level >= 20:
		return "Staff"
	return "Player"
