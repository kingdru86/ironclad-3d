extends RefCounted
## Parties: a few friends playing together.
##
## Rules (the server decides; nothing from the client is trusted):
##   - A player is in at most one party of up to `max_members`. Inviting someone while not in a
##     party starts one, with the inviter as leader.
##   - Any member may invite a friend (no member and the friend blocked either way). Invites
##     last `invite_seconds`.
##   - JOIN PARTY: a friend's party can be joined directly while it is open (the default) and has
##     room, unless the joiner and a member have blocked each other.
##   - The leader may kick, and open or close the party to joins. When the leader leaves, the next
##     member leads; a party left with one member ends.
## Parties live in memory only: a server restart ends them, and nothing is saved.
## Others: "party.core" members_of(user) -> Array of usernames; event "party.changed" {party, members}.

const SERVICE := "party.core"
const CHANGES_PER_MINUTE := 30
const STATES_PER_MINUTE := 60

var max_members := 4
var invite_seconds := 300

var _api
var _events
var _id := "party"
var _seq := 0
## Party id -> {id, leader, members: [usernames], open}.
var _parties: Dictionary = {}
## Username -> party id.
var _member_of: Dictionary = {}
## Username invited -> {party id: {by, at}}.
var _invites: Dictionary = {}
## Username -> {character, world} while one of their characters is in the world.
var _in_world: Dictionary = {}


func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_id = str(context.get("id", "party"))
	max_members = clampi(int(context["config"].get("max_members", 4)), 2, 8)
	invite_seconds = clampi(int(context["config"].get("invite_seconds", 300)), 30, 3600)
	_parties.clear(); _member_of.clear(); _invites.clear(); _in_world.clear()
	if context["services"].has_method("register") and not context["services"].register(_id, SERVICE, self):
		return "the service \"%s\" is already taken" % SERVICE
	_events = context.get("events")
	if _events != null:
		_events.subscribe(_id, "world.joined", _on_joined)
		_events.subscribe(_id, "world.left", _on_left)
	return true


func module_stop(_context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(_id)
	_parties.clear(); _member_of.clear(); _invites.clear(); _in_world.clear()


## The usernames in a player's party (empty when they are in none).
func members_of(user: String) -> Array:
	var party: Dictionary = _parties.get(_member_of.get(user, ""), {})
	return party.get("members", []).duplicate()


func _on_joined(_topic: String, payload: Dictionary) -> void:
	var user := str(payload.get("user", ""))
	if not user.is_empty():
		_in_world[user] = {"character": str(payload.get("name", "")).left(32), "class": str(payload.get("class", "")).left(32), "world": str(payload.get("world", "")).left(32)}


func _on_left(_topic: String, payload: Dictionary) -> void:
	_in_world.erase(str(payload.get("user", "")))


## GET /v1/party/state; POST invite {username}, answer {party, accept}, join {username}, leave,
## kick {username}, open {open}.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var viewer: String = context["viewer"]
	if method == "GET" and path == "/v1/party/state":
		if not context["rate"].call("party-state:" + viewer, STATES_PER_MINUTE, 60):
			return _fail(429, "You are refreshing too fast.")
		return _state(viewer, context)
	if method != "POST":
		return _fail(404, "Not found.")
	if not context["rate"].call("party-change:" + viewer, CHANGES_PER_MINUTE, 60):
		return _fail(429, "You are changing your party too fast.")
	var reply: Dictionary
	match path:
		"/v1/party/invite": reply = _invite(viewer, body, context)
		"/v1/party/answer": reply = _answer(viewer, body)
		"/v1/party/join": reply = _join(viewer, body, context)
		"/v1/party/leave": reply = _leave(viewer)
		"/v1/party/kick": reply = _kick(viewer, body)
		"/v1/party/open": reply = _set_open(viewer, body)
		_: return _fail(404, "Not found.")
	return reply if not reply.is_empty() else _state(viewer, context)


# --- routes ---------------------------------------------------------------------------

## Your party, your invites, and which friends are in a party you could join right now.
func _state(viewer: String, context: Dictionary) -> Dictionary:
	_forget_old_invites()
	var shown: Variant = null
	var party: Dictionary = _parties.get(_member_of.get(viewer, ""), {})
	if not party.is_empty():
		var members: Array = []
		for user: String in party["members"]:
			var row := {"username": user, "leader": user == party["leader"], "in_game": _in_world.has(user)}
			row.merge(_in_world.get(user, {}))
			members.append(row)
		shown = {"id": party["id"], "leader": party["leader"], "open": party["open"], "max": max_members, "members": members}
	var invites: Array = []
	for party_id: String in _invites.get(viewer, {}):
		var invited: Dictionary = _parties.get(party_id, {})
		if not invited.is_empty():
			invites.append({"party": party_id, "from": _invites[viewer][party_id]["by"], "leader": invited["leader"], "size": invited["members"].size()})
	var joinable: Array = []
	for friend: Variant in context.get("friends", []):
		var theirs: Dictionary = _parties.get(_member_of.get(str(friend), ""), {})
		if not theirs.is_empty() and theirs["open"] and theirs["members"].size() < max_members and viewer not in theirs["members"]:
			joinable.append(str(friend))
	return {"code": 200, "body": {"ok": true, "party": shown, "invites": invites, "joinable": joinable}}


func _invite(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var target := _name(body.get("username"))
	if target.is_empty() or target == viewer or target not in context.get("friends", []) or _api.is_blocked(viewer, target):
		return _fail(400, "You can invite your friends.")
	var party := _party_of_or_new(viewer)
	if target in party["members"]:
		return _fail(409, "%s is already in your party." % target)
	if party["members"].size() >= max_members:
		return _fail(409, "Your party is full.")
	for member: String in party["members"]:
		if _api.is_blocked(member, target):
			return _fail(400, "You can invite your friends.")
	if not _invites.has(target):
		_invites[target] = {}
	_invites[target][party["id"]] = {"by": viewer, "at": Time.get_unix_time_from_system()}
	if _events != null:
		_events.publish("notify.send", {"to": target, "kind": "group", "text": "%s invited you to a party." % viewer})
	return {}


func _answer(viewer: String, body: Dictionary) -> Dictionary:
	_forget_old_invites()
	var party_id := str(body.get("party", ""))
	var waiting: Dictionary = _invites.get(viewer, {})
	if not waiting.has(party_id) or not body.get("accept") is bool:
		return _fail(404, "That invite has ended.")
	waiting.erase(party_id)
	if body["accept"]:
		var party: Dictionary = _parties.get(party_id, {})
		if party.is_empty():
			return _fail(404, "That party has ended.")
		if party["members"].size() >= max_members:
			return _fail(409, "That party is full.")
		_enter(viewer, party)
	return {}


func _join(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var friend := _name(body.get("username"))
	var party: Dictionary = _parties.get(_member_of.get(friend, ""), {})
	if friend not in context.get("friends", []) or party.is_empty() or not party["open"]:
		return _fail(404, "%s is not in a party you can join." % friend)
	if viewer in party["members"]:
		return _fail(409, "You are already in that party.")
	if party["members"].size() >= max_members:
		return _fail(409, "That party is full.")
	for member: String in party["members"]:
		if _api.is_blocked(viewer, member):
			return _fail(404, "%s is not in a party you can join." % friend)
	_enter(viewer, party)
	return {}


func _leave(viewer: String) -> Dictionary:
	if not _member_of.has(viewer):
		return _fail(404, "You are not in a party.")
	_remove(viewer)
	return {}


func _kick(viewer: String, body: Dictionary) -> Dictionary:
	var party: Dictionary = _parties.get(_member_of.get(viewer, ""), {})
	var target := _name(body.get("username"))
	if party.is_empty() or party["leader"] != viewer:
		return _fail(403, "Only the party leader can remove members.")
	if target == viewer or target not in party["members"]:
		return _fail(404, "%s is not in your party." % target)
	_remove(target)
	return {}


func _set_open(viewer: String, body: Dictionary) -> Dictionary:
	var party: Dictionary = _parties.get(_member_of.get(viewer, ""), {})
	if party.is_empty() or party["leader"] != viewer:
		return _fail(403, "Only the party leader can change this.")
	if not body.get("open") is bool:
		return _fail(400, "Choose open true or false.")
	party["open"] = body["open"]
	_changed(party)
	return {}


# --- helpers ----------------------------------------------------------------------------

func _party_of_or_new(user: String) -> Dictionary:
	if _member_of.has(user):
		return _parties[_member_of[user]]
	_seq += 1
	var party := {"id": "p%d" % _seq, "leader": user, "members": [user], "open": true}
	_parties[party["id"]] = party
	_member_of[user] = party["id"]
	return party


## Moves a player into a party, leaving any party they were in.
func _enter(user: String, party: Dictionary) -> void:
	if _member_of.has(user):
		_remove(user)
	party["members"].append(user)
	_member_of[user] = party["id"]
	_changed(party)


## Takes a player out of their party: the next member leads, and a party of one ends.
func _remove(user: String) -> void:
	var party: Dictionary = _parties.get(_member_of.get(user, ""), {})
	_member_of.erase(user)
	if party.is_empty():
		return
	party["members"].erase(user)
	if party["leader"] == user and not party["members"].is_empty():
		party["leader"] = party["members"][0]
	if party["members"].size() <= 1:
		for member: String in party["members"]:
			_member_of.erase(member)
		_parties.erase(party["id"])
		party["members"] = []
	_changed(party)


func _changed(party: Dictionary) -> void:
	if _events != null:
		_events.publish("party.changed", {"party": party["id"], "members": party["members"].duplicate()})


func _forget_old_invites() -> void:
	var now := Time.get_unix_time_from_system()
	for user: String in _invites.keys():
		for party_id: String in _invites[user].keys():
			if now - float(_invites[user][party_id]["at"]) > invite_seconds or not _parties.has(party_id):
				_invites[user].erase(party_id)
		if _invites[user].is_empty():
			_invites.erase(user)


func _name(value: Variant) -> String:
	return value.strip_edges() if value is String and value.length() <= 64 else ""


func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
