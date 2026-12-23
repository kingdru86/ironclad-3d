extends RefCounted
## What every client part of `appearance` shares: finding the parent and joining it. The parent may
## be missing, and then the part does nothing.

var _looks
var _id := ""


func module_enable(manager) -> bool:
	_id = part_id()
	_looks = manager.modules.get("appearance", {}).get("provider") if manager != null else null
	if _looks != null:
		_looks.add_part(_id, self)
	return true


func module_disable(_manager) -> bool:
	if _looks != null:
		_looks.remove_part(_id)
	_looks = null
	return true


## The module's own id; each part gives its own.
func part_id() -> String:
	return ""
