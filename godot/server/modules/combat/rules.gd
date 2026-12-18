extends RefCounted
## Combat rules: class and monster stat blocks and how one attack resolves. Pure functions
## with no networking or storage, so they are tested on their own and reused by later
## modules (abilities, PvP, equipment).
##
## Formulas, adapted from docs/design-reference/BALANCE.md:
##   - Level multiplier for life and damage: 1 + (level - 1) x 0.004.
##   - Mitigation: physical damage is reduced by armor, magic damage by resistance, each
##     min(MAX_MITIGATION, value / (value + 600 + attacker level x 10)).
##   - Dodge is rolled first (capped at MAX_DODGE): a dodged attack does nothing.
##   - Critical chance is capped at MAX_CRIT; a critical hit deals CRIT_MULTIPLIER x damage.
##   - Every hit that lands deals at least 1.
## A swing makes `hits` separate rolls (the Trojan's two one-handed weapons strike twice).

const MAX_MITIGATION := 0.85
const MAX_CRIT := 0.75
const MAX_DODGE := 0.5
const CRIT_MULTIPLIER := 1.5

## The master-plan classes (docs/MASTER-DEVELOPMENT.md). `range` is metres measured on the
## ground plane, `interval` is seconds between swings, `damage` is per hit before mitigation.
const CLASSES := {
	"Warrior": {"life": 260, "armor": 220, "resistance": 60, "damage": [22, 30], "type": "physical", "hits": 1,
		"range": 2.5, "interval": 1.2, "crit": 0.05, "dodge": 0.03},
	"Trojan": {"life": 220, "armor": 160, "resistance": 50, "damage": [9, 13], "type": "physical", "hits": 2,
		"range": 2.5, "interval": 0.9, "crit": 0.08, "dodge": 0.05},
	"Archer": {"life": 170, "armor": 90, "resistance": 70, "damage": [18, 24], "type": "physical", "hits": 1,
		"range": 22.0, "interval": 1.1, "crit": 0.10, "dodge": 0.08},
	"Mage": {"life": 150, "armor": 60, "resistance": 140, "damage": [26, 34], "type": "magic", "hits": 1,
		"range": 18.0, "interval": 1.6, "crit": 0.07, "dodge": 0.03},
	"Paladin": {"life": 240, "armor": 200, "resistance": 120, "damage": [18, 24], "type": "physical", "hits": 1,
		"range": 2.5, "interval": 1.3, "crit": 0.05, "dodge": 0.02},
	"Assassin": {"life": 175, "armor": 100, "resistance": 60, "damage": [16, 22], "type": "physical", "hits": 1,
		"range": 2.5, "interval": 0.8, "crit": 0.18, "dodge": 0.12},
}
## Characters whose class is not listed fight as this class.
const DEFAULT_CLASS := "Warrior"

## Progression (docs/design-reference/BALANCE.md): level cap 140; level costs from 70 on
## grow 6% per level from the level-69 cost. Kill rewards are a falling fraction of the
## player's next-level cost, times the enemy tier.
const MAX_LEVEL := 140
const TEMPLATE_LEVELS := 69
const LATE_GROWTH := 1.06
const TIERS := {"regular": 1.0, "elite": 1.25, "enhanced": 1.5, "boss": 2.0, "uber": 3.0, "world": 4.0}


## The stat block of a class at `level`, with life and damage scaled by level.
static func class_stats(class_id: String, level: int = 1) -> Dictionary:
	var base: Dictionary = CLASSES.get(class_id, CLASSES[DEFAULT_CLASS])
	return scaled(base, level)


## A copy of `base` at `level`: life and damage multiplied by the level multiplier.
static func scaled(base: Dictionary, level: int) -> Dictionary:
	var stats: Dictionary = base.duplicate(true)
	var multiplier := level_multiplier(level)
	stats["level"] = maxi(level, 1)
	stats["life"] = int(round(float(base["life"]) * multiplier))
	stats["damage"] = [float(base["damage"][0]) * multiplier, float(base["damage"][1]) * multiplier]
	return stats


static func level_multiplier(level: int) -> float:
	return 1.0 + (maxi(level, 1) - 1) * 0.004


## The share of incoming damage of `damage_type` that `defender` blocks, against an
## attacker of `attacker_level`.
static func mitigation(defender: Dictionary, damage_type: String, attacker_level: int) -> float:
	var value := float(defender.get("resistance" if damage_type == "magic" else "armor", 0.0))
	if value <= 0.0:
		return 0.0
	return minf(MAX_MITIGATION, value / (value + 600.0 + maxi(attacker_level, 1) * 10.0))


## Resolves one swing of `attacker` against `defender`. `rng` makes it repeatable in tests.
## Returns {"amount": total damage, "hits": [{"amount", "crit", "dodged"}, ...]}.
static func resolve(attacker: Dictionary, defender: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0
	var hits: Array = []
	var reduce := 1.0 - mitigation(defender, str(attacker.get("type", "physical")), int(attacker.get("level", 1)))
	for _swing in maxi(int(attacker.get("hits", 1)), 1):
		if rng.randf() < minf(float(defender.get("dodge", 0.0)), MAX_DODGE):
			hits.append({"amount": 0, "crit": false, "dodged": true})
			continue
		var low := float(attacker["damage"][0])
		var high := float(attacker["damage"][1])
		var amount := rng.randf_range(minf(low, high), maxf(low, high)) * reduce
		var crit := rng.randf() < minf(float(attacker.get("crit", 0.0)), MAX_CRIT)
		if crit:
			amount *= CRIT_MULTIPLIER
		var dealt := maxi(int(round(amount)), 1)
		total += dealt
		hits.append({"amount": dealt, "crit": crit, "dodged": false})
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
		"type": "magic" if str(raw.get("type", "physical")) == "magic" else "physical",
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


static func _numbers(values: Array) -> bool:
	for value in values:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			return false
	return true


static func _number(value: Variant, fallback: float) -> float:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
		return fallback
	return float(value)


# --- progression ------------------------------------------------------------

## XP needed to go from `level` to the next one (0 at the cap). Levels 1-69 use
## `base * level ^ exponent`, a configurable stand-in until the pinned template table
## from BALANCE.md is imported; later levels grow 6% per level from the level-69 cost.
static func xp_to_next(level: int, base: float, exponent: float) -> int:
	if level >= MAX_LEVEL:
		return 0
	var early := mini(maxi(level, 1), TEMPLATE_LEVELS)
	var cost := base * pow(float(early), exponent)
	if level > TEMPLATE_LEVELS:
		cost *= pow(LATE_GROWTH, level - TEMPLATE_LEVELS)
	return maxi(int(round(cost)), 1)


## The XP for killing a monster of `monster_level` and `tier` at `level`, before sharing:
## `0.20 - 0.12 * (level - 1) / 139` of the next-level cost, times the tier multiplier and
## `share` (how much of an encounter one monster is). Monsters more than 5 levels below
## the player give 10% less per extra level, down to 10%. Nothing at the level cap.
static func kill_xp(level: int, monster_level: int, tier: String, share: float, base: float, exponent: float) -> float:
	if level >= MAX_LEVEL:
		return 0.0
	var fraction := 0.20 - 0.12 * float(maxi(level, 1) - 1) / float(MAX_LEVEL - 1)
	var gap := level - monster_level
	var falloff := 1.0 if gap <= 5 else maxf(0.1, 1.0 - 0.1 * (gap - 5))
	return xp_to_next(level, base, exponent) * fraction * float(TIERS.get(tier, 1.0)) * share * falloff


## Adds `gain` XP to a character at `level` with `xp` toward the next level. Overflow
## advances several levels; XP beyond the cap is discarded. Returns {"level", "xp"}.
static func add_xp(level: int, xp: int, gain: int, base: float, exponent: float) -> Dictionary:
	level = clampi(level, 1, MAX_LEVEL)
	xp = maxi(xp, 0) + maxi(gain, 0)
	while level < MAX_LEVEL and xp >= xp_to_next(level, base, exponent):
		xp -= xp_to_next(level, base, exponent)
		level += 1
	return {"level": level, "xp": 0 if level >= MAX_LEVEL else xp}
