extends Node3D
const MeshKit = preload("res://modules/foundry-west/animal_mesh.gd")
## Decorative stock. Each animal has a stationary body and a pivoting neck.
const Detail = preload("res://modules/foundry-west/detailing.gd")
const Geometry = preload("res://modules/foundry-west/geometry.gd")
const S = Geometry.Surface
const DARK := Color("21191b")
const CREAM := Color("f5e4c4")
const CENTER := Vector3(-24,0,56)
var necks: Array[Node3D] = []
var clock := 0.0
var coat := ShaderMaterial.new()

func install(g: Geometry):
	name = "Stockyard"
	position = CENTER
	g.root.add_child(self)
	coat.shader = preload("res://modules/foundry-west/coat.gdshader")
	coat.set_shader_parameter("grain",g.material.get_shader_parameter("grain"))
	for side in [-1,1]:
		for i in range(-8,9,2):
			var offsets := [Vector3(i,0,side*6)]
			if abs(i)<6: offsets.append(Vector3(side*8,0,i))
			for offset in offsets:
				g.part(CENTER+offset+Vector3.UP*0.68,Vector3(0.16,1.36,0.16),Detail.OAK,"box",S.WOOD)
		for y in [0.48,1.08]:
			g.solid(CENTER+Vector3(0,y,side*6),Vector3(16,0.17,0.11),Detail.OAK,S.WOOD)
			g.solid(CENTER+Vector3(side*8,y,0),Vector3(0.11,0.17,12),Detail.OAK,S.WOOD)
	var sign_pos := CENTER+Vector3(0,1.26,-6.16)
	g.part(sign_pos,Vector3(3.6,0.63,0.11),Detail.TRIM,"box",S.BOARD)
	g.sign_at(sign_pos+Vector3.FORWARD*0.07,"South Paddock",false)
	Detail.barrel(g,CENTER+Vector3(6,0,-6.8))
	Detail.crate(g,CENTER+Vector3(7,0,-6.8))
	for kind in STOCK:
		coat = coat.duplicate()
		coat.set_shader_parameter("pattern",{"alpaca":1,"sheep":1,"cow":2,"cat":3,"pig":4}.get(kind,0))
		_animal(kind,STOCK[kind])

# Local X, Z, yaw, coat, shoulder scale, neck reach, neck height, feeding angle.
const STOCK := {
	"horse":[-3,-2.4,0.5,"9c502d",1.0,0.52,0.76,1.78],
	"donkey":[3,-2.5,2.55,"897c71",0.8,0.46,0.66,1.62],
	"sheep":[-5.3,2.1,1.8,"ecdfc0",0.49,0.58,0.37,1.19],
	"cow":[0,3,1.6,"e7d9bb",0.93,0.52,0.38,1.25],
	"goat":[-2.7,3,0.8,"b68454",0.58,0.52,0.54,1.5],
	"pig":[5.4,2.8,2.1,"e89787",0.56,0.38,0.19,0.79],
	"alpaca":[3,2.8,1.3,"d6ae74",0.60,0.32,1.07,1.82],
	"rabbit":[-5.6,-3.7,0.8,"c6a387",0.21,0.36,0.36,0.62],
	"dog":[0,-4.7,1.3,"b3733c",0.41,0.41,0.55,0.32],
	"cat":[5.6,-4.6,2.1,"87796c",0.19,0.36,0.43,0.26]
}

func _process(delta):
	var cam := get_viewport().get_camera_3d()
	if not cam or cam.global_position.distance_squared_to(global_position)>4900: return
	clock += delta
	for i in necks.size():
		var phase := clock*(0.63+0.044*i)+i*2.2
		necks[i].rotation.z = -smoothstep(-0.62,0.78,sin(phase))*float(necks[i].get_meta("bend"))+0.035*sin(5.0*phase)
		necks[i].rotation.y = 0.16*sin(phase*1.4)

func _animal(kind: String, spec: Array):
	var horse := kind in ["horse","donkey"]
	var fur := Color(spec[3])
	var skin := Color("59463d") if kind=="sheep" else fur
	var at := Vector3(spec[0],0,spec[1])
	var yaw: float = spec[2]
	var stocky := kind in ["pig","rabbit","cow","sheep","alpaca"]
	var pet := kind in ["dog","cat","rabbit"]
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = at
	pivot.rotation.y = yaw
	pivot.scale = Vector3(1.0,0.72 if kind in ["pig","rabbit"] else 1.0,1.0)*float(spec[4])
	pivot.set_meta("stock",kind)
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	MeshKit._part(body,Vector3(0,1.16,0),Vector3(0.91,0.425,0.375) if not stocky else Vector3(0.96,0.56,0.5),fur)
	if kind=="pig" or kind=="rabbit":
		MeshKit._part(body,Vector3(0,0.95,0),Vector3(0.88,0.63,0.53),fur)
	if kind=="dog":
		MeshKit._part(body,Vector3(0.47,1.13,0),Vector3(0.45,0.55,0.38),CREAM)
	for side in [-1,1]:
		for end in [-1,1]:
			var hip := Vector3(end*0.55,1.13,side*0.19)
			var knee := hip+Vector3(-0.12 if end<0 else 0.04,-0.59,0)
			var foot := Vector3(hip.x+0.065*side,0.12,hip.z)
			MeshKit._part(body,hip,Vector3(0.31,0.46,0.21),fur)
			MeshKit._link(body,hip,knee,0.19,0.081,skin)
			MeshKit._link(body,knee,foot,0.085,0.06,DARK if horse else skin)
			if pet:
				MeshKit._part(body,foot+Vector3(0.068,-0.03,0),Vector3(0.18,0.1,0.102),CREAM)
				continue
			MeshKit._part(body,foot,Vector3(0.086,0.09,0.076),CREAM if side==end else skin)
			MeshKit._part(body,foot+Vector3(0.024,-0.065,0),Vector3(0.106,0.065,0.093),DARK)
	if horse:
		MeshKit._link(body,Vector3(-0.74,1.43,0),Vector3(-1.02,1.1,0),0.09,0.115,DARK)
		MeshKit._link(body,Vector3(-1.02,1.1,0),Vector3(-1.12,0.28,0),0.125,0.046,DARK)
	elif kind in ["sheep","alpaca"]:
		for i in 36:
			var a := TAU*(i%9)/9
			MeshKit._part(body,Vector3(-0.57+0.38*floori(i/9.0),1.16+0.327*sin(a+0.27*i),0.27*cos(a+0.27*i)),Vector3(0.342,0.244,0.24),fur)
	if kind=="cow":
		MeshKit._link(body,Vector3(-0.81,1.38,0),Vector3(-1.03,0.47,0),0.048,0.03,fur)
		MeshKit._part(body,Vector3(-1.03,0.43,0),Vector3(0.065,0.17,0.057),DARK)
	elif kind=="pig":
		var last := Vector3(-0.91,1.31,0)
		for j in 12:
			var point := Vector3(-0.99-0.079*sin(j*0.77),1.36+0.079*cos(j*0.77),j*0.008)
			MeshKit._link(body,last,point,0.022,0.022,fur)
			last = point
	elif kind in ["cat","dog","goat"]:
		var last := Vector3(-0.78,1.31,0)
		for j in (3 if kind=="goat" else 9):
			var point := last+Vector3(-0.12+0.022*j,0.145,0.04*sin(j*0.64))
			MeshKit._link(body,last,point,0.11-0.007*j,0.103-0.007*j,CREAM if j>6 else fur)
			last = point
	elif kind=="rabbit":
		MeshKit._part(body,Vector3(-0.93,1.24,0),Vector3.ONE*0.22,CREAM)
		for side in [-1,1]:
			MeshKit._part(body,Vector3(-0.47,0.78,side*0.29),Vector3(0.42,0.59,0.32),fur)
			MeshKit._part(body,Vector3(-0.28,0.095,side*0.27),Vector3(0.34,0.12,0.13),CREAM)
	if horse:
		for j in 8:
			var lock := Vector3(-1.01,1.18,0.018*(j-4))
			MeshKit._link(body,lock,lock+Vector3(-0.14+0.02*sin(j),-0.92+0.097*cos(j),0.018*(j-4)),0.045,0.006,DARK.lightened(0.01*j))
	if kind=="cow":
		MeshKit._part(body,Vector3(-0.38,0.635,0),Vector3(0.255,0.16,0.187),Color("d98e80"))
	_finish(body,pivot)
	var neck := Node3D.new()
	pivot.add_child(neck)
	neck.position = Vector3(0.49,1.16,0)
	neck.set_meta("bend",spec[7])
	necks.append(neck)
	var head := SurfaceTool.new()
	head.begin(Mesh.PRIMITIVE_TRIANGLES)
	var poll := Vector3(spec[5],spec[6],0)
	var nose := poll+Vector3(0.42,-0.33,0)
	if pet or kind=="alpaca": nose = poll+Vector3(0.32 if kind=="dog" else 0.21,-0.12,0)
	if kind=="pig": nose = poll+Vector3(0.3,-0.16,0)
	if kind=="cow": nose = poll+Vector3(0.34,-0.29,0)
	if kind=="sheep": nose = poll+Vector3(0.29,-0.24,0)
	var broad := pet or kind in ["pig","cow"]
	if broad:
		MeshKit._part(head,poll,Vector3(0.33,0.34,0.31),skin)
	if kind=="dog":
		MeshKit._link(head,poll*0.54,poll*0.72,0.292,0.28,Color("943223"))
	MeshKit._link(head,Vector3.ZERO,poll,0.34,0.17,skin)
	if horse:
		MeshKit._link(head,Vector3(-0.084,0.28,0),poll+Vector3(-0.11,0.06,0),0.13,0.079,DARK)
		for j in 10:
			var root := poll*(0.25+0.075*j)+Vector3(-0.14,0.054,0)
			MeshKit._link(head,root,root+Vector3(-0.105,0.08,0.021*sin(j)),0.055,0.006,DARK)
	MeshKit._part(head,poll,Vector3(0.226,0.245,0.169),skin)
	if kind=="goat":
		MeshKit._link(head,nose,nose+Vector3(-0.04,-0.32,0),0.084,0.01,DARK)
	if horse:
		MeshKit._link(head,poll+Vector3(0.165,0.14,0),nose+Vector3(0.083,0.102,0),0.065,0.023,CREAM)
	if kind=="pig":
		MeshKit._part(head,nose+Vector3(0.12,0,0),Vector3(0.092,0.154,0.187),Color("e68786"))
	MeshKit._link(head,poll,nose,0.18,0.119,skin)
	if pet:
		MeshKit._part(head,nose,Vector3(0.178,0.141,0.194),CREAM)
		MeshKit._part(head,nose+Vector3(0.155,0.062,0),Vector3(0.066,0.054,0.073),DARK)
	elif kind=="cow":
		MeshKit._part(head,nose,Vector3(0.22,0.152,0.228),Color("ce9285"))
	else:
		MeshKit._part(head,nose,Vector3(0.16,0.119,0.136),skin if kind=="pig" else Color("473538"))
	for side in [-1,1]:
		var ear := poll+Vector3(-0.04,0.14,side*0.084)
		if broad: ear = poll+Vector3(-0.03,0.21,side*0.165)
		var height := 0.24 if horse or pet or kind=="alpaca" else -0.06
		if kind=="dog":
			MeshKit._part(head,poll+Vector3(-0.07,0.022,side*0.28),Vector3(0.142,0.267,0.074),DARK)
			height = -0.17
		if kind=="pig": height=0.2
		if kind=="donkey": height=0.44
		if kind=="rabbit": height=0.81
		var tip := ear+Vector3(-0.14 if height>0.3 else 0.045,height,side*(0.09 if height>0 else 0.26))
		MeshKit._link(head,ear,tip,0.103,0.018,skin)
		MeshKit._link(head,ear+Vector3.RIGHT*0.075,tip.lerp(ear,0.14)+Vector3.RIGHT*0.032,0.044,0.009,Color("bb8578"))
		if kind in ["cow","goat"]:
			var horn := poll+Vector3(-0.04,0.17,side*0.09)
			var joint := horn+Vector3(-0.072,0.18,side*0.14)
			MeshKit._link(head,horn,joint,0.075,0.044,CREAM)
			MeshKit._link(head,joint,joint+Vector3(-0.19,0.18,0) if kind=="goat" else joint+Vector3(0.1,0.1,side*0.18),0.044,0.003,CREAM)
		if kind=="pig":
			MeshKit._part(head,nose+Vector3(0.2,0.014,side*0.07),Vector3.ONE*0.026,DARK)
		if kind in ["cat","rabbit"]:
			for j in [-1,0,1]:
				MeshKit._link(head,nose+Vector3(0.08,0,side*0.1),nose+Vector3(0.16,0.05*j,side*0.44),0.006,0.002,CREAM)
		var eye := poll+(Vector3(0.254,0.042,side*0.191) if broad else Vector3(0.123,0.018,side*0.143))
		MeshKit._part(head,eye,Vector3(0.046,0.038,0.036),Color("110f0e"))
		MeshKit._part(head,eye+Vector3(0.024,0.019,side*0.026),Vector3.ONE*0.011,Color.WHITE)
		if not pet and kind!="pig":
			var nostril := Vector3(0.164,0.02,side*0.139) if kind=="cow" else Vector3(0.086,0.02,side*0.106)
			MeshKit._part(head,nose+nostril,Vector3(0.041,0.026,0.029),DARK)
	if kind=="cow":
		MeshKit._link(head,poll*0.41,poll*0.56,0.31,0.29,Color("613927"))
		MeshKit._part(head,poll*0.52+Vector3.DOWN*0.36,Vector3(0.083,0.106,0.09),Color("b58b42"))
	_finish(head,neck)

func _finish(s: SurfaceTool, parent: Node3D):
	var part := MeshInstance3D.new()
	part.mesh = s.commit()
	part.material_override = coat
	if parent in necks and coat.get_shader_parameter("pattern") in [2,3]:
		part.material_override = coat.duplicate()
		part.material_override.set_shader_parameter("pattern",0)
	part.visibility_range_end = 73
	parent.add_child(part)
