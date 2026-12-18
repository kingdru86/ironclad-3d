extends Node3D
const MeshKit = preload("res://modules/foundry-west/animal_mesh.gd")
## Local ambient stock. Short walking circuits keep the horse clear of the fence.
var mount: Node3D
var motion: AnimationPlayer
var routine_index := 0
const ROUTINE := ["Idle", "Graze", "Swish", "Walk", "Alert", "Paw", "Walk", "Graze"]
var leg := 0
var elapsed := 0.0
const POINTS := [Vector3(-3,0,-2.4),Vector3(-1,0,-1),Vector3(-3,0,-0.45),Vector3(-4.35,0,-1.85)]
const Detail = preload("res://modules/foundry-west/detailing.gd")
const Geometry = preload("res://modules/foundry-west/geometry.gd")
const S = Geometry.Surface
const DARK := Color("21191b")
const CREAM := Color("f5e4c4")
const CENTER := Vector3(-24,0,56)
var necks: Array[Node3D] = []
var hides: Array[ShaderMaterial] = []
var horse_hide: ShaderMaterial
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
	"sheep":[-5.3,2.1,1.8,"f0e6d2",0.49,0.58,0.37,1.19],
	"cow":[0,3,1.6,"e7d9bb",0.93,0.52,0.38,1.25],
	"goat":[-2.7,3,0.8,"b68454",0.58,0.52,0.54,1.5],
	"pig":[5.4,2.8,2.1,"cf8f80",0.56,0.38,0.19,0.79],
	"alpaca":[3,2.8,1.3,"d6ae74",0.60,0.32,1.07,1.82],
	"rabbit":[-5.6,-3.7,0.8,"c6a387",0.21,0.36,0.36,0.62],
	"dog":[0,-4.7,1.3,"b3733c",0.41,0.41,0.55,0.32],
	"cat":[5.6,-4.6,2.1,"87796c",0.19,0.36,0.43,0.26]
}

func _process(delta):
	var cam := get_viewport().get_camera_3d()
	var nearby := cam != null and cam.global_position.distance_squared_to(global_position) <= 4900
	if motion:
		motion.active = nearby
		mount.visible = nearby
	if not nearby: return
	if motion: _advance_horse(delta)
	clock += delta
	for i in necks.size():
		var phase := clock*(0.63+0.044*i)+i*2.2
		necks[i].rotation.z = -smoothstep(-0.62,0.78,sin(phase))*float(necks[i].get_meta("bend"))+0.035*sin(5.0*phase)
		necks[i].rotation.y = 0.16*sin(phase*1.4)
		hides[i].set_shader_parameter("effort",Vector3(sin(phase*3.1),0.38*sin(phase),0.27*cos(phase)))
	if horse_hide:
		var step := motion.current_animation_position*TAU/maxf(0.01,motion.current_animation_length)
		var load := sin(step) if motion.current_animation=="Walk" else 0.16*sin(clock)
		horse_hide.set_shader_parameter("effort",Vector3(sin(clock*1.6),load,-load))

func _animal(kind: String, spec: Array, infected := false, injury := -1):
	var horse := kind in ["horse","donkey"]
	var fur := Color(spec[3])
	var skin := Color("695449") if kind=="sheep" else fur
	var pig := kind=="pig"
	var sheep := kind=="sheep"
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
	if kind == "horse":
		mount = pivot
		mount.rotation.y += PI * 0.5
		var rig = preload("res://modules/foundry-west/BayHorse.glb").instantiate()
		mount.add_child(rig)
		preload("res://scripts/mesh_detail.gd").imported(rig,"large")
		if not infected:
			var part: MeshInstance3D = rig.find_children("*","MeshInstance3D",true,false)[0]
			var source := part.get_active_material(0) as StandardMaterial3D
			horse_hide = ShaderMaterial.new()
			horse_hide.shader = preload("res://modules/foundry-west/horse.gdshader")
			horse_hide.set_shader_parameter("coat",source.albedo_texture)
			horse_hide.set_shader_parameter("fibres",source.normal_texture)
			horse_hide.set_shader_parameter("orm",source.roughness_texture)
			part.set_surface_override_material(0,horse_hide)
		motion = rig.get_node("AnimationPlayer")
		motion.get_animation("Walk").loop_mode = Animation.LOOP_LINEAR
		motion.play("Idle")
		return
	var body := SurfaceTool.new()
	body.set_meta("recipe",[])
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rounded rump, tucked flank, rib cage, withers and brisket.
	# Rib depth, width, lumbar tuck and shoulder rise in local shoulder units.
	var profile: Vector4 = {
		"cow": Vector4(.525,.425,.018,.062),
		"goat": Vector4(.411,.32,.073,.055),
		"alpaca": Vector4(.464,.37,.044,.033),
		"rabbit": Vector4(.562,.413,.026,-.104),
		"donkey": Vector4(.438,.353,.055,.061),
		"dog": Vector4(.422,.304,.131,.056),
		"cat": Vector4(.329,.258,.083,-.027)
	}.get(kind,Vector4(.54,.42,.015,0))
	var belly := profile.x
	var girth := profile.y
	var wool := kind=="alpaca"
	var tuck := profile.z
	var bottom := -0.045 if kind=="rabbit" else 0.0
	if pig:
		MeshKit.loft(body,Vector3.UP*1.1,Vector3.RIGHT,[
			Vector4(-1.0,0.06,0,0),Vector4(-0.89,0.04,0.442,0.321),
			Vector4(-0.65,0,0.605,0.458),Vector4(-0.26,-0.018,0.627,0.48),
			Vector4(0.12,-0.047,0.639,0.483),Vector4(0.52,0.01,0.608,0.45),
			Vector4(0.76,0.06,0.434,0.342),Vector4(0.922,0.04,0,0)],fur,20,3)
	elif sheep:
		MeshKit.loft(body,Vector3.UP*1.15,Vector3.RIGHT,[
			Vector4(-1.02,.013,0,0),Vector4(-.91,-.015,.399,.326),
			Vector4(-.65,.017,.526,.405),Vector4(-.29,.014,.504,.392),
			Vector4(.145,-.032,.564,.45),Vector4(.49,.022,.54,.402),
			Vector4(.73,.068,.408,.331),Vector4(.91,.145,0,0)],fur,26,5,true)
	else:
		MeshKit.loft(body,Vector3.UP*1.16,Vector3.RIGHT,[
			Vector4(-0.965,0.01,0,0),Vector4(-0.86,0.025,belly*0.71,girth*0.77),
			Vector4(-0.62,0.02,belly*1.05,girth*1.08),Vector4(-0.33,tuck*0.5,belly-tuck*0.87,girth*0.92),
			Vector4(0,bottom-0.016,belly,girth),Vector4(0.32,bottom-0.035,belly*1.06,girth*1.07),
			Vector4(0.54,profile.w,belly*1.055,girth*0.96),Vector4(0.77,-0.024,belly*0.91,girth*0.71),
			Vector4(0.91,-0.043,0,0)],fur,28 if wool else 20,5 if wool else 3,wool)
	for side in [-1,1]:
		for end in [-1,1]:
			var hip := Vector3(end*0.55,1.13,side*(0.148 if pet else 0.17))
			var knee := hip+Vector3(-0.12 if end<0 else 0.04,-0.59,0)
			var foot := Vector3(hip.x+0.065*side,0.12,hip.z)
			var haunch := (0.254 if end<0 else 0.21)*(1.12 if stocky else 0.94)
			var width := (0.21 if stocky else 0.159) if end<0 else (0.19 if stocky else 0.151)
			var bend := hip.x-knee.x
			if pig or sheep:
				knee.x = hip.x+(-0.082 if end<0 else 0.015)
				bend = hip.x-knee.x
				foot.x = hip.x+0.018+side*0.032
				foot.z = side*0.224
				haunch *= 1.12 if pig else 0.82
				width *= 1.06 if pig else 0.74
			var cut: bool = (injury==1 and side==1 and end<0) or (injury==2 and side<0 and end>0)
			var stations := [
				Vector4(0.075,hip.x-foot.x,0.041,0.044),
				Vector4(0.17,hip.x-foot.x,0.077,0.071),
				Vector4(0.39,bend*0.6,0.054,0.052),
				Vector4(0.53,bend,0.09,0.072),
				Vector4(0.65,bend*0.59,0.093,0.09),
				Vector4(0.86,-bend*0.47,haunch*0.82,width*0.87),
				Vector4(1.11,bend*0.19,haunch,width),
				Vector4(1.34,-bend*0.64,haunch*0.73,width*0.83),
				Vector4(1.48,0,0,0)]
			if pig or sheep:
				var hock := 0.086 if pig else 0.057
				stations[0] = Vector4(0.052,-0.018,0.036,0.032)
				stations[1] = Vector4(0.15,-0.018,hock,hock)
				stations[2] = Vector4(0.29,bend*0.61,hock*0.85,hock*0.87)
				stations[3] = Vector4(0.44,bend,hock*1.25,hock*1.17)
			# Olecranon and hock are on opposite sides of the weight line.
			# The loft along Y uses local -X for section displacement.
			var offset := foot.x-hip.x
			stations[0].y = -offset
			stations[1].y = -offset+.029
			stations[2].y = -offset*.62+(.088 if end<0 else -.012)
			stations[3].y = .098 if end<0 else -.009
			stations[4].y = .032 if end<0 else .006
			stations[5].y = -.051 if end<0 else .031
			if cut:
				stations = stations.slice(2 if injury==1 else 4)
				var joint: Vector4 = stations[0]
				MeshKit._part(body,Vector3(hip.x-joint.y,joint.x,foot.z),Vector3.ONE*joint.z,Color("611919"))
			MeshKit.loft(body,Vector3(hip.x,0,foot.z),Vector3.UP,stations,Color(skin,0.5),12,2)
			if cut: continue
			if pig or sheep or kind in ["cow","goat"]:
				for toe in [-1,1]:
					var half_width := 0.045 if pig or kind=="cow" else 0.035
					MeshKit._part(body,foot+Vector3(.029,-.058,toe*half_width),Vector3(.096,.062,half_width*.93),Color("70534b") if pig else DARK,5)
				continue
			if pet:
				MeshKit._part(body,foot+Vector3(0.068,-0.03,0),Vector3(0.146,0.091,0.092),skin.lightened(.085))
				continue
			MeshKit._part(body,foot,Vector3(0.086,0.09,0.076),CREAM if side==end else skin)
			MeshKit._part(body,foot+Vector3(0.024,-0.065,0),Vector3(0.106,0.065,0.093),DARK)
	if horse:
		MeshKit._link(body,Vector3(-0.74,1.43,0),Vector3(-1.02,1.1,0),0.09,0.115,DARK)
		MeshKit._link(body,Vector3(-1.02,1.1,0),Vector3(-1.12,0.28,0),0.125,0.046,DARK)
	if kind=="cow":
		MeshKit._link(body,Vector3(-0.81,1.38,0),Vector3(-1.03,0.47,0),0.048,0.03,fur)
		MeshKit._part(body,Vector3(-1.03,0.43,0),Vector3(0.065,0.17,0.057),DARK)
	elif kind=="pig":
		var last := Vector3(-0.88,1.38,0)
		for j in 12:
			var point := Vector3(-1.068-0.103*sin(j*0.77),1.46+0.132*cos(j*0.77),j*0.008)
			MeshKit._link(body,last,point,0.022,0.022,fur)
			last = point
	elif sheep:
		MeshKit._part(body,Vector3(-0.931,1.22,0),Vector3(0.112,0.214,0.106),fur,6)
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
	head.set_meta("recipe",[])
	head.begin(Mesh.PRIMITIVE_TRIANGLES)
	var poll := Vector3(spec[5],spec[6],0)
	var nose := poll+Vector3(0.42,-0.33,0)
	if pet or kind=="alpaca": nose = poll+Vector3(0.32 if kind=="dog" else 0.21,-0.12,0)
	if pig:
		poll = Vector3(0.433,0.015,0)
		nose = poll+Vector3(0.409,-0.107,0)
	if kind=="cow": nose = poll+Vector3(0.31,-0.35,0)
	if sheep:
		poll = Vector3(0.525,0.466,0)
		nose = poll+Vector3(0.325,-0.302,0)
	var broad := pet or pig or kind=="cow"
	if pet or kind=="cow":
		MeshKit._part(head,poll,Vector3(0.26,0.258,0.209),skin,10)
	if kind=="dog":
		MeshKit._link(head,poll*0.54,poll*0.72,0.292,0.28,Color("943223"))
	if pig or sheep:
		_farm_head(head,pig,poll,nose,skin,fur)
	else:
		var reach := poll.length()
		MeshKit.loft(head,Vector3.ZERO,poll.normalized(),[
			Vector4(-0.18,0,0,0),Vector4(0,0,0.336,0.293),
			Vector4(0.36*reach,0.016,0.31,0.238),
			Vector4(0.72*reach,0.034,0.228,0.162),
			Vector4(reach,0,0.151,0.126),Vector4(reach+0.11,0,0,0)],skin)
	if horse:
		MeshKit._link(head,Vector3(-0.084,0.28,0),poll+Vector3(-0.11,0.06,0),0.13,0.079,DARK)
		for j in 64:
			var t := j/64.0
			var root := poll*(0.24+0.77*t)+Vector3(-0.132,0.057,0.047*sin(j*3.8))
			var crest := root+Vector3(-0.143,0.126,0.088+0.047*sin(j))
			var end := root+Vector3(-0.096,-0.13-0.057*sin(j*2.1),0.25-0.081*t)
			MeshKit.strand(head,root,crest,end,0.023,DARK.lightened(0.045*sin(j)*sin(j)))
		for j in 19:
			var root := poll+Vector3(0,0.211,0.062*sin(j))
			MeshKit.strand(head,root,root+Vector3(0.2,0.11,0),poll+Vector3(0.212,0.07+0.059*sin(3.1*j),0.084*sin(j)),0.016,DARK)
	if not pig and not sheep:
		MeshKit._part(head,poll,Vector3(0.226,0.245,0.169),skin,10)
	if kind=="goat":
		MeshKit._link(head,nose,nose+Vector3(-0.04,-0.32,0),0.084,0.01,DARK)
	if horse:
		# Narrow star and blaze, tapering from forehead to nose.
		MeshKit._part(head,poll+Vector3(0.199,0.081,0),Vector3(0.032,0.065,0.046),CREAM)
		MeshKit._link(head,poll+Vector3(0.207,0.046,0),nose+Vector3(0.072,0.091,0),0.029,0.012,CREAM)
	if not pig and not sheep:
		var jaw := nose-poll
		MeshKit.loft(head,poll,jaw.normalized(),[
			Vector4(-0.12,0,0,0),Vector4(0,0,0.21,0.169),
			Vector4(0.37*jaw.length(),-0.015,0.207,0.175),
			Vector4(0.74*jaw.length(),0.004,0.152,0.122),
			Vector4(jaw.length(),0,0.094,0.095),Vector4(jaw.length()+0.063,0,0,0)],skin)
	if pet:
		MeshKit._part(head,nose,Vector3(.137,.087,.127) if kind=="dog" else Vector3(.091,.076,.113),skin.lightened(.19))
		MeshKit._part(head,nose+Vector3(.134 if kind=="dog" else .085,.043,0),Vector3(.047,.035,.054) if kind=="dog" else Vector3(.028,.023,.035),DARK if kind=="dog" else Color("995f54"))
	elif kind=="cow":
		MeshKit._part(head,nose,Vector3(0.158,0.122,0.159),Color("ce9285"))
	elif not pig and not sheep:
		MeshKit._part(head,nose,Vector3(0.114,0.103,0.112),Color("473538"),10)
	for side in [-1,1]:
		var ear := poll+Vector3(-0.04,0.14,side*0.084)
		if broad: ear = poll+Vector3(-0.03,0.158,side*0.133)
		var height := 0.24 if horse or pet or kind=="alpaca" else -0.06
		if kind=="dog":
			MeshKit._part(head,poll+Vector3(-0.07,0.022,side*0.2),Vector3(0.142,0.267,0.074),DARK)
			height = -0.17
		if pig: ear = poll+Vector3(-0.089,0.193,side*0.17)
		if sheep: ear = poll+Vector3(-0.069,0.071,side*0.142)
		if kind=="donkey": height=0.44
		if kind=="rabbit": height=0.81
		var tip := ear+Vector3(-0.14 if height>0.3 else 0.045,height,side*(0.09 if height>0 else 0.26))
		if pig: tip = poll+Vector3(.168,.348+side*.023,side*.385)
		if sheep: tip = poll+Vector3(-.157,.017+side*.048,side*.467)
		MeshKit.ear(head,ear-Vector3.UP*0.049,tip,skin)
		if kind in ["cow","goat"]:
			var horn := poll+Vector3(-0.04,0.17,side*0.09)
			var joint := horn+Vector3(-0.072,0.18,side*0.14)
			MeshKit._link(head,horn,joint,0.075,0.044,CREAM)
			MeshKit._link(head,joint,joint+Vector3(-0.19,0.18,0) if kind=="goat" else joint+Vector3(0.1,0.1,side*0.18),0.044,0.003,CREAM)
		if horse or kind in ["cow","goat"]:
			for j in 9:
				var lip := nose+Vector3(0.11,-0.013-j*0.006,side*0.087)
				MeshKit.strand(head,lip,lip+Vector3(0.04,0.005,side*0.043),lip+Vector3(0.08+0.018*sin(j),-0.006*j,side*0.071),0.0016,Color("b19776"))
		if kind in ["cat","rabbit"]:
			for j in [-1,0,1]:
				MeshKit._link(head,nose+Vector3(0.08,0,side*0.1),nose+Vector3(0.16,0.05*j,side*0.44),0.006,0.002,CREAM)
		var eye := poll+(Vector3(0.159,0.034,side*0.164) if broad else Vector3(0.123,0.018,side*0.143))
		if pig: eye = poll+Vector3(0.173,0.048,side*0.230)
		if sheep: eye = poll+Vector3(0.130,0.012,side*0.157)
		var out := Vector3(0.56 if broad else 0.33,0,side*0.83).normalized()
		var iris := Color("ac934a") if kind=="cat" else Color("644126")
		MeshKit._part(head,eye-out*0.009,Vector3(.051,.034,.034),skin.darkened(0.2),8)
		if injury==0 and side<0:
			MeshKit._part(head,eye,Vector3(0.055,0.043,0.042),Color("31090a"))
			continue
		MeshKit._part(head,eye,Vector3(.039,.026,.030),Color("19120e"),9)
		MeshKit._part(head,eye+out*.021,Vector3(.023,.019,.016),iris)
		var pupil := Vector3(0.009,0.022,0.01) if kind=="cat" else Vector3(0.024,0.013,0.014)
		if sheep: pupil = Vector3(0.027,0.006,0.01)
		MeshKit._part(head,eye+out*.03,pupil*.85,Color.MAGENTA if infected else Color("08070a"))
		MeshKit._part(head,eye+out*.039+Vector3(0.004,0.011,0),Vector3.ONE*0.006,Color.WHITE)
		for j in 6:
			var root := eye+Vector3(-0.036+j*0.012,0.027,side*0.017)
			MeshKit.strand(head,root,root+out*0.02,root+out*0.025+Vector3(-0.015,0.009,0),0.002,DARK)
		if not pet and not pig and not sheep:
			var nostril := Vector3(0.12,0.015,side*0.092) if kind=="cow" else Vector3(0.086,0.02,side*0.106)
			MeshKit._part(head,nose+nostril,Vector3(0.041,0.026,0.029),DARK)
	if kind=="cow":
		MeshKit._link(head,poll*0.41,poll*0.56,0.31,0.29,Color("613927"))
		MeshKit._part(head,poll*0.52+Vector3.DOWN*0.36,Vector3(0.083,0.106,0.09),Color("b58b42"))
	_finish(head,neck)
	var detail = preload("res://modules/foundry-west/animal_detail.gd").new()
	detail.attach(pivot,1.5*float(spec[4]),"")


# Domestic profiles use the existing neck pivot, coat and LOD recipes.
func _farm_head(head: SurfaceTool, pig: bool, poll: Vector3, nose: Vector3, skin: Color, fur: Color):
	var reach := poll.length()
	MeshKit.loft(head,Vector3.ZERO,poll.normalized(),[
		Vector4(-0.15,0,0,0),Vector4(0,0,0.37,0.30),
		Vector4(0.48*reach,0,0.34,0.28),Vector4(0.84*reach,-0.02,0.255,0.226),
		Vector4(reach+0.08,-0.03,0,0)],fur,16,2,not pig)
	if pig:
		# A fleshy jowl tapers into a short nasal bridge and a flat rooting disc.
		MeshKit.loft(head,poll,Vector3.RIGHT,[
			Vector4(-0.31,0,0,0),Vector4(-0.13,-0.03,0.32,0.304),
			Vector4(0.045,-0.06,0.35,0.314),Vector4(0.18,-0.095,0.279,0.255),
			Vector4(0.28,-0.124,0.192,0.183),Vector4(0.39,-0.11,0.153,0.151),
			Vector4(0.43,-0.11,0,0)],skin,18,3)
		MeshKit.loft(head,nose,Vector3.RIGHT,[
			Vector4(-0.074,0,0,0),Vector4(-0.041,0,0.155,0.17),
			Vector4(0.014,0,0.16,0.177),Vector4(0.043,0,0.138,0.15),
			Vector4(0.052,0,0,0)],Color(Color("d87f7a"),0.85),16,2)
		for side in [-1,1]:
			MeshKit._part(head,nose+Vector3(0.046,0.013,side*0.073),Vector3(0.012,0.057,0.036),Color("492629"),7)
			var corner := poll+Vector3(0.15,-0.218,side*0.225)
			MeshKit._link(head,corner,nose+Vector3(-0.04,-0.148,side*0.094),0.011,0.007,Color("8c4d47"),6)
	else:
		# A long convex bridge, woolly poll and divided upper lip.
		MeshKit.loft(head,poll,(nose-poll).normalized(),[
			Vector4(-0.24,0,0,0),Vector4(-0.1,0,0.224,0.174),
			Vector4(0.08,0.015,0.223,0.192),Vector4(0.235,0.016,0.175,0.15),
			Vector4(0.395,0.015,0.121,0.109),Vector4(0.50,0,0,0)],skin,16,3)
		MeshKit._part(head,poll+Vector3(-0.065,0.128,0),Vector3(.204,.117,.186),fur,9)
		for side in [-1,1]:
			MeshKit._part(head,nose+Vector3(0,-0.028,side*0.047),Vector3(0.081,0.061,0.061),Color("755c55"))
			MeshKit._part(head,nose+Vector3(0.044,0.038,side*0.035),Vector3(0.055,0.046,0.054),Color("483a38"))
			MeshKit._part(head,nose+Vector3(0.081,0.049,side*0.051),Vector3(0.017,0.017,0.03),DARK,5)


func _finish(s: SurfaceTool, parent: Node3D):
	var part := MeshInstance3D.new()
	s.index()
	part.mesh = s.commit()
	part.set_meta("recipe",s.get_meta("recipe"))
	part.material_override = coat
	if parent not in necks:
		part.material_override = coat.duplicate()
		hides.append(part.material_override)
		part.material_override.set_shader_parameter("chest_height",1.16)
		part.material_override.set_shader_parameter("torso",true)
		part.material_override.set_shader_parameter("dark_legs",parent.get_meta("stock") in ["horse","donkey"])
	if parent in necks and coat.get_shader_parameter("pattern") in [2,3]:
		part.material_override = coat.duplicate()
		part.material_override.set_shader_parameter("pattern",0)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	part.visibility_range_end = 73
	parent.add_child(part)


func _advance_horse(delta: float) -> void:
	elapsed += delta
	if ROUTINE[routine_index] == "Walk":
		var goal: Vector3 = POINTS[(leg + 1) % POINTS.size()]
		var offset := goal - mount.position
		var angle := atan2(offset.x, offset.z)
		mount.rotation.y = rotate_toward(mount.rotation.y, angle, delta * 2.6)
		var aligned := absf(angle_difference(mount.rotation.y, angle)) < 0.16
		motion.speed_scale = 0.9 if aligned else 0.35
		if aligned:
			mount.position = mount.position.move_toward(goal, delta * 1.03)
		if mount.position.distance_to(goal) > 0.015:
			return
		leg = (leg + 1) % POINTS.size()
	elif elapsed < motion.get_animation(ROUTINE[routine_index]).length - 0.12:
		return
	elapsed = 0.0
	routine_index = (routine_index + 1) % ROUTINE.size()
	motion.speed_scale = 1.0
	motion.play(ROUTINE[routine_index], 0.18)
