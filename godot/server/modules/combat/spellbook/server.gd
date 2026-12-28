extends RefCounted
## Combat: Spellbook, a sub-module of `combat` that also plugs into `items`. Spells must be learned
## before they can be cast, and each spell belongs to certain classes.
##
## `spells` lists every learnable spell: {id: {"name", "classes": [...], "level", "gold"}}. A
## character learns one in two ways:
##   - from a teacher (the village Elder): `learn(peer, id, true)` checks class and level and takes
##     the gold;
##   - from a spell book (item "book_<id>", use "spell_book"): reading it checks class and level and
##     uses up the book. Books drop from monsters (`book_chance` by tier) for the player who did the
##     most damage: one their class can use and does not know yet, straight into the bag.
## What each character knows is kept with their bag (items part data "spellbook"), so it lasts.
##
## The skills part asks `skill_refusal` before every cast: a spell this list holds is refused with
## "class" for a class it is not for, or "unlearned" until it is learned. Players are told what they
## know with combat's "ready" and every snapshot ("spells"), and with {"op": "spells", "known": [...]}
## on each change.
##
## Switched off, the skills part allows every skill again (only its own class rules apply).

const Rules := preload("res://modules/combat/rules.gd")
const PART := "spellbook"
const BOOK_PREFIX := "book_"
const BOOK_USE := "spell_book"
const MAX_SPELLS := 64

## Spell id -> {"name", "classes": Array, "level": int, "gold": int}.
var spells: Dictionary = {}
var book_chance: Dictionary = {}
var rng := RandomNumberGenerator.new()
var _core: Object
var _items: Object
var _id := ""


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	_items = context["services"].get_service("items.core")
	if _core == null or _items == null:
		return "the combat and items modules must be running"
	var config: Dictionary = context["config"]
	spells.clear()
	var listed: Variant = config.get("spells", {})
	for spell_id: Variant in listed if listed is Dictionary else {}:
		var row: Variant = listed[spell_id]
		if not row is Dictionary or spells.size() >= MAX_SPELLS:
			continue
		spells[str(spell_id)] = {
			"name": str(row.get("name", spell_id)).left(40),
			"classes": (row.get("classes", []) as Array).map(func(c): return str(c)) if row.get("classes") is Array else [],
			"level": clampi(int(Rules._number(row.get("level"), 1.0)), 1, 1000),
			"gold": clampi(int(Rules._number(row.get("gold"), 0.0)), 0, 100000000),
		}
	book_chance = config.get("book_chance", {}) if config.get("book_chance") is Dictionary else {}
	rng.randomize()
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	_items.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	if _items != null:
		_items.call("remove_part", _id)
	_core = null
	_items = null


# --- what a character knows -----------------------------------------------------------

## The spells this player knows, in the order of the `spells` list.
func known(peer_id: int) -> Array:
	var record: Dictionary = _items.call("part_data", peer_id, PART)
	var learned: Array = record.get("known", []) if record.get("known") is Array else []
	return spells.keys().filter(func(spell_id): return learned.has(spell_id))


## Why this player cannot learn `spell_id` now ("" when they can): "spell" (not a spell),
## "class", "level" or "known".
func learn_refusal(peer_id: int, spell_id: String) -> String:
	if not spells.has(spell_id):
		return "spell"
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if not str(fighter.get("class", "")) in spells[spell_id]["classes"]:
		return "class"
	if int(fighter.get("level", 1)) < int(spells[spell_id]["level"]):
		return "level"
	if known(peer_id).has(spell_id):
		return "known"
	return ""


## Teaches `spell_id`, taking its gold when `pay` is set. "" on success, otherwise a reason
## (see learn_refusal, or "gold").
func learn(peer_id: int, spell_id: String, pay: bool) -> String:
	var refusal := learn_refusal(peer_id, spell_id)
	if not refusal.is_empty():
		return refusal
	var price := int(spells[spell_id]["gold"])
	if pay and price > 0 and not _items.call("take_gold", peer_id, price):
		return "gold"
	var record: Dictionary = _items.call("part_data", peer_id, PART)
	if record.is_empty() and _items.call("bag_of", peer_id).is_empty():
		return "spell"
	var learned: Array = record.get("known", []) if record.get("known") is Array else []
	learned.append(spell_id)
	record["known"] = learned
	_items.call("commit", peer_id)
	_core.call("send", peer_id, {"op": "spells", "known": known(peer_id), "learned": spell_id})
	return ""


## Every spell `class_name_text` may learn: [{"id", "name", "level", "gold", "known"}] for a teacher.
func offer_for(peer_id: int) -> Array:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	var mine := known(peer_id)
	var rows: Array = []
	for spell_id: String in spells:
		if str(fighter.get("class", "")) in spells[spell_id]["classes"]:
			rows.append({"id": spell_id, "name": spells[spell_id]["name"], "level": spells[spell_id]["level"],
				"gold": spells[spell_id]["gold"], "known": mine.has(spell_id)})
	return rows


# --- hooks ----------------------------------------------------------------------------

## Asked by the skills part before a cast: "" to allow, else the reason.
func skill_refusal(peer_id: int, fighter: Dictionary, skill: String) -> String:
	if not spells.has(skill):
		return ""
	if not str(fighter.get("class", "")) in spells[skill]["classes"]:
		return "class"
	return "" if known(peer_id).has(skill) else "unlearned"


## Hook for combat: remembers whose fighter this is, for "ready".
func combat_fighter_joining(peer_id: int, fighter: Dictionary) -> void:
	fighter["spellbook_peer"] = peer_id


## Hook for combat: the player is told which spells they know.
func combat_ready_fields(fighter: Dictionary) -> Dictionary:
	return {"spells": known(int(fighter.get("spellbook_peer", -1)))}


## Hook for combat: each snapshot carries the known spells ("spells"), so screens that list
## skills stay right even if a message was missed.
func combat_snapshot_me(fighter: Dictionary) -> Dictionary:
	return {"spells": known(int(fighter.get("spellbook_peer", -1)))}


## Hook for items: once a bag is loaded (it may come after combat's "ready"), the player is told
## which spells they know.
func items_joined(peer_id: int) -> void:
	if _core != null and _core.get("fighters").has(peer_id):
		_core.call("send", peer_id, {"op": "spells", "known": known(peer_id)})


## Hook for items: reading a spell book teaches its spell and uses the book up.
func items_use(peer_id: int, _item: Dictionary, def: Dictionary) -> Variant:
	if str(def.get("use", "")) != BOOK_USE:
		return null
	var refusal := learn(peer_id, str(def.get("teaches", "")), false)
	return true if refusal.is_empty() else refusal


## Hook for combat: a monster may drop a spell book for whoever hurt it most.
func combat_monster_killed(mob: Dictionary) -> void:
	if mob["kind"].get("no_reward", false):
		return
	var hurt_by: Dictionary = mob.get("hurt_by", {})
	var top := -1
	for peer_id: int in hurt_by:
		if top == -1 or float(hurt_by[peer_id]) > float(hurt_by[top]):
			top = peer_id
	if top == -1:
		return
	var tier := str(mob["kind"].get("tier", "regular"))
	if rng.randf() >= clampf(Rules._number(book_chance.get(tier, book_chance.get("regular", 0.0)), 0.0), 0.0, 1.0):
		return
	var wanted: Array = offer_for(top).filter(func(row): return not row["known"]).map(func(row): return row["id"])
	if wanted.is_empty():
		return
	var spell_id: String = wanted[rng.randi_range(0, wanted.size() - 1)]
	if int(_items.call("add_item", top, BOOK_PREFIX + spell_id, 1)) > 0:
		_items.call("send_to", top, {"op": "picked", "name": "Spell Book: " + str(spells[spell_id]["name"])})
