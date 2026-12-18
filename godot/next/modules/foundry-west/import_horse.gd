@tool
extends EditorScenePostImport

const Finish = preload("res://scripts/texture_detail.gd")

func _post_import(scene: Node) -> Object:
	for part in scene.find_children("*","MeshInstance3D",true,false):
		var mat := part.mesh.surface_get_material(0) as StandardMaterial3D
		var maps := {}
		for slot in Finish.SLOTS:
			var texture := mat.get(slot) as Texture2D
			if texture: maps[slot] = texture.resource_path
		mat.set_script(Finish)
		mat.set("binding",{"category":"animal","maps":maps})
	return scene
