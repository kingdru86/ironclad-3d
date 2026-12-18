extends RefCounted
## The fixed presets (Battery saver, Low, Medium, High, Ultra) and the controls for each value:
## frame cap, 3D resolution, shadows and anti-aliasing. Under a fixed preset these values are
## applied to the game; under Auto they are left to the frame guard.
## Turning this part off puts back the frame cap, resolution and anti-aliasing it changed.

const GraphicsSettings = preload("res://modules/performance-guard/graphics_settings.gd")
const Presets = preload("res://modules/performance-guard/graphics-presets/presets.gd")
const ID := "performance-graphics-presets"

## Viewport values from before this part first changed them.
var _original := {}
var _viewport: Viewport


func module_enable(_manager) -> bool:
	var hub := _hub()
	if hub != null:
		hub.register(ID, self)
	return true


func module_disable(_manager) -> bool:
	var hub := _hub()
	if hub != null:
		hub.unregister(ID)
	if not _original.is_empty() and _viewport != null and is_instance_valid(_viewport):
		Engine.max_fps = _original["max_fps"]
		_viewport.scaling_3d_scale = _original["scale"]
		_viewport.msaa_3d = _original["msaa"]
		_viewport.screen_space_aa = _original["aa"]
	_original = {}
	_viewport = null
	return true


func performance_presets() -> Array:
	return Presets.TABLE.keys()


func performance_preset_chosen(settings, id: String) -> void:
	Presets.fill(settings, id)


## Applies a fixed preset's values, remembering the viewport's own values the first time.
func performance_apply(settings, app) -> void:
	if settings.is_auto():
		return
	var viewport: Viewport = app.get_viewport()
	if _original.is_empty():
		_viewport = viewport
		_original = {"max_fps": Engine.max_fps, "scale": viewport.scaling_3d_scale, "msaa": viewport.msaa_3d, "aa": viewport.screen_space_aa}
	Presets.apply(settings, viewport, app.get_tree())


## The preset list, then (under a fixed preset) the frame cap, resolution, shadows and anti-aliasing.
func performance_page_controls(page) -> void:
	var settings = page.settings
	var current: String = "Custom" if not Presets.matches(settings) else GraphicsSettings.PRESET_LABELS[settings.preset]
	page.add_title("Current: " + current, 12)
	var ids: Array = page.hub.available_presets()
	var presets := OptionButton.new()
	for id in ids:
		presets.add_item(GraphicsSettings.PRESET_LABELS[id])
		if id == settings.preset:
			presets.select(presets.item_count - 1)
	presets.item_selected.connect(func(index): page.pick(ids[index]))
	page.add_child(presets)
	if settings.is_auto():
		return
	var caps := OptionButton.new()
	for fps in GraphicsSettings.FPS_CHOICES:
		caps.add_item("No frame cap" if fps == 0 else "%d FPS" % fps)
		if fps == settings.max_fps:
			caps.select(caps.item_count - 1)
	caps.item_selected.connect(func(index): page.update("max_fps", GraphicsSettings.FPS_CHOICES[index]))
	page.add_child(caps)
	var scale_label: Label = page.add_title("Resolution: %d%%" % roundi(settings.render_scale * 100.0), 12)
	var scale := HSlider.new()
	scale.min_value = GraphicsSettings.MIN_SCALE
	scale.max_value = 1.0
	scale.step = 0.05
	scale.value = settings.render_scale
	scale.value_changed.connect(func(value): scale_label.text = "Resolution: %d%%" % roundi(value * 100.0))
	scale.drag_ended.connect(func(changed): if changed: page.update("render_scale", scale.value))
	page.add_child(scale)
	page.add_choice("Shadows", GraphicsSettings.SHADOW_LABELS, settings.shadows, "shadows")
	page.add_choice("Anti-aliasing", GraphicsSettings.AA_LABELS, settings.anti_aliasing, "anti_aliasing")


func _hub() -> Object:
	return Engine.get_meta("performance_hub") if Engine.has_meta("performance_hub") else null
