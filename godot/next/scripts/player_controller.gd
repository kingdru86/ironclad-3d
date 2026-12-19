class_name PlayerController
extends CharacterBody3D

## Core third-person movement contract. It owns the collision capsule, a
## placeholder visual model, camera-relative walking/sprinting, jumping, gravity,
## world bounds and fall recovery. It knows nothing about combat, UI or the
## network: callers drive it through the public properties below, and a future
## authoritative server transport can read position/velocity/facing_yaw.
##
## Public contract
##   enabled       - when false the controller is frozen and velocity is cleared.
##   move_input    - Vector2, x = right, y = back (same as Input.get_vector).
##   touch_move    - optional on-screen pad; overrides keyboard when non-zero.
##   sprint_input  - hold to run.
##   camera_yaw    - radians; movement is relative to this heading.
##   request_jump() / teleport(position)
##   signals: jumped, landed(impact_speed), fell_out (dropped below fall_respawn_y and
##            was moved to respawn_position)
##   build_placeholder_model() - the same figure, without physics, for other players

const Config = preload("res://scripts/world_config.gd")

signal jumped
signal landed(impact_speed:float)
signal fell_out

@export var walk_speed := Config.PLAYER_WALK_SPEED_MPS
@export var sprint_speed := Config.PLAYER_SPRINT_SPEED_MPS
@export var jump_speed := Config.PLAYER_JUMP_SPEED_MPS
@export var gravity_scale := Config.PLAYER_GRAVITY_SCALE
@export var ground_acceleration := 40.0
@export var air_acceleration := 8.0
@export var turn_speed := 12.0
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12
@export var terminal_velocity := 40.0
@export var fall_respawn_y := -25.0

var enabled := false:
	set(value):
		enabled = value
		if not value:
			velocity = Vector3.ZERO
			move_input = Vector2.ZERO
			sprint_input = false
var use_input_actions := true
var move_input := Vector2.ZERO
var touch_move := Vector2.ZERO
var sprint_input := false
var camera_yaw := 0.0
var facing_yaw := 0.0
var bounds := Rect2()
var respawn_position := Vector3.ZERO
var model:Node3D

var _coyote_left := 0.0
var _jump_buffer_left := 0.0

func _init():
	collision_layer = Config.PHYSICS_LAYER_PLAYER
	collision_mask = Config.PHYSICS_LAYER_WORLD
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)
	var shape := CapsuleShape3D.new()
	shape.radius = Config.PLAYER_CAPSULE_RADIUS_M
	shape.height = Config.PLAYER_HEIGHT_M
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = Config.PLAYER_HEIGHT_M * 0.5
	add_child(collider)
	model = build_placeholder_model()
	add_child(model)

func _ready():
	_ensure_input_actions()

func request_jump():
	_jump_buffer_left = jump_buffer_time

func teleport(target:Vector3):
	position = target
	velocity = Vector3.ZERO
	_coyote_left = 0.0
	_jump_buffer_left = 0.0

func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()

func _physics_process(delta:float):
	if not enabled:
		return
	if position.y < fall_respawn_y:
		teleport(respawn_position)
		fell_out.emit()
		return
	if use_input_actions:
		_poll_inputs()

	var input := move_input.limit_length(1.0)
	var wish := Basis(Vector3.UP, camera_yaw) * Vector3(input.x, 0.0, input.y)
	var speed := sprint_speed if sprint_input and input.length() > 0.1 else walk_speed
	var accel := ground_acceleration if is_on_floor() else air_acceleration
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(wish * speed, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if is_on_floor():
		_coyote_left = coyote_time
	else:
		_coyote_left = maxf(0.0, _coyote_left - delta)
		var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
		velocity.y = maxf(velocity.y - gravity * gravity_scale * delta, -terminal_velocity)
	_jump_buffer_left = maxf(0.0, _jump_buffer_left - delta)
	if _jump_buffer_left > 0.0 and _coyote_left > 0.0:
		velocity.y = jump_speed
		_jump_buffer_left = 0.0
		_coyote_left = 0.0
		jumped.emit()

	var was_on_floor := is_on_floor()
	var fall_speed := velocity.y
	move_and_slide()
	if not was_on_floor and is_on_floor():
		landed.emit(maxf(0.0, -fall_speed))

	if bounds.has_area():
		position.x = clampf(position.x, bounds.position.x, bounds.end.x)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)

	if wish.length_squared() > 0.0001:
		facing_yaw = atan2(-wish.x, -wish.z)
	model.rotation.y = lerp_angle(model.rotation.y, facing_yaw, 1.0 - exp(-turn_speed * delta))

func _poll_inputs():
	move_input = touch_move if touch_move.length_squared() > 0.0 else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	sprint_input = Input.is_action_pressed("sprint")
	if Input.is_action_just_pressed("jump"):
		request_jump()

static func _ensure_input_actions():
	_add_key_action("jump", KEY_SPACE)
	_add_key_action("sprint", KEY_SHIFT)

static func _add_key_action(action:StringName, key:Key):
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)

## Placeholder figure sized to the 1.8 m reference height, facing -Z. Visual only: no
## collision, so it can also stand in for other players.
static func build_placeholder_model() -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	# Optional visual providers can decorate this anchor without replacing physics.
	root.add_to_group("actor_visuals")
	root.set_meta("actor_kind", "player")
	root.set_meta("actor_key", "local")
	_add_capsule(root, Vector3(0, 0.45, 0), Color("#3d4f63"), 0.17, 0.9)
	_add_capsule(root, Vector3(0, 1.17, 0), Color("#4e79a1"), 0.27, 0.86)
	var head := SphereMesh.new()
	head.radius = 0.2
	head.height = 0.4
	_add_part(root, head, Vector3(0, 1.6, 0), Color("#d59a73"))
	var pack := BoxMesh.new()
	pack.size = Vector3(0.38, 0.5, 0.18)
	_add_part(root, pack, Vector3(0, 1.2, 0.26), Color("#8b633d"))
	var weapon := BoxMesh.new()
	weapon.size = Vector3(0.07, 1.0, 0.07)
	var blade := _add_part(root, weapon, Vector3(0.38, 1.05, -0.12), Color("#d4dde1"), true)
	blade.rotation.z = -0.25
	return root

static func _add_capsule(parent:Node3D, pos:Vector3, color:Color, radius:float, height:float) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	return _add_part(parent, mesh, pos, color)

static func _add_part(parent:Node3D, mesh:Mesh, pos:Vector3, color:Color, emissive:=false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.4
	instance.material_override = material
	parent.add_child(instance)
	return instance
