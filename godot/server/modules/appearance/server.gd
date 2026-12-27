extends RefCounted
## Appearance, a parent module: what every character looks like, kept by the server so everyone
## nearby sees the same thing. A look is a small dictionary, for example:
##   {"body": "male", "skin": "tan", "hair": "navy", "gear": {"chassis": [0, 2]}, "hold": {"main": "sword"}}
## The parent owns the body. Parts add the rest:
##   choices  things a player picks (skin, hair): add_choice(key, values, default)
##   extras   things that follow from play (worn gear, a cape): add_part(id, part), where the part
##            has look_extras(peer_id) -> Dictionary; the part calls refresh(peer_id) when it changes
## Looks never depend on the class. Remove a part and that bit of the look is simply missing.
##
## Channel "looks":
##   client: {"op":"join","look":{...}}    the look picked at creation; used only when none is saved
##           {"op":"choose","look":{...}}  changes the picked things later (config change_later)
##   server: {"op":"looks","list":[{"id","look"}]}  everyone's look, after joining
##           {"op":"look","id","look"}              one player's look, when it is new or changed
##           {"op":"gone","id"}
## Only listed values are ever accepted, so a client cannot make others load anything of its choosing.
## The picks are saved per character as "look_<character key>".

const CHANNEL := "looks"
const SERVICE := "appearance.core"
const BODIES := ["male", "female"]
const CHOOSE_MS := 500

## Choice key -> {"values": Array, "default": String}.
var choices: Dictionary = {"body": {"values": BODIES, "default": "male"}}
var parts: Dictionary = {}
## Peer id -> {"key", "picked": Dictionary, "sent": Dictionary, "chose_ms"}.
var players: Dictionary = {}
var change_later := true
var _realtime
var _world
var _documents
var _events


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_realtime = services.get_service("core.realtime")
	_world = services.get_service("world.players")
	_documents = context.get("documents")
	_events = context.get("events")
	if _realtime == null or _world == null or _documents == null:
		return "core.realtime, world.players and document storage are required"
	change_later = context.get("config", {}).get("change_later", true) == true
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"looks\" is already taken"
	if services.has_method("register") and not services.register(context["id"], SERVICE, self):
		_realtime.unregister_channel(CHANNEL)
		return "the service \"%s\" is already taken" % SERVICE
	return true


func module_stop(_context: Dictionary) -> void:
	players.clear()
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)


# --- for the parts --------------------------------------------------------------

## Adds something players pick from a fixed list. False when the list is empty or the key is taken.
func add_choice(key: String, values: Array, fallback: String) -> bool:
	if choices.has(key) or not values.has(fallback):
		return false
	choices[key] = {"values": values, "default": fallback}
	_refresh_all()
	return true


func remove_choice(key: String) -> void:
	if key != "body" and choices.erase(key):
		_refresh_all()


func add_part(id: String, part: Object) -> void:
	parts[id] = part
	_refresh_all()


func remove_part(id: String) -> void:
	if parts.erase(id):
		_refresh_all()


## Works out a player's look again and tells everyone when it changed.
func refresh(peer_id: int) -> void:
	if not players.has(peer_id):
		return
	var look := look_of(peer_id)
	if look == players[peer_id]["sent"]:
		return
	players[peer_id]["sent"] = look
	for other_id: int in players:
		_realtime.send(other_id, CHANNEL, {"op": "look", "id": peer_id, "look": look})
	# For profiles (identity's showcase): the character's whole look, gear included.
	if _events != null:
		_events.publish("appearance.look", {"key": str(_world.key_of(peer_id)), "look": look})


func _refresh_all() -> void:
	for peer_id: int in players:
		refresh(peer_id)


## Everything others see of a player, or {} when they are not on the channel.
func look_of(peer_id: int) -> Dictionary:
	if not players.has(peer_id):
		return {}
	var look := {}
	var picked: Dictionary = players[peer_id]["picked"]
	for key: String in choices:
		look[key] = picked.get(key, "") if choices[key]["values"].has(picked.get(key, "")) else choices[key]["default"]
	for part: Object in parts.values():
		look.merge(part.call("look_extras", peer_id))
	return look


## The listed picks in `raw`; anything unknown is left out.
func clean(raw: Variant) -> Dictionary:
	var picked := {}
	if raw is Dictionary:
		for key: String in choices:
			if raw.get(key) is String and choices[key]["values"].has(raw[key]):
				picked[key] = raw[key]
	return picked


# --- the channel ----------------------------------------------------------------

func realtime_join(peer_id: int, _user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join first."
	var key := str(_world.key_of(peer_id)) if _world.in_world(peer_id) else ""
	if key.is_empty():
		return "Join the world first."
	var saved: Dictionary = _documents.read_document("look_" + key, {})
	if not saved.get("ok", false):
		return "Your look could not be read. Try again soon."
	var picked: Dictionary = saved["data"]
	if picked.is_empty():
		picked = clean(message.get("look"))
		if not picked.is_empty():
			_documents.write_document("look_" + key, picked)
	players[peer_id] = {"key": key, "picked": picked, "sent": {}, "chose_ms": -CHOOSE_MS}
	var list: Array = []
	for other_id: int in players:
		if other_id != peer_id:
			list.append({"id": other_id, "look": players[other_id]["sent"]})
	_realtime.send(peer_id, CHANNEL, {"op": "looks", "list": list})
	refresh(peer_id)
	return true


func realtime_message(peer_id: int, _user: String, message: Dictionary) -> void:
	if message.get("op", "") != "choose" or not change_later or not players.has(peer_id):
		return
	var player: Dictionary = players[peer_id]
	var now := Time.get_ticks_msec()
	if now - int(player["chose_ms"]) < CHOOSE_MS:
		return
	player["chose_ms"] = now
	var picked: Dictionary = player["picked"].duplicate()
	picked.merge(clean(message.get("look")), true)
	# Kept only once it is saved, so what others see is never lost at the next sign-in.
	if picked != player["picked"] and _documents.write_document("look_" + str(player["key"]), picked):
		player["picked"] = picked
		refresh(peer_id)


func realtime_leave(peer_id: int, _user: String) -> void:
	if players.erase(peer_id):
		for other_id: int in players:
			_realtime.send(other_id, CHANNEL, {"op": "gone", "id": peer_id})
