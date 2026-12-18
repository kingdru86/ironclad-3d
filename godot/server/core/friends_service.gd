extends "res://core/service_base.gd"
## The friend relationship: requests, answers and the lists built from them.
## Core keeps only the relationship itself, because the privacy rule
## (profiles.can_view) needs it. Richer social features belong in modules.


const MAX_FRIENDS := 500
const MAX_BLOCKS := 200
const MAX_PENDING_PER_TARGET := 50
const REQUESTS_PER_HOUR := 30
## Cancel, remove, block and unblock together. Each one rewrites the account file.
const CHANGES_PER_HOUR := 120


## True when `second` is on `first`'s friend list.
func are_friends(first: String, second: String) -> bool:
	return second in accounts.get(first, {}).get("friends", [])


## True when `owner` has blocked `other`.
func has_blocked(owner: String, other: String) -> bool:
	return other in accounts.get(owner, {}).get("blocked", [])


## True when either account has blocked the other.
func is_blocked_between(first: String, second: String) -> bool:
	return has_blocked(first, second) or has_blocked(second, first)


## Names of the players `username` has sent a friend request to that is still waiting
## for an answer, sorted. This scans every account, so it costs time in proportion to the
## number of accounts.
func outgoing_of(username: String) -> Array:
	var names: Array = []
	for name in accounts:
		if username in accounts[name].requests:
			names.append(name)
	names.sort()
	return names


## Profile views, as `viewer` may see them, for each account name in `names`.
func profiles_of(names: Array, viewer: String) -> Array:
	var result: Array = []
	for name in names:
		if accounts.has(name):
			result.append(ctx.profiles.view_for(accounts[name], viewer))
	return result


## GET /v1/friends (friends, incoming requests, outgoing requests, blocked players) and the
## POST actions request, respond, cancel, remove, block and unblock. Requests have their
## own hourly limit; cancel, remove, block and unblock share CHANGES_PER_HOUR.
func handle(method: String, endpoint: String, username: String, body: Dictionary) -> Dictionary:
	var account: Dictionary = accounts[username]
	if endpoint == "/v1/friends":
		return {"code": 200, "body": {
			"ok": true,
			"friends": profiles_of(account.friends, username),
			"requests": profiles_of(account.requests, username),
			"outgoing": profiles_of(outgoing_of(username), username),
			"blocked": cards_of(account.blocked),
		}}
	if method != "POST":
		return _fail(404, "Not found.")
	if endpoint in ["/v1/friends/cancel", "/v1/friends/remove", "/v1/friends/block", "/v1/friends/unblock"]:
		if not _rate("friend-change:" + username, CHANGES_PER_HOUR, 3600):
			return _fail(429, "Too many changes to your friends list. Try again later.")
	match endpoint:
		"/v1/friends/request": return _request(username, account, body)
		"/v1/friends/respond": return _respond(username, account, body)
		"/v1/friends/cancel": return _cancel(username, body)
		"/v1/friends/remove": return _remove(username, account, body)
		"/v1/friends/block": return _block(username, account, body)
		"/v1/friends/unblock": return _unblock(account, body)
	return _fail(404, "Not found.")


## Only the public card of each name: a blocked player's profile settings stay private.
func cards_of(names: Array) -> Array:
	var result: Array = []
	for name in names:
		if accounts.has(name):
			result.append(ctx.profiles.card(accounts[name]))
	return result


## The other player named in the request body, or "" when unknown or yourself.
func _target(username: String, body: Dictionary) -> String:
	var target: String = ctx.store.resolve_user(_string_field(body, "user_id"))
	if not accounts.has(target) or target == username:
		return ""
	return target


## Sends a friend request. Answers "ok" without doing anything when you are already friends
## or the request already exists; a block looks the same as an unknown player.
func _request(username: String, account: Dictionary, body: Dictionary) -> Dictionary:
	if not _rate("friend-request:" + username, REQUESTS_PER_HOUR, 3600):
		return _fail(429, "Too many friend requests. Try again later.")
	var target := _target(username, body)
	# A block looks exactly like an unknown player, so it cannot be probed for.
	if target == "" or is_blocked_between(username, target):
		return _fail(404, "Player not found.")
	if target in account.friends:
		return {"code": 200, "body": {"ok": true}}
	var theirs: Dictionary = accounts[target]
	if username in theirs.requests:
		return {"code": 200, "body": {"ok": true}}
	if account.friends.size() >= MAX_FRIENDS:
		return _fail(409, "Your friends list is full.")
	if theirs.requests.size() >= MAX_PENDING_PER_TARGET:
		return _fail(409, "That player has too many pending requests.")
	theirs.requests.append(username)
	if not _save():
		theirs.requests.erase(username)
		return _fail(500, "Could not save the request.")
	_announce("friends.requested", {"from": username, "to": target})
	return {"code": 200, "body": {"ok": true}}


## Accepts or declines a request sent to `username`. Both friend lists must have room to accept.
func _respond(username: String, account: Dictionary, body: Dictionary) -> Dictionary:
	var requester: String = ctx.store.resolve_user(_string_field(body, "user_id"))
	var accept := _bool_field(body, "accept")
	if requester == "" or not accounts.has(requester) or requester not in account.requests:
		return _fail(404, "Friend request not found.")
	if accept and (account.friends.size() >= MAX_FRIENDS or accounts[requester].friends.size() >= MAX_FRIENDS):
		return _fail(409, "A friends list is full.")
	account.requests.erase(requester)
	if accept:
		if requester not in account.friends:
			account.friends.append(requester)
		if username not in accounts[requester].friends:
			accounts[requester].friends.append(username)
	if not _save():
		return _fail(500, "Could not save your answer. Try again.")
	if accept:
		_announce("friends.accepted", {"user": username, "friend": requester})
	return {"code": 200, "body": {"ok": true, "accepted": accept}}


## Withdraws a request you sent.
func _cancel(username: String, body: Dictionary) -> Dictionary:
	var target := _target(username, body)
	if target == "" or username not in accounts[target].requests:
		return _fail(404, "Friend request not found.")
	accounts[target].requests.erase(username)
	if not _save():
		return _fail(500, "Could not save the change. Try again.")
	return {"code": 200, "body": {"ok": true}}


## Ends a friendship on both sides.
func _remove(username: String, account: Dictionary, body: Dictionary) -> Dictionary:
	var target := _target(username, body)
	if target == "" or target not in account.friends:
		return _fail(404, "Friend not found.")
	_drop_relationship(username, target)
	if not _save():
		return _fail(500, "Could not save the change. Try again.")
	_announce("friends.removed", {"user": username, "friend": target})
	return {"code": 200, "body": {"ok": true}}


## Blocks a player: friendship and requests in both directions end, and neither
## side can find or message the other afterwards.
func _block(username: String, account: Dictionary, body: Dictionary) -> Dictionary:
	var target := _target(username, body)
	if target == "":
		return _fail(404, "Player not found.")
	if target in account.blocked:
		return {"code": 200, "body": {"ok": true}}
	if account.blocked.size() >= MAX_BLOCKS:
		return _fail(409, "Your block list is full.")
	_drop_relationship(username, target)
	account.blocked.append(target)
	if not _save():
		return _fail(500, "Could not save the block. Try again.")
	_announce("friends.blocked", {"user": username, "blocked": target})
	return {"code": 200, "body": {"ok": true}}


## Removes a player from the block list. It does not restore the friendship.
func _unblock(account: Dictionary, body: Dictionary) -> Dictionary:
	var target: String = ctx.store.resolve_user(_string_field(body, "user_id"))
	if target == "" or target not in account.blocked:
		return _fail(404, "Player not found.")
	account.blocked.erase(target)
	if not _save():
		return _fail(500, "Could not save the change. Try again.")
	return {"code": 200, "body": {"ok": true}}


## Removes the friendship and any pending request between two players, in both directions.
func _drop_relationship(first: String, second: String) -> void:
	for pair in [[first, second], [second, first]]:
		accounts[pair[0]].friends.erase(pair[1])
		accounts[pair[0]].requests.erase(pair[1])
