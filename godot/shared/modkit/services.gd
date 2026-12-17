extends RefCounted
## Service registry: modules publish named capabilities, others look them up.
##
## Lookups never fail loudly. get_service() returns null when the provider is
## missing or disabled, so callers must handle absence (graceful degradation).
## Every service is owned by a module id, and all of a module's services
## disappear together when it is disabled or removed.

var _services: Dictionary = {}


## Registers `service` under `name`. A name can have only one provider.
func register(owner: String, name: String, service: Object) -> bool:
	if owner.is_empty() or not _valid_name(name) or service == null or _services.has(name):
		return false
	_services[name] = {"owner": owner, "service": service}
	return true


func get_service(name: String) -> Object:
	var entry: Dictionary = _services.get(name, {})
	if entry.is_empty():
		return null
	var service: Object = entry["service"]
	if not is_instance_valid(service):
		_services.erase(name)
		return null
	return service


func has_service(name: String) -> bool:
	return get_service(name) != null


func owner_of(name: String) -> String:
	return str(_services.get(name, {}).get("owner", ""))


func unregister_owner(owner: String) -> int:
	var removed: int = 0
	for name in _services.keys():
		if _services[name]["owner"] == owner:
			_services.erase(name)
			removed += 1
	return removed


func names() -> Array:
	var result: Array = _services.keys()
	result.sort()
	return result


func _valid_name(name: String) -> bool:
	return not name.is_empty() and name.length() <= 64 and name.to_lower() == name and not name.contains(" ")
