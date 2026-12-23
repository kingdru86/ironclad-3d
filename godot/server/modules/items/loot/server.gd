extends RefCounted
## Items: Loot, a sub-module of `items` that also plugs into `combat`. When a monster dies:
##
## Gold is shared among the players who hurt it, by the damage each did, straight into their bags:
##   gold = (base + per_level * monster level) * tier multiplier * a random spread of +-25%
## (placeholder numbers in the settings: the browser game paid credits per won fight instead).
##
## Gear may drop: a chance per monster tier (settings), then the item is rolled right there with the
## browser game's rules (see ../gear.gd): slot and rarity from the tier, item level from the top
## damage dealer's level +-7, then base value and affixes. It lies on the ground where the monster
## died. A "game.rates" service (game versions), when there is one, multiplies the drop chance by
## the top damage dealer's drop_rate. For `owner_seconds` only that player may pick it up, then anyone may; after
## `expire_seconds` it is gone.
##
##   client: {"op":"pickup","drop":7}                (on channel "items"; within `pickup_range` m)
##   server: {"op":"drops","list":[{"id","p":[x,y,z],"name","color","rarity","yours"}]}
##           about once a second while there are drops within `view_range` m of you
##           {"op":"picked","name"} after a pickup; refusals: "gone", "far", "not_yours", "full"
##
## Switched off, monsters drop nothing and everything else works as before.

const Gear := preload("res://modules/items/gear.gd")
const SPREAD := 0.25
const MAX_DROP := 1000000
const MAX_GROUND := 400
const SEND_SECONDS := 1.0

var gold_base: float = 3.0
var gold_per_level: float = 2.0
var tier_multiplier: Dictionary = {"regular": 1.0, "elite": 2.0, "enhanced": 2.5, "boss": 8.0, "uber": 14.0, "world": 25.0}
var drop_chance: Dictionary = {"regular": 0.08, "elite": 0.25, "enhanced": 0.4, "boss": 1.0, "uber": 1.0, "world": 1.0}
var owner_seconds: float = 60.0
var expire_seconds: float = 300.0
var pickup_range: float = 4.0
var view_range: float = 60.0
var classes: Array = Gear.CLASS_GEAR.keys()
## Rarity index from which a pickup counts as a rare find (3 = Legendary).
const RARE_FIND_RARITY := 3

var rng := RandomNumberGenerator.new()
## Drop id -> {"id", "gear", "p" (Vector3), "owner" (peer id), "free_ms", "gone_ms"}.
var ground: Dictionary = {}

var _services
var _events
var _items: Object
var _combat: Object
var _world: Object
var _id: String = ""
var _next_id := 1
var _since_send := 0.0
## Peer id -> how many drops they were last sent, so an empty list is sent once, not every second.
var _last_count: Dictionary = {}


func module_start(context: Dictionary) -> Variant:
	var services: Object = context["services"]
	_services = services
	_items = services.get_service("items.core")
	_combat = services.get_service("combat.core")
	_world = services.get_service("world.players")
	_events = context.get("events")
	if _items == null:
		return "the items module is not running"
	if _combat == null:
		return "the combat module is not running"
	_id = str(context["id"])
	var config: Dictionary = context.get("config", {})
	gold_base = clampf(float(config.get("gold_base", gold_base)), 0.0, 10000.0)
	gold_per_level = clampf(float(config.get("gold_per_level", gold_per_level)), 0.0, 10000.0)
	if config.get("tier_multiplier") is Dictionary:
		tier_multiplier = config["tier_multiplier"]
	if config.get("drop_chance") is Dictionary:
		drop_chance = config["drop_chance"]
	owner_seconds = clampf(float(config.get("owner_seconds", owner_seconds)), 0.0, 3600.0)
	expire_seconds = clampf(float(config.get("expire_seconds", expire_seconds)), 1.0, 86400.0)
	pickup_range = clampf(float(config.get("pickup_range", pickup_range)), 0.5, 50.0)
	view_range = clampf(float(config.get("view_range", view_range)), 5.0, 500.0)
	if config.get("classes") is Array:
		classes = config["classes"]
	rng.randomize()
	_combat.call("add_part", _id, self)
	_items.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _combat != null:
		_combat.call("remove_part", _id)
	if _items != null:
		_items.call("remove_part", _id)
	_combat = null
	_items = null
	ground.clear()


## The gold one monster is worth, before it is shared. `roll` is a number from 0 to 1.
func gold_for(level: int, tier: String, roll: float) -> int:
	var multiplier: float = clampf(float(tier_multiplier.get(tier, 1.0)), 0.0, 1000.0)
	var spread: float = 1.0 + (clampf(roll, 0.0, 1.0) * 2.0 - 1.0) * SPREAD
	var gold: float = (gold_base + gold_per_level * float(maxi(level, 1))) * multiplier * spread
	return clampi(int(round(gold)), 0, MAX_DROP)


## Hook for combat: a monster died, so pay its gold and maybe drop a piece of gear.
func combat_monster_killed(mob: Dictionary) -> void:
	if mob["kind"].get("no_reward", false):
		return  # town guards and the like give nothing
	var hurt_by: Dictionary = mob.get("hurt_by", {})
	var total: float = 0.0
	var top := -1
	for peer_id: int in hurt_by:
		var dealt := maxf(float(hurt_by[peer_id]), 0.0)
		total += dealt
		if top == -1 or dealt > float(hurt_by[top]):
			top = peer_id
	if total <= 0.0:
		return
	var kind: Dictionary = mob.get("kind", {})
	var tier := str(kind.get("tier", "regular"))
	var gold := gold_for(int(kind.get("level", 1)), tier, rng.randf())
	for peer_id: int in hurt_by:
		var share := int(round(float(gold) * maxf(float(hurt_by[peer_id]), 0.0) / total))
		if share > 0:
			_items.call("add_gold", peer_id, share)
	if rng.randf() < clampf(float(drop_chance.get(tier, drop_chance.get("regular", 0.0))) * _drop_rate(top), 0.0, 1.0):
		var where: Variant = mob.get("p")
		if where is Vector3:
			drop(Gear.roll(tier, _level_of(top), rng, classes, _class_of(top)), where, top)


## The optional "game.rates" gear-drop multiplier for the player who did the most damage
## (looked up each time); 1 without that service.
func _drop_rate(peer_id: int) -> float:
	var rates: Object = _services.get_service("game.rates") if _services != null else null
	return clampf(float(rates.call("drop_rate", peer_id)), 0.0, 10.0) if rates != null else 1.0


## Lays a piece of gear on the ground at `where`, first for `owner`. Returns its drop id (0 if not).
func drop(gear: Dictionary, where: Vector3, owner: int) -> int:
	if gear.is_empty() or ground.size() >= MAX_GROUND:
		return 0
	var now := Time.get_ticks_msec()
	var id := _next_id
	_next_id += 1
	var scatter := Vector3(rng.randf_range(-0.8, 0.8), 0.0, rng.randf_range(-0.8, 0.8))
	ground[id] = {"id": id, "gear": gear, "p": where + scatter, "owner": owner,
		"free_ms": now + int(owner_seconds * 1000.0), "gone_ms": now + int(expire_seconds * 1000.0)}
	_send_all()
	return id


## Hook for items: the pickup op.
func items_op(peer_id: int, message: Dictionary) -> bool:
	if message.get("op", "") != "pickup":
		return false
	var reason := pickup(peer_id, message.get("drop"))
	if not reason.is_empty():
		_items.call("deny", peer_id, reason)
	return true


## Picks up drop `id` for a player. Returns "" when it worked, otherwise the reason.
func pickup(peer_id: int, id: Variant) -> String:
	if not (id is int or id is float) or not ground.has(int(id)):
		return "gone"
	var entry: Dictionary = ground[int(id)]
	var now := Time.get_ticks_msec()
	if now >= int(entry["gone_ms"]):
		ground.erase(int(id))
		return "gone"
	var here: Variant = _world.call("position_of", peer_id) if _world != null else null
	if not here is Vector3 or _flat(here, entry["p"]) > pickup_range:
		return "far"
	if now < int(entry["free_ms"]) and int(entry["owner"]) != peer_id:
		return "not_yours"
	if not _items.call("add_gear", peer_id, entry["gear"]):
		return "full"
	ground.erase(int(id))
	_items.call("send_to", peer_id, {"op": "picked", "name": entry["gear"]["name"]})
	_send_all()
	_rare_find(peer_id, entry["gear"])
	return ""


## Picking up Legendary or better gear is a game milestone for the activity feed (kind
## "rare_item", with the item's name, rarity, colour and kind for its card); the feed decides
## whether to show it.
func _rare_find(peer_id: int, gear: Dictionary) -> void:
	if _events == null or _world == null or int(gear.get("rarity", 0)) < RARE_FIND_RARITY:
		return
	var shown := Gear.describe(gear)
	_events.publish("activity.milestone", {"user": _world.call("user_of", peer_id), "kind": "rare_item", "milestone": "rare_item",
		"value": int(gear.get("rarity", 0)), "title": "Found %s" % shown["name"],
		"text": "%s found a %s %s." % [_world.call("name_of", peer_id), shown["rarity_name"], shown["name"]],
		"item": {"name": shown["name"], "rarity": shown["rarity"], "color": shown["color"], "kind": str(shown["kind"]), "slot": str(shown["gear_slot"])}})


## Hook for items: expires old drops and keeps every player's view of the ground fresh.
func items_tick(delta: float) -> void:
	_since_send += delta
	if _since_send < SEND_SECONDS:
		return
	_since_send = 0.0
	var now := Time.get_ticks_msec()
	for id: int in ground.keys():
		if now >= int(ground[id]["gone_ms"]):
			ground.erase(id)
	_send_all()


## What one player is shown: the drops near them, and whether each is theirs to take now.
func view_for(peer_id: int) -> Array:
	var here: Variant = _world.call("position_of", peer_id) if _world != null else null
	if not here is Vector3:
		return []
	var now := Time.get_ticks_msec()
	var out: Array = []
	for entry: Dictionary in ground.values():
		if _flat(here, entry["p"]) > view_range:
			continue
		var shown := Gear.describe(entry["gear"])
		var p: Vector3 = entry["p"]
		out.append({"id": entry["id"], "p": [p.x, p.y, p.z], "name": shown["name"], "color": shown["color"],
			"rarity": shown["rarity"], "yours": now >= int(entry["free_ms"]) or int(entry["owner"]) == peer_id})
	return out


func _send_all() -> void:
	if _items == null:
		return
	for peer_id: int in _items.call("peers"):
		var list := view_for(peer_id)
		if list.is_empty() and int(_last_count.get(peer_id, -1)) == 0:
			continue
		_last_count[peer_id] = list.size()
		_items.call("send_to", peer_id, {"op": "drops", "list": list})


func _class_of(peer_id: int) -> String:
	var fighters: Variant = _combat.get("fighters") if _combat != null else null
	if fighters is Dictionary and fighters.has(peer_id):
		return str(fighters[peer_id].get("class", ""))
	return ""


func _level_of(peer_id: int) -> int:
	var fighters: Variant = _combat.get("fighters") if _combat != null else null
	if fighters is Dictionary and fighters.has(peer_id):
		return int(fighters[peer_id].get("level", 1))
	return 1


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
