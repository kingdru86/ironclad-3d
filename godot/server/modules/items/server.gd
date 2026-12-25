extends RefCounted
## Items, a parent module. Every player has a bag saved with their character: some gold and up to
## `capacity` item slots. The server owns it all, so a client can only ask: look, use, discard.
##
##   client: {"op":"join"}                         opens the bag (the reply is {"op":"bag"})
##           {"op":"bag"}                          asks for it again
##           {"op":"use","slot":0}                 uses one item from a slot (a potion, say)
##           {"op":"discard","slot":0,"qty":1}     throws items away
##           any other op is offered to the parts (items_op), such as {"op":"pickup","drop":7}
##   server: {"op":"bag","gold":0,"capacity":30,"slots":[{"slot","uid","id","name","type","qty",
##            "rarity", ...what the parts add, such as "bp"}]}
##           {"op":"used","id":"heal_potion"}      after a use      {"op":"denied","reason":"..."}
##   denied reasons: "slot", "use" (nothing happens when you use it), "unavailable", "busy", "op"
##   (no part knows that op); parts add their own, such as "full", "far", "gone", "not_yours"
##
## Other modules reach it through the "items.core" service: add_item, add_gear, add_gold,
## take_gold, count_of, free_slots, send_to, deny, peers, bag_of, part_data, key_of, commit,
## describe_item, part (another part by id, for parts that work together).
## Parts (sub-modules) call add_part and may implement:
##   items_use(peer_id, item, def) -> Variant       null if not theirs, true if used, a reason if refused
##   items_describe(item, def) -> Dictionary        extra fields for the client's view of an item
##   items_op(peer_id, message) -> bool             handles an op the parent does not know (true = handled)
##   items_tick(delta)                              every server frame
##   items_joined(peer_id) / items_leaving(peer_id) after a bag is loaded / before it is forgotten
## A part may keep its own record on the saved bag (part_data), so it is saved with the bag in one write.
## Rolled gear (id "gear") is described by gear.gd itself, so it shows the same with or without parts.
## The bag is saved in this module's own documents as "bag_<character key>" after each change.
## With no part, items can be held and thrown away, nothing more.

const Rules := preload("res://modules/items/rules.gd")
const Gear := preload("res://modules/items/gear.gd")
const CHANNEL := "items"
const MAX_WAITING_GIFTS := 20
const SERVICE := "items.core"
const HOOKS := ["items_use", "items_describe", "items_op", "items_tick", "items_joined", "items_leaving"]
const MIN_OP_MS: int = 40

var capacity: int = 30
var defs: Dictionary = {}
var documents
## Peer id -> {"key", "bag", "op_ms"}.
var players: Dictionary = {}
var parts: Dictionary = {}
var _hooks: Dictionary = {}
var _realtime
var _world


func _init() -> void:
	_rebuild_hooks()


func module_start(context: Dictionary) -> Variant:
	_realtime = context["services"].get_service("core.realtime")
	_world = context["services"].get_service("world.players")
	if _realtime == null or _world == null:
		return "core.realtime and world.players are required"
	var config: Dictionary = context["config"]
	capacity = clampi(int(config.get("capacity", 30)), 1, Rules.MAX_CAPACITY)
	defs = {}
	var raw: Variant = config.get("items", {})
	if raw is Dictionary:
		for id: Variant in raw:
			var def := Rules.clean_def(raw[id])
			if id is String and not def.is_empty():
				defs[id] = def
	documents = context.get("documents")
	players.clear()
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"items\" is already taken"
	if context["services"].has_method("register") and not context["services"].register(context["id"], SERVICE, self):
		_realtime.unregister_channel(CHANNEL)
		return "the service \"%s\" is already taken" % SERVICE
	return true


func module_stop(_context: Dictionary) -> void:
	for part: Object in parts.values():
		if part.has_method("items_parent_stopping"):
			part.call("items_parent_stopping")
	for peer_id: int in players.keys():
		_save(players[peer_id])
	players.clear()
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)


func add_part(id: String, part: Object) -> void:
	parts[id] = part
	_rebuild_hooks()


func remove_part(id: String) -> void:
	parts.erase(id)
	_rebuild_hooks()


func _rebuild_hooks() -> void:
	_hooks.clear()
	for hook: String in HOOKS:
		var having: Array = []
		for part: Object in parts.values():
			if part.has_method(hook):
				having.append(part)
		_hooks[hook] = having


# --- the channel --------------------------------------------------------------

func realtime_join(peer_id: int, user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join items first."
	if not _world.in_world(peer_id):
		return "Join the world first."
	var key: String = str(_world.call("key_of", peer_id))
	if key.is_empty():
		return "Join the world first."
	for other_id: int in players.keys():
		if other_id != peer_id and players[other_id]["key"] == key:
			players[peer_id] = players[other_id]
			players.erase(other_id)
			_deliver_gifts(peer_id, user)
			send_bag(peer_id)
			_joined(peer_id)
			return true
	var bag: Variant = _load(key)
	if bag == null:
		return "Your bag could not be read. Try again soon."
	players[peer_id] = {"key": key, "bag": bag, "op_ms": 0}
	_deliver_gifts(peer_id, user)
	send_bag(peer_id)
	_joined(peer_id)
	return true


func _joined(peer_id: int) -> void:
	for part: Object in _hooks["items_joined"]:
		part.call("items_joined", peer_id)


func realtime_message(peer_id: int, _user: String, message: Dictionary) -> void:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(player["op_ms"]) < MIN_OP_MS:
		_deny(peer_id, "busy")
		return
	player["op_ms"] = now
	match message.get("op", ""):
		"bag":
			send_bag(peer_id)
		"use":
			var reason := use_slot(peer_id, message.get("slot"))
			if not reason.is_empty():
				_deny(peer_id, reason)
		"discard":
			var qty: Variant = message.get("qty", 1)
			var slot: Variant = message.get("slot")
			if not (slot is int or slot is float) or not (qty is int or qty is float):
				_deny(peer_id, "slot")
			elif Rules.take(player["bag"], int(slot), int(qty)) == 0:
				_deny(peer_id, "slot")
			else:
				_changed(peer_id)
		_:
			for part: Object in _hooks["items_op"]:
				if part.call("items_op", peer_id, message) == true:
					return
			_deny(peer_id, "op")


func realtime_tick(delta: float) -> void:
	for part: Object in _hooks["items_tick"]:
		part.call("items_tick", delta)


func realtime_leave(peer_id: int, _user: String) -> void:
	if players.has(peer_id):
		for part: Object in _hooks["items_leaving"]:
			part.call("items_leaving", peer_id)
		_save(players[peer_id])
		players.erase(peer_id)


## Uses one item from `slot`. Returns "" when it worked, otherwise the reason.
func use_slot(peer_id: int, slot: Variant) -> String:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty():
		return "unavailable"
	if not (slot is int or slot is float) or int(slot) < 0 or int(slot) >= player["bag"]["slots"].size():
		return "slot"
	var item: Dictionary = player["bag"]["slots"][int(slot)]
	var def: Dictionary = defs.get(item["id"], {})
	if def.is_empty() or str(def["use"]).is_empty():
		return "use"
	for part: Object in _hooks["items_use"]:
		var verdict: Variant = part.call("items_use", peer_id, item, def)
		if verdict == null:
			continue
		if verdict is String:
			return verdict
		Rules.take(player["bag"], int(slot), 1)
		_changed(peer_id)
		_realtime.send(peer_id, CHANNEL, {"op": "used", "id": item["id"]})
		return ""
	return "unavailable"


# --- the service for other modules ---------------------------------------------

## Puts items in a player's bag. Returns how many fitted (the rest did not).
func add_item(peer_id: int, id: String, qty: int) -> int:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty():
		return 0
	var added := Rules.add(player["bag"], defs, id, qty, capacity)
	if added > 0:
		_changed(peer_id)
	return added


## Puts one piece of rolled gear (see gear.gd) in a player's bag. False when it did not fit.
func add_gear(peer_id: int, gear: Dictionary) -> bool:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty() or not Rules.add_gear(player["bag"], gear, capacity):
		return false
	_changed(peer_id)
	return true


## Staff tool (called by the core's audited /v1/admin/items/give): rolls one weapon or off-hand of
## `kind` at `level` and `rarity` for `user`. It goes straight into their bag when they are in the
## world with room; otherwise it waits (`_gift_key`) and arrives when they next enter the world.
## Returns {ok, name, kind, level, rarity, waiting} or {ok: false, message}.
func staff_give(user: String, kind: String, level: int, rarity: int) -> Dictionary:
	var slot := "weapon" if Gear.WEAPONS.has(kind) else "offhand" if Gear.OFFHANDS.has(kind) else ""
	if slot.is_empty():
		return {"ok": false, "message": "Unknown weapon or off-hand kind."}
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var gear := Gear.make(slot, 0, rarity, level, rng, [], kind)
	var given := {"ok": true, "name": gear["name"], "kind": kind, "level": gear["level"], "rarity": gear["rarity"], "waiting": false}
	for id: int in players.keys():
		if str(_world.call("user_of", id)) == user and add_gear(id, gear):
			return given
	var stored: Variant = _gifts(user)
	if stored == null:
		return {"ok": false, "message": "Gifts cannot be saved right now. Try again soon."}
	var waiting: Array = stored
	if waiting.size() >= MAX_WAITING_GIFTS:
		return {"ok": false, "message": "%s already has %d gifts waiting." % [user, MAX_WAITING_GIFTS]}
	waiting.append(gear)
	if documents == null or not documents.write_document(_gift_key(user), {"gear": waiting}):
		return {"ok": false, "message": "The gift could not be saved."}
	given["waiting"] = true
	return given


## The document holding `user`'s waiting gifts (hashed: document keys allow only letters, digits, _).
static func _gift_key(user: String) -> String:
	return "gifts_" + user.md5_text()


## Gifts waiting for `user` (see staff_give), or null when they cannot be read right now.
func _gifts(user: String) -> Variant:
	var saved: Variant = documents.read_document(_gift_key(user), {}) if documents != null else {}
	if saved is Dictionary and saved.has("ok"):
		if not saved["ok"]:
			return null
		saved = saved.get("data", {})
	return (saved["gear"] as Array).duplicate(true) if saved is Dictionary and saved.get("gear") is Array else []


## Puts the waiting gifts that fit into a player's bag as they enter the world; the rest keep waiting.
func _deliver_gifts(peer_id: int, user: String) -> void:
	var stored: Variant = _gifts(user)
	if stored == null or (stored as Array).is_empty():
		return
	var waiting: Array = stored
	var left: Array = []
	for gear: Variant in waiting:
		if not (gear is Dictionary and add_gear(peer_id, gear)):
			left.append(gear)
	documents.write_document(_gift_key(user), {"gear": left})


## Empty slots left in a player's bag (0 for a player with no bag).
func free_slots(peer_id: int) -> int:
	return _free(peer_id)


## A player's live bag ({gold, uid, slots, parts}), or {} with no bag. Change it, then call commit.
func bag_of(peer_id: int) -> Dictionary:
	return players.get(peer_id, {}).get("bag", {})


## The record part `part_id` keeps on a player's bag (made empty the first time), or {} with no bag.
func part_data(peer_id: int, part_id: String) -> Dictionary:
	var bag := bag_of(peer_id)
	if bag.is_empty():
		return {}
	if not bag["parts"].get(part_id) is Dictionary:
		bag["parts"][part_id] = {}
	return bag["parts"][part_id]


## Another running part, by id (null when it is off), for parts that offer each other calls.
func part(id: String) -> Object:
	return parts.get(id)


## The character key a player's bag is saved under ("" with no bag).
func key_of(peer_id: int) -> String:
	return str(players.get(peer_id, {}).get("key", ""))


## Saves a player's bag and sends them the new view, after a part changed it.
func commit(peer_id: int) -> void:
	if players.has(peer_id):
		_changed(peer_id)


func _free(peer_id: int) -> int:
	var player: Dictionary = players.get(peer_id, {})
	return 0 if player.is_empty() else maxi(capacity - player["bag"]["slots"].size(), 0)


## Players who have opened their bag.
func peers() -> Array:
	return players.keys()


## Sends a message on this module's channel to one player (parts use it for their own replies).
func send_to(peer_id: int, message: Dictionary) -> void:
	if players.has(peer_id):
		_realtime.send(peer_id, CHANNEL, message)


func deny(peer_id: int, reason: String) -> void:
	_deny(peer_id, reason)


func count_of(peer_id: int, id: String) -> int:
	var total := 0
	for item: Dictionary in players.get(peer_id, {}).get("bag", {}).get("slots", []):
		if item["id"] == id:
			total += int(item["qty"])
	return total


## Adds gold (capped). Returns how much was added.
func add_gold(peer_id: int, amount: int) -> int:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty() or amount <= 0:
		return 0
	var added := Rules.add_gold(player["bag"], amount)
	if added > 0:
		_changed(peer_id)
	return added


## Takes exactly `amount` gold, or nothing when the player has less. True when taken.
func take_gold(peer_id: int, amount: int) -> bool:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty() or amount <= 0 or int(player["bag"]["gold"]) < amount:
		return false
	player["bag"]["gold"] = int(player["bag"]["gold"]) - amount
	_changed(peer_id)
	return true


func gold_of(peer_id: int) -> int:
	return int(players.get(peer_id, {}).get("bag", {}).get("gold", 0))


# --- views and saving ------------------------------------------------------------

func bag_view(peer_id: int) -> Dictionary:
	var bag: Dictionary = players[peer_id]["bag"]
	var slots: Array = []
	for index in bag["slots"].size():
		var view := describe_item(bag["slots"][index])
		view["slot"] = index
		slots.append(view)
	return {"op": "bag", "gold": bag["gold"], "capacity": capacity, "slots": slots}


## What a client is shown about one item (a bag slot, or an item lying in a part's container).
func describe_item(item: Dictionary) -> Dictionary:
	var def: Dictionary = defs.get(item.get("id", ""), {"name": item.get("id", "?"), "type": "misc", "rarity": "common"})
	var view := item.duplicate()
	view["name"] = def["name"]
	view["type"] = def["type"]
	if item.has("gear"):
		view.merge(Gear.describe(item["gear"]), true)
	else:
		for part: Object in _hooks["items_describe"]:
			view.merge(part.call("items_describe", item, def), true)
	return view


func send_bag(peer_id: int) -> void:
	if players.has(peer_id):
		_realtime.send(peer_id, CHANNEL, bag_view(peer_id))


func _changed(peer_id: int) -> void:
	_save(players[peer_id])
	send_bag(peer_id)


func _deny(peer_id: int, reason: String) -> void:
	_realtime.send(peer_id, CHANNEL, {"op": "denied", "reason": reason})


## The saved bag of `key`, or null when the store could not be read (never an empty bag in its
## place: saving that would wipe the real one).
func _load(key: String) -> Variant:
	if documents == null:
		return Rules.clean_bag({}, capacity)
	var raw: Variant = documents.read_document("bag_" + key, {})
	if raw is Dictionary and raw.has("ok"):
		if not raw["ok"]:
			return null
		raw = raw.get("data", {})
	return Rules.clean_bag(raw, capacity)


func _save(player: Dictionary) -> void:
	if documents != null:
		documents.write_document("bag_" + str(player["key"]), player["bag"])
