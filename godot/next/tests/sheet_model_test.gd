extends SceneTree

## The details rows built from the server's character sheet.

const M := preload("res://scripts/screens/sheet_model.gd")
var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	check(M.rows({}).is_empty(), "no sheet, no rows")
	var sheet := {"class": "warrior", "level": 3, "attributes": {"strength": 12, "dexterity": 8.5, "intelligence": 5, "willpower": 7},
		"stats": {"life": 270, "damage": [10.0, 14.5], "crit": 0.055, "crit_damage": 1.5, "dodge": 0.08, "level": 3,
		"resist_rating": {"fire": 4.0, "ice": 0.0}, "mystery_stat": 2.0}}
	var rows := M.rows(sheet)
	var text := {}
	for row in rows:
		text[row[0]] = row[1]
	check(text["Class"] == "Warrior" and text["Level"] == "3", "class and level lead")
	check(text["Strength"] == "12" and text["Dexterity"] == "8.50", "attributes are listed")
	check(text["Life"] == "270" and text["Damage"] == "10 – 14.50", "numbers and damage ranges read well")
	check(text["Crit chance"] == "5.5%" and text["Dodge"] == "8%", "fractions show as percentages")
	check(text["Crit damage"] == "x1.50", "crit damage is a multiplier")
	check(text["Resist rating: Fire"] == "4" and text.has("Resist rating: Ice"), "nested ratings are flattened")
	check(text.has("Mystery Stat") and text["Mystery Stat"] == "2", "a stat the sheet has never seen still shows")
	check(not rows.any(func(row): return row[0] == "Level" and row != ["Level", "3"]), "the level is listed once")
	quit(1 if failures > 0 else 0)
