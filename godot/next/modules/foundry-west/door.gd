extends Area3D

const Ember = preload("res://materials/ember.gd")
## Local visual doors. Occupants hold them open until the last player leaves.
var hinge := Node3D.new()
var swing: Tween
var front := 1
var grain: Texture2D

func install(parent: Node3D, at: Vector3, facing: int, finish: Color, texture: Texture2D):
	grain = texture
	front = facing
	position = at
	collision_layer = 0
	collision_mask = WorldConfig.PHYSICS_LAYER_PLAYER
	var trigger := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.2,3,5.8)
	trigger.shape = box
	trigger.position.y = 1.4
	add_child(trigger)
	add_child(hinge)
	hinge.position.x = -0.8
	for i in 7:
		_piece(Vector3((i+0.5)*1.6/7,1.25,0),Vector3(0.226,2.49,0.075),finish.lightened(i%3*0.04),true)
	for y in [0.39,2.1]:
		_piece(Vector3(0.8,y,0),Vector3(1.59,0.105,0.105),Color("483728"),true)
		_piece(Vector3(0.31,y,front*0.062),Vector3(0.62,0.069,0.033),Color("242932"))
	_piece(Vector3(1.4,1.18,0),Vector3(0.09,0.24,0.19),Color("cda25f"))
	body_entered.connect(func(_b): _move(true))
	body_exited.connect(func(_b):
		if not has_overlapping_bodies(): _move(false))
	parent.add_child(self)

func _piece(center: Vector3, size: Vector3, colour: Color, timber := false):
	var part := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	part.mesh = shape
	if timber:
		var wood := ShaderMaterial.new()
		wood.shader = preload("res://modules/foundry-west/door.gdshader")
		wood.set_shader_parameter("grain",grain)
		wood.set_shader_parameter("stain",colour)
		wood.set_shader_parameter("extent",Vector2(size.x,size.y))
		wood.set_shader_parameter("seed",center.x*2.0+center.y+fposmod(position.x,7.0))
		part.material_override = wood
	else:
		var metal := Ember.solid(colour, 0.0, 0.38)
		metal.set_shader_parameter("metal", 0.62)
		part.material_override = metal
	part.position = center
	part.visibility_range_end = 76
	hinge.add_child(part)

func _move(opened: bool):
	if swing: swing.kill()
	swing = create_tween()
	swing.tween_property(hinge,"rotation:y",front*PI*0.51 if opened else 0.0,0.27).set_trans(Tween.TRANS_SINE)
