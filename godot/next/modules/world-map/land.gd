extends RefCounted
## The land of one island map, generated from a seed. Pure and deterministic: the same seed always
## gives the same heights, colours and trees, on every device. Everything is sampled in island
## (local) coordinates, so neighbouring maps meet without seams.
##
## Shape: each map's region (from the sector index) sets its ground: farmland is flat, forests are
## rolling and wooded, deserts have dunes, frostpeak and volcanic maps are mountains, ocean maps
## sink under the sea. Settings are blended between map centres, so regions fade into each other.
## The island falls into the sea towards its rim, and the ground flattens to Foundry's level near
## maps another module builds (`built`).
##
## Coordinates: Foundry's centre is (0, 0); x grows east, z grows south (north is -z); map
## (column, row) has row 6 at the north edge.

const Sectors := preload("res://scripts/sector_index.gd")
const GRID := 7
const CELL := 500.0
const CENTRE := 3
const HALF_ISLAND := GRID * CELL * 0.5
## Quads along one side of a map's mesh (12.5 m apart): 41 x 41 points, 3,200 triangles.
const STEPS := 40
const SEA_LEVEL := -2.0
const SEA_FLOOR := -12.0
## Where the land runs into the sea, measured from the centre (a rounded square).
const COAST_START := 1350.0
const COAST_END := 1700.0
## How far from a built map the ground blends to Foundry's level.
const BUILT_BLEND := 90.0
const MAX_TREES := 220

## Ground settings by region keyword: base height, hill height, colour, trees per hectare, pines.
const BIOMES := {
	"ocean": {"base": SEA_FLOOR, "hills": 2.0, "color": Color("3f6a74"), "trees": 0.0, "pine": false},
	"farm": {"base": 0.5, "hills": 5.0, "color": Color("6f8a3f"), "trees": 0.6, "pine": false},
	"grass": {"base": 1.0, "hills": 16.0, "color": Color("5e7f3a"), "trees": 1.6, "pine": false},
	"forest": {"base": 2.0, "hills": 26.0, "color": Color("3f5f2a"), "trees": 7.0, "pine": true},
	"dark": {"base": 2.0, "hills": 30.0, "color": Color("2f3b29"), "trees": 8.0, "pine": true},
	"desert": {"base": 1.5, "hills": 22.0, "color": Color("b88f52"), "trees": 0.1, "pine": false},
	"snow": {"base": 8.0, "hills": 120.0, "color": Color("8d8f86"), "trees": 1.2, "pine": true},
	"volcanic": {"base": 6.0, "hills": 100.0, "color": Color("3b2e2a"), "trees": 0.0, "pine": false},
	"cliffs": {"base": 5.0, "hills": 70.0, "color": Color("6c695f"), "trees": 1.0, "pine": true},
	"coast": {"base": 0.5, "hills": 6.0, "color": Color("b9a679"), "trees": 0.4, "pine": false},
}
## Region words and the biome they mean, checked in this order.
const KEYWORDS := [
	["ocean", "ocean"], ["sea", "ocean"], ["reef", "ocean"], ["channel", "ocean"], ["archipelago", "ocean"],
	["volcan", "volcanic"], ["caldera", "volcanic"],
	["frost", "snow"], ["snow", "snow"], ["glacier", "snow"], ["alpine", "snow"],
	["desert", "desert"], ["mesa", "desert"], ["dust", "desert"],
	["dark", "dark"], ["blight", "dark"],
	["forest", "forest"], ["wood", "forest"], ["sunforest", "forest"],
	["cliff", "cliffs"], ["ridge", "cliffs"], ["gorge", "cliffs"], ["spire", "cliffs"],
	["farm", "farm"], ["orchard", "farm"], ["pasture", "farm"], ["valley", "farm"],
	["shore", "coast"], ["coast", "coast"], ["bay", "coast"], ["cove", "coast"], ["atoll", "coast"],
	["pier", "coast"], ["harbor", "coast"], ["peninsula", "coast"], ["town", "coast"],
]

var world_seed: int
var built: Array = []
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _biomes: Dictionary = {}


## `seed` sets the land; `built` lists maps (Vector2i) another module builds.
func _init(world_seed_value: int, built_maps: Array = []) -> void:
	world_seed = world_seed_value
	built = built_maps.duplicate()
	_noise.seed = world_seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0 / 420.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 4
	_detail.seed = world_seed_value ^ 0x5bd1e995
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail.frequency = 1.0 / 60.0
	for column in GRID:
		for row in GRID:
			_biomes[Vector2i(column, row)] = BIOMES[biome_of(region_of(Vector2i(column, row)))]


# --- the grid -------------------------------------------------------------------

## The map (column, row) at a local position.
static func map_at(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int(floor(x / CELL + 0.5)) + CENTRE, 0, GRID - 1), clampi(CENTRE - int(floor(z / CELL + 0.5)), 0, GRID - 1))


## A map's centre in local coordinates.
static func centre_of(map: Vector2i) -> Vector2:
	return Vector2((map.x - CENTRE) * CELL, (CENTRE - map.y) * CELL)


static func ring_of(map: Vector2i) -> int:
	return maxi(absi(map.x - CENTRE), absi(map.y - CENTRE))


## The region name of a map from the sector index ("hardwood_desert"), or "".
static func region_of(map: Vector2i) -> String:
	return str(Sectors.SECTORS.get("sector_%d_%d" % [map.x, map.y], {}).get("region", ""))


static func biome_of(region: String) -> String:
	for pair: Array in KEYWORDS:
		if region.contains(pair[0]):
			return pair[1]
	return "grass"


## "hardwood_desert" -> "Hardwood Desert".
static func pretty(region: String) -> String:
	return region.replace("_", " ").capitalize()


# --- the ground -----------------------------------------------------------------

## Ground height at a local position.
func height(x: float, z: float) -> float:
	var settings := _blend(x, z)
	# Rolling ground, sharpened into ridges where the hills are high (mountains, dunes).
	var shape := _noise.get_noise_2d(x, z) * 0.5 + 0.5
	var ridge := 1.0 - absf(_detail.get_noise_2d(x * 0.35, z * 0.35))
	var lift := shape * shape * (0.65 + 0.35 * ridge)
	var ground: float = settings["base"] + settings["hills"] * lift + _detail.get_noise_2d(x, z) * 0.8
	# The island sinks into the sea towards its rim.
	var reach := maxf(absf(x), absf(z)) * 0.65 + Vector2(x, z).length() * 0.35
	var land := 1.0 - smoothstep(COAST_START, COAST_END, reach)
	ground = lerpf(SEA_FLOOR, ground, land)
	# Near a built map, the ground settles to its level (0).
	var near := _distance_to_built(x, z)
	if near < BUILT_BLEND:
		ground = lerpf(0.0, ground, smoothstep(0.0, BUILT_BLEND, near))
	return ground


## Ground colour at a point: the region's colour, rock on steep ground, sand by the sea and snow
## on high peaks.
func color_at(x: float, z: float, y: float, steep: float) -> Color:
	var base: Color = _blend(x, z)["color"]
	if y < SEA_LEVEL + 1.0:
		base = base.lerp(Color("c9b88a"), 0.7)
	base = base.lerp(Color("6e6a63"), clampf(steep * 1.6, 0.0, 0.8))
	if y > 38.0:
		base = base.lerp(Color("e9edf0"), clampf((y - 38.0) / 14.0, 0.0, 1.0))
	return base


## Biome settings blended between the four nearest map centres.
func _blend(x: float, z: float) -> Dictionary:
	var u := clampf(x / CELL + CENTRE, 0.0, GRID - 1.0)
	var v := clampf(CENTRE - z / CELL, 0.0, GRID - 1.0)
	var c0 := int(floor(u))
	var r0 := int(floor(v))
	var c1 := mini(c0 + 1, GRID - 1)
	var r1 := mini(r0 + 1, GRID - 1)
	var fu := smoothstep(0.0, 1.0, u - c0)
	var fv := smoothstep(0.0, 1.0, v - r0)
	var a: Dictionary = _biomes[Vector2i(c0, r0)]
	var b: Dictionary = _biomes[Vector2i(c1, r0)]
	var c: Dictionary = _biomes[Vector2i(c0, r1)]
	var d: Dictionary = _biomes[Vector2i(c1, r1)]
	var out := {}
	for key in ["base", "hills", "trees"]:
		out[key] = lerpf(lerpf(a[key], b[key], fu), lerpf(c[key], d[key], fu), fv)
	out["color"] = a["color"].lerp(b["color"], fu).lerp(c["color"].lerp(d["color"], fu), fv)
	return out


func _distance_to_built(x: float, z: float) -> float:
	var nearest := INF
	for map: Vector2i in built:
		var centre := centre_of(map)
		var dx := maxf(absf(x - centre.x) - CELL * 0.5, 0.0)
		var dz := maxf(absf(z - centre.y) - CELL * 0.5, 0.0)
		nearest = minf(nearest, Vector2(dx, dz).length())
	return nearest


# --- one map --------------------------------------------------------------------

## The ground mesh of `map` (positions relative to the map's centre), with vertex colours.
func mesh_of(map: Vector2i) -> ArrayMesh:
	var centre := centre_of(map)
	var step := CELL / STEPS
	var heights := PackedFloat32Array()
	heights.resize((STEPS + 1) * (STEPS + 1))
	for j in STEPS + 1:
		for i in STEPS + 1:
			heights[j * (STEPS + 1) + i] = height(centre.x - CELL * 0.5 + i * step, centre.y - CELL * 0.5 + j * step)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in STEPS + 1:
		for i in STEPS + 1:
			var x := -CELL * 0.5 + i * step
			var z := -CELL * 0.5 + j * step
			var y := heights[j * (STEPS + 1) + i]
			var right := heights[j * (STEPS + 1) + mini(i + 1, STEPS)]
			var below := heights[mini(j + 1, STEPS) * (STEPS + 1) + i]
			var steep := Vector2(right - y, below - y).length() / step
			tool.set_color(color_at(centre.x + x, centre.y + z, y, steep))
			tool.add_vertex(Vector3(x, y, z))
	for j in STEPS:
		for i in STEPS:
			var a := j * (STEPS + 1) + i
			tool.add_index(a)
			tool.add_index(a + 1)
			tool.add_index(a + STEPS + 1)
			tool.add_index(a + 1)
			tool.add_index(a + STEPS + 2)
			tool.add_index(a + STEPS + 1)
	tool.generate_normals()
	return tool.commit()


## Where trees stand on `map` (positions relative to its centre) and whether they are pines:
## {"pine": bool, "spots": [Transform3D]}. Same seed, same trees.
func trees_of(map: Vector2i) -> Dictionary:
	var centre := centre_of(map)
	var settings: Dictionary = _biomes[map]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, map.x, map.y, "trees"])
	var spots: Array = []
	var wanted := mini(int(round(float(settings["trees"]) * CELL * CELL / 10000.0)), MAX_TREES)
	for attempt in wanted * 2:
		if spots.size() >= wanted:
			break
		var x := rng.randf_range(-CELL * 0.5 + 6.0, CELL * 0.5 - 6.0)
		var z := rng.randf_range(-CELL * 0.5 + 6.0, CELL * 0.5 - 6.0)
		var y := height(centre.x + x, centre.y + z)
		if y < SEA_LEVEL + 1.5 or y > 44.0 or _distance_to_built(centre.x + x, centre.y + z) < 30.0:
			continue
		var size := rng.randf_range(0.8, 1.4)
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(x, y - 0.2, z)))
	return {"pine": bool(settings["pine"]), "spots": spots}
