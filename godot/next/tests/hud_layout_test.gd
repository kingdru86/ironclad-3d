extends SceneTree

## The bottom controls are big enough to hit, spaced apart, on screen and clear of each other
## on the phone shape and on the desktop default.

const L := preload("res://scripts/screens/hud_layout.gd")
var failures := 0


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	for view in [Vector2(1519, 701), Vector2(1280, 720), Vector2(1200, 600), Vector2(2400, 1080)]:
		var tag := "%dx%d" % [view.x, view.y]
		var bar := L.bar_rect(view)
		var screen := Rect2(Vector2.ZERO, view)
		check(screen.encloses(bar), "%s: the action bar is fully on screen" % tag)
		check(L.slot_size(view).x >= L.TOUCH_MIN and L.slot_size(view).y >= L.TOUCH_MIN, "%s: hotbar slots are at least %d px" % [tag, int(L.TOUCH_MIN)])
		check(L.menu_size(view).y >= L.TOUCH_MIN and L.menu_size(view).x >= L.TOUCH_MIN, "%s: menu buttons are at least %d px" % [tag, int(L.TOUCH_MIN)])
		var attack := L.attack_rect(view)
		var jump := L.jump_rect(view)
		check(screen.encloses(attack) and screen.encloses(jump), "%s: Attack and Jump are on screen" % tag)
		check(attack.size.x >= L.TOUCH_MIN and attack.size.y >= L.TOUCH_MIN and jump.size.x >= L.TOUCH_MIN, "%s: Attack and Jump are big" % tag)
		check(not attack.intersects(bar) and not jump.intersects(bar) and not attack.intersects(jump), "%s: nothing overlaps the bar or each other" % tag)
		check(attack.position.y - jump.end.y >= L.GAP and bar.position.y - attack.end.y >= L.GAP, "%s: Jump, Attack and the bar are spaced apart" % tag)
		var orbs := L.orbs_at(view)
		check(bar.encloses(Rect2(orbs[0], Vector2(L.ORB, L.ORB))) and bar.encloses(Rect2(orbs[1], Vector2(L.ORB, L.ORB))), "%s: the orbs sit inside the bar" % tag)
		check(orbs[1].x - (orbs[0].x + L.ORB * L.scale_for(view)) >= 2.0, "%s: the two orbs do not touch" % tag)
	var pieces := L.PAD * 2 + L.orb_space(Vector2(1519, 701)) + 13 * L.GAP + 8 * L.slot_size(Vector2(1519, 701)).x + 5 * L.menu_size(Vector2(1519, 701)).x
	check(pieces <= L.bar_rect(Vector2(1519, 701)).size.x + 1.0, "the bar is wide enough for every button and gap")
	quit(1 if failures > 0 else 0)
