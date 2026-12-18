extends SceneTree
## The Graphics settings: the stored values and their validation, saving and loading (including a
## damaged file), the fixed presets and applying them to the running game, and the settings page
## built by the parent with the presets and frame-guard parts plugged in.

const Settings = preload("res://modules/performance-guard/graphics_settings.gd")
const Presets = preload("res://modules/performance-guard/graphics-presets/presets.gd")
const Hub = preload("res://modules/performance-guard/provider.gd")
const PresetsPart = preload("res://modules/performance-guard/graphics-presets/provider.gd")
const GuardPart = preload("res://modules/performance-guard/fps-guard/provider.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var settings := Settings.new()
	check(settings.is_auto() and Settings.default_preset() == "auto", "a new device starts on Auto")
	settings.preset = "battery"
	Presets.fill(settings, "battery")
	check( settings.max_fps == 30 and settings.render_scale == 0.7, "Battery saver caps at 30 FPS and 70% resolution")
	settings.preset = "ultra"
	Presets.fill(settings, "ultra")
	check( settings.max_fps == 0 and settings.anti_aliasing == 3, "Ultra removes the cap and uses MSAA 4x")
	check(Presets.matches(settings), "a preset matches itself")
	check(settings.change("shadows", 0) and not Presets.matches(settings), "changing one value makes the preset custom")
	for bad in [["max_fps", 45], ["max_fps", "60"], ["render_scale", "big"], ["shadows", 3], ["shadows", -1], ["anti_aliasing", 9], ["show_fps", 1], ["nothing", 1], ["render_scale", null]]:
		check(not settings.change(bad[0], bad[1]), "rejects %s" % str(bad))
	check(settings.change("render_scale", 0.1) and settings.render_scale == Settings.MIN_SCALE, "resolution is kept at 50% or more")
	check(settings.change("render_scale", 7.0) and settings.render_scale == 1.0, "resolution is kept at 100% or less")

	var path := "user://graphics_test.cfg"
	settings.preset = "medium"
	Presets.fill(settings, "medium")
	settings.change("show_fps", true)
	check(settings.save_to(path), "saving works")
	var loaded := Settings.new()
	check(loaded.load_from(path) and loaded.preset == "medium" and loaded.show_fps and loaded.render_scale == 0.9, "saved choices load back")
	var damaged := FileAccess.open(path, FileAccess.WRITE)
	damaged.store_string('[graphics]\npreset="hack"\nmax_fps=77\nrender_scale="x"\nshadows=99\nshow_fps="yes"\n')
	damaged.close()
	var safe := Settings.new()
	check(safe.load_from(path) and safe.preset == "auto" and safe.max_fps == 0 and safe.render_scale == 1.0 and safe.shadows == 2 and not safe.show_fps, "a hand-edited file cannot set bad values")
	var garbage := FileAccess.open(path, FileAccess.WRITE)
	garbage.store_string("not a config {{{")
	garbage.close()
	var untouched := Settings.new()
	untouched.load_from(path)
	check(untouched.preset == "auto" and untouched.max_fps == 0 and untouched.shadows == 2, "an unreadable file leaves the defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	var sun := DirectionalLight3D.new()
	sun.add_to_group("graphics_sun")
	root.add_child(sun)
	var fixed := Settings.new()
	fixed.preset = "low"
	Presets.fill(fixed, "low")
	var cap_before := Engine.max_fps
	Presets.apply(fixed, root, self)
	check(Engine.max_fps == 60 and is_equal_approx(root.scaling_3d_scale, 0.75) and not sun.shadow_enabled, "a fixed preset sets cap, resolution and shadows")
	fixed.preset = "high"
	Presets.fill(fixed, "high")
	Presets.apply(fixed, root, self)
	check(sun.shadow_enabled and root.msaa_3d == Viewport.MSAA_2X, "High turns shadows and MSAA 2x on")
	var auto := Settings.new()
	root.scaling_3d_scale = 1.0
	Presets.apply(auto, root, self)
	check(is_equal_approx(root.scaling_3d_scale, 1.0), "Auto leaves the values to the guard")
	Engine.max_fps = cap_before
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_DISABLED

	var appearance = load("res://scripts/appearance_service.gd").new()
	var changes := []
	var hub := Hub.new()
	hub.settings_path = "user://graphics_page_test.cfg"
	hub.module_enable(null)
	hub.settings = fixed
	var presets_part := PresetsPart.new()
	presets_part.module_enable(null)
	var guard_part := GuardPart.new()
	guard_part.module_enable(null)
	var page = hub.build_page({"appearance": appearance})
	page.on_changed = func(redraw): changes.append(redraw)
	root.add_child(page)
	await process_frame
	var pickers: Array = page.find_children("*", "OptionButton", true, false)
	check(pickers.size() == 4, "a fixed preset shows presets, frame cap, shadows and anti-aliasing")
	pickers[0].item_selected.emit(hub.available_presets().find("low"))
	check(fixed.preset == "low" and changes == [true], "picking a preset changes it and asks for a redraw")
	pickers[2].item_selected.emit(0)
	check(fixed.shadows == 0 and changes.back() == false, "picking a shadow level changes it")
	hub.settings = Settings.new()
	var auto_page = hub.build_page({"appearance": appearance})
	root.add_child(auto_page)
	await process_frame
	check(auto_page.find_children("*", "OptionButton", true, false).size() == 1, "Auto shows only the preset list")
	check(auto_page.find_children("*", "CheckBox", true, false).size() == 1, "the parent adds the Show FPS switch")
	guard_part.module_disable(null)
	presets_part.module_disable(null)
	hub.module_disable(null)
	var bare = Hub.new()
	bare.settings_path = hub.settings_path
	bare.module_enable(null)
	var bare_page = bare.build_page({"appearance": appearance})
	check(bare_page.find_children("*", "OptionButton", true, false).is_empty() and bare_page.find_children("*", "CheckBox", true, false).size() == 1, "the parent alone offers only Show FPS")
	check(not bare.choose_preset("low") and not bare.choose_preset("auto"), "without parts no preset can be chosen")
	bare.module_disable(null)
	bare_page.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(hub.settings_path))
	print("Graphics settings: %d failures" % failures)
	quit(1 if failures > 0 else 0)
