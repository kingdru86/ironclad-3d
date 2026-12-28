extends Node
## Shows its `target` only at a graphics detail level of `min_level` or more (the "graphics_detail"
## contract: engine metadata "graphics_detail", 0 Very low to 3 High; full detail when unset).
## Hidden, the target also stops processing, so it costs nothing. It sits beside the target rather
## than inside it, so code that walks the target's children never meets it.

const GROUP := "graphics_detail"
const META := "graphics_detail"
const FULL := 3

var min_level := 0
var target: Node


func _init(switched: Node, level_needed := 0) -> void:
	target = switched
	min_level = level_needed
	name = "DetailSwitch_" + str(switched.name)


func _ready() -> void:
	add_to_group(GROUP)
	set_graphics_detail(int(Engine.get_meta(META, FULL)))


func set_graphics_detail(level: int) -> void:
	if not is_instance_valid(target):
		return
	var shown := level >= min_level
	if target is Node3D:
		target.visible = shown
	target.process_mode = Node.PROCESS_MODE_INHERIT if shown else Node.PROCESS_MODE_DISABLED
