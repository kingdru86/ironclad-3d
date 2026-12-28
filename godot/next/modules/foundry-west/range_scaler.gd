extends Node
## Draws distant scenery closer in at lower graphics detail levels: every scenery mesh under its
## parent that fades out with distance (visibility_range_end) has that distance multiplied by the
## level's factor. Meshes added later (streamed patches) are scaled as they arrive. People and
## monsters (anything under an "actor_visuals" anchor) keep their own distances, so nobody you
## could meet vanishes sooner. Follows the "graphics_detail" contract (engine metadata
## "graphics_detail", 0 Very low to 3 High).

const GROUP := "graphics_detail"
const META := "graphics_detail"
const FULL := 3
## Share of the full fade distance at each level.
const FACTORS := [0.5, 0.65, 0.85, 1.0]
## Where each mesh's own distances are kept, so changing level never compounds.
const ORIGINAL := &"detail_range"

var factor := 1.0


func _ready() -> void:
	name = "RangeScaler"
	add_to_group(GROUP)
	get_tree().node_added.connect(_on_added)
	set_graphics_detail(int(Engine.get_meta(META, FULL)))


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_added):
		get_tree().node_added.disconnect(_on_added)


func set_graphics_detail(level: int) -> void:
	factor = FACTORS[clampi(level, 0, FULL)]
	var root := get_parent()
	if root == null:
		return
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		scale_range(node)


func _on_added(node: Node) -> void:
	if node is GeometryInstance3D and get_parent() != null and get_parent().is_ancestor_of(node):
		# Their own scripts set the distances while being added: scale once those are in place.
		scale_range.call_deferred(node)


## Sets `node`'s fade distances to its own ones times the current factor (scenery only).
func scale_range(node: GeometryInstance3D) -> void:
	if not is_instance_valid(node) or is_actor(node):
		return
	if not node.has_meta(ORIGINAL):
		if node.visibility_range_end <= 0.0:
			return
		node.set_meta(ORIGINAL, Vector2(node.visibility_range_begin, node.visibility_range_end))
	var own: Vector2 = node.get_meta(ORIGINAL)
	node.visibility_range_begin = own.x * factor
	node.visibility_range_end = own.y * factor


## True when `node` belongs to a person or monster (it sits under an "actor_visuals" anchor).
static func is_actor(node: Node) -> bool:
	var at := node
	while at != null:
		if at.is_in_group("actor_visuals"):
			return true
		at = at.get_parent()
	return false
