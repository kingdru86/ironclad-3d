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
		check(screen.encloses(bar) and absf((bar.position.x + bar.end.x) * 0.5 - view.x * 0.5) <= 1.0, "%s: the hotbar is on screen and centred" % tag)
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
		check(absf((orbs[0].x - bar.position.x) - (bar.end.x - orbs[1].x - L.ORB)) <= 1.0 and orbs[1].x > orbs[0].x + L.ORB, "%s: the life orb is at the left end and the mana orb at the right end, evenly" % tag)
		var buttons: Array = []
		for index in L.MENUS:
			buttons.append(L.menu_rect(view, index))
		check(screen.encloses(buttons[0]) and screen.encloses(buttons[4]), "%s: every menu button is on screen" % tag)
		check(buttons[1].end.x <= bar.position.x and buttons[2].position.x >= bar.end.x, "%s: two menu buttons left of the hotbar and three right of it" % tag)
		for index in range(1, L.MENUS):
			check(not buttons[index - 1].intersects(buttons[index]), "%s: menu buttons do not overlap" % tag)
		check(not attack.intersects(buttons[4]) and not jump.intersects(buttons[4]), "%s: the right menu buttons clear Attack and Jump" % tag)
	for view in [Vector2(1519, 701), Vector2(1280, 720)]:
		var social := L.menu_rect(view, 3)
		var fly := L.flyout_rect(view, 3, 4)
		check(social.position.x >= L.bar_rect(view).end.x and absf(social.get_center().y - L.bar_rect(view).get_center().y) <= 1.0, "%dx%d: the SOCIAL button is level with the hotbar, on its right" % [view.x, view.y])
		check(Rect2(Vector2.ZERO, view).encloses(fly) and not fly.intersects(L.bar_rect(view)) and not fly.intersects(L.attack_rect(view)), "%dx%d: the pop-up sits on screen right above SOCIAL, clear of the bar and Attack" % [view.x, view.y])
		check(fly.size.y >= 4 * L.TOUCH_MIN and (abs(fly.end.x - social.end.x) < 1.0 or (view.x < 1500 and fly.end.x <= social.end.x and fly.end.x > social.position.x)) , "%dx%d: its button is big and stays over SOCIAL" % [view.x, view.y])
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
	var view := Vector2(1519, 701)
	var pieces := L.PAD * 2 + 2.0 * L.orb_space(view) + 11 * L.GAP + L.SLOTS * L.slot_size(view).x
	check(pieces <= L.bar_rect(view).size.x + 1.0, "the hotbar is wide enough for the orbs, the slots and the gaps")
	quit(1 if failures > 0 else 0)
