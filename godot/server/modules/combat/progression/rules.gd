extends RefCounted
## Progression rules (docs/design-reference/BALANCE.md): level cap 140; level costs from 70 on
## grow 6% per level from the level-69 cost. Kill rewards are a falling fraction of the
## player's next-level cost, times the enemy tier. Pure functions, tested on their own.

const ParentRules := preload("res://modules/combat/rules.gd")
const MAX_LEVEL: int = 140
const TEMPLATE_LEVELS: int = 69
const LATE_GROWTH: float = 1.06


## XP needed to go from `level` to the next one (0 at the cap). Levels 1-69 use
## `base * level ^ exponent`, a configurable stand-in until the pinned template table
## from BALANCE.md is imported; later levels grow 6% per level from the level-69 cost.
static func xp_to_next(level: int, base: float, exponent: float) -> int:
	if level >= MAX_LEVEL:
		return 0
	var early: int = mini(maxi(level, 1), TEMPLATE_LEVELS)
	var cost: float = base * pow(float(early), exponent)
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
	var fraction: float = 0.20 - 0.12 * float(maxi(level, 1) - 1) / float(MAX_LEVEL - 1)
	var gap: int = level - monster_level
	var falloff: float = 1.0 if gap <= 5 else maxf(0.1, 1.0 - 0.1 * (gap - 5))
	return xp_to_next(level, base, exponent) * fraction * float(ParentRules.TIERS.get(tier, 1.0)) * share * falloff


## Adds `gain` XP to a character at `level` with `xp` toward the next level. Overflow
## advances several levels; XP beyond the cap is discarded. Returns {"level", "xp"}.
static func add_xp(level: int, xp: int, gain: int, base: float, exponent: float) -> Dictionary:
	level = clampi(level, 1, MAX_LEVEL)
	xp = maxi(xp, 0) + maxi(gain, 0)
	while level < MAX_LEVEL and xp >= xp_to_next(level, base, exponent):
		xp -= xp_to_next(level, base, exponent)
		level += 1
	return {"level": level, "xp": 0 if level >= MAX_LEVEL else xp}
