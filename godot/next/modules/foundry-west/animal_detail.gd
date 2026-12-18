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
	# The components scale differently. Estimate without allocating vertex
	# arrays, then spend leftover triangles on the next whole contour.
	static func cost(cmd: Array, d: float) -> int:
		match cmd[0].get_method():
			&"_part":
				var steps := maxi(3,roundi(cmd[4]*d))
				return 4*(steps-1)*(steps-1)
			&"_link":
				var caps := int(not is_zero_approx(cmd[3]))+int(not is_zero_approx(cmd[4]))
				return caps*maxi(4,roundi(cmd[6]*d))
			&"loft":
				var rings: int = (cmd[3].size()-1)*maxi(1,roundi(cmd[6]*d))
				return 2*maxi(5,roundi(cmd[5]*d))*(rings-1)
			&"ear":
				return 2*maxi(5,roundi(16*d))*(maxi(3,roundi(10*d))-1)
			&"strand":
				return 2*clampi(roundi(4*d),1,6)-1
			&"_feather":
				var sections := clampi(roundi(5*d),1,5)
				return 21 if sections==5 else 4*sections-2
			_: return 1 # Fixed triangles.

	func run(commands: Array, density: float, target: int):
		var high := 8.0
		var remaining := 0
		if target>0:
			density = 0.0
			for iteration in 14:
				var mid := (density+high)*0.5
				var total := 0
				for recipe in commands:
					for cmd in recipe: total += cost(cmd,mid)
				if total>target: high = mid
				else:
					density = mid
					remaining = target-total
		for recipe in commands:
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface.set_meta("density",density)
			if target>0: surface.set_meta("close_up",true)
			for command in recipe:
				if target>0:
					var extra := cost(command,high)-cost(command,density)
					var use_high := extra>0 and extra<=remaining
					surface.set_meta("density",high if use_high else density)
					if use_high: remaining-=extra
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
		task = WorkerThreadPool.add_task(job.run.bind(recipes,density,target if tier==0 else 0))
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
