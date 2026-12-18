extends VBoxContainer
## The Graphics section of the Settings screen. The parent puts the title here and the Show FPS
## switch; the parts add their own controls with the helpers below. Every control changes the
## settings and calls `on_changed`; this page draws and reports, it applies nothing itself.

var hub: Object
var settings
var appearance
## Called with `redraw` (true when a preset changed) after every change.
var on_changed: Callable


## Starts the section for `performance_hub`. `changed` is called after each change.
func setup(performance_hub: Object, theme_appearance, changed: Callable) -> void:
	hub = performance_hub
	settings = performance_hub.settings
	appearance = theme_appearance
	on_changed = changed
	add_theme_constant_override("separation", 6)
	add_title("Graphics")


## Chooses a preset through the hub and asks for a redraw.
func pick(id: String) -> void:
	if hub.choose_preset(id):
		on_changed.call(true)


## Changes one value and reports it.
func update(key: String, value: Variant) -> void:
	if settings.change(key, value):
		on_changed.call(false)


## A line of text in the theme's colour.
func add_title(text: String, size := 16) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", appearance.token("text"))
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(item)
	return item


## A list of labelled choices for an integer setting.
func add_choice(caption: String, labels: Array, current: int, key: String) -> OptionButton:
	var picker := OptionButton.new()
	for index in labels.size():
		picker.add_item("%s: %s" % [caption, labels[index]])
	picker.select(current)
	picker.item_selected.connect(func(index): update(key, index))
	add_child(picker)
	return picker


## An on/off switch for a true/false setting.
func add_switch(caption: String, key: String, current: bool) -> CheckBox:
	var box := CheckBox.new()
	box.text = caption
	box.button_pressed = current
	box.toggled.connect(func(value): update(key, value))
	add_child(box)
	return box
