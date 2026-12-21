extends RefCounted
## Combat: Classes, a sub-module of `combat`. Gives each player the stat block of the
## class (docs/MASTER-DEVELOPMENT.md) they chose in the world. Players whose class
## is not listed fight as DEFAULT_CLASS. Stores nothing.
##
## Switched off, the parent gives every player its own fallback block as class "Fighter";
## nothing else changes.

## `range` is metres measured on the ground plane, `interval` is seconds between swings
## (read by combat-attack-speed), `damage` is per hit before mitigation, `crit` is read by
## combat-critical.
const CLASSES: Dictionary = {
	"Warrior": {"life": 260, "armor": 220, "resistance": 60, "damage": [22, 30], "type": "physical", "hits": 1,
		"range": 2.5, "interval": 1.2, "crit": 0.05, "dodge": 0.03},
	"Trojan": {"life": 220, "armor": 160, "resistance": 50, "damage": [9, 13], "type": "physical", "hits": 2,
		"range": 2.5, "interval": 0.9, "crit": 0.08, "dodge": 0.05},
	"Archer": {"life": 170, "armor": 90, "resistance": 70, "damage": [18, 24], "type": "physical", "hits": 1,
		"range": 22.0, "interval": 1.1, "crit": 0.10, "dodge": 0.08},
	"Sorcerer": {"life": 150, "armor": 60, "resistance": 140, "damage": [26, 34], "type": "magic", "hits": 1,
		"range": 18.0, "interval": 1.6, "crit": 0.07, "dodge": 0.03},
	"Paladin": {"life": 240, "armor": 200, "resistance": 120, "damage": [18, 24], "type": "physical", "hits": 1,
		"range": 2.5, "interval": 1.3, "crit": 0.05, "dodge": 0.02},
	# Cleric is the browser game's Aegis, the water healer.
	"Cleric": {"life": 170, "armor": 90, "resistance": 130, "damage": [14, 19], "type": "magic", "hits": 1,
		"range": 16.0, "interval": 1.4, "crit": 0.05, "dodge": 0.04},
}
## Old class names, read as their current class.
const RENAMED: Dictionary = {"Mage": "Sorcerer"}
## Characters whose class is not listed fight as this class.
const DEFAULT_CLASS: String = "Warrior"

var _core: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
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


## Hook for the parent: the class id and its stat block, before level scaling.
func combat_class(requested: String) -> Dictionary:
	var class_id: String = RENAMED.get(requested, requested)
	if not CLASSES.has(class_id):
		class_id = DEFAULT_CLASS
	return {"id": class_id, "stats": CLASSES[class_id]}
