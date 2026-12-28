class_name PluginRegistry
extends RefCounted
## Registers plugins by id with their version and capabilities, refusing duplicates.

const CORE_API_VERSION := 1
var plugins: Dictionary = {}

func register_plugin(id: String, version: String, capabilities: Array, provider: Object) -> bool:
	if id.is_empty() or plugins.has(id):
		return false
	plugins[id] = {"version": version, "capabilities": capabilities, "provider": provider}
	return true

func has_capability(capability: String) -> bool:
	for entry in plugins.values():
		if capability in entry.capabilities:
			return true
	return false

func get_provider(capability: String) -> Object:
	for entry in plugins.values():
		if capability in entry.capabilities:
			return entry.provider
	return null
