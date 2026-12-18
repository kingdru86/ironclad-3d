extends SceneTree
## Realistic Spawns: rule parsing, phase checks, and behaviour with and without a clock.

const Spawns = preload("res://modules/realistic-spawns/server.gd")
const ClockModule = preload("res://modules/realistic-time/server.gd")
const Services = preload("res://modkit/services.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	var rules := ["walker:any", "bird:day", "wolf:night", "hound:evening+midnight"]
	var spawns := Spawns.new()
	var services := Services.new()
	var ok = spawns.module_start({"services": services, "config": {"rules": rules}})
	check(ok == true, "valid rules start")
	check(spawns.is_active("walker", "midnight") and spawns.is_active("walker", "morning"), "any is always out")
	check(spawns.is_active("bird", "afternoon") and not spawns.is_active("bird", "midnight"), "day only")
	check(spawns.is_active("wolf", "pre_dawn") and not spawns.is_active("wolf", "morning"), "night only")
	check(spawns.is_active("hound", "evening") and not spawns.is_active("hound", "pre_dawn"), "named phases")
	check(spawns.is_active("unlisted", "midnight"), "kind without a rule is always out")
	check(spawns.is_active("bird", ""), "no phase means no hiding")
	check(spawns.current_phase() == "", "no clock service gives no phase")
	var snap := spawns.snapshot("midnight")
	check(snap["hidden"] == ["bird"] and "wolf" in snap["active"], "snapshot splits active and hidden")
	# With the clock module providing the service the phase comes from it.
	var clock := ClockModule.new()
	clock.module_start({"services": services, "config": {"mode": "accelerated"}})
	check(spawns.current_phase() in ClockModule.PHASES, "phase comes from the clock service")
	services.unregister_owner("realistic-time")
	check(spawns.current_phase() == "", "clock removed: back to no phase")
	for bad in [["walker"], ["a:b:c"], [":day"], ["x:noon"], ["x:day", "x:night"], [5], "text"]:
		check(Spawns.parse_rules(bad).has("error"), "rejects " + str(bad))
	var many := []
	for i in 201:
		many.append("k%d:day" % i)
	check(Spawns.parse_rules(many).has("error"), "rejects too many rules")
	print("Realistic spawns: %d failures" % failures)
	quit(failures)
