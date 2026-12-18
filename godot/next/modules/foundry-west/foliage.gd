extends RefCounted
## One shared outer shell per species. Local units are fractions of crown diameter.
static func build(species: int) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 551 + species
	var needle := species in [3,4,11,12,13,14]
	for i in range(36 if needle else 96):
		var a := TAU * i / 36.0 if needle else i * 2.39996
		var y := -0.52 if needle else 1.0 - (i + 0.5) / 48.0
		var outward := Vector3(cos(a), 0, sin(a))
		var side := outward.cross(Vector3.UP)
		var axis := outward * sqrt(1.0 - y * y) + Vector3.UP * y
		var across := axis.cross(side)
		var root := axis * 0.39
		if needle:
			root = outward * 0.22 + Vector3.DOWN * 0.18
		var tip := root + axis * (rng.randf_range(0.24, 0.37) if needle else rng.randf_range(0.132, 0.192))
		# A slender supporting twig follows the outer crown.
		_triangle(mesh, root - side * 0.004, root + side * 0.004, tip, 0.05)
		for j in range(11 if needle else 6):
			var sign_side := -1 if j % 2 else 1
			var base := root.lerp(tip, 0.27 + 0.7 * j / (11 if needle else 6))
			var length := rng.randf_range(0.042, 0.081)
			var direction := (axis + side * sign_side * rng.randf_range(0.48, 1.25) + across * rng.randf_range(-0.5, 0.5)).normalized()
			var end := base + direction * length + Vector3.DOWN * (0.105 if species == 5 else 0.014)
			var wide := direction.cross(across).normalized() * length
			var width: Vector3 = wide * [0.29, 0.39, 0.23, 0.055, 0.08,
				0.11, 0.31, 0.24, 0.36, 0.26, 0.42, 0.065, 0.09, 0.045, 0.10][species]
			var fold := across * length * 0.09
			var mid := base.lerp(end, 0.48)
			var value := rng.randf_range(0.35, 1.0)
			_triangle(mesh, base, mid + width + fold, end, value)
			_triangle(mesh, base, end, mid - width + fold, value * 0.82,true)
			if species == 1:
				_triangle(mesh, base, mid + width * 1.5, mid - width * 1.5, value * 0.93)
	return mesh.commit()

static func _triangle(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: float, reverse := false):
	var normal := (b - a).cross(c - a).normalized()
	if normal.y < 0:
		normal = -normal
	for v in [a, b, c]:
		mesh.set_normal(normal.lerp(Vector3.UP, 0.50).normalized())
		mesh.set_uv(Vector2(tint, 0))
		# Encode the fold and distance along the leaf independently of tint.
		var terminal := b if reverse else c
		var edge := c if reverse else b
		mesh.set_uv2(Vector2(1 if v==edge else 0,1.0 if v==terminal else (0.0 if v==a else 0.48)))
		mesh.add_vertex(v)

# A cluster of arching whips. Each leaflet is folded along its own midrib.
static func willow() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 345
	for i in 42:
		var angle := i*2.39996
		var radial := Vector3(cos(angle),0,sin(angle))
		var side := radial.cross(Vector3.UP)
		var reach := rng.randf_range(0.29,0.61)
		var drop := rng.randf_range(0.42,1.0)
		var last := Vector3.ZERO
		for j in range(1,19):
			var t := j/18.0
			var tip := radial*reach*(1-exp(-t*8.0))+side*0.043*sin(t*6.0+angle)-Vector3.UP*drop*t*t
			_triangle(mesh,last-side*0.003,last+side*0.003,tip,0.33)
			if j>2:
				for sign_x in [-1,1]:
					var end: Vector3 = tip+side*sign_x*rng.randf_range(0.036,0.091)+radial*0.03-Vector3.UP*rng.randf_range(0.04,0.085)
					var mid := tip.lerp(end,0.43)
					var across: Vector3 = (side+radial*sign_x)*0.012
					var tone := rng.randf_range(0.48,1.0)
					_triangle(mesh,tip,mid+across,end,tone)
					_triangle(mesh,tip,end,mid-across+Vector3.UP*0.008,tone*0.78,true)
			last = tip
	return mesh.commit()
