extends RefCounted
## Pure rules for the player plate: where its pieces go and what its lines say. No nodes here,
## so it is easy to test.

const HudLayout := preload("res://scripts/screens/hud_layout.gd")
## Sizes at full scale. The portrait sits at the top-left; the plate runs out to its right,
## tucked half under it, with three rows: power, name, then class and effects.
const PORTRAIT := 96.0
const BADGE := 34.0
const PLATE := Vector2(290, 94)
const ROW_POWER := Rect2(0, 0, 200, 26)
const ROW_NAME := Rect2(0, 30, 290, 34)
const ROW_INFO := Rect2(0, 68, 290, 26)
const NAME_LIMIT := 18


## {"scale", "portrait": Rect2, "badge": Rect2, "plate": Rect2} for a screen of size `view`.
static func layout(view: Vector2) -> Dictionary:
	var s := HudLayout.scale_for(view)
	var edge := HudLayout.EDGE
	var portrait := Rect2(Vector2(edge, edge), Vector2.ONE * floorf(PORTRAIT * s))
	var badge_size := floorf(BADGE * s)
	var badge := Rect2(Vector2(portrait.position.x - 2.0, portrait.end.y - badge_size + 2.0), Vector2.ONE * badge_size)
	var plate := Rect2(Vector2(portrait.position.x + portrait.size.x * 0.5, portrait.position.y + 1.0), (PLATE * s).floor())
	return {"scale": s, "portrait": portrait, "badge": badge, "plate": plate}


## A row's rectangle inside the plate, scaled; rows start right of the portrait's edge.
static func row_rect(row: Rect2, scale: float, portrait_half: float) -> Rect2:
	return Rect2(Vector2(portrait_half + 6.0 + row.position.x * scale, row.position.y * scale),
		(row.size * scale).floor())


static func name_text(name: String) -> String:
	var clean := name.strip_edges()
	if clean.is_empty():
		return "Survivor"
	return clean if clean.length() <= NAME_LIMIT else clean.substr(0, NAME_LIMIT - 1) + "…"


static func power_text(bp: int) -> String:
	return "Power  %d" % maxi(bp, 0)


## How many timed effects the combat snapshot says are on the player.
static func effect_count(statuses: Variant) -> int:
	if typeof(statuses) != TYPE_DICTIONARY:
		return 0
	var count := 0
	for id in statuses:
		if float(statuses[id]) > 0.0:
			count += 1
	return count


static func effects_text(count: int) -> String:
	return "Effects x%d" % maxi(count, 0)
