extends RefCounted

const Geometry = preload("res://modules/foundry-west/geometry.gd")
const Surface = Geometry.Surface
var grass := preload("res://modules/foundry-west/grass/nearby.gd").new()
const Trees = preload("res://modules/foundry-west/trees.gd")
var counts := [0, 0]
var rng := RandomNumberGenerator.new()

func plant(g: Geometry):
	rng.seed = 3323
	grass.name = "NearGrass"
	g.root.add_child(grass)
	for rect in g.footprints:
		grass.excluded.append(rect.grow(0.25))
	grass.excluded.append(Rect2(-502.2, -18, 4.4, 36))
	grass.excluded.append(Rect2(-515, -31, 6, 6))
	for field in [-680, -565, -420, -305]:
		for bank in [-1, 1]:
			grass.excluded.append(Rect2(field - 45, bank * 85 - 65, 90, 130))
	# Lawns along the avenue and between the blocks. Leave the cross streets clear.
	for side in [-1, 1]:
		for bank in [-1, 1]:
			for row in 3:
				var center := Vector3(side * 8.0, 0, bank * (28 + 60 * row))
				_meadow(g, center, Vector2(5.6, 38))
				for offset in [-15, -2, 13]:
					_tree(g, center + Vector3(0, 0, offset), false)
			for x in [43, 92, 140]:
				_meadow(g, Vector3(side * x, 0, bank * 95), Vector2(12, 166))
				for j in 10:
					_tree(g, Vector3(side * (x + rng.randf_range(-3, 3)), 0, bank * (18 + 16 * j)), false)
		_meadow(g, Vector3(-500, 0, side * 12), Vector2(500, 13))
		_meadow(g, Vector3(-500, 0, side * 86), Vector2(500, 135))
		_hills(g, side)
		for i in 188:
			var x := rng.randf_range(-744, -264)
			var z := rng.randf_range(160, 245) if i >= 36 else rng.randf_range(10, 16)
			if z < 20 and absf(x + 500) < 19:
				continue
			_tree(g, Vector3(x, _height(x, z), side * z), i >= 36 or i % 3 == 0)

func _meadow(g: Geometry, center: Vector3, size: Vector2):
	g.part(center - Vector3.UP * 0.032, Vector3(size.x, 0.1, size.y), Color.WHITE, "box", Surface.GRASS)
	grass.lawns.append(Rect2(Vector2(center.x, center.z) - size / 2, size))

func _tree(g: Geometry, p: Vector3, pine: bool):
	var group := int(pine)
	var index: int = counts[group]
	counts[group] += 1
	var species := 3 + index % 2 if pine else index % 3
	var variant := floori(float(index) / (2 if pine else 3)) % 5
	Trees.plant(g, p, species, variant, rng.randf_range(0.88, 1.09), rng.randf_range(0, TAU))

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
	hills.material_override = g.turf
	g.root.add_child(hills)
	hills.create_trimesh_collision()
	var shape: ConcavePolygonShape3D = hills.get_child(0).get_child(0).shape
	shape.backface_collision = true
