extends SceneTree
## The battle test's bookkeeping: frame statistics, the order of the modes, warm-up frames being
## ignored, and the player's graphics choices coming back afterwards. It is driven with chosen
## frame times, so it does not depend on how fast the machine is.

const Benchmark = preload("res://modules/performance-guard/battle-test/battle_benchmark.gd")
const Settings = preload("res://modules/performance-guard/graphics_settings.gd")
const Presets = preload("res://modules/performance-guard/graphics-presets/presets.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var even := Benchmark.summarize("low", PackedFloat32Array([0.02, 0.02, 0.02, 0.02]))
	check(roundi(even["average"]) == 50 and roundi(even["lowest"]) == 50 and even["frames"] == 4, "steady 20 ms frames are 50 FPS")
	var spiky := PackedFloat32Array()
	for i in 99:
		spiky.append(0.01)
	spiky.append(0.1)
	var stats := Benchmark.summarize("low", spiky)
	check(roundi(stats["lowest"]) == 10 and roundi(stats["one_percent_low"]) == 10 and stats["average"] > 80, "one slow frame in a hundred sets the 1% low")
	check(Benchmark.summarize("low", PackedFloat32Array())["frames"] == 0, "no frames gives zero, not a crash")

	var settings := Settings.new()
	settings.preset = "medium"
	Presets.fill(settings, "medium")
	settings.change("show_fps", true)
	var applied := []
	var test = Benchmark.new()
	test.seconds_per_mode = 2.0
	test.warmup_seconds = 1.0
	root.add_child(test)
	var done := []
	test.finished.connect(func(results): done.append(results))
	test.choose_preset = func(id: String) -> bool:
		settings.preset = id
		Presets.fill(settings, id)
		return true
	test.start(settings, func(): applied.append(settings.preset), false)
	check(test.running and applied == ["battery"], "the test starts on Battery saver")
	var guard := 0
	while test.running and guard < 5000:
		test.step(0.5)
		guard += 1
	check(not test.running and done.size() == 1, "the test finishes and reports once")
	check(test.results.size() == Benchmark.MODES.size(), "every mode has a result")
	var order := []
	for entry in test.results:
		order.append(entry["mode"])
	check(order == Benchmark.MODES, "modes run in the listed order")
	check(test.results[0]["frames"] == 4, "the warm-up second is not counted (frames at 1.5 to 3.0 s)")
	check(applied.size() == Benchmark.MODES.size() + 1, "each mode and the final restore are applied")
	check(settings.preset == "medium" and settings.show_fps and settings.max_fps == 60, "the player's choices come back")
	check(test.report_text().contains("Battery saver") and test.report_text().contains("Auto"), "the report lists every mode")
	test.free()
	print("Battle benchmark: %d failures" % failures)
	quit(1 if failures > 0 else 0)
