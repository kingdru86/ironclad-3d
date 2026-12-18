extends Node3D

const Kit = preload("res://modules/foundry-west/animal_mesh.gd")
const Catalog = preload("res://modules/foundry-west/species.gd")
var form_id: int
var refined: bool
enum State { FLEE, ROAM, WARN, HUNT, STRIKE, RECOVER, RETURN }
var state := State.ROAM
var home: Vector2
var point: Vector2
var warning: float
var trigger: float
var speed: float
var timer := 0.0
var phase := 0.0
var stride := 0.0
var thorax: MeshInstance3D
var rig := Node3D.new()
var legs: Array[Node3D] = []
var shins: Array[Node3D] = []
var paws: Array[Node3D] = []
var eyes: Array[Node3D] = []
var ears: Array[Node3D] = []
var guard_hairs := Node3D.new()
var tail := Node3D.new()
var jaw := Node3D.new()
var motion := 0.0
var alert := 0.0
var respiration := 0.0
var heavy_build := false
var head := Node3D.new()
var coat := ShaderMaterial.new()

func setup(kind: String, location: Vector2, grain: Texture2D, variation := 0, smooth_mesh := true):
	var data: Array = Catalog.SPECIES[kind]
	form_id = variation
	refined = smooth_mesh
	var form: Array = Catalog.FORMS[variation]
	home = location
	point = home
	position = Vector3(home.x,0,home.y)
	warning = data[7]
	trigger = data[8]
	speed = data[9]
	phase = absf(home.y)+variation
	add_child(rig)
	rig.scale = Vector3.ONE * float(data[1]) * float(form[0])
	coat.shader = preload("res://modules/foundry-west/coat.gdshader")
	coat.set_shader_parameter("grain",grain)
	coat.set_shader_parameter("mark_offset",variation*0.23)
	var fur := Color(data[2])
	if variation>0: fur = fur.lerp(Color(form[3]),0.32)
	_model(kind,fur,data,form)
	if refined:
		var detail = preload("res://modules/foundry-west/animal_detail.gd").new()
		var category := "large" if data[0] in ["bear","ox"] or (data[0]=="cat" and data[1]>=0.72) else ""
		detail.attach(self,rig.scale.y,category)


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
	var extent := Vector2(7,clampf(minf(absf(home.y)-19,149-absf(home.y)),5,29))
	var within := absf(target.x-home.x)<extent.x and absf(target.y-home.y)<extent.y
	if state != State.ROAM and (not within or distance>trigger+9):
		state = State.RETURN
	match state:
		State.ROAM:
			if within and distance <= maxf(warning,trigger):
				state = State.FLEE if warning<0 else (State.WARN if warning>0 else State.HUNT)
				timer = 1.2
			else:
				goal = home + Vector2(2*sin(phase*0.3),5*cos(phase*0.2))
				pace = 1.1
		State.FLEE:
			if distance>trigger+3:
				state = State.RETURN
			else:
				var away := (point-target).normalized()
				if away.is_zero_approx(): away = Vector2.DOWN
				goal = point+away*3
				pace = speed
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
	var facing := goal-point if state in [State.ROAM,State.RETURN,State.FLEE] else target-point
	if facing.length_squared()>0.001:
		rotation.y = rotate_toward(rotation.y,-facing.angle(),dt*6)
	var next := point.move_toward(goal,pace*dt).clamp(home-extent,home+extent)
	var travel := next.distance_to(point)/rig.scale.x
	point = next
	position = Vector3(point.x,0.025,point.y)
	if not visible:
		return
	pose(dt,travel,pace)

func pose(dt: float, travel: float, pace: float, stiff := false):
	var reverse := state == State.RECOVER
	var running := smoothstep(1.6,5.0,pace)
	var cycle := lerpf(1.06,2.35 if heavy_build else 2.95,running)
	stride = fposmod(stride+travel/cycle*(-1.0 if reverse else 1.0),1.0)
	motion = move_toward(motion,minf(1.0,travel/maxf(dt,0.001)),dt*7)
	alert = move_toward(alert,float(state==State.WARN),dt*4)
	var reach := sin(PI*clampf(timer/0.42,0,1)) if state==State.STRIKE else 0.0
	var breath := sin(phase*respiration)
	var bounce := -cos(stride*TAU*2)*motion
	if stiff:
		breath *= 0.12
		bounce *= 0.28
	var load_scale := 0.28 if stiff else 1.0
	var effort := Vector3(breath,cos(TAU*(stride+lerpf(0.25,0.5,running)))*motion*load_scale,
		cos(TAU*stride)*motion*load_scale)
	thorax.material_override.set_shader_parameter("effort",effort)
	var rise := 0.009*breath+bounce*lerpf(0.012,0.041,running)+0.055*reach
	rig.position = Vector3(0.24*reach,rise,0.025*motion*sin(stride*TAU))*rig.scale.x
	rig.rotation.x = 0.043*motion*sin(stride*TAU)
	for i in legs.size():
		_step(i,running,cycle,reach,stiff)
	head.rotation.z = -0.07+0.29*alert-0.21*reach+0.035*breath-0.055*bounce
	head.rotation.y = lerpf(head.rotation.y,0.17*sin(phase*1.7) if state==State.ROAM else 0.0,minf(1.0,dt*6))
	jaw.rotation.z = -0.46*reach-0.16*alert-0.032*(1+breath)
	guard_hairs.rotation.z = 0.018*breath+0.05*bounce+0.08*reach
	tail.rotation.y = (0.26+running*0.10)*sin(phase*2.4+stride*TAU)
	tail.rotation.z = 0.13*sin(phase*1.5)-0.24*running
	var blink := smoothstep(0.0,0.095,absf(fposmod(phase,4.17)-2.0))
	for i in ears.size():
		eyes[i].scale.y = 0.07+0.93*blink
		ears[i].rotation.z = 0.42*pow(maxf(0.0,cos(phase*2.5+i*1.7)),18.0)+0.23*reach-0.15*alert

# Linear stance travels backwards at body speed. Swing lifts the paw and
# returns it to the next contact. Solve each pair of equal links in rig space.
func _step(i: int, running: float, cycle: float, reach: float, stiff: bool):
	var leg := legs[i]
	var front := i%2==1
	var offset := 0.5 if i>=2 else 0.0
	if front:
		offset += lerpf(0.25,0.5,running)
	var t := fposmod(stride+offset,1.0)
	var stance := lerpf(0.58,0.24,running)
	var u := clampf((t-stance)/(1.0-stance),0,1)
	var slide := 0.5-t/stance if t<stance else smoothstep(0,1,u)-0.5
	var lift := sin(PI*u)*lerpf(0.125,0.245,running)*motion
	if stiff:
		# Keep stance speed matched to travel and lift one diagonal only
		# a few centimetres. The other pair carries the animal forward.
		lift *= 0.15 if i in [0,3] else 0.55
	var x := slide*stance*cycle*motion
	if front:
		x += reach*0.26
		lift += reach*0.14
	var foot := Vector3(leg.position.x+x,0.065+lift,leg.position.z)
	var local := rig.transform.affine_inverse()*(foot*rig.scale.x)-leg.position
	var bend := acos(clampf(Vector2(local.x,local.y).length()/0.80,0,1))*(-1 if front else 1)
	leg.rotation.z = atan2(local.x,-local.y)+bend
	shins[i].rotation.z = -2*bend
	# Widen the contracting belly without scaling the shin chain or contact point.
	var load := absf(bend)*motion+reach*(0.6 if front else 0.25)
	var bulge := minf(load,1.0)*(0.023 if stiff else 0.093)
	leg.get_child(0).scale = Vector3(1.0+bulge,1.0,1.0+0.71*bulge)
	shins[i].get_child(0).scale = Vector3(1.0+0.48*bulge,1.0,1.0+0.36*bulge)
	paws[i].rotation.z = -leg.rotation.z+2*bend-(0.06 if stiff else 0.35)*sin(TAU*u)*motion

func _surface() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.set_meta("recipe",[])
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	return s

func _finish(s: SurfaceTool, parent: Node3D):
	s.index()
	var m := MeshInstance3D.new()
	m.mesh = s.commit()
	m.set_meta("recipe",s.get_meta("recipe"))
	m.material_override = coat
	if parent == rig:
		m.material_override = coat.duplicate()
		m.material_override.set_shader_parameter("torso",true)
	parent.add_child(m)

func _model(kind: String, fur: Color, data: Array, form: Array):
	var family: String = data[0]
	var detail: String = data[10]
	var bear := family=="bear"
	var pig := family=="pig"
	var cat := family=="cat"
	var hoof := family in ["deer","goat","ox"]
	var heavy := bear or pig or family=="ox"
	var horn_scale: float = form[4]
	var tail_size: float = data[5]*form[5]
	if family=="low": rig.scale.x *= 1.38
	heavy_build = heavy
	respiration = 2.7/rig.scale.x
	rig.add_child(tail)
	head.add_child(jaw)
	var girth: float = data[3]*form[1]
	var dark := Color("201919")
	var cream := Color("eddbbb")
	# Deep rib cage, rising flank and narrower lumbar section. Keep the
	# shoulder/hip pivots and seven stations common to both mesh recipes.
	# Lumbar rise, rib depth, withers and muzzle reach by skeletal family.
	var build: Vector4 = {
		"bear": Vector4(.035,1.17,.056,.273),
		"pig": Vector4(.015,1.15,.045,.38),
		"ox": Vector4(.055,1.23,.094,.322),
		"dog": Vector4(.195,1.42,.024,.337),
		"fox": Vector4(.157,1.30,.017,.355),
		"low": Vector4(.083,1.09,-.024,.247),
		"cat": Vector4(.143,1.33,.005,.208),
		"goat": Vector4(.098,1.36,.032,.282),
		"deer": Vector4(.146,1.45,.047,.363)
	}[family]
	var tuck := build.x
	var depth := build.y
	if data[6]==7: coat.set_shader_parameter("pattern",7)
	var s := _surface()
	Kit.loft(s,Vector3.UP*0.75,Vector3.RIGHT,[
		Vector4(-0.91,-0.03,0,0),Vector4(-0.78,0.012,girth*0.83,girth*0.76),
		Vector4(-0.55,0,girth*1.05,girth),Vector4(-0.16,girth*(tuck-0.12),girth*(1.13-tuck),girth*(1.0-tuck)),
		Vector4(0.29,girth*(1.06-depth),girth*depth,girth*1.04),
		Vector4(.56,build.z-girth*(depth-1.10),girth*(depth-.09),girth*.93),
		Vector4(0.81,-0.048,0,0)],fur,36 if refined else 18,6 if refined else 3)
	if kind=="TimberWolf":
		Kit._part(s,Vector3(0.54,0.87,0),Vector3(0.32,0.27,0.225),fur.lightened(0.055))
		for side in [-1,1]:
			# Stagger the collar along the shoulder instead of stacking cones.
			for i in 52:
				var t := i/51.0
				var wave := sin(i*13.71+side+form_id)
				var root := Vector3(0.55+wave*0.062,1.09-0.4*t,side*(0.15+0.061*sin(t*PI)))
				var tip := root+Vector3(-0.12-0.07*sin(i*2.51),-0.095-0.07*t,side*(0.043+wave*0.032))
				Kit.strand(s,root,root+Vector3(-0.06,-0.013,side*0.056),tip,0.012+0.005*wave,fur.darkened(0.06+wave*0.06),Vector3(0,0.74-t,side).normalized())
	if detail=="hump":
		Kit._part(s,Vector3(0.37,0.99,0),Vector3(0.34,0.24,0.28),fur)
	if detail=="crest":
		for i in 24:
			var p := Vector3(0.6-i*0.035,0.75+girth*(0.99-i*0.009),0)
			Kit._link(s,p,p+Vector3(-0.13,0.14,0),0.043,0.002,fur.darkened(0.29))
	if detail in ["bib","ruff"] or family=="goat":
		Kit._part(s,Vector3(0.63,0.77,0),Vector3(0.21,0.25,0.17),cream.darkened(0.19))
	_finish(s,rig)
	thorax = rig.get_child(-1)
	thorax.material_override.set_shader_parameter("chest_height",0.75)
	thorax.material_override.set_shader_parameter("pattern",8 if detail in ["saddle","mantle"] else data[6])
	# Overlapping tapered locks follow the shoulders as the animal breathes.
	rig.add_child(guard_hairs)
	guard_hairs.position = Vector3(0.36,0.75,0)
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()+form_id
	s = _surface()
	for i in 140:
		var angle := rng.randf_range(-1.65,1.65)
		var normal := Vector3(0,cos(angle),sin(angle))
		var start := Vector3(rng.randf_range(-0.48,0.18),0,0)+normal*girth*0.88
		var lock_size := rng.randf_range(0.07,0.16)*(0.52 if cat or hoof else 1.0)
		var tip := start+normal*(girth*0.17+0.013)+Vector3(-lock_size,-0.045,0)
		Kit.strand(s,start,tip+Vector3(lock_size*0.6,0.04,0),tip,rng.randf_range(0.005,0.013),fur.darkened(rng.randf_range(0,0.11)),normal)
	_finish(s,guard_hairs)
	tail.position = Vector3(-0.77,0.86,0)
	s = _surface()
	if tail_size<0.3:
		Kit._part(s,Vector3(-0.13,0,0),Vector3(tail_size*0.73,0.075,0.072),cream if hoof else fur)
	else:
		var rings := []
		var drop := minf(0.60,tail_size*0.64)
		for j in 17:
			var t := j/16.0
			var radius := 0.043 if hoof or (cat and detail!="brush") else 0.046+(0.078 if family=="fox" else 0.047)*sin(t*PI)
			radius *= 1.0-smoothstep(0.78,1.0,t)
			rings.append(Vector4(t*tail_size,drop*sin(t*2.1),radius,radius))
		Kit.loft(s,Vector3.ZERO,Vector3.LEFT,rings,fur,12,2)
		Kit._part(s,Vector3(-tail_size*0.946,-drop*sin(0.946*2.1),0),Vector3(0.056,0.026,0.027),cream if family=="fox" else dark)
	_finish(s,tail)
	if detail=="rings":
		var striped := coat.duplicate()
		striped.set_shader_parameter("pattern",9)
		tail.get_child(0).material_override = striped
	rig.add_child(head)
	head.position = Vector3(0.52,0.86,0)
	# Move the sockets, ears, whiskers and jaw together with the cranium.
	if family in ["dog","fox","cat"]:
		head.scale = Vector3(0.84,0.78,0.74) if cat else Vector3(0.88,0.78,0.72)
	elif hoof:
		head.scale = Vector3(0.89,1.0,0.83)
	elif bear:
		head.scale = Vector3(0.94,0.91,0.94)
	s = _surface()
	var skull := Vector3(0.43 if hoof else 0.52,data[4]*form[2],0)
	var muzzle := skull+Vector3(build.w,-.19 if hoof else (-.139 if pig else -.089),0)
	# 1,908 more torso triangles and 46 on the neck and jaw respectively.
	var sides := 33 if refined else 10
	Kit._link(s,Vector3(-0.1,-0.025,0),skull,girth*(1.0 if heavy else 1.19),0.18,fur,sides)
	# Carry the brow into a tapered nasal bridge. Share loops from the
	# occiput to the lip rather than crossing a sphere with a tube.
	var skull_width := .161 if hoof else (.221 if bear or cat else .198)
	var bridge := .094 if family=="fox" else (.146 if pig or bear else .114)
	var stop := .172 if cat or bear else (.118 if hoof else .142)
	var drop := muzzle.y-skull.y
	Kit.loft(s,skull,Vector3.RIGHT,[
		Vector4(-.248,-.021,0,0),Vector4(-.151,.008,.176,skull_width*.85),
		Vector4(-.015,.022,.209,skull_width),Vector4(.103,.006,stop,skull_width*.84),
		Vector4(build.w*.72,drop*.53,bridge,bridge*.96),
		Vector4(build.w*.96,drop,.079 if not pig else .101,.081),
		Vector4(build.w+.037,drop,0,0)],fur,15,2)
	Kit._part(s,muzzle,Vector3(0.055,0.081 if pig or hoof else 0.046,0.09),dark)
	jaw.position = skull+Vector3(0.05,-0.173 if hoof else -0.142,0)
	var chin := _surface()
	var length := build.w-.064
	Kit._link(chin,Vector3.ZERO,Vector3(length,drop+.064,0),0.096,0.054,fur.lightened(0.16),sides)
	Kit._part(chin,Vector3(length*.66,(drop+.064)*.66+.04,0),Vector3(length*0.52,0.028,0.065),Color("532e31"))
	for side in [-1,1]:
		var ear := Node3D.new()
		head.add_child(ear)
		ears.append(ear)
		ear.position = skull+Vector3(-0.067,0.16,side*0.14)
		var shell := _surface()
		if bear or (cat and detail!="tuft") or family in ["low","ox"]:
			Kit._part(shell,Vector3.ZERO,Vector3(0.06,0.108,0.077),fur.darkened(0.24))
			Kit._part(shell,Vector3(0.036,0.015,0),Vector3(0.031,0.076,0.05),Color("633c36"))
		else:
			Kit.ear(shell,Vector3.ZERO,Vector3(-0.08,0.21,0.053*side),fur)
		ear.scale = Vector3.ONE*horn_scale
		if hoof:
			ear.rotation.x = side*0.92
			_crown(s,skull,side,detail,horn_scale,family)
		if detail=="tuft":
			for j in 5:
				Kit._link(shell,Vector3(-0.06,0.15,side*0.04),Vector3(-0.13+j*0.011,0.32,side*0.065),0.013,0.001,dark)
		_finish(shell,ear)
		var eye := Node3D.new()
		eyes.append(eye)
		head.add_child(eye)
		eye.position = skull+(Vector3(.108,.034,side*.133) if hoof else Vector3(.133,.033,side*(skull_width*.75)))
		if detail in ["rings","mask","spectacles"]:
			Kit._part(s,eye.position-Vector3(0.033,0,0),Vector3(0.057,0.072,0.065),cream if detail=="spectacles" else dark)
		var iris := _surface()
		Kit._part(iris,Vector3.ZERO,Vector3(.031,.023,.03),dark)
		Kit._part(iris,Vector3(.019,0,side*.015),Vector3.ONE*.015,Color("cf9743"))
		Kit._part(iris,Vector3(.027,0,side*.019),Vector3.ONE*.009,Color("100e0b"))
		Kit._part(iris,Vector3(.032,.006,side*.023),Vector3.ONE*0.005,Color.WHITE,4)
		_finish(iris,eye)
		Kit._part(s,eye.position+Vector3(-0.022,0.035,0),Vector3(0.064,0.016,0.028),fur.darkened(0.16))
		Kit._part(s,muzzle+Vector3(0.049,0,side*0.034),Vector3(0.009,0.017,0.014),Color("080605"),4)
		if family in ["dog","fox","cat","bear"]:
			# Pale cheek fan, dark tear line and short hairs around each eye.
			var cheek := skull+Vector3(.054,-.054,(skull_width-.028)*side)
			var bib := fur.lerp(cream,0.23 if bear else 0.52)
			Kit._part(s,cheek,Vector3(.105,.063,.041),bib,7)
			for k in 26:
				var w := sin(k*8.32+form_id+side)
				var start := cheek+Vector3(0.044*w,0.053-k*0.004,side*0.035)
				var end := start+Vector3(-0.115-0.037*w,-0.042-k*0.0018,side*(0.033+0.014*w))
				Kit.strand(s,start,start+Vector3(-0.052,0,0.042*side),end,0.008,bib.darkened(0.14+0.13*w),Vector3(0.43,-0.14,side).normalized())
			var corner := eye.position+Vector3(0.015,-0.018,side*0.018)
			Kit.strand(s,corner,corner+Vector3(0.027,-0.022,-0.01*side),corner+Vector3(0.066,-0.055,-0.042*side),0.009,dark)
		if not pig and not hoof:
			Kit._link(chin,Vector3(length,-0.04,side*0.045),Vector3(length+0.01,0.04,side*0.055),0.015,0.001,cream)
			for k in 5:
				var start := muzzle+Vector3(-0.06,-0.042+k*0.009,side*0.103)
				Kit.strand(s,start,start+Vector3(0.03,0.02,side*0.08),start+Vector3(-0.09+k*0.029,-0.06+k*0.017,side*0.19),0.002,cream)
		if pig:
			var tusk := muzzle+Vector3(-0.09,-0.06,0.09*side)
			Kit._link(s,tusk,tusk+Vector3(0.07,0.157,0.064*side),0.04,0.002,cream)
		else:
			Kit._part(s,muzzle+Vector3(-0.067,-0.049,0.054*side),Vector3(0.094,0.065,0.069),cream.darkened(0.45 if bear else 0.12))
		for end in [-1,1]:
			var leg := Node3D.new()
			rig.add_child(leg)
			legs.append(leg)
			leg.position = Vector3(end*0.53,0.79,side*girth*0.65)
			var limb := _surface()
			# Half alpha on an opaque coat marks the downward hair axis.
			var limb_fur := Color(fur,0.5)
			var radius := girth*(0.43 if heavy else (0.375 if hoof else 0.46))
			var breadth := radius*(1.72 if end<0 else 1.38)
			var sweep: float = radius*end
			Kit.loft(limb,Vector3.ZERO,Vector3.UP,[
				Vector4(-0.46,0,0,0),Vector4(-0.40,0,radius*0.71,radius*0.67),
				Vector4(-0.30,-sweep*0.18,radius*0.89,radius*0.7),
				Vector4(-0.14,sweep*0.26,breadth,radius*1.03),
				Vector4(0,sweep*0.07,breadth*0.98,radius*1.10),
				Vector4(0.106,sweep*0.32,breadth*0.65,radius*0.62),
				Vector4(0.176,sweep*0.48,0,0)],limb_fur,11,2)
			_finish(limb,leg)
			var shin := Node3D.new()
			leg.add_child(shin)
			shins.append(shin)
			shin.position.y = -0.4
			limb = _surface()
			Kit._part(limb,Vector3.ZERO,Vector3(0.59,0.68,0.54)*radius,limb_fur)
			Kit.loft(limb,Vector3.ZERO,Vector3.UP,[
				Vector4(-0.44,0,0,0),Vector4(-0.40,0,radius*0.42,radius*0.39),
				Vector4(-0.29,sweep*0.09,radius*0.32,radius*0.30),
				Vector4(-0.18,-sweep*0.12,radius*0.46,radius*0.39),
				Vector4(-0.09,sweep*0.05,radius*0.69,radius*0.55),
				Vector4(0,0,radius*0.61,radius*0.61)],limb_fur,9,2)
			_finish(limb,shin)
			var paw := Node3D.new()
			shin.add_child(paw)
			paws.append(paw)
			paw.position.y = -0.4
			if hoof or family=="fox": paw.scale = Vector3(0.77,1.0,0.76)
			limb = _surface()
			var pad := dark if pig or hoof else fur.darkened(0.2)
			Kit._part(limb,Vector3.ZERO,Vector3(.079,.065,.062) if hoof else Vector3(.11 if bear else .093,.061,.081),pad)
			var toes := 2 if pig or hoof else (5 if bear else 4)
			for n in toes:
				var z := (n-(toes-1)*0.5)*(0.063 if pig or hoof else 0.04)
				Kit._part(limb,Vector3(.085-absf(z)*.37,-.022,z),Vector3(0.064-absf(z)*0.28,0.043,0.034 if pig or hoof else 0.024),pad,4)
			_finish(limb,paw)
	_finish(chin,jaw)
	_finish(s,head)

func _crown(s: SurfaceTool, skull: Vector3, side: int, style: String, size_factor: float, family: String):
	var base := skull+Vector3(-0.08,0.17,side*0.09)
	var bone := Color("c4a17a") if family=="deer" else Color("544137")
	var width := 0.045 if family=="deer" else 0.082
	var last := base
	for j in range(1,13):
		var t := j/12.0
		var path := Vector3(-0.23*t,0.45*t,side*0.24*t)
		match style:
			"curl": path = Vector3(-0.21*sin(5*t),0.20*(cos(5*t)-1),side*(0.22*t+0.12*sin(PI*t)))
			"sabre": path = Vector3(-0.59*t*t,0.59*sin(t*1.7),side*t*0.18)
			"hook": path = Vector3(-0.12*pow(t,5),0.35*sin(2*t),side*t*0.09)
			"palm": path = Vector3(-0.21*t,0.42*t*t,side*t*0.66)
			"lyre","hump": path = Vector3(-0.06*t,0.46*t*t,side*0.38*sin(2.0*t))
			"crown": path = Vector3(-0.49*sin(2*t),0.79*t,side*t*0.49)
		var tip := base+path*size_factor
		var radius := width*(1.0-0.92*t)
		if style=="palm": radius += 0.09*sin(t*PI)
		Kit._link(s,last,tip,radius+0.007,radius,bone)
		if (family=="deer" and j in [4,7,10]) or (style=="fork" and j==6):
			Kit._link(s,tip,tip+Vector3(0.14,0.23,side*0.035)*size_factor,0.026,0.002,bone)
		last = tip
