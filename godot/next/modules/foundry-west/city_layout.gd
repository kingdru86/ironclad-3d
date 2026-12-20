extends RefCounted
## Where every lot of Foundry City stands. Pure arithmetic, so a test can check the real-world
## distances: the two 10 m main roads cross at the centre, buildings keep an 8 m gap side to
## side, rows face each other across 12 m streets and the front doors sit 11 m from the road
## centre (3 m of footpath and a 2.9 m brick court). Lot sizes come from WorldConfig.
const ROAD_HALF_M := 5.0
const SIDE_OFFSET_M := 9.0
const FRONT_SETBACK_M := 11.0
const GAP_X_M := 8.0
const STREET_M := 12.0
const LOT_KINDS := ["farmhouse", "apartment", "clinic", "blacksmith", "manor", "tannery"]
## Rows run from the north wall (0) to the south wall (5); columns west (0) to east (7).
## Cottages stand at the outer end of a row: [row, side], side -1 west, 1 east.
const COTTAGE_ENDS := [[0, -1], [0, 1], [1, 1], [4, 1], [5, -1], [5, 1]]

static func _size(row: int, col: int) -> Vector3:
	if row in [1, 2, 3] and col in [3, 4]:
		return WorldConfig.CLASS_GUILDHALLS[(row - 1) * 2 + col - 3].size
	return WorldConfig.BUILDING_DIMENSIONS[LOT_KINDS[(row + col) % LOT_KINDS.size()]]

## Every lot: {row, col, kind, size, center, front} where front is +1 when the door faces +Z.
## Cottages carry cottage = index and a size of Vector3.ZERO; the caller sizes them from their plan.
static func lots(cottage_sizes: Array = []) -> Array:
	var out := []
	var front_edge := {}
	for half in 2:
		var rows := [2, 1, 0] if half == 0 else [3, 4, 5]
		var facing := 1 if half == 0 else -1
		var sign := -1.0 if half == 0 else 1.0
		var line := FRONT_SETBACK_M
		for row in rows:
			var depth := 0.0
			for col in 8:
				depth = maxf(depth, _size(row, col).z)
			for c in COTTAGE_ENDS.size():
				if COTTAGE_ENDS[c][0] == row and c < cottage_sizes.size():
					depth = maxf(depth, cottage_sizes[c].z)
			front_edge[row] = [line, depth, facing, sign]
			line += depth + STREET_M
	for row in 6:
		var info: Array = front_edge[row]
		for side in [-1, 1]:
			var edge := SIDE_OFFSET_M
			for col in (range(3, -1, -1) if side < 0 else range(4, 8)):
				var size := _size(row, col)
				var cx: float = side * (edge + size.x / 2.0)
				var cz: float = info[3] * (info[0] + size.z / 2.0)
				out.append({"row": row, "col": col, "size": size, "center": Vector3(cx, 0, cz), "front": info[2],
					"kind": LOT_KINDS[(row + col) % LOT_KINDS.size()], "edge": edge + size.x})
				edge += size.x + GAP_X_M
	out.sort_custom(func(l, r): return l.row * 8 + l.col < r.row * 8 + r.col)
	for row in 6:
		var info: Array = front_edge[row]
		for c in COTTAGE_ENDS.size():
			if COTTAGE_ENDS[c][0] == row and c < cottage_sizes.size():
				var size: Vector3 = cottage_sizes[c]
				var side: int = COTTAGE_ENDS[c][1]
				var edge := 0.0
				for lot in out:
					if lot.row == row and signf(lot.center.x) == side:
						edge = maxf(edge, lot.edge)
				var cx: float = side * (edge + GAP_X_M + size.x / 2.0)
				var cz: float = info[3] * (info[0] + size.z / 2.0)
				out.append({"row": row, "col": -1, "cottage": c, "size": size, "center": Vector3(cx, 0, cz),
					"front": info[2], "kind": "cottage", "edge": edge + GAP_X_M + size.x})
	return out

## Smallest wall half-width (m) that leaves a 10 m lane inside the wall, rounded up to 10 m.
static func wall_half(all: Array) -> float:
	var reach := 0.0
	for lot in all:
		reach = maxf(reach, maxf(lot.edge, absf(lot.center.z) + lot.size.z / 2.0))
	return ceilf((reach + 10.0) / 10.0) * 10.0
