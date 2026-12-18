extends RefCounted
## Combat parent rules: how one attack resolves, mitigation, dodge, level scaling of life and
## damage, and monster definitions. Pure functions with no networking or storage, so they are
## tested on their own. Classes, critical strikes, attack speed and progression are
## sub-modules (combat/classes, combat/critical, combat/attack-speed, combat/progression) that
## plug into the parent; their rules live in their own folders.
##
## Formulas, adapted from docs/design-reference/BALANCE.md:
##   - Level multiplier for life and damage: 1 + (level - 1) x 0.004.
##   - Mitigation: physical damage is reduced by armor, every other type by resistance, each
##     min(MAX_MITIGATION, value / (value + 600 + attacker level x 10)).
##   - Dodge is rolled first (capped at MAX_DODGE): a dodged attack does nothing.
##   - Hit modifiers (such as critical strikes) may then change each landed hit.
##   - Every hit that lands deals at least 1.
## A swing makes `hits` separate rolls (the Trojan's two one-handed weapons strike twice).

const MAX_MITIGATION := 0.85
const MAX_DODGE := 0.5
## Damage types. "physical" is reduced by armor; every other type by resistance. The five realms
## are what combat-defense and combat-damage give their own resistance and power to.
const REALMS := ["fire", "cold", "lightning", "poison", "shadow"]
const DAMAGE_TYPES := ["physical", "magic", "fire", "cold", "lightning", "poison", "shadow"]
## Enemy tiers a monster may declare. Progression reads them as reward multipliers; the parent
## only checks that a monster names a known tier.
const TIERS := {"regular": 1.0, "elite": 1.25, "enhanced": 1.5, "boss": 2.0, "uber": 3.0, "world": 4.0}


## A copy of `base` at `level`: life and damage multiplied by the level multiplier.
static func scaled(base: Dictionary, level: int) -> Dictionary:
	var stats: Dictionary = base.duplicate(true)
	var multiplier: float = level_multiplier(level)
	stats["level"] = maxi(level, 1)
	stats["life"] = int(round(float(base["life"]) * multiplier))
	stats["damage"] = [float(base["damage"][0]) * multiplier, float(base["damage"][1]) * multiplier]
	return stats


static func level_multiplier(level: int) -> float:
	return 1.0 + (maxi(level, 1) - 1) * 0.004


## The share of incoming damage of `damage_type` that `defender` blocks, against an
## attacker of `attacker_level`.
static func mitigation(defender: Dictionary, damage_type: String, attacker_level: int) -> float:
	var value: float = float(defender.get("armor" if damage_type == "physical" else "resistance", 0.0))
	if value <= 0.0:
		return 0.0
	return minf(MAX_MITIGATION, value / (value + 600.0 + maxi(attacker_level, 1) * 10.0))


## Resolves one swing of `attacker` against `defender`. `rng` makes it repeatable in tests.
## `modifiers` are objects with `combat_modify_hit(attacker, defender, hit, rng)`, called in
## order for every hit that was not dodged; they may change `hit["amount"]` (a float before
## rounding) and set `hit["crit"]`. `hit["type"]` is the damage type and `hit["reduce"]` the share of
## damage that got through mitigation (so a modifier that adds raw damage can mitigate it too).
## `mitigator` (an object with `combat_mitigation(defender, type, attacker_level) -> float`, the share of
## damage blocked) replaces the parent's own armor/resistance formula when given.
## Returns {"amount": total damage, "hits": [{"amount", "crit", "dodged", "lucky"}, ...]}; `lucky` is
## true when a part rolled a lucky hit, for effect parts to read (the client message does not carry it).
static func resolve(attacker: Dictionary, defender: Dictionary, rng: RandomNumberGenerator, modifiers: Array = [], mitigator: Object = null) -> Dictionary:
	var total: int = 0
	var hits: Array = []
	var damage_type: String = str(attacker.get("type", "physical"))
	var attacker_level: int = int(attacker.get("level", 1))
	var blocked: float = mitigation(defender, damage_type, attacker_level) if mitigator == null \
		else float(mitigator.call("combat_mitigation", defender, damage_type, attacker_level))
	var reduce: float = 1.0 - clampf(blocked, 0.0, 0.95)
	for _swing in maxi(int(attacker.get("hits", 1)), 1):
		if rng.randf() < minf(float(defender.get("dodge", 0.0)), MAX_DODGE):
			hits.append({"amount": 0, "crit": false, "dodged": true})
			continue
		var low: float = float(attacker["damage"][0])
		var high: float = float(attacker["damage"][1])
		var hit: Dictionary = {"amount": rng.randf_range(minf(low, high), maxf(low, high)) * reduce, "crit": false, "type": damage_type, "reduce": reduce}
		for modifier: Object in modifiers:
			modifier.call("combat_modify_hit", attacker, defender, hit, rng)
		var dealt: int = maxi(int(round(float(hit["amount"]))), 1)
		total += dealt
		hits.append({"amount": dealt, "crit": bool(hit["crit"]), "dodged": false, "lucky": bool(hit.get("lucky", false))})
	return {"amount": total, "hits": hits}


## A monster definition from settings, checked and filled in. Returns {} when it is unusable.
static func monster_kind(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var damage: Variant = raw.get("damage")
	if typeof(damage) != TYPE_ARRAY or damage.size() != 2 or not _numbers(damage):
		return {}
	var kind := {
		"name": str(raw.get("name", "Monster")).substr(0, 32),
		"life": clampi(int(_number(raw.get("life"), 100.0)), 1, 1000000),
		"armor": clampf(_number(raw.get("armor"), 0.0), 0.0, 100000.0),
		"resistance": clampf(_number(raw.get("resistance"), 0.0), 0.0, 100000.0),
		"damage": [maxf(float(damage[0]), 0.0), maxf(float(damage[1]), 0.0)],
		"type": str(raw.get("type", "physical")) if DAMAGE_TYPES.has(str(raw.get("type", "physical"))) else "physical",
		"hits": clampi(int(_number(raw.get("hits"), 1.0)), 1, 5),
		"range": clampf(_number(raw.get("range"), 2.0), 0.5, 50.0),
		"interval": clampf(_number(raw.get("interval"), 1.5), 0.2, 30.0),
		"crit": clampf(_number(raw.get("crit"), 0.0), 0.0, 1.0),
		"dodge": clampf(_number(raw.get("dodge"), 0.0), 0.0, 1.0),
		"aggro": clampf(_number(raw.get("aggro"), 12.0), 0.0, 200.0),
		"leash": clampf(_number(raw.get("leash"), 40.0), 1.0, 1000.0),
		"speed": clampf(_number(raw.get("speed"), 4.0), 0.0, 50.0),
		"respawn": clampf(_number(raw.get("respawn"), 20.0), 1.0, 86400.0),
		"level": clampi(int(_number(raw.get("level"), 1.0)), 1, 1000),
		"tier": str(raw.get("tier", "regular")) if TIERS.has(str(raw.get("tier", "regular"))) else "regular",
	}
	return scaled(kind, kind["level"])


## True when every entry of `values` is a finite int or float.
static func _numbers(values: Array) -> bool:
	for value: Variant in values:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			return false
	return true


## `value` as a float, or `fallback` when it is not a finite number.
static func _number(value: Variant, fallback: float) -> float:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
		return fallback
	return float(value)
