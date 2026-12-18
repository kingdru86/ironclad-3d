extends RefCounted
## Combat: Attack Speed, a sub-module of `combat`. A player may swing again `interval` seconds
## (from its stat block) after its last accepted attack. Attacks that arrive up to `grace_ms`
## early still count, so network jitter does not eat a player's swings. Stores nothing.
##
## Switched off, the parent lets every player swing every `base_swing_seconds`, with no grace.
## Monsters always use their own `interval`; this module only paces players.

## The swing interval is never shorter than this, whatever a stat block says.
const MIN_INTERVAL: float = 0.2
const MAX_GRACE_MS: int = 500

var grace_ms: int = 100
var _core: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
	var config: Dictionary = context["config"]
	grace_ms = int(config.get("grace_ms", 100))
	if grace_ms < 0 or grace_ms > MAX_GRACE_MS:
		return "grace_ms must be between 0 and %d" % MAX_GRACE_MS
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## Hook for the parent: seconds between two swings of `fighter`.
func combat_swing_seconds(fighter: Dictionary) -> float:
	return maxf(float(fighter["stats"].get("interval", 1.2)), MIN_INTERVAL)


## Hook for the parent: how early an attack may arrive, in milliseconds.
func combat_swing_grace_ms() -> int:
	return grace_ms
