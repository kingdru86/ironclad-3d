extends RefCounted
## Pure rules for the chat feed: how many lines are kept, and how visible the feed is as time
## passes since the newest line. It rests almost invisible, lights up for a new line, holds,
## then fades back.

const MAX_LINES := 6
const HOLD := 6.0
const FADE := 2.0
const IDLE_ALPHA := 0.15
const WIDTH := 330.0
const HEIGHT := 110.0
const CHANNEL_COLORS := {"World": "#9fd8ff", "System": "#ffe2a0", "Party": "#a8f0a8", "Combat": "#ffb0a0"}


## 1 for a new line, falling to IDLE_ALPHA once HOLD + FADE seconds have passed.
static func alpha_for(age: float) -> float:
	if age <= HOLD:
		return 1.0
	if age >= HOLD + FADE:
		return IDLE_ALPHA
	return lerpf(1.0, IDLE_ALPHA, (age - HOLD) / FADE)


## The last MAX_LINES lines (older ones are dropped).
static func trimmed(lines: Array) -> Array:
	return lines.slice(maxi(0, lines.size() - MAX_LINES))


static func color_for(channel: String) -> String:
	return CHANNEL_COLORS.get(channel, "#c6d5dc")


## Top-left corner of the feed: bottom-left, just above the action bar.
static func spot(view: Vector2) -> Vector2:
	return Vector2(20, view.y - 90.0 - HEIGHT)
