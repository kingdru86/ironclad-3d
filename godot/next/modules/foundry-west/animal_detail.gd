extends Node
## Build only CPU arrays on workers. Mesh resources and nodes stay on the main thread.
const Policy = preload("res://scripts/mesh_detail.gd")
static var built_frame := -1
var anchor: Node3D
var profile: String
var level := -1
var elapsed := 0.0
var parts: Array = []
var bounds := AABB()
var cache := {}
var baseline := 0
var recipes := []
var pending := -1
var task := -1
var job: GeometryJob

class GeometryJob extends RefCounted:
	var arrays := []
	func run(commands: Array, density: float):
		for recipe in commands:
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface.set_meta("density",density)
			for command in recipe:
				var args: Array = command.duplicate()
				var build: Callable = args[0]
				args[0] = surface
				build.callv(args)
			surface.index()
			arrays.append(surface.commit_to_arrays())

func attach(actor: Node3D, size_m: float, category: String):
	anchor = actor
	profile = Policy.profile(size_m,category)
	parts = actor.find_children("*","MeshInstance3D",true,false)
	if actor is MeshInstance3D: parts.push_front(actor)
	for part in parts:
		recipes.append(part.get_meta("recipe"))
		part.remove_meta("recipe")
		var transform := Transform3D.IDENTITY
		var node: Node3D = part
		while node!=actor:
			transform = node.transform*transform
			node = node.get_parent()
		var box: AABB = transform*part.mesh.get_aabb()
		bounds = box if baseline==0 else bounds.merge(box)
		var mesh: ArrayMesh = part.mesh
		baseline += maxi(mesh.surface_get_array_index_len(0),mesh.surface_get_array_len(0))/3
	name = "AnimalDetail"
	parts.back().add_child(self)
	elapsed = (get_instance_id()%13)*0.012

func _process(delta: float):
	if task>=0 and WorkerThreadPool.is_task_completed(task):
		finish_build()
		elapsed = 0.18
	elapsed += delta
	if elapsed<0.18 or not anchor.is_visible_in_tree(): return
	var cam := get_viewport().get_camera_3d()
	if not cam: return
	var pixels := Policy.coverage(cam,anchor.global_transform,bounds)
	var next := Policy.tier(pixels,maxi(level,0),Policy.minimum(),profile)
	if next!=level:
		if not cache.has(next) and task<0:
			if built_frame==Engine.get_process_frames(): return
			built_frame = Engine.get_process_frames()
		select(next)
	elapsed = 0

func select(tier: int):
	if tier==level: return
	if not cache.has(tier):
		if task>=0: return
		var target := int(Policy.settings.triangles[profile][tier])
		var density := clampf(sqrt(float(target)/baseline),0.24,3.5)
		job = GeometryJob.new()
		pending = tier
		task = WorkerThreadPool.add_task(job.run.bind(recipes,density))
		return
	for i in parts.size(): parts[i].mesh = cache[tier][i]
	level = tier

func finish_build():
	WorkerThreadPool.wait_for_task_completion(task)
	var meshes := []
	for arrays in job.arrays:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		meshes.append(mesh)
	cache[pending] = meshes
	task = -1
	job = null

func _exit_tree():
	if task>=0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1
		job = null
