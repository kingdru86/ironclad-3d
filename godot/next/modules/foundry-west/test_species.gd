extends SceneTree

const Pack = preload("res://modules/foundry-west/wildlife.gd")
const Beast = Pack.Beast
var failures := 0

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		printerr(message)

func triangles(actor: Node3D) -> int:
	var count := 0
	for part in actor.find_children("*","MeshInstance3D",true,false):
		var mesh: ArrayMesh = part.mesh
		count += mesh.surface_get_array_index_len(0)/3
	return count

func _initialize():
	call_deferred("run")

func run():
	var pack := Pack.new()
	root.add_child(pack)
	pack.populate(null)
	pack.set_physics_process(false)
	check(pack.habitats.size()==40,"habitat count")
	check(Pack.Catalog.FORMS.size()==6,"variation count")
	var total := 0
	var low := 100000
	var high := 0
	for kind in pack.habitats:
		var sizes := {}
		for i in 6:
			var actor := Beast.new()
			pack.add_child(actor)
			actor.setup(kind,pack.habitats[kind],null,i)
			var count := triangles(actor)
			low = mini(low,count)
			high = maxi(high,count)
			sizes[actor.rig.scale.y] = true
			var baseline := Beast.new()
			pack.add_child(baseline)
			baseline.setup(kind,actor.home,null,i,false)
			check(count-triangles(baseline)==2000,kind+" detail delta")
			baseline.free()
			var target := actor.home+Vector2.DOWN*2.0
			actor.advance(0.05,target)
			var first := actor.state
			for frame in 32:
				actor.advance(0.05,target)
			if actor.warning<0:
				check(first==Beast.State.FLEE and actor.point.distance_to(target)>2,kind+" flee")
			elif actor.warning>0:
				check(first==Beast.State.WARN and actor.state!=Beast.State.WARN,kind+" warning")
			else:
				check(first==Beast.State.HUNT,kind+" hunt")
			check(actor.position.is_finite() and actor.paws.size()==4,kind+" limbs")
			actor.free()
			total += 1
		check(sizes.size()==6,kind+" builds")
		pack.stream(pack.habitats[kind])
		check(pack.active.has(kind) and pack.active[kind].form_id==pack.forms[kind],kind+" streaming")
		pack.stream(Vector2.ZERO)
		check(pack.active.is_empty(),"unloading")
		await process_frame
	print("Wildlife: %d forms, %d–%d triangles, %d failures" % [total,low,high,failures])
	pack.free()
	quit(int(failures>0))
