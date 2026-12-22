extends RefCounted
## A part of `appearance` that only adds something to pick (skin tone, hair colour): the key, the
## allowed values and the default all come from the part's own manifest config.

var _looks
var _key := ""


func module_start(context: Dictionary) -> Variant:
	_looks = context["services"].get_service("appearance.core")
	if _looks == null:
		return "the appearance module is not running"
	var config: Dictionary = context["config"]
	_key = str(config.get("key", ""))
	return true if _looks.add_choice(_key, config.get("values", []), str(config.get("default", ""))) else "this choice cannot be added"


func module_stop(_context: Dictionary) -> void:
	if _looks != null:
		_looks.remove_choice(_key)
	_looks = null
