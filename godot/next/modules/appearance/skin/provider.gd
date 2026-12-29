extends "res://modules/appearance/part.gd"
## Skin tones. The ids are the server's; the colours are only here.

## Lightest to deepest, the order the picker shows them in.
const TONES := {"porcelain": "f6dcc6", "fair": "eac09c", "warm": "d99f73", "olive": "c39a6b", "tan": "b9784c",
	"bronze": "a0623a", "chestnut": "8e5533", "brown": "7f4a2b", "deep": "5e3520", "ebony": "3f2417"}
const Wardrobe := preload("res://modules/appearance/wardrobe.gd")


func part_id() -> String:
	return "appearance-skin"


func option() -> Dictionary:
	return {"key": "skin", "title": "SKIN TONE", "page": "body", "default": "tan",
		"choices": TONES.keys().map(func(id): return [id, str(id).capitalize(), Color(TONES[id])])}


func dress(look: Dictionary, recipe: Dictionary) -> void:
	if TONES.has(look.get("skin")):
		recipe["swaps"][Wardrobe.SKIN] = Color(TONES[look["skin"]])
