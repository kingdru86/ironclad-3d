extends "res://core/service_base.gd"
## The friend relationship: requests, answers and the lists built from them.
## Core keeps only the relationship itself, because the privacy rule
## (profiles.can_view) needs it. Richer social features belong in modules.


func are_friends(first: String, second: String) -> bool:
	return second in accounts.get(first, {}).get("friends", [])


## Profile views, as `viewer` may see them, for each account name in `names`.
func profiles_of(names: Array, viewer: String) -> Array:
	var result: Array = []
	for name in names:
		if accounts.has(name):
			result.append(ctx.profiles.view_for(accounts[name], viewer))
	return result


## GET /v1/friends, POST /v1/friends/request, POST /v1/friends/respond.
func handle(method: String, endpoint: String, username: String, body: Dictionary) -> Dictionary:
	var account: Dictionary = accounts[username]
	if endpoint == "/v1/friends":
		return {"code": 200, "body": {
			"ok": true,
			"friends": profiles_of(account.friends, username),
			"requests": profiles_of(account.requests, username),
		}}
	if endpoint == "/v1/friends/request" and method == "POST":
		return _request(username, account, body)
	if endpoint == "/v1/friends/respond" and method == "POST":
		return _respond(username, account, body)
	return _fail(404, "Not found.")


func _request(username: String, account: Dictionary, body: Dictionary) -> Dictionary:
	var target: String = ctx.store.resolve_user(str(body.get("user_id", "")))
	if not accounts.has(target) or target == username:
		return _fail(404, "Player not found.")
	var already_asked: bool = username in accounts[target].requests
	if not already_asked and username not in account.friends:
		accounts[target].requests.append(username)
		_save()
		_announce("friends.requested", {"from": username, "to": target})
	return {"code": 200, "body": {"ok": true}}


func _respond(username: String, account: Dictionary, body: Dictionary) -> Dictionary:
	var requester: String = ctx.store.resolve_user(str(body.get("user_id", "")))
	var accept := _bool_field(body, "accept")
	if requester == "" or requester not in account.requests:
		return _fail(404, "Friend request not found.")
	account.requests.erase(requester)
	if accept:
		if requester not in account.friends:
			account.friends.append(requester)
		if username not in accounts[requester].friends:
			accounts[requester].friends.append(username)
	_save()
	if accept:
		_announce("friends.accepted", {"user": username, "friend": requester})
	return {"code": 200, "body": {"ok": true, "accepted": accept}}
