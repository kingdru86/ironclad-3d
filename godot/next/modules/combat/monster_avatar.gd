extends Node3D
## A monster as the server reports it: a simple placeholder body by kind, its name and a
## life bar above it, gliding toward the newest reported position and standing on the
## ground under it. Selected monsters show a ring and a gold name.

## How quickly the body catches up (per second); higher is snappier.
const FOLLOW_RATE := 10.0
const SNAP_DISTANCE_M := 12.0
const BAR_CELLS := 12

var id := 0
var look := 0
var kind := ""
var display_name := ""
var level := 1
var hp := 1
var max_hp := 1
var target_position := Vector3.ZERO
var _anim: AnimationPlayer
var _rig: Skeleton3D
var _tissue: ShaderMaterial
var _focus: Variant
var _facing: Variant
var _speed := 0.0
var _serial := -1
var _striking := false
var _placed := false
var _body := Node3D.new()
var _name := Label3D.new()
var _bar := Label3D.new()
var _ring := MeshInstance3D.new()


var visual: Node3D

func _init(monster_id: int, kind_id: String, shown_name: String, custom: Node3D = null, appearance := -1) -> void:
	look = monster_id%8 if appearance<0 else clampi(appearance,0,7)
	id = monster_id
	kind = kind_id
	name = "Monster%d" % monster_id
	_body.set_meta("actor_key", "m%d" % monster_id)
	_body.set_meta("actor_kind", kind_id)
	if kind in ["undead_walker","infected_RustHound"]:
		_body.set_meta("dress_model",preload("res://modules/combat/decay.gd").dress.bind(kind,look))
	_body.add_to_group("actor_visuals")
	add_child(_body)
	visual = custom
	if visual:
		_body.add_child(visual)
	else:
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
	if visual:
		_bar.position.y = float(visual.get_meta("bar_height",2.0))
		_name.position.y = _bar.position.y+0.25
	set_life(1, 1)


func confirmed_attack(where: Vector3):
	if visual and visual.has_method("strike"):
		var offset := where-global_position
		if Vector2(offset.x,offset.z).length()>0.01:
			_body.rotation.y = atan2(offset.x,offset.z)
		visual.strike()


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
	var before := position
	var goal := target_position
	var ground: Variant = _ground_under(goal)
	if ground != null:
		goal.y = ground
	if position.distance_to(goal) > SNAP_DISTANCE_M:
		position = goal
	else:
		position = position.lerp(goal, 1.0 - exp(-FOLLOW_RATE * delta))
	var heading := Vector2(goal.x - position.x, goal.z - position.z)
	if visual and visual.has_method("drive"):
		visual.drive(delta,minf(8.0,position.distance_to(before)/maxf(delta,0.001)))
	if _anim:
		_move_carrion(delta, before, heading)
	elif heading.length() > 0.02:
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(heading.x, heading.y), 1.0 - exp(-FOLLOW_RATE * delta))


## The height of the ground below `where`, or null when nothing is below.
func _ground_under(where: Vector3) -> Variant:
	if not is_inside_tree():
		return null
	var query := PhysicsRayQueryParameters3D.create(where + Vector3.UP * 30.0, where + Vector3.DOWN * 60.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return null if hit.is_empty() else float(hit["position"].y)


func _build_body(kind_id: String) -> void:
	if kind_id == "carrion" and ResourceLoader.exists("res://modules/combat/carrion.glb"):
		var model := (load("res://modules/combat/carrion.glb") as PackedScene).instantiate()
		_body.add_child(model)
		preload("res://scripts/mesh_detail.gd").imported(model,"elite")
		_tissue = preload("res://modules/combat/decay.gd").dress(model,kind_id,look)
		_anim = model.get_node("AnimationPlayer")
		_rig = model.get_node("Carrion/Skeleton3D")
		preload("res://scripts/gait_filter.gd").apply(_anim,
			{"Spine":0.35,"Chest":0.26,"Pelvis":0.38,"ArmRLower":0.35,"LegRLower":0.41,
			"ArmLLower":0.74,"LegLLower":0.78,"Nape":0.16,"Neck":0.25,"Skull":0.2},
			{"Skull":Vector3(0.13,0.0,-0.17)},0.16)
		# World movement is replicated. Extract the GLB's forward travel only.
		_anim.root_motion_track = NodePath("Carrion/Skeleton3D:Root")
		for clip in ["Run", "Walk", "Idle"]:
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_anim.play("Idle")
		return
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


func sync_motion(row: Dictionary, focus: Variant, facing: Variant) -> void:
	if not _anim:
		return
	_focus = focus
	_facing = facing
	var clip := str(row.get("clip", ""))
	var serial := int(row.get("serial", -1))
	if clip not in ["Pounce", "Claw Swipe", "Bite"]:
		_striking = false
		return
	var age := clampf(float(row.get("age", 0)) / 1000.0, 0, _anim.get_animation(clip).length)
	if serial != _serial:
		_serial = serial
		_striking = true
		_anim.speed_scale = 1.0
		_anim.play(clip, 0.09)
		_anim.seek(age, true)
	elif _striking and absf(_anim.current_animation_position - age) > 0.16:
		_anim.seek(age, true)


func _move_carrion(delta: float, before: Vector3, heading: Vector2) -> void:
	if _facing != null:
		heading = Vector2(_facing.x, _facing.z)
	elif _focus != null:
		heading = Vector2(_focus.x - position.x, _focus.z - position.z)
	if heading.length() > 0.02:
		var turn := wrapf(atan2(heading.x, heading.y) - _body.rotation.y, -PI, PI)
		_body.rotation.y += clampf(turn, -9.0 * delta, 9.0 * delta)
	var velocity := Vector2(position.x - before.x, position.z - before.z).length() / maxf(delta, 0.001)
	_speed = lerpf(_speed, velocity, 1.0 - exp(-12.0 * delta))
	if not _striking or not _anim.is_playing():
		var clip := "Idle"
		if _speed > (1.18 if _anim.current_animation == "Run" else 1.5):
			clip = "Run"
		elif _speed > 0.16:
			clip = "Walk"
		if _anim.current_animation != clip:
			_anim.play(clip, 0.14)
		var nominal := 1.93 if clip == "Run" else 0.72
		_anim.speed_scale = 1.0 if clip == "Idle" else clampf(_speed / nominal, 0.56, 1.92)
	if _anim.is_playing():
		var phase := TAU*_anim.current_animation_position/maxf(_anim.current_animation_length,0.01)
		_tissue.set_shader_parameter("contraction",Vector2(0.21*sin(phase),0.46*cos(phase)*minf(1,_speed)))
	for eye in ["EyeL", "EyeR"]:
		var index := _rig.find_bone(eye)
		var aim := Quaternion.IDENTITY
		if _focus != null:
			var local := _rig.to_local(_focus + Vector3.UP * 1.25)
			var skull := _rig.get_bone_global_pose(_rig.get_bone_parent(index))
			var dir: Vector3 = ((skull.affine_inverse() * local) - _rig.get_bone_rest(index).origin).normalized()
			aim = Quaternion.from_euler(Vector3(-asin(clampf(dir.y, -0.38, 0.38)), clampf(atan2(dir.x, dir.z), -0.72, 0.72), 0))
		_rig.set_bone_pose_rotation(index, _rig.get_bone_pose_rotation(index).slerp(aim, 1.0 - exp(-16.0 * delta)))
