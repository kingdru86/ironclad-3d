extends RefCounted
## Combat: Roaming, a sub-module of `combat`. A monster with nobody to chase wanders around its
## home instead of standing still: it picks a spot within its roam distance, walks there at a
## share of its speed, waits a few seconds, and picks another. A spawn group's "roam" sets the
## distance for its monsters (0 keeps them still); otherwise `roam_m`. Spots are always outside
## the town, and inside the monster's leash so it never gives up a chase just from wandering.
## It stores nothing. Switched off, monsters stand at home until someone comes near.
##
## Wandering is in straight lines over open ground: the server has no map of walls or trees.

const Rules := preload("res://modules/combat/rules.gd")
## A roam spot is kept this far inside the leash.
const LEASH_MARGIN := 0.8
const ARRIVED_M := 0.4

var roam_m := 14.0
var walk_share := 0.35
var pause_min := 2.0
var pause_max := 6.0
var rng := RandomNumberGenerator.new()
var _core: Object
var _id := ""


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	var config: Dictionary = context["config"]
	roam_m = clampf(Rules._number(config.get("roam_m"), 14.0), 0.0, 200.0)
	walk_share = clampf(Rules._number(config.get("walk_share"), 0.35), 0.05, 1.0)
	var pause: Variant = config.get("pause_seconds", [2.0, 6.0])
	if typeof(pause) == TYPE_ARRAY and pause.size() == 2 and Rules._numbers(pause):
		pause_min = clampf(float(pause[0]), 0.0, 120.0)
		pause_max = clampf(float(pause[1]), pause_min, 120.0)
	rng.randomize()
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## Hook for the parent: `mob` is alive and has nobody to chase.
func combat_mob_idle(mob: Dictionary, delta: float, now_ms: int) -> void:
	var reach := reach_of(mob)
	if reach <= 0.0:
		return
	var wander: Dictionary = mob.get("wander", {})
	if wander.is_empty():
		wander = {"to": null, "rest_until": now_ms + int(rng.randf_range(pause_min, pause_max) * 1000.0)}
		mob["wander"] = wander
	if wander["to"] == null:
		if now_ms >= int(wander["rest_until"]):
			wander["to"] = spot(mob, reach)
		return
	var to: Vector3 = wander["to"]
	var step := float(mob["kind"]["speed"]) * walk_share * delta
	var gap := Vector2(to.x - mob["p"].x, to.z - mob["p"].z).length()
	if gap <= maxf(ARRIVED_M, step):
		mob["p"] = to
		wander["to"] = null
		wander["rest_until"] = now_ms + int(rng.randf_range(pause_min, pause_max) * 1000.0)
		return
	mob["p"] = mob["p"] + (to - mob["p"]) * (step / gap)


## How far from home `mob` may wander: its group's "roam", else `roam_m`, inside its leash.
func reach_of(mob: Dictionary) -> float:
	var own := float(mob.get("roam", -1.0))
	var wanted := own if own >= 0.0 else roam_m
	return minf(wanted, float(mob["kind"].get("leash", wanted)) * LEASH_MARGIN)


## A random spot within `reach` of home and outside the town (home itself if none is found).
func spot(mob: Dictionary, reach: float) -> Vector3:
	var home: Vector3 = mob["home"]
	for attempt in 8:
		var angle := rng.randf() * TAU
		var distance := sqrt(rng.randf()) * reach
		var at := home + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		if not _core.call("in_safe_zone", at):
			return at
	return home
