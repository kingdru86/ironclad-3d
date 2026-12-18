extends Node
## A single live skeleton drives every tier. Swap only the geometry.
const ROOT := "res://modules/beast-kings/"
const Finish = preload("res://scripts/texture_detail.gd")
const Policy = preload("res://scripts/mesh_detail.gd")
var part: MeshInstance3D
var bounds: AABB
var level := 0
var minimum := 0
var base: String
var pending := -1
var desired := 0
var cache := {}
var elapsed := 0.0
var hide_material: StandardMaterial3D

static func path_for(model: String, tier: int) -> String:
	return ROOT+model+("" if tier==0 else "_L%d"%tier)+".glb"

func setup(model: String, visual: MeshInstance3D, initial: int, limit: int):
	base = model
	part = visual
	level = initial
	minimum = limit
	desired = initial
	bounds = part.mesh.get_aabb()
	cache[level] = part.mesh
	hide_material = part.mesh.surface_get_material(0)
	# Older cached imports can be reviewed while the editor reimports.
	if hide_material.get_script()!=Finish:
		hide_material = hide_material.duplicate()
		apply_hide(hide_material,model)
	part.set_surface_override_material(0,hide_material)

# Use the same tactile finish in editor imports and at runtime.
static func apply_hide(mat: StandardMaterial3D, model: String):
	var tile := "pelt"
	if model=="Roc": tile = "plume"
	if model in ["WorldSerpent","ElderKomodo"]: tile = "scale"
	mat.vertex_color_use_as_albedo = true
	mat.set_script(Finish)
	mat.set("binding",{"category":"king","maps":{
		"albedo_texture":ROOT+tile+"_tone.png",
		"normal_texture":ROOT+tile+"_normal.png",
		"roughness_texture":ROOT+tile+"_rough.png"
	}})
	mat.normal_enabled = true
	mat.normal_scale = 1.12 if tile=="scale" else 0.74
	mat.metallic_specular = 0.17 if tile=="scale" else 0.21
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

func tier_for_pixels(pixels: float) -> int:
	return Policy.tier(pixels,level,minimum,"king")

func _process(delta: float):
	elapsed += delta
	if elapsed<0.15: return
	elapsed = 0.0
	var camera := get_viewport().get_camera_3d()
	if camera==null: return
	var pixels := Policy.coverage(camera,part.global_transform,bounds)
	request_tier(tier_for_pixels(pixels))

func request_tier(tier: int):
	desired = clampi(tier,minimum,4)
	if pending>=0:
		var path := path_for(base,pending)
		var status := ResourceLoader.load_threaded_get_status(path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(path) as PackedScene
			var temp := scene.instantiate()
			var donor: MeshInstance3D = temp.find_children("*","MeshInstance3D",true,false)[0]
			cache[pending] = donor.mesh
			temp.free()
		pending = -1
	if desired==level: return
	if cache.has(desired):
		part.mesh = cache[desired]
		part.set_surface_override_material(0,hide_material)
		level = desired
	elif ResourceLoader.load_threaded_request(path_for(base,desired),"PackedScene")==OK:
		pending = desired

func _exit_tree():
	if pending>=0:
		ResourceLoader.load_threaded_get(path_for(base,pending))
		pending = -1
