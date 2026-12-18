extends Node3D
## A monster as the server reports it: a simple placeholder body by kind, its name and a
## life bar above it, gliding toward the newest reported position and standing on the
## ground under it. Selected monsters show a ring and a gold name.

## How quickly the body catches up (per second); higher is snappier.
const FOLLOW_RATE := 10.0
const SNAP_DISTANCE_M := 12.0
const BAR_CELLS := 12

var id := 0
var kind := ""
var display_name := ""
var level := 1
var hp := 1
var max_hp := 1
var target_position := Vector3.ZERO
var _placed := false
var _body := Node3D.new()
var _name := Label3D.new()
var _bar := Label3D.new()
var _ring := MeshInstance3D.new()


func _init(monster_id: int, kind_id: String, shown_name: String) -> void:
	id = monster_id
	kind = kind_id
	name = "Monster%d" % monster_id
	add_child(_body)
	_build_body(kind_id)
	for label in [_name, _bar]:
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.005
		label.outline_size = 10
		add_child(label)
	_name.text = shown_name
	display_name = shown_name
	_name.font_size = 36
	_name.position = Vector3(0, 2.25, 0)
	_name.modulate = Color("#f0d9c0")
	_bar.font_size = 30
	_bar.position = Vector3(0, 2.0, 0)
	_bar.modulate = Color("#e0444f")
	var ring := TorusMesh.new()
	ring.inner_radius = 0.75
	ring.outer_radius = 0.9
	_ring.mesh = ring
	_ring.material_override = _material(Color("#ffd36a"), true)
	_ring.position.y = 0.05
	_ring.visible = false
	add_child(_ring)
	set_life(1, 1)


func set_target(where: Vector3) -> void:
	target_position = where
	if not _placed:
		position = where
		_placed = true


func set_life(current: int, maximum: int) -> void:
	hp = current
	max_hp = maxi(maximum, 1)
	var filled := clampi(int(ceil(float(BAR_CELLS) * hp / max_hp)), 0, BAR_CELLS)
	_bar.text = "█".repeat(filled) + "░".repeat(BAR_CELLS - filled)


func set_selected(selected: bool) -> void:
	_ring.visible = selected
	_name.modulate = Color("#ffd36a") if selected else Color("#f0d9c0")


func _process(delta: float) -> void:
	var goal := target_position
	var ground: Variant = _ground_under(goal)
	if ground != null:
		goal.y = ground
	if position.distance_to(goal) > SNAP_DISTANCE_M:
		position = goal
	else:
		position = position.lerp(goal, 1.0 - exp(-FOLLOW_RATE * delta))
	var heading := Vector2(goal.x - position.x, goal.z - position.z)
	if heading.length() > 0.02:
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(heading.x, heading.y), 1.0 - exp(-FOLLOW_RATE * delta))


## The height of the ground below `where`, or null when nothing is below.
func _ground_under(where: Vector3) -> Variant:
	if not is_inside_tree():
		return null
	var query := PhysicsRayQueryParameters3D.create(where + Vector3.UP * 30.0, where + Vector3.DOWN * 60.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return null if hit.is_empty() else float(hit["position"].y)


func _build_body(kind_id: String) -> void:
	if kind_id.contains("hound"):
		_part(BoxMesh.new(), Vector3(0.6, 0.55, 1.3), Vector3(0, 0.6, 0), Color("#8a5a3c"))
		_part(BoxMesh.new(), Vector3(0.45, 0.42, 0.5), Vector3(0, 0.85, 0.75), Color("#6e4630"))
		for x in [-0.22, 0.22]:
			for z in [-0.45, 0.45]:
				_part(BoxMesh.new(), Vector3(0.14, 0.4, 0.14), Vector3(x, 0.2, z), Color("#4a3426"))
		_part(SphereMesh.new(), Vector3(0.12, 0.12, 0.12), Vector3(0.12, 0.95, 1.0), Color("#ff6a3a"), true)
		return
	var torso := CapsuleMesh.new()
	torso.radius = 0.38
	torso.height = 1.5
	_part(torso, Vector3.ONE, Vector3(0, 0.95, 0), Color("#7a4b3a"))
	_part(BoxMesh.new(), Vector3(0.5, 0.42, 0.45), Vector3(0, 1.9, 0), Color("#5c5f63"))
	_part(BoxMesh.new(), Vector3(0.36, 0.08, 0.05), Vector3(0, 1.92, 0.24), Color("#ff6a3a"), true)
	_part(BoxMesh.new(), Vector3(0.12, 0.9, 0.12), Vector3(0.5, 1.0, 0.25), Color("#9aa0a6"))


func _part(mesh: Mesh, size: Vector3, at: Vector3, color: Color, glow := false) -> void:
	if mesh is BoxMesh:
		mesh.size = size
	elif mesh is SphereMesh:
		mesh.radius = size.x
		mesh.height = size.x * 2.0
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.material_override = _material(color, glow)
	_body.add_child(part)


static func _material(color: Color, glow: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	if glow:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.2
	return material
