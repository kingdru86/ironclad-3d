extends Node3D
## Local habitat loops run separately from the travelling flocks.
const Birds = preload("res://modules/foundry-west/birds.gd")
const Land = preload("res://modules/foundry-west/landscape.gd")
const SWIMMERS := [5,8,9]
const POSTS := {0:-32,1:-28,2:-20,3:-16,6:-30,7:-18}
var elapsed := 0.0
var anchors: Array[Vector3] = []

func populate(terrain: Land, grain: Texture2D):
	for id in Birds.TYPES.size():
		var anchor := Vector3(-287-id*27,0,5.12)
		if POSTS.has(id):
			anchor = Vector3(POSTS[id],1.36,50)
		elif id in SWIMMERS or id==10:
			anchor = Vector3(Land.POND.x,Land.LEVEL,Land.POND.y)
			if id==10:
				# Locate shallow water on the actual triangulated bed.
				while terrain._ground_y(anchor.x,anchor.z)<Land.LEVEL-0.2 and anchor.z<Land.POND.y+20:
					anchor.z+=0.05
				anchor.y=terrain._ground_y(anchor.x,anchor.z)
		anchors.append(anchor)
		var bird := Birds.model(id,4,true)
		var plumage := ShaderMaterial.new()
		plumage.shader = preload("res://modules/foundry-west/plumage.gdshader")
		plumage.set_shader_parameter("grain",grain)
		plumage.set_shader_parameter("body_length",bird.get_meta("length"))
		bird.material_override = plumage
		for part in bird.get_children(): part.material_override = plumage
		bird.name = Birds.TYPES[id][0]
		add_child(bird)
		animate(bird,id,0.0)


func _process(delta):
	elapsed+=delta
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	for id in anchors.size():
		var bird := get_child(id) as MeshInstance3D
		bird.visible = camera.global_position.distance_squared_to(anchors[id])<8100
		if bird.visible: animate(bird,id,elapsed+fmod(id*3.7,13.0))

func animate(bird: MeshInstance3D,id: int,time: float):
	# Sixteen seconds resting, then a continuous circuit back to the same spot.
	var phase := fposmod(time,28.0)
	var air := maxf(0.0,(phase-16.0)/12.0)
	var lift := sin(PI*air)
	var open := smoothstep(0.0,0.11,lift)
	var p := anchors[id]
	var length: float = bird.get_meta("length")
	var water := id in SWIMMERS
	var behavior := "perching" if POSTS.has(id) else "foraging"
	var yaw := 0.0
	if water:
		behavior = "swimming"
		var lane := SWIMMERS.find(id)
		var radius := 3.0+lane*2.9+3.0*lift
		var angle := time*TAU/56.0+lane*2.1+TAU*air
		p += Vector3(cos(angle)*radius,0.057*length+0.018*sin(time*3.1+id),-sin(angle)*radius)
		yaw = angle
	else:
		var reach := 3.2 if POSTS.has(id) or id==10 else 6.2
		p.y += length*(0.47 if id==10 else 0.22)
		p.x += reach*sin(TAU*air)
		p.z -= reach*(1.0-cos(TAU*air))
		yaw = TAU*air-PI/2
		if id==10:
			behavior = "wading"
			p.x += 0.45*sin(phase*TAU/16.0)*(1.0-open)
		elif not POSTS.has(id):
			var step := sin(phase*PI*0.5)
			p.x += step*0.45*(1.0-open)
			p.y += absf(sin(time*8.0))*0.035*(1.0-open)
		yaw += (1.0-open)*0.38*sin(time*1.8)
	if air>0.0:
		behavior = "takeoff" if air<0.19 else ("landing" if air>0.81 else "flight")
	p.y += lift*(7.0 if POSTS.has(id) else 9.0)
	bird.position = p
	var dip := maxf(0.0,sin(time*2.35))*maxf(0.0,sin(time*0.97))
	bird.rotation = Vector3(-dip*0.58*(1.0-open),yaw,0.19*lift)
	bird.set_meta("behavior",behavior)
	var beat := float(Birds.TYPES[id][5])*TAU*time
	var flap := (0.16+0.73*sin(beat)*maxf(1.0-lift,smoothstep(-0.4,0.25,sin(time*1.7))))*open
	for i in 2:
		var wing := bird.get_child(i) as MeshInstance3D
		var side := i*2-1
		wing.rotation = Vector3(0,-side*1.39*(1.0-open),side*flap)
		wing.scale = Vector3(lerpf(0.27,1.0,open),1.0,lerpf(0.12,1.0,open))
		wing.position.x = side*length*0.11*(1.0-open)
	bird.get_child(2).visible = not water and lift<0.28
