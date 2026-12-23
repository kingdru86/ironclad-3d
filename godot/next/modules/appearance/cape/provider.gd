extends "res://modules/appearance/part.gd"
## Capes: a mesh of its own on nine extra bones (three chains of three, Cape_L_1 to Cape_R_3) that
## swing as the player moves. The model is res://modules/appearance/cape/models/cape01.glb and so on,
## by the item's model number; with no file there is no cape. Each file brings its own cape bones,
## which are added to the body's skeleton the first time a cape is worn.

const STYLES := ["cape01", "cape02", "cape03"]
const MODEL := "res://modules/appearance/cape/models/%s.glb"
const CHAINS := ["L", "C", "R"]
const LINKS := 3
const TRIM := Color("fec639")
const RARITY_TRIM := [null, "a3eb91", "66b6ff", "ff5358", "da7cff"]
## Model path + rarity -> ArrayMesh with its colours put right, and path -> the file's skin and bones.
var _meshes := {}
var _files := {}


func part_id() -> String:
	return "appearance-cape"


func attach(model: Node3D, look: Dictionary) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var worn: Variant = look.get("cape")
	var path := model_for(int(worn[0])) if worn is Array and worn.size() == 2 else ""
	var cape: MeshInstance3D = skeleton.get_node_or_null("Cape")
	if path.is_empty() or _file(path).is_empty() or not _add_bones(skeleton, _file(path)["bones"]):
		for part: String in ["Cape", "CapeSway"]:
			if skeleton.has_node(part):
				skeleton.get_node(part).free()
		return
	if cape == null:
		cape = MeshInstance3D.new()
		cape.name = "Cape"
		cape.set_meta("look_part", true)
		skeleton.add_child(cape)
		cape.skeleton = NodePath("..")
		skeleton.add_child(_sway(skeleton))
	cape.skin = _file(path)["skin"]
	cape.mesh = _mesh(path, int(worn[1]))


static func model_for(style: int) -> String:
	for name: String in [STYLES[clampi(style, 0, STYLES.size() - 1)], STYLES[0]]:
		if ResourceLoader.exists(MODEL % name):
			return MODEL % name
	return ""


## The cape file, read once: its mesh, skin and cape bones [{"name", "parent", "rest"}].
func _file(path: String) -> Dictionary:
	if _files.has(path):
		return _files[path]
	_files[path] = {}
	var scene: Node = load(path).instantiate()
	for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if not mesh.get_parent() is Skeleton3D or mesh.skin == null or mesh.mesh.get_surface_count() != 1:
			continue
		var rig: Skeleton3D = mesh.get_parent()
		var bones: Array = []
		for chain: String in CHAINS:
			for link in range(1, LINKS + 1):
				var bone := rig.find_bone("Cape_%s_%d" % [chain, link])
				if bone >= 0 and rig.get_bone_parent(bone) >= 0:
					bones.append({"name": rig.get_bone_name(bone), "parent": rig.get_bone_name(rig.get_bone_parent(bone)), "rest": rig.get_bone_rest(bone)})
		if bones.size() == CHAINS.size() * LINKS:
			_files[path] = {"mesh": mesh.mesh, "skin": _by_name(mesh.skin, rig), "bones": bones}
			break
	scene.free()
	return _files[path]


## The skin with every bind named, so it fits a skeleton whose bones are numbered differently.
static func _by_name(from: Skin, rig: Skeleton3D) -> Skin:
	var skin := Skin.new()
	for bind in from.get_bind_count():
		var name := str(from.get_bind_name(bind))
		skin.add_named_bind(name if not name.is_empty() else rig.get_bone_name(from.get_bind_bone(bind)), from.get_bind_pose(bind))
	return skin


static func _add_bones(skeleton: Skeleton3D, bones: Array) -> bool:
	for bone: Dictionary in bones:
		if skeleton.find_bone(bone["name"]) >= 0:
			continue
		var parent := skeleton.find_bone(bone["parent"])
		if parent < 0:
			return false
		var added := skeleton.add_bone(bone["name"])
		skeleton.set_bone_parent(added, parent)
		skeleton.set_bone_rest(added, bone["rest"])
		skeleton.set_bone_pose(added, bone["rest"])
	return true


## The engine's own spring bones: they swing after every animation step and cost very little.
static func _sway(skeleton: Skeleton3D) -> SpringBoneSimulator3D:
	var sway := SpringBoneSimulator3D.new()
	sway.name = "CapeSway"
	sway.setting_count = CHAINS.size()
	for i in CHAINS.size():
		sway.set_root_bone_name(i, "Cape_%s_1" % CHAINS[i])
		sway.set_end_bone_name(i, "Cape_%s_%d" % [CHAINS[i], LINKS])
		sway.set_extend_end_bone(i, true)
		sway.set_end_bone_length(i, 0.25)
		sway.set_stiffness(i, 0.7)
		sway.set_drag(i, 0.45)
		sway.set_gravity(i, 1.2)
		sway.set_radius(i, 0.03)
	# The legs push the cape out instead of passing through it.
	for bone: String in ["RThigh", "LThigh", "RShin", "LShin"]:
		if skeleton.find_bone(bone) < 0:
			continue
		var leg := SpringBoneCollisionCapsule3D.new()
		leg.name = "Leg" + bone
		leg.bone_name = bone
		leg.radius = 0.11
		leg.height = 0.5
		leg.position_offset = Vector3(0, -0.2, 0)
		sway.add_child(leg)
	return sway


func _mesh(path: String, rarity: int) -> ArrayMesh:
	rarity = clampi(rarity, 0, RARITY_TRIM.size() - 1)
	var key := "%s:%d" % [path, rarity]
	if not _meshes.has(key):
		var arrays: Array = _file(path)["mesh"].surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		for i in colors.size():
			colors[i] = colors[i].linear_to_srgb()
			var off: Color = colors[i] - TRIM
			if RARITY_TRIM[rarity] != null and absf(off.r) + absf(off.g) + absf(off.b) < 0.08:
				colors[i] = Color(RARITY_TRIM[rarity])
		arrays[Mesh.ARRAY_COLOR] = colors if not colors.is_empty() else null
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _looks.wardrobe.material())
		_meshes[key] = mesh
	return _meshes[key]
