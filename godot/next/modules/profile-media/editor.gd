extends VBoxContainer

## Lets the signed-in player choose, change and remove their cover and portrait.

var provider

var _status: Label
var _dialog: FileDialog
var _kind := "avatar"


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var heading := Label.new()
	heading.text = "Pictures"
	add_child(heading)
	var preview = provider.build_view({
		"account": {"username": provider.viewer},
		"transport": provider.transport,
		"media_username": provider.viewer,
	})
	add_child(preview)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	add_child(buttons)
	_add_button(buttons, "CHOOSE PORTRAIT", _choose.bind("avatar"))
	_add_button(buttons, "CHOOSE COVER", _choose.bind("cover"))
	var removers := HBoxContainer.new()
	removers.add_theme_constant_override("separation", 8)
	add_child(removers)
	_add_button(removers, "REMOVE PORTRAIT", provider.remove.bind("avatar"))
	_add_button(removers, "REMOVE COVER", provider.remove.bind("cover"))
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	provider.changed.connect(_refresh)
	_refresh()


func _add_button(parent: Control, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 40
	button.pressed.connect(callback)
	parent.add_child(button)


## The file picker is only made when a CHOOSE button is pressed: on Android a picker with
## filesystem access reads the device's storage as soon as it exists, which must not happen
## just because the profile page was opened.
func _choose(kind: String) -> void:
	_kind = kind
	if _dialog == null or not is_instance_valid(_dialog):
		_dialog = FileDialog.new()
		_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_dialog.use_native_dialog = true
		_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg ; Images"])
		_dialog.file_selected.connect(_on_file_selected)
		add_child(_dialog)
	_dialog.popup_centered_ratio(0.8)


func _on_file_selected(path: String) -> void:
	provider.upload_file(path, _kind)


func _refresh() -> void:
	_status.text = provider.message


func _exit_tree() -> void:
	if provider.changed.is_connected(_refresh):
		provider.changed.disconnect(_refresh)
