extends RefCounted
## Pure rules for the combat HUD: which picture goes with which server id, how much of a
## bar to show and which icons to list. No nodes here, so it is easy to test.

const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const ART := "res://modules/combat-hud/art/%s/%s.png"
const STATUSES := ["vulnerable", "burning", "chilled", "shocked", "poisoned", "corrupted", "staggered"]
const SKILLS := ["shock_burst", "repair_pulse", "phase_drive"]
const PASSIVES := ["assault_calibration", "reactive_armor", "evasion_matrix"]
const BOSSES := ["forge_warden", "null_reaper", "storm_colossus"]
const TIERS := ["regular", "elite", "enhanced", "boss", "uber", "world"]
const BAR_SIZE := Vector2(256, 32)
## Fill area inside the end caps (from the art pack README).
const BAR_X0 := 10.0
const BAR_X1 := 246.0
const BAR_Y0 := 7.0
const BAR_Y1 := 25.0


static func art_path(group: String, id: String) -> String:
	return ART % [group, id]


static func fraction(value: float, maximum: float) -> float:
	return clampf(value / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0


## The part of a full bar to cover with the dark track so only `frac` of it looks filled.
static func mask_rect(frac: float) -> Rect2:
	var x := BAR_X0 + (BAR_X1 - BAR_X0) * clampf(frac, 0.0, 1.0)
	return Rect2(x, BAR_Y0, BAR_X1 - x, BAR_Y1 - BAR_Y0)


static func tier_of(row: Dictionary) -> String:
	var tier := str(row.get("tier", "regular"))
	return tier if tier in TIERS else "regular"


static func has_portrait(kind: String) -> bool:
	return kind in BOSSES


## [{"id", "left"}] for the statuses in a snapshot, longest first; unknown ids are ignored.
static func status_rows(st: Variant) -> Array:
	var rows: Array = []
	if typeof(st) != TYPE_DICTIONARY:
		return rows
	for id in st:
		if str(id) in STATUSES and float(st[id]) > 0.0:
			rows.append({"id": str(id), "left": float(st[id])})
	rows.sort_custom(func(a, b): return a["left"] > b["left"])
	return rows


## [{"id", "group", "left"}]: the skills first, then the passives this player has.
## `left` is seconds of cooldown remaining (0 = ready; passives are always 0).
static func ability_rows(passives: Variant, cd: Variant) -> Array:
	var rows: Array = []
	var cooling: Dictionary = cd if typeof(cd) == TYPE_DICTIONARY else {}
	for id in SKILLS:
		rows.append({"id": id, "group": "skills", "left": float(cooling.get(id, 0.0))})
	if typeof(passives) == TYPE_ARRAY:
		for id in passives:
			if str(id) in PASSIVES:
				rows.append({"id": str(id), "group": "passives", "left": 0.0})
	return rows


## Where each piece goes on a screen of size `view`. Measured on a phone: the chat feed
## takes the bottom-left corner above the action bar (about 200 high), the action bar runs along the bottom, the
## hint text sits top-left and the party panel top-right, so the bars go just above the chat
## panel, the ability icons bottom-right above the action bar, and the target at top centre.
static func layout(view: Vector2) -> Dictionary:
	var bar := HudLayout.bar_rect(view)
	var attack := HudLayout.attack_rect(view)
	var bars_y := view.y - 200.0 - 8.0 - (BAR_SIZE.y * 2.0 + 2.0)
	return {
		"bars": Vector2(20, bars_y),
		"statuses": Vector2(20, bars_y - 46.0),
		"abilities": Vector2(attack.position.x - 14.0 - 4.0 * 46.0, bar.position.y - 34.0 - 50.0),
		"target": Vector2(view.x * 0.5 - 128.0 + 40.0, 24),
	}
