extends RefCounted
## Combat: Rebirth, a sub-module of `combat`. A player who reaches `rebirth_level` can be reborn:
## the character goes back to `restart_level` with no XP, is counted as one rebirth older and earns
## `points_per_rebirth` stat points. Points are spent one at a time on Strength, Dexterity,
## Intelligence or Willpower (spending is permanent) and stay when the character levels again.
##
##   client: {"op":"allocate","attribute":"strength","amount":1}   spends points
##           {"op":"rebirth"}                                      asks for a rebirth
##   server: {"op":"sheet", ...}   the fresh character sheet after either (rebirths, points, spent)
##   denied reasons: "attribute" (unknown name), "points" (not enough), "rebirth" (level too low)
##
## The bonus points are written to the attribute rows through `fighter["bonus_attributes"]`
## (combat-attributes adds them). Rebirths, unspent points and spent points are saved per character
## in the parent's documents under the key "rebirth_<character key>".
##
## Switched off, nothing can be spent and no one can be reborn; saved points wait for it to come back.

const NAMES: Array = ["strength", "dexterity", "intelligence", "willpower"]
const MAX_REBIRTHS: int = 1000
const MAX_POINTS: int = 100000

var rebirth_level: int = 120
var restart_level: int = 15
var points_per_rebirth: int = 10
var _world
var _events
var _core: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
	var config: Dictionary = context["config"]
	rebirth_level = clampi(int(config.get("rebirth_level", 120)), 2, 140)
	restart_level = clampi(int(config.get("restart_level", 15)), 1, rebirth_level - 1)
	points_per_rebirth = clampi(int(config.get("points_per_rebirth", 10)), 0, 1000)
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	_world = context["services"].get_service("world.players")
	_events = context.get("events")
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


## "1st", "2nd", "3rd", "4th", ... "11th", "12th", "21st".
static func _ordinal(number: int) -> String:
	var suffix := "th"
	if number % 100 < 11 or number % 100 > 13:
		suffix = {1: "st", 2: "nd", 3: "rd"}.get(number % 10, "th")
	return "%d%s" % [number, suffix]


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## Loads the character's saved rebirths and points before its stats are built.
func combat_fighter_joining(peer_id: int, fighter: Dictionary) -> void:
	_load(fighter)
	_progress(peer_id, fighter)


## "combat.progress" {user, key, rebirths}: a character's rebirths when it joins and after a
## rebirth, for modules that show it (identity).
func _progress(peer_id: int, fighter: Dictionary) -> void:
	if _events != null and _world != null:
		_events.publish("combat.progress", {"user": _world.user_of(peer_id), "key": _world.key_of(peer_id), "rebirths": int(fighter.get("rebirths", 0))})


func _load(fighter: Dictionary) -> void:
	fighter["rebirths"] = 0
	fighter["stat_points"] = 0
	fighter["bonus_attributes"] = {}
	var key := _save_key(fighter)
	if key.is_empty():
		return
	var saved: Dictionary = _core.call("read_saved", key)
	fighter["rebirths"] = clampi(int(saved.get("rebirths", 0)), 0, MAX_REBIRTHS)
	fighter["stat_points"] = clampi(int(saved.get("points", 0)), 0, MAX_POINTS)
	var spent: Variant = saved.get("spent", {})
	if spent is Dictionary:
		for name: String in NAMES:
			fighter["bonus_attributes"][name] = clampi(int(spent.get(name, 0)), 0, MAX_POINTS)


func combat_fighter_leaving(_peer_id: int, fighter: Dictionary) -> void:
	_save(fighter)


## Adds the rebirth numbers to the character sheet.
func combat_sheet(fighter: Dictionary) -> Dictionary:
	return {"rebirths": int(fighter.get("rebirths", 0)), "points": int(fighter.get("stat_points", 0)),
		"rebirth_level": rebirth_level, "spent": fighter.get("bonus_attributes", {}).duplicate()}


## Hook for the parent: "allocate" and "rebirth" messages. Returns null for any other message,
## "" when handled and the reason when refused.
func combat_message(peer_id: int, fighter: Dictionary, message: Dictionary, _now_ms: int) -> Variant:
	match str(message.get("op", "")):
		"allocate":
			return _allocate(peer_id, fighter, str(message.get("attribute", "")), int(message.get("amount", 1)))
		"rebirth":
			return _rebirth(peer_id, fighter)
	return null


func _allocate(peer_id: int, fighter: Dictionary, attribute: String, amount: int) -> String:
	if not NAMES.has(attribute):
		return "attribute"
	amount = clampi(amount, 1, MAX_POINTS)
	if int(fighter.get("stat_points", 0)) < amount:
		return "points"
	fighter["stat_points"] = int(fighter["stat_points"]) - amount
	var bonus: Dictionary = fighter["bonus_attributes"]
	bonus[attribute] = mini(int(bonus.get(attribute, 0)) + amount, MAX_POINTS)
	_rebuild(fighter)
	_save(fighter)
	_core.call("send", peer_id, _core.call("sheet_for", fighter))
	return ""


func _rebirth(peer_id: int, fighter: Dictionary) -> String:
	if int(fighter["level"]) < rebirth_level or int(fighter.get("rebirths", 0)) >= MAX_REBIRTHS:
		return "rebirth"
	fighter["rebirths"] = int(fighter.get("rebirths", 0)) + 1
	fighter["stat_points"] = mini(int(fighter.get("stat_points", 0)) + points_per_rebirth, MAX_POINTS)
	fighter["xp"] = 0
	fighter["dirty"] = true
	_core.call("set_level", peer_id, restart_level)
	_save(fighter)
	_core.call("send", peer_id, _core.call("sheet_for", fighter))
	_progress(peer_id, fighter)
	if _events != null and _world != null:
		# A game milestone for the activity feed, which decides whether to show it.
		_events.publish("activity.milestone", {"user": _world.user_of(peer_id), "kind": "achievement",
			"milestone": "rebirth", "value": int(fighter["rebirths"]), "title": "Rebirth %d" % int(fighter["rebirths"]), "text": "%s was reborn for the %s time." % [
			_world.name_of(peer_id), _ordinal(int(fighter["rebirths"]))]})
	return ""


## Rebuilds the stats with the new bonus, keeping life within the new maximum.
func _rebuild(fighter: Dictionary) -> void:
	fighter["stats"] = _core.call("build_stats", fighter)
	fighter["hp"] = minf(float(fighter["hp"]), float(fighter["stats"]["life"]))


func _save_key(fighter: Dictionary) -> String:
	var key := str(fighter.get("key", ""))
	return "" if key.is_empty() else "rebirth_" + key


func _save(fighter: Dictionary) -> void:
	var key := _save_key(fighter)
	if key.is_empty():
		return
	_core.call("write_saved", key, {"rebirths": int(fighter.get("rebirths", 0)), "points": int(fighter.get("stat_points", 0)),
		"spent": fighter.get("bonus_attributes", {})})
