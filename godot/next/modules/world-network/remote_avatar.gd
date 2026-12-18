extends Node3D
## Another player in the world: the shared placeholder figure with its character name
## above it. Positions arrive about ten times a second; the figure glides towards the
## newest one so movement looks smooth, and jumps straight there when it is far away.

const PlayerControllerType := preload("res://scripts/player_controller.gd")
## How quickly the figure catches up (per second); higher is snappier.
const FOLLOW_RATE := 12.0
## Beyond this distance the figure jumps instead of gliding (a teleport or respawn).
const SNAP_DISTANCE_M := 10.0

var target_position := Vector3.ZERO
var target_yaw := 0.0
var _placed := false
var _model: Node3D
var _label := Label3D.new()


func _init(character_name: String, character_class: String, peer_id := -1) -> void:
	name = "RemotePlayer"
	_model = PlayerControllerType.build_placeholder_model()
	_model.set_meta("actor_key", "p%d" % peer_id)
	add_child(_model)
	_label.text = character_name if character_class.is_empty() else "%s\n%s" % [character_name, character_class]
	_label.position = Vector3(0, 2.15, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.pixel_size = 0.005
	_label.outline_size = 10
	_label.modulate = Color("#ffe2a0")
	_label.no_depth_test = false
	add_child(_label)


func set_target(where: Vector3, yaw: float) -> void:
	target_position = where
	target_yaw = yaw
	if not _placed:
		position = where
		_model.rotation.y = yaw
		_placed = true


func _process(delta: float) -> void:
	if position.distance_to(target_position) > SNAP_DISTANCE_M:
		position = target_position
	else:
		position = position.lerp(target_position, 1.0 - exp(-FOLLOW_RATE * delta))
	_model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, 1.0 - exp(-FOLLOW_RATE * delta))
