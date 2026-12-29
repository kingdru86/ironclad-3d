extends RefCounted
## Builds what a character looks like as one mesh: the body without the parts its gear covers, plus
## the gear, recoloured. One mesh is one draw call however much is worn, which keeps crowds cheap on
## phones. Finished meshes are shared by everyone who looks the same.
##
## A recipe is {"body": "male", "swaps": {from Color: to Color}, "hide": [region...],
##              "pieces": [{"path": gear model, "swaps": {...}}]}.
## Body regions are the armour slot ids, decided by which bone moves each triangle most, plus "hair".
## The upper arm is shared: its top (under the shoulder pad) is "shoulders" and the rest "arms", so
## shoulders worn alone still leave the arm under them.

const REGION_BONES := {
	"head": ["Neck", "Head", "Jaw", "Visor"],
	"chassis": ["Spine", "Chest", "UpperChest", "Pack"],
	"shoulders": ["RClavicle", "LClavicle", "RMantle", "LMantle"],
	"upper_arm": ["RArm", "LArm", "RArmRoll", "LArmRoll"],
	"arms": ["RElbow", "LElbow", "RForearm", "LForearm", "RGuard", "LGuard"],
	"legs": ["Pelvis", "RThigh", "LThigh", "RThighRoll", "LThighRoll", "RKnee", "LKnee", "RShin", "LShin", "RSkirt", "LSkirt", "RPouch", "LPouch"],
	"drive": ["RAnkle", "LAnkle", "RFoot", "LFoot", "RToe", "LToe"],
}
## The flat colours the bodies are painted in, which parts replace.
const SKIN := Color("b9784c")
const HAIR := Color("1e2b58")
const KEEP_MESHES := 48
const SAME_COLOR := 0.03
## How far up the upper arm (0 at the elbow end, 1 at the shoulder) the shoulder pad begins to cover.
## plate01: the pad reaches down to 43% of the bare arm and the arm piece up to 83%, so 60% is
## covered by each piece with room to spare.
const SHOULDER_CAP := 0.6

## Model path -> {"arrays", "skin", "names": bone name per skin bind, "regions": region per triangle}.
var _sources := {}
## Recipe text -> ArrayMesh, oldest first.
var _finished := {}
var _paint: ShaderMaterial


## The finished mesh for a recipe on the body model at `path`, or null when that model is unusable.
func mesh_for(path: String, recipe: Dictionary) -> ArrayMesh:
	var key := path + var_to_str(recipe)
	if _finished.has(key):
		return _finished[key]
	var body := source(path)
	if body.is_empty():
		return null
	var out := _start(body, recipe.get("hide", []))
	_recolor(out[Mesh.ARRAY_COLOR], 0, recipe.get("swaps", {}))
	for piece: Dictionary in recipe.get("pieces", []):
		_append(out, body, source(str(piece["path"])), piece.get("swaps", {}))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	mesh.surface_set_material(0, material())
	if _finished.size() >= KEEP_MESHES:
		_finished.erase(_finished.keys()[0])
	_finished[key] = mesh
	return mesh


func skin_of(path: String) -> Skin:
	return source(path).get("skin")


func forget() -> void:
	_sources.clear()
	_finished.clear()


## A model file's mesh, read once: {} when it is missing or is not a skinned, painted mesh.
func source(path: String) -> Dictionary:
	if _sources.has(path):
		return _sources[path]
	_sources[path] = {}
	if not ResourceLoader.exists(path):
		return {}
	var scene: Node = load(path).instantiate()
	for found: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := found.mesh
		if mesh == null or found.skin == null or mesh.get_surface_count() != 1:
			continue
		var arrays := mesh.surface_get_arrays(0)
		var corners: int = arrays[Mesh.ARRAY_VERTEX].size()
		# Four bones to a corner; anything else could not be joined with the rest.
		if arrays[Mesh.ARRAY_COLOR] == null or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_BONES].size() != corners * 4:
			push_warning("Appearance cannot use %s" % path)
			continue
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in colors.size():
			colors[i] = colors[i].linear_to_srgb()
		arrays[Mesh.ARRAY_COLOR] = colors
		var names: Array = []
		for bind in found.skin.get_bind_count():
			names.append(_bind_name(found, bind))
		_sources[path] = {"arrays": arrays, "skin": found.skin, "names": names, "regions": _regions(arrays, names)}
		break
	scene.free()
	return _sources[path]


static func _bind_name(mesh: MeshInstance3D, bind: int) -> String:
	var name := str(mesh.skin.get_bind_name(bind))
	if name.is_empty() and mesh.get_parent() is Skeleton3D:
		name = mesh.get_parent().get_bone_name(mesh.skin.get_bind_bone(bind))
	return name


## Which region each triangle belongs to.
static func _regions(arrays: Array, names: Array) -> PackedStringArray:
	var region_of_bind: Array = names.map(func(bone): return _region(bone))
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var regions := PackedStringArray()
	for at in range(0, index.size(), 3):
		var pull := {}
		var hair := true
		for corner in 3:
			var v := index[at + corner]
			hair = hair and _same(colors[v], HAIR)
			for w in 4:
				var region: String = region_of_bind[bones[v * 4 + w]]
				pull[region] = pull.get(region, 0.0) + weights[v * 4 + w]
		var best := ""
		for region: String in pull:
			if best.is_empty() or pull[region] > pull[best]:
				best = region
		regions.append("hair" if hair and best == "head" else best)
	return _split_upper_arm(regions, arrays)


## Gives the upper arm's top to "shoulders" and the rest to "arms", by height along it.
static func _split_upper_arm(regions: PackedStringArray, arrays: Array) -> PackedStringArray:
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var heights := PackedFloat32Array()
	var low := INF
	var high := -INF
	for triangle in regions.size():
		var y := 0.0
		for corner in 3:
			y += corners[index[triangle * 3 + corner]].y / 3.0
		heights.append(y)
		if regions[triangle] == "upper_arm":
			low = minf(low, y)
			high = maxf(high, y)
	var cut := low + (high - low) * SHOULDER_CAP
	for triangle in regions.size():
		if regions[triangle] == "upper_arm":
			regions[triangle] = "shoulders" if heights[triangle] >= cut else "arms"
	return regions


static func _region(bone: String) -> String:
	for region: String in REGION_BONES:
		if REGION_BONES[region].has(bone):
			return region
	return "hands"  # the hands and fingers are every bone not named above


## A copy of the body's arrays with the hidden regions' triangles left out.
static func _start(body: Dictionary, hide: Array) -> Array:
	var from: Array = body["arrays"]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		out[kind] = from[kind].duplicate()
	# Keep the highlight mask independent of the chosen hair color.
	var mask := PackedVector2Array()
	mask.resize(out[Mesh.ARRAY_VERTEX].size())
	out[Mesh.ARRAY_TEX_UV2] = mask
	var index: PackedInt32Array = from[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var regions: PackedStringArray = body["regions"]
	for triangle in regions.size():
		if regions[triangle] == "hair":
			for corner in 3:
				out[Mesh.ARRAY_TEX_UV2][index[triangle * 3 + corner]] = Vector2.RIGHT
		if not hide.has(regions[triangle]):
			kept.append_array(index.slice(triangle * 3, triangle * 3 + 3))
	out[Mesh.ARRAY_INDEX] = kept
	return out


## Adds a gear piece, pointing its bones at the body's by name (their numbers differ between files).
static func _append(out: Array, body: Dictionary, piece: Dictionary, swaps: Dictionary) -> void:
	if piece.is_empty():
		return
	var renumber := PackedInt32Array()
	for bone: String in piece["names"]:
		renumber.append(maxi(body["names"].find(bone), 0))
	var from: Array = piece["arrays"]
	var first: int = out[Mesh.ARRAY_VERTEX].size()
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_WEIGHTS]:
		out[kind].append_array(from[kind])
	out[Mesh.ARRAY_TEX_UV2].resize(out[Mesh.ARRAY_VERTEX].size())
	_recolor(out[Mesh.ARRAY_COLOR], first, swaps)
	for bone: int in from[Mesh.ARRAY_BONES]:
		out[Mesh.ARRAY_BONES].append(renumber[bone])
	for corner: int in from[Mesh.ARRAY_INDEX]:
		out[Mesh.ARRAY_INDEX].append(corner + first)


static func _recolor(colors: PackedColorArray, first: int, swaps: Dictionary) -> void:
	for i in range(first, colors.size()) if not swaps.is_empty() else []:
		for from: Color in swaps:
			if _same(colors[i], from):
				colors[i] = swaps[from]
				break


static func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < SAME_COLOR and absf(a.g - b.g) < SAME_COLOR and absf(a.b - b.b) < SAME_COLOR


## The one material every dressed character shares.
func material() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = preload("res://modules/appearance/ember.gdshader")
	return _paint
