extends RefCounted
## Friend presence: who is online, away or hidden.
##
## Presence is short lived and lives only in memory, so this module keeps no
## files and needs no migrations. Removing it loses nothing but the dots.
## Only friends who have not blocked the viewer (or been blocked by them) and
## who are not invisible are ever reported.

const STATES := ["online", "away", "invisible"]
const HEARTBEATS_PER_MINUTE := 12
const POLLS_PER_MINUTE := 30

var ttl_seconds := 120
var max_tracked := 20000
var _api
var _seen: Dictionary = {}


## Reads the settings and starts with nobody tracked. Returns a message instead of true when core.api is missing.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	if _api == null:
		return "core.api is not available"
	ttl_seconds = clampi(int(context["config"].get("ttl_seconds", 120)), 10, 3600)
	max_tracked = clampi(int(context["config"].get("max_tracked", 20000)), 100, 1000000)
	_seen.clear()
	return true


## Forgets everyone. Presence is never saved.
func module_stop(_context: Dictionary) -> void:
	_seen.clear()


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
		return {"code": 400, "body": {"ok": false, "error": "State must be online, away or invisible."}}
	if _seen.size() >= max_tracked and not _seen.has(viewer):
		_prune()
		if _seen.size() >= max_tracked:
			return {"code": 503, "body": {"ok": false, "error": "Presence is busy. Try again soon."}}
	_seen[viewer] = {"state": state, "at": Time.get_ticks_msec()}
	return {"code": 200, "body": {"ok": true, "ttl_seconds": ttl_seconds}}


## The viewer's friends who are online or away right now, leaving out blocked players, invisible players and expired entries.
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
		online.append({"username": friend, "state": entry["state"]})
	return {"code": 200, "body": {"ok": true, "friends": online}}


## True when the last heartbeat is older than `ttl_seconds`.
func _expired(entry: Dictionary) -> bool:
	return Time.get_ticks_msec() - int(entry["at"]) > ttl_seconds * 1000


## Drops every expired entry.
func _prune() -> void:
	for name in _seen.keys():
		if _expired(_seen[name]):
			_seen.erase(name)
