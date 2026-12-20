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
	for view in [Vector2(1519, 701), Vector2(1280, 720), Vector2(2400, 1080)]:
		var tag := "%dx%d" % [view.x, view.y]
		var bar := L.bar_rect(view)
		var screen := Rect2(Vector2.ZERO, view)
		check(screen.encloses(bar) and bar.end.x <= view.x - L.CORNER + 1.0, "%s: the action bar is on screen and clear of the Messenger corner" % tag)
		check(L.slot_size(view).x >= (L.TOUCH_MIN if view.x >= 1500 else 48.0), "%s: hotbar slots are big enough" % tag)
		check(L.menu_size(view).y >= (L.TOUCH_MIN if view.x >= 1500 else 48.0), "%s: menu buttons are big enough" % tag)
		var attack := L.attack_rect(view)
		var jump := L.jump_rect(view)
		check(screen.encloses(attack) and screen.encloses(jump), "%s: Attack and Jump are on screen" % tag)
		check(attack.size.x >= L.TOUCH_MIN and attack.size.y >= L.TOUCH_MIN and jump.size.x >= L.TOUCH_MIN, "%s: Attack and Jump are big" % tag)
		check(not attack.intersects(bar) and not jump.intersects(bar) and not attack.intersects(jump), "%s: nothing overlaps the bar or each other" % tag)
		check(attack.position.y - jump.end.y >= L.GAP and bar.position.y - attack.end.y >= L.GAP, "%s: Jump, Attack and the bar are spaced apart" % tag)
		var orbs := L.orbs_at(view)
		check(bar.encloses(Rect2(orbs[0], Vector2(L.ORB, L.ORB))) and bar.encloses(Rect2(orbs[1], Vector2(L.ORB, L.ORB))), "%s: the orbs sit inside the bar" % tag)
		check(orbs[1].x - (orbs[0].x + L.ORB * L.scale_for(view)) >= 2.0, "%s: the two orbs do not touch" % tag)
	for view in [Vector2(1519, 701), Vector2(1280, 720)]:
		var social := L.menu_rect(view, 3)
		var fly := L.flyout_rect(view, 3, 4)
		check(L.bar_rect(view).encloses(social), "%dx%d: the SOCIAL button is inside the bar" % [view.x, view.y])
		check(Rect2(Vector2.ZERO, view).encloses(fly) and not fly.intersects(L.bar_rect(view)) and not fly.intersects(L.attack_rect(view)), "%dx%d: the pop-up sits on screen right above SOCIAL, clear of the bar and Attack" % [view.x, view.y])
		check(fly.size.y >= 4 * L.TOUCH_MIN and abs(fly.end.x - social.end.x) < 1.0, "%dx%d: its button is big and lines up with SOCIAL" % [view.x, view.y])
	for view in [Vector2(1519, 701), Vector2(1280, 720)]:
		var sheet := L.character_rect(view)
		check(Rect2(Vector2.ZERO, view).encloses(sheet) and not sheet.intersects(L.bar_rect(view)) and sheet.size.x >= 320 and sheet.size.y >= 400, "%dx%d: the character sheet fits on screen above the bar" % [view.x, view.y])
	for view in [Vector2(1519, 701), Vector2(1280, 720)]:
		var details := L.details_rect(view)
		var bag := L.inventory_rect(view)
		var tag2 := "%dx%d" % [view.x, view.y]
		check(Rect2(Vector2.ZERO, view).encloses(details) and not details.intersects(L.bar_rect(view)), "%s: the details box sits beside the sheet, on screen" % tag2)
		check(Rect2(Vector2.ZERO, view).encloses(bag) and not bag.intersects(L.jump_rect(view)) and not bag.intersects(L.attack_rect(view)) and bag.size.y >= 380, "%s: the bag is on the right and leaves Jump and Attack free" % tag2)
		check(not bag.intersects(details) or view.x < 1500, "%s: the bag and the details box do not overlap on a wide screen" % tag2)
	var pieces := L.PAD * 2 + L.orb_space(Vector2(1519, 701)) + 13 * L.GAP + 8 * L.slot_size(Vector2(1519, 701)).x + 5 * L.menu_size(Vector2(1519, 701)).x
	check(pieces <= L.bar_rect(Vector2(1519, 701)).size.x + 1.0, "the bar is wide enough for every button and gap")
	quit(1 if failures > 0 else 0)
