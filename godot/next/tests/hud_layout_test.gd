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
		check(screen.encloses(bar) and absf(bar.get_center().x - view.x * 0.5) <= 1.0, "%s: the hotbar is on screen and centred" % tag)
		check(L.slot_size(view).x >= (L.TOUCH_MIN if view.x >= 1500 else 48.0), "%s: hotbar slots are big enough" % tag)
		var attack := L.attack_rect(view)
		var jump := L.jump_rect(view)
		check(screen.encloses(attack) and screen.encloses(jump), "%s: Attack and Jump are on screen" % tag)
		check(attack.size.x >= L.TOUCH_MIN and attack.size.y >= L.TOUCH_MIN and jump.size.x >= L.TOUCH_MIN, "%s: Attack and Jump are big" % tag)
		check(not attack.intersects(bar) and not jump.intersects(bar) and not attack.intersects(jump), "%s: nothing overlaps the bar or each other" % tag)
		check(attack.position.y - jump.end.y >= L.GAP and bar.position.y - attack.end.y >= L.GAP, "%s: Jump, Attack and the bar are spaced apart" % tag)
		var orbs := L.orbs_at(view)
		var orb := L.orb_space(view)
		var life := Rect2(orbs[0], Vector2(orb, orb))
		var mana := Rect2(orbs[1], Vector2(orb, orb))
		check(screen.encloses(life) and screen.encloses(mana), "%s: both orbs are on screen" % tag)
		check(orb >= 1.5 * L.slot_size(view).y, "%s: the orbs are much bigger than a slot" % tag)
		check(life.position.x < bar.position.x and life.end.x > bar.position.x and mana.position.x < bar.end.x and mana.end.x > bar.end.x, "%s: the life orb caps the left end of the bar and the mana orb the right end" % tag)
		check(absf(life.get_center().y - bar.get_center().y) <= 1.0 and absf(mana.get_center().y - bar.get_center().y) <= 1.0, "%s: the orbs are centred on the bar" % tag)
		check(absf((bar.position.x - life.position.x) - (mana.end.x - bar.end.x)) <= 1.0, "%s: the orbs are placed evenly" % tag)
		check(not attack.intersects(mana) and not jump.intersects(mana), "%s: Attack and Jump clear the mana orb" % tag)
		var button := L.menu_button_rect(view)
		var panel := L.menu_panel_rect(view)
		check(screen.encloses(button) and button.size.y >= L.TOUCH_MIN and button.position.y >= 180.0, "%s: MENU is under the minimap and big enough" % tag)
		check(screen.encloses(panel) and not panel.intersects(button) and not panel.intersects(jump) and not panel.intersects(attack) and panel.end.y < L.bottom_top(view), "%s: the menu fits on screen, clear of MENU, Jump, Attack and the orbs" % tag)
		check(L.party_top() >= button.end.y, "%s: the party list sits under MENU" % tag)
	for view in [Vector2(1519, 701), Vector2(1280, 720)]:
		var fly := L.flyout_rect(view, 3, 4)
		var panel := L.menu_panel_rect(view)
		var orbs := L.orbs_at(view)
		var orb := L.orb_space(view)
		check(Rect2(Vector2.ZERO, view).encloses(fly) and not fly.intersects(panel) and fly.end.x <= panel.position.x, "%dx%d: the SOCIAL options sit left of the menu" % [view.x, view.y])
		check(not fly.intersects(L.bar_rect(view)) and not fly.intersects(Rect2(orbs[1], Vector2(orb, orb))) and fly.size.y >= 4 * L.TOUCH_MIN, "%dx%d: they stay clear of the bar and orbs and are big enough" % [view.x, view.y])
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
	var pieces := L.PAD * 2 + 9 * L.GAP + L.SLOTS * L.slot_size(view).x
	check(pieces <= L.bar_rect(view).size.x + 1.0, "the hotbar is wide enough for the slots and the gaps")
	quit(1 if failures > 0 else 0)
