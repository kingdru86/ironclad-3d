@tool
extends EditorScenePostImport

const Detail = preload("res://modules/beast-kings/detail.gd")

# Explicitly preserve vertex paint on all imported surfaces, including non-emissive hide.
func _post_import(scene: Node) -> Object:
	for part in scene.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var mat = part.mesh.surface_get_material(i)
			if mat is StandardMaterial3D:
				mat.vertex_color_use_as_albedo = true
				if i==0:
					Detail.apply_hide(mat,get_source_file().get_file().get_basename().get_slice("_L",0))
	return scene
