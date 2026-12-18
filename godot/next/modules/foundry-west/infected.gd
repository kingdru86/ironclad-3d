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
var material := ShaderMaterial.new()

static func supports(kind: String) -> bool:
	if Beast.Catalog.SPECIES.has(kind) or (Stock.STOCK.has(kind.to_lower()) and kind==kind.capitalize()):
		return true
	for spec in Birds.TYPES:
		if spec[0]==kind: return true
	return false

func _init(kind: String,id: int,grain: Texture2D):
	material.shader = Decay
	material.set_shader_parameter("grain",grain)
	name = "Infected"+kind
	if Beast.Catalog.SPECIES.has(kind):
		wild = Beast.new()
		add_child(wild)
		wild.setup(kind,Vector2.ZERO,grain,id%6)
		wild.rotation.y = -PI/2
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
		stock._animal(key,spec,true)
		set_meta("bar_height",maxf(1.25,float(spec[4])*2.8))
	else:
		for index in Birds.TYPES.size():
			if Birds.TYPES[index][0]!=kind: continue
			bird = Birds.model(index,id%10,true,true)
			bird.rotation.y = PI
			hz = Birds.TYPES[index][5]
			bird.get_child(2).hide()
			add_child(bird)
			material.set_shader_parameter("frequency",1.0/float(bird.get_meta("length")))
			set_meta("bar_height",2.15)
			break
	for part in find_children("*","MeshInstance3D",true,false):
		if stock and stock.motion:
			for i in part.mesh.get_surface_count():
				var source = part.get_active_material(i)
				var hide := material.duplicate()
				hide.set_shader_parameter("imported",true)
				if source is StandardMaterial3D:
					hide.set_shader_parameter("hide_map",source.albedo_texture)
				part.set_surface_override_material(i,hide)
		elif wild and part.get_parent() in wild.eyes:
			part.material_override = material.duplicate()
			part.material_override.set_shader_parameter("eye",true)
		else:
			part.material_override = material
	drive(0,0)

func strike():
	attack = 0.42

func drive(dt: float, speed: float):
	elapsed += dt
	attack = maxf(attack-dt,0)
	var lunge := sin(PI*attack/0.42)
	var twitch := pow(maxf(0,cos(elapsed*3.7)),12)
	rotation.z = 0.045+0.09*twitch
	if wild:
		wild.phase += dt
		wild.state = Beast.State.STRIKE if attack>0 else Beast.State.HUNT
		wild.timer = attack
		wild.pose(dt,speed*dt/wild.rig.scale.x,speed)
		wild.head.rotation.z -= 0.18+0.13*twitch
		wild.jaw.rotation.z -= 0.17
	elif bird:
		bird.position = Vector3(0,1.37+0.14*sin(elapsed*4.0)-0.53*lunge,0.37*lunge)
		bird.rotation.x = 0.28*lunge
		for i in 2:
			bird.get_child(i).rotation.z = (1 if i else -1)*0.7*sin(TAU*elapsed*hz)
	elif stock.motion:
		var clip := "Gallop" if speed>2.5 else ("Walk" if speed>0.18 else "Idle")
		if stock.motion.current_animation!=clip: stock.motion.play(clip,0.14)
		stock.mount.rotation.x = 0.14*lunge
	else:
		stock.necks[0].rotation.z = -0.32-0.52*lunge+0.16*twitch
		stock.position = Vector3(0,0.055*absf(sin(elapsed*9))*minf(1,speed),0.22*lunge)
