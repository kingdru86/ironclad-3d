extends RefCounted
## Turns the server's character sheet ({"class","level","attributes","stats"}) into rows of text
## for the details box. Known stats get a proper name and format; any other number a part adds
## still shows, with a readable name, so new combat parts need no change here.

const NAMES := {
	"life": "Life", "armor": "Armor", "damage": "Damage", "crit": "Crit chance", "crit_damage": "Crit damage",
	"dodge": "Dodge", "regen": "Life regen", "heal": "Healing power", "overpower": "Overpower chance",
	"overpower_power": "Overpower power", "speed_scale": "Move speed", "resist_rating": "Resist rating",
	"lucky_hit_bonus": "Lucky hit bonus", "cost_reduction": "Cost reduction", "cooldown_reduction": "Cooldown reduction",
}
## Stats stored as a fraction (0.25 = 25%).
const PERCENT := ["crit", "dodge", "overpower", "cost_reduction", "cooldown_reduction", "lucky_hit_bonus"]
const HIDDEN := ["level"]
const ATTRIBUTES := ["strength", "dexterity", "intelligence", "willpower"]


static func name_of(key: String) -> String:
	return NAMES.get(key, key.replace("_", " ").capitalize())


static func number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.2f" % value


static func value_text(key: String, value: Variant) -> String:
	if value is Array and value.size() == 2:
		return "%s – %s" % [number(float(value[0])), number(float(value[1]))]
	if key in PERCENT:
		return "%s%%" % ("%.1f" % (float(value) * 100.0)).trim_suffix(".0")
	if key == "crit_damage" or key == "speed_scale":
		return "x%s" % number(float(value))
	return number(float(value))


## [[label, value], ...] with a ["", ""] gap between groups; empty when there is no sheet yet.
static func rows(sheet: Dictionary) -> Array:
	if sheet.is_empty():
		return []
	var out: Array = [["Class", str(sheet.get("class", "")).capitalize()], ["Level", number(float(sheet.get("level", 1)))]]
	var attributes: Dictionary = sheet.get("attributes", {})
	if not attributes.is_empty():
		out.append(["", ""])
		for key in ATTRIBUTES:
			if attributes.has(key):
				out.append([name_of(key), number(float(attributes[key]))])
	out.append(["", ""])
	var stats: Dictionary = sheet.get("stats", {})
	var keys: Array = stats.keys()
	keys.sort()
	for key in keys:
		if key in HIDDEN:
			continue
		var value: Variant = stats[key]
		if value is Dictionary:
			var inner: Array = value.keys()
			inner.sort()
			for part in inner:
				out.append(["%s: %s" % [name_of(key), str(part).capitalize()], number(float(value[part]))])
		else:
			out.append([name_of(key), value_text(key, value)])
	return out
