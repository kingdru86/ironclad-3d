extends RefCounted
## Where the bottom controls go and how big they are, so a thumb can hit them. Everything is
## computed from the view size: the action bar sits centred on the bottom edge and the touch
## buttons (Jump, Attack) stack above its right end, inside reach of the right thumb.

## Smallest comfortable touch target (about 9 mm on a phone).
const TOUCH_MIN := 56.0
const GAP := 8.0
const PAD := 8.0
const SLOT := Vector2(64, 64)
const MENU := Vector2(92, 64)
const ORB := 64.0
const SLOTS := 10
const MENUS := 5
const LEFT_MENUS := 2
const RIGHT_MENUS := 3
const EDGE := 12.0
const BIG := Vector2(104, 76)


## Shrinks everything a little when the screen is narrower than the bar and its two button groups need.
static func scale_for(view: Vector2) -> float:
	return clampf((view.x - 2.0 * EDGE) / natural_width(), 0.82, 1.0)


## The hotbar group: a life orb, the ten slots and a mana orb, side by side.
static func core_width() -> float:
	return 2.0 * PAD + 2.0 * ORB + SLOTS * SLOT.x + (SLOTS + 1) * GAP


## Both button groups reserve the room of the larger one, so the hotbar stays in the middle.
static func natural_width() -> float:
	return core_width() + 2.0 * (GAP + RIGHT_MENUS * MENU.x + RIGHT_MENUS * GAP)


static func slot_size(view: Vector2) -> Vector2:
	return (SLOT * scale_for(view)).floor()


static func menu_size(view: Vector2) -> Vector2:
	return (MENU * scale_for(view)).floor()


static func orb_space(view: Vector2) -> float:
	return floorf(ORB * scale_for(view))


## The hotbar group, centred on the screen and resting on the bottom edge.
static func bar_rect(view: Vector2) -> Rect2:
	var factor := scale_for(view)
	var size := Vector2(floorf(core_width() * factor), ORB + 2.0 * PAD)
	return Rect2(Vector2(floorf((view.x - size.x) * 0.5), view.y - size.y - 6.0), size)


## The life orb sits at the left end of the hotbar and the mana orb at its right end.
static func orbs_at(view: Vector2) -> Array:
	var bar := bar_rect(view)
	return [bar.position + Vector2(PAD, PAD), Vector2(bar.end.x - PAD - ORB, bar.position.y + PAD)]


## Attack sits right above the bar's right end; Jump above it.
static func attack_rect(view: Vector2) -> Rect2:
	var bar := bar_rect(view)
	return Rect2(Vector2(view.x - EDGE - BIG.x, bar.position.y - EDGE - BIG.y), BIG)


static func jump_rect(view: Vector2) -> Rect2:
	var attack := attack_rect(view)
	return Rect2(attack.position - Vector2(0, EDGE + BIG.y), BIG)


## The n-th menu button (0 = CHARACTER ... 4 = SYSTEM). The first LEFT_MENUS stand left of the
## hotbar, the rest right of it, all level with it.
static func menu_rect(view: Vector2, index: int) -> Rect2:
	var bar := bar_rect(view)
	var menu := menu_size(view)
	var x: float
	if index < LEFT_MENUS:
		x = bar.position.x - GAP - (LEFT_MENUS - index) * menu.x - (LEFT_MENUS - index - 1) * GAP
	else:
		x = bar.end.x + GAP + (index - LEFT_MENUS) * (menu.x + GAP)
	return Rect2(Vector2(x, bar.position.y + (bar.size.y - menu.y) * 0.5), menu)


## The small pop-up that opens straight above a menu button, right edges lined up.
static func flyout_rect(view: Vector2, index: int, count := 1) -> Rect2:
	var button := menu_rect(view, index)
	var size := Vector2(maxf(button.size.x, 150.0), count * (TOUCH_MIN + GAP) + GAP)
	var right := minf(button.end.x, attack_rect(view).position.x - GAP)
	return Rect2(Vector2(right - size.x, bar_rect(view).position.y - GAP - size.y), size)


## The character sheet: docked to the left, from the top edge down to just above the bar.
static func character_rect(view: Vector2) -> Rect2:
	var top := 12.0
	return Rect2(Vector2(12.0, top), Vector2(380.0, bar_rect(view).position.y - GAP - top))


## The details box that opens beside the character sheet, and the bag docked on the right
## (it stops above the Jump button so the thumb controls stay usable).
static func details_rect(view: Vector2) -> Rect2:
	var sheet := character_rect(view)
	return Rect2(Vector2(sheet.end.x + GAP, sheet.position.y), Vector2(300.0, sheet.size.y))


static func inventory_rect(view: Vector2) -> Rect2:
	var top := 12.0
	var width := 340.0
	return Rect2(Vector2(view.x - 12.0 - width, top), Vector2(width, jump_rect(view).position.y - GAP - top))
