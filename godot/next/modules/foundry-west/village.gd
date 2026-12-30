extends RefCounted
## The village: a compact settlement inside spiked wooden barricades, built from the modelled
## buildings in buildings/. A cobbled street runs between the north and south gates through a
## square plaza with the well at its centre and market stalls round it; a cross street passes the inn (west) and the walk-up
## smithy (east). A grass-edged lane leads north to the shrine and another west to the general
## store. Houses fill the corners, each facing the nearest street. Any two hubs are under 15 s apart.
##
## `PLAN` and `HOUSES` are pure data (the tests check distances and clearances on them); `build`
## draws them.

const Geometry = preload("res://modules/foundry-west/geometry.gd")
const Buildings = preload("res://modules/foundry-west/buildings.gd")

## The barricade line, metres from the centre on each side (WorldConfig.SAFE_CITY_HALF_M).
const HALF := 32.0
## The north and south gates are gaps this wide in the barricade.
const GATE_M := 8.0
## One spiked frame every this many metres along the barricade.
const FRAME_M := 2.4
## The palisade's stakes: each this wide, set side by side just inside the crossed frames.
const STAKE_M := 0.3
const PALISADE_INSET := 0.35
## How far each crossed log leans from upright: sideways metres per metre up (0.45 is about 24°).
const SPLAY := 0.45
const OAK := Color("6b4a33")
const SPIKE := Color("8a6a4a")
const STONE := Color("737580")
const TIMBER := Color("4c3530")

## The hubs townsfolk work at: model, centre, the way its front faces and its sign.
const PLAN := {
	"inn": {"model": "inn_01", "at": Vector3(-18.2, 0, -9.1), "facing": "south", "title": "Hearthstone Inn"},
	"smithy": {"model": "smithy_01", "at": Vector3(15.6, 0, -6.8), "facing": "south", "title": "Smithy", "open": true},
	"store": {"model": "store_01", "at": Vector3(-13.7, 0, 18.2), "facing": "north", "title": "General Store"},
	"shrine": {"model": "shrine_01", "at": Vector3(9.5, 0, -23.5), "facing": "south", "title": "Shrine of Dawn"},
}
## Homes: model, centre, facing.
const HOUSES := [
	["house_03", Vector3(-24.3, 0, -25.1), "south"], ["house_01", Vector3(-9.9, 0, -25.1), "south"],
	["house_02", Vector3(23.6, 0, -23.6), "south"], ["house_01", Vector3(25.0, 0, -13.0), "west"],
	["house_01", Vector3(23.6, 0, 6.1), "west"], ["house_02", Vector3(-24.3, 0, 10.6), "east"],
	["house_03", Vector3(22.8, 0, 19.8), "north"], ["house_01", Vector3(9.1, 0, 24.3), "north"],
	["house_02", Vector3(-25.1, 0, 22.8), "north"], ["house_02", Vector3(11.0, 0, 15.2), "west"],
]
const WELL := Vector3.ZERO
const BOARD := Vector3(5, 0, -4)
## The smith's anvil, on the smithy's open floor in front of the forge.
const ANVIL := Vector3(17.1, 0, -5.0)
const LAMPS := [Vector3(-10, 0, -10), Vector3(10, 0, -10), Vector3(-10, 0, 10), Vector3(10, 0, 10)]
## Market stalls round the plaza: centre and the way the counter faces.
const STALLS := [[Vector3(-7, 0, -7.5), "south"], [Vector3(-7.5, 0, 6.5), "east"], [Vector3(7.5, 0, 6.5), "west"]]
## Outside the west barricade: the village's windmill and hay, the local resource.
const WINDMILL := Vector3(-50, 0, -8)
## Streets: centre (x, z) and size. The main street runs out through both gates.
const STREETS := [
	[Vector2(0, 0), Vector2(6, HALF * 2 + 8)], [Vector2(0, 0), Vector2(22, 22)],
	[Vector2(-1, -2.3), Vector2(44, 5)], [Vector2(-18.2, -3.6), Vector2(6, 2.2)],
	[Vector2(-13.7, 13.6), Vector2(6, 3)],
]
## Grass-edged lanes: from, to (x, z).
const LANES := [[Vector2(8.5, -4.8), Vector2(8.5, -18.5)], [Vector2(-3, 12.3), Vector2(-13.7, 12.3)]]


## Footprints (Rect2 on x/z) of every building, for clearance checks.
static func footprints() -> Array:
	var out: Array = []
	for id: String in PLAN:
		out.append(Buildings.footprint(PLAN[id]["model"], PLAN[id]["at"], PLAN[id]["facing"]))
	for house: Array in HOUSES:
		out.append(Buildings.footprint(house[0], house[1], house[2]))
	return out


## Draws the whole village into `g`.
static func build(g: Geometry) -> void:
	for street: Array in STREETS:
		Buildings.street(g, street[0], street[1])
	for lane: Array in LANES:
		Buildings.lane(g, lane[0], lane[1])
	for id: String in PLAN:
		var spec: Dictionary = PLAN[id]
		Buildings.place(g, spec["model"], spec["at"], spec["facing"], spec.get("open", false))
		_title(g, spec)
	for house: Array in HOUSES:
		Buildings.place(g, house[0], house[1], house[2])
	Buildings.place(g, "well_01", WELL, "south")
	_board(g, BOARD)
	_anvil(g, ANVIL)
	for p: Vector3 in LAMPS:
		_lamp(g, p)
	for stall: Array in STALLS:
		_stall(g, stall[0], stall[1])
	_barricades(g)
	windmill(g, WINDMILL)


## The hub's name over its front, readable from the street.
static func _title(g: Geometry, spec: Dictionary) -> void:
	var front := Vector3(0, 0, 1).rotated(Vector3.UP, Buildings.FACING[spec["facing"]])
	var depth: float = Buildings.SIZES[spec["model"]].y
	g.sign_at(spec["at"] + front * (depth / 2 + 0.4) + Vector3.UP * 3.4, spec["title"], front.z >= 0.0)


static func _anvil(g: Geometry, p: Vector3) -> void:
	g.solid(p + Vector3.UP * 0.35, Vector3(0.5, 0.7, 0.5), TIMBER)
	g.part(p + Vector3.UP * 0.82, Vector3(1.0, 0.25, 0.4), Color("3d4046"), "box", Geometry.Surface.IRON)
	g.part(p + Vector3(0.62, 0.86, 0), Vector3(0.35, 0.14, 0.22), Color("3d4046"), "box", Geometry.Surface.IRON)


static func _board(g: Geometry, p: Vector3) -> void:
	for side in [-1, 1]:
		g.solid(p + Vector3(side * 1.0, 1.1, 0), Vector3(0.2, 2.2, 0.2), TIMBER)
	g.part(p + Vector3(0, 1.45, 0), Vector3(2.1, 1.2, 0.1), Color("8a6a4a"), "box", Geometry.Surface.BOARD)
	g.part(p + Vector3(0, 2.25, 0), Vector3(2.5, 0.35, 0.5), Color("7e3b2e"), "gable")
	for x in [-0.55, 0.1, 0.6]:
		g.part(p + Vector3(x, 1.45 + x * 0.2, 0.07), Vector3(0.42, 0.5, 0.02), Color("e8dcc0"))
	g.sign_at(p + Vector3(0, 2.6, 0.3), "Notices")


## A market stall: four posts, a counter with goods on it and a striped cloth roof, its
## counter facing `facing`.
static func _stall(g: Geometry, p: Vector3, facing: String) -> void:
	var turn := Basis(Vector3.UP, Buildings.FACING[facing])
	for corner: Vector3 in [Vector3(-1.3, 0, -0.8), Vector3(1.3, 0, -0.8), Vector3(-1.3, 0, 0.8), Vector3(1.3, 0, 0.8)]:
		g.solid(p + turn * corner + Vector3.UP * 1.2, Vector3(0.14, 2.4, 0.14), TIMBER)
	g.part(p + turn * Vector3(0, 0.95, 0.6), (turn * Vector3(2.6, 0.12, 0.6)).abs(), Color("8a6a4a"), "box", Geometry.Surface.BOARD)
	g.solid(p + turn * Vector3(0, 0.45, 0.6), (turn * Vector3(2.6, 0.9, 0.5)).abs(), Color("6b4a33"), Geometry.Surface.BOARD)
	for i in 3:
		var goods: Color = [Color("c9b25a"), Color("a8442f"), Color("6d8f45")][i]
		g.part(p + turn * Vector3(-0.8 + 0.8 * i, 1.13, 0.6), Vector3(0.5, 0.25, 0.4), goods, "round", Geometry.Surface.WOOD)
	g.part(p + Vector3.UP * 2.6, (turn * Vector3(3.1, 0.5, 2.2)).abs(), Color("b8463a") if facing != "south" else Color("3d6f8a"), "gable")


static func _lamp(g: Geometry, p: Vector3) -> void:
	g.solid(p + Vector3.UP * 2, Vector3(0.24, 4, 0.24), TIMBER)
	g.part(p + Vector3.UP * 0.24, Vector3(0.51, 0.48, 0.51), STONE)
	g.part(p + Vector3.UP * 4, Vector3(0.55, 0.75, 0.55), Color("ffcc73"))
	g.part(p + Vector3.UP * 4.5, Vector3(0.8, 0.32, 0.8), TIMBER, "pine")


## Spiked barricades: a palisade of close-set upright stakes, braced on the outside by frames of
## two sharpened logs crossed in an X through a log rail, set every FRAME_M round the village and
## pointing mostly up, with gaps for the north and south gates.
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
				_palisade(g, axis, start, finish, middle - outward * PALISADE_INSET)
				var frames := maxi(int(length / FRAME_M), 1)
				for i in frames + 1:
					var at: Vector3 = axis * (start + length * i / frames) + outward * HALF
					var lean := 0.04 * sin(at.x * 1.7 + at.z * 0.9)
					for tilt: float in [1.0, -1.0]:
						var dir := (Vector3.UP + outward * tilt * (SPLAY + lean)).normalized()
						var log_basis := Basis(Quaternion(Vector3.UP, dir))
						g.part(at + Vector3.UP * 0.95, Vector3(0.24, 2.9, 0.24), SPIKE, "round", Geometry.Surface.BARK, log_basis)
						g.part(at + Vector3.UP * 0.95 + dir * 1.6, Vector3(0.24, 0.42, 0.24), Color("c9a676"), "pine", Geometry.Surface.WOOD, log_basis)
	for z: float in [-HALF, HALF]:
		for x: float in [-GATE_M / 2 - 0.4, GATE_M / 2 + 0.4]:
			g.solid(Vector3(x, 1.9, z), Vector3(0.5, 3.8, 0.5), OAK, Geometry.Surface.STAVE)
			g.part(Vector3(x, 4.0, z), Vector3(0.5, 0.6, 0.5), Color("c9a676"), "pine", Geometry.Surface.WOOD)
		g.part(Vector3(0, 3.5, z), Vector3(0.36, GATE_M + 1.4, 0.36), OAK, "round", Geometry.Surface.BARK, Basis(Quaternion(Vector3.UP, Vector3.RIGHT)))


## A close-set wall of upright sharpened stakes from `start` to `finish` along `axis`, standing
## on `line` (a point on the wall's line): tall enough that no one sees over it, with only the
## slivers between round logs to see through. Heights vary a little, stake to stake.
static func _palisade(g: Geometry, axis: Vector3, start: float, finish: float, line: Vector3) -> void:
	var across := line - axis * axis.dot(line)
	var count := int((finish - start) / STAKE_M)
	for i in count:
		var along := start + (i + 0.5) * (finish - start) / count
		var height := 2.45 + 0.25 * sin(along * 2.3) * cos(along * 0.7)
		var base := across + axis * along
		g.part(base + Vector3.UP * height / 2, Vector3(STAKE_M, height, STAKE_M), OAK.lerp(SPIKE, 0.5 + 0.5 * sin(along * 3.1)), "round", Geometry.Surface.BARK)
		g.part(base + Vector3.UP * (height + 0.2), Vector3(STAKE_M, 0.4, STAKE_M), Color("c9a676"), "pine", Geometry.Surface.WOOD)


## The stretches of barricade along one side: [start, end] along the side, leaving the gate gap
## on the north and south sides.
static func _runs(gated: bool) -> Array:
	if not gated:
		return [[-HALF, HALF]]
	return [[-HALF, -GATE_M / 2 - 0.8], [GATE_M / 2 + 0.8, HALF]]


## The windmill model with turning sails and hay beside it; also used for the mill on the farms.
static func windmill(g: Geometry, base: Vector3) -> void:
	Buildings.turn_sails(Buildings.place(g, "windmill_01", base, "south"))
	for i in 5:
		g.part(base + Vector3(6 + i * 1.6, 0.55, 6 + (i % 2) * 1.4), Vector3(1.3, 1.1, 1.3), Color("c9b25a"), "round", Geometry.Surface.WOOD)
