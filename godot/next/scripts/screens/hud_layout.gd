extends RefCounted
## Where the bottom controls go and how big they are, so a thumb can hit them. Everything is
## computed from the view size. The hotbar (ten slots) sits centred on the bottom edge between a
## big life orb on its left and a big mana orb on its right, as in Diablo 4. The touch buttons
## (Jump, Attack) stack above the right end, inside reach of the right thumb. The menus
## (CHARACTER, BAG, SKILLS, SOCIAL, SYSTEM) open from one MENU button under the minimap, or Esc.

## Smallest comfortable touch target (about 9 mm on a phone).
const TOUCH_MIN := 56.0
const GAP := 8.0
const PAD := 8.0
const SLOT := Vector2(64, 64)
## The orbs are big, like the reference: about one and three quarter slots across.
const ORB := 112.0
## How far each orb tucks over the end of the bar.
const ORB_TUCK := 16.0
const SLOTS := 10
const MENUS := 5
const EDGE := 12.0
const BIG := Vector2(104, 76)
const MENU_BUTTON := Vector2(120, 56)
const MENU_PANEL_WIDTH := 200.0
const FLYOUT_WIDTH := 180.0
## Top of the MENU button: under the minimap and its coordinates line.
const MENU_TOP := 186.0
## The party list's width; it is flush with the right edge of the screen.
const PARTY_WIDTH := 230.0


## Shrinks everything a little when the screen is narrower than the orbs and the bar need.
static func scale_for(view: Vector2) -> float:
	return clampf((view.x - 2.0 * EDGE) / natural_width(), 0.82, 1.0)


## The hotbar alone: ten slots with their gaps and padding.
static func core_width() -> float:
	return 2.0 * PAD + SLOTS * SLOT.x + (SLOTS - 1) * GAP


## The hotbar with an orb at each end.
static func natural_width() -> float:
	return core_width() + 2.0 * (ORB - ORB_TUCK)


static func slot_size(view: Vector2) -> Vector2:
	return (SLOT * scale_for(view)).floor()


static func orb_space(view: Vector2) -> float:
	return floorf(ORB * scale_for(view))


## The hotbar, centred on the screen. It sits high enough that the orbs, centred on it, rest on
## the bottom edge.
static func bar_rect(view: Vector2) -> Rect2:
	var factor := scale_for(view)
	var size := Vector2(floorf(core_width() * factor), slot_size(view).y + 2.0 * PAD)
	var orb := orb_space(view)
	var top := view.y - 6.0 - orb * 0.5 - size.y * 0.5
	return Rect2(Vector2(floorf((view.x - size.x) * 0.5), floorf(top)), size)


## Top-left corners of the life orb (left end of the bar) and the mana orb (right end).
static func orbs_at(view: Vector2) -> Array:
	var bar := bar_rect(view)
	var orb := orb_space(view)
	var tuck := floorf(ORB_TUCK * scale_for(view))
	var y := floorf(bar.get_center().y - orb * 0.5)
	return [Vector2(bar.position.x - orb + tuck, y), Vector2(bar.end.x - tuck, y)]


## The highest point of the bottom controls (an orb's top), so panels stop above it.
static func bottom_top(view: Vector2) -> float:
	return minf(bar_rect(view).position.y, orbs_at(view)[0].y)


## Attack sits above the right end of the screen, clear of the bar; Jump above it.
static func attack_rect(view: Vector2) -> Rect2:
	var bar := bar_rect(view)
	return Rect2(Vector2(view.x - EDGE - BIG.x, bar.position.y - EDGE - BIG.y), BIG)


static func jump_rect(view: Vector2) -> Rect2:
	var attack := attack_rect(view)
	return Rect2(attack.position - Vector2(0, EDGE + BIG.y), BIG)


## The MENU button: on the right edge, under the minimap.
static func menu_button_rect(view: Vector2) -> Rect2:
	return Rect2(Vector2(view.x - 20.0 - MENU_BUTTON.x, MENU_TOP), MENU_BUTTON)


## Where the party list goes: under the MENU button.
static func party_top() -> float:
	return MENU_TOP + MENU_BUTTON.y + GAP


## The menu that MENU (or Esc) opens: one row per menu, left of the MENU button, tops lined up.
static func menu_panel_rect(view: Vector2) -> Rect2:
	var button := menu_button_rect(view)
	var size := Vector2(MENU_PANEL_WIDTH, MENUS * (TOUCH_MIN + GAP) + GAP)
	return Rect2(Vector2(button.position.x - GAP - size.x, button.position.y), size)


## A sub-menu (SOCIAL's options) beside row `index` of the menu, kept above the orbs and the bar.
static func flyout_rect(view: Vector2, index: int, count := 1) -> Rect2:
	var panel := menu_panel_rect(view)
	var size := Vector2(FLYOUT_WIDTH, count * (TOUCH_MIN + GAP) + GAP)
	var top := minf(panel.position.y + index * (TOUCH_MIN + GAP), bottom_top(view) - GAP - size.y)
	return Rect2(Vector2(panel.position.x - GAP - size.x, top), size)


## The character sheet: docked to the left, from the top edge down to just above the orbs.
static func character_rect(view: Vector2) -> Rect2:
	var top := 12.0
	return Rect2(Vector2(12.0, top), Vector2(380.0, bottom_top(view) - GAP - top))


## The details box that opens beside the character sheet, and the bag docked on the right
## (it stops above the Jump button so the thumb controls stay usable).
static func details_rect(view: Vector2) -> Rect2:
	var sheet := character_rect(view)
	return Rect2(Vector2(sheet.end.x + GAP, sheet.position.y), Vector2(300.0, sheet.size.y))


static func inventory_rect(view: Vector2) -> Rect2:
	var top := 12.0
	var width := 340.0
	return Rect2(Vector2(view.x - 12.0 - width, top), Vector2(width, jump_rect(view).position.y - GAP - top))
