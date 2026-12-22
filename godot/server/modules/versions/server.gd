extends RefCounted
## Game versions, a parent module: the rules that make Seasonal and Blitz characters play
## differently from Eternal ones. Each version other than Eternal is a part (versions-seasonal,
## versions-blitz) that hands its rules to the parent with add_version:
##   {"xp_rate": 1.0, "drop_rate": 1.0, "days": 90, "label": "Season"}
## For every such version the parent runs rounds: round 1 starts when the part first plugs in and
## each lasts `days`. When a round ends, every character of that version moves to Eternal with its
## level, gear and gold (the core's move_characters), its players are told and signed out of the
## world so they come back as Eternal, the event "versions.round_ended" {version, number, moved}
## goes out (guilds and the map listen), and the next round starts.
##
## Services:
##   "game.rates"    xp_rate(peer_id), drop_rate(peer_id): multipliers for the version the peer
##                   plays; 1.0 for Eternal or when the version has no part. Combat progression and
##                   loot use it when it is there.
##   "game.versions" add_version, remove_version, round_of(version), end_round(version).
## Channel "versions":
##   client: {"op":"join"}
##   server: {"op":"round","version","label","number","seconds_left","xp_rate","drop_rate"}
##           ({"op":"round","version":"Eternal"} for Eternal characters)
## Rounds are one document ("rounds"), so removing the module leaves characters as they are.

const CHANNEL := "versions"
const RATES_SERVICE := "game.rates"
const SERVICE := "game.versions"
const SAVE_KEY := "rounds"
const ETERNAL := "Eternal"
const CHECK_SECONDS := 30.0
const MAX_RATE := 10.0
const MAX_DAYS := 365.0

## version -> {"xp_rate", "drop_rate", "days", "label"} from the parts.
var rules: Dictionary = {}
## version -> {"number", "started", "ends"} (unix seconds).
var rounds: Dictionary = {}
## Peer id -> version, for players on the channel.
var players: Dictionary = {}
## Seconds until the next look at the clock.
var _check_in := 0.0
## Set by tests to move the clock.
var now_override := -1
var _api
var _realtime
var _world
var _documents
var _events


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_api = services.get_service("core.api")
	_realtime = services.get_service("core.realtime")
	_world = services.get_service("world.players")
	if _api == null or _realtime == null or _world == null:
		return "core.api, core.realtime and world.players are required"
	_documents = context.get("documents")
	_events = context.get("events")
	if not _load():
		return "the rounds could not be read"
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"versions\" is already taken"
	for name: String in [SERVICE, RATES_SERVICE]:
		if services.has_method("register") and not services.register(context["id"], name, self):
			_realtime.unregister_channel(CHANNEL)
			return "the service \"%s\" is already taken" % name
	return true


func module_stop(_context: Dictionary) -> void:
	players.clear()
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)


# --- versions -----------------------------------------------------------------

## A part hands over its version's rules. The first time a version plugs in, its round 1 starts.
## False when the name is Eternal or empty.
func add_version(version: String, rule: Dictionary) -> bool:
	if version.is_empty() or version == ETERNAL:
		return false
	rules[version] = {
		"xp_rate": clampf(_number(rule.get("xp_rate"), 1.0), 0.0, MAX_RATE),
		"drop_rate": clampf(_number(rule.get("drop_rate"), 1.0), 0.0, MAX_RATE),
		"days": clampf(_number(rule.get("days"), 90.0), 0.01, MAX_DAYS),
		"label": str(rule.get("label", "Round")).left(16),
	}
	if not rounds.has(version):
		_start_round(version, 1)
	return true


func remove_version(version: String) -> void:
	rules.erase(version)


func xp_rate(peer_id: int) -> float:
	return float(rules.get(_world.world_of(peer_id), {}).get("xp_rate", 1.0))


func drop_rate(peer_id: int) -> float:
	return float(rules.get(_world.world_of(peer_id), {}).get("drop_rate", 1.0))


## {"number", "seconds_left"} for a version with a running round, else {}.
func round_of(version: String) -> Dictionary:
	if not rules.has(version) or not rounds.has(version):
		return {}
	return {"number": int(rounds[version]["number"]), "seconds_left": maxi(int(rounds[version]["ends"]) - now(), 0)}


## Ends the running round of `version` now: its characters move to Eternal and the next round
## starts. Returns how many characters moved, or -1 when the version has no round or its characters
## could not be moved (then the round goes on and the next check tries again).
func end_round(version: String) -> int:
	if not rules.has(version) or not rounds.has(version):
		return -1
	var number := int(rounds[version]["number"])
	var result: Variant = _api.move_characters(version, ETERNAL)
	if not result is Array:
		return -1
	var moved: Array = result
	var label: String = rules[version]["label"]
	var told: Dictionary = {}
	for entry: Dictionary in moved:
		if not told.has(entry["user"]) and _events != null:
			told[entry["user"]] = true
			_events.publish("notify.send", {"to": entry["user"], "kind": "system",
				"text": "%s %d of %s has ended. Your %s characters now play Eternal, with everything they earned." % [label, number, version, version]})
	for peer_id: int in players.keys():
		if players[peer_id] == version:
			_realtime.disconnect_peer(peer_id, "%s %d has ended. Your character now plays Eternal; sign in again to continue." % [label, number])
	if _events != null:
		_events.publish("versions.round_ended", {"version": version, "number": number, "moved": moved.size()})
	_start_round(version, number + 1)
	return moved.size()


func now() -> int:
	return now_override if now_override >= 0 else int(Time.get_unix_time_from_system())


# --- the channel --------------------------------------------------------------

func realtime_join(peer_id: int, _user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join the versions channel first."
	if not _world.in_world(peer_id):
		return "Join the world first."
	players[peer_id] = _world.world_of(peer_id)
	_realtime.send(peer_id, CHANNEL, view(players[peer_id]))
	return true


func realtime_message(_peer_id: int, _user: String, _message: Dictionary) -> void:
	pass


func realtime_tick(delta: float) -> void:
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in = CHECK_SECONDS
	for version: String in rules.keys():
		if rounds.has(version) and now() >= int(rounds[version]["ends"]):
			end_round(version)


func realtime_leave(peer_id: int, _user: String) -> void:
	players.erase(peer_id)


## What a player of `version` is told about its round.
func view(version: String) -> Dictionary:
	var running := round_of(version)
	if running.is_empty():
		return {"op": "round", "version": ETERNAL if not rules.has(version) else version}
	var rule: Dictionary = rules[version]
	return {"op": "round", "version": version, "label": rule["label"], "number": running["number"],
		"seconds_left": running["seconds_left"], "xp_rate": rule["xp_rate"], "drop_rate": rule["drop_rate"]}


# --- rounds and saving --------------------------------------------------------

func _start_round(version: String, number: int) -> void:
	var start := now()
	rounds[version] = {"number": number, "started": start, "ends": start + int(rules[version]["days"] * 86400.0)}
	_save()
	for peer_id: int in players:
		if players[peer_id] == version:
			_realtime.send(peer_id, CHANNEL, view(version))


## Loads the rounds. False when the saved copy exists but cannot be read (so nothing overwrites it).
func _load() -> bool:
	if _documents == null:
		return true
	var read: Variant = _documents.read_document(SAVE_KEY, {})
	if not read is Dictionary or read.get("ok") != true:
		return false
	var saved: Variant = read.get("data", {})
	for version: Variant in (saved if saved is Dictionary else {}):
		var entry: Variant = saved[version]
		if entry is Dictionary and _whole(entry.get("number")) and _whole(entry.get("started")) and _whole(entry.get("ends")):
			rounds[str(version)] = {"number": maxi(int(entry["number"]), 1), "started": int(entry["started"]), "ends": int(entry["ends"])}
	return true


func _save() -> bool:
	return _documents == null or _documents.write_document(SAVE_KEY, rounds) == true


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if value is int or value is float else fallback


static func _whole(value: Variant) -> bool:
	return value is int or value is float
