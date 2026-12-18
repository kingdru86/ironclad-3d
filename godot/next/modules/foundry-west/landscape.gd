extends RefCounted

const Geometry = preload("res://modules/foundry-west/geometry.gd")
const Surface = Geometry.Surface
var rng := RandomNumberGenerator.new()

func plant(g: Geometry):
	rng.seed = 3323
	# Lawns along the avenue and between the blocks. Leave the cross streets clear.
	for side in [-1, 1]:
		for bank in [-1, 1]:
			for row in 3:
				var center := Vector3(side * 8.0, 0, bank * (28 + 60 * row))
				_meadow(g, center, Vector2(5.6, 38), 370)
				for offset in [-15, -2, 13]:
					_tree(g, center + Vector3(0, 0, offset), false)
			for x in [43, 92, 140]:
				_meadow(g, Vector3(side * x, 0, bank * 95), Vector2(12, 166), 320)
				for j in 10:
					_tree(g, Vector3(side * (x + rng.randf_range(-3, 3)), 0, bank * (18 + 16 * j)), false)
		_meadow(g, Vector3(-500, 0, side * 12), Vector2(500, 13), 7000)
		_meadow(g, Vector3(-500, 0, side * 86), Vector2(500, 135), 0)
		_hills(g, side)
		for i in 188:
			var x := rng.randf_range(-744, -264)
			var z := rng.randf_range(160, 245) if i >= 36 else rng.randf_range(10, 16)
			if z < 20 and absf(x + 500) < 19:
				continue
			_tree(g, Vector3(x, _height(x, z), side * z), i >= 36 or i % 3 == 0)

func _meadow(g: Geometry, center: Vector3, size: Vector2, count: int):
	g.part(center - Vector3.UP * 0.032, Vector3(size.x, 0.1, size.y), Color.WHITE, "box", Surface.GRASS)
	for i in count:
		var pos := center + Vector3(rng.randf_range(-0.5, 0.5) * size.x, 0, rng.randf_range(-0.5, 0.5) * size.y)
		if absf(pos.x + 500) < 2.5 and absf(pos.z) < 20:
			continue
		var h := rng.randf_range(0.16, 0.48)
		g.part(pos + Vector3.UP * (h / 2), Vector3(0.82, h, 0.82), Color("587327").lerp(Color("9eb141"), rng.randf()), "tuft", Surface.BLADE)

func _tree(g: Geometry, p: Vector3, pine: bool):
	var h := rng.randf_range(8, 15) if pine else rng.randf_range(5, 9)
	g.solid(p + Vector3.UP * (h * 0.25 - 0.2), Vector3(0.52, h * 0.5 + 0.4, 0.52), Color("4c3530"))
	if pine:
		for layer in 3:
			var span := h * (0.49 - 0.085 * layer)
			g.part(p + Vector3.UP * h * (0.41 + 0.18 * layer), Vector3(span, h * 0.53, span), Color("164c38").lightened(0.055 * layer), "pine", Surface.CROWN)
	else:
		var green := Color("346137").lerp(Color("859635"), rng.randf())
		for i in 6:
			var offset := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 5) * (1.32 if i < 5 else 0.0)
			offset.y = h * (0.79 if i == 5 else rng.randf_range(0.46, 0.65))
			g.part(p + offset, Vector3(3.5, h * 0.52, 3.6), green.lightened(i * 0.022), "leaves", Surface.CROWN)

func _height(x: float, z: float) -> float:
	return smoothstep(155, 260, z) * smoothstep(-250, -320, x) * (22 + 10 * sin(x * 0.047) + 6 * cos(z * 0.081 + x * 0.015))

func _hills(g: Geometry, side: int):
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-750, -250, 5):
		for z in range(150, 250, 5):
			for step in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				var px: float = x + step.x * 5
				var pz: float = z + step.y * 5
				surface.set_color(Color("729147").srgb_to_linear())
				surface.add_vertex(Vector3(px, _height(px, pz), side * pz))
	surface.index()
	surface.generate_normals(side < 0)
	var hills := MeshInstance3D.new()
	hills.mesh = surface.commit()
	hills.material_override = g.material
	g.root.add_child(hills)
	hills.create_trimesh_collision()
	var shape: ConcavePolygonShape3D = hills.get_child(0).get_child(0).shape
	shape.backface_collision = true
