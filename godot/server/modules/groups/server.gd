extends RefCounted
## Groups: named communities of players, public or by invitation.
##
## Rules, all enforced here and never by the client:
##   - Anyone may join a "public" group. A group set to "invite" can only be joined by a player
##     the owner invited; players who are neither invited nor members cannot even see it.
##   - Only the owner invites, and only friends, so invitations cannot be used to pester strangers.
##     The owner also edits the description and deletes the group.
##     The owner cannot leave; they delete the group instead. Moderators ("content.moderate")
##     can delete any group.
##   - Nobody joins, is invited to, or sees a group whose owner they have blocked (or who blocked
##     them).
##   - A removed player cannot re-join on their own (the group keeps its last MAX_REMOVED removed
##     names). The owner can invite them again.
##   - Limits: members per group, groups joined and owned per player, groups in total, names unique.
##   - Text with control characters or text-direction overrides is rejected, not cleaned.
## All groups are one document, so removing this module leaves core data untouched.
## Invitations are announced with "notify.send" so the notifications module can show them.

const VISIBILITIES := ["public", "invite"]
const MIN_NAME_CHARS := 3
const MAX_NAME_CHARS := 32
const MAX_DESCRIPTION_CHARS := 200
const MAX_GROUPS_TOTAL := 500
const MAX_JOINED := 10
const MAX_OWNED := 3
const MAX_INVITED := 50
const MAX_REMOVED := 100
const CREATES_PER_DAY := 5
const LISTS_PER_MINUTE := 30
const CHANGES_PER_MINUTE := 30
const LIST_LIMIT := 50

var max_members := 50

var _api
var _documents
var _events
var _state: Dictionary = {"v": 1, "seq": 0, "items": []}
## Control characters and text-direction overrides.
var _forbidden_chars := RegEx.new()


## Reads the settings and the saved groups. Returns a message instead of true when core.api,
## document storage or the saved groups are unavailable.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_documents = context.get("documents")
	if _documents == null:
		return "document storage is not available"
	_events = context["events"]
	max_members = clampi(int(context["config"].get("max_members", 50)), 2, 500)
	_forbidden_chars.compile("[\\x00-\\x08\\x0B-\\x1F\\x7F\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]")
	if not _reload():
		return "the groups could not be read"
	if _events != null:
		_events.subscribe(str(context.get("id", "groups")), "search.query", _on_search)
	return true


## Community search: groups the viewer may see whose name holds the query.
func _on_search(_topic: String, asked: Dictionary) -> void:
	var query := str(asked.get("query", ""))
	var viewer := str(asked.get("viewer", ""))
	for group: Dictionary in _state["items"]:
		if query in str(group.get("name", "")).to_lower() and not _hidden_from(viewer, group) and asked.get("add") is Callable:
			asked["add"].call({"kind": "group", "id": group["id"], "title": group["name"],
				"subtitle": "%d members" % group["members"].size()})


## Forgets the in-memory copy. Saved groups are left untouched.
func module_stop(context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(str(context.get("id", "groups")))
	_state = {"v": 1, "seq": 0, "items": []}


## Routes the /v1/groups/* requests. Anything else is 404.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	if method == "GET":
		match path:
			"/v1/groups/list": return _list(viewer, context)
			"/v1/groups/detail": return _detail(viewer, _query_value(query, "id"), context)
	elif method == "POST":
		if not context["rate"].call("groups-change:" + viewer, CHANGES_PER_MINUTE, 60):
			return _fail(429, "You are changing groups too fast.")
		match path:
			"/v1/groups/create": return _create(viewer, body, context)
			"/v1/groups/join": return _join(viewer, body, context)
			"/v1/groups/leave": return _leave(viewer, body)
			"/v1/groups/invite": return _invite(viewer, body, context)
			"/v1/groups/remove": return _remove(viewer, body)
			"/v1/groups/describe": return _describe(viewer, body)
			"/v1/groups/delete": return _delete(viewer, body, context)
	return _fail(404, "Not found.")


# --- reading ----------------------------------------------------------------

## The viewer's groups, then public groups to discover (at most LIST_LIMIT of each), and
## invitations waiting for the viewer.
func _list(viewer: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("groups-list:" + viewer, LISTS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	var mine: Array = []
	var invitations: Array = []
	var discover: Array = []
	for group in _state["items"]:
		if _hidden_from(viewer, group):
			continue
		if viewer in group["members"]:
			mine.append(_summary(group, viewer))
		elif viewer in group["invited"]:
			invitations.append(_summary(group, viewer))
		elif group["visibility"] == "public" and discover.size() < LIST_LIMIT and viewer not in group["removed"]:
			discover.append(_summary(group, viewer))
	return {"code": 200, "body": {"ok": true, "mine": mine.slice(0, LIST_LIMIT), "invitations": invitations.slice(0, LIST_LIMIT), "discover": discover}}


## One group with its members. Members, and invited players, see invite-only groups; anyone
## may look at a public one.
func _detail(viewer: String, id: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("groups-list:" + viewer, LISTS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	var group := _find(id)
	if group.is_empty() or _hidden_from(viewer, group):
		return _fail(404, "Group not found.")
	var members: Array = []
	for name in group["members"]:
		if not _api.is_blocked(viewer, name):
			members.append(_api.card_of(name))
	var body := _summary(group, viewer)
	body["members"] = members
	return {"code": 200, "body": {"ok": true, "group": body}}


# --- changes ----------------------------------------------------------------

## Creates a group owned by the viewer, who is its first member.
func _create(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var name := _text(body.get("name"), MAX_NAME_CHARS)
	if name.length() < MIN_NAME_CHARS or _bad_text(body.get("name")) or str(body.get("name")).strip_edges().length() > MAX_NAME_CHARS:
		return _fail(400, "A group name needs %d to %d characters." % [MIN_NAME_CHARS, MAX_NAME_CHARS])
	if _bad_text(body.get("description", "")) or str(body.get("description", "")).strip_edges().length() > MAX_DESCRIPTION_CHARS:
		return _fail(400, "The description must be text of up to %d characters." % MAX_DESCRIPTION_CHARS)
	var visibility = body.get("visibility", "public")
	if typeof(visibility) != TYPE_STRING or visibility not in VISIBILITIES:
		return _fail(400, "Visibility must be public or invite.")
	if _state["items"].size() >= MAX_GROUPS_TOTAL:
		return _fail(409, "There are too many groups already.")
	for group in _state["items"]:
		if group["name"].to_lower() == name.to_lower():
			return _fail(409, "A group with that name exists.")
	if _count(viewer, "members") >= MAX_JOINED or _count(viewer, "owner") >= MAX_OWNED:
		return _fail(409, "You are in too many groups, or own %d already." % MAX_OWNED)
	# The daily limit is counted only after the request is known to be valid.
	if not context["rate"].call("groups-create:" + viewer, CREATES_PER_DAY, 86400):
		return _fail(429, "You can create %d groups a day." % CREATES_PER_DAY)
	_state["seq"] += 1
	var group := {
		"id": "g%d" % _state["seq"], "name": name, "description": str(body.get("description", "")).strip_edges(),
		"owner": viewer, "visibility": visibility, "members": [viewer], "invited": [], "removed": [],
		"created_at": Time.get_unix_time_from_system(),
	}
	_state["items"].append(group)
	return _commit({"ok": true, "group": _summary(group, viewer)})


## Joins a public group, or an invite-only group the viewer was invited to.
func _join(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var group := _find(_text(body.get("id"), 20))
	if group.is_empty() or _hidden_from(viewer, group):
		return _fail(404, "Group not found.")
	if viewer in group["members"]:
		return {"code": 200, "body": {"ok": true, "group": _summary(group, viewer)}}
	var invited: bool = viewer in group["invited"]
	if group["visibility"] == "invite" and not invited:
		return _fail(404, "Group not found.")
	if viewer in group["removed"]:
		return _fail(403, "You were removed from this group.")
	if group["members"].size() >= max_members:
		return _fail(409, "This group is full.")
	if _count(viewer, "members") >= MAX_JOINED:
		return _fail(409, "You are in %d groups already." % MAX_JOINED)
	group["invited"].erase(viewer)
	group["members"].append(viewer)
	return _commit({"ok": true, "group": _summary(group, viewer)})


## Leaves a group. The owner cannot leave; they delete the group.
func _leave(viewer: String, body: Dictionary) -> Dictionary:
	var group := _find(_text(body.get("id"), 20))
	if group.is_empty() or viewer not in group["members"]:
		return _fail(404, "Group not found.")
	if group["owner"] == viewer:
		return _fail(409, "The owner cannot leave. Delete the group instead.")
	group["members"].erase(viewer)
	return _commit({"ok": true})


## The owner invites a player, who then sees the group in their invitations and can join.
func _invite(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var group := _find(_text(body.get("id"), 20))
	if group.is_empty() or group["owner"] != viewer:
		return _fail(404, "Group not found.")
	var target: String = _api.resolve_user(_text(body.get("user_id"), 40))
	if target.is_empty() or target == viewer or _api.is_blocked(viewer, target):
		return _fail(404, "Player not found.")
	if not _api.are_friends(viewer, target):
		return _fail(403, "You can only invite your friends.")
	if target in group["members"] or target in group["invited"]:
		return {"code": 200, "body": {"ok": true}}
	if group["invited"].size() >= MAX_INVITED:
		return _fail(409, "Too many invitations are waiting.")
	group["invited"].append(target)
	group["removed"].erase(target)
	var reply := _commit({"ok": true})
	if reply["code"] == 200:
		_events.publish("notify.send", {"to": target, "kind": "group", "text": "%s invited you to the group %s." % [viewer, group["name"]], "target": "groups"})
	return reply


## The owner removes a member. A removed player cannot re-join a public group on their own.
func _remove(viewer: String, body: Dictionary) -> Dictionary:
	var group := _find(_text(body.get("id"), 20))
	if group.is_empty() or group["owner"] != viewer:
		return _fail(404, "Group not found.")
	var target: String = _api.resolve_user(_text(body.get("user_id"), 40))
	if target.is_empty() or target == viewer or target not in group["members"]:
		return _fail(404, "Player not found.")
	group["members"].erase(target)
	if target not in group["removed"]:
		group["removed"].append(target)
	while group["removed"].size() > MAX_REMOVED:
		group["removed"].pop_front()
	return _commit({"ok": true})


## The owner changes the description.
func _describe(viewer: String, body: Dictionary) -> Dictionary:
	var group := _find(_text(body.get("id"), 20))
	if group.is_empty() or group["owner"] != viewer:
		return _fail(404, "Group not found.")
	var text = body.get("description", "")
	if _bad_text(text) or str(text).strip_edges().length() > MAX_DESCRIPTION_CHARS:
		return _fail(400, "The description must be text of up to %d characters." % MAX_DESCRIPTION_CHARS)
	group["description"] = str(text).strip_edges()
	return _commit({"ok": true, "group": _summary(group, viewer)})


## The owner, or a moderator, deletes the group.
func _delete(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var group := _find(_text(body.get("id"), 20))
	var moderator: bool = "content.moderate" in context["permissions"]
	if group.is_empty() or (group["owner"] != viewer and not moderator):
		return _fail(404, "Group not found.")
	_state["items"].erase(group)
	return _commit({"ok": true})


# --- helpers ----------------------------------------------------------------

## Saves all groups and builds the reply, or reports that saving failed (the in-memory change
## is then reloaded from storage so memory and disk agree).
func _commit(reply: Dictionary) -> Dictionary:
	if _documents.write_document("groups", _state):
		return {"code": 200, "body": reply}
	_reload()
	return _fail(503, "That change could not be saved.")


## Reads the saved groups, replacing what is in memory (so unsaved changes are discarded).
## False when storage cannot be read.
func _reload() -> bool:
	var loaded: Dictionary = _documents.read_document("groups", {"v": 1, "seq": 0, "items": []})
	if not loaded.get("ok", false) or typeof(loaded["data"].get("items")) != TYPE_ARRAY:
		return false
	_state = {"v": 1, "seq": int(loaded["data"].get("seq", 0)), "items": []}
	for saved in loaded["data"]["items"]:
		var group := _repaired(saved)
		if not group.is_empty():
			_state["items"].append(group)
	return true


## True when the viewer must not know the group exists: the owner and the viewer have blocked
## each other, or the group is invite-only and the viewer is neither a member nor invited.
func _hidden_from(viewer: String, group: Dictionary) -> bool:
	if viewer in group["members"]:
		return false
	if _api.is_blocked(viewer, group["owner"]):
		return true
	return group["visibility"] == "invite" and viewer not in group["invited"]


## What a viewer sees of a group, without member names.
func _summary(group: Dictionary, viewer: String) -> Dictionary:
	return {
		"id": group["id"], "name": group["name"], "description": group["description"],
		"visibility": group["visibility"], "owner": group["owner"], "member_count": group["members"].size(),
		"is_member": viewer in group["members"], "is_owner": group["owner"] == viewer, "invited": viewer in group["invited"],
	}


## The group with this id, or an empty dictionary.
func _find(id: String) -> Dictionary:
	for group in _state["items"]:
		if group["id"] == id:
			return group
	return {}


## How many groups the viewer is in ("members") or owns ("owner").
func _count(viewer: String, field: String) -> int:
	var total := 0
	for group in _state["items"]:
		if (field == "owner" and group["owner"] == viewer) or (field == "members" and viewer in group["members"]):
			total += 1
	return total


## A saved group with every field the right type, or {} when it is too damaged to use.
func _repaired(saved) -> Dictionary:
	if typeof(saved) != TYPE_DICTIONARY:
		return {}
	for key in ["id", "name", "description", "owner", "visibility"]:
		if typeof(saved.get(key)) != TYPE_STRING:
			return {}
	if saved["visibility"] not in VISIBILITIES:
		return {}
	var group := {"id": saved["id"], "name": saved["name"], "description": saved["description"], "owner": saved["owner"],
		"visibility": saved["visibility"], "created_at": float(saved.get("created_at", 0))}
	for key in ["members", "invited", "removed"]:
		group[key] = []
		for name in saved.get(key, []) if typeof(saved.get(key)) == TYPE_ARRAY else []:
			if typeof(name) == TYPE_STRING and name not in group[key]:
				group[key].append(name)
	if group["owner"] not in group["members"]:
		group["members"].append(group["owner"])
	return group


## Trimmed text of at most `limit` characters, or "" when the value is not clean text.
func _text(value, limit: int) -> String:
	if _bad_text(value):
		return ""
	return str(value).strip_edges().left(limit)


## True when the value is not text or holds forbidden characters. Empty text is allowed.
func _bad_text(value) -> bool:
	return typeof(value) != TYPE_STRING or _forbidden_chars.search(value.strip_edges()) != null


## The decoded value of `key` in a "a=1&b=2" query string, or "" when it is absent.
func _query_value(query: String, key: String) -> String:
	for part in query.split("&"):
		if part.begins_with(key + "="):
			return part.substr(key.length() + 1).uri_decode()
	return ""


## An error reply in the shape the router expects.
func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
