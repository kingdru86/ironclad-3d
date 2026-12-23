extends "res://modules/appearance/worn_part.gd"
## Worn armour and held items in the look: {"gear": {slot: [model, rarity]}, "hold": {"main": kind, "off": kind}}.

const ARMOUR := ["head", "shoulders", "chassis", "arms", "hands", "legs", "drive"]
const HELD := {"weapon": "main", "offhand": "off"}


func shown(worn: Dictionary) -> Dictionary:
	var gear := {}
	var hold := {}
	for slot: String in worn:
		if ARMOUR.has(slot):
			gear[slot] = [int(worn[slot]["model"]), int(worn[slot]["rarity"])]
		elif HELD.has(slot):
			hold[HELD[slot]] = str(worn[slot]["kind"])
	return {"gear": gear, "hold": hold}
