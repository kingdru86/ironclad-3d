extends RefCounted
## A fresh material and pose on each visual, sharing one tile across the pack.
const TINT := ["a6ae98","96785f","8e9980","c2ac94","b6b6a4","936c63","738477","796858"]
const DAMAGE := {
	"undead_walker":["Visor","LHand","LElbow","LMantle","","RGuard","LAnkle","LArm"],
	"infected_RustHound":["EyeR","HindLPaw","ForeRLower","Tail4","","EarL","HindRWrist","EarR"],
	"carrion":["EyeR","LegLWrist","ArmRLower","Mane1","","EarL","LegRWrist","Tail3"]
}
static var tile: Texture2D

static func dress(model: Node3D, kind: String, look: int):
	if not DAMAGE.has(kind): return
	if not tile:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.069
		var image := noise.get_seamless_image(256,256)
		image.generate_mipmaps()
		tile = ImageTexture.create_from_image(image)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://modules/combat/decay.gdshader")
	mat.set_shader_parameter("morph",1 if kind=="carrion" else (2 if kind=="infected_RustHound" else 0))
	mat.set_shader_parameter("grain",tile)
	mat.set_shader_parameter("style",float(look))
	mat.set_shader_parameter("tint",Color(TINT[look]))
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count(): part.set_surface_override_material(i,mat)
	for rig in model.find_children("*","Skeleton3D",true,false):
		var bone: int = rig.find_bone(DAMAGE[kind][look])
		if bone>=0:
			# Collapse the distal chain locally. Leave attack reach and root unchanged.
			rig.set_bone_pose_scale(bone,Vector3.ONE*0.035)
	return mat
