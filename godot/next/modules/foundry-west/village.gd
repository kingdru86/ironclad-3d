extends RefCounted
## The village: a compact hub-and-spoke settlement inside spiked wooden barricades. A well and
## notice board mark the centre of the plaza; the inn (west, nearest the main south gate), the
## smithy (east, with its forge and anvil outdoors), the general store (south-west, with a market
## stall) and the raised shrine (north-east) face it. Background houses fill the corners; they
## have no doors, so nothing looks enterable that is not. Any two spots are under 15 s apart.
##
## `PLAN` is pure data (the tests check distances and clearances on it); `build` draws it.

const Geometry = preload("res://modules/foundry-west/geometry.gd")
const Detail = preload("res://modules/foundry-west/detailing.gd")
const Housing = preload("res://modules/foundry-west/housing.gd")

## The barricade line, metres from the centre on each side (WorldConfig.SAFE_CITY_HALF_M).
const HALF := 42.0
## The north and south gates are gaps this wide in the barricade.
const GATE_M := 8.0
## One spiked frame every this many metres along the barricade.
const FRAME_M := 2.4
const OAK := Color("6b4a33")
const SPIKE := Color("8a6a4a")
const STONE := Color("737580")
const TIMBER := Color("4c3530")

## Each building: centre, size (width, ridge height, depth), sign ("" for none) and whether it
## can be walked into. Fronts face the plaza: buildings north of the centre face south.
const PLAN := {
	"inn": {"at": Vector3(-24, 0, -12), "size": Vector3(16, 8.5, 12), "title": "Hearthstone Inn", "open": true, "rooms": [3, 6]},
	"smithy": {"at": Vector3(24, 0, -12), "size": Vector3(14, 7.0, 10), "title": "Smithy", "open": true},
	"store": {"at": Vector3(-18, 0, 24), "size": Vector3(12, 6.5, 9), "title": "General Store", "open": true, "rooms": [9, 11]},
}
const SHRINE := Vector3(14, 0, -31)
const WELL := Vector3.ZERO
const BOARD := Vector3(5, 0, -4)
const FORGE := Vector3(16, 0, -3.5)
const ANVIL := Vector3(19.5, 0, -2.5)
const STALL := Vector3(-18, 0, 16.5)
const BACKDROPS := [
	[Vector3(-31, 0, -33), Vector3(10, 6.0, 8)], [Vector3(-12, 0, -35), Vector3(9, 5.6, 7)],
	[Vector3(33, 0, -32), Vector3(9, 6.0, 8)], [Vector3(31, 0, 27), Vector3(9, 5.8, 8)],
	[Vector3(12, 0, 34), Vector3(9, 5.4, 7)], [Vector3(-34, 0, 31), Vector3(8, 5.6, 8)],
]
const LAMPS := [Vector3(-10, 0, -10), Vector3(10, 0, -10), Vector3(-10, 0, 10), Vector3(10, 0, 10)]
## Outside the west barricade: the village's windmill and hay, the local resource.
const WINDMILL := Vector3(-60, 0, -8)


## Footprints (Rect2 on x/z) of everything solid the village places, for clearance checks.
static func footprints() -> Array:
	var out: Array = []
	for id: String in PLAN:
		var at: Vector3 = PLAN[id]["at"]
		var size: Vector3 = PLAN[id]["size"]
		out.append(Rect2(at.x - size.x / 2, at.z - size.z / 2, size.x, size.z))
	for house: Array in BACKDROPS:
		out.append(Rect2(house[0].x - house[1].x / 2, house[0].z - house[1].z / 2, house[1].x, house[1].z))
	out.append(Rect2(SHRINE.x - 7, SHRINE.z - 6, 14, 12))
	return out


## Draws the whole village into `g`. `house` is the town's building routine (doors, windows,
## signs and interiors), passed in so the village looks like the rest of the world. Returns the
## interior layouts it furnished (the inn's rooms and the store's).
static func build(g: Geometry, house: Callable) -> Array:
	_ground(g)
	var furnished: Array = []
	for id: String in PLAN:
		var spec: Dictionary = PLAN[id]
		var layout := {}
		if spec.has("rooms"):
			layout = Housing.plan(spec["rooms"][0], spec["rooms"][1], Vector2(spec["size"].x, spec["size"].z))
			furnished.append(layout)
		house.call(g, spec["at"], spec["size"], spec["open"], spec["title"], layout)
	for spec: Array in BACKDROPS:
		_backdrop(g, spec[0], spec[1])
	_well(g, WELL)
	_board(g, BOARD)
	_forge(g)
	_stall(g)
	_shrine(g, SHRINE)
	_porch(g)
	for p: Vector3 in LAMPS:
		_lamp(g, p)
	_barricades(g)
	_windmill(g, WINDMILL)
	return furnished


static func _ground(g: Geometry) -> void:
	g.part(Vector3(0, -0.04, 0), Vector3(HALF * 2, 0.1, HALF * 2), Color("8c7d63"), "box", Geometry.Surface.DIRT)
	g.part(Vector3(0, -0.03, 0), Vector3(6, 0.1, HALF * 2 + 8), Color("ae9c85"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 1)
	g.part(Vector3(0, -0.025, -3), Vector3(48, 0.1, 6), Color("ae9c85"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 1)
	g.part(Vector3(0, -0.02, 0), Vector3(22, 0.1, 22), Color("9e978e"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 3)
	g.part(Vector3(14, -0.015, -16), Vector3(4, 0.1, 18), Color("ae9c85"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 1)
	g.part(Vector3(-18, -0.015, 11), Vector3(4, 0.1, 10), Color("ae9c85"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 1)


## A house that is only scenery: walls, timber framing, windows and a roof, but no door.
static func _backdrop(g: Geometry, p: Vector3, size: Vector3) -> void:
	var wall := size.y * 0.62
	g.solid(p + Vector3.UP * wall / 2, Vector3(size.x, wall, size.z), Color("b9a585"))
	g.part(p + Vector3.UP * (wall + (size.y - wall) / 2), Vector3(size.x + 0.8, size.y - wall, size.z + 0.8), Color("7e3b2e"), "gable")
	for side in [-1, 1]:
		g.part(p + Vector3(side * size.x / 2, wall / 2, 0), Vector3(0.24, wall, size.z + 0.1), TIMBER)
		g.part(p + Vector3(0, wall / 2, side * size.z / 2), Vector3(size.x + 0.1, 0.24, 0.24), TIMBER)
		for x in [-size.x * 0.25, size.x * 0.25]:
			g.part(p + Vector3(x, wall * 0.55, side * (size.z / 2 + 0.06)), Vector3(1.1, 1.0, 0.1), Color("6e8a91"), "box", Geometry.Surface.GLASS)
	g.footprints.append(Rect2(p.x - size.x / 2, p.z - size.z / 2, size.x, size.z))


static func _well(g: Geometry, p: Vector3) -> void:
	g.solid(p + Vector3.UP * 0.45, Vector3(2.6, 0.9, 2.6), STONE, Geometry.Surface.STAVE)
	g.part(p + Vector3.UP * 0.86, Vector3(2.0, 0.06, 2.0), Color("3f6f8c"), "round", Geometry.Surface.GLASS)
	for side in [-1, 1]:
		g.part(p + Vector3(side * 1.15, 1.6, 0), Vector3(0.18, 1.5, 0.18), TIMBER)
	g.part(p + Vector3.UP * 2.55, Vector3(3.0, 0.7, 1.8), Color("7e3b2e"), "gable")
	g.part(p + Vector3(0, 1.9, 0), Vector3(2.3, 0.12, 0.12), TIMBER)
	g.part(p + Vector3(0, 1.35, 0), Vector3(0.42, 0.42, 0.42), OAK, "round", Geometry.Surface.STAVE)


static func _board(g: Geometry, p: Vector3) -> void:
	for side in [-1, 1]:
		g.solid(p + Vector3(side * 1.0, 1.1, 0), Vector3(0.2, 2.2, 0.2), TIMBER)
	g.part(p + Vector3(0, 1.45, 0), Vector3(2.1, 1.2, 0.1), Color("8a6a4a"), "box", Geometry.Surface.BOARD)
	g.part(p + Vector3(0, 2.25, 0), Vector3(2.5, 0.35, 0.5), Color("7e3b2e"), "gable")
	for x in [-0.55, 0.1, 0.6]:
		g.part(p + Vector3(x, 1.45 + x * 0.2, 0.07), Vector3(0.42, 0.5, 0.02), Color("e8dcc0"))
	g.sign_at(p + Vector3(0, 2.6, 0.3), "Notices")


static func _forge(g: Geometry) -> void:
	g.solid(FORGE + Vector3.UP * 0.55, Vector3(2.4, 1.1, 1.8), STONE)
	g.part(FORGE + Vector3.UP * 1.12, Vector3(1.4, 0.08, 1.0), Color("ff8a3d"))
	Detail.chimney(g, FORGE + Vector3(0, 0, -0.6), 4.5)
	g.solid(ANVIL + Vector3.UP * 0.35, Vector3(0.5, 0.7, 0.5), TIMBER)
	g.part(ANVIL + Vector3.UP * 0.82, Vector3(1.0, 0.25, 0.4), Color("3d4046"), "box", Geometry.Surface.IRON)
	g.part(ANVIL + Vector3(0.62, 0.86, 0), Vector3(0.35, 0.14, 0.22), Color("3d4046"), "box", Geometry.Surface.IRON)
	for x in [21.5, 22.4, 23.3]:
		g.part(Vector3(x, 1.0, -6.2), Vector3(0.08, 1.8, 0.08), Color("8c9096"), "box", Geometry.Surface.IRON)
	g.part(Vector3(22.4, 1.7, -6.3), Vector3(2.6, 0.12, 0.2), TIMBER)
	Detail.barrel(g, FORGE + Vector3(-2.0, 0, 0.6))


static func _stall(g: Geometry) -> void:
	g.solid(STALL + Vector3.UP * 0.5, Vector3(4.2, 1.0, 1.1), OAK, Geometry.Surface.BOARD)
	for x in [-2.0, 2.0]:
		for z in [-0.4, 1.4]:
			g.part(STALL + Vector3(x, 1.3, z), Vector3(0.14, 2.6, 0.14), TIMBER)
	for stripe in 6:
		var colour := Color("9b2739") if stripe % 2 == 0 else Color("e5cda1")
		g.part(STALL + Vector3(-1.75 + stripe * 0.7, 2.62, 0.5), Vector3(0.7, 0.08, 2.2), colour)
	for x in [-1.3, 0.0, 1.3]:
		g.part(STALL + Vector3(x, 1.08, 0), Vector3(0.5, 0.16, 0.4), Color("c9b25a"))
	for x in [-3.4, 3.4]:
		g.part(STALL + Vector3(x, 0.35, -0.6), Vector3(1.0, 0.7, 0.8), Color("5d4630"), "box", Geometry.Surface.BOARD)
		g.part(STALL + Vector3(x, 0.85, -0.6), Vector3(0.9, 0.35, 0.7), Color("4f7a35"))
	Detail.crate(g, STALL + Vector3(2.9, 0, 1.4))
	Detail.barrel(g, STALL + Vector3(-2.9, 0, 1.6))


## The shrine stands on a low stone terrace a step up from the plaza, four columns round an altar.
static func _shrine(g: Geometry, p: Vector3) -> void:
	g.solid(p + Vector3.UP * 0.12, Vector3(14, 0.24, 12), Color("8d8f97"))
	g.part(p + Vector3(0, 0.26, 0), Vector3(12, 0.04, 10), Color("b9b3a3"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 2)
	for x in [-3.5, 3.5]:
		for z in [-2.5, 2.5]:
			g.solid(p + Vector3(x, 2.3, z), Vector3(0.6, 4.1, 0.6), Color("e4dfd2"), Geometry.Surface.STAVE)
	g.part(p + Vector3(0, 4.5, 0), Vector3(8.4, 0.3, 6.4), Color("d8d2c3"))
	g.part(p + Vector3(0, 5.2, 0), Vector3(8.8, 1.2, 6.8), Color("6e7a88"), "gable")
	g.solid(p + Vector3(0, 0.75, -1.2), Vector3(1.6, 1.0, 0.9), Color("cfc8b8"))
	g.part(p + Vector3(0, 1.55, -1.2), Vector3(0.35, 0.6, 0.35), Color("7fe3ff"), "pine")
	g.sign_at(p + Vector3(0, 3.9, 3.2), "Shrine of Dawn")


static func _porch(g: Geometry) -> void:
	var inn: Dictionary = PLAN["inn"]
	var front: float = inn["at"].z + inn["size"].z / 2
	g.part(Vector3(inn["at"].x, 0.08, front + 1.3), Vector3(10, 0.16, 2.6), OAK, "box", Geometry.Surface.BOARD)
	for x in [-4.6, 4.6]:
		g.part(Vector3(inn["at"].x + x, 1.4, front + 2.4), Vector3(0.18, 2.8, 0.18), TIMBER)
	g.part(Vector3(inn["at"].x, 2.85, front + 1.4), Vector3(10.4, 0.18, 2.9), TIMBER)
	for x in [-3.0, 3.0]:
		g.part(Vector3(inn["at"].x + x, 0.45, front + 2.0), Vector3(1.8, 0.12, 0.45), OAK)


static func _lamp(g: Geometry, p: Vector3) -> void:
	g.solid(p + Vector3.UP * 2, Vector3(0.24, 4, 0.24), TIMBER)
	g.part(p + Vector3.UP * 0.24, Vector3(0.51, 0.48, 0.51), STONE)
	g.part(p + Vector3.UP * 4, Vector3(0.55, 0.75, 0.55), Color("ffcc73"))
	g.part(p + Vector3.UP * 4.5, Vector3(0.8, 0.32, 0.8), TIMBER, "pine")


## Spiked barricades: frames of two sharpened logs crossed in an X through a log rail, set every
## FRAME_M round the village and pointing out and up, with gaps for the north and south gates.
## An unseen wall the height of the frames keeps players and monsters to the gates.
static func _barricades(g: Geometry) -> void:
	for side: int in [-1, 1]:
		for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			var outward: Vector3 = axis.rotated(Vector3.UP, PI / 2).abs() * side
			var gated := outward.z != 0.0
			for run: Array in _runs(gated):
				var start: float = run[0]
				var finish: float = run[1]
				var length := finish - start
				var middle := axis * (start + finish) / 2.0 + outward * HALF
				g.part(middle + Vector3.UP * 0.95, Vector3(0.3, length, 0.3), OAK, "round", Geometry.Surface.BARK, Basis(Quaternion(Vector3.UP, axis)))
				g.blocker(middle + Vector3.UP * 1.1, axis.abs() * length + outward.abs() * 1.6 + Vector3.UP * 2.2)
				var frames := maxi(int(length / FRAME_M), 1)
				for i in frames + 1:
					var at: Vector3 = axis * (start + length * i / frames) + outward * HALF
					var lean := 0.04 * sin(at.x * 1.7 + at.z * 0.9)
					for tilt: float in [1.0, -1.0]:
						var dir := (Vector3.UP + outward * tilt * (1.0 + lean)).normalized()
						var log_basis := Basis(Quaternion(Vector3.UP, dir))
						g.part(at + Vector3.UP * 0.95, Vector3(0.24, 2.9, 0.24), SPIKE, "round", Geometry.Surface.BARK, log_basis)
						g.part(at + Vector3.UP * 0.95 + dir * 1.6, Vector3(0.24, 0.42, 0.24), Color("c9a676"), "pine", Geometry.Surface.WOOD, log_basis)
	for z: float in [-HALF, HALF]:
		for x: float in [-GATE_M / 2 - 0.4, GATE_M / 2 + 0.4]:
			g.solid(Vector3(x, 1.9, z), Vector3(0.5, 3.8, 0.5), OAK, Geometry.Surface.STAVE)
			g.part(Vector3(x, 4.0, z), Vector3(0.5, 0.6, 0.5), Color("c9a676"), "pine", Geometry.Surface.WOOD)
		g.part(Vector3(0, 3.5, z), Vector3(0.36, GATE_M + 1.4, 0.36), OAK, "round", Geometry.Surface.BARK, Basis(Quaternion(Vector3.UP, Vector3.RIGHT)))


## The stretches of barricade along one side: [start, end] along the side, leaving the gate gap
## on the north and south sides.
static func _runs(gated: bool) -> Array:
	if not gated:
		return [[-HALF, HALF]]
	return [[-HALF, -GATE_M / 2 - 0.8], [GATE_M / 2 + 0.8, HALF]]


## A windmill with turning sails; also used for the mill out on the farms.
static func _windmill(g: Geometry, base: Vector3) -> void:
	g.solid(base + Vector3.UP * 7, Vector3(6, 14, 6), Color("ded0a6"))
	g.part(base + Vector3.UP * 16, Vector3(10, 4, 10), Color("803e30"), "pine")
	var rotor := Node3D.new()
	rotor.position = base + Vector3(0, 10, 4)
	g.root.add_child(rotor)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = i * PI / 2
		rotor.add_child(arm)
		for blade in [false, true]:
			var piece := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.3, 5, 0.12) if blade else Vector3(0.24, 8, 0.24)
			piece.mesh = box
			piece.position = Vector3(0.7, 5.4, 0) if blade else Vector3(0, 4, 0)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("e5cda1") if blade else TIMBER
			piece.material_override = mat
			arm.add_child(piece)
	rotor.create_tween().set_loops().tween_property(rotor, "rotation:z", TAU, 18.0).from(0.0)
	for i in 5:
		g.part(base + Vector3(6 + i * 1.6, 0.55, 6 + (i % 2) * 1.4), Vector3(1.3, 1.1, 1.3), Color("c9b25a"), "round", Geometry.Surface.WOOD)
	g.footprints.append(Rect2(base.x - 3, base.z - 3, 6, 6))
