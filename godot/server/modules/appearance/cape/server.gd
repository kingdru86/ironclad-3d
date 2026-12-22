extends "res://modules/appearance/worn_part.gd"
## The worn cape in the look: {"cape": [model, rarity]}, or nothing without one.


func shown(worn: Dictionary) -> Dictionary:
	return {"cape": [int(worn["cape"]["model"]), int(worn["cape"]["rarity"])]} if worn.has("cape") else {}
