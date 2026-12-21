extends RefCounted
## Items: rolled equipment, ported from the browser game's items engine
## (ironclad-robot-arena/public/game/items-engine.js and pve-system.js). Pure rules and tables, no
## world access, so every roll can be tested with a seeded random number generator.
##
## A piece of gear is rolled the moment it drops: its slot from the monster tier's drop table, its
## rarity from the tier's rarity weights, its item level from the killer's level +-7, then a base
## value (weapon damage or armour) and 0-5 random affixes chosen from the ones that slot allows.
## Like the original, an affix's value is fixed by rarity and item level; the luck is in which
## affixes you get. 2% of found items are bound to one class; 0.1% of found weapons carry a hidden
## trait.
##
## Stored on a bag slot as {"uid", "id": "gear", "qty": 1, "gear": {...}} (see clean()).

const ID := "gear"

## Slot id -> shown name. The ids are the original's; the names suit people instead of robots.
const SLOTS := {
	"head": "Head", "chassis": "Chest", "shoulders": "Shoulders", "arms": "Arms", "hands": "Hands",
	"legs": "Legs", "drive": "Boots", "reactor": "Core", "module": "Amulet", "weapon": "Weapon",
}
## Item name per slot (rarity prefix + this).
const PIECE := {
	"head": "Visor", "chassis": "Frame Plate", "shoulders": "Pauldrons", "arms": "Actuators",
	"hands": "Gauntlets", "legs": "Greaves", "drive": "Striders", "reactor": "Reactor",
	"module": "Control Seal", "weapon": "Cannon",
}
const RARITIES := [
	{"name": "Common", "prefix": "Iron", "color": "#f0f0f0", "bp": 1},
	{"name": "Uncommon", "prefix": "Emerald", "color": "#a3eb91", "bp": 2},
	{"name": "Rare", "prefix": "Azure", "color": "#66b6ff", "bp": 3},
	{"name": "Legendary", "prefix": "Crimson", "color": "#ff5358", "bp": 4},
	{"name": "Mythic", "prefix": "Astral", "color": "#da7cff", "bp": 5},
]
## Per rarity: how many affixes, and the top of the affix and base bands (the original rolls at the top).
const BASELINE := [
	{"affixes": 0, "roll": 0.0, "base": 1.05},
	{"affixes": 1, "roll": 0.14, "base": 1.15},
	{"affixes": 2, "roll": 0.30, "base": 1.30},
	{"affixes": 3, "roll": 0.60, "base": 1.50},
	{"affixes": 5, "roll": 1.0, "base": 1.70},
]
## Affix id -> [shown name, combat stat key, top value, unit, slots it can roll on ([] = any)].
const AFFIXES := {
	"life": ["Maximum Life", "hp", 1800, "", []],
	"reduction": ["Damage Reduction", "damageReduction", 14, "%", ["chassis", "shoulders", "legs", "drive", "reactor"]],
	"critical": ["Critical Strike Damage", "critDamage", 50, "%", ["weapon", "head", "arms", "hands", "module"]],
	"fire": ["Fire Resistance", "fireResistance", 80, "", []],
	"lightning": ["Lightning Resistance", "lightningResistance", 80, "", []],
	"plating": ["Armor", "armor", 90, "", ["chassis", "shoulders", "legs", "head"]],
	"force": ["Attack Damage", "damage", 15, "", ["weapon", "arms", "hands"]],
	"precision": ["Critical Strike Chance", "crit", 3, "%", ["head", "hands", "module"]],
	"haste": ["Attack Speed", "attackSpeed", 7, "%", ["weapon", "arms", "hands"]],
	"evasion": ["Dodge Chance", "dodge", 3, "%", ["drive", "legs", "module"]],
	"block": ["Block Chance", "blockChance", 8, "%", ["chassis", "shoulders", "arms"]],
	"cooldown": ["Cooldown Reduction", "cooldownReduction", 5, "%", ["head", "reactor", "module"]],
	"capacity": ["Maximum Energy", "maxEnergy", 15, "", ["head", "reactor", "module"]],
	"efficiency": ["Energy Cost Reduction", "resourceCostReduction", 7, "%", ["weapon", "hands", "reactor"]],
	"generation": ["Energy Generation", "resourceGeneration", 10, "%", ["reactor", "module"]],
	"recovery": ["Life on Hit", "lifeOnHit", 8, "", ["weapon", "hands"]],
	"scavenging": ["Life on Kill", "lifeOnKill", 90, "", ["weapon", "reactor", "module"]],
	"retaliation": ["Thorns", "thorns", 18, "", ["chassis", "shoulders", "legs"]],
	"fortune": ["Lucky Hit Bonus", "luckyHit", 8, "%", ["head", "hands", "module"]],
	"exposure": ["Vulnerable Damage Bonus", "vulnerable", 8, "%", ["weapon", "arms", "module"]],
	"physicalWard": ["Physical Resistance", "physicalResistance", 80, "", ["chassis", "shoulders", "legs", "drive"]],
	"mobility": ["Movement Speed", "speed", 8, "", ["legs", "drive"]],
	"repairBoost": ["Healing Bonus", "heal", 8, "%", ["chassis", "reactor", "module"]],
}
## Base value at the top of the curve, per slot and model (weapon damage, otherwise armour).
const BASE_ANCHORS := {
	"weapon": [130, 320, 90], "head": [90, 120, 75], "chassis": [260, 180, 360], "shoulders": [80, 60, 70],
	"arms": [70, 60, 80], "hands": [60, 45, 50], "legs": [100, 75, 90], "drive": [70, 55, 80],
	"reactor": [50, 45, 60], "module": [35, 40, 30],
}
const WEAPON_KINDS := {
	"pulse": {"name": "Pulse Cannon", "category": "ranged", "type": "lightning"},
	"rail": {"name": "Rail Driver", "category": "ranged", "type": "physical"},
	"scatter": {"name": "Scattergun", "category": "ranged", "type": "physical"},
	"sword": {"name": "Arc Sword", "category": "melee", "type": "physical"},
	"bat": {"name": "Impact Bat", "category": "melee", "type": "physical"},
	"hammer": {"name": "Siege Hammer", "category": "melee", "type": "physical"},
}
const HIDDEN_TRAITS := ["venomous_corruption", "infernal_ignition", "serrated_wound", "static_disruption",
	"cryo_lock", "life_siphon", "armor_shatter", "energy_leech"]
## Monster tier -> rarity weights in percent (Common .. Mythic), the original's reward tiers.
const RARITY_WEIGHTS := {
	"regular": [45.0, 30.0, 20.0, 4.9, 0.1], "elite": [20.0, 30.0, 38.0, 11.75, 0.25],
	"enhanced": [10.0, 25.0, 45.0, 19.5, 0.5], "boss": [0.0, 10.0, 54.0, 35.0, 1.0],
	"uber": [0.0, 0.0, 38.0, 60.0, 2.0], "world": [0.0, 0.0, 27.0, 70.0, 3.0],
}
## Monster tier -> which slots it tends to drop (a slot listed twice is twice as likely).
const DROP_SLOTS := {
	"regular": ["head", "chassis", "shoulders", "arms", "hands", "legs", "drive", "reactor", "module", "weapon"],
	"elite": ["chassis", "shoulders", "legs", "drive", "head", "arms", "hands", "reactor", "module", "weapon", "weapon"],
	"enhanced": ["head", "reactor", "module", "weapon", "weapon", "chassis", "shoulders", "arms", "hands", "legs", "drive"],
	"boss": ["weapon", "weapon", "reactor", "module", "chassis", "head", "shoulders", "arms", "hands", "legs", "drive"],
	"uber": ["weapon", "weapon", "reactor", "reactor", "module", "chassis", "head", "shoulders", "arms", "hands", "legs", "drive"],
	"world": ["weapon", "weapon", "reactor", "reactor", "module", "module", "chassis", "head", "shoulders", "arms", "hands", "legs", "drive"],
}
## The original capped item level at its level cap (70); ours is 140, so the curve spans 1-140.
const ITEM_LEVEL_MAX := 140
const ITEM_LEVEL_SPREAD := 7
const CLASS_ITEM_CHANCE := 0.02
const HIDDEN_TRAIT_CHANCE := 0.001


## How strong an item of this level is, from about 0.02 at level 1 to 1.0 at the cap.
static func level_multiplier(level: int) -> float:
	return pow(float(clampi(level, 1, ITEM_LEVEL_MAX) + 9) / float(ITEM_LEVEL_MAX + 9), 1.4)


## A rarity (0 Common .. 4 Mythic) for a monster of `tier`; unknown tiers roll as regular.
static func roll_rarity(tier: String, rng: RandomNumberGenerator) -> int:
	var weights: Array = RARITY_WEIGHTS.get(tier, RARITY_WEIGHTS["regular"])
	var roll := rng.randf() * 100.0
	for index in weights.size():
		roll -= float(weights[index])
		if roll < 0.0:
			return index
	return RARITIES.size() - 1


static func roll_slot(tier: String, rng: RandomNumberGenerator) -> String:
	var table: Array = DROP_SLOTS.get(tier, DROP_SLOTS["regular"])
	return table[rng.randi_range(0, table.size() - 1)]


## The affixes a slot can roll.
static func pool(slot: String) -> Array:
	var out: Array = []
	for type: String in AFFIXES:
		var allowed: Array = AFFIXES[type][4]
		if allowed.is_empty() or allowed.has(slot):
			out.append(type)
	return out


## Rolls one piece of gear dropped by a monster of `tier`, for a killer of `killer_level`.
## `classes` are the class ids a class-bound item may require.
static func roll(tier: String, killer_level: int, rng: RandomNumberGenerator, classes: Array = []) -> Dictionary:
	var slot := roll_slot(tier, rng)
	var rarity := roll_rarity(tier, rng)
	var level := clampi(killer_level + rng.randi_range(-ITEM_LEVEL_SPREAD, ITEM_LEVEL_SPREAD), 1, ITEM_LEVEL_MAX)
	return make(slot, rng.randi_range(0, 2), rarity, level, rng, classes)


## Builds a piece of gear the way the original's makeItem does.
static func make(slot: String, model: int, rarity: int, level: int, rng: RandomNumberGenerator, classes: Array = []) -> Dictionary:
	slot = slot if SLOTS.has(slot) else "head"
	model = clampi(model, 0, 2)
	rarity = clampi(rarity, 0, RARITIES.size() - 1)
	level = clampi(level, 1, ITEM_LEVEL_MAX)
	var multiplier := level_multiplier(level)
	var gear := {
		"slot": slot, "model": model, "rarity": rarity, "level": level,
		"name": "%s %s" % [RARITIES[rarity]["prefix"], PIECE[slot]],
		"base_type": "damage" if slot == "weapon" else "armor",
		"base": int(round(float(BASE_ANCHORS[slot][model]) * float(BASELINE[rarity]["base"]) * multiplier)),
		"affixes": [], "enhance": 0, "sockets": 0, "sell": int(floor((100.0 + 20.0 * level) / 4.0)),
	}
	if slot == "weapon":
		var kinds := ["pulse", "rail", "scatter"] if rng.randf() < 0.5 else ["sword", "bat", "hammer"]
		gear["kind"] = kinds[model] if kinds[0] == "pulse" else kinds[rng.randi_range(0, 2)]
		gear["name"] = "%s %s" % [RARITIES[rarity]["prefix"], WEAPON_KINDS[gear["kind"]]["name"]]
	var available := pool(slot)
	while gear["affixes"].size() < int(BASELINE[rarity]["affixes"]) and not available.is_empty():
		var type: String = available.pop_at(rng.randi_range(0, available.size() - 1))
		gear["affixes"].append({"type": type, "value": affix_value(type, rarity, level)})
	if not classes.is_empty() and rng.randf() < CLASS_ITEM_CHANCE:
		gear["class"] = str(classes[rng.randi_range(0, classes.size() - 1)])
	if slot == "weapon" and rng.randf() < HIDDEN_TRAIT_CHANCE:
		gear["trait"] = HIDDEN_TRAITS[rng.randi_range(0, HIDDEN_TRAITS.size() - 1)]
	return gear


## An affix's value: its top value x the rarity's band x the item-level curve, rounded to 0.1.
static func affix_value(type: String, rarity: int, level: int) -> float:
	var top := float(AFFIXES[type][2])
	return snappedf(top * float(BASELINE[clampi(rarity, 0, 4)]["roll"]) * level_multiplier(level), 0.1)


## Battle Power: rarity + enhancement + 3 per socket (+2 per greater affix, none on drops yet).
static func battle_power(gear: Dictionary) -> int:
	return int(RARITIES[clampi(int(gear.get("rarity", 0)), 0, 4)]["bp"]) + clampi(int(gear.get("enhance", 0)), 0, 12) \
		+ 3 * clampi(int(gear.get("sockets", 0)), 0, 2)


## A saved piece of gear with every field checked, or {} when it is not usable.
static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not SLOTS.has(str(raw.get("slot", ""))):
		return {}
	var slot := str(raw["slot"])
	var rarity := clampi(int(_num(raw.get("rarity"), 0)), 0, 4)
	var gear := {
		"slot": slot, "model": clampi(int(_num(raw.get("model"), 0)), 0, 2), "rarity": rarity,
		"level": clampi(int(_num(raw.get("level"), 1)), 1, ITEM_LEVEL_MAX),
		"name": str(raw.get("name", "")).substr(0, 48), "base_type": "damage" if slot == "weapon" else "armor",
		"base": clampi(int(_num(raw.get("base"), 0)), 0, 100000), "affixes": [],
		"enhance": clampi(int(_num(raw.get("enhance"), 0)), 0, 12), "sockets": clampi(int(_num(raw.get("sockets"), 0)), 0, 2),
		"sell": clampi(int(_num(raw.get("sell"), 0)), 0, 2000000000),
	}
	if gear["name"].is_empty():
		gear["name"] = "%s %s" % [RARITIES[rarity]["prefix"], PIECE[slot]]
	if raw.get("affixes") is Array:
		for affix: Variant in raw["affixes"]:
			if affix is Dictionary and AFFIXES.has(str(affix.get("type", ""))) and gear["affixes"].size() < 6:
				gear["affixes"].append({"type": str(affix["type"]), "value": clampf(_num(affix.get("value"), 0.0), 0.0, 100000.0)})
	for key: String in ["kind", "class", "trait"]:
		if raw.get(key) is String and not str(raw[key]).is_empty():
			gear[key] = str(raw[key]).substr(0, 32)
	return gear


## What a client is shown about a piece of gear: names, colour and readable affix lines.
static func describe(gear: Dictionary) -> Dictionary:
	var rarity: Dictionary = RARITIES[clampi(int(gear.get("rarity", 0)), 0, 4)]
	var lines: Array = []
	for affix: Dictionary in gear.get("affixes", []):
		var row: Array = AFFIXES[affix["type"]]
		lines.append("+%s%s %s" % [_short(float(affix["value"])), row[3], row[0]])
	return {
		"name": gear.get("name", ""), "type": "gear", "slot_name": SLOTS.get(gear.get("slot", ""), ""),
		"gear_slot": gear.get("slot", ""), "kind": gear.get("kind", ""),
		"rarity": str(rarity["name"]).to_lower(), "rarity_name": rarity["name"], "color": rarity["color"],
		"level": gear.get("level", 1), "base": gear.get("base", 0),
		"base_name": "Damage" if gear.get("base_type") == "damage" else "Armor", "lines": lines,
		"bp": battle_power(gear), "class": gear.get("class", ""), "sell": gear.get("sell", 0),
	}


static func _short(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, round(value)) else "%.1f" % value


static func _num(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback
