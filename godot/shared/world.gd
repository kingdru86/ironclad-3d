extends RefCounted
## The 2.5D arena's world layout: map size, the core area, stalls and the outside grids.

const SIZE = 64
const CORE = Rect2i(24,24,16,16)
const OUTSIDE_SIZE = 512
const HOME = CORE.position + Vector2i(6, 8)
const REPAIR = CORE.position + Vector2i(6, 11)
const GATE = CORE.position + Vector2i(12, 8)
# Numbered market rugs flank the plaza. Keep the two main avenues clear.
const STALLS = [
	Vector2i(27,30), Vector2i(28,30), Vector2i(30,30), Vector2i(34,30), Vector2i(35,30), Vector2i(36,31),
	Vector2i(28,31), Vector2i(29,31), Vector2i(30,31), Vector2i(33,31), Vector2i(34,31), Vector2i(35,31),
	Vector2i(28,33), Vector2i(29,33), Vector2i(30,33), Vector2i(33,33), Vector2i(34,33), Vector2i(35,33),
	Vector2i(27,34), Vector2i(28,34), Vector2i(29,34), Vector2i(33,34), Vector2i(35,34), Vector2i(36,34)
]
const ENTRY = Vector2i(2, 8)
const GARDENS = 2
const WHARF = 3
const MAPS = ["Foundry City", "Wastelands", "Blossom Gardens", "Lantern Wharf"]
# Each span starts on the map boundary and runs four cells out over water.
const BRIDGES = [
	{zone=0, start=Vector2i(0,32), dir=Vector2i.LEFT, to=GARDENS, landing=Vector2i(12,8)},
	{zone=0, start=Vector2i(32,0), dir=Vector2i.UP, to=WHARF, landing=Vector2i(8,12)},
	{zone=GARDENS, start=Vector2i(15,8), dir=Vector2i.RIGHT, to=0, landing=Vector2i(1,32)},
	{zone=WHARF, start=Vector2i(8,15), dir=Vector2i.DOWN, to=0, landing=Vector2i(32,1)}
]
const SPAN = 4
const GROVES = [Vector2i(3,3),Vector2i(3,11),Vector2i(10,3),Vector2i(12,12)]
const TERRACES = [Vector2i(4,4),Vector2i(4,10),Vector2i(10,4),Vector2i(10,10)]

static func bridge_at(zone, tile):
	for span in BRIDGES:
		if span.zone==zone:
			for i in SPAN:
				if span.start+span.dir*i==tile:
					return span
	return {}

static func far_end(span):
	return span.start+span.dir*(SPAN-1)


# Stable plot IDs are independent of display names and future services.
# All plots occupy 2x2 cells starting at origin.
const BUILDINGS = {
	"Smelter": {origin=CORE.position+Vector2i(1,6), height=2.28, entrance=CORE.position+Vector2i(3,7)},
	"Forge": {origin=CORE.position+Vector2i(4,4), height=2.55, entrance=CORE.position+Vector2i(5,6)},
	"Assembly": {origin=CORE.position+Vector2i(5,1), height=2.02, entrance=CORE.position+Vector2i(6,3)},
	"relay": {origin=CORE.position+Vector2i(9,4), height=2.55, entrance=CORE.position+Vector2i(9,6)},
	"repair": {origin=CORE.position+Vector2i(4,11), height=1.8, entrance=REPAIR},
	"depot": {origin=CORE.position+Vector2i(9,11), height=1.8, entrance=CORE.position+Vector2i(10,10)},
	"west_01": {origin=CORE.position+Vector2i(1,11), height=2.5, entrance=CORE.position+Vector2i(3,11)},
	"east_01": {origin=CORE.position+Vector2i(11,1), height=2.1, entrance=CORE.position+Vector2i(11,3)},
	"south_01": {origin=CORE.position+Vector2i(7,13), height=1.5, entrance=CORE.position+Vector2i(7,12)},
	"east_02": {origin=CORE.position+Vector2i(13,6), height=1.8, entrance=CORE.position+Vector2i(12,6)}
}

static func building_at(tile: Vector2i) -> String:
	for id in BUILDINGS:
		if Rect2i(BUILDINGS[id].origin,Vector2i(2,2)).has_point(tile):
			return id
	return ""

static func entrance_at(tile: Vector2i) -> String:
	for id in BUILDINGS:
		if BUILDINGS[id].entrance==tile:
			return id
	return ""

static func approach(tile: Vector2i) -> Vector2i:
	var id = building_at(tile)
	return tile if id.is_empty() else BUILDINGS[id].entrance

static func extent(zone):
	return SIZE if zone==0 else OUTSIDE_SIZE

static func channel(zone, p):
	if zone==GARDENS:
		return Rect2i(15,4,7,9).has_point(p)
	if zone==WHARF:
		return Rect2i(4,15,9,7).has_point(p)
	return false

# One deterministic feature per 8x8 block. The margins form continuous lanes
# between outcrops, garden beds and canals, independent of chunk loading order.
static func patch(zone, origin):
	var seed_value=hash(Vector3i(origin.x,zone,origin.y))
	var size=Vector2i(2+seed_value%3,2+(seed_value>>4)%3)
	return Rect2i(origin+Vector2i(1+(seed_value>>8)%3,1+(seed_value>>12)%3),size)

# Continuous paved avenues at the edges of each eight-tile city block.
static func city_feature(p: Vector2i) -> String:
	if CORE.has_point(p):
		var local=p-CORE.position
		if local.x in [0,15] or local.y in [0,15]:
			return "" if local.x==(6 if local.y==15 else 8) or local.y==8 else "wall"
		return "" if building_at(p).is_empty() else "shop"
	var cell=Vector2i(p.x%8,p.y%8)
	if cell.x in [2,3] and cell.y in [2,3]:
		return "house" if (p.x/8+p.y/8)%3!=0 else "pool"
	if cell in [Vector2i(5,2),Vector2i(3,5)]:
		return "tree"
	return ""

static func restore_city(tile: Vector2i, legacy: bool) -> Vector2i:
	if legacy:
		# The two bridges moved to the outer wall with the expansion.
		if tile.x<=0 and tile.y==8:
			return Vector2i(tile.x,32)
		if tile.y<=0 and tile.x==8:
			return Vector2i(32,tile.y)
		tile+=CORE.position
	tile=approach(tile)
	return HOME if blocked(0,tile) else tile

static func blocked(zone, p):
	var size=extent(zone)
	if zone==0:
		if p.x<=0 or p.y<=0 or p.x>=size-1 or p.y>=size-1:
			return bridge_at(zone,p).is_empty()
		return not city_feature(p).is_empty()
	if p.x<0 or p.y<0 or p.x>=size or p.y>=size:
		return true
	if channel(zone,p):
		return bridge_at(zone,p).is_empty()
	if p.x>=24 or p.y>=24:
		return patch(zone,p/8*8).has_point(p)
	if zone==1:
		return p.x in [5,10] and p.y in [3,4,5,9,10,11]
	if p in GROVES:
		return true
	for origin in TERRACES:
		if Rect2i(origin,Vector2i(2,2)).has_point(p):
			return true
	return false

static func grid(zone):
	var nav := AStarGrid2D.new()
	var size=extent(zone)
	nav.region = Rect2i(0,0,size,size)
	if zone==0:
		nav.region=nav.region.grow(SPAN-1)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	nav.update()
	var start=nav.region.position.x
	var end=nav.region.end.x if zone==0 else 24
	for x in range(start,end):
		for y in range(start,end):
			var p = Vector2i(x,y)
			nav.set_point_solid(p, blocked(zone,p))
	if zone!=0:
		for x in range(0,size,8):
			for y in range(0,size,8):
				if x>=24 or y>=24:
					nav.fill_solid_region(patch(zone,Vector2i(x,y)),true)
	return nav

# One real second per game minute. Wall time keeps the cycle across restarts.
static func city_minute(unix_seconds: float) -> int:
	return int(unix_seconds) % 1440

static func daylight(minute: int) -> float:
	return -cos(TAU * minute / 1440.0)
