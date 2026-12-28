extends RefCounted
## Client side of the performance guard and the Graphics settings. When the module is on:
##   - the saved graphics choices (user://graphics.cfg) are applied;
##   - with the "Auto" preset a MobileFPSGuard node adjusts detail while playing; with any other
##     preset the fixed values are used instead and the guard stays paused;
##   - the Settings screen gets a Graphics section (UI slot "settings.graphics");
##   - an optional FPS counter is shown;
##   - the world detail level (grass, wildlife, birds, view distance) is shared through the
##     "graphics_detail" contract (world_detail.gd): the preset's level, or with Auto the guard's.
## Turning the module off puts back everything it changed.
## Without this module the game renders exactly as before.

const MobileFPSGuard = preload("res://modules/performance-guard/mobile_fps_guard.gd")
const GraphicsSettings = preload("res://modules/performance-guard/graphics_settings.gd")
const GraphicsPage = preload("res://modules/performance-guard/graphics_page.gd")
const BattleBenchmark = preload("res://modules/performance-guard/battle_benchmark.gd")
const WorldDetail = preload("res://modules/performance-guard/world_detail.gd")
const SETTINGS_PATH := "user://graphics.cfg"

var settings := GraphicsSettings.new()
var _guard: Node
var _counter: Label
var _counter_layer: CanvasLayer
var _elapsed := 0.0
var _app
## Viewport values from before the module changed them, for turning the module off.
var _original := {}


## Starts the module: loads the saved choices and offers the Graphics settings section.
func module_enable(manager) -> bool:
	settings.load_from(SETTINGS_PATH)
	return manager.register_ui("performance-guard", "settings.graphics", build_page)


## Stops the guard, hides the counter and restores the settings it changed.
func module_disable(_manager) -> bool:
	if _guard != null and is_instance_valid(_guard):
		# Off first, so the guard's last tier change cannot set a detail level again.
		if _guard.quality_tier_changed.is_connected(_on_tier):
			_guard.quality_tier_changed.disconnect(_on_tier)
		_guard.shutdown()
		_guard.queue_free()
	_guard = null
	_set_counter(false)
	WorldDetail.clear()
	if not _original.is_empty() and _app != null and is_instance_valid(_app):
		var viewport: Viewport = _app.get_viewport()
		Engine.max_fps = _original["max_fps"]
		viewport.scaling_3d_scale = _original["scale"]
		viewport.msaa_3d = _original["msaa"]
		viewport.screen_space_aa = _original["aa"]
	_original = {}
	return true


## Called every frame by the app: starts the guard once, applies the saved choices once
## and refreshes the FPS counter twice a second.
func app_tick(delta: float, app) -> void:
	_app = app
	if _guard == null or not is_instance_valid(_guard):
		var viewport: Viewport = app.get_viewport()
		_original = {"max_fps": Engine.max_fps, "scale": viewport.scaling_3d_scale, "msaa": viewport.msaa_3d, "aa": viewport.screen_space_aa}
		_guard = MobileFPSGuard.new()
		_guard.name = "MobileFPSGuard"
		_guard.quality_tier_changed.connect(_on_tier)
		app.add_child(_guard)
		_apply()
	_elapsed += delta
	if _elapsed >= 0.5:
		_elapsed = 0.0
		if _counter != null and is_instance_valid(_counter):
			_counter.text = "%d FPS" % Engine.get_frames_per_second()


## The Graphics section for the Settings screen.
func build_page(context: Dictionary):
	var page = GraphicsPage.new()
	page.on_battle_test = _start_battle_test
	page.setup(settings, context["appearance"], _changed.bind(context))
	return page


## Saves and applies a change. `redraw` is true when a preset changed, so the page shows
## the new values; the caller redraws the Settings screen by asking for it again.
func _changed(redraw: bool, context: Dictionary) -> void:
	settings.save_to(SETTINGS_PATH)
	_apply()
	if redraw and context.has("navigation"):
		context["navigation"]["SETTINGS"].call_deferred()


## Runs the battle test over the current screen; the player's choices are restored afterwards.
func _start_battle_test() -> void:
	if _app == null or _guard == null:
		return
	var test := BattleBenchmark.new()
	test.name = "BattleBenchmark"
	_app.add_child(test)
	test.start(settings, _apply)


## Hands control to the guard (Auto) or to the fixed values (other presets).
func _apply() -> void:
	if _app == null or _guard == null:
		return
	if settings.is_auto():
		_guard.resume()
		WorldDetail.set_level(WorldDetail.for_tier(_guard.current_tier))
	else:
		_guard.pause()
		settings.apply(_app.get_viewport(), _app.get_tree())
		WorldDetail.set_level(settings.world_detail)
	_set_counter(settings.show_fps)


## With Auto, the world's detail follows the guard's quality tier.
func _on_tier(tier: String, _threshold: float) -> void:
	if settings.is_auto() and _app != null and is_instance_valid(_app):
		WorldDetail.set_level(WorldDetail.for_tier(tier))


func _set_counter(visible: bool) -> void:
	if not visible:
		if _counter_layer != null and is_instance_valid(_counter_layer):
			_counter_layer.queue_free()
		_counter_layer = null
		_counter = null
		return
	if _counter_layer != null and is_instance_valid(_counter_layer):
		return
	_counter_layer = CanvasLayer.new()
	_counter_layer.layer = 90
	_counter = Label.new()
	_counter.position = Vector2(8, 8)
	_counter.add_theme_font_size_override("font_size", 14)
	_counter_layer.add_child(_counter)
	_app.add_child(_counter_layer)
