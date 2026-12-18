extends RefCounted
## Gives a dense mesh several lower-detail versions (levels of detail) at run time, so a model
## can keep its full triangle count up close and the engine can switch to simpler versions as it
## gets small on screen or when the performance guard raises the LOD threshold.
##
## Meshes imported through the editor already get LODs from the import settings; this is for
## meshes built in code or loaded without them. Surfaces that are not triangle lists, and
## meshes with blend shapes, are copied unchanged.

## Triangles in the whole mesh (every triangle-list surface, using indices when present).
static func triangle_count(mesh: Mesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var indices = arrays[Mesh.ARRAY_INDEX]
		if indices != null and indices.size() > 0:
			total += indices.size() / 3
		elif arrays[Mesh.ARRAY_VERTEX] != null:
			total += arrays[Mesh.ARRAY_VERTEX].size() / 3
	return total


## A copy of `mesh` with LODs generated for every triangle-list surface. Returns the importer
## object (call get_mesh() on it for the ArrayMesh); null when the mesh cannot be processed.
static func build(mesh: Mesh) -> ImporterMesh:
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	if mesh is ArrayMesh and mesh.get_blend_shape_count() > 0:
		return null
	var importer := ImporterMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		if arrays.is_empty():
			return null
		importer.add_surface(mesh.surface_get_primitive_type(surface), arrays, [], {}, mesh.surface_get_material(surface))
	importer.generate_lods(25.0, 60.0, [])
	return importer


## Number of LOD levels generated for one surface of an importer built by `build`.
static func lod_count(importer: ImporterMesh, surface: int) -> int:
	return importer.get_surface_lod_count(surface)


## Replaces a MeshInstance3D's mesh with a copy that has LODs. Returns false (and changes
## nothing) when the mesh cannot be processed.
static func apply_to(instance: MeshInstance3D) -> bool:
	var importer := build(instance.mesh)
	if importer == null:
		return false
	instance.mesh = importer.get_mesh()
	return true
