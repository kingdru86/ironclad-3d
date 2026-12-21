extends RefCounted
## Items: the pure rules. A bag is {"gold": int, "uid": int, "slots": [item, ...]}; an item is
## {"uid", "id", "qty"} plus whatever a part stores on it (rarity, enhance, sockets, ga).
## Nothing here touches the world, so every rule can be tested on its own. Rolled equipment is
## an item with id "gear" and its own "gear" record (see gear.gd); it never stacks.

const Gear := preload("res://modules/items/gear.gd")

const MAX_GOLD: int = 2000000000
const MAX_QTY: int = 9999
const MAX_CAPACITY: int = 200


## A bag read from a saved document, with every number clamped and every slot checked. Unknown
## items are kept (a module that is switched off must not eat its players' things); broken ones go.
static func clean_bag(raw: Variant, capacity: int) -> Dictionary:
	var bag := {"gold": 0, "uid": 1, "slots": [], "parts": {}}
	if not raw is Dictionary:
		return bag
	# Records parts keep on the bag (equipment's worn gear); each part checks its own on use.
	if raw.get("parts") is Dictionary:
		for id: Variant in raw["parts"]:
			if id is String and id.length() <= 40 and raw["parts"][id] is Dictionary:
				bag["parts"][id] = raw["parts"][id]
	bag["gold"] = clampi(int(_number(raw.get("gold"), 0)), 0, MAX_GOLD)
	bag["uid"] = maxi(int(_number(raw.get("uid"), 1)), 1)
	var slots: Variant = raw.get("slots")
	if slots is Array:
		for entry: Variant in slots:
			if bag["slots"].size() >= capacity:
				break
			var item := clean_item(entry)
			if not item.is_empty():
				bag["uid"] = maxi(int(bag["uid"]), int(item["uid"]) + 1)
				bag["slots"].append(item)
	return bag


static func clean_item(entry: Variant) -> Dictionary:
	if not entry is Dictionary or not entry.get("id") is String or str(entry["id"]).is_empty() or str(entry["id"]).length() > 48:
		return {}
	var item := {"uid": maxi(int(_number(entry.get("uid"), 0)), 0), "id": str(entry["id"]),
		"qty": clampi(int(_number(entry.get("qty"), 1)), 1, MAX_QTY)}
	for key: String in ["rarity", "enhance", "sockets", "ga"]:
		if entry.has(key) and (entry[key] is String or entry[key] is int or entry[key] is float):
			item[key] = entry[key] if entry[key] is String else int(entry[key])
	if item["id"] == Gear.ID:
		var gear := Gear.clean(entry.get("gear"))
		if gear.is_empty():
			return {}
		item["gear"] = gear
		item["qty"] = 1
	return item


## One item definition from the settings, or {} when it is unusable.
static func clean_def(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.get("name") is String:
		return {}
	return {"name": str(raw["name"]).substr(0, 40), "type": str(raw.get("type", "misc")).substr(0, 16),
		"stack": clampi(int(_number(raw.get("stack"), 1)), 1, MAX_QTY), "rarity": str(raw.get("rarity", "common")).substr(0, 16),
		"sell": clampi(int(_number(raw.get("sell"), 0)), 0, MAX_GOLD), "use": str(raw.get("use", "")).substr(0, 24)}


## Puts `qty` of item `id` into the bag, topping up stacks first. Returns how many fitted.
## `defs` maps item id -> definition (an unknown id never stacks and takes one slot per item).
static func add(bag: Dictionary, defs: Dictionary, id: String, qty: int, capacity: int) -> int:
	if qty <= 0 or id.is_empty():
		return 0
	var stack: int = int(defs[id]["stack"]) if defs.has(id) else 1
	var left := qty
	for item: Dictionary in bag["slots"]:
		if left == 0:
			break
		if item["id"] == id and stack > 1 and not item.has("enhance") and int(item["qty"]) < stack:
			var room := mini(stack - int(item["qty"]), left)
			item["qty"] = int(item["qty"]) + room
			left -= room
	while left > 0 and bag["slots"].size() < capacity:
		var put := mini(stack, left)
		bag["slots"].append({"uid": bag["uid"], "id": id, "qty": put})
		bag["uid"] = int(bag["uid"]) + 1
		left -= put
	return qty - left


## Puts one piece of rolled gear in its own slot. False when the bag is full or the gear is broken.
static func add_gear(bag: Dictionary, gear: Dictionary, capacity: int) -> bool:
	var clean := Gear.clean(gear)
	if clean.is_empty() or bag["slots"].size() >= capacity:
		return false
	bag["slots"].append({"uid": bag["uid"], "id": Gear.ID, "qty": 1, "gear": clean})
	bag["uid"] = int(bag["uid"]) + 1
	return true


## Takes `qty` from slot `index`; the slot goes when it is empty. Returns how many were taken.
static func take(bag: Dictionary, index: int, qty: int) -> int:
	if index < 0 or index >= bag["slots"].size() or qty <= 0:
		return 0
	var item: Dictionary = bag["slots"][index]
	var taken := mini(qty, int(item["qty"]))
	item["qty"] = int(item["qty"]) - taken
	if int(item["qty"]) <= 0:
		bag["slots"].remove_at(index)
	return taken


static func add_gold(bag: Dictionary, amount: int) -> int:
	var before: int = int(bag["gold"])
	bag["gold"] = clampi(before + amount, 0, MAX_GOLD)
	return int(bag["gold"]) - before


static func _number(value: Variant, fallback: float) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return float(value)
	return fallback
