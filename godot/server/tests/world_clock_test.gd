extends SceneTree
## The world clock's arithmetic: hours, periods, boundaries, the epoch, restarts (no state) and the
## sliding night that makes a fixed daily login hour see every part of the sky.

const Clock = preload("res://modules/world-clock/server.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func at(seconds: float, cycle := 500, daylight := 50) -> Dictionary:
	return Clock.state_at(1000000.0 + seconds, cycle, daylight, 1000000)


func _initialize() -> void:
	var start := at(0.0)
	check(start["hour"] == 0.0 and start["period"] == "night" and start["day"] == 0, "the epoch is midnight of day 0")
	var cycle := 500 * 60.0
	check(is_equal_approx(at(cycle / 4.0)["hour"], 6.0) and at(cycle / 4.0)["period"] == "day", "a quarter cycle is 06:00, sunrise")
	check(is_equal_approx(at(cycle / 2.0)["hour"], 12.0) and at(cycle / 2.0)["period"] == "day", "half a cycle is noon")
	check(at(cycle * 0.74)["period"] == "dusk" or at(cycle * 0.74)["period"] == "day", "just before 18:00 is still day or dusk")
	check(at(cycle * 0.76)["period"] == "dusk", "18:00 to 19:00 is dusk")
	check(at(cycle * 0.8)["period"] == "night", "after 19:00 is night")
	check(at(cycle * 0.22)["period"] == "dawn", "05:00 to 06:00 is dawn")
	check(at(cycle * 0.1)["period"] == "night", "early morning is night")
	var next_day := at(cycle + 60.0)
	check(next_day["day"] == 1 and next_day["hour"] < 1.0, "after one cycle it is day 1")
	var before := at(-60.0)
	check(before["day"] == -1 and before["hour"] > 23.0, "before the epoch the clock still works")

	var wait := at(0.0)
	check(is_equal_approx(wait["seconds_to_next"], 5.0 / 24.0 * cycle) and wait["next_period"] == "dawn", "from midnight, dawn is 5 in-game hours away")
	var later := at(wait["seconds_to_next"] + 1.0)
	check(later["period"] == "dawn", "after waiting it really is dawn")
	check(is_equal_approx(at(cycle * 0.9)["seconds_to_next"], (29.0 - 21.6) / 24.0 * cycle) and at(cycle * 0.9)["next_period"] == "dawn", "late night wraps to the next day's dawn")

	var short_day := at(cycle / 2.0, 500, 20)
	check(is_equal_approx(short_day["sunrise"], 9.6) and is_equal_approx(short_day["sunset"], 14.4), "daylight 20% is 09:36 to 14:24")
	check(at(cycle * 0.3, 500, 20)["period"] == "night", "with short days 07:12 is still night")

	# The night slides: at the same real time each day the in-game hour moves by an hour of real time.
	var daily := 86400.0
	var slide := fposmod(at(daily)["hour"] - at(0.0)["hour"], 24.0)
	check(is_equal_approx(slide, fposmod(daily / cycle * 24.0, 24.0)), "the same real time of day shows a different in-game hour each day")
	var seen := {}
	for day in 30:
		seen[at(day * daily + 19.0 * 3600.0)["period"]] = true
	check(seen.has("night") and seen.has("day"), "a player logging in at the same hour for a month sees both day and night")
	var nights := 0
	for day in 7:
		if at(day * daily + 19.0 * 3600.0)["period"] in ["night", "dusk"]:
			nights += 1
	check(nights >= 1, "within a week a fixed login hour meets dusk or night at least once")
	print("World clock: %d failures" % failures)
	quit(1 if failures > 0 else 0)
