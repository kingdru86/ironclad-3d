extends RefCounted
## Combat: Skills, a sub-module of `combat`. The three skills and three passives of the original
## IRONCLAD, in real time. A client asks with {"op": "skill", "id": ..., "target": monster id}; a
## refusal comes back as a "denied" message with the reason ("skill", "dead", "cooldown", "energy",
## "target", "safe" or "range"), and a success as {"op": "skill", "id", "cooldown": seconds, ...}.
## Everyone near the caster, the caster included, is also told what to show:
## {"op": "cast", "id", "src": "p<peer>", "dst": "m<monster>" or the caster, "level"}. The level is
## the character's level in that skill (`fighter["skill_levels"]`), 1 until skills can be raised.
##   shock_burst   (12s) lightning hit on a monster in weapon range for damage x (0.65 + 0.006 a
##                 Intelligence point); shocks and makes the monster vulnerable
##   repair_pulse  (12s) heals max life x (0.12 + 0.0015 a Willpower point) x healing, and purges one
##                 harmful status
##   phase_drive   (10s) for 4s purges control effects, adds dodge (0.2% a Dexterity point, up to 18%)
##                 and a x1.25 speed_scale row for the world module to read
## Cooldowns are cut by `cooldown_reduction` (up to 50%). Each skill spends Energy when combat-energy is
## running (cut by `cost_reduction`, up to 50%, never under 1); without it skills are free. The Energy
## costs are this port's own numbers: the original design does not give them.
## Passives come from `fighter["passives"]`: a joining player starts with their class's one from the
## `class_passives` setting (this port's own pairing, change it freely), and `set_passives` changes them: assault_calibration +8% damage,
## reactive_armor armor x1.12 and +5% damage reduction, evasion_matrix +6% dodge and speed_scale x1.06.
## They are added when stats are built, so add this part after combat-attributes.
## Shock Burst's statuses, and the purges, only happen while combat-statuses is running.
##
## Before a cast, any part with `skill_refusal(peer_id, fighter, skill) -> String` may refuse it
## (combat-spellbook: a spell not learned yet, or not for this class).
##
## Switched off, there are no skills or passives.

const SKILLS := {
	"shock_burst": {"cooldown": 12.0, "cost": 25.0},
	"repair_pulse": {"cooldown": 12.0, "cost": 30.0},
	"phase_drive": {"cooldown": 10.0, "cost": 20.0},
	"thunder": {"cooldown": 2.5, "cost": 20.0},
	"heal": {"cooldown": 3.0, "cost": 25.0},
}
## Class spells: only the classes listed in the `class_spells` setting may cast them.
##   thunder (Sorcerer)  a lightning bolt on a monster up to THUNDER_REACH away, whatever is held:
##                       (THUNDER_BASE + THUNDER_PER_LEVEL a level) x (1 + 1% an Intelligence point)
##   heal    (Cleric)    heals max life x (HEAL_BASE + HEAL_PER_WILLPOWER a Willpower point) x healing
const SPELLS := ["thunder", "heal"]
const THUNDER_REACH: float = 14.0
const THUNDER_BASE: float = 20.0
const THUNDER_PER_LEVEL: float = 4.0
const HEAL_BASE: float = 0.22
const HEAL_PER_WILLPOWER: float = 0.002
const PASSIVES := ["assault_calibration", "reactive_armor", "evasion_matrix"]
const SHOCK_BASE: float = 0.65
const SHOCK_PER_INTELLIGENCE: float = 0.006
const REPAIR_BASE: float = 0.12
const REPAIR_PER_WILLPOWER: float = 0.0015
const PHASE_SECONDS: float = 4.0
const PHASE_DODGE_PER_DEXTERITY: float = 0.002
const PHASE_MAX_DODGE: float = 0.18
const PHASE_SPEED: float = 1.25
const MAX_REDUCTION: float = 0.5
const ASSAULT_DAMAGE: float = 1.08
const REACTIVE_ARMOR: float = 1.12
const REACTIVE_REDUCTION: float = 0.05
const EVASION_DODGE: float = 0.06
const EVASION_SPEED: float = 1.06

var _core: Object
var _id: String = ""
## Class name -> the passive that class starts with (setting `class_passives`).
var _class_passives: Dictionary = {}
## Spell id -> the classes that may cast it (setting `class_spells`).
var _class_spells: Dictionary = {}


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	_id = str(context["id"])
	var chosen: Variant = context["config"].get("class_passives", {})
	_class_passives = chosen if chosen is Dictionary else {}
	var spells: Variant = context["config"].get("class_spells", {})
	_class_spells = spells if spells is Dictionary else {}
	_core.call("add_part", _id, self)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## Chooses `ids` (known passives, no repeats) as a player's passives and rebuilds their stats.
## Returns false for an unknown player or passive.
func set_passives(peer_id: int, ids: Array) -> bool:
	var fighter: Dictionary = _core.get("fighters").get(peer_id, {})
	if fighter.is_empty():
		return false
	var chosen: Array = []
	for passive: Variant in ids:
		if not PASSIVES.has(passive):
			return false
		if not chosen.has(passive):
			chosen.append(passive)
	fighter["passives"] = chosen
	fighter["stats"] = _core.call("build_stats", fighter)
	fighter["hp"] = minf(float(fighter["hp"]), float(fighter["stats"]["life"]))
	return true


## Hook for the parent: a joining player gets their class's passive (see `class_passives`) and nothing
## is cooling down.
func combat_fighter_joining(_peer_id: int, fighter: Dictionary) -> void:
	var chosen: Variant = _class_passives.get(str(fighter.get("class", "")))
	fighter["passives"] = [chosen] if PASSIVES.has(chosen) else []
	fighter["skill_ready"] = {}


## Hook for the parent: the snapshot lists passives ("passives") and seconds left on each cooldown ("cd").
func combat_snapshot_me(fighter: Dictionary) -> Dictionary:
	var cooling: Dictionary = {}
	var now_ms: int = Time.get_ticks_msec()
	for skill: String in fighter.get("skill_ready", {}):
		var left: float = float(int(fighter["skill_ready"][skill]) - now_ms) / 1000.0
		if left > 0.0:
			cooling[skill] = snappedf(left, 0.1)
	return {"passives": fighter.get("passives", []), "cd": cooling}


## Hook for the parent: passives change the fresh stat block. A stat rebuild also ends Phase Drive,
## whose changes were in the old block.
func combat_stats(stats: Dictionary, fighter: Dictionary) -> void:
	fighter.erase("phase")
	var passives: Array = fighter.get("passives", [])
	if passives.has("assault_calibration") and stats.get("damage") is Array:
		stats["damage"] = [float(stats["damage"][0]) * ASSAULT_DAMAGE, float(stats["damage"][1]) * ASSAULT_DAMAGE]
	if passives.has("reactive_armor"):
		stats["armor"] = float(stats.get("armor", 0.0)) * REACTIVE_ARMOR
		stats["damage_reduction"] = float(stats.get("damage_reduction", 0.0)) + REACTIVE_REDUCTION
	if passives.has("evasion_matrix"):
		stats["dodge"] = float(stats.get("dodge", 0.0)) + EVASION_DODGE
		stats["speed_scale"] = float(stats.get("speed_scale", 1.0)) * EVASION_SPEED


## Hook for the parent: a "skill" message. Returns null for any other message.
func combat_message(peer_id: int, fighter: Dictionary, message: Dictionary, now_ms: int) -> Variant:
	if message.get("op", "") != "skill":
		return null
	var skill: String = str(message.get("id", ""))
	if not SKILLS.has(skill):
		return "skill"
	if fighter["dead_ms"] != 0:
		return "dead"
	var ready: Dictionary = fighter["skill_ready"]
	if now_ms < int(ready.get(skill, 0)):
		return "cooldown"
	if skill in SPELLS and not str(fighter.get("class", "")) in _class_spells.get(skill, []):
		return "class"
	# Other parts may refuse a skill (the spellbook: not learned, or not for this class).
	for part: Object in _core.get("parts").values():
		if part != self and part.has_method("skill_refusal"):
			var refusal: String = part.call("skill_refusal", peer_id, fighter, skill)
			if not refusal.is_empty():
				return refusal
	var mob: Dictionary = {}
	if skill in ["shock_burst", "thunder"]:
		var aimed: Variant = _core.call("aim", peer_id, message.get("target"), THUNDER_REACH if skill == "thunder" else -1.0)
		if aimed is String:
			return aimed
		mob = aimed
	var cost: float = maxf(float(SKILLS[skill]["cost"]) * (1.0 - _cut(fighter["stats"], "cost_reduction")), 1.0)
	if fighter.has("energy"):
		if float(fighter["energy"]) < cost:
			return "energy"
		fighter["energy"] = float(fighter["energy"]) - cost
	var cooldown: float = float(SKILLS[skill]["cooldown"]) * (1.0 - _cut(fighter["stats"], "cooldown_reduction"))
	ready[skill] = now_ms + int(cooldown * 1000.0)
	var report: Dictionary = {"op": "skill", "id": skill, "cooldown": cooldown}
	match skill:
		"shock_burst":
			_shock_burst(peer_id, fighter, mob, now_ms)
		"repair_pulse":
			report["healed"] = int(round(_repair_pulse(peer_id, fighter)))
		"phase_drive":
			_phase_drive(fighter, now_ms)
		"thunder":
			_thunder(peer_id, fighter, mob, now_ms)
		"heal":
			report["healed"] = int(round(_heal(peer_id, fighter)))
	_core.call("send", peer_id, report)
	var levels: Dictionary = fighter.get("skill_levels", {})
	_core.call("broadcast_from", peer_id, {"op": "cast", "id": skill, "src": "p%d" % peer_id,
		"dst": "m%d" % int(mob["id"]) if not mob.is_empty() else "p%d" % peer_id, "level": int(levels.get(skill, 1))})
	return ""


## Hook for the parent: Phase Drive wears off.
func combat_tick(now_ms: int) -> void:
	for fighter: Dictionary in _core.get("fighters").values():
		var phase: Dictionary = fighter.get("phase", {})
		if not phase.is_empty() and now_ms >= int(phase["until"]):
			var stats: Dictionary = fighter["stats"]
			stats["dodge"] = maxf(float(stats.get("dodge", 0.0)) - float(phase["dodge"]), 0.0)
			stats["speed_scale"] = float(stats.get("speed_scale", 1.0)) / PHASE_SPEED
			fighter.erase("phase")


func _shock_burst(peer_id: int, fighter: Dictionary, mob: Dictionary, now_ms: int) -> void:
	var stats: Dictionary = fighter["stats"]
	var power: float = SHOCK_BASE + _attribute(fighter, "intelligence") * SHOCK_PER_INTELLIGENCE
	var middle: float = (float(stats["damage"][0]) + float(stats["damage"][1])) / 2.0 * power
	var strike: Dictionary = stats.duplicate()
	strike["damage"] = [middle, middle]
	strike["type"] = "lightning"
	strike["hits"] = 1
	_core.call("strike", peer_id, mob, strike, now_ms)
	var statuses: Variant = _statuses()
	if statuses != null and mob["dead_ms"] == 0:
		statuses.afflict_mob(mob["id"], "shocked", 0.0, 0.0, peer_id)
		statuses.afflict_mob(mob["id"], "vulnerable", 0.0, 0.0, peer_id)


func _repair_pulse(peer_id: int, fighter: Dictionary) -> float:
	var stats: Dictionary = fighter["stats"]
	var share: float = REPAIR_BASE + _attribute(fighter, "willpower") * REPAIR_PER_WILLPOWER
	var healed: float = _core.call("heal_player", peer_id, float(stats["life"]) * share * maxf(float(stats.get("heal", 1.0)), 0.0))
	var statuses: Variant = _statuses()
	if statuses != null:
		statuses.purge(stats, 1)
	return healed


func _thunder(peer_id: int, fighter: Dictionary, mob: Dictionary, now_ms: int) -> void:
	var power: float = (THUNDER_BASE + THUNDER_PER_LEVEL * float(fighter.get("level", 1))) * (1.0 + _attribute(fighter, "intelligence") * 0.01)
	var bolt: Dictionary = fighter["stats"].duplicate()
	bolt["damage"] = [power * 0.85, power * 1.15]
	bolt["type"] = "lightning"
	bolt["hits"] = 1
	_core.call("strike", peer_id, mob, bolt, now_ms)
	var statuses: Variant = _statuses()
	if statuses != null and mob["dead_ms"] == 0:
		statuses.afflict_mob(mob["id"], "shocked", 0.0, 0.0, peer_id)


func _heal(peer_id: int, fighter: Dictionary) -> float:
	var stats: Dictionary = fighter["stats"]
	var share: float = HEAL_BASE + _attribute(fighter, "willpower") * HEAL_PER_WILLPOWER
	return _core.call("heal_player", peer_id, float(stats["life"]) * share * maxf(float(stats.get("heal", 1.0)), 0.0))


func _phase_drive(fighter: Dictionary, now_ms: int) -> void:
	var stats: Dictionary = fighter["stats"]
	var statuses: Variant = _statuses()
	if statuses != null:
		statuses.purge_control(stats)
	if fighter.has("phase"):
		fighter["phase"]["until"] = now_ms + int(PHASE_SECONDS * 1000.0)
		return
	var dodge: float = minf(_attribute(fighter, "dexterity") * PHASE_DODGE_PER_DEXTERITY, PHASE_MAX_DODGE)
	stats["dodge"] = float(stats.get("dodge", 0.0)) + dodge
	stats["speed_scale"] = float(stats.get("speed_scale", 1.0)) * PHASE_SPEED
	fighter["phase"] = {"until": now_ms + int(PHASE_SECONDS * 1000.0), "dodge": dodge}


## The statuses part, or null while it is not running.
func _statuses() -> Variant:
	return _core.get("parts").get("combat-statuses")


static func _attribute(fighter: Dictionary, name: String) -> float:
	return maxf(float(fighter.get("attributes", {}).get(name, 0.0)), 0.0)


static func _cut(stats: Dictionary, row: String) -> float:
	return clampf(float(stats.get(row, 0.0)), 0.0, MAX_REDUCTION)
