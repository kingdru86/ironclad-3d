extends RefCounted
## Realistic Time: the shared world clock of Ironclad 3D. One in-game day (24 in-game hours) lasts
## `cycle_minutes` of real time for every player on the server.
##
## The clock keeps no state. The time of day is worked out from the server's real time and a
## fixed `epoch_unix` (the moment it was midnight in the game), so it survives restarts, cannot
## drift and cannot differ between players. Clients ask for the current time of day now and then
## and keep time themselves in between.
##
## Two modes (config `mode`):
##   "accelerated" (default): a day lasts `cycle_minutes` of real time, as above.
##   "real_time": the in-game time is the real 24-hour time of day, shifted by `utc_offset_hours`
##                (a day is 1,440 real minutes and `cycle_minutes` is ignored).
## This is a plug-in module. Remove it, or switch it off in the staff console, and the world has
## no time of day: the client leaves the lighting as the game set it and other modules treat
## every time as "any". Its data is never stored, so switching it off and on loses nothing.
##
## Defaults: 500 real minutes (8 h 20 min) per in-game day, half of it daylight. Because 500
## minutes does not divide a real day (1,440 minutes) evenly, the night slides about an hour earlier
## each real day, so a player who always logs in at the same hour sees dusk and night within a few
## days instead of the same slice of sky forever. A cycle of exactly 480 minutes would show
## the same sky at the same real time every day.
##
## Daylight is centred on noon (12:00). With `daylight_percent` 50 the sun is up from 06:00 to
## 18:00; dawn is the in-game hour before sunrise and dusk the hour after sunset.

const MIN_CYCLE_MINUTES := 60
const MAX_CYCLE_MINUTES := 2880
const MIN_DAYLIGHT_PERCENT := 20
const MAX_DAYLIGHT_PERCENT := 80
const READS_PER_MINUTE := 120
## The eight phases of a day, each a quarter of the day or of the night: four of daylight
## (sunrise to sunset) then four of night (sunset to the next sunrise). With the default
## settings every phase lasts about an hour of real time (62.5 minutes).
const PHASES := ["morning", "mid_morning", "afternoon", "late_afternoon", "evening", "late_evening", "midnight", "pre_dawn"]

var mode := "accelerated"
var cycle_minutes := 500
var daylight_percent := 50
var epoch_unix := 1767225600
var utc_offset_hours := 0


## Checks the configuration. Returns a message instead of true when a value is out of range.
func module_start(context: Dictionary) -> Variant:
	var config: Dictionary = context["config"]
	mode = str(config.get("mode", "accelerated"))
	if mode not in ["accelerated", "real_time"]:
		return "mode must be accelerated or real_time"
	utc_offset_hours = int(config.get("utc_offset_hours", 0))
	if utc_offset_hours < -12 or utc_offset_hours > 14:
		return "utc_offset_hours must be between -12 and 14"
	cycle_minutes = int(config.get("cycle_minutes", 500))
	daylight_percent = int(config.get("daylight_percent", 50))
	epoch_unix = int(config.get("epoch_unix", 1767225600))
	if cycle_minutes < MIN_CYCLE_MINUTES or cycle_minutes > MAX_CYCLE_MINUTES:
		return "cycle_minutes must be between %d and %d" % [MIN_CYCLE_MINUTES, MAX_CYCLE_MINUTES]
	if daylight_percent < MIN_DAYLIGHT_PERCENT or daylight_percent > MAX_DAYLIGHT_PERCENT:
		return "daylight_percent must be between %d and %d" % [MIN_DAYLIGHT_PERCENT, MAX_DAYLIGHT_PERCENT]
	context["services"].register("realistic-time", "realism.clock", self)
	return true


func module_stop(_context: Dictionary) -> void:
	pass


## The service "realism.clock": the time of day right now, in the same shape the route returns.
## Other modules (such as Realistic Spawns) read it; when this module is off the service is
## missing and they treat every time as "any".
func current_state() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var state := state_at(now, cycle_minutes, daylight_percent, epoch_unix)
	if mode == "real_time":
		state = state_at(now, 1440, daylight_percent, -utc_offset_hours * 3600)
	state["mode"] = mode
	return state


## GET /v1/world/clock. Anything else is 404.
func handle(method: String, endpoint: String, _body: Dictionary, context: Dictionary) -> Dictionary:
	if method != "GET" or endpoint.get_slice("?", 0) != "/v1/world/clock":
		return {"code": 404, "body": {"ok": false, "error": "Not found."}}
	if not context["rate"].call("clock:" + str(context["viewer"]), READS_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "You are refreshing too fast."}}
	# In real_time mode midnight of the real day (shifted by the offset) starts an in-game day of 1,440 minutes.
	var state := current_state()
	state["ok"] = true
	return {"code": 200, "body": state}


## The time of day at real time `unix_time` (seconds, may have a fraction):
##   hour             in-game hour, 0.0 up to (not including) 24.0
##   day              how many whole in-game days have passed since the epoch
##   period           "dawn", "day", "dusk" or "night"
##   phase            one of PHASES; phase_index (0 to 7), phase_progress (0 to 1 through it),
##                    seconds_to_next_phase, and is_night
##   seconds_to_next  real seconds until the period changes
##   next_period      the period that follows
##   cycle_seconds    real seconds in one in-game day
##   sunrise, sunset  in-game hours at which the sun rises and sets
##   server_time      `unix_time`, so clients can measure how old this answer is
static func state_at(unix_time: float, cycle_minutes: int, daylight_percent: int, epoch: int) -> Dictionary:
	var cycle_seconds := cycle_minutes * 60.0
	var elapsed := unix_time - epoch
	var cycles := floorf(elapsed / cycle_seconds)
	var hour := (elapsed - cycles * cycle_seconds) / cycle_seconds * 24.0
	var daylight_hours := 24.0 * daylight_percent / 100.0
	var sunrise := 12.0 - daylight_hours / 2.0
	var sunset := 12.0 + daylight_hours / 2.0
	# Period boundaries in hour order, each with the period that starts there.
	var boundaries: Array = [
		[sunrise - 1.0, "dawn"], [sunrise, "day"], [sunset, "dusk"], [sunset + 1.0, "night"],
	]
	var period: String = "night"
	for entry in boundaries:
		if hour >= entry[0]:
			period = entry[1]
	if hour < boundaries[0][0]:
		period = "night"
	var next_hour: float = 24.0 + boundaries[0][0]
	var next_period: String = "dawn"
	for entry in boundaries:
		if entry[0] > hour:
			next_hour = entry[0]
			next_period = entry[1]
			break
	var daylight_length := sunset - sunrise
	var night_length := 24.0 - daylight_length
	var phase_index := 0
	var phase_start := 0.0
	var phase_length := 0.0
	if hour >= sunrise and hour < sunset:
		phase_length = daylight_length / 4.0
		phase_index = mini(int((hour - sunrise) / phase_length), 3)
		phase_start = sunrise + phase_index * phase_length
	else:
		phase_length = night_length / 4.0
		var into_night := fposmod(hour - sunset, 24.0)
		phase_index = 4 + mini(int(into_night / phase_length), 3)
		phase_start = sunset + (phase_index - 4) * phase_length
	var phase_elapsed := fposmod(hour - phase_start, 24.0)
	return {
		"phase": PHASES[phase_index],
		"phase_index": phase_index,
		"phase_progress": phase_elapsed / phase_length,
		"seconds_to_next_phase": (phase_length - phase_elapsed) / 24.0 * cycle_seconds,
		"is_night": phase_index >= 4,
		"server_time": unix_time,
		"hour": hour,
		"day": int(cycles),
		"period": period,
		"next_period": next_period,
		"seconds_to_next": (next_hour - hour) / 24.0 * cycle_seconds,
		"cycle_seconds": cycle_seconds,
		"sunrise": sunrise,
		"sunset": sunset,
	}
