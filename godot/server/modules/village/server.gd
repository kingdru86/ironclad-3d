extends RefCounted
## Village, a parent module: the townsfolk of the village and what they do. Who they are, where
## they stand, what they say and sell comes from data (`npc_file`, npcs.json by default), so new
## people and stock need no code. The server decides everything: a player must stand within
## TALK_RANGE_M of the person, have the gold, and have room in the bag.
##
##   client: {"op":"join"}                          -> {"op":"npcs","list":[{id,name,role,at,facing,look}]}
##           {"op":"talk","npc"}                    -> {"op":"talk","npc","name","role","line","services",
##                                                      "stock":[{id,name,price,level}],"offers":[{slot,name,price}],
##                                                      "vault":[{index,name}]}
##           {"op":"buy","npc","item"}              buy one stock row (gear is rolled common at its level)
##           {"op":"sell","npc","slot"}             sell bag slot `slot` (one of a stack) to a buyer
##           {"op":"rest","npc"}                    innkeeper: full life and MP
##           {"op":"cleanse","npc"}                 elder: clears harmful statuses
##           {"op":"store","npc","slot"} / {"op":"retrieve","npc","index"}   innkeeper: the vault
##   server: {"op":"done","npc","text"} after a service, then a fresh "talk"; {"op":"denied","reason"}
##
## Lines are chosen by state: each may carry "when" with "period" (the world clock's dawn, day,
## dusk or night), "min_level" and "visits_below" (how often this character has talked to them).
## The most specific matching line wins. Visits are kept on the character's bag (part
## "village"); the vault holds VAULT_SLOTS items per account and game version ("vault_<hash>").
##
## Uses items.core (gold, bag, gear) and world.players; combat.core (rest, cleanse) and
## realism.clock (time of day) are optional: without them those services and lines are skipped.

const Gear := preload("res://modules/items/gear.gd")
const CHANNEL := "village"
const SERVICE := "village.core"
const PART := "village"
const TALK_RANGE_M := 6.0
const VAULT_SLOTS := 30
const OP_GAP_MS := 150

var npcs: Dictionary = {}
var players: Dictionary = {}
var _realtime: Object
var _world: Object
var _items: Object
var _services: Object
var _documents
var _id := ""
## Tests set this instead of the real clock (milliseconds).
var now_override := -1


func module_start(context: Dictionary) -> Variant:
	_services = context["services"]
	_realtime = _services.get_service("core.realtime")
	_world = _services.get_service("world.players")
	_items = _services.get_service("items.core")
	_documents = context.get("documents")
	if _realtime == null or _world == null or _items == null:
		return "core.realtime, world.players and items.core are required"
	var path := str(context.get("config", {}).get("npc_file", "res://modules/village/npcs.json"))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if path.begins_with("res://") else null
	if not parsed is Dictionary:
		return "the villagers could not be read from " + path
	npcs = parsed
	_id = str(context["id"])
	if not _realtime.register_channel(_id, CHANNEL, self):
		return "the realtime channel \"village\" is already taken"
	if _services.has_method("register") and not _services.register(_id, SERVICE, self):
		_realtime.unregister_channel(CHANNEL)
		return "the service \"%s\" is already taken" % SERVICE
	return true


func module_stop(_context: Dictionary) -> void:
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)
	players.clear()


# --- the channel ----------------------------------------------------------------

func realtime_join(peer_id: int, user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join first."
	players[peer_id] = {"user": user, "op_ms": 0}
	_send(peer_id, {"op": "npcs", "list": npcs.keys().map(func(id): return _public(id))})
	return true


func realtime_message(peer_id: int, _user: String, message: Dictionary) -> void:
	if not players.has(peer_id):
		return
	var now := _now()
	if now - int(players[peer_id]["op_ms"]) < OP_GAP_MS:
		_deny(peer_id, "busy")
		return
	players[peer_id]["op_ms"] = now
	var id := str(message.get("npc", ""))
	if not npcs.has(id):
		_deny(peer_id, "npc")
		return
	if not _near(peer_id, id):
		_deny(peer_id, "far")
		return
	var reason := ""
	match str(message.get("op", "")):
		"talk":
			_send(peer_id, talk(peer_id, id))
			return
		"buy":
			reason = buy(peer_id, id, str(message.get("item", "")))
		"sell":
			reason = sell(peer_id, id, message.get("slot"))
		"rest":
			reason = rest(peer_id, id)
		"cleanse":
			reason = cleanse(peer_id, id)
		"learn":
			reason = learn(peer_id, id, str(message.get("spell", "")).left(32))
		"store":
			reason = store(peer_id, id, message.get("slot"))
		"retrieve":
			reason = retrieve(peer_id, id, message.get("index"))
		_:
			reason = "op"
	if reason.begins_with("ok:"):
		_send(peer_id, {"op": "done", "npc": id, "text": reason.substr(3)})
		_send(peer_id, talk(peer_id, id, false))
	else:
		_deny(peer_id, reason)


func realtime_tick(_delta: float) -> void:
	pass


func realtime_leave(peer_id: int, _user: String) -> void:
	players.erase(peer_id)


# --- talking ----------------------------------------------------------------------

## What `id` says and offers to `peer_id` now. `visit` counts this as a new conversation.
func talk(peer_id: int, id: String, visit := true) -> Dictionary:
	var npc: Dictionary = npcs[id]
	var record: Dictionary = _items.call("part_data", peer_id, PART)
	var visits: Dictionary = record.get("visits", {}) if record.get("visits") is Dictionary else {}
	var seen := int(visits.get(id, 0))
	var reply := {"op": "talk", "npc": id, "name": str(npc.get("name", id)), "role": str(npc.get("role", "")),
		"line": line_for(npc, _period(), _level_of(peer_id), seen), "services": npc.get("services", [])}
	if npc.has("stock"):
		reply["stock"] = (npc["stock"] as Array).map(func(row): return {"id": row["id"], "name": _stock_name(row),
				"price": int(row["price"]), "level": int(row.get("level", 1))})
	if npc.get("buys", false):
		reply["offers"] = _offers(peer_id)
	if "storage" in npc.get("services", []):
		reply["vault"] = []
		var vault: Variant = _vault(peer_id)
		if vault is Array:
			for index in (vault as Array).size():
				reply["vault"].append({"index": index, "name": _entry_name(vault[index])})
		reply["bag"] = _bag_rows(peer_id)
	if "teach" in npc.get("services", []):
		var book: Object = _spellbook()
		reply["spells"] = book.call("offer_for", peer_id) if book != null else []
	if visit:
		visits[id] = seen + 1
		record["visits"] = visits
		_items.call("commit", peer_id)
	return reply


## The line for this moment: among lines whose "when" all hold, the one with most conditions.
static func line_for(npc: Dictionary, period: String, level: int, visits: int) -> String:
	var best := ""
	var best_score := -1
	for row: Variant in npc.get("lines", []):
		if not row is Dictionary:
			continue
		var when: Dictionary = row.get("when", {}) if row.get("when") is Dictionary else {}
		if when.has("period") and not period in when["period"]:
			continue
		if when.has("min_level") and level < int(when["min_level"]):
			continue
		if when.has("visits_below") and visits >= int(when["visits_below"]):
			continue
		if when.size() > best_score:
			best = str(row.get("text", ""))
			best_score = when.size()
	return best


# --- trade --------------------------------------------------------------------------

func buy(peer_id: int, id: String, item: String) -> String:
	var row: Dictionary = {}
	for candidate: Dictionary in npcs[id].get("stock", []):
		if candidate["id"] == item:
			row = candidate
	if row.is_empty():
		return "item"
	if int(_items.call("free_slots", peer_id)) < 1:
		return "full"
	if not _items.call("take_gold", peer_id, int(row["price"])):
		return "gold"
	if row.has("gear"):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_items.call("add_gear", peer_id, Gear.make(str(row["gear"]), 0, 0, int(row.get("level", 1)), rng, [], str(row.get("kind", ""))))
	else:
		_items.call("add_item", peer_id, str(row["item"]), int(row.get("qty", 1)))
	_items.call("commit", peer_id)
	return "ok:Bought %s for %d gold." % [_stock_name(row), int(row["price"])]


func sell(peer_id: int, id: String, slot: Variant) -> String:
	if not npcs[id].get("buys", false):
		return "buys"
	var bag: Dictionary = _items.call("bag_of", peer_id)
	if bag.is_empty() or typeof(slot) not in [TYPE_INT, TYPE_FLOAT] or int(slot) < 0 or int(slot) >= bag["slots"].size():
		return "slot"
	var entry: Dictionary = bag["slots"][int(slot)]
	var price := price_of(entry, _items.get("defs"))
	var name := _entry_name(entry)
	if int(entry.get("qty", 1)) > 1:
		entry["qty"] = int(entry["qty"]) - 1
	else:
		bag["slots"].remove_at(int(slot))
	_items.call("add_gold", peer_id, price)
	_items.call("commit", peer_id)
	return "ok:Sold %s for %d gold." % [name, price]


## What a buyer pays for one of `entry`: gear by level and rarity, items by their "sell" value.
static func price_of(entry: Dictionary, defs: Variant) -> int:
	if entry.get("gear") is Dictionary:
		return 5 + 2 * int(entry["gear"].get("level", 1)) + 12 * int(entry["gear"].get("rarity", 0))
	var def: Dictionary = defs.get(str(entry.get("id", "")), {}) if defs is Dictionary else {}
	return maxi(int(def.get("sell", 1)), 1)


# --- services ---------------------------------------------------------------------------

func rest(peer_id: int, id: String) -> String:
	if not "rest" in npcs[id].get("services", []):
		return "service"
	var combat: Object = _services.get_service("combat.core")
	if combat == null:
		return "unavailable"
	combat.call("heal_player", peer_id, 1.0e9)
	var energy: Variant = combat.get("parts").get("combat-energy")
	if energy != null:
		energy.call("restore", peer_id, 1.0e9)
	return "ok:You rest by the fire. Life and MP restored."


func cleanse(peer_id: int, id: String) -> String:
	if not "cleanse" in npcs[id].get("services", []):
		return "service"
	var combat: Object = _services.get_service("combat.core")
	if combat == null:
		return "unavailable"
	var fighter: Dictionary = combat.get("fighters").get(peer_id, {})
	if fighter.is_empty():
		return "unavailable"
	var statuses: Variant = combat.get("parts").get("combat-statuses")
	var cleared := 0
	if statuses != null:
		cleared = statuses.purge(fighter["stats"], 99) + statuses.purge_control(fighter["stats"])
	return "ok:The Elder's blessing washes over you." + (" %d afflictions lifted." % cleared if cleared > 0 else "")


## Teaches a spell of the player's class for its gold (the combat-spellbook part checks class,
## level and gold, and keeps what was learned).
func learn(peer_id: int, id: String, spell_id: String) -> String:
	if not "teach" in npcs[id].get("services", []):
		return "service"
	var book: Object = _spellbook()
	if book == null:
		return "unavailable"
	var refusal: String = book.call("learn", peer_id, spell_id, true)
	if not refusal.is_empty():
		return refusal
	return "ok:You have learned %s." % str(book.get("spells")[spell_id]["name"])


func _spellbook() -> Object:
	var combat: Object = _services.get_service("combat.core")
	return combat.get("parts").get("combat-spellbook") if combat != null else null


func store(peer_id: int, id: String, slot: Variant) -> String:
	if not "storage" in npcs[id].get("services", []):
		return "service"
	var vault: Variant = _vault(peer_id)
	if vault == null:
		return "unavailable"
	if (vault as Array).size() >= VAULT_SLOTS:
		return "vault_full"
	var bag: Dictionary = _items.call("bag_of", peer_id)
	if bag.is_empty() or typeof(slot) not in [TYPE_INT, TYPE_FLOAT] or int(slot) < 0 or int(slot) >= bag["slots"].size():
		return "slot"
	var entry: Dictionary = (bag["slots"][int(slot)] as Dictionary).duplicate(true)
	(vault as Array).append(entry)
	if not _save_vault(peer_id, vault):
		return "unavailable"
	bag["slots"].remove_at(int(slot))
	_items.call("commit", peer_id)
	return "ok:Stored %s." % _entry_name(entry)


func retrieve(peer_id: int, id: String, index: Variant) -> String:
	if not "storage" in npcs[id].get("services", []):
		return "service"
	var vault: Variant = _vault(peer_id)
	if vault == null:
		return "unavailable"
	if typeof(index) not in [TYPE_INT, TYPE_FLOAT] or int(index) < 0 or int(index) >= (vault as Array).size():
		return "slot"
	if int(_items.call("free_slots", peer_id)) < 1:
		return "full"
	var entry: Dictionary = vault[int(index)]
	(vault as Array).remove_at(int(index))
	if not _save_vault(peer_id, vault):
		return "unavailable"
	var bag: Dictionary = _items.call("bag_of", peer_id)
	entry["uid"] = int(bag.get("uid", 0))
	bag["uid"] = int(bag.get("uid", 0)) + 1
	bag["slots"].append(entry)
	_items.call("commit", peer_id)
	return "ok:Took back %s." % _entry_name(entry)


# --- helpers --------------------------------------------------------------------------

func _public(id: String) -> Dictionary:
	var npc: Dictionary = npcs[id]
	return {"id": id, "name": str(npc.get("name", id)), "role": str(npc.get("role", "")), "at": npc.get("at", [0, 0]),
		"facing": float(npc.get("facing", 0.0)), "look": npc.get("look", {})}


func _near(peer_id: int, id: String) -> bool:
	var here: Variant = _world.call("position_of", peer_id)
	var at: Array = npcs[id].get("at", [0, 0])
	return here is Vector3 and Vector2(here.x - float(at[0]), here.z - float(at[1])).length() <= TALK_RANGE_M


func _level_of(peer_id: int) -> int:
	var combat: Object = _services.get_service("combat.core")
	return int(combat.get("fighters").get(peer_id, {}).get("level", 1)) if combat != null else 1


func _period() -> String:
	var clock: Object = _services.get_service("realism.clock")
	return str(clock.call("current_state").get("period", "day")) if clock != null else "day"


func _offers(peer_id: int) -> Array:
	var rows: Array = []
	var bag: Dictionary = _items.call("bag_of", peer_id)
	for index in (bag.get("slots", []) as Array).size():
		var entry: Dictionary = bag["slots"][index]
		rows.append({"slot": index, "name": _entry_name(entry), "price": price_of(entry, _items.get("defs"))})
	return rows


func _bag_rows(peer_id: int) -> Array:
	var rows: Array = []
	var bag: Dictionary = _items.call("bag_of", peer_id)
	for index in (bag.get("slots", []) as Array).size():
		rows.append({"slot": index, "name": _entry_name(bag["slots"][index])})
	return rows


func _entry_name(entry: Variant) -> String:
	if not entry is Dictionary:
		return "?"
	if entry.get("gear") is Dictionary:
		return "%s (Lv %d)" % [str(entry["gear"].get("name", "Gear")), int(entry["gear"].get("level", 1))]
	var defs: Variant = _items.get("defs")
	var id := str(entry.get("id", "Item"))
	var name := str(defs.get(id, {}).get("name", id)) if defs is Dictionary else id
	return name + (" x%d" % int(entry["qty"]) if int(entry.get("qty", 1)) > 1 else "")


## What armour for each gear slot is called in a shop.
const ARMOUR_NAMES := {"head": "helm", "chassis": "chest armour", "hands": "gloves", "legs": "leg guards", "drive": "boots"}


func _stock_name(row: Dictionary) -> String:
	if row.has("gear"):
		var what := str(row.get("kind", ""))
		if what.is_empty():
			what = str(ARMOUR_NAMES.get(row["gear"], row["gear"]))
		return "%s (Lv %d)" % [what.capitalize(), int(row.get("level", 1))]
	var defs: Variant = _items.get("defs")
	var name := str(defs.get(str(row["item"]), {}).get("name", row["item"])) if defs is Dictionary else str(row["item"])
	return name + (" x%d" % int(row["qty"]) if int(row.get("qty", 1)) > 1 else "")


func _vault_key(peer_id: int) -> String:
	return "vault_" + (str(_world.call("user_of", peer_id)) + "|" + str(_world.call("world_of", peer_id))).md5_text()


## The vault's items, or null when it cannot be read right now (so nothing is ever overwritten).
func _vault(peer_id: int) -> Variant:
	if _documents == null:
		return null
	var read: Variant = _documents.read_document(_vault_key(peer_id), {})
	if not read is Dictionary or read.get("ok") == false:
		return null
	var data: Variant = read.get("data", {}) if read.has("ok") else read
	return (data.get("items", []) as Array).duplicate(true) if data is Dictionary and data.get("items") is Array else []


func _save_vault(peer_id: int, vault: Array) -> bool:
	return _documents != null and bool(_documents.write_document(_vault_key(peer_id), {"items": vault}))


func _send(peer_id: int, message: Dictionary) -> void:
	_realtime.send(peer_id, CHANNEL, message)


func _deny(peer_id: int, reason: String) -> void:
	_send(peer_id, {"op": "denied", "reason": reason})


func _now() -> int:
	return now_override if now_override >= 0 else Time.get_ticks_msec()
