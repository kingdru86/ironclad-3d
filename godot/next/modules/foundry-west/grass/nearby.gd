extends Node3D
## Fixed four-metre patches around the camera. World seeds keep the same growth on return.
const CELL := 4
const ROW := 14
const RADIUS := 3
const TALL := 24
const FILL := 64
var lawns: Array[Rect2] = []
var excluded: Array[Rect2] = []
var patches := {}
var center := Vector2i.MAX
var tuft: ArrayMesh
var dense: ArrayMesh
var mat := ShaderMaterial.new()

func _ready():
	tuft = _blades(false)
	dense = _blades(true)
	mat.shader = preload("res://modules/foundry-west/grass/blades.gdshader")

func _process(_delta):
	var camera := get_viewport().get_camera_3d()
	if camera:
		refresh(camera.global_position)

func refresh(pos: Vector3):
	var cell := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	if cell == center:
		return
	center = cell
	var range_cells := Rect2i(cell - Vector2i.ONE * RADIUS, Vector2i.ONE * (2 * RADIUS + 1))
	for key in patches.keys():
		if not range_cells.has_point(key):
			if patches[key] != null:
				patches[key].queue_free()
			patches.erase(key)
	for x in range(range_cells.position.x, range_cells.end.x):
		for z in range(range_cells.position.y, range_cells.end.y):
			var key := Vector2i(x, z)
			if not patches.has(key):
				patches[key] = _patch(key)
			if patches[key] != null:
				# Extra blades fade out before a cell changes detail.
				var delta := (key - center).abs()
				var close := maxi(delta.x, delta.y) <= 2
				patches[key].multimesh.mesh = dense if close else tuft

func origins(key: Vector2i) -> PackedVector2Array:
	var result := PackedVector2Array()
	var region := Rect2(Vector2(key * CELL), Vector2.ONE * CELL)
	var areas := lawns.filter(func(lawn): return lawn.intersects(region))
	if areas.is_empty():
		return result
	var holes := excluded.filter(func(hole): return hole.intersects(region))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	for i in ROW * ROW:
		var point := region.position + (Vector2(i % ROW, floori(float(i) / ROW)) + Vector2(rng.randf_range(0.18, 0.82), rng.randf_range(0.18, 0.82))) * CELL / ROW
		if not areas.any(func(area): return area.has_point(point)) or holes.any(func(hole): return hole.has_point(point)):
			continue
		result.append(point)
	return result

func _patch(key: Vector2i):
	var points := origins(key)
	if points.is_empty():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 73
	var batch := MultiMesh.new()
	batch.mesh = tuft
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.instance_count = points.size()
	var count := 0
	for point in points:
		var vigor := 0.5 + 0.5 * sin(point.x * 1.7 + point.y) * cos(point.y * 2.4)
		var height := rng.randf_range(0.155, 0.245) * (0.80 + 0.54 * vigor)
		if point.x > -WorldConfig.SAFE_CITY_HALF_M:
			height *= 0.72
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(1, height, 1))
		batch.set_instance_transform(count, Transform3D(basis, Vector3(point.x, 0.012, point.y)))
		var tint := Color("567031").lerp(Color("a6aa4c"), rng.randf() * 0.6 + 0.38 * (1.0 - vigor))
		batch.set_instance_color(count, tint)
		count += 1
	batch.visible_instance_count = count
	var patch := MultiMeshInstance3D.new()
	patch.multimesh = batch
	patch.material_override = mat
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	patch.extra_cull_margin = 0.15
	add_child(patch)
	return patch

func _blades(full: bool) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 817
	for i in range(TALL + FILL if full else TALL):
		var low := i >= TALL
		var radial := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var root := radial * sqrt(rng.randf()) * 0.22
		var lean := radial.rotated(Vector3.UP, rng.randf_range(-1.3, 1.3)) * rng.randf_range(0.035, 0.155)
		var side := lean.normalized().cross(Vector3.UP) * rng.randf_range(0.005, 0.010)
		var height := rng.randf_range(0.32, 0.76) if low else rng.randf_range(0.65, 1.18)
		if low:
			side *= 1.32
			lean *= 0.68
		var mid := root + Vector3.UP * height * 0.58 + lean * 0.22
		var tip := root + Vector3.UP * height + lean
		var points := [root-side, root+side, mid-side*0.68, mid+side*0.68, tip]
		var indices := [0,1,4] if low else [0,1,2, 2,1,3, 2,3,4]
		for index in indices:
			mesh.set_uv2(Vector2(float(low), 0))
			mesh.set_uv(Vector2([0.0,1.0,0.0,1.0,0.5][index], points[index].y / height))
			mesh.set_normal(Vector3.UP)
			mesh.add_vertex(points[index])
	return mesh.commit()
