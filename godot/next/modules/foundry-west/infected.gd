extends Node3D
## Visual-only. The combat server owns target selection, movement, hits and rewards.
const Beast = preload("res://modules/foundry-west/beast.gd")
const Stock = preload("res://modules/foundry-west/pasture.gd")
const Birds = preload("res://modules/foundry-west/birds.gd")
const Decay = preload("res://modules/foundry-west/infected.gdshader")
var wild: Beast
var stock: Stock
var bird: MeshInstance3D
var hz := 0.0
var elapsed := 0.0
var attack := 0.0
var step_phase := 0.0
var stock_body: ShaderMaterial
var imported_materials: Array[ShaderMaterial] = []
var material := ShaderMaterial.new()

static func supports(kind: String) -> bool:
	if Beast.Catalog.SPECIES.has(kind) or (Stock.STOCK.has(kind.to_lower()) and kind==kind.capitalize()):
		return true
	for spec in Birds.TYPES:
		if spec[0]==kind: return true
	return false

const TINT := ["afbcaa","957963","889881","c4a992","b6b7a6","92695f","738477","76685b"]
const HORSE_DAMAGE := ["EyeR","HindLHoof","ForeRFetlock","Tail4","","EarL","HindRCannon","EarR"]
var look: int

func _init(kind: String,id: int,grain: Texture2D,appearance := -1):
	look = id%8 if appearance<0 else clampi(appearance,0,7)
	material.shader = Decay
	material.set_shader_parameter("style",float(look))
	material.set_shader_parameter("tint",Color(TINT[look]))
	material.set_shader_parameter("grain",grain)
	name = "Infected"+kind
	if Beast.Catalog.SPECIES.has(kind):
		wild = Beast.new()
		add_child(wild)
		wild.setup(kind,Vector2.ZERO,grain,id%6)
		wild.rotation.y = -PI/2
		match look:
			0:
				wild.eyes[0].hide()
				_cap(wild.head,wild.eyes[0].position,0.047)
			1:
				wild.paws[2].hide()
				_cap(wild.shins[2],wild.paws[2].position,0.068)
			2:
				wild.shins[1].hide()
				_cap(wild.legs[1],wild.shins[1].position,0.11)
			3: wild.guard_hairs.hide()
			5: wild.ears[1].hide()
			6: wild.tail.scale *= 0.23
			7: wild.ears[0].hide()
		set_meta("bar_height",maxf(1.25,wild.rig.scale.y*2.55))
	elif Stock.STOCK.has(kind.to_lower()):
		var key := kind.to_lower()
		stock = Stock.new()
		add_child(stock)
		stock.set_process(false)
		stock.coat.shader = preload("res://modules/foundry-west/coat.gdshader")
		var spec: Array = Stock.STOCK[key].duplicate()
		spec[0] = 0
		spec[1] = 0
		spec[2] = -PI/2
		stock._animal(key,spec,true,look)
		if stock.motion:
			var rig: Skeleton3D = stock.find_children("*","Skeleton3D",true,false)[0]
			var bone := rig.find_bone(HORSE_DAMAGE[look])
			if bone>=0: rig.set_bone_pose_scale(bone,Vector3.ONE*0.035)
			preload("res://scripts/gait_filter.gd").apply(stock.motion,
				{"Spine":0.4,"Withers":0.35,"Pelvis":0.42,"Neck0":0.2,"Neck1":0.2,
				"Neck2":0.2,"Neck3":0.2,"Neck4":0.2,"ForeRKnee":0.4,"HindRHock":0.44},
				{"Skull":Vector3(0.19,0,0.13)},0.17)
			for clip in ["Idle","Walk","Gallop"]:
				stock.motion.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			stock.motion.play("Idle")
		set_meta("bar_height",maxf(1.25,float(spec[4])*2.8))
	else:
		for index in Birds.TYPES.size():
			if Birds.TYPES[index][0]!=kind: continue
			bird = Birds.model(index,id%10,true,true,look)
			if look in [1,2,6,7]:
				bird.get_child(look%2).scale.x *= 0.46 if look in [2,7] else 0.73
			bird.rotation.y = PI
			hz = Birds.TYPES[index][5]
			bird.get_child(2).hide()
			add_child(bird)
			material.set_shader_parameter("chest_height",-1.0)
			material.set_shader_parameter("frequency",1.0/float(bird.get_meta("length")))
			set_meta("bar_height",2.15)
			break
	for part in find_children("*","MeshInstance3D",true,false):
		if part.has_meta("wound"):
			var raw := StandardMaterial3D.new()
			raw.albedo_color = Color("421515")
			raw.roughness = 0.42
			part.mesh.material = raw
		elif stock and stock.motion:
			for i in part.mesh.get_surface_count():
				var source = part.get_active_material(i)
				var hide := material.duplicate()
				hide.set_shader_parameter("imported",true)
				if source is StandardMaterial3D:
					hide.set_shader_parameter("hide_map",source.albedo_texture)
				imported_materials.append(hide)
				part.set_surface_override_material(i,hide)
		elif wild and part==wild.thorax:
			part.material_override = material.duplicate()
			part.material_override.set_shader_parameter("chest_height",0.75)
		elif wild and part.get_parent() in wild.eyes:
			part.material_override = material.duplicate()
			part.material_override.set_shader_parameter("eye",true)
		else:
			part.material_override = material
	if stock and not stock.motion:
		stock_body = material.duplicate()
		stock_body.set_shader_parameter("chest_height",1.16)
		stock.get_child(0).get_child(0).material_override = stock_body
	drive(0,0)

func _cap(parent: Node3D, at: Vector3, radius: float):
	var cap := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 5
	mesh.radius = radius
	mesh.height = radius*1.6
	cap.mesh = mesh
	cap.position = at
	parent.add_child(cap)
	# Assigned after the general hide pass.
	cap.set_meta("wound",true)

func strike():
	attack = 0.42

func drive(dt: float, speed: float):
	elapsed += dt
	attack = maxf(attack-dt,0)
	var lunge := sin(PI*attack/0.42)
	step_phase = fposmod(step_phase+speed*dt*0.65,1.0)
	var twitch := smoothstep(0.95,0.995,cos(elapsed*3.7))
	var drag := smoothstep(0.25,0.43,step_phase)-smoothstep(0.62,0.73,step_phase)
	rotation.z = 0.045+0.09*twitch
	if wild:
		wild.phase += dt
		wild.state = Beast.State.STRIKE if attack>0 else Beast.State.HUNT
		wild.timer = attack
		wild.pose(dt,speed*dt/wild.rig.scale.x,speed,true)
		wild.head.rotation.z = -0.24-0.14*twitch-0.2*lunge
		wild.head.rotation.x = -0.16
		wild.tail.rotation = Vector3(0,0.14,-0.12)
		for ear in wild.ears: ear.rotation.z = 0.22
		wild.jaw.rotation.z -= 0.17
	elif bird:
		bird.position = Vector3(0,1.37+0.045*twitch-0.53*lunge,0.37*lunge)
		material.set_shader_parameter("effort",Vector3(0.23*sin(TAU*elapsed*hz),0,0))
		bird.rotation.x = 0.28*lunge
		for i in 2:
			# Uneven, shallow wing strokes with a locked right wing.
			var stroke := smoothstep(-0.42,0.42,sin(TAU*elapsed*hz))-0.5
			bird.get_child(i).rotation.z = 0.22+0.25*stroke if i else -0.28-0.86*stroke
	elif stock.motion:
		var clip := "Gallop" if speed>2.5 else ("Walk" if speed>0.18 else "Idle")
		if stock.motion.current_animation!=clip: stock.motion.play(clip,0.14)
		for hide in imported_materials:
			hide.set_shader_parameter("effort",Vector3(0.09*twitch,0.21*drag,-0.21*drag))
		stock.mount.rotation.x = 0.14*lunge
	else:
		var swing := TAU*(step_phase-0.085*sin(TAU*step_phase))
		stock_body.set_shader_parameter("effort",Vector3(0.09*twitch,0.22*drag,-0.22*drag))
		stock_body.set_shader_parameter("shuffle",Vector2(0.22*sin(swing),cos(swing))*minf(1,speed))
		stock.necks[0].rotation.z = -0.39-0.52*lunge+0.09*twitch
		stock.necks[0].rotation.x = 0.17
		stock.rotation.x = 0.055*drag*minf(1,speed)
		stock.position = Vector3(0,0.024*drag*minf(1,speed),0.22*lunge)
