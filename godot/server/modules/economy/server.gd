extends RefCounted
## Economy, a parent module. It keeps the city treasury: one shared balance of gold and a short
## ledger of what came in and went out, saved in this module's documents as "treasury". Money only
## reaches it through other modules (a player buying back lost gear, unsold items sold off), and
## later spending (guards, repairs, events) goes through spend().
##
##   client: {"op":"join"}                         joins (the reply is the treasury)
##           {"op":"treasury"}                     asks for it again
##           any other op is offered to the parts (economy_op), such as {"op":"recovery"}
##   server: {"op":"treasury","balance":0,"recent":[{"at","amount","source","note"}]}
##           {"op":"denied","reason":"..."}        reasons: "busy", "op", "unavailable", and the parts' own
##
## Other modules reach it through the "economy.core" service: deposit, spend, balance, ledger,
## send_to, deny, add_part, remove_part.
## Parts (sub-modules) call add_part and may implement:
##   economy_op(peer_id, user, message) -> bool   handles an op the parent does not know (true = handled)
##   economy_tick(delta)                          every server frame
##   economy_joined(peer_id, user)                after a player joins the channel
## With no part, the treasury only shows its balance.

const CHANNEL := "economy"
const SERVICE := "economy.core"
const SAVE_KEY := "treasury"
const HOOKS := ["economy_op", "economy_tick", "economy_joined"]
const MIN_OP_MS: int = 150
const MAX_AMOUNT: int = 1_000_000_000
const MAX_NOTE: int = 80

var ledger_rows: int = 40
var treasury: Dictionary = {"balance": 0, "ledger": []}
var parts: Dictionary = {}
## Peer id -> {"user", "op_ms"} for players on this channel.
var players: Dictionary = {}
var _hooks: Dictionary = {}
var _realtime
var _world
var _documents


func _init() -> void:
	_rebuild_hooks()


func module_start(context: Dictionary) -> Variant:
	_realtime = context["services"].get_service("core.realtime")
	_world = context["services"].get_service("world.players")
	if _realtime == null or _world == null:
		return "core.realtime and world.players are required"
	ledger_rows = clampi(int(context.get("config", {}).get("ledger_rows", ledger_rows)), 1, 200)
	_documents = context.get("documents")
	if not _load():
		return "the treasury could not be read"
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"economy\" is already taken"
	if context["services"].has_method("register") and not context["services"].register(context["id"], SERVICE, self):
		_realtime.unregister_channel(CHANNEL)
		return "the service \"%s\" is already taken" % SERVICE
	return true


func module_stop(_context: Dictionary) -> void:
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
		_hooks[hook] = parts.values().filter(func(part: Object) -> bool: return part.has_method(hook))


# --- the treasury -------------------------------------------------------------

func balance() -> int:
	return int(treasury["balance"])


## The newest ledger rows first: [{"at", "amount", "source", "note"}]. Spending has a negative amount.
func ledger() -> Array:
	var rows: Array = treasury["ledger"].duplicate(true)
	rows.reverse()
	return rows


## Adds `amount` gold (1 or more) to the treasury and records why. Returns the new balance, or -1
## when the amount is not a positive whole number or the treasury cannot be saved.
func deposit(amount: Variant, source: String, note: String = "") -> int:
	if not (amount is int or amount is float) or int(amount) <= 0 or int(amount) > MAX_AMOUNT:
		return -1
	return _record(int(amount), source, note)


## Takes `amount` gold from the treasury for `purpose` when there is enough. True when it was taken.
func spend(amount: Variant, purpose: String, note: String = "") -> bool:
	if not (amount is int or amount is float) or int(amount) <= 0 or int(amount) > balance():
		return false
	return _record(-int(amount), purpose, note) >= 0


func _record(amount: int, source: String, note: String) -> int:
	var before: Dictionary = treasury.duplicate(true)
	treasury["balance"] = clampi(balance() + amount, 0, MAX_AMOUNT)
	treasury["ledger"].append({"at": int(Time.get_unix_time_from_system()), "amount": amount,
		"source": _short(source, 24), "note": _short(note, MAX_NOTE)})
	while treasury["ledger"].size() > ledger_rows:
		treasury["ledger"].pop_front()
	if not _save():
		treasury = before
		return -1
	return balance()


func view() -> Dictionary:
	return {"op": "treasury", "balance": balance(), "recent": ledger().slice(0, 10)}


# --- the channel --------------------------------------------------------------

func realtime_join(peer_id: int, user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join the economy first."
	if not _world.in_world(peer_id):
		return "Join the world first."
	players[peer_id] = {"user": user, "op_ms": 0}
	_realtime.send(peer_id, CHANNEL, view())
	for part: Object in _hooks["economy_joined"]:
		part.call("economy_joined", peer_id, user)
	return true


func realtime_message(peer_id: int, user: String, message: Dictionary) -> void:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(player["op_ms"]) < MIN_OP_MS:
		deny(peer_id, "busy")
		return
	player["op_ms"] = now
	if message.get("op", "") == "treasury":
		send_to(peer_id, view())
		return
	for part: Object in _hooks["economy_op"]:
		if part.call("economy_op", peer_id, user, message) == true:
			return
	deny(peer_id, "op")


func realtime_tick(delta: float) -> void:
	for part: Object in _hooks["economy_tick"]:
		part.call("economy_tick", delta)


func realtime_leave(peer_id: int, _user: String) -> void:
	players.erase(peer_id)


## Sends a message on this channel to one player (parts use it for their replies).
func send_to(peer_id: int, message: Dictionary) -> void:
	if players.has(peer_id):
		_realtime.send(peer_id, CHANNEL, message)


func deny(peer_id: int, reason: String) -> void:
	send_to(peer_id, {"op": "denied", "reason": reason})


# --- saving -------------------------------------------------------------------

## Loads the treasury. False when the saved copy exists but cannot be read (so nothing overwrites it).
func _load() -> bool:
	if _documents == null:
		return true
	var read: Variant = _documents.read_document(SAVE_KEY, {})
	if read is Dictionary and read.has("ok"):
		if read["ok"] != true:
			return false
		read = read.get("data", {})
	if not read is Dictionary:
		return true
	treasury["balance"] = clampi(int(read.get("balance", 0)) if (read.get("balance") is int or read.get("balance") is float) else 0, 0, MAX_AMOUNT)
	treasury["ledger"] = []
	for row: Variant in (read.get("ledger", []) if read.get("ledger") is Array else []):
		if row is Dictionary and (row.get("amount") is int or row.get("amount") is float):
			treasury["ledger"].append({"at": int(row.get("at", 0)), "amount": int(row["amount"]),
				"source": _short(row.get("source", ""), 24), "note": _short(row.get("note", ""), MAX_NOTE)})
	treasury["ledger"] = treasury["ledger"].slice(-ledger_rows)
	return true


func _save() -> bool:
	if _documents == null:
		return true
	return _documents.write_document(SAVE_KEY, treasury) == true


static func _short(value: Variant, limit: int) -> String:
	var text := str(value) if value is String else ""
	return text.strip_edges().left(limit)
