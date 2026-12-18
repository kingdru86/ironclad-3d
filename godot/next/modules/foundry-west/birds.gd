extends Node3D
const MeshKit = preload("res://modules/foundry-west/animal_mesh.gd")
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
var grain: Texture2D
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
		contract(bird,flap,t)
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
		dress(bird,grain)
		bird.get_child(2).hide()
		add_child(bird)
		bird.position = origin-travel*54.0
		bird.look_at(bird.global_position+travel)
	active = true
	elapsed = 0

static func dress(bird: MeshInstance3D, texture: Texture2D):
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://modules/foundry-west/plumage.gdshader")
	mat.set_shader_parameter("grain",texture)
	mat.set_shader_parameter("body_length",bird.get_meta("length"))
	bird.material_override = mat
	for part in bird.get_children(): part.material_override = mat

static func contract(bird: MeshInstance3D, flap: float, time: float):
	bird.material_override.set_shader_parameter("effort",Vector3(-flap+0.13*sin(4.0*time),0,0))

static func model(id: int, form: int, close := false, infected := false, injury := -1) -> MeshInstance3D:
	var spec: Array = TYPES[id]
	var span: float = spec[1]*(0.44+0.013*form)
	var length: float = spec[2]*(0.89+0.023*((form*3)%10))
	var base := Color(spec[6]).lightened(0.018*form)
	var body := SurfaceTool.new()
	body.set_meta("recipe",[])
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bird := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bird.material_override = mat
	bird.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	bird.set_meta("length",length)
	var nose := Vector3.FORWARD*length*0.51
	var tail := Vector3.BACK*length*0.34
	var crown := Color("146447") if id==8 else (Color("302c2a") if id==9 else (Color("ede6d5") if id in [12,13] else base))
	var neck: float = 0.52 if id==10 else (0.36 if id==9 else 0.16)
	var head := Vector3(0,neck,-0.34)*length
	var bill := Color("e89d2e") if id in [2,5,8,10,11,12,13,14] else Color("342f31")
	# Narrow fork-tailed fliers, deep-bodied waterfowl, broad-chested
	# raptors and a light heron keel. Stations run from vent to crop.
	var mass := 1.12 if id in [6,7,8,9] else (.79 if id in [0,1,10] else 1.0)
	var chest := 1.09 if id in [2,11,12,13,14] else mass
	var keel := [
		Vector4(-.37,.028,0,0),Vector4(-.24,.018,.079*mass,.092*mass),
		Vector4(-.08,-.004,.142*mass,.155*mass),Vector4(.091,-.017,.153*chest,.161*chest),
		Vector4(.242,-.003,.119*chest,.121*chest),Vector4(.34,.036,0,0)]
	for i in keel.size(): keel[i] *= length
	MeshKit.loft(body,Vector3.ZERO,Vector3.FORWARD,keel,base,16 if close else 9,3 if close else 1)
	MeshKit._part(body,Vector3(0,-.073,-.086)*length,Vector3(.123*chest,.103*chest,.207)*length,Color("89462b") if id==8 else base.lightened(.167))
	var base_neck := Vector3(0,0,-0.215)*length
	if close:
		var neck_line := head-base_neck
		var reach := neck_line.length()
		MeshKit.loft(body,base_neck,neck_line.normalized(),[
			Vector4(-0.06*length,0,0,0),Vector4(0,0,0.105*length,0.103*length),
			Vector4(reach*0.51,0.014*length,0.073*length,0.068*length),
			Vector4(reach*0.86,0,0.062*length,0.067*length),Vector4(reach,0,0,0)],crown,14,3)
	else:
		MeshKit._link(body,base_neck,head,0.094*length,0.055*length,crown)
	MeshKit._part(body,head,Vector3(.092,.078 if id in [8,9,10] else .09,.13 if id in [3,4,10] else .114)*length,crown,10 if close else 6)
	var beak_tip := head+Vector3(0,-0.035,-0.37 if id==10 else -0.21)*length
	if close and id in [8,9]:
		MeshKit.loft(body,head,Vector3.FORWARD,[
			Vector4(0.065,0,0,0)*length,Vector4(0.097,-0.015,0.038,0.049)*length,
			Vector4(0.151,-0.029,0.021,0.046)*length,Vector4(0.195,-0.032,0.016,0.047)*length,
			Vector4(0.22,-0.033,0,0)*length],bill,12,2)
	elif close and id in [2,11,12,13,14]:
		MeshKit.loft(body,head,Vector3.FORWARD,[
			Vector4(0.07,0,0,0)*length,Vector4(0.105,0,0.044,0.042)*length,
			Vector4(0.16,-0.005,0.024,0.021)*length,Vector4(0.18,-0.035,0.012,0.01)*length,
			Vector4(0.182,-0.063,0,0)*length],bill,12,2)
	else:
		MeshKit._link(body,head+Vector3.FORWARD*0.076*length,beak_tip,length*0.046,length*(0.023 if id in [8,9] else 0.003),bill)
	var feet := SurfaceTool.new()
	feet.set_meta("recipe",[])
	feet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sign_x in [-1.0,1.0]:
		var side: Vector3 = Vector3.RIGHT*sign_x
		if injury==0 and sign_x<0:
			MeshKit._part(body,head+(side*0.086+Vector3.FORWARD*0.04)*length,Vector3.ONE*length*0.024,Color("280809"))
		else:
			MeshKit._part(body,head+(side*0.086+Vector3.FORWARD*0.04)*length,Vector3.ONE*length*0.018,Color.MAGENTA if infected else Color("090804"))
		if close and not (injury==0 and sign_x<0):
			MeshKit._part(body,head+(side*0.1+Vector3.FORWARD*0.045+Vector3.UP*0.006)*length,Vector3.ONE*length*0.004,Color("ded9c3"))
			if id in [8,9]:
				MeshKit._part(body,head+(side*0.026+Vector3.FORWARD*0.139)*length,Vector3(0.006,0.006,0.012)*length,Color("70472a"))
		# Overlapping coverts remain against the breast when the flight feathers open.
		for row in 3:
			var patch := (side*(0.136-0.013*row)+Vector3.UP*(0.048-0.04*row)+Vector3.BACK*0.046*row)*length
			var feather := base.lightened(0.12-0.043*row)
			if id==8: feather = [Color("a48a71"),Color("364887"),Color("ded6c4")][row]
			MeshKit._part(body,patch,Vector3(0.04,0.045,0.22-0.014*row)*length,feather)
		if id in [9,10,12,13]:
			MeshKit._part(body,head+(side*0.076+Vector3.DOWN*0.042)*length,Vector3(0.017,0.028,0.058)*length,Color("f3ede2"))
		var ankle := (side*0.065+Vector3.DOWN*(0.46 if id==10 else 0.21))*length
		MeshKit._link(feet,side*0.07*length,ankle,0.015*length,0.009*length,bill)
		for toe in [-1,1]:
			MeshKit._link(feet,ankle,ankle+(Vector3.FORWARD*0.084+side*toe*0.026)*length,0.012*length,0.004*length,bill)
		if id in [5,8,9]:
			_tri(feet,ankle,ankle+Vector3(-0.039,-0.01,-0.087)*length,ankle+Vector3(0.039,-0.01,-0.087)*length,bill)
		if close:
			for j in 5:
				var f := j*0.25
				var end := Vector3.BACK*(length*(0.57-0.048*f)+float(spec[4])*f)+side*length*0.146*f
				_feather(body,tail*0.59,end,length*0.033,base.darkened(0.046*j))
		else:
			_tri(body,tail*0.55,Vector3.BACK*length*0.52,Vector3.BACK*(length*0.54+float(spec[4]))+side*length*0.17,base)
		var wing := SurfaceTool.new()
		wing.set_meta("recipe",[])
		wing.begin(Mesh.PRIMITIVE_TRIANGLES)
		var elbow := side*span*(.44 if id in [0,1] else .54)+Vector3.UP*span*(.052 if id in [8,9] else .09)
		var tip: Vector3 = side*span+Vector3.BACK*span*(float(spec[3])+0.009*form)
		var broad := id in [3,4,10,11,12,13,14]
		var chord := length*(0.39 if broad else (0.22 if id in [0,1] else 0.32))
		var trailing := elbow+Vector3.BACK*chord-Vector3.UP*chord*.095
		_tri(wing,nose*0.46,elbow,trailing,base)
		_tri(wing,nose*0.46,trailing,tail*0.61,base)
		# Stop the web at the wrist to expose separated outer vanes.
		_tri(wing,elbow,elbow.lerp(tip,0.48) if close else tip,trailing,base.lightened(0.08))
		if close:
			for j in 10:
				var f := (j+0.5)/10.0
				var anchor := (nose*0.46).lerp(elbow,f)
				var end := (tail*0.61).lerp(trailing,f)+Vector3.BACK*chord*(0.12+0.18*sin(f*PI))
				end += side*span*0.092*f+Vector3.UP*length*0.012
				_feather(wing,anchor,end,span*0.041,base.darkened(0.19+0.055*cos(j*2.7)))
				_feather(wing,anchor,anchor.lerp(end,0.64)+Vector3.UP*length*0.027,span*0.039,base.lightened(0.04+0.03*sin(j)))
		# Rounded fan of overlapping primaries, narrowing toward the wrist.
		for j in (11 if close else 6):
			var t := j/(11.0 if close else 6.0)
			var base_point := elbow.lerp(trailing,t)
			var point := tip.lerp(trailing,pow(t,1.45))+side*span*(0.018+0.047*sin(t*PI))
			if close and broad:
				point += Vector3.BACK*chord*0.34*sin(t*PI)+Vector3.UP*length*0.041*cos(t*PI)
			var width := (Vector3.BACK+side*0.4)*length*(0.046 if close else 0.08)
			var feather := base.darkened(0.11+0.21*t)
			var mid := base_point.lerp(point,0.75)+Vector3.UP*length*0.009
			if close:
				_feather(wing,base_point,point,length*(0.049+0.017*t),feather)
				continue
			_tri(wing,base_point,mid-width,mid+width,feather)
			_tri(wing,mid-width,point,mid+width,feather.lightened(0.035))
		wing.index()
		var part := MeshInstance3D.new()
		part.mesh = wing.commit()
		part.set_meta("recipe",wing.get_meta("recipe"))
		part.material_override = mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		bird.add_child(part)
	var legs := MeshInstance3D.new()
	legs.mesh = feet.commit()
	legs.set_meta("recipe",feet.get_meta("recipe"))
	legs.material_override = mat
	bird.add_child(legs)
	body.index()
	bird.mesh = body.commit()
	bird.set_meta("recipe",body.get_meta("recipe"))
	var detail = preload("res://modules/foundry-west/animal_detail.gd").new()
	detail.attach(bird,length,"bird")
	return bird


static func _tri(s: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,color: Color):
	if s.has_meta("recipe"): s.get_meta("recipe").append([_tri, a, b, c, color])
	_facet(s,a,b,c,color)

static func _facet(s: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,color: Color, normal := Vector3.ZERO, across := Vector3.ONE):
	# Mirror the camber across the spine while keeping both upper faces lit.
	if normal.is_zero_approx(): normal = (b-a).cross(c-a).normalized()
	if normal.y<0.0: normal = -normal
	normal = Vector3.UP.lerp(normal,0.68).normalized()
	# Opaque wings store distance from the shaft in the existing colour
	# alpha channel. 1 marks non-vane triangles. No extra UV stream.
	var tint := color.srgb_to_linear()
	s.set_normal(normal)
	tint.a = across.x
	s.set_color(tint)
	s.add_vertex(a)
	tint.a = across.y
	s.set_color(tint)
	s.add_vertex(b)
	tint.a = across.z
	s.set_color(tint)
	s.add_vertex(c)

# Cambered vanes with rounded ends and a narrow, lighter rachis.
static func _feather(s: SurfaceTool,base: Vector3,tip: Vector3,width: float,tint: Color):
	# Store one vane per recipe, so lower tiers can drop the shaft and
	# round fewer sections without changing the planform or wing joints.
	if s.has_meta("recipe"): s.get_meta("recipe").append([_feather,base,tip,width,tint])
	var steps := clampi(roundi(5*MeshKit.density(s)),1,5)
	var across := (tip-base).cross(Vector3.UP).normalized()*width
	var prev := base
	var half := across*(0.87 if steps==1 else 0.34)
	for j in steps:
		var sample_id := ceili((j+1)*5.0/steps)-1
		var t: float = [0.42,0.76,0.92,0.985,1.0][sample_id]
		var size: float = [0.89,1.0,0.83,0.42,0.0][sample_id]
		var mid := base.lerp(tip,t)+Vector3.UP*(width*0.36*sin(t*PI))
		var edge := across*size
		for side in [-1,1]:
			var c := tint.lightened(0.028) if side>0 else tint
			var a: Vector3 = prev+side*half-Vector3.UP*half.length()*0.22
			var b: Vector3 = mid+side*edge-Vector3.UP*edge.length()*0.22
			# One normal for both triangles avoids a diagonal seam and
			# lets SurfaceTool index the shared edge of this vane section.
			var section := (a-prev).cross(mid-prev).normalized()
			_facet(s,prev,a,mid,c,section,Vector3(0,0.9,0))
			if j+1<steps: _facet(s,a,b,mid,c,section,Vector3(0.9,0.9,0))
		if steps==5 and j<3:
			var shaft := prev+Vector3.UP*width*0.019
			_facet(s,shaft-across*0.044,shaft+across*0.044,mid+Vector3.UP*width*0.019,tint.lightened(0.14),Vector3.ZERO,Vector3.ZERO)
		prev=mid
		half=edge
