extends RefCounted
## Client provider for __MODULE_ID__.


func module_start(context: Dictionary) -> Variant:
	context["events"].subscribe(context["id"], "app.*", _on_event)
	return true


func module_stop(_context: Dictionary) -> void:
	pass


func _on_event(_topic: String, _payload: Dictionary) -> void:
	pass
