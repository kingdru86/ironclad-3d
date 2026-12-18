extends RefCounted
## Client side of the performance guard: the parent every performance part plugs into.
##
## The parent owns, and does on its own:
##   - the saved graphics choices (user://graphics.cfg), loaded at start and saved on each change;
##   - the device profile ("LOW", "MID" or "ULTRA", see device_profile.gd), read once at start;
##   - the optional FPS counter;
##   - the Graphics section of the Settings screen (UI slot "settings.graphics"): its title and the
##     Show FPS switch, with room for the parts' controls.
## With no parts the game renders exactly as before; only the FPS counter can be switched on.
##
## Parts (sub-modules) list "performance-guard" as a dependency. When enabled each calls
## `register(id, part)` on the hub it finds with `hub()`, and `unregister(id)` when disabled. The
## parent calls these optional methods on the parts, and a part without one is skipped:
##   performance_apply(settings, app)           apply the current choices to the running game
##   performance_presets() -> Array             preset ids this part can run
##   performance_preset_chosen(settings, id)    a preset was chosen; fill in its values
##   performance_page_controls(page)            add controls to the Graphics section
##   performance_page_actions(page)             add buttons below the controls
##   performance_build_lods(instance) -> bool   give a MeshInstance3D lower-detail versions
## Parts never call each other; they reach shared work through the hub.
##
## The hub is published as Engine metadata "performance_hub" while this module is enabled.

const GraphicsSettings = preload("res://modules/performance-guard/graphics_settings.gd")
const GraphicsPage = preload("res://modules/performance-guard/graphics_page.gd")
const DeviceProfile = preload("res://modules/performance-guard/device_profile.gd")
const META_KEY := "performance_hub"
const SETTINGS_PATH := "user://graphics.cfg"
## The optional methods a part may have (see the list at the top of this file).
const HOOKS: Array[String] = [
	"performance_apply", "performance_presets", "performance_preset_chosen",
	"performance_page_controls", "performance_page_actions", "performance_build_lods",
]

var settings := GraphicsSettings.new()
## "LOW", "MID" or "ULTRA"; read when the module starts.
var device_profile := "MID"
## The app, known from the first tick; null before that.
var app: Node
## Where the choices are saved. Tests point it elsewhere.
var settings_path := SETTINGS_PATH
## Registered parts as {id: object}, in the order they registered.
var parts := {}
## For each hook, the parts that have it. Rebuilt only when a part comes or goes.
var _hooks := {}
var _counter: Label
var _counter_layer: CanvasLayer
var _elapsed := 0.0


## The enabled hub, or null when the performance-guard module is off or not installed.
static func hub() -> Object:
	return Engine.get_meta(META_KEY) if Engine.has_meta(META_KEY) else null


## Starts the module: loads the saved choices, reads the device and offers the Graphics section.
func module_enable(manager) -> bool:
	settings.load_from(settings_path)
	device_profile = DeviceProfile.detect()
	_rebuild_hooks()
	Engine.set_meta(META_KEY, self)
	if manager == null:
		return true
	return manager.register_ui("performance-guard", "settings.graphics", build_page)


## Stops the module and hides the counter. The parts have already undone their own changes.
func module_disable(_manager) -> bool:
	if Engine.has_meta(META_KEY) and Engine.get_meta(META_KEY) == self:
		Engine.remove_meta(META_KEY)
	_set_counter(false)
	parts.clear()
	_rebuild_hooks()
	app = null
	return true


## A part joins. The current choices are applied again so it takes effect at once.
func register(id: String, part: Object) -> void:
	parts[id] = part
	_rebuild_hooks()
	apply()


## A part leaves. The current choices are applied again without it.
func unregister(id: String) -> void:
	if parts.erase(id):
		_rebuild_hooks()
		apply()


## Called every frame by the app: applies the saved choices once and refreshes the counter
## twice a second.
func app_tick(delta: float, running_app) -> void:
	if app == null:
		app = running_app
		apply()
	_elapsed += delta
	if _elapsed >= 0.5:
		_elapsed = 0.0
		if _counter != null and is_instance_valid(_counter):
			_counter.text = "%d FPS" % Engine.get_frames_per_second()


## Applies the current choices: each part does its share, then the counter is shown or hidden.
func apply() -> void:
	if app == null or not is_instance_valid(app):
		return
	for part in _hooks["performance_apply"]:
		part.performance_apply(settings, app)
	_set_counter(settings.show_fps)


## Preset ids the running parts can use, in the standard order.
func available_presets() -> Array[String]:
	var offered := {}
	for part in _hooks["performance_presets"]:
		for id in part.performance_presets():
			offered[id] = true
	var ids: Array[String] = []
	for id in GraphicsSettings.PRESETS:
		if offered.has(id):
			ids.append(id)
	return ids


## Chooses a preset and lets the parts fill in its values. False for an unknown id or one no
## running part can use.
func choose_preset(id: String) -> bool:
	if id not in available_presets():
		return false
	settings.preset = id
	for part in _hooks["performance_preset_chosen"]:
		part.performance_preset_chosen(settings, id)
	return true


## Gives a mesh lower-detail versions when a part can. False (and the mesh unchanged) otherwise.
func build_lods(instance: MeshInstance3D) -> bool:
	for part in _hooks["performance_build_lods"]:
		if part.performance_build_lods(instance):
			return true
	return false


## Saves the choices and applies them.
func save_and_apply() -> void:
	settings.save_to(settings_path)
	apply()


## The Graphics section for the Settings screen.
func build_page(context: Dictionary):
	var page := GraphicsPage.new()
	page.setup(self, context["appearance"], _changed.bind(context))
	for part in _hooks["performance_page_controls"]:
		part.performance_page_controls(page)
	page.add_switch("Show FPS", "show_fps", settings.show_fps)
	for part in _hooks["performance_page_actions"]:
		part.performance_page_actions(page)
	return page


## Saves and applies a change. `redraw` is true when a preset changed, so the page shows the
## new values; the Settings screen is redrawn by asking for it again.
func _changed(redraw: bool, context: Dictionary) -> void:
	save_and_apply()
	if redraw and context.has("navigation"):
		context["navigation"]["SETTINGS"].call_deferred()


func _rebuild_hooks() -> void:
	_hooks = {}
	for hook in HOOKS:
		var having: Array[Object] = []
		for part in parts.values():
			if part != null and part.has_method(hook):
				having.append(part)
		_hooks[hook] = having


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
	app.add_child(_counter_layer)
