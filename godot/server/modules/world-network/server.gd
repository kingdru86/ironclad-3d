extends RefCounted
## World network: puts signed-in players into one shared world and keeps them in step.
##
## Runs on the core realtime channel ("core.realtime", channel "world"). The server is
## the authority on where every player is:
##   - a client reports where it moved; the report is accepted only when it is within the
##     world bounds and no faster than the configured run speed (plus a small tolerance)
##     allows since the last accepted report; otherwise the client is sent back
##     ("correct") to the last accepted position, which it must adopt;
##   - several times a second each player receives the positions of the players near it;
##   - each character's last accepted position is saved every `save_seconds` and on
##     leaving, and is where the character appears next time.
## One account has at most one character in the world: joining again replaces the older
## connection. The world is shared by everyone signed in; blocking between accounts hides
## social content, not avatars, so it does not apply here.
##
## Messages on channel "world" (all JSON objects; positions are [x, y, z] in metres):
##   client: {"op":"join","character":"<name>"}   first message; the character must be the account's
##           {"op":"move","p":[x,y,z],"y":<yaw radians>}
##           {"op":"respawn"}                     back to the spawn point (at most every RESPAWN_SECONDS)
##           {"op":"leave"}
##   server: {"op":"welcome","id":<your id>,"p":[...],"y":<yaw>,"players":[{"id","name","class"}]}
##           {"op":"add","id","name","class"} / {"op":"remove","id"}
##           {"op":"snap","players":[{"id","p","y"}]}   unreliable, nearest first
##           {"op":"correct","p":[...]}                  adopt this position
## HTTP: GET /v1/world/endpoint -> {"available", "port", "secure", "protocol"} so the client
## knows where to connect.
## Service "world.players" (this module): other server modules, such as combat, read where
## players are and send them home through `in_world`, `position_of`, `class_of`, `name_of`,
## `key_of`, `world_of`, `peer_named`, `spawn_point` and `send_home`.
## Events: "world.joined" {user, key, name, class, world} when a character enters the world and
## "world.left" {user, key} when it leaves. Peer ids are the realtime peer ids, the same on
## every channel.

const CHANNEL := "world"
const RESPAWN_SECONDS := 5.0
## The least time between two corrections sent to one player, so a broken client is not flooded.
const CORRECTION_SECONDS := 0.25
const MAX_SNAPSHOT_PLAYERS := 64
const ENDPOINT_REQUESTS_PER_MINUTE := 30

var _api
var _realtime
var _documents
var _events
## Settings, read from the manifest defaults or MODULE_CONFIG in module_start.
var spawn := Vector3(0.0, 0.1, 4.0)
var half_extent := 1750.0
var max_speed := 7.0
var speed_tolerance := 1.3
var slack_m := 1.5
var max_rise_speed := 10.0
var max_fall_speed := 45.0
var interest_radius := 200.0
var snapshot_seconds := 0.1
var save_seconds := 30.0
var max_players := 200

## peer id -> {"user", "name", "class", "key", "world", "p": Vector3, "yaw", "moved_ms", "corrected_ms",
##             "respawned_ms", "dirty", "saved_ms"}
var _players: Dictionary = {}
## account -> peer id, so an account is in the world once.
var _peer_of_user: Dictionary = {}
var _since_snapshot := 0.0


## Reads the settings and claims the "world" channel. Returns a reason instead of true
## when the core services it needs are missing.
func module_start(context: Dictionary) -> Variant:
	_api = context["services"].get_service("core.api")
	_realtime = context["services"].get_service("core.realtime")
	_documents = context.get("documents")
	_events = context.get("events")
	if _api == null or _realtime == null:
		return "core.api and core.realtime are required"
	if _documents == null:
		return "document storage is not available"
	var config: Dictionary = context["config"]
	var spawn_values: Variant = config.get("spawn", [0.0, 0.1, 4.0])
	spawn = _vector(spawn_values) if _vector(spawn_values) != null else Vector3(0.0, 0.1, 4.0)
	half_extent = clampf(float(config.get("half_extent", 1750.0)), 10.0, 100000.0)
	max_speed = clampf(float(config.get("max_speed", 7.0)), 0.5, 100.0)
	speed_tolerance = clampf(float(config.get("speed_tolerance", 1.3)), 1.0, 3.0)
	slack_m = clampf(float(config.get("slack_m", 1.5)), 0.0, 10.0)
	max_rise_speed = clampf(float(config.get("max_rise_speed", 10.0)), 1.0, 100.0)
	max_fall_speed = clampf(float(config.get("max_fall_speed", 45.0)), 1.0, 200.0)
	interest_radius = clampf(float(config.get("interest_radius", 200.0)), 10.0, 5000.0)
	snapshot_seconds = 1.0 / clampf(float(config.get("snapshot_hz", 10.0)), 1.0, 30.0)
	save_seconds = clampf(float(config.get("save_seconds", 30.0)), 5.0, 3600.0)
	max_players = clampi(int(config.get("max_players", 200)), 1, 4000)
	_players.clear()
	_peer_of_user.clear()
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"world\" is already taken"
	if not context["services"].register(context["id"], "world.players", self):
		_realtime.unregister_channel(CHANNEL)
		return "the service \"world.players\" is already taken"
	return true


## Releases the channel. Every player gets realtime_leave first, which saves them.
func module_stop(_context: Dictionary) -> void:
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)
	_players.clear()
	_peer_of_user.clear()


## GET /v1/world/endpoint: where and how to connect. Anything else is 404.
func handle(method: String, endpoint: String, _body: Dictionary, context: Dictionary) -> Dictionary:
	if endpoint.get_slice("?", 0) != "/v1/world/endpoint" or method != "GET":
		return {"code": 404, "body": {"ok": false, "error": "Not found."}}
	if not context["rate"].call("endpoint:" + str(context["viewer"]), ENDPOINT_REQUESTS_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "Too many requests."}}
	var port: int = _realtime.port()
	return {"code": 200, "body": {"ok": true, "available": port > 0, "port": port, "secure": _realtime.is_secure(),
		"protocol": _realtime.PROTOCOL}}


## A peer asks to enter the world with one of its account's characters.
func realtime_join(peer_id: int, user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join the world first."
	var wanted = message.get("character", "")
	if typeof(wanted) != TYPE_STRING:
		return "Choose a character."
	var character := {}
	for candidate in _api.characters_of(user):
		if candidate["name"] == wanted:
			character = candidate
			break
	if character.is_empty():
		return "That character is not on your account."
	if _peer_of_user.has(user):
		# The newest connection wins, so a crashed client can always get back in.
		_realtime.disconnect_peer(int(_peer_of_user[user]), "You entered the world somewhere else.")
	if _players.size() >= max_players:
		return "The world is full. Try again soon."
	# Characters with an id key on it, so a new character reusing a deleted one's name starts fresh;
	# older characters keep their name-based key and their saves.
	var who: String = str(character["name"]) + ("#" + str(character["id"]) if not str(character.get("id", "")).is_empty() else "")
	var key: String = "p_" + (str(_api.user_id_of(user)) + ":" + who).sha256_text().substr(0, 32)
	var saved: Dictionary = _documents.read_document(key, {})
	if not saved.get("ok", false):
		return "Your saved location could not be read. Try again soon."
	var place: Variant = _vector(saved["data"].get("p", null))
	var position: Vector3 = place if place != null and _inside(place) else spawn
	var now := Time.get_ticks_msec()
	var state := {"user": user, "name": character["name"], "class": character["class"], "key": key, "p": position,
		"world": str(character.get("world", "Eternal")),
		"yaw": _number(saved["data"].get("y", 0.0), 0.0), "moved_ms": now, "corrected_ms": 0, "respawned_ms": -100000,
		"dirty": false, "saved_ms": now}
	var roster: Array = []
	for other_id in _players:
		roster.append(_card(other_id))
		_realtime.send(other_id, CHANNEL, {"op": "add", "id": peer_id, "name": state["name"], "class": state["class"]})
	_players[peer_id] = state
	_peer_of_user[user] = peer_id
	_realtime.send(peer_id, CHANNEL, {"op": "welcome", "id": peer_id, "p": _array(position), "y": state["yaw"], "players": roster})
	if _events != null:
		_events.publish("world.joined", {"user": user, "key": key, "name": state["name"], "class": state["class"], "world": state["world"]})
	return true


func realtime_message(peer_id: int, _user: String, message: Dictionary) -> void:
	var state: Dictionary = _players.get(peer_id, {})
	if state.is_empty():
		return
	match message.get("op", ""):
		"move":
			_move(peer_id, state, message)
		"respawn":
			var now := Time.get_ticks_msec()
			if now - int(state["respawned_ms"]) >= RESPAWN_SECONDS * 1000.0:
				state["respawned_ms"] = now
				_place(peer_id, state, spawn)


## Saves the player and tells everyone else it is gone.
func realtime_leave(peer_id: int, user: String) -> void:
	var state: Dictionary = _players.get(peer_id, {})
	if state.is_empty():
		return
	_save(state)
	_players.erase(peer_id)
	if _events != null:
		_events.publish("world.left", {"user": user, "key": state["key"]})
	if int(_peer_of_user.get(user, -1)) == peer_id:
		_peer_of_user.erase(user)
	for other_id in _players:
		_realtime.send(other_id, CHANNEL, {"op": "remove", "id": peer_id})


## Sends snapshots at the configured rate and saves players who moved.
func realtime_tick(delta: float) -> void:
	_since_snapshot += delta
	if _since_snapshot >= snapshot_seconds:
		_since_snapshot = 0.0
		for peer_id in _players:
			_realtime.send(peer_id, CHANNEL, {"op": "snap", "players": _nearby(peer_id)}, false)
	var now := Time.get_ticks_msec()
	for state in _players.values():
		if state["dirty"] and now - int(state["saved_ms"]) >= save_seconds * 1000.0:
			_save(state)


## Accepts a reported position only when it is inside the world and reachable since the
## last accepted one; otherwise sends the player back there.
func _move(peer_id: int, state: Dictionary, message: Dictionary) -> void:
	var target: Variant = _vector(message.get("p", null))
	if target == null:
		return
	var now := Time.get_ticks_msec()
	# Server time, never the client's: a client cannot claim it waited longer than it did.
	var seconds := clampf((now - int(state["moved_ms"])) / 1000.0, 0.0, 1.0)
	var from: Vector3 = state["p"]
	var across := Vector2(target.x - from.x, target.z - from.z).length()
	var rise: float = target.y - from.y
	var reachable: bool = across <= max_speed * speed_tolerance * seconds + slack_m \
		and rise <= max_rise_speed * seconds + slack_m and -rise <= max_fall_speed * seconds + slack_m
	if not reachable or not _inside(target):
		if now - int(state["corrected_ms"]) >= CORRECTION_SECONDS * 1000.0:
			state["corrected_ms"] = now
			_realtime.send(peer_id, CHANNEL, {"op": "correct", "p": _array(from)})
		return
	state["p"] = target
	state["yaw"] = wrapf(_number(message.get("y", state["yaw"]), state["yaw"]), -PI, PI)
	state["moved_ms"] = now
	state["dirty"] = true


## Moves a player on the server's own authority and tells its client.
func _place(peer_id: int, state: Dictionary, position: Vector3) -> void:
	state["p"] = position
	state["moved_ms"] = Time.get_ticks_msec()
	state["dirty"] = true
	_realtime.send(peer_id, CHANNEL, {"op": "correct", "p": _array(position)})


# --- service "world.players" ---------------------------------------------------

## True while `peer_id` has joined the world.
func in_world(peer_id: int) -> bool:
	return _players.has(peer_id)


## The last accepted position of `peer_id`, or null when it is not in the world.
func position_of(peer_id: int) -> Variant:
	return _players[peer_id]["p"] if _players.has(peer_id) else null


## The class of the character `peer_id` plays, or "" when it is not in the world.
func class_of(peer_id: int) -> String:
	return str(_players[peer_id]["class"]) if _players.has(peer_id) else ""


## The name of the character `peer_id` plays, or "" when it is not in the world.
## A stable key for the character `peer_id` plays (the same every session), usable as a
## module document key; "" when it is not in the world.
func key_of(peer_id: int) -> String:
	return str(_players[peer_id]["key"]) if _players.has(peer_id) else ""


## The account a player in the world signed in with, or "".
func user_of(peer_id: int) -> String:
	return str(_players[peer_id]["user"]) if _players.has(peer_id) else ""


## The game version (Eternal, Seasonal or Blitz) of the character `peer_id` plays, or "".
func world_of(peer_id: int) -> String:
	return str(_players[peer_id].get("world", "Eternal")) if _players.has(peer_id) else ""


## The peer playing the character called `name` (any letter case), or -1 when nobody is.
func peer_named(name: String) -> int:
	var wanted := name.strip_edges().to_lower()
	for peer_id: int in _players:
		if str(_players[peer_id]["name"]).to_lower() == wanted:
			return peer_id
	return -1


func name_of(peer_id: int) -> String:
	return str(_players[peer_id]["name"]) if _players.has(peer_id) else ""


## How many characters are in the world, in all and per game version, and the most allowed.
func population() -> Dictionary:
	var worlds := {}
	for state: Dictionary in _players.values():
		var world := str(state.get("world", "Eternal"))
		worlds[world] = int(worlds.get(world, 0)) + 1
	return {"total": _players.size(), "worlds": worlds, "max": max_players}


## Where characters appear when they have no saved place.
func spawn_point() -> Vector3:
	return spawn


## Moves `peer_id` to the spawn point on the server's authority. False when it is not in the world.
func send_home(peer_id: int) -> bool:
	if not _players.has(peer_id):
		return false
	_place(peer_id, _players[peer_id], spawn)
	return true


## The players within interest_radius of `peer_id`, nearest first, at most MAX_SNAPSHOT_PLAYERS.
func _nearby(peer_id: int) -> Array:
	var here: Vector3 = _players[peer_id]["p"]
	var found: Array = []
	for other_id in _players:
		if other_id == peer_id:
			continue
		var there: Vector3 = _players[other_id]["p"]
		var distance := here.distance_to(there)
		if distance <= interest_radius:
			found.append([distance, other_id])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var result: Array = []
	for entry in found.slice(0, MAX_SNAPSHOT_PLAYERS):
		var other: Dictionary = _players[entry[1]]
		result.append({"id": entry[1], "p": _array(other["p"]), "y": snappedf(other["yaw"], 0.01)})
	return result


func _card(peer_id: int) -> Dictionary:
	var state: Dictionary = _players[peer_id]
	return {"id": peer_id, "name": state["name"], "class": state["class"]}


func _save(state: Dictionary) -> void:
	if not state["dirty"]:
		return
	if _documents.write_document(state["key"], {"p": _array(state["p"]), "y": state["yaw"]}):
		state["dirty"] = false
	state["saved_ms"] = Time.get_ticks_msec()


func _inside(position: Vector3) -> bool:
	return absf(position.x) <= half_extent and absf(position.z) <= half_extent and position.y >= -50.0 and position.y <= 1000.0


## [x, y, z] of finite numbers as a Vector3, or null.
static func _vector(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or value.size() != 3:
		return null
	for item in value:
		if typeof(item) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(item)):
			return null
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


static func _number(value: Variant, fallback: float) -> float:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
		return fallback
	return float(value)


static func _array(position: Vector3) -> Array:
	return [snappedf(position.x, 0.01), snappedf(position.y, 0.01), snappedf(position.z, 0.01)]
