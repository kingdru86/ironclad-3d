extends "res://modules/appearance/part.gd"
## Hair colours. The ids are the server's; the colours are only here.

const COLORS := {"navy": "1e2b58", "black": "17161c", "brown": "4a2c1c", "auburn": "7a3320", "red": "b8402a", "blonde": "e3b95c",
	"white": "e6e2e6", "silver": "9aa3b5", "teal": "1f8a8c", "violet": "6a3fa0"}
const Wardrobe := preload("res://modules/appearance/wardrobe.gd")


func part_id() -> String:
	return "appearance-hair"


func option() -> Dictionary:
	return {"key": "hair", "title": "HAIR COLOR", "page": "hair", "default": "navy",
		"choices": COLORS.keys().map(func(id): return [id, str(id).capitalize(), Color(COLORS[id])])}


func dress(look: Dictionary, recipe: Dictionary) -> void:
	if COLORS.has(look.get("hair")):
		recipe["swaps"][Wardrobe.HAIR] = Color(COLORS[look["hair"]])
