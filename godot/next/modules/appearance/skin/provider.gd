extends "res://modules/appearance/part.gd"
## Skin tones. The ids are the server's; the colours are only here.

## Lightest to deepest, the order the picker shows them in (the Ember Sage tone sheet, 01-10).
const TONES := {"porcelain": "fce3d9", "fair": "ffcfac", "warm": "e8bb98", "olive": "d8a286", "tan": "c79060",
	"bronze": "b47958", "chestnut": "985c46", "brown": "794936", "deep": "5d372d", "ebony": "40272a"}
const Wardrobe := preload("res://modules/appearance/wardrobe.gd")


func part_id() -> String:
	return "appearance-skin"


func option() -> Dictionary:
	return {"key": "skin", "title": "SKIN TONE", "page": "body", "default": "tan",
		"choices": TONES.keys().map(func(id): return [id, str(id).capitalize(), Color(TONES[id])])}


func dress(look: Dictionary, recipe: Dictionary) -> void:
	if TONES.has(look.get("skin")):
		recipe["swaps"][Wardrobe.SKIN] = Color(TONES[look["skin"]])
