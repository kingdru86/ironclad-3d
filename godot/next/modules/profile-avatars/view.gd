extends TextureRect
## A player's chosen avatar picture, kept up to date when the choice changes.
var provider
var username:=""
func _ready():
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	provider.changed.connect(_refresh)
	_refresh()
func _refresh(): texture=provider.texture(username)
func _exit_tree():
	if provider.changed.is_connected(_refresh): provider.changed.disconnect(_refresh)
