extends SceneTree
## The world clock's arithmetic: hours, periods, boundaries, the epoch, restarts (no state) and the
## sliding night that makes a fixed daily login hour see every part of the sky.

const Clock = preload("res://modules/realistic-time/server.gd")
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
	# The eight phases: four of daylight, four of night, in order, each a quarter.
	var names := []
	var last_index := -1
	for step in 200:
		var phase := at(step * cycle / 200.0)
		if phase["phase_index"] != last_index:
			names.append(phase["phase"])
			last_index = phase["phase_index"]
	check(names == ["midnight", "pre_dawn", "morning", "mid_morning", "afternoon", "late_afternoon", "evening", "late_evening"], "a day runs midnight, pre-dawn, morning, mid-morning, afternoon, late afternoon, evening, late evening")
	check(at(cycle * 0.26)["phase"] == "morning" and at(cycle * 0.42)["phase"] == "mid_morning" and at(cycle * 0.6)["phase"] == "afternoon" and at(cycle * 0.7)["phase"] == "late_afternoon", "daylight splits into four equal phases")
	check(at(cycle * 0.8)["phase"] == "evening" and at(cycle * 0.95)["phase"] == "late_evening" and at(cycle * 0.05)["phase"] == "midnight" and at(cycle * 0.2)["phase"] == "pre_dawn", "night splits into four equal phases")
	check(at(cycle * 0.6)["is_night"] == false and at(cycle * 0.05)["is_night"] == true, "is_night follows the phase")
	var in_phase := at(cycle * 0.25 + 10.0)
	check(in_phase["phase"] == "morning" and in_phase["phase_progress"] < 0.01, "a phase starts at progress 0")
	check(is_equal_approx(at(cycle * 0.3)["seconds_to_next_phase"], 62.5 * 60.0 - (cycle * 0.3 - cycle * 0.25)), "the next phase is 62.5 real minutes after the previous one began")
	check(at(cycle * 0.25 + at(cycle * 0.25)["seconds_to_next_phase"] + 1.0)["phase"] == "mid_morning", "waiting out a phase moves to the next")
	var short_phases := at(cycle * 0.5, 500, 20)
	check(short_phases["phase"] == "afternoon" and short_phases["phase_progress"] < 0.01, "with 20% daylight noon begins the afternoon of four shorter phases")
	var minutes := 0.0
	for index in 200:
		var s1 := at(index * cycle / 200.0 + 1.0)
		if s1["phase_index"] == 0 and s1["phase"] == "morning":
			minutes = s1["seconds_to_next_phase"] / 60.0
			break
	check(minutes > 50.0 and minutes < 63.0, "each phase is about an hour of real time")
	print("World clock: %d failures" % failures)
	quit(1 if failures > 0 else 0)
