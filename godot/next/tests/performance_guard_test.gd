extends SceneTree
## The performance guard raises the LOD threshold when the frame rate is low, lowers it when
## there is headroom (never below the device's limit), leaves it alone in between, hides and
## restores only the nodes it changed, and puts everything back on shutdown.

const Guard = preload("res://modules/performance-guard/mobile_fps_guard.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var cap_before := Engine.max_fps
	var guard = Guard.new()
	root.add_child(guard)
	await process_frame
	check(guard.is_active, "the guard starts")
	check(Engine.max_fps == 0, "the frame cap is lifted while it runs")
	var hidden_node := Node3D.new()
	hidden_node.add_to_group(guard.non_essential_group)
	root.add_child(hidden_node)
	var own_hidden := Node3D.new()
	own_hidden.visible = false
	own_hidden.add_to_group(guard.non_essential_group)
	root.add_child(own_hidden)
	var tiers := []
	guard.quality_tier_changed.connect(func(tier, _value): tiers.append(tier))
	guard.min_allowed_threshold = guard.high_lod_threshold
	guard._set_threshold(1.0)

	var before: float = guard.current_threshold
	guard.react_to_fps(40.0)
	check(guard.current_threshold == before, "between the floor and the target nothing changes")
	guard.react_to_fps(0.0)
	check(guard.current_threshold == before, "a zero reading is ignored")
	guard.react_to_fps(20.0)
	check(guard.current_threshold > before, "a low frame rate raises the threshold")
	for _i in 20:
		guard.react_to_fps(10.0)
	check(is_equal_approx(guard.current_threshold, guard.max_lod_threshold), "the threshold stops at the maximum")
	check(guard.current_tier == "SAFETY_FLOOR" and "SAFETY_FLOOR" in tiers, "the safety floor tier is reported")
	check(not hidden_node.visible, "non-essential nodes are hidden at the safety floor")
	for _i in 100:
		guard.react_to_fps(60.0)
	check(is_equal_approx(guard.current_threshold, guard.min_allowed_threshold), "recovery stops at the device's limit")
	check(hidden_node.visible, "hidden nodes come back when quality recovers")
	check(not own_hidden.visible, "a node hidden by something else is left hidden")

	for _i in 20:
		guard.react_to_fps(10.0)
	guard.shutdown()
	check(hidden_node.visible and not own_hidden.visible, "shutdown restores only what the guard hid")
	check(Engine.max_fps == cap_before, "shutdown restores the frame cap")
	check(root.mesh_lod_threshold == 1.0, "shutdown restores the LOD threshold")
	print("Performance guard: %d failures" % failures)
	quit(1 if failures > 0 else 0)
