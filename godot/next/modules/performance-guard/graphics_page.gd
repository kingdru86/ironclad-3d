extends VBoxContainer
## The Graphics section of the Settings screen: a preset list, a frame cap, a resolution
## slider, shadow and anti-aliasing choices and an FPS counter switch. Every control changes the
## settings object it is given and calls `on_changed`; this page draws and reports, it applies nothing itself.

const GraphicsSettings = preload("res://modules/performance-guard/graphics_settings.gd")

var settings
var on_changed: Callable
## Called when the player asks for the battle test; empty when it is not offered.
var on_battle_test: Callable
var appearance


## Builds the controls for `settings`. `on_changed` is called after each change.
func setup(graphics_settings, theme_appearance, changed: Callable) -> void:
	settings = graphics_settings
	appearance = theme_appearance
	on_changed = changed
	add_theme_constant_override("separation", 6)
	_title("Graphics")
	var preset_label: String = "Custom" if not settings.matches_preset() else GraphicsSettings.PRESET_LABELS[settings.preset]
	_title("Current: " + preset_label, 12)
	var presets := OptionButton.new()
	for id in GraphicsSettings.PRESETS:
		presets.add_item(GraphicsSettings.PRESET_LABELS[id])
		if id == settings.preset:
			presets.select(presets.item_count - 1)
	presets.item_selected.connect(func(index): _pick(GraphicsSettings.PRESETS[index]))
	add_child(presets)
	if settings.is_auto():
		_title("Auto adjusts detail while you play to keep the game smooth.", 12)
		_switch("Show FPS", "show_fps", settings.show_fps)
		_add_battle_test()
		return
	var caps := OptionButton.new()
	for fps in GraphicsSettings.FPS_CHOICES:
		caps.add_item("No frame cap" if fps == 0 else "%d FPS" % fps)
		if fps == settings.max_fps:
			caps.select(caps.item_count - 1)
	caps.item_selected.connect(func(index): _update("max_fps", GraphicsSettings.FPS_CHOICES[index]))
	add_child(caps)
	var scale_label := _title("Resolution: %d%%" % roundi(settings.render_scale * 100.0), 12)
	var scale := HSlider.new()
	scale.min_value = GraphicsSettings.MIN_SCALE
	scale.max_value = 1.0
	scale.step = 0.05
	scale.value = settings.render_scale
	scale.value_changed.connect(func(value): scale_label.text = "Resolution: %d%%" % roundi(value * 100.0))
	scale.drag_ended.connect(func(changed): if changed: _update("render_scale", scale.value))
	add_child(scale)
	_choice("World detail", GraphicsSettings.DETAIL_LABELS, settings.world_detail, "world_detail")
	_choice("Shadows", GraphicsSettings.SHADOW_LABELS, settings.shadows, "shadows")
	_choice("Anti-aliasing", GraphicsSettings.AA_LABELS, settings.anti_aliasing, "anti_aliasing")
	_switch("Show FPS", "show_fps", settings.show_fps)
	_add_battle_test()


## A button that starts the battle test (about a minute) when the module offers it.
func _add_battle_test() -> void:
	if not on_battle_test.is_valid():
		return
	var start := Button.new()
	start.text = "RUN BATTLE TEST (about 1 minute)"
	start.pressed.connect(func(): on_battle_test.call())
	add_child(start)


func _pick(id: String) -> void:
	settings.choose_preset(id)
	on_changed.call(true)


func _update(key: String, value) -> void:
	settings.change(key, value)
	on_changed.call(false)


func _title(text: String, size := 16) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", appearance.token("text"))
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(item)
	return item


func _choice(caption: String, labels: Array, current: int, key: String) -> void:
	var picker := OptionButton.new()
	for index in labels.size():
		picker.add_item("%s: %s" % [caption, labels[index]])
	picker.select(current)
	picker.item_selected.connect(func(index): _update(key, index))
	add_child(picker)


func _switch(caption: String, key: String, current: bool) -> void:
	var box := CheckBox.new()
	box.text = caption
	box.button_pressed = current
	box.toggled.connect(func(value): _update(key, value))
	add_child(box)
