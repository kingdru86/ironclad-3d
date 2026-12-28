extends RefCounted
## Tells the world how much detail to draw (the "graphics_detail" contract).
##
## Level 0 = Very low, 1 = Low, 2 = Medium, 3 = High (the full world). The current level is kept in
## the engine metadata "graphics_detail", so a node built later reads it in `_ready`; and on every
## change each node in the scene group "graphics_detail" has `set_graphics_detail(level)` called.
## Any module can listen this way without knowing this one; with this module off the metadata is
## gone, so listeners draw the full world.

const META := "graphics_detail"
const GROUP := "graphics_detail"
const FULL := 3
## The guard's quality tiers (Auto preset) as detail levels.
const TIER_LEVELS := {"ULTRA": 3, "HIGH": 3, "BALANCED": 2, "SAFETY_FLOOR": 1}


## The level now in effect: the saved one, or High when no module has set one.
static func level() -> int:
	return int(Engine.get_meta(META, FULL))


## Sets the level and tells every listener. Values outside 0..3 are clamped; an unchanged level is
## not sent again.
static func set_level(value: int) -> void:
	var clamped := clampi(value, 0, FULL)
	if clamped == level() and Engine.has_meta(META):
		return
	Engine.set_meta(META, clamped)
	_tell(clamped)


## Puts the full world back and forgets the level (when the module is switched off).
static func clear() -> void:
	if Engine.has_meta(META):
		Engine.remove_meta(META)
	_tell(FULL)


static func _tell(value: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.call_group(GROUP, "set_graphics_detail", value)


## The level for one of the guard's quality tiers; Medium for a tier it does not know.
static func for_tier(tier: String) -> int:
	return int(TIER_LEVELS.get(tier, 2))
