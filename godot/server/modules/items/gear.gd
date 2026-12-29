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
## Weapons are one of 14 medieval kinds, one-handed (1x damage) or two-handed (2x) (WEAPONS); the
## off-hand holds a shield, orb, tome or quiver (OFFHANDS), or a second one-handed weapon for classes
## that dual wield. Any class may use any kind except the class-only ones (CLASS_ONLY: bows,
## crossbows and quivers are the Archer's), and 60% of weapon and off-hand drops are rolled from the
## killer's own kit (CLASS_GEAR). Names are always rebuilt from these tables, so
## gear saved under the original's robot names (and its "reactor" slot) reads medieval.
##
## Stored on a bag slot as {"uid", "id": "gear", "qty": 1, "gear": {...}} (see clean()).

const ID := "gear"

## Slot id -> shown name. The ids are the original's (the original's "offhand" became the off-hand);
## the names suit a medieval world.
const SLOTS := {
	"head": "Head", "chassis": "Chest", "shoulders": "Shoulders", "arms": "Arms", "hands": "Hands",
	"legs": "Legs", "drive": "Boots", "offhand": "Off-hand", "module": "Amulet", "weapon": "Weapon", "cape": "Cape",
}
## Item name per slot (rarity prefix + this). Weapons and off-hand items are named by their kind.
const PIECE := {
	"head": "Helm", "chassis": "Breastplate", "shoulders": "Pauldrons", "arms": "Vambraces",
	"hands": "Gauntlets", "legs": "Greaves", "drive": "Boots", "offhand": "Shield",
	"module": "Amulet", "weapon": "Sword", "cape": "Cloak",
}
## Weapon kinds: shown name, hands (1 leaves the off-hand free, 2 fills both), base damage
## multiplier (one-handed 1x, two-handed 2x) and range in metres for ranged weapons (0 = the
## class's own reach).
const WEAPONS := {
	"sword": {"name": "Sword", "hands": 1, "power": 1.0, "range": 0.0},
	"axe": {"name": "Axe", "hands": 1, "power": 1.0, "range": 0.0},
	"mace": {"name": "Mace", "hands": 1, "power": 1.0, "range": 0.0},
	"dagger": {"name": "Dagger", "hands": 1, "power": 1.0, "range": 0.0},
	"rapier": {"name": "Rapier", "hands": 1, "power": 1.0, "range": 0.0},
	"claw": {"name": "Claws", "hands": 1, "power": 1.0, "range": 0.0},
	"wand": {"name": "Wand", "hands": 1, "power": 1.0, "range": 0.0},
	"greatsword": {"name": "Greatsword", "hands": 2, "power": 2.0, "range": 0.0},
	"greataxe": {"name": "Greataxe", "hands": 2, "power": 2.0, "range": 0.0},
	"warhammer": {"name": "Warhammer", "hands": 2, "power": 2.0, "range": 0.0},
	"glaive": {"name": "Glaive", "hands": 2, "power": 2.0, "range": 3.2},
	"bow": {"name": "Longbow", "hands": 2, "power": 2.0, "range": 22.0},
	"crossbow": {"name": "Crossbow", "hands": 2, "power": 2.0, "range": 20.0},
	"staff": {"name": "Staff", "hands": 2, "power": 2.0, "range": 0.0},
}
## Off-hand kinds: shown name and armour multiplier (a shield is the sturdy one).
const OFFHANDS := {
	"shield": {"name": "Shield", "power": 2.0},
	"orb": {"name": "Orb", "power": 0.8},
	"tome": {"name": "Tome", "power": 0.8},
	"quiver": {"name": "Quiver", "power": 0.6},
}
## Any class may use any weapon or off-hand item except these, which belong to the listed classes.
const CLASS_ONLY := {"bow": ["Archer"], "crossbow": ["Archer"], "quiver": ["Archer"]}
## Each class's own kit: the weapons and off-hand items its drops lean toward (`main`, `off`), and
## the one-handed weapons it may hold in the off-hand (`dual`, the only list that limits equipping).
## A two-handed weapon empties the off-hand, except that a bow or crossbow still takes a quiver.
const CLASS_GEAR := {
	"Warrior": {"main": ["sword", "axe", "mace", "greatsword", "greataxe", "warhammer"], "off": ["shield"], "dual": []},
	"Paladin": {"main": ["sword", "mace", "warhammer"], "off": ["shield", "tome"], "dual": []},
	"Trojan": {"main": ["sword", "axe", "mace", "greatsword", "glaive"], "off": [], "dual": ["sword", "axe", "mace", "dagger", "rapier", "claw"]},
	"Archer": {"main": ["bow", "crossbow"], "off": ["quiver"], "dual": []},
	"Cleric": {"main": ["mace", "wand", "staff"], "off": ["tome", "orb"], "dual": []},
	"Sorcerer": {"main": ["wand", "staff"], "off": ["orb", "tome"], "dual": []},
}
## How often a drop is rolled as something the killer's class can use (the rest is any kind,
## worth trading).
const CLASS_KIND_CHANCE := 0.6
## The original's robot weapon kinds, read from old saves as their medieval match.
const OLD_KINDS := {"pulse": "wand", "rail": "crossbow", "scatter": "crossbow", "bat": "mace", "hammer": "warhammer"}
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
	"reduction": ["Damage Reduction", "damageReduction", 14, "%", ["chassis", "shoulders", "legs", "drive", "offhand"]],
	"critical": ["Critical Strike Damage", "critDamage", 50, "%", ["weapon", "head", "arms", "hands", "module"]],
	"fire": ["Fire Resistance", "fireResistance", 80, "", []],
	"lightning": ["Lightning Resistance", "lightningResistance", 80, "", []],
	"plating": ["Armor", "armor", 90, "", ["chassis", "shoulders", "legs", "head"]],
	"force": ["Attack Damage", "damage", 15, "", ["weapon", "arms", "hands"]],
	"precision": ["Critical Strike Chance", "crit", 3, "%", ["head", "hands", "module"]],
	"haste": ["Attack Speed", "attackSpeed", 7, "%", ["weapon", "arms", "hands"]],
	"evasion": ["Dodge Chance", "dodge", 3, "%", ["drive", "legs", "module", "cape"]],
	"block": ["Block Chance", "blockChance", 8, "%", ["chassis", "shoulders", "arms"]],
	"cooldown": ["Cooldown Reduction", "cooldownReduction", 5, "%", ["head", "offhand", "module"]],
	"capacity": ["Maximum Energy", "maxEnergy", 15, "", ["head", "offhand", "module"]],
	"efficiency": ["Energy Cost Reduction", "resourceCostReduction", 7, "%", ["weapon", "hands", "offhand"]],
	"generation": ["Energy Generation", "resourceGeneration", 10, "%", ["offhand", "module"]],
	"recovery": ["Life on Hit", "lifeOnHit", 8, "", ["weapon", "hands"]],
	"scavenging": ["Life on Kill", "lifeOnKill", 90, "", ["weapon", "offhand", "module"]],
	"retaliation": ["Thorns", "thorns", 18, "", ["chassis", "shoulders", "legs"]],
	"fortune": ["Lucky Hit Bonus", "luckyHit", 8, "%", ["head", "hands", "module"]],
	"exposure": ["Vulnerable Damage Bonus", "vulnerable", 8, "%", ["weapon", "arms", "module"]],
	"physicalWard": ["Physical Resistance", "physicalResistance", 80, "", ["chassis", "shoulders", "legs", "drive"]],
	"mobility": ["Movement Speed", "speed", 8, "", ["legs", "drive", "cape"]],
	"repairBoost": ["Healing Bonus", "heal", 8, "%", ["chassis", "offhand", "module"]],
}
## Armour comes in styles: 0 is each family's first look, 1-7 the named sets below (plate,
## leather, cloth; the model number picks the family). A style changes only how the piece looks;
## stats come from the family. Drops pick one of the STYLES at random.
const STYLES := 8
const ARMOUR := ["head", "chassis", "shoulders", "arms", "hands", "legs", "drive"]
const SET_NAMES := [
	["Wyrmguard", "Dawnwing", "Glacier", "Dreadhorn", "Praetorian", "Jadeguard", "Star Regent"],
	["Wayfinder", "Red Fox", "Night Raven", "Snow Lynx", "Dune Runner", "Corsair", "Wild Hunt"],
	["Ember Sage", "Lotus Keeper", "Frost Oracle", "High Scholar", "Stormcaller", "Moon Seer", "Solar Hierophant"],
]
## Base value at the top of the curve, per slot and model (weapon damage, otherwise armour).
const BASE_ANCHORS := {
	"weapon": [130, 320, 90], "head": [90, 120, 75], "chassis": [260, 180, 360], "shoulders": [80, 60, 70],
	"arms": [70, 60, 80], "hands": [60, 45, 50], "legs": [100, 75, 90], "drive": [70, 55, 80],
	"offhand": [50, 45, 60], "module": [35, 40, 30], "cape": [40, 35, 45],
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
	"regular": ["head", "chassis", "shoulders", "arms", "hands", "legs", "drive", "offhand", "module", "weapon", "cape"],
	"elite": ["chassis", "shoulders", "legs", "drive", "head", "arms", "hands", "offhand", "module", "weapon", "weapon", "cape"],
	"enhanced": ["head", "offhand", "module", "weapon", "weapon", "chassis", "shoulders", "arms", "hands", "legs", "drive", "cape"],
	"boss": ["weapon", "weapon", "offhand", "module", "chassis", "head", "shoulders", "arms", "hands", "legs", "drive", "cape"],
	"uber": ["weapon", "weapon", "offhand", "offhand", "module", "chassis", "head", "shoulders", "arms", "hands", "legs", "drive", "cape"],
	"world": ["weapon", "weapon", "offhand", "offhand", "module", "module", "chassis", "head", "shoulders", "arms", "hands", "legs", "drive", "cape"],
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
## `killer_class` makes weapons and off-hand items lean toward kinds that class can use.
static func roll(tier: String, killer_level: int, rng: RandomNumberGenerator, classes: Array = [], killer_class: String = "") -> Dictionary:
	var slot := roll_slot(tier, rng)
	var rarity := roll_rarity(tier, rng)
	var level := clampi(killer_level + rng.randi_range(-ITEM_LEVEL_SPREAD, ITEM_LEVEL_SPREAD), 1, ITEM_LEVEL_MAX)
	var gear := make(slot, rng.randi_range(0, 2), rarity, level, rng, classes, roll_kind(slot, killer_class, rng))
	if ARMOUR.has(slot):
		gear["style"] = rng.randi_range(0, STYLES - 1)
		gear["name"] = name_of(gear)
	return gear


## A weapon or off-hand kind for a drop: usually one the killer's class can use.
static func roll_kind(slot: String, class_id: String, rng: RandomNumberGenerator) -> String:
	if slot != "weapon" and slot != "offhand":
		return ""
	var usable: Array = []
	var gear: Dictionary = CLASS_GEAR.get(class_id, {})
	if slot == "weapon":
		usable = (gear.get("main", []) + gear.get("dual", [])) if not gear.is_empty() else []
	else:
		usable = gear.get("off", [])
	var every: Array = WEAPONS.keys() if slot == "weapon" else OFFHANDS.keys()
	var table: Array = usable if not usable.is_empty() and rng.randf() < CLASS_KIND_CHANCE else every
	return table[rng.randi_range(0, table.size() - 1)]


## Builds a piece of gear the way the original's makeItem does.
## `kind` picks the weapon or off-hand kind; "" rolls one.
static func make(slot: String, model: int, rarity: int, level: int, rng: RandomNumberGenerator, classes: Array = [], kind: String = "") -> Dictionary:
	slot = slot if SLOTS.has(slot) else "head"
	model = clampi(model, 0, 2)
	rarity = clampi(rarity, 0, RARITIES.size() - 1)
	level = clampi(level, 1, ITEM_LEVEL_MAX)
	var multiplier := level_multiplier(level)
	var gear := {
		"slot": slot, "model": model, "rarity": rarity, "level": level,
		"name": "%s %s" % [RARITIES[rarity]["prefix"], PIECE[slot]],  # weapons and off-hands are renamed by kind below
		"base_type": "damage" if slot == "weapon" else "armor",
		"base": int(round(float(BASE_ANCHORS[slot][model]) * float(BASELINE[rarity]["base"]) * multiplier)),
		"affixes": [], "enhance": 0, "sockets": 0, "sell": int(floor((100.0 + 20.0 * level) / 4.0)),
	}
	if slot == "weapon" or slot == "offhand":
		var table: Dictionary = WEAPONS if slot == "weapon" else OFFHANDS
		if not table.has(kind):
			kind = table.keys()[rng.randi_range(0, table.size() - 1)]
		gear["kind"] = kind
		gear["name"] = name_of(gear)
		gear["base"] = int(round(float(gear["base"]) * float(table[kind]["power"])))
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
	if raw is Dictionary and str(raw.get("slot", "")) == "reactor":
		# Saved before the off-hand existed: the original's reactor slot is now the off-hand.
		raw = raw.duplicate()
		raw["slot"] = "offhand"
		raw["kind"] = "orb"
	if not raw is Dictionary or not SLOTS.has(str(raw.get("slot", ""))):
		return {}
	var slot := str(raw["slot"])
	var rarity := clampi(int(_num(raw.get("rarity"), 0)), 0, 4)
	var gear := {
		"slot": slot, "model": clampi(int(_num(raw.get("model"), 0)), 0, 2), "rarity": rarity,
		"level": clampi(int(_num(raw.get("level"), 1)), 1, ITEM_LEVEL_MAX),
		"name": "", "base_type": "damage" if slot == "weapon" else "armor",
		"base": clampi(int(_num(raw.get("base"), 0)), 0, 100000), "affixes": [],
		"enhance": clampi(int(_num(raw.get("enhance"), 0)), 0, 12), "sockets": clampi(int(_num(raw.get("sockets"), 0)), 0, 2),
		"sell": clampi(int(_num(raw.get("sell"), 0)), 0, 2000000000),
	}
	if raw.get("affixes") is Array:
		for affix: Variant in raw["affixes"]:
			if affix is Dictionary and AFFIXES.has(str(affix.get("type", ""))) and gear["affixes"].size() < 6:
				gear["affixes"].append({"type": str(affix["type"]), "value": clampf(_num(affix.get("value"), 0.0), 0.0, 100000.0)})
	var style := clampi(int(_num(raw.get("style"), 0)), 0, STYLES - 1)
	if style > 0 and ARMOUR.has(slot):
		gear["style"] = style
	for key: String in ["kind", "class", "trait"]:
		if raw.get(key) is String and not str(raw[key]).is_empty():
			gear[key] = str(raw[key]).substr(0, 32)
	if slot == "weapon" or slot == "offhand":
		var table: Dictionary = WEAPONS if slot == "weapon" else OFFHANDS
		var kind := str(OLD_KINDS.get(gear.get("kind", ""), gear.get("kind", "")))
		if not table.has(kind):
			kind = "sword" if slot == "weapon" else "shield"
		gear["kind"] = kind
	gear["name"] = name_of(gear)
	return gear


## An item's name: its rarity's prefix, its armour set if it has one, and what it is
## ("Crimson Greataxe", "Azure Breastplate", "Azure Night Raven Breastplate").
## Always rebuilt from the tables, so gear saved under the original's robot names reads medieval.
static func name_of(gear: Dictionary) -> String:
	var prefix: String = RARITIES[clampi(int(gear.get("rarity", 0)), 0, 4)]["prefix"]
	var slot := str(gear.get("slot", ""))
	var kind := str(gear.get("kind", ""))
	if slot == "weapon" and WEAPONS.has(kind):
		return "%s %s" % [prefix, WEAPONS[kind]["name"]]
	if slot == "offhand" and OFFHANDS.has(kind):
		return "%s %s" % [prefix, OFFHANDS[kind]["name"]]
	var style := int(gear.get("style", 0))
	if style > 0:
		var family: Array = SET_NAMES[clampi(int(gear.get("model", 0)), 0, 2)]
		return "%s %s %s" % [prefix, family[clampi(style, 1, STYLES - 1) - 1], PIECE.get(slot, "Gear")]
	return "%s %s" % [prefix, PIECE.get(slot, "Gear")]


## What a client is shown about a piece of gear: names, colour and readable affix lines.
static func describe(gear: Dictionary) -> Dictionary:
	var rarity: Dictionary = RARITIES[clampi(int(gear.get("rarity", 0)), 0, 4)]
	var lines: Array = []
	for affix: Dictionary in gear.get("affixes", []):
		var row: Array = AFFIXES[affix["type"]]
		lines.append("+%s%s %s" % [_short(float(affix["value"])), row[3], row[0]])
	return {
		"name": gear.get("name", ""), "type": "gear", "slot_name": SLOTS.get(gear.get("slot", ""), ""),
		"gear_slot": gear.get("slot", ""), "kind": gear.get("kind", ""), "hands": hands_of(gear),
		"rarity": str(rarity["name"]).to_lower(), "rarity_name": rarity["name"], "color": rarity["color"],
		"level": gear.get("level", 1), "base": gear.get("base", 0),
		"base_name": "Damage" if gear.get("base_type") == "damage" else "Armor", "lines": lines,
		"bp": battle_power(gear), "class": gear.get("class", ""), "sell": gear.get("sell", 0),
	}


## 2 for a two-handed weapon, 1 for anything else held in a hand, 0 for armour.
static func hands_of(gear: Dictionary) -> int:
	if gear.get("slot") == "weapon":
		return int(WEAPONS.get(str(gear.get("kind", "")), {"hands": 1})["hands"])
	return 1 if gear.get("slot") == "offhand" else 0


## Whether a class may hold this weapon or off-hand kind, in "main", "off" or "dual".
static func class_allows(class_id: String, role: String, kind: String) -> bool:
	if role == "dual":
		var gear: Dictionary = CLASS_GEAR.get(class_id, {})
		return gear.is_empty() or gear.get("dual", []).has(kind)
	var owners: Array = CLASS_ONLY.get(kind, [])
	return owners.is_empty() or owners.has(class_id)


static func _short(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, round(value)) else "%.1f" % value


static func _num(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback
