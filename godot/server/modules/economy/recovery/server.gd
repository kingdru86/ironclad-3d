extends RefCounted
## Economy: Recovery shelf. Items left in a death bag when its time runs out are not lost: the
## city keeps them on this shelf.
##   1. For `buyback_hours` (24) only the character who lost an item may buy it back, for its
##      value x `buyback_rate` (1.0). The owner is told by a notification.
##   2. After that anyone may buy it, for its value x `sale_rate` (1.5), for `sale_days` (7).
##   3. What nobody buys is sold to traders: value x `scrap_rate` (0.25) goes to the treasury.
## Every gold piece paid goes to the city treasury (economy.core deposit).
##
## It hears about lost items from the "items.remains_expired" event ({"user", "owner",
## "owner_key", "items"}), published by the death bag, so neither module calls the other.
##   client: {"op":"recovery"}                    the shelf: your items and the market
##           {"op":"recovery_buy","id":7}         buys one listing
##   server: {"op":"recovery","mine":[...],"market":[...]}  each {"id","item","price","seconds_left","owner"?}
##           {"op":"recovery_bought","name","price"}
##   denied reasons: "gone", "not_yours", "gold", "full"
## The shelf is saved in this module's documents as "shelf".

const SAVE_KEY := "shelf"
const LIST_ROWS := 30
const CHECK_SECONDS := 30.0
## Gear value: (BASE_VALUE + PER_LEVEL x item level) x the rarity's multiplier.
const BASE_VALUE := 8
const PER_LEVEL := 2
const RARITY_VALUE := [1.0, 1.5, 2.5, 4.0, 6.0]

var buyback_hours: float = 24.0
var sale_days: float = 7.0
var buyback_rate: float = 1.0
var sale_rate: float = 1.5
var scrap_rate: float = 0.25
var max_listings: int = 500
## Listing id -> {"id", "item", "value", "user", "owner", "owner_key", "owner_until", "sale_until"}.
var listings: Dictionary = {}
var _next_id: int = 1
var _economy
var _items
var _events
var _documents
var _id := "economy-recovery"
var _since_check: float = 0.0


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_economy = services.get_service("economy.core")
	_items = services.get_service("items.core")
	if _economy == null:
		return "the economy module is not running"
	if _items == null:
		return "the items module is not running"
	_id = str(context["id"])
	_events = context.get("events")
	_documents = context.get("documents")
	var config: Dictionary = context.get("config", {})
	buyback_hours = clampf(float(config.get("buyback_hours", buyback_hours)), 0.0, 24.0 * 30.0)
	sale_days = clampf(float(config.get("sale_days", sale_days)), 0.0, 90.0)
	buyback_rate = clampf(float(config.get("buyback_rate", buyback_rate)), 0.0, 100.0)
	sale_rate = clampf(float(config.get("sale_rate", sale_rate)), 0.0, 100.0)
	scrap_rate = clampf(float(config.get("scrap_rate", scrap_rate)), 0.0, 100.0)
	max_listings = clampi(int(config.get("max_listings", max_listings)), 1, 10000)
	if not _load():
		return "the recovery shelf could not be read"
	if _events != null:
		_events.subscribe(_id, "items.remains_expired", func(_topic, payload): shelve(payload))
	_economy.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _events != null:
		_events.unsubscribe_owner(_id)
	if _economy != null:
		_economy.call("remove_part", _id)


# --- prices -------------------------------------------------------------------

## What an item is worth: gear by its level and rarity, other items by their "sell" price.
func value_of(item: Dictionary) -> int:
	var gear: Variant = item.get("gear")
	if gear is Dictionary:
		var level := clampi(int(gear.get("level", 1)) if _number(gear.get("level")) else 1, 1, 1000)
		var rarity := clampi(int(gear.get("rarity", 0)) if _number(gear.get("rarity")) else 0, 0, RARITY_VALUE.size() - 1)
		return maxi(1, int(round((BASE_VALUE + PER_LEVEL * level) * RARITY_VALUE[rarity])))
	var def: Dictionary = _items.defs.get(str(item.get("id", "")), {}) if _items.get("defs") is Dictionary else {}
	var each := maxi(1, int(def.get("sell", 1)) if _number(def.get("sell")) else 1)
	return each * clampi(int(item.get("qty", 1)) if _number(item.get("qty")) else 1, 1, 9999)


func price_of(listing: Dictionary, now: float) -> int:
	var rate := buyback_rate if now < float(listing["owner_until"]) else sale_rate
	return maxi(1, int(round(int(listing["value"]) * rate)))


# --- putting items on the shelf -----------------------------------------------

## Puts the items from expired remains on the shelf and tells their owner. Returns how many went on.
func shelve(payload: Variant) -> int:
	if not payload is Dictionary or not payload.get("items") is Array:
		return 0
	var now := Time.get_unix_time_from_system()
	var shelved := 0
	var scrapped := 0
	for item: Variant in payload["items"]:
		if not item is Dictionary or str(item.get("id", "")).is_empty():
			continue
		if listings.size() >= max_listings:
			scrapped += int(round(value_of(item) * scrap_rate))
			continue
		var listing := {"id": _next_id, "item": item.duplicate(true), "value": value_of(item),
			"user": _text(payload.get("user"), 64), "owner": _text(payload.get("owner"), 32),
			"owner_key": _text(payload.get("owner_key"), 64),
			"owner_until": now + buyback_hours * 3600.0, "sale_until": now + buyback_hours * 3600.0 + sale_days * 86400.0}
		listings[_next_id] = listing
		_next_id += 1
		shelved += 1
	if scrapped > 0:
		_economy.call("deposit", scrapped, "unsold", "lost items, shelf full")
	if shelved > 0:
		_save()
		var user := _text(payload.get("user"), 64)
		if _events != null and not user.is_empty():
			_events.publish("notify.send", {"to": user, "kind": "system",
				"text": "%d of your lost items went to the city's recovery shelf. Buy them back within %d hours from MENU > CITY." % [shelved, int(buyback_hours)]})
	return shelved


# --- the channel --------------------------------------------------------------

func economy_op(peer_id: int, _user: String, message: Dictionary) -> bool:
	match str(message.get("op", "")):
		"recovery":
			_send_shelf(peer_id)
			return true
		"recovery_buy":
			var reason := buy(peer_id, message.get("id"))
			if not reason.is_empty():
				_economy.call("deny", peer_id, reason)
			_send_shelf(peer_id)
			return true
	return false


## Buys listing `id` for this player. "" when bought, else the reason it was refused.
func buy(peer_id: int, id: Variant) -> String:
	if not _number(id) or not listings.has(int(id)):
		return "gone"
	var listing: Dictionary = listings[int(id)]
	var now := Time.get_unix_time_from_system()
	var key := str(_items.call("key_of", peer_id))
	if key.is_empty():
		return "gone"
	if now < float(listing["owner_until"]) and key != str(listing["owner_key"]):
		return "not_yours"
	if int(_items.call("free_slots", peer_id)) < 1:
		return "full"
	var price := price_of(listing, now)
	if not _items.call("take_gold", peer_id, price):
		return "gold"
	var item: Dictionary = listing["item"]
	var given := false
	if item.get("gear") is Dictionary:
		given = _items.call("add_gear", peer_id, item["gear"]) == true
	else:
		var qty := clampi(int(item.get("qty", 1)) if _number(item.get("qty")) else 1, 1, 9999)
		given = int(_items.call("add_item", peer_id, str(item["id"]), qty)) == qty
	if not given:
		_items.call("add_gold", peer_id, price)
		return "full"
	listings.erase(int(id))
	_save()
	var name := str(_items.call("describe_item", item).get("name", "item"))
	var bought_back := key == str(listing["owner_key"]) and now < float(listing["owner_until"])
	_economy.call("deposit", price, "buyback" if bought_back else "recovery sale", name)
	_economy.call("send_to", peer_id, {"op": "recovery_bought", "name": name, "price": price})
	return ""


## The shelf as this player sees it: their own items still waiting for them, then the market.
func shelf_for(peer_id: int) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var key := str(_items.call("key_of", peer_id))
	var mine: Array = []
	var market: Array = []
	var ids: Array = listings.keys()
	ids.sort()
	ids.reverse()
	for id: int in ids:
		var listing: Dictionary = listings[id]
		var view := {"id": id, "item": _items.call("describe_item", listing["item"]), "price": price_of(listing, now)}
		if now < float(listing["owner_until"]):
			if not key.is_empty() and key == str(listing["owner_key"]) and mine.size() < LIST_ROWS:
				view["seconds_left"] = int(float(listing["owner_until"]) - now)
				mine.append(view)
		elif market.size() < LIST_ROWS:
			view["seconds_left"] = int(float(listing["sale_until"]) - now)
			view["owner"] = str(listing["owner"])
			market.append(view)
	return {"op": "recovery", "mine": mine, "market": market}


func _send_shelf(peer_id: int) -> void:
	_economy.call("send_to", peer_id, shelf_for(peer_id))


## Every CHECK_SECONDS: items whose sale time is over are sold to traders for the treasury.
func economy_tick(delta: float) -> void:
	_since_check += delta
	if _since_check < CHECK_SECONDS:
		return
	_since_check = 0.0
	clear_unsold(Time.get_unix_time_from_system())


## Sells off every listing whose time is over at `now`. Returns the gold it brought in.
func clear_unsold(now: float) -> int:
	var total := 0
	var count := 0
	for id: int in listings.keys():
		if now >= float(listings[id]["sale_until"]):
			total += int(round(int(listings[id]["value"]) * scrap_rate))
			listings.erase(id)
			count += 1
	if count == 0:
		return 0
	_save()
	if total > 0:
		_economy.call("deposit", total, "unsold", "%d lost items sold to traders" % count)
	return total


# --- saving -------------------------------------------------------------------

func _save() -> void:
	if _documents == null:
		return
	_documents.write_document(SAVE_KEY, {"next": _next_id, "listings": listings.values()})


## Loads the shelf. False when the saved copy exists but cannot be read (so nothing overwrites it).
func _load() -> bool:
	listings.clear()
	if _documents == null:
		return true
	var read: Variant = _documents.read_document(SAVE_KEY, {})
	if read is Dictionary and read.has("ok"):
		if read["ok"] != true:
			return false
		read = read.get("data", {})
	if not read is Dictionary:
		return true
	_next_id = maxi(int(read.get("next", 1)) if _number(read.get("next")) else 1, 1)
	for raw: Variant in (read.get("listings", []) if read.get("listings") is Array else []):
		if not raw is Dictionary or not _number(raw.get("id")) or not raw.get("item") is Dictionary:
			continue
		var id := int(raw["id"])
		listings[id] = {"id": id, "item": raw["item"], "value": maxi(1, int(raw.get("value", 1)) if _number(raw.get("value")) else 1),
			"user": _text(raw.get("user"), 64), "owner": _text(raw.get("owner"), 32), "owner_key": _text(raw.get("owner_key"), 64),
			"owner_until": float(raw.get("owner_until", 0.0)) if _number(raw.get("owner_until")) else 0.0,
			"sale_until": float(raw.get("sale_until", 0.0)) if _number(raw.get("sale_until")) else 0.0}
		_next_id = maxi(_next_id, id + 1)
	return true


static func _number(value: Variant) -> bool:
	return value is int or value is float


static func _text(value: Variant, limit: int) -> String:
	return str(value).strip_edges().left(limit) if value is String else ""
