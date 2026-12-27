extends Node3D
## One of the village's people, standing where the server says: a stand-in body that the
## appearance module dresses (through the shared "actor_visuals" contract and its look), with the
## name and trade above the head. A ring shows who you are talking to.

var id := ""
var display_name := ""
var role := ""
var _body := Node3D.new()
var _ring := MeshInstance3D.new()


func _init(npc_id: String, shown_name: String, shown_role: String, at: Vector3, facing: float) -> void:
	id = npc_id
	display_name = shown_name
	role = shown_role
	name = "Townsfolk_" + npc_id
	position = at
	rotation.y = facing
	_body.name = "Body"
	_body.set_meta("actor_key", key_for(npc_id))
	_body.set_meta("actor_kind", "player")
	_body.add_to_group("actor_visuals")
	var stand_in := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.75
	stand_in.mesh = capsule
	stand_in.position.y = 0.875
	_body.add_child(stand_in)
	add_child(_body)
	var label := Label3D.new()
	label.name = "Name"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.005
	label.outline_size = 10
	label.font_size = 34
	label.position = Vector3(0, 2.3, 0)
	label.modulate = Color("#ffe08a")
	label.text = shown_name if shown_role.is_empty() else "%s\n<%s>" % [shown_name, shown_role]
	label.no_depth_test = false
	add_child(label)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.6
	torus.outer_radius = 0.72
	_ring.mesh = torus
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#7fd3ff")
	_ring.material_override = glow
	_ring.position.y = 0.05
	_ring.visible = false
	add_child(_ring)


## The key the look and the animation know this person by.
static func key_for(npc_id: String) -> String:
	return "npc_" + npc_id


func set_selected(selected: bool) -> void:
	_ring.visible = selected
