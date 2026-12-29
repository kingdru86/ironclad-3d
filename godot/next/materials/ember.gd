extends RefCounted
## Shared rendering resource. No optional module dependencies.
const SURFACE := preload("res://materials/ember_surface.gdshader")

static func surface(color: Color, texture: Texture2D = null, vertex_paint := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("vertex_paint", vertex_paint)
	if texture != null:
		mat.set_shader_parameter("paint", texture)
		mat.set_shader_parameter("textured", true)
	return mat


static func solid(color: Color, emission := 0.0, roughness := 0.85) -> ShaderMaterial:
	var mat := surface(color)
	mat.set_shader_parameter("rough", roughness)
	if emission > 0.0:
		mat.set_shader_parameter("glow", color * emission)
	return mat


## Cache on the source resource so unload also releases the converted material.
static func imported(node: Node3D) -> Node3D:
	var holders := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		holders.append(node)
	for holder: MeshInstance3D in holders:
		if holder.mesh == null or holder.material_override != null:
			continue
		for i in holder.mesh.get_surface_count():
			var source := holder.get_active_material(i) as StandardMaterial3D
			if source == null or source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or source.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue
			var painted := bool(holder.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) if holder.mesh is ArrayMesh else source.vertex_color_use_as_albedo
			var key := &"_ember_painted" if painted else &"_ember_plain"
			if not source.has_meta(key):
				var mat := surface(source.albedo_color, source.albedo_texture, painted)
				mat.set_shader_parameter("linear_paint", true)
				mat.set_shader_parameter("rough", source.roughness)
				mat.set_shader_parameter("metal", source.metallic)
				if source.emission_enabled:
					mat.set_shader_parameter("glow", source.emission * source.emission_energy_multiplier)
				if source.normal_enabled and source.normal_texture:
					mat.set_shader_parameter("relief", source.normal_texture)
					mat.set_shader_parameter("depth", source.normal_scale)
				if source.roughness_texture and source.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
					mat.set_shader_parameter("orm", source.roughness_texture)
					mat.set_shader_parameter("packed_map", true)
				source.set_meta(key, mat)
			holder.set_surface_override_material(i, source.get_meta(key))
	return node
