extends "res://scripts/screens/screen_base.gd"
## Builds the 3D city and the player. Pure scene construction; no account or network logic.

const WorldConfigType = preload("res://scripts/world_config.gd")


func mat(color:Color, emission := false):
	var material = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	if emission:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.4
	return material


func solid_cube(pos:Vector3, size:Vector3, color:Color):
	# Visible box that also blocks the player and the camera arm (world physics layer).
	cube(pos, size, color)
	var body = StaticBody3D.new()
	body.position = pos
	body.collision_layer = WorldConfigType.PHYSICS_LAYER_WORLD
	body.collision_mask = 0
	var shape = BoxShape3D.new()
	shape.size = size
	var collider = CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	world_root.add_child(body)


func cube(pos:Vector3, size:Vector3, color:Color):
	var mesh = BoxMesh.new()
	mesh.size = size
	var instance = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = mat(color)
	world_root.add_child(instance)


func cylinder(pos:Vector3, height: float, radius: float, color:Color):
	var mesh = CylinderMesh.new()
	mesh.height = height
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 8
	var instance = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = mat(color)
	world_root.add_child(instance)


func sphere(pos:Vector3, radius: float, color:Color):
	var mesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius*2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var instance = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = mat(color)
	world_root.add_child(instance)


func building(pos:Vector3, size:Vector3, wall:Color, roof:Color, windows := true):
	solid_cube(pos + Vector3.UP*size.y*0.5, size, wall)
	cube(pos + Vector3.UP*(size.y + 0.12), Vector3(size.x + 0.22, 0.18, size.z + 0.22), roof)
	# Standard human door: 0.9m wide by 2.1m high. The building shell
	# remains tall enough for an 8–10ft interior ceiling.
	cube(pos + Vector3(0, 1.05, size.z*0.5 + 0.02), Vector3(0.9, 2.1, 0.06), Color("#26343a"))
	cube(pos + Vector3(0, 0.04, size.z*0.5 + 0.08), Vector3(1.08, 0.08, 0.22), Color("#b38a52"))
	if windows:
		for x in [-0.3, 0.3]:
			cube(pos + Vector3(x*size.x, size.y*0.58, size.z*0.5 + 0.015), Vector3(0.25, 0.3, 0.03), Color("#f6c96b"))
			cube(pos + Vector3(size.x*0.5 + 0.015, size.y*0.58, x*size.z), Vector3(0.03, 0.3, 0.25), Color("#f6c96b"))


func tree(pos:Vector3):
	cylinder(pos + Vector3.UP*0.7, 1.4, 0.11, Color("#6b4933"))
	sphere(pos + Vector3.UP*1.55, 0.6, Color("#4f9862"))
	sphere(pos + Vector3(-0.3, 1.45, 0.05), 0.42, Color("#6caf68"))


func street_lamp(pos:Vector3):
	cylinder(pos + Vector3.UP*1.0, 2.0, 0.06, Color("#303b46"))
	cube(pos + Vector3.UP*2.03, Vector3(0.32, 0.08, 0.32), Color("#f6c96b"))


var environment_provider


func build_world():
	# One world per session. Catalog order defines priority.
	for entry in module_manager.list_modules():
		if entry.state != "enabled" or "world_environment" not in entry.capabilities:
			continue
		var provider = module_manager.modules[entry.id].provider
		if provider != null and provider.has_method("build_environment"):
			environment_provider = provider
			break
	if environment_provider == null:
		_baseline_geometry()
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.add_to_group("graphics_sun")
	app.add_child(sun)
	var environment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.add_to_group("sky_environment")
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#8db7c7")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color.WHITE
	environment.environment.ambient_light_energy = 0.7
	if environment_provider != null:
		player.bounds = environment_provider.build_environment(world_root, environment.environment)
		if environment_provider.has_method("configure_lighting"):
			environment_provider.configure_lighting(world_root,sun,environment.environment)
	app.add_child(environment)
	build_player()


func _baseline_geometry():
	solid_cube(Vector3(0, -0.2, 0), Vector3(34, 0.4, 34), Color("#59745d"))
	for x in range(-14, 15, 4):
		cube(Vector3(x, 0.015, 0), Vector3(0.1, 0.03, 32), Color("#c9b483"))
	for z in range(-14, 15, 4):
		cube(Vector3(0, 0.02, z), Vector3(32, 0.03, 0.1), Color("#c9b483"))
	# Layered architecture gives the new third-person slice a readable town silhouette.
	building(Vector3(-7, 0, -5), Vector3(5, 2.8, 5), Color("#506a75"), Color("#263d4a"))
	building(Vector3(7, 0, 0), Vector3(5, 3.2, 5), Color("#765e50"), Color("#493a36"))
	building(Vector3(-4, 0, 8), Vector3(5, 2.7, 5), Color("#5d765c"), Color("#334b3d"))
	building(Vector3(7, 0, 8), Vector3(4, 2.6, 4), Color("#777a7c"), Color("#3f5058"))
	for pos in [Vector3(-13, 0, -12), Vector3(-13, 0, 11), Vector3(13, 0, -11), Vector3(13, 0, 12), Vector3(-2, 0, -12), Vector3(3, 0, 12)]:
		tree(pos)
	for pos in [Vector3(-3, 0, -3), Vector3(3, 0, -3), Vector3(-3, 0, 3), Vector3(4, 0, 5), Vector3(-11, 0, 0), Vector3(11, 0, 4)]:
		street_lamp(pos)
	# Factory stacks and tanks form the industrial skyline.
	for x in [-8.0, -6.7, -5.4]:
		cylinder(Vector3(x, 2.9, -5), 3.4, 0.22, Color("#9c5b46"))
	for x in [5.2, 6.2, 7.2]:
		cylinder(Vector3(x, 2.1, 3.0), 2.0, 0.35, Color("#9aa5a5"))
	for x in [-10, -8, -6]:
		cube(Vector3(x, 0.2, 8), Vector3(0.12, 0.28, 4.2), Color("#68a45d"))
		sphere(Vector3(x, 0.42, 8), 0.16, Color("#e6ad63"))
	# Greenhouse frames and glass-like roof strips.
	for x in [8.0, 10.0, 12.0]:
		for z in [7.0, 11.0]:
			cube(Vector3(x, 1.1, z), Vector3(0.09, 2.2, 0.09), Color("#c5d7d1"))
	for z in [7.0, 11.0]:
		cube(Vector3(10, 2.2, z), Vector3(4.2, 0.08, 0.08), Color("#d8e8df"))
	var blocks := [
		[Vector3(-7, 1, -5), Vector3(5, 2, 5), Color("#4c6670")],
		[Vector3(7, 1, 0), Vector3(5, 2, 5), Color("#6c5648")],
		[Vector3(-4, 1, 8), Vector3(5, 2, 5), Color("#556b54")],
		[Vector3(7, 0.8, 8), Vector3(4, 1.6, 4), Color("#6d6f72")],
	]
	for data in blocks:
		cube(data[0], data[1], data[2])
	# Greenhouse and farm plots are part of the first playable town slice.
	cube(Vector3(-8, 0.06, 8), Vector3(6, 0.1, 5), Color("#6e513a"))
	for x in [-10, -8, -6]:
		cube(Vector3(x, 0.14, 8), Vector3(0.12, 0.12, 4.5), Color("#66a45c"))
	for x in [-10, -8, -6]:
		cube(Vector3(x, 0.18, 8), Vector3(0.3, 0.08, 0.3), Color("#e2a85f"))
	for z in [-1.5, 1.5]:
		cube(Vector3(10, 1.4, z), Vector3(5, 2.8, 0.1), Color("#77b8bd"))


func build_player():
	# Collision, model and movement live in the core PlayerController contract.
	app.add_child(player)
