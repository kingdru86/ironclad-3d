extends RefCounted
## A game version's rules as a part of `versions`: on start it hands VERSION and its config
## (xp_rate, drop_rate, days, label) to the parent; on stop it takes them back, after which that
## version's characters play by Eternal's rules until it returns. Extended by each version's part.

var _versions
var _version := ""


func module_start(context: Dictionary) -> Variant:
	_versions = context["services"].get_service("game.versions")
	if _versions == null:
		return "the versions module is not running"
	_version = get_version()
	if not _versions.add_version(_version, context.get("config", {})):
		return "this version cannot be added"
	return true


func module_stop(_context: Dictionary) -> void:
	if _versions != null:
		_versions.remove_version(_version)


## The version this part adds; each part's script returns its own.
func get_version() -> String:
	return ""
