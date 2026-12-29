extends RefCounted
## The open land around the village: ground, meadow trees and nearby grass, built in chunks.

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
	for field in Geometry.FIELDS:
		for bank in [-1, 1]:
			grass.excluded.append(Rect2(field - 45, bank * 85 - 65, 90, 130))
	_street_trees(g)
	for side in [-1, 1]:
		_meadow(g, Vector3(-500, 0, side * 12), Vector2(500, 13))
		_meadow(g, Vector3(-500, 0, side * 86), Vector2(500, 135))
		_hills(g, side)
	_meadow(g,preload("res://modules/foundry-west/pasture.gd").CENTER,Vector2(16,12))
	_outskirts(g)
	_pond(g)
	preload("res://modules/foundry-west/flora.gd").new().populate(g,self)
	# Leave sight lines through the four gates. Scatter extra trees in the
	# green belt, road margins and two woodland banks, away from plots.
	for side in [-1, 1]:
		_grove(g, side, 12, -186, 186, 211, 243, false)
		_grove(g, side, 22, -744, -264, 10, 16, false)
		_grove(g, side, 28, -744, -264, 156, 193, false)
		_grove(g, side, 123, -744, -264, 157, 246, true)

## The city's own map (CITY_HALF_M either way of the village) is open meadow, inside the village
## barricades as well, with a dirt road out of the north and south gates to the map's edge.
const Buildings = preload("res://modules/foundry-west/buildings.gd")
const Village = preload("res://modules/foundry-west/village.gd")
const CITY_HALF_M := 250.0
const ROAD_M := 6.0
func _outskirts(g: Geometry):
	var edge := WorldConfig.SAFE_CITY_HALF_M
	var depth := CITY_HALF_M - edge
	for side in [-1, 1]:
		# A little lower than other meadows (the pasture's), so the two never flicker.
		_meadow(g, Vector3(0, 0, side * (edge + depth / 2)), Vector2(CITY_HALF_M * 2, depth), 0.045)
		_meadow(g, Vector3(side * (edge + depth / 2), 0, 0), Vector2(depth, edge * 2), 0.045)
		var road := Rect2(-ROAD_M / 2, edge if side > 0 else -CITY_HALF_M, ROAD_M, depth)
		Buildings.street(g, Vector2(0, side * (edge + depth / 2)), Vector2(ROAD_M, depth), "road_dirt")
		grass.excluded.append(road.grow(0.5))
	# Inside the barricades too, with the village's streets and lanes kept clear of grass.
	_meadow(g, Vector3.ZERO, Vector2(edge * 2, edge * 2), 0.045)
	for street: Array in Village.STREETS:
		grass.excluded.append(Rect2(street[0] - street[1] / 2, street[1]).grow(0.5))
	for lane: Array in Village.LANES:
		grass.excluded.append(Rect2(lane[0], Vector2.ZERO).expand(lane[1]).grow(Buildings.LANE_M / 2))

## Meadow trees in the open fields round the village: outside its barricades (with room to walk
## round them), inside MEADOW_HALF_M, 4 m clear of every building and off the roads.
const MEADOW_HALF_M := 134.0
func _street_trees(g: Geometry):
	var fence := WorldConfig.SAFE_CITY_HALF_M + 8.0
	var planted := 0
	for attempt in 3000:
		var point := Vector2(rng.randf_range(-MEADOW_HALF_M, MEADOW_HALF_M), rng.randf_range(-MEADOW_HALF_M, MEADOW_HALF_M))
		if absf(point.x) < 9 or absf(point.y) < 9 or maxf(absf(point.x), absf(point.y)) < fence or not _available(point):
			continue
		var clear := true
		for rect in g.footprints:
			if rect.grow(4.0).has_point(point):
				clear = false
				break
		if not clear:
			continue
		var cell := Vector2i((point / MIN_SPACE).floor())
		if not occupied.has(cell):
			occupied[cell] = []
		occupied[cell].append(point)
		_tree(g, Vector3(point.x, 0, point.y), false)
		planted += 1
		if planted == 60:
			return

var occupied := {}
const MIN_SPACE := 5.0

func _grove(g: Geometry, side: int, count: int, left: float, right: float, near_z: float, far_z: float, evergreen: bool):
	var remaining := count
	for attempt in count * 40:
		var x := rng.randf_range(left,right)
		var z := rng.randf_range(near_z,far_z)
		if absf(x) < 11 or (z < 20 and absf(x+500) < 24):
			continue
		var point := Vector2(x,side*z)
		if shore_distance(point)<21 or not _available(point):
			continue
		var cell := Vector2i((point / MIN_SPACE).floor())
		if not occupied.has(cell):
			occupied[cell] = []
		occupied[cell].append(point)
		_tree(g,Vector3(x,_ground_y(x,side*z),side*z),evergreen)
		remaining -= 1
		if remaining == 0:
			return
	push_error("Tree placement short by %d" % remaining)

func _available(point: Vector2) -> bool:
	var cell := Vector2i((point / MIN_SPACE).floor())
	for i in range(-1,2):
		for j in range(-1,2):
			for other in occupied.get(cell+Vector2i(i,j),[]):
				if point.distance_squared_to(other) < MIN_SPACE * MIN_SPACE:
					return false
	return true

# Interpolate the actual five-metre triangles so roots meet the collision surface.
func _ground_y(x: float,z: float) -> float:
	if x > -250 or absf(z) < 150:
		return 0.0
	var a := floorf(x / 5) * 5
	var side := signf(z)
	z = absf(z)
	var b := floorf(z / 5) * 5
	var u := (x-a)/5
	var v := (z-b)/5
	var corner := _height(a+5,b*side) if u > v else _height(a,(b+5)*side)
	return (1-maxf(u,v))*_height(a,b*side) + absf(u-v)*corner + minf(u,v)*_height(a+5,(b+5)*side)

func _meadow(g: Geometry, center: Vector3, size: Vector2, sink := 0.032):
	g.part(center - Vector3.UP * sink, Vector3(size.x, 0.1, size.y), Color.WHITE, "box", Surface.GRASS)
	grass.lawns.append(Rect2(Vector2(center.x, center.z) - size / 2, size))

func _tree(g: Geometry, p: Vector3, pine: bool):
	var group := int(pine)
	var index: int = counts[group]
	counts[group] += 1
	const BROADLEAVES := [0,1,2,5,6,7,8,9,10]
	const CONIFERS := [3,4,11,12,13,14]
	var pool := CONIFERS if pine else BROADLEAVES
	var species: int = pool[index % pool.size()]
	var variant := (floori(float(index) / pool.size()) + species*3) % Trees.FORMS.size()
	Trees.plant(g, p, species, variant, rng.randf_range(0.88, 1.09), rng.randf_range(0, TAU))

func _height(x: float, z: float) -> float:
	var r := shore_distance(Vector2(x,z))
	z = absf(z)
	var original := smoothstep(155, 260, z) * smoothstep(-250, -320, x) * (22 + 10 * sin(x * 0.047) + 6 * cos(z * 0.081 + x * 0.015))

	var basin := LEVEL-0.85+2.25*smoothstep(12.0,23.0,r)
	return lerpf(basin,original,smoothstep(26,46,r))

func _hills(g: Geometry, side: int):
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-750, -250, 5):
		for z in range(150, 250, 5):
			for step in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				var px: float = x + step.x * 5
				var pz: float = z + step.y * 5
				surface.set_color(Color("729147").srgb_to_linear())
				surface.add_vertex(Vector3(px, _height(px, side * pz), side * pz))
	surface.index()
	surface.generate_normals(side < 0)
	var hills := MeshInstance3D.new()
	hills.mesh = surface.commit()
	hills.material_override = g.turf
	g.root.add_child(hills)
	hills.create_trimesh_collision()
	var shape: ConcavePolygonShape3D = hills.get_child(0).get_child(0).shape
	shape.backface_collision = true

const POND := Vector2(-415,-205)
const LEVEL := 4.0

func shore_distance(p: Vector2) -> float:
	var v := p-POND
	return (v*Vector2(0.78,1.0)).length()+1.6*sin(v.x*0.25)*cos(v.y*0.23)

func _pond(g: Geometry):
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 101:
		for i in 121:
			var p := POND+Vector2(i-60,j-50)*0.5
			var d := LEVEL-_ground_y(p.x,p.y)
			surface.set_uv(Vector2(d,0))
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(p.x,LEVEL,p.y))
			if i>0 and j>0:
				var k := j*121+i
				for index in [k-122,k-121,k,k-122,k,k-1]:
					surface.add_index(index)
	var water := MeshInstance3D.new()
	water.name = "MillPond"
	water.mesh = surface.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://modules/foundry-west/pond.gdshader")
	mat.set_shader_parameter("noise_map",g.turf.get_shader_parameter("variation"))
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.extra_cull_margin = 0.15
	g.root.add_child(water)
