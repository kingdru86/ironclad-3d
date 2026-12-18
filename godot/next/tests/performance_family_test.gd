extends SceneTree
## The performance-guard family: the parent works alone, each part works with only the parent,
## a missing part means "do nothing", parts undo their own changes when switched off, and the
## module manager starts the parts after the parent and refuses to stop the parent first.

const Hub = preload("res://modules/performance-guard/provider.gd")
const PresetsPart = preload("res://modules/performance-guard/graphics-presets/provider.gd")
const GuardPart = preload("res://modules/performance-guard/fps-guard/provider.gd")
const LodPart = preload("res://modules/performance-guard/lod-tools/provider.gd")
const BattlePart = preload("res://modules/performance-guard/battle-test/provider.gd")
const Settings = preload("res://modules/performance-guard/graphics_settings.gd")
const DeviceProfile = preload("res://modules/performance-guard/device_profile.gd")
const PARTS := ["performance-graphics-presets", "performance-fps-guard", "performance-lod-tools", "performance-battle-test"]
const TEST_PATH := "user://graphics_family_test.cfg"

var failures := 0
var appearance


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


func new_hub() -> Object:
	var hub = Hub.new()
	hub.settings_path = TEST_PATH
	hub.module_enable(null)
	return hub


func page_of(hub) -> Node:
	var page = hub.build_page({"appearance": appearance})
	root.add_child(page)
	return page


func verify() -> void:
	appearance = load("res://scripts/appearance_service.gd").new()
	var app := Node.new()
	root.add_child(app)

	# Device profiles are shared by the family.
	check(DeviceProfile.profile_for(2048, 6, "Apple A11 GPU", true) == "LOW", "an iPhone 8 is a legacy phone")
	check(DeviceProfile.profile_for(5600, 8, "Adreno (TM) 640", true) == "MID", "a Galaxy S10 is mid range")
	check(DeviceProfile.profile_for(-1, 8, "Mali-G52", true) == "LOW", "unknown memory with a low-end GPU is low end")
	check(DeviceProfile.detect() in ["LOW", "MID", "ULTRA"], "this machine gets a profile")

	# A part whose parent is missing does nothing and does not fail.
	check(Hub.hub() == null, "no hub before the parent starts")
	var orphan = PresetsPart.new()
	check(orphan.module_enable(null) and orphan.module_disable(null), "a part without its parent starts and stops quietly")

	# The parent alone.
	var hub = new_hub()
	check(Hub.hub() == hub, "the hub is published while the parent runs")
	check(hub.device_profile in ["LOW", "MID", "ULTRA"], "the parent reads the device profile")
	check(hub.available_presets().is_empty(), "the parent alone offers no presets")
	var plain := MeshInstance3D.new()
	plain.mesh = SphereMesh.new()
	var plain_mesh := plain.mesh
	check(not hub.build_lods(plain) and plain.mesh == plain_mesh, "without lod-tools a mesh is left unchanged")
	var cap_before := Engine.max_fps
	hub.settings.preset = "low"
	hub.app_tick(0.1, app)
	check(Engine.max_fps == cap_before, "a saved fixed preset changes nothing without the presets part")
	hub.settings.change("show_fps", true)
	hub.apply()
	check(app.get_child_count() == 1, "the parent shows the FPS counter on its own")
	hub.settings.change("show_fps", false)
	hub.apply()
	await process_frame
	check(app.get_child_count() == 0, "the counter goes away again")

	# Presets alone with the parent.
	var presets = PresetsPart.new()
	presets.module_enable(null)
	check(hub.available_presets() == ["battery", "low", "medium", "high", "ultra"], "presets offers the fixed presets, in order")
	check(not hub.choose_preset("auto"), "Auto cannot be chosen without the frame guard")
	var scale_before: float = app.get_viewport().scaling_3d_scale
	check(hub.choose_preset("battery") and hub.settings.max_fps == 30, "choosing a preset fills its values")
	hub.apply()
	check(Engine.max_fps == 30 and is_equal_approx(app.get_viewport().scaling_3d_scale, 0.7), "a fixed preset is applied")
	var page = page_of(hub)
	check(page.find_children("*", "OptionButton", true, false).size() == 4, "the page shows presets, frame cap, shadows and anti-aliasing")
	check(page.find_children("*", "Button", false, false).filter(func(b): return b.get_class() == "Button").is_empty(), "no battle test button without its part")
	page.free()
	presets.module_disable(null)
	check(Engine.max_fps == cap_before and is_equal_approx(app.get_viewport().scaling_3d_scale, scale_before), "switching presets off restores the frame cap and resolution")
	check(hub.available_presets().is_empty(), "its presets leave with it")

	# The frame guard alone with the parent.
	hub.settings.preset = "auto"
	var guard = GuardPart.new()
	guard.module_enable(null)
	check(hub.available_presets() == ["auto"], "the frame guard offers Auto")
	guard.app_tick(0.1, app)
	await process_frame
	check(guard.guard() != null and guard.guard().is_active, "the guard runs under Auto")
	check(hub.choose_preset("auto"), "Auto can be chosen")
	hub.settings.preset = "medium"
	hub.apply()
	check(not guard.guard().is_active, "the guard pauses under a fixed preset")
	hub.settings.preset = "auto"
	hub.apply()
	check(guard.guard().is_active, "the guard resumes under Auto")
	var auto_page = page_of(hub)
	check(auto_page.find_children("*", "OptionButton", true, false).is_empty(), "the guard alone adds no preset list")
	auto_page.free()
	guard.module_disable(null)
	await process_frame
	check(Engine.max_fps == cap_before and app.get_child_count() == 0, "switching the guard off removes it and restores the frame cap")

	# LOD tools alone with the parent.
	var lods = LodPart.new()
	lods.module_enable(null)
	var dense := MeshInstance3D.new()
	var primitive := SphereMesh.new()
	primitive.radial_segments = 64
	primitive.rings = 32
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, primitive.get_mesh_arrays())
	dense.mesh = array_mesh
	check(hub.build_lods(dense) and dense.mesh != array_mesh, "lod-tools builds LODs through the hub")
	check(not hub.build_lods(null), "a missing mesh instance is refused")
	lods.module_disable(null)
	check(not hub.build_lods(plain), "LODs stop when lod-tools is off")

	# Battle test alone with the parent: a button, but no modes to run, so nothing starts.
	var battle = BattlePart.new()
	battle.module_enable(null)
	var battle_page = page_of(hub)
	var buttons: Array = battle_page.find_children("*", "Button", false, false).filter(func(b): return b.get_class() == "Button")
	check(buttons.size() == 1, "battle test adds its button")
	battle.start_test()
	check(app.get_child_count() == 0, "with no graphics modes the battle test does not start")
	battle_page.free()
	# With presets but no frame guard the test runs only the fixed presets.
	presets = PresetsPart.new()
	presets.module_enable(null)
	battle.start_test()
	var test: Node = app.get_node_or_null("BattleBenchmark")
	check(test != null and test.modes == ["battery", "low", "medium", "high", "ultra"], "the test plays only the modes the running parts offer")
	check(test != null and not "auto" in test.modes, "Auto is skipped without the frame guard")
	battle.module_disable(null)
	presets.module_disable(null)
	await process_frame
	check(app.get_node_or_null("BattleBenchmark") == null, "switching the battle test off ends a running test")

	hub.module_disable(null)
	check(Hub.hub() == null and hub.parts.is_empty(), "the hub is gone when the parent stops")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	Engine.max_fps = cap_before

	# The module manager: parts start after the parent and stop before it.
	var manager = load("res://scripts/module_manager.gd").new()
	var stubs := {}
	for id in ["core-auth", "core-social", "core-world"]:
		stubs[id] = RefCounted.new()
	manager.initialize_catalog("res://modules/modules.json", stubs)
	var running: bool = manager.get_state("performance-guard") == "enabled"
	for id in PARTS:
		running = running and manager.get_state(id) == "enabled"
	check(running, "the parent and all four parts start")
	var live = Hub.hub()
	check(live != null and live.parts.size() == 4, "every part registered with the hub")
	check(manager.has_ui("settings.graphics"), "the Graphics section is offered")
	check(not manager.disable("performance-guard"), "the parent cannot stop while parts run")
	var stopped := true
	for id in PARTS:
		stopped = stopped and manager.disable(id)
	check(stopped and live.parts.is_empty(), "each part stops on its own and leaves the hub")
	check(manager.disable("performance-guard") and not manager.has_ui("settings.graphics"), "then the parent stops and its section goes")
	check(manager.get_state("core-auth") == "enabled", "the rest of the game is unaffected")
	check(not manager.enable("performance-fps-guard") or manager.get_state("performance-fps-guard") != "enabled", "a part cannot start without its parent")
	var restarted: bool = manager.enable("performance-guard")
	for id in PARTS:
		restarted = restarted and manager.enable(id)
	check(restarted and Hub.hub() != null and Hub.hub().parts.size() == 4, "parent first, then the parts come back")
	for id in PARTS:
		manager.disable(id)
	manager.disable("performance-guard")
	# Switch off the realism family too, so no module hub is left in Engine metadata at exit.
	manager.disable("realistic-time")
	manager.disable("realism")
	app.free()
	plain.free()
	dense.free()
	print("Performance family: %d failures" % failures)
	quit(1 if failures > 0 else 0)
