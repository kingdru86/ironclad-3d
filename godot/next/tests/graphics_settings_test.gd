extends SceneTree
## The Graphics settings: presets, validation of every value, saving and loading (including a
## damaged file), applying to the running game, and the settings page.

const Settings = preload("res://modules/performance-guard/graphics_settings.gd")
const Page = preload("res://modules/performance-guard/graphics_page.gd")
const WorldDetail = preload("res://modules/performance-guard/world_detail.gd")


## Listens to the "graphics_detail" contract the way a world module does.
class Listener extends Node:
	var heard: Array = []
	func _ready() -> void:
		add_to_group("graphics_detail")
	func set_graphics_detail(level: int) -> void:
		heard.append(level)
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
	check(not settings.choose_preset("turbo"), "an unknown preset is refused")
	check(settings.choose_preset("battery") and settings.max_fps == 30 and settings.render_scale == 0.7, "Battery saver caps at 30 FPS and 70% resolution")
	check(settings.choose_preset("ultra") and settings.max_fps == 0 and settings.anti_aliasing == 3, "Ultra removes the cap and uses MSAA 4x")
	check(settings.matches_preset(), "a preset matches itself")
	check(settings.change("shadows", 0) and not settings.matches_preset(), "changing one value makes the preset custom")
	for bad in [["max_fps", 45], ["max_fps", "60"], ["render_scale", "big"], ["shadows", 3], ["shadows", -1], ["anti_aliasing", 9], ["show_fps", 1], ["nothing", 1], ["render_scale", null]]:
		check(not settings.change(bad[0], bad[1]), "rejects %s" % str(bad))
	check(settings.change("render_scale", 0.1) and settings.render_scale == Settings.MIN_SCALE, "resolution is kept at 50% or more")
	check(settings.change("render_scale", 7.0) and settings.render_scale == 1.0, "resolution is kept at 100% or less")

	var path := "user://graphics_test.cfg"
	settings.choose_preset("medium")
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
	fixed.choose_preset("low")
	var cap_before := Engine.max_fps
	fixed.apply(root, self)
	check(Engine.max_fps == 60 and is_equal_approx(root.scaling_3d_scale, 0.75) and not sun.shadow_enabled, "a fixed preset sets cap, resolution and shadows")
	fixed.choose_preset("high")
	fixed.apply(root, self)
	check(sun.shadow_enabled and root.msaa_3d == Viewport.MSAA_2X, "High turns shadows and MSAA 2x on")
	var auto := Settings.new()
	root.scaling_3d_scale = 1.0
	auto.apply(root, self)
	check(is_equal_approx(root.scaling_3d_scale, 1.0), "Auto leaves the values to the guard")
	Engine.max_fps = cap_before
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_DISABLED

	var appearance = load("res://scripts/appearance_service.gd").new()
	var changes := []
	var page = Page.new()
	page.setup(fixed, appearance, func(redraw): changes.append(redraw))
	root.add_child(page)
	await process_frame
	var pickers := page.find_children("*", "OptionButton", true, false)
	check(pickers.size() == 5, "a fixed preset shows presets, frame cap, world detail, shadows and anti-aliasing")
	pickers[0].item_selected.emit(Settings.PRESETS.find("low"))
	check(fixed.preset == "low" and changes == [true], "picking a preset changes it and asks for a redraw")
	pickers[3].item_selected.emit(0)
	check(fixed.shadows == 0 and changes.back() == false, "picking a shadow level changes it")
	pickers[2].item_selected.emit(0)
	check(fixed.world_detail == 0, "picking a world detail level changes it")
	var auto_page = Page.new()
	auto_page.setup(Settings.new(), appearance, func(_r): pass)
	root.add_child(auto_page)
	await process_frame
	check(auto_page.find_children("*", "OptionButton", true, false).size() == 1, "Auto shows only the preset list")
	verify_world_detail()
	print("Graphics settings: %d failures" % failures)
	quit(1 if failures > 0 else 0)


## World detail: each preset's level, checked values, saved and loaded, and the contract that
## tells listening world modules (engine metadata plus the "graphics_detail" group).
func verify_world_detail() -> void:
	var settings := Settings.new()
	check(settings.world_detail == Settings.DETAIL_FULL, "a new device draws the full world")
	for row in [["battery", 0], ["low", 1], ["medium", 2], ["high", 3], ["ultra", 3]]:
		settings.choose_preset(row[0])
		check(settings.world_detail == row[1], "%s draws world detail %d" % row)
	check(not settings.change("world_detail", 4) and not settings.change("world_detail", -1) and not settings.change("world_detail", "low"), "world detail outside Very low to High is refused")
	var path := "user://graphics_detail_test.cfg"
	settings.choose_preset("high")
	settings.change("world_detail", 1)
	settings.save_to(path)
	var loaded := Settings.new()
	check(loaded.load_from(path) and loaded.world_detail == 1 and not loaded.matches_preset(), "a custom world detail is saved and loads back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var listener := Listener.new()
	root.add_child(listener)
	WorldDetail.clear()
	check(WorldDetail.level() == 3 and listener.heard.back() == 3, "with no level set, listeners draw the full world")
	listener.heard.clear()
	WorldDetail.set_level(1)
	check(WorldDetail.level() == 1 and listener.heard == [1], "a new level reaches every listener")
	WorldDetail.set_level(1)
	check(listener.heard == [1], "the same level is not sent twice")
	WorldDetail.set_level(9)
	check(WorldDetail.level() == 3, "levels are kept within Very low to High")
	check(WorldDetail.for_tier("SAFETY_FLOOR") == 1 and WorldDetail.for_tier("ULTRA") == 3 and WorldDetail.for_tier("?") == 2, "Auto maps the guard's tiers to levels")
	WorldDetail.clear()
	check(not Engine.has_meta(WorldDetail.META) and listener.heard.back() == 3, "switching off puts the full world back")
	listener.queue_free()
