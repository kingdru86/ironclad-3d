extends SceneTree
## Foundry City keeps real-town distances: 8 m between buildings, 12 m streets, 10 m main roads,
## nothing inside the main roads, every lot inside the walls with a 10 m lane.
const Layout := preload("res://modules/foundry-west/city_layout.gd")
const Housing := preload("res://modules/foundry-west/housing.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)

func rect_of(lot: Dictionary) -> Rect2:
	var c: Vector3 = lot.center
	var s: Vector3 = lot.size
	return Rect2(c.x - s.x / 2.0, c.z - s.z / 2.0, s.x, s.z)

func _init() -> void:
	var sizes := []
	for i in 6:
		var plan := Housing.plan(i % 4, 8 + i)
		sizes.append(Vector3(plan.size.x, 6.4 + 0.31 * (i % 3), plan.size.y))
	var lots := Layout.lots(sizes)
	check(lots.size() == 54, "54 lots")
	var half := WorldConfig.SAFE_CITY_HALF_M
	check(Layout.wall_half(lots) <= half, "walls enclose every lot with a 10 m lane")
	check(half * 2.0 == WorldConfig.SAFE_CITY_FOOTPRINT_M.x, "footprint matches the wall half width")
	var closest := 1000.0
	for i in lots.size():
		var a := rect_of(lots[i])
		check(a.position.x >= 9.0 or a.end.x <= -9.0, "keeps off the north-south road")
		check(a.position.y >= 10.0 or a.end.y <= -10.0, "keeps off the east-west road")
		check(Rect2(-half + 10, -half + 10, half * 2 - 20, half * 2 - 20).encloses(a), "inside the wall lane")
		for j in range(i + 1, lots.size()):
			var b := rect_of(lots[j])
			check(not a.intersects(b), "lots %d and %d do not overlap" % [i, j])
			var dx := maxf(b.position.x - a.end.x, a.position.x - b.end.x)
			var dz := maxf(b.position.y - a.end.y, a.position.y - b.end.y)
			closest = minf(closest, maxf(dx, dz))
	check(closest >= 8.0 - 0.001, "closest buildings are at least 8 m apart (got %.2f)" % closest)
	print("closest gap %.1f m, wall half %.0f m" % [closest, Layout.wall_half(lots)])
	print("city layout test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
