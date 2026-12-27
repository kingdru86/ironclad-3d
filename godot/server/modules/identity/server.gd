extends RefCounted
## Player identity, a parent module: what the community's left panel shows about a player beyond
## their account — the character they last played (name, class, version, level, rebirths), its
## guild and rank, what it wears, whether they are playing right now — and who may see each part.
##
## Nothing here is entered by players. It is built only from what the game's own modules announce:
##   "world.joined" {user, key, name, class, world}   a character enters the world
##   "world.left" {user, key}                         it leaves
##   "combat.progress" {user, key, level | rebirths}  its level or rebirths
##   "guild.membership" {key, guild, name, rank}      its guild and rank ("" when none)
##   "items.worn" {key, worn: [{slot, name, rarity, color, kind}]}
## Without those modules the matching parts stay empty.
##
## Privacy (each "public", "friends" or "private", default public; only the owner sets it):
## "character", "guild", "playing" and "gear". Blocks and a hidden profile hide everything.
##
## Routes (signed in):
##   GET  /v1/identity/view[?user_id=]    the owner's identity, as this viewer may see it
##   POST /v1/identity/privacy {character?, guild?, playing?, gear?}
##   other paths go to the parts (identity_route)
## Parts (`add_part`) may implement:
##   identity_view(owner, viewer) -> Dictionary   merged into the view (titles, badges)
##   identity_route(method, path, body, context) -> Dictionary or null
## Documents: "i<user id digits>" per player, and "owners" (character key -> username).

const SERVICE := "identity.core"
const VISIBILITIES := ["public", "friends", "private"]
const PRIVACY_PARTS := ["character", "guild", "playing", "gear"]
const GAME_NAME := "Ironclad: New World"
const VIEWS_PER_MINUTE := 60
const SAVES_PER_MINUTE := 20
const MAX_WORN := 12
## A character's look (body, hair, gear on show) is kept for the showcase up to this size.
const MAX_LOOK_CHARS := 4000

var parts: Dictionary = {}
var _api
var _documents
var _events
var _id := "identity"
## Character key -> username, so events that only name the character find their owner.
var _owners: Dictionary = {}


func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	_documents = context.get("documents")
	_events = context.get("events")
	if _api == null or _documents == null:
		return "core.api and document storage are required"
	var read: Variant = _documents.read_document("owners", {})
	if not read is Dictionary or read.get("ok") != true:
		return "the identity records could not be read"
	_owners = read["data"] if read.get("data") is Dictionary else {}
	_id = str(context["id"])
	if context["services"].has_method("register") and not context["services"].register(_id, SERVICE, self):
		return "the service \"%s\" is already taken" % SERVICE
	if _events != null:
		for topic: String in ["world.joined", "world.left", "combat.progress", "guild.membership", "items.worn", "appearance.look"]:
			_events.subscribe(_id, topic, _on_event)
	return true


func module_stop(_context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(_id)


func add_part(id: String, part: Object) -> void:
	parts[id] = part


func remove_part(id: String) -> void:
	parts.erase(id)


# --- what the game announces -----------------------------------------------------

func _on_event(topic: String, payload: Dictionary) -> void:
	var key := str(payload.get("key", ""))
	if key.is_empty():
		return
	var user := str(payload.get("user", ""))
	if not user.is_empty() and _owners.get(key) != user:
		_owners[key] = user
		_documents.write_document("owners", _owners)
	user = str(_owners.get(key, ""))
	if user.is_empty() or _api.user_id_of(user).is_empty():
		return
	var data := load_identity(user)
	var character: Dictionary = data["characters"].get(key, {})
	match topic:
		"world.joined":
			for field: String in ["name", "class", "world"]:
				character[field] = str(payload.get(field, ""))
			data["last"] = key
			data["playing"] = {"key": key, "since": int(Time.get_unix_time_from_system())}
		"world.left":
			if data["playing"].get("key") == key:
				data["playing"] = {}
		"combat.progress":
			for field: String in ["level", "rebirths"]:
				if payload.get(field) is int or payload.get(field) is float:
					character[field] = maxi(int(payload[field]), 0)
		"guild.membership":
			character["guild"] = str(payload.get("name", "")) if not str(payload.get("guild", "")).is_empty() else ""
			character["rank"] = str(payload.get("rank", "")) if not character["guild"].is_empty() else ""
		"items.worn":
			var worn: Array = []
			for entry: Variant in (payload.get("worn", []) if payload.get("worn") is Array else []):
				if entry is Dictionary and worn.size() < MAX_WORN:
					worn.append({"slot": str(entry.get("slot", "")), "name": str(entry.get("name", "")),
						"rarity": str(entry.get("rarity", "")), "color": str(entry.get("color", "")), "kind": str(entry.get("kind", ""))})
			character["worn"] = worn
		"appearance.look":
			var look: Variant = payload.get("look")
			if look is Dictionary and JSON.stringify(look).length() <= MAX_LOOK_CHARS:
				character["look"] = look
	data["characters"][key] = character
	_documents.write_document(_key(user), data)


# --- routes ------------------------------------------------------------------------

func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var query := endpoint.get_slice("?", 1) if endpoint.contains("?") else ""
	var viewer: String = context["viewer"]
	if method == "GET" and path == "/v1/identity/view":
		return _view(viewer, query, context)
	if method == "POST" and path == "/v1/identity/privacy":
		return _set_privacy(viewer, body, context)
	for part: Object in parts.values():
		if part.has_method("identity_route"):
			var reply: Variant = part.call("identity_route", method, path, body, context)
			if reply is Dictionary:
				return reply
	return _fail(404, "Not found.")


## One player's identity as `viewer` may see it. Hidden parts are simply absent, and a player
## the viewer may not see at all answers like an unknown one.
func _view(viewer: String, query: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("identity-view:" + viewer, VIEWS_PER_MINUTE, 60):
		return _fail(429, "You are refreshing too fast.")
	var lookup := _query_value(query, "user_id")
	var owner: String = viewer if lookup.is_empty() else _api.resolve_user(lookup)
	if owner.is_empty() or (owner != viewer and (_api.is_blocked(viewer, owner) or not _api.can_view_profile(owner, viewer))):
		return _fail(404, "No such player.")
	var data := load_identity(owner)
	var friends: bool = owner == viewer or viewer in context.get("friends", []) or _api.are_friends(owner, viewer)
	var may := func(part: String) -> bool:
		var setting: String = data["privacy"].get(part, "public")
		return owner == viewer or setting == "public" or (setting == "friends" and friends)
	var shown := {"ok": true, "owner": _api.card_of(owner)}
	var character: Dictionary = data["characters"].get(data["last"], {})
	if not character.is_empty() and may.call("character"):
		shown["character"] = {"name": character.get("name", ""), "class": character.get("class", ""), "world": character.get("world", "Eternal"),
			"level": int(character.get("level", 1)), "rebirths": int(character.get("rebirths", 0))}
	if not str(character.get("guild", "")).is_empty() and may.call("guild"):
		shown["guild"] = {"name": character["guild"], "rank": character.get("rank", "member")}
	if not character.is_empty() and may.call("gear"):
		shown["worn"] = character.get("worn", [])
		shown["look"] = character.get("look", {})
	if not data["playing"].is_empty() and may.call("playing"):
		var playing: Dictionary = data["characters"].get(data["playing"]["key"], {})
		shown["playing"] = {"game": GAME_NAME, "character": playing.get("name", ""), "since": int(data["playing"]["since"])}
	for part: Object in parts.values():
		if part.has_method("identity_view"):
			var extra: Variant = part.call("identity_view", owner, viewer)
			if extra is Dictionary:
				shown.merge(extra)
	if owner == viewer:
		shown["privacy"] = data["privacy"].duplicate()
	return {"code": 200, "body": shown}


## For other modules (presence): may a viewer see what `owner` is playing? `friend` says whether
## the viewer is their friend.
func playing_visible(owner: String, friend: bool) -> bool:
	var setting: String = str(load_identity(owner)["privacy"].get("playing", "public"))
	return setting == "public" or (setting == "friends" and friend)


func _set_privacy(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("identity-save:" + viewer, SAVES_PER_MINUTE, 60):
		return _fail(429, "You are saving too fast.")
	var data := load_identity(viewer)
	for part: String in PRIVACY_PARTS:
		if body.has(part):
			if not body[part] is String or body[part] not in VISIBILITIES:
				return _fail(400, "Each setting must be public, friends or private.")
			data["privacy"][part] = body[part]
	if not _documents.write_document(_key(viewer), data):
		return _fail(503, "Your privacy settings could not be saved.")
	return {"code": 200, "body": {"ok": true, "privacy": data["privacy"]}}


# --- storage -----------------------------------------------------------------------

## A player's identity record; a fresh one when there is none or it is damaged.
func load_identity(user: String) -> Dictionary:
	var fresh := {"v": 1, "privacy": {}, "last": "", "playing": {}, "characters": {}}
	var read: Variant = _documents.read_document(_key(user), fresh)
	var data: Variant = read.get("data") if read is Dictionary and read.get("ok") == true else null
	if not data is Dictionary or not data.get("characters") is Dictionary or not data.get("privacy") is Dictionary \
			or not data.get("playing") is Dictionary or not data.get("last") is String:
		return fresh
	return data


## The document of a player: "i" and the digits of their User ID.
func _key(user: String) -> String:
	return "i" + _api.user_id_of(user).replace("-", "")


func _query_value(query: String, key: String) -> String:
	for part in query.split("&"):
		if part.begins_with(key + "="):
			return part.substr(key.length() + 1).uri_decode()
	return ""


func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
