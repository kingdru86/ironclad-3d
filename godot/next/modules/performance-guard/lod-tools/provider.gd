extends RefCounted
## Lets other parts give meshes built in code lower-detail versions (levels of detail), through
## the hub's `build_lods(instance)`. Without this part those meshes keep their single full-detail
## version. See lod_builder.gd.

const LodBuilder = preload("res://modules/performance-guard/lod-tools/lod_builder.gd")
const ID := "performance-lod-tools"


func module_enable(_manager) -> bool:
	var hub := _hub()
	if hub != null:
		hub.register(ID, self)
	return true


func module_disable(_manager) -> bool:
	var hub := _hub()
	if hub != null:
		hub.unregister(ID)
	return true


func performance_build_lods(instance: MeshInstance3D) -> bool:
	return instance != null and LodBuilder.apply_to(instance)


func _hub() -> Object:
	return Engine.get_meta("performance_hub") if Engine.has_meta("performance_hub") else null
