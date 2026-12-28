extends RefCounted
## Pure rules for the touch overlay: which half of the screen a finger belongs to, how far a
## drag moves the stick, and which hotbar slot casts which skill.

const STICK_RADIUS := 80.0
const DEADZONE := 0.15
## Every spell in hotbar order: a character's slots hold the ones it has learned, in this order.
const SKILL_ORDER := ["thunder", "heal", "shock_burst", "repair_pulse", "phase_drive"]
## Spells without their own icon yet borrow one.
const ICON_STAND_INS := {"thunder": "shock_burst", "heal": "repair_pulse"}


## The skills on hotbar slots 1, 2, 3...: the spells `known` holds, in SKILL_ORDER (any others
## the server teaches come after, in the order given).
static func slots_for(known: Array) -> Array:
	var ids: Array = SKILL_ORDER.filter(func(id): return known.has(id))
	for id: Variant in known:
		if not ids.has(str(id)):
			ids.append(str(id))
	return ids


## The left half of the screen moves, the right half looks.
static func side_of(x: float, width: float) -> String:
	return "left" if x < width * 0.5 else "right"


## Stick vector for a finger that went down at `origin` and is now at `pos`. Dragging up is
## forward (0, -1), as the on-screen arrows used before. Short drags inside the dead zone
## give zero; a full radius gives length 1.
static func stick(origin: Vector2, pos: Vector2, radius := STICK_RADIUS, deadzone := DEADZONE) -> Vector2:
	var offset := pos - origin
	if offset.length() < 0.001:
		return Vector2.ZERO
	var strength := clampf(offset.length() / radius, 0.0, 1.0)
	if strength < deadzone:
		return Vector2.ZERO
	return offset.normalized() * ((strength - deadzone) / (1.0 - deadzone))


## Where the knob is drawn: the finger, held inside the ring.
static func knob_at(origin: Vector2, pos: Vector2, radius := STICK_RADIUS) -> Vector2:
	return origin + (pos - origin).limit_length(radius)


## The text on a skill slot: seconds left, or empty when it is ready.
static func cooldown_text(left: float) -> String:
	return str(int(ceilf(left))) if left > 0.0 else ""
