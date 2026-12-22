extends RefCounted
## Items: Death Bag, a sub-module of `items` that also plugs into `combat`. Albion-style full loot:
## when a player dies, everything in their bag and everything they wear drops into their remains
## where they fell. Anyone may open the remains and take what they want, the owner included, for
## `expire_minutes` (45). Gold is kept. When the time runs out, whatever is still in the remains
## is announced on the module event bus as "items.remains_expired" {"user", "owner", "owner_key",
## "items"} (the economy's recovery shelf picks it up), then the remains are gone. Remains whose
## time ran out while the server was down are announced when it starts again.
##
##   client: {"op":"open_remains","remains":7}             within `reach` metres
##           {"op":"take_remains","remains":7,"index":2}   index -1 takes everything that fits
##   server: {"op":"remains_near","list":[{"id","p":[x,y,z],"owner","count","yours"}]}
##               about once a second while there are remains within `view_range` m of you
##           {"op":"remains","id","owner","yours","seconds_left","items":[item views]}
##           {"op":"lost_items","count","minutes"}  to the player who just died
##   refusals: "gone", "far", "slot", "full"
##
## Remains are saved in this part's own documents, so a restart does not wipe anyone's kit.
## Switched off: dying drops nothing; remains already on the ground stay saved until it is back.

const Gear := preload("res://modules/items/gear.gd")
const Rules := preload("res://modules/items/rules.gd")
const SAVE_KEY := "remains"
const MAX_REMAINS := 500
const MAX_ITEMS := 300
const SEND_SECONDS := 1.0

var expire_minutes: float = 45.0
var reach: float = 4.0
var view_range: float = 60.0
var drop_worn := true
## Remains id -> {"id", "p" (Vector3), "owner" (name), "owner_key", "items" [bag slot records], "gone_ms"}.
var remains: Dictionary = {}

var _items: Object
var _combat: Object
var _world: Object
var _documents: Object
var _id: String = ""
var _next_id := 1
var _since_send := 0.0
var _last_count: Dictionary = {}
## Unix seconds when each remains disappears, kept alongside gone_ms so saved remains survive restarts.
var _gone_unix: Dictionary = {}
var _events
## Remains found expired while loading, announced once the module has started.
var _expired_on_load: Array = []


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_items = services.get_service("items.core")
	_combat = services.get_service("combat.core")
	_world = services.get_service("world.players")
	if _items == null:
		return "the items module is not running"
	if _combat == null:
		return "the combat module is not running"
	_id = str(context["id"])
	_documents = context.get("documents")
	_events = context.get("events")
	var config: Dictionary = context.get("config", {})
	expire_minutes = clampf(float(config.get("expire_minutes", expire_minutes)), 1.0, 1440.0)
	reach = clampf(float(config.get("reach", reach)), 0.5, 50.0)
	view_range = clampf(float(config.get("view_range", view_range)), 5.0, 500.0)
	drop_worn = bool(config.get("drop_worn", drop_worn))
	_load()
	for entry: Dictionary in _expired_on_load:
		_announce_expired(entry)
	if not _expired_on_load.is_empty():
		_save()
	_expired_on_load.clear()
	_combat.call("add_part", _id, self)
	_items.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	_save()
	if _combat != null:
		_combat.call("remove_part", _id)
	if _items != null:
		_items.call("remove_part", _id)
	_combat = null
	_items = null
	remains.clear()


# --- dying ----------------------------------------------------------------------

## Hook for combat: a player died, so their bag and worn gear drop into remains where they fell.
func combat_player_killed(peer_id: int, where: Variant) -> void:
	if not where is Vector3:
		return
	var bag: Dictionary = _items.call("bag_of", peer_id)
	if bag.is_empty():
		return
	var dropped: Array = bag["slots"].duplicate(true)
	bag["slots"] = []
	if drop_worn:
		var equipment: Object = _items.call("part", "items-equipment")
		if equipment != null and equipment.has_method("strip"):
			for gear: Dictionary in equipment.call("strip", peer_id):
				dropped.append({"uid": 0, "id": Gear.ID, "qty": 1, "gear": gear})
	if dropped.is_empty():
		_items.call("commit", peer_id)
		return
	var owner := str(_world.call("name_of", peer_id)) if _world != null and _world.has_method("name_of") else "Someone"
	var user := str(_world.call("user_of", peer_id)) if _world != null and _world.has_method("user_of") else ""
	place(dropped, where, owner, str(_items.call("key_of", peer_id)), user)
	_items.call("commit", peer_id)
	_items.call("send_to", peer_id, {"op": "lost_items", "count": dropped.size(), "minutes": int(expire_minutes)})


## Lays `items` on the ground at `where` as someone's remains. `user` is the owner's account, for
## the expiry announcement. Returns the remains id (0 if not).
func place(items: Array, where: Vector3, owner: String, owner_key: String, user: String = "") -> int:
	if items.is_empty() or remains.size() >= MAX_REMAINS:
		return 0
	var id := _next_id
	_next_id += 1
	remains[id] = {"id": id, "p": where, "owner": owner.substr(0, 32), "owner_key": owner_key, "user": user.substr(0, 64),
		"items": items.slice(0, MAX_ITEMS), "gone_ms": Time.get_ticks_msec() + int(expire_minutes * 60000.0)}
	_gone_unix[id] = Time.get_unix_time_from_system() + expire_minutes * 60.0
	_save()
	_send_all()
	return id


# --- looting --------------------------------------------------------------------

func items_op(peer_id: int, message: Dictionary) -> bool:
	var reason := ""
	match str(message.get("op", "")):
		"open_remains":
			reason = open(peer_id, message.get("remains"))
		"take_remains":
			reason = take(peer_id, message.get("remains"), message.get("index", -1))
		_:
			return false
	if not reason.is_empty():
		_items.call("deny", peer_id, reason)
	return true


## Sends a player what is in remains `id`. Returns "" or the reason it cannot.
func open(peer_id: int, id: Variant) -> String:
	var entry := _reachable(peer_id, id)
	if entry.has("reason"):
		return entry["reason"]
	_send_contents(peer_id, entry)
	return ""


## Moves item `index` (or everything that fits, for -1) from remains `id` into the player's bag.
func take(peer_id: int, id: Variant, index: Variant) -> String:
	var entry := _reachable(peer_id, id)
	if entry.has("reason"):
		return entry["reason"]
	if not (index is int or index is float):
		return "slot"
	var items: Array = entry["items"]
	var wanted: Array = range(items.size()) if int(index) == -1 else [int(index)]
	if int(index) != -1 and (int(index) < 0 or int(index) >= items.size()):
		return "slot"
	var taken := 0
	for at: int in range(wanted.size() - 1, -1, -1):
		var slot: int = wanted[at]
		if _move_to_bag(peer_id, items[slot]):
			items.remove_at(slot)
			taken += 1
	if items.is_empty():
		remains.erase(entry["id"])
		_gone_unix.erase(entry["id"])
	else:
		_send_contents(peer_id, entry)
	if taken > 0:
		_save()
		_send_all()
	return "" if taken > 0 else "full"


## Puts one dropped record in a player's bag. Stacks may go in partly (the rest stays behind).
func _move_to_bag(peer_id: int, record: Dictionary) -> bool:
	if record.get("id") == Gear.ID:
		return bool(_items.call("add_gear", peer_id, record.get("gear", {})))
	var qty := int(record.get("qty", 1))
	var added := int(_items.call("add_item", peer_id, str(record.get("id", "")), qty))
	if added >= qty:
		return true
	record["qty"] = qty - added
	return false


func _reachable(peer_id: int, id: Variant) -> Dictionary:
	if not (id is int or id is float) or not remains.has(int(id)):
		return {"reason": "gone"}
	var entry: Dictionary = remains[int(id)]
	var here: Variant = _world.call("position_of", peer_id) if _world != null else null
	if not here is Vector3 or _flat(here, entry["p"]) > reach:
		return {"reason": "far"}
	return entry


func _send_contents(peer_id: int, entry: Dictionary) -> void:
	var views: Array = []
	for index in entry["items"].size():
		var view: Dictionary = _items.call("describe_item", entry["items"][index])
		view["slot"] = index
		views.append(view)
	_items.call("send_to", peer_id, {"op": "remains", "id": entry["id"], "owner": entry["owner"],
		"yours": entry["owner_key"] == str(_items.call("key_of", peer_id)),
		"seconds_left": maxi(int((int(entry["gone_ms"]) - Time.get_ticks_msec()) / 1000), 0), "items": views})


# --- the ground -----------------------------------------------------------------

func items_tick(delta: float) -> void:
	_since_send += delta
	if _since_send < SEND_SECONDS:
		return
	_since_send = 0.0
	var now := Time.get_ticks_msec()
	var expired := false
	for id: int in remains.keys():
		if now >= int(remains[id]["gone_ms"]):
			_announce_expired(remains[id])
			remains.erase(id)
			_gone_unix.erase(id)
			expired = true
	if expired:
		_save()
	_send_all()


## Tells other modules what was still in remains whose time ran out (nothing when it was empty).
func _announce_expired(entry: Dictionary) -> void:
	if _events == null or entry.get("items", []).is_empty():
		return
	_events.publish("items.remains_expired", {"user": str(entry.get("user", "")), "owner": str(entry.get("owner", "")),
		"owner_key": str(entry.get("owner_key", "")), "items": entry["items"].duplicate(true)})


func view_for(peer_id: int) -> Array:
	var here: Variant = _world.call("position_of", peer_id) if _world != null else null
	if not here is Vector3:
		return []
	var key := str(_items.call("key_of", peer_id))
	var out: Array = []
	for entry: Dictionary in remains.values():
		if _flat(here, entry["p"]) <= view_range:
			var p: Vector3 = entry["p"]
			out.append({"id": entry["id"], "p": [p.x, p.y, p.z], "owner": entry["owner"],
				"count": entry["items"].size(), "yours": entry["owner_key"] == key})
	return out


func _send_all() -> void:
	if _items == null:
		return
	for peer_id: int in _items.call("peers"):
		var list := view_for(peer_id)
		if list.is_empty() and int(_last_count.get(peer_id, -1)) == 0:
			continue
		_last_count[peer_id] = list.size()
		_items.call("send_to", peer_id, {"op": "remains_near", "list": list})


# --- saving ---------------------------------------------------------------------

func _save() -> void:
	if _documents == null:
		return
	var saved: Array = []
	for entry: Dictionary in remains.values():
		var p: Vector3 = entry["p"]
		saved.append({"id": entry["id"], "p": [p.x, p.y, p.z], "owner": entry["owner"], "owner_key": entry["owner_key"], "user": entry.get("user", ""),
			"items": entry["items"], "gone_unix": _gone_unix.get(entry["id"], 0.0)})
	_documents.write_document(SAVE_KEY, {"next": _next_id, "remains": saved})


## Loads saved remains, dropping any whose time ran out while the server was down and any broken
## items. A failed read keeps nothing in memory but writes nothing over the saved copy.
func _load() -> void:
	if _documents == null:
		return
	var read: Variant = _documents.read_document(SAVE_KEY, {})
	if read is Dictionary and read.has("ok"):
		if read["ok"] != true:
			_documents = null
			return
		read = read.get("data", {})
	if not read is Dictionary:
		return
	_next_id = maxi(int(read.get("next", 1)), 1)
	var now_unix := Time.get_unix_time_from_system()
	for raw: Variant in read.get("remains", []) if read.get("remains") is Array else []:
		if not raw is Dictionary or not raw.get("p") is Array or raw["p"].size() != 3:
			continue
		var left := float(raw.get("gone_unix", 0.0)) - now_unix
		var clean := Rules.clean_bag({"slots": raw.get("items", [])}, MAX_ITEMS)
		if clean["slots"].is_empty():
			continue
		if left <= 0.0:
			_expired_on_load.append({"user": str(raw.get("user", "")).substr(0, 64), "owner": str(raw.get("owner", "Someone")).substr(0, 32),
				"owner_key": str(raw.get("owner_key", "")), "items": clean["slots"]})
			continue
		var id := int(raw.get("id", _next_id))
		var p: Array = raw["p"]
		remains[id] = {"id": id, "p": Vector3(float(p[0]), float(p[1]), float(p[2])), "owner": str(raw.get("owner", "Someone")).substr(0, 32),
			"owner_key": str(raw.get("owner_key", "")), "user": str(raw.get("user", "")).substr(0, 64), "items": clean["slots"],
			"gone_ms": Time.get_ticks_msec() + int(left * 1000.0)}
		_gone_unix[id] = float(raw["gone_unix"])
		_next_id = maxi(_next_id, id + 1)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
