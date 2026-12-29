extends "res://modules/appearance/worn_part.gd"
## Worn armour and held items in the look: {"gear": {slot: [model, rarity]}, "hold": {"main": kind, "off": kind}}.
## Armour in one of the later styles adds it: [model, rarity, style]. Style 0 is left out, so
## clients from before styles still draw every first-style piece.

const ARMOUR := ["head", "shoulders", "chassis", "arms", "hands", "legs", "drive"]
const HELD := {"weapon": "main", "offhand": "off"}


func shown(worn: Dictionary) -> Dictionary:
	var gear := {}
	var hold := {}
	for slot: String in worn:
		if ARMOUR.has(slot):
			gear[slot] = [int(worn[slot]["model"]), int(worn[slot]["rarity"])]
			if int(worn[slot].get("style", 0)) > 0:
				gear[slot].append(int(worn[slot]["style"]))
		elif HELD.has(slot):
			hold[HELD[slot]] = str(worn[slot]["kind"])
	return {"gear": gear, "hold": hold}
