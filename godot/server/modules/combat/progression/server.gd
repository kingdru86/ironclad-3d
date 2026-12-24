extends RefCounted
## Combat: Progression, a sub-module of `combat`. Experience, levels and saving them.
##
##   - Killing a monster gives XP to every player who damaged it, split by damage dealt
##     (rules.gd `kill_xp`, scaled by `kill_xp_share`). Reaching a new level asks the parent
##     to rescale the class stats, refill life and announce it. Level cap 140.
##   - Level and XP are saved per character every `save_seconds` while they change, when the
##     player leaves and when combat stops. The saves live in the parent's document store
##     (namespace "combat", one document per world character key: {"level", "xp"}), so they
##     are the same documents combat 0.1 wrote and nothing moves.
##   - The same character rejoining under a new peer id before the old one is dropped takes
##     over the live progress instead of an older save.
##
## When a module provides the "game.rates" service (game versions), each player's share is
## multiplied by its xp_rate(peer_id); without one every rate is 1.
##
## Every 10th level and the cap publish "activity.milestone" for the activity feed.
##
## Switched off, everyone fights at level 1, "ready" reports xp 0 and next 0, no "xp" or
## "level" messages are sent, and saved progress is left untouched until it is switched on.
## Players who joined while it was off load their saved progress when they next join; until
## then they earn XP from level 1 and nothing of it is saved, so their save is not overwritten.

const Progress := preload("res://modules/combat/progression/rules.gd")
const ParentRules := preload("res://modules/combat/rules.gd")

var xp_base: float = 100.0
var xp_exponent: float = 1.5
var kill_xp_share: float = 0.25
var save_seconds: float = 20.0
## Levels that count as milestones for the activity feed: every MILESTONE_EVERY, and the cap.
const MILESTONE_EVERY := 10
var _events
var _services
var _core: Object
var _world: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
	var config: Dictionary = context["config"]
	xp_base = clampf(ParentRules._number(config.get("xp_base"), 100.0), 1.0, 1e9)
	xp_exponent = clampf(ParentRules._number(config.get("xp_exponent"), 1.5), 0.0, 4.0)
	kill_xp_share = clampf(ParentRules._number(config.get("kill_xp_share"), 0.25), 0.0, 100.0)
	save_seconds = clampf(ParentRules._number(config.get("save_seconds"), 20.0), 1.0, 3600.0)
	_services = context["services"]
	_events = context.get("events")
	_core = _services.get_service("combat.core")
	_world = _services.get_service("world.players")
	if _core == null or _world == null:
		return "the combat module and world.players are required"
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core == null:
		return
	_save_all()
	_core.call("remove_part", _id)
	_core = null


# --- hooks for the parent ----------------------------------------------------

## Loads the saved level and XP of the character `peer_id` plays into `fighter`.
func combat_fighter_joining(peer_id: int, fighter: Dictionary) -> void:
	_load_level(peer_id, fighter)
	_progress(peer_id, int(fighter["level"]))


## Sets the joining fighter's level and XP: from a fighter of the same character still in the
## world, else from its save, else level 1.
func _load_level(peer_id: int, fighter: Dictionary) -> void:
	var key: String = str(_world.call("key_of", peer_id))
	fighter["key"] = key
	fighter["level"] = 1
	fighter["xp"] = 0
	fighter["dirty"] = false
	fighter["saved_ms"] = 0
	if key.is_empty():
		return
	var fighters: Dictionary = _core.get("fighters")
	for other_id: int in fighters.keys():
		var other: Dictionary = fighters[other_id]
		if other_id != peer_id and str(other.get("key", "")) == key:
			fighter["level"] = int(other.get("level", 1))
			fighter["xp"] = int(other.get("xp", 0))
			_save(other, 0)
			_core.call("forget_fighter", other_id)
			return
	if _core.get("documents") == null:
		return
	var saved: Dictionary = _core.call("read_saved", key)
	if not saved.is_empty():
		fighter["level"] = clampi(int(ParentRules._number(saved.get("level"), 1.0)), 1, Progress.MAX_LEVEL)
		fighter["xp"] = clampi(int(ParentRules._number(saved.get("xp"), 0.0)), 0,
			maxi(Progress.xp_to_next(fighter["level"], xp_base, xp_exponent) - 1, 0))


## Adds the XP fields to "ready".
func combat_ready_fields(fighter: Dictionary) -> Dictionary:
	return {"xp": int(fighter.get("xp", 0)), "next": Progress.xp_to_next(int(fighter["level"]), xp_base, xp_exponent)}


func combat_fighter_leaving(_peer_id: int, fighter: Dictionary) -> void:
	_save(fighter, Time.get_ticks_msec())


## Shares a dead monster's XP among the players who damaged it, by damage dealt.
func combat_monster_killed(mob: Dictionary) -> void:
	if mob["kind"].get("no_reward", false):
		return  # town guards and the like give nothing
	var hurt_by: Dictionary = mob["hurt_by"]
	var total: float = 0.0
	for peer_id: int in hurt_by:
		total += float(hurt_by[peer_id])
	if total <= 0.0:
		return
	var fighters: Dictionary = _core.get("fighters")
	for peer_id: int in hurt_by:
		var fighter: Dictionary = fighters.get(peer_id, {})
		if fighter.is_empty():
			continue
		var full: float = Progress.kill_xp(int(fighter["level"]), int(mob["kind"]["level"]), str(mob["kind"]["tier"]),
			kill_xp_share, xp_base, xp_exponent)
		if full > 0.0:
			grant_xp(peer_id, maxi(int(round(full * float(hurt_by[peer_id]) / total * _xp_rate(peer_id))), 1))


## The optional "game.rates" multiplier for `peer_id` (looked up each time, so it follows that
## module being switched on or off); 1 without it.
func _xp_rate(peer_id: int) -> float:
	var rates: Object = _services.get_service("game.rates") if _services != null else null
	return clampf(float(rates.call("xp_rate", peer_id)), 0.0, 10.0) if rates != null else 1.0


## Saves changed progress at most every `save_seconds`. A failed write stays pending.
func combat_tick(now_ms: int) -> void:
	var fighters: Dictionary = _core.get("fighters")
	for fighter: Dictionary in fighters.values():
		if fighter.get("dirty", false) and now_ms - int(fighter.get("saved_ms", 0)) >= save_seconds * 1000.0:
			_save(fighter, now_ms)


func combat_parent_stopping() -> void:
	_save_all()


# --- progression -------------------------------------------------------------

## Adds `gain` XP to `peer_id` and tells it; on a new level the parent rescales its stats,
## refills its life and tells everyone nearby.
func grant_xp(peer_id: int, gain: int) -> void:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty() or gain <= 0:
		return
	var before: int = int(fighter["level"])
	var result: Dictionary = Progress.add_xp(before, int(fighter.get("xp", 0)), gain, xp_base, xp_exponent)
	fighter["xp"] = result["xp"]
	fighter["dirty"] = true
	_core.call("send", peer_id, {"op": "xp", "gain": gain, "level": result["level"], "xp": result["xp"],
		"next": Progress.xp_to_next(result["level"], xp_base, xp_exponent)})
	if int(result["level"]) != before:
		_core.call("set_level", peer_id, int(result["level"]))
		_milestone(peer_id, before, int(result["level"]))
		_progress(peer_id, int(result["level"]))


## "combat.progress" {user, key, level}: a character's level when it joins and when it changes,
## for modules that show it (identity).
func _progress(peer_id: int, level: int) -> void:
	if _events != null:
		_events.publish("combat.progress", {"user": _world.user_of(peer_id), "key": _world.key_of(peer_id), "level": level})


## Every 10th level (and the cap) is a game milestone others may see in the activity feed:
## "activity.milestone" {user, kind "progression", title, text}. The feed decides whether to show it.
func _milestone(peer_id: int, before: int, after: int) -> void:
	var reached := after if after == Progress.MAX_LEVEL else int(after / MILESTONE_EVERY) * MILESTONE_EVERY
	if _events == null or reached <= before or reached < MILESTONE_EVERY:
		return
	var name: String = _world.name_of(peer_id)
	_events.publish("activity.milestone", {"user": _world.user_of(peer_id), "kind": "progression",
		"milestone": "level", "value": reached, "title": "Reached level %d" % reached, "text": "%s the %s reached level %d." % [name, _world.class_of(peer_id), reached]})


func _save_all() -> void:
	var fighters: Dictionary = _core.get("fighters")
	for fighter: Dictionary in fighters.values():
		_save(fighter, 0)


## Writes a fighter's level and XP when they changed. Kept dirty to retry when the write fails.
func _save(fighter: Dictionary, now_ms: int) -> void:
	if not fighter.get("dirty", false) or _core.get("documents") == null or str(fighter.get("key", "")).is_empty():
		return
	fighter["saved_ms"] = now_ms
	if _core.call("write_saved", fighter["key"], {"level": fighter["level"], "xp": fighter["xp"]}):
		fighter["dirty"] = false
