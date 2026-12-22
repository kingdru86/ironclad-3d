extends RefCounted
## Achievements, a part of identity: badges a player earns from real game milestones, and the
## title they choose to wear. Earned only from "activity.milestone" events that the game's own
## modules publish ({user, milestone, value}); no route can award one.
##
## ACHIEVEMENTS lists each one: id, badge name, the milestone and least value that earns it, and
## the title it unlocks ("" for a badge without a title). One player's record is a document
## "a<user id digits>": {"earned": {id: unix time}, "title": id or ""}.
##
## Routes (through identity): POST /v1/identity/title {title: achievement id, or "" for none};
## GET /v1/identity/featured: friends' badges earned in the last FEATURED_DAYS days, newest first.
## View (merged into identity's): {"title": "the Initiate", "badges": [{id, name, earned}]}.

const ACHIEVEMENTS := [
	["level_10", "Level 10", "level", 10, "the Initiate"],
	["level_50", "Level 50", "level", 50, "the Veteran"],
	["level_100", "Level 100", "level", 100, "the Champion"],
	["level_140", "Level 140", "level", 140, "the Ironclad"],
	["rebirth_1", "Reborn", "rebirth", 1, "the Reborn"],
	["rebirth_3", "Thrice Reborn", "rebirth", 3, "the Thrice Reborn"],
	["guild_founded", "Guild Founder", "guild_founded", 1, "Founder"],
	["guild_joined", "Guild Member", "guild_joined", 1, ""],
	["legendary_find", "Legendary Find", "rare_item", 3, ""],
	["mythic_find", "Mythic Find", "rare_item", 4, "the Fortunate"],
]
const SAVES_PER_MINUTE := 20
const FEATURED_DAYS := 14
const FEATURED_LIMIT := 8

var _identity
var _api
var _documents
var _events
var _id := "identity-achievements"


func module_start(context: Dictionary) -> Variant:
	_identity = context["services"].get_service("identity.core")
	_api = context["services"].get_service("core.api")
	_documents = context.get("documents")
	_events = context.get("events")
	if _identity == null or _api == null or _documents == null:
		return "identity, core.api and document storage are required"
	_id = str(context["id"])
	_identity.call("add_part", _id, self)
	if _events != null:
		_events.subscribe(_id, "activity.milestone", _on_milestone)
	return true


func module_stop(_context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(_id)
	if _identity != null:
		_identity.call("remove_part", _id)


## Awards every achievement the milestone reaches that the player does not have yet.
func _on_milestone(_topic: String, payload: Dictionary) -> void:
	var user := str(payload.get("user", ""))
	var value: Variant = payload.get("value")
	if user.is_empty() or _api.user_id_of(user).is_empty() or not (value is int or value is float):
		return
	var record := load_record(user)
	var added := false
	for row: Array in ACHIEVEMENTS:
		if row[2] == str(payload.get("milestone", "")) and int(value) >= int(row[3]) and not record["earned"].has(row[0]):
			record["earned"][row[0]] = int(Time.get_unix_time_from_system())
			added = true
	if added:
		_documents.write_document(_key(user), record)


func identity_view(owner: String, _viewer: String) -> Dictionary:
	var record := load_record(owner)
	var badges: Array = []
	for row: Array in ACHIEVEMENTS:
		if record["earned"].has(row[0]):
			badges.append({"id": row[0], "name": row[1], "title": row[4], "earned": int(record["earned"][row[0]])})
	return {"title": title_of(record["title"]) if record["earned"].has(record["title"]) else "", "badges": badges}


func identity_route(method: String, path: String, body: Dictionary, context: Dictionary) -> Variant:
	if method == "GET" and path == "/v1/identity/featured":
		return _featured(context)
	if method != "POST" or path != "/v1/identity/title":
		return null
	var viewer: String = context["viewer"]
	if not context["rate"].call("identity-title:" + viewer, SAVES_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "You are saving too fast."}}
	var wanted: Variant = body.get("title", "")
	var record := load_record(viewer)
	if not wanted is String or (wanted != "" and (not record["earned"].has(wanted) or title_of(wanted).is_empty())):
		return {"code": 400, "body": {"ok": false, "error": "Choose a title you have earned."}}
	record["title"] = wanted
	if not _documents.write_document(_key(viewer), record):
		return {"code": 503, "body": {"ok": false, "error": "Your title could not be saved."}}
	return {"code": 200, "body": {"ok": true, "title": title_of(wanted)}}


## Friends' recent badges for the community's FEATURED panel (only friends whose profile the
## viewer may see, and not blocked either way).
func _featured(context: Dictionary) -> Dictionary:
	var viewer: String = context["viewer"]
	if not context["rate"].call("identity-featured:" + viewer, SAVES_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "You are refreshing too fast."}}
	var since := Time.get_unix_time_from_system() - FEATURED_DAYS * 86400
	var rows: Array = []
	for friend: Variant in context.get("friends", []):
		var user := str(friend)
		if _api.is_blocked(viewer, user) or not _api.can_view_profile(user, viewer):
			continue
		var record := load_record(user)
		for row: Array in ACHIEVEMENTS:
			var earned: Variant = record["earned"].get(row[0])
			if (earned is int or earned is float) and float(earned) >= since:
				rows.append({"username": user, "id": row[0], "name": row[1], "title": row[4], "earned": int(earned)})
	rows.sort_custom(func(a, b): return a["earned"] > b["earned"])
	return {"code": 200, "body": {"ok": true, "featured": rows.slice(0, FEATURED_LIMIT)}}


## The title an achievement unlocks, or "".
static func title_of(id: String) -> String:
	for row: Array in ACHIEVEMENTS:
		if row[0] == id:
			return row[4]
	return ""


func load_record(user: String) -> Dictionary:
	var fresh := {"earned": {}, "title": ""}
	var read: Variant = _documents.read_document(_key(user), fresh)
	var data: Variant = read.get("data") if read is Dictionary and read.get("ok") == true else null
	if not data is Dictionary or not data.get("earned") is Dictionary or not data.get("title") is String:
		return fresh
	return data


func _key(user: String) -> String:
	return "a" + _api.user_id_of(user).replace("-", "")
