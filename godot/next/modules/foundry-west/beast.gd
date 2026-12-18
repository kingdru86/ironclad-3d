extends Node3D

const Kit = preload("res://modules/foundry-west/animal_mesh.gd")
enum State { ROAM, WARN, HUNT, STRIKE, RECOVER, RETURN }
var state := State.ROAM
var home: Vector2
var point: Vector2
var warning: float
var trigger: float
var speed: float
var timer := 0.0
var phase := 0.0
var stride := 0.0
var rig := Node3D.new()
var legs: Array[Node3D] = []
var head := Node3D.new()
var coat := ShaderMaterial.new()

func setup(kind: String, data: Array, grain: Texture2D):
	home = data[0]
	point = home
	position = Vector3(home.x,0,home.y)
	warning = data[1]
	trigger = data[2]
	speed = data[3]
	phase = absf(home.y)
	add_child(rig)
	rig.scale = Vector3.ONE * float(data[4])
	coat.shader = preload("res://modules/foundry-west/coat.gdshader")
	coat.set_shader_parameter("grain",grain)
	_model(kind,Color(data[5]))

func advance(dt: float, target: Vector2):
	var distance := point.distance_to(target)
	visible = distance < 80
	if not visible and state == State.ROAM:
		return
	timer -= dt
	phase += dt
	var goal := point
	var pace := 0.0
	# Keep each encounter within its open lane, off the road and out of town.
	var within := absf(target.x-home.x)<10 and absf(target.y-home.y)<29
	if state != State.ROAM and (not within or distance>trigger+9):
		state = State.RETURN
	match state:
		State.ROAM:
			if within and distance <= maxf(warning,trigger):
				state = State.WARN if warning>0 else State.HUNT
				timer = 1.2
			else:
				goal = home + Vector2(2*sin(phase*0.3),5*cos(phase*0.2))
				pace = 1.1
		State.WARN:
			if distance > warning:
				state = State.RETURN
			elif timer <= 0 and distance <= trigger:
				state = State.HUNT
		State.HUNT:
			if distance < 1.42*rig.scale.x+0.32:
				state = State.STRIKE
				timer = 0.42
			else:
				goal = target
				pace = speed
		State.STRIKE:
			if timer <= 0:
				state = State.RECOVER
				timer = 1.6
		State.RECOVER:
			goal = point + (point-target).normalized()
			pace = 0.85 if timer>0.65 else 0.0
			if timer<=0:
				state = State.RETURN if warning>0 and distance>trigger else State.HUNT
		State.RETURN:
			goal = home
			pace = 2.6
			if point.distance_to(home)<0.1:
				state = State.ROAM
	var facing := goal-point if state in [State.ROAM,State.RETURN] else target-point
	if facing.length_squared()>0.001:
		rotation.y = rotate_toward(rotation.y,-facing.angle(),dt*6)
	var next := point.move_toward(goal,pace*dt).clamp(home-Vector2(10,29),home+Vector2(10,29))
	stride += next.distance_to(point)*4.8/rig.scale.x
	point = next
	position = Vector3(point.x,0.025,point.y)
	if not visible:
		return
	var reach := sin(PI*clampf(timer/0.42,0,1)) if state==State.STRIKE else 0.0
	var swing := minf(0.58,pace*0.19)
	for i in legs.size():
		var sign_leg := 1 if i in [0,3] else -1
		legs[i].rotation.z = swing*sin(stride)*sign_leg
	rig.position.y = rig.scale.x*(0.008*sin(phase*3)+0.05*swing*sin(2*stride)+0.09*reach)
	rig.position.x = reach*0.36*rig.scale.x
	head.rotation.z = 0.30 if state==State.WARN else -0.22*reach-0.08+0.07*sin(phase*2)
	head.rotation.y = 0.13*sin(phase*2) if state==State.ROAM else 0.0

func _surface() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	return s

func _finish(s: SurfaceTool, parent: Node3D):
	s.index()
	var m := MeshInstance3D.new()
	m.mesh = s.commit()
	m.material_override = coat
	if parent == rig:
		m.material_override = coat.duplicate()
		m.material_override.set_shader_parameter("torso",true)
	parent.add_child(m)

func _model(kind: String, fur: Color):
	var bear := kind=="BrownBear"
	var pig := kind=="WildBoar"
	var cat := kind=="Cougar"
	var heavy := bear or pig
	var girth := 0.34 if heavy else 0.205
	var dark := Color("201919")
	var cream := Color("eddbbb")
	var s := _surface()
	Kit.loft(s,Vector3.UP*0.75,Vector3.RIGHT,[
		Vector4(-0.94,0,0,0),Vector4(-0.76,0.02,girth*0.86,girth*0.85),
		Vector4(-0.55,0,girth,girth),Vector4(-0.1,0,girth*0.94,girth*0.9),
		Vector4(0.36,0,girth*1.15,girth),Vector4(0.58,0.05,girth*1.05,girth*0.93),
		Vector4(0.82,0.02,0,0)],fur)
	if kind=="TimberWolf":
		Kit._part(s,Vector3(0.54,0.87,0),Vector3(0.32,0.31,0.24),fur.lightened(0.12))
		for side in [-1,1]:
			for i in 13:
				var root := Vector3(0.60,1.08-0.021*i,side*0.17)
				Kit._link(s,root,root+Vector3(-0.22,-0.14,side*0.087),0.065,0.001,fur)
	if bear:
		Kit._part(s,Vector3(0.37,0.99,0),Vector3(0.34,0.24,0.28),fur)
	if pig:
		for i in 24:
			var p := Vector3(0.6-i*0.035,1.125-i*0.003,0)
			Kit._link(s,p,p+Vector3(-0.13,0.10,0),0.043,0.002,fur.darkened(0.29))
	if not heavy:
		var prev := Vector3(-0.77,0.86,0)
		for j in range(1,15):
			var t := j/14.0
			var tip := Vector3(-0.77-t*(1.25 if cat else 0.65),0.86-0.60*sin(t*1.95),0.16*t*t)
			var r := 0.052 if cat else 0.055+0.065*sin(t*PI)
			Kit._link(s,prev,tip,r,r*0.94,dark if j>11 else fur)
			prev = tip
	_finish(s,rig)
	rig.add_child(head)
	head.position = Vector3(0.52,0.84,0)
	s = _surface()
	var skull := Vector3(0.52,-0.06 if pig else 0.18,0)
	var muzzle := skull+Vector3(0.23 if cat else 0.33,-0.09,0)
	Kit._link(s,Vector3(-0.1,0,0),skull,girth,0.18,fur)
	Kit._part(s,skull,Vector3(0.255,0.237,0.219),fur,9)
	Kit._link(s,skull,muzzle,0.178,0.092,fur.lightened(0.18))
	Kit._part(s,muzzle,Vector3(0.055,0.081 if pig else 0.046,0.09),dark)
	for side in [-1,1]:
		var ear := skull+Vector3(-0.067,0.16,side*0.14)
		if bear or cat:
			Kit._part(s,ear,Vector3(0.06,0.108,0.077),fur.darkened(0.24))
		else:
			Kit.ear(s,ear,ear+Vector3(-0.08,0.21,0.053*side),fur)
		var eye := skull+Vector3(0.177,0.041,side*0.148)
		Kit._part(s,eye,Vector3.ONE*0.034,dark)
		Kit._part(s,eye+Vector3(0.021,0.006,side*0.018),Vector3.ONE*0.014,Color("e2ad48"))
		if pig:
			var tusk := muzzle+Vector3(-0.09,-0.06,0.09*side)
			Kit._link(s,tusk,tusk+Vector3(0.07,0.157,0.064*side),0.04,0.002,cream)
		else:
			Kit._part(s,muzzle+Vector3(-0.067,-0.049,0.054*side),Vector3(0.094,0.065,0.069),cream.darkened(0.45 if bear else 0.12))
		for end in [-1,1]:
			var leg := Node3D.new()
			rig.add_child(leg)
			legs.append(leg)
			leg.position = Vector3(end*0.53,0.72,side*girth*0.65)
			var limb := _surface()
			var knee := Vector3(-end*0.087,-0.32,0)
			var heel := Vector3(-0.058,-0.55,0)
			var paw := Vector3(0.034,-0.66,0)
			var radius := girth*0.52
			Kit._part(limb,Vector3(0,-0.105,0),Vector3(radius*1.34,0.29,radius),fur)
			Kit._link(limb,Vector3.ZERO,knee,radius,radius*0.76,fur)
			Kit._link(limb,knee,heel,radius*0.76,radius*0.47,fur)
			Kit._link(limb,heel,paw,radius*0.47,radius*0.40,fur)
			Kit._part(limb,paw,Vector3(0.124,0.064,0.087),dark if pig else fur.darkened(0.22))
			_finish(limb,leg)
	_finish(s,head)
