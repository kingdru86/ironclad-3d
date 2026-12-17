extends Control

## A player's cover picture with their portrait on top. Shows nothing when they have set
## neither, or when their privacy setting hides them from the viewer.

var provider
var username := ""

var _cover: TextureRect
var _avatar: TextureRect


func _ready() -> void:
	custom_minimum_size = Vector2(0, 150)
	_cover = TextureRect.new()
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)
	_avatar = TextureRect.new()
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_avatar.custom_minimum_size = Vector2(96, 96)
	_avatar.position = Vector2(14, 44)
	_avatar.size = Vector2(96, 96)
	add_child(_avatar)
	provider.changed.connect(_refresh)
	provider.request(username, "cover")
	provider.request(username, "avatar")
	_refresh()


func _refresh() -> void:
	_cover.texture = provider.texture(username, "cover")
	_avatar.texture = provider.texture(username, "avatar")
	visible = _cover.texture != null or _avatar.texture != null


func _exit_tree() -> void:
	if provider.changed.is_connected(_refresh):
		provider.changed.disconnect(_refresh)
