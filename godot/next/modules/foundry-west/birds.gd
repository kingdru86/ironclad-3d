extends Node3D
## Occasional overhead flights. One flock active at a time, no physics bodies.
# Name, wingspan, body length, wing sweep, tail fork, wingbeat Hz, plumage.
const TYPES := [
	["Swallow",0.35,0.19,0.19,0.11,5.5,"243c56"],
	["Swift",0.44,0.17,0.24,0.04,6.1,"463e38"],
	["Kestrel",0.73,0.31,0.09,0.01,4.1,"965b35"],
	["Crow",0.91,0.45,0.04,0.02,3.5,"21232d"],
	["Raven",1.34,0.62,0.08,0.0,2.8,"191c29"],
	["Gull",1.28,0.51,0.12,0.02,2.5,"e1e4df"],
	["Pigeon",0.68,0.32,0.07,0.0,5.3,"778095"],
	["Dove",0.51,0.26,0.1,0.02,5.7,"d9c5ae"],
	["Mallard",0.94,0.56,0.09,0.01,4.8,"735746"],
	["Goose",1.63,0.86,0.13,0.0,3.3,"726961"],
	["Heron",1.82,0.98,0.02,0.0,1.7,"819aaa"],
	["Hawk",1.23,0.5,0.045,0.0,2.7,"824526"],
	["Osprey",1.62,0.6,0.085,0.0,2.4,"c4b79d"],
	["Eagle",2.14,0.89,0.027,0.0,1.8,"543726"],
	["Kite",1.51,0.63,0.06,0.14,2.2,"a64f31"]
]
var elapsed := 0.0
var flight := 0
var active := false
var origin := Vector3.ZERO
var travel := Vector3.RIGHT
var species := 0

func _process(delta):
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	elapsed += delta
	if not active:
		if elapsed < (3.0 if flight==0 else 19.0+flight%12): return
		var forward := -camera.global_basis.z
		forward.y = 0
		if forward.length_squared()<0.01: forward = Vector3.FORWARD
		start(camera.global_position,forward.normalized())
		return
	var t := elapsed
	for bird in get_children():
		var i := bird.get_index()
		var beat := TAU*float(TYPES[species][5])*(1.0+0.012*i)
		var flap := 0.12 + sin(beat*t+i)*0.75*smoothstep(-0.62,0.12,sin(1.3*t+i*0.62))
		bird.position = origin + travel*(9.0*t-54.0-1.7*i)+Vector3.UP*(sin(t*1.1+i)+0.13*flap)+travel.cross(Vector3.UP)*(i%2*2-1)*(1.4*i+sin(t))
		bird.get_child(0).rotation.z = -flap
		bird.get_child(1).rotation.z = flap
		bird.rotation.z = 0.14*sin(t+i)
	if t>14:
		for bird in get_children(): bird.queue_free()
		active = false
		elapsed = 0
		flight += 1

func start(at: Vector3,forward: Vector3):
	species = (flight*7+5)%TYPES.size()
	travel = forward.cross(Vector3.UP)*(1 if flight%2==0 else -1)
	origin = at+forward*28.0
	origin.y = maxf(19.0,at.y+12.0)+flight%5
	for i in (1+((flight+2)%5)):
		var bird := model(species,(flight/15+i*3)%10)
		add_child(bird)
		bird.position = origin-travel*54.0
		bird.look_at(bird.global_position+travel)
	active = true
	elapsed = 0

static func model(id: int, form: int) -> MeshInstance3D:
	var spec: Array = TYPES[id]
	var span: float = spec[1]*(0.44+0.013*form)
	var length: float = spec[2]*(0.89+0.023*((form*3)%10))
	var base := Color(spec[6]).lightened(0.018*form)
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bird := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bird.material_override = mat
	bird.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var nose := Vector3.FORWARD*length*0.51
	var tail := Vector3.BACK*length*0.34
	for i in 8:
		var a := Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/8)*length*0.124
		var b := a.rotated(Vector3.BACK,TAU/8)
		_tri(body,nose,a,b,base)
		_tri(body,tail,b,a,base)
		_tri(body,nose+Vector3.FORWARD*length*0.12,nose+a*0.25,nose+b*0.25,Color("bd8a48"))
	for sign_x in [-1.0,1.0]:
		var side: Vector3 = Vector3.RIGHT*sign_x
		_tri(body,tail*0.55,Vector3.BACK*length*0.52,Vector3.BACK*(length*0.54+float(spec[4]))+side*length*0.17,base)
		var wing := SurfaceTool.new()
		wing.begin(Mesh.PRIMITIVE_TRIANGLES)
		var elbow := side*span*0.54+Vector3.UP*span*0.09
		var tip: Vector3 = side*span+Vector3.BACK*span*(float(spec[3])+0.009*form)
		var trailing := elbow+Vector3.BACK*length*0.38
		_tri(wing,nose*0.46,elbow,trailing,base)
		_tri(wing,nose*0.46,trailing,tail*0.61,base)
		_tri(wing,elbow,tip,trailing,base.lightened(0.08))
		for j in 6:
			var shaft := tip.lerp(trailing,j/6.0)
			_tri(wing,shaft,shaft+Vector3.BACK*length*0.13+side*span*0.06,tip.lerp(trailing,(j+1)/6.0),base.darkened(0.24))
		var part := MeshInstance3D.new()
		part.mesh = wing.commit()
		part.material_override = mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bird.add_child(part)
	bird.mesh = body.commit()
	return bird

static func _tri(s: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,color: Color):
	for p in [a,b,c]:
		s.set_normal(Vector3.UP)
		s.set_color(color.srgb_to_linear())
		s.add_vertex(p)
