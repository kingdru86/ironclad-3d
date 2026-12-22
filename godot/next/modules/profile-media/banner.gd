extends TextureRect
## A player's cover picture as a banner (the "profile.banner" slot): fills its rect, cropped not
## stretched. Empty (and see-through) when they have none or their privacy hides it.

var provider
var username := ""


func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	provider.changed.connect(_refresh)
	provider.request(username, "cover")
	_refresh()


func _refresh() -> void:
	texture = provider.texture(username, "cover")


func _exit_tree() -> void:
	if provider.changed.is_connected(_refresh):
		provider.changed.disconnect(_refresh)
