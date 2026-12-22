extends RefCounted
## Friend presence: who is online, away, busy or hidden, and who is in the game world.
##
## Presence is short lived and lives only in memory, so this module keeps no
## files and needs no migrations. Removing it loses nothing but the dots.
## Only friends who have not blocked the viewer (or been blocked by them) and
## who are not invisible are ever reported. A friend in the world is reported
## with "playing" {character, world} unless their identity privacy hides what
## they are playing (then just "in_game").

const STATES := ["online", "away", "busy", "invisible"]
const HEARTBEATS_PER_MINUTE := 12
const POLLS_PER_MINUTE := 30

var ttl_seconds := 120
var max_tracked := 20000
var _api
var _services
var _events
var _owner := "presence"
var _seen: Dictionary = {}
## Username -> {character, world} while one of their characters is in the world.
var _in_world: Dictionary = {}


## Reads the settings and starts with nobody tracked. Returns a message instead of true when core.api is missing.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	_services = context["services"]
	ttl_seconds = clampi(int(context["config"].get("ttl_seconds", 120)), 10, 3600)
	max_tracked = clampi(int(context["config"].get("max_tracked", 20000)), 100, 1000000)
	_seen.clear()
	_in_world.clear()
	_events = context.get("events")
	_owner = str(context.get("id", "presence"))
	if _events != null:
		_events.subscribe(_owner, "world.joined", _on_joined)
		_events.subscribe(_owner, "world.left", _on_left)
	return true


## Forgets everyone. Presence is never saved.
func module_stop(_context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(_owner)
	_seen.clear()
	_in_world.clear()


func _on_joined(_topic: String, payload: Dictionary) -> void:
	var user := str(payload.get("user", ""))
	if not user.is_empty():
		_in_world[user] = {"character": str(payload.get("name", "")).left(32), "world": str(payload.get("world", "")).left(32)}


func _on_left(_topic: String, payload: Dictionary) -> void:
	_in_world.erase(str(payload.get("user", "")))


## Routes POST /v1/presence/heartbeat and GET /v1/presence/friends. Anything else is 404.
func handle(method: String, endpoint: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var path := endpoint.get_slice("?", 0)
	var viewer: String = context["viewer"]
	if path == "/v1/presence/heartbeat" and method == "POST":
		return _heartbeat(viewer, body, context)
	if path == "/v1/presence/friends" and method == "GET":
		return _friends(viewer, context)
	return {"code": 404, "body": {"ok": false, "error": "Not found."}}


## Records the viewer's state ("online", "away" or "invisible") and the time. Invisible players are tracked but never reported.
func _heartbeat(viewer: String, body: Dictionary, context: Dictionary) -> Dictionary:
	if not context["rate"].call("heartbeat:" + viewer, HEARTBEATS_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "Too many heartbeats."}}
	var state = body.get("state", "online")
	if typeof(state) != TYPE_STRING or state not in STATES:
		return {"code": 400, "body": {"ok": false, "error": "State must be online, away, busy or invisible."}}
	if _seen.size() >= max_tracked and not _seen.has(viewer):
		_prune()
		if _seen.size() >= max_tracked:
			return {"code": 503, "body": {"ok": false, "error": "Presence is busy. Try again soon."}}
	_seen[viewer] = {"state": state, "at": Time.get_ticks_msec()}
	return {"code": 200, "body": {"ok": true, "ttl_seconds": ttl_seconds}}


## The viewer's friends who are online, away, busy or in the world right now, leaving out
## blocked players, invisible players and expired entries.
func _friends(viewer: String, context: Dictionary) -> Dictionary:
	if not context["rate"].call("poll:" + viewer, POLLS_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "Too many requests."}}
	var online: Array = []
	for friend in context["friends"]:
		if _api.is_blocked(viewer, friend):
			continue
		var entry: Dictionary = _seen.get(friend, {})
		if entry.is_empty() or _expired(entry) or entry["state"] == "invisible":
			continue
		var shown := {"username": friend, "state": entry["state"]}
		if _in_world.has(friend):
			shown["in_game"] = true
			if _shows_playing(friend):
				shown["playing"] = _in_world[friend]
		online.append(shown)
	return {"code": 200, "body": {"ok": true, "friends": online}}


## What a player is playing is shown to friends unless identity privacy says "private".
func _shows_playing(owner: String) -> bool:
	var identity: Object = _services.get_service("identity.core") if _services != null else null
	return identity == null or not identity.has_method("playing_visible") or bool(identity.call("playing_visible", owner, true))


## True when the last heartbeat is older than `ttl_seconds`.
func _expired(entry: Dictionary) -> bool:
	return Time.get_ticks_msec() - int(entry["at"]) > ttl_seconds * 1000


## Drops every expired entry.
func _prune() -> void:
	for name in _seen.keys():
		if _expired(_seen[name]):
			_seen.erase(name)
