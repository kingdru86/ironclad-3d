extends RefCounted
## Shared raider body. Injury indices on each limb are proximal 1 through distal 3.
const RINGS = preload("res://modules/actor-motion/cut_rings.json")
const SHAPES := ["Necrosis","Gauntness","Bloating","Trauma"]
const PRESETS := [Vector4.ZERO,Vector4(3,0,0,0),Vector4(2,0,0,0),
	Vector4(0,1,0,0),Vector4.ZERO,Vector4(0,0,0,2),Vector4(0,0,3,0),Vector4(0,0,1,0)]
static var skin: ShaderMaterial
static var cap_mesh: ArrayMesh
var body: MeshInstance3D
var rig: Skeleton3D
var tree: AnimationTree
var owner_model: Node3D
var state := "Walk"
var attachments := {}

func install(model: Node3D, appearance: int):
	rig = model.find_children("*","Skeleton3D",true,false)[0]
	rig.reset_bone_poses()
	body = rig.find_children("*","MeshInstance3D",true,false)[0]
	if not skin:
		skin = ShaderMaterial.new()
		skin.shader = preload("res://modules/actor-motion/trauma.gdshader")
		skin.set_shader_parameter("wounds",preload("res://modules/actor-motion/trauma.png"))
		skin.set_shader_parameter("orm_tile",preload("res://modules/actor-motion/skin_orm.png"))
	body.set_surface_override_material(0,skin)
	var style := posmod(appearance,8)
	var weight := float(style)/7.0
	set_layers(Vector4(.6,.76-weight*.54,.46 if style==4 else .0,weight),
		Vector4(.67,.26+.59*weight,.55,.62),Vector4(.66,.28+.4*weight,weight,style*.149))
	owner_model = model
	set_cuts(PRESETS[style])

func set_layers(morph: Vector4, masks: Vector4, surface: Vector4):
	for i in 4:
		body.set_blend_shape_value(body.find_blend_shape_by_name(SHAPES[i]),clampf(morph[i],0,1))
	body.set_instance_shader_parameter("amounts",masks.clampf(0,1))
	body.set_instance_shader_parameter("finish",surface.clampf(0,1))

func set_cuts(values: Vector4):
	var cuts := values.round().clampf(0,3)
	body.set_instance_shader_parameter("cuts",cuts)
	for i in 4:
		if cuts[i]==0:
			if attachments.has(i): attachments[i].hide()
			continue
		var ring: Dictionary = RINGS.data[3*i+int(cuts[i])-1]
		if not attachments.has(i):
			var socket := BoneAttachment3D.new()
			rig.add_child(socket)
			var cap := MeshInstance3D.new()
			if not cap_mesh: cap_mesh = _cap()
			cap.mesh = cap_mesh
			socket.add_child(cap)
			attachments[i] = socket
		var node: BoneAttachment3D = attachments[i]
		node.show()
		node.bone_name = ring.bone
		var rest := rig.get_bone_global_rest(node.bone_idx)
		var center := Vector3(ring.center[0],ring.center[1],ring.center[2])
		var basis := Basis.from_scale(Vector3(ring.radius[0],1,ring.radius[1]))
		node.get_child(0).transform = rest.affine_inverse()*Transform3D(basis,center)
	state = gait(cuts)
	if state!="Walk" and not tree:
		_make_tree(owner_model)
	if tree and tree.active: tree.get("parameters/playback").start(state,true)

static func gait(cuts: Vector4) -> String:
	if cuts.z>0 and cuts.w>0 or cuts.z==1 or cuts.w==1: return "Crawl"
	var side := "L" if cuts.z>0 else "R"
	if cuts.z==2 or cuts.w==2: return "Drag"+side
	if cuts.z==3 or cuts.w==3: return "Limp"+side
	return "Walk"

static func _cap() -> ArrayMesh:
	# 16 sectors, annular cloth, fascia, muscle and a small bone centre.
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radii := [1.045,1.06,1.018,.86,.46,.235,.18,0.]
	var heights := [.024,-.009,-.012,-.006,-.009,-.005,-.014,-.014]
	var tones := ["453c31","6d5943","81443a","69312c","8d4942","c5ac83","ae906a"]
	for j in tones.size():
		s.set_color(Color(tones[j]).srgb_to_linear())
		for i in 16:
			for k in ([0,2,1] if j==6 else [0,2,1,1,2,3]):
				var a: float = TAU*(i+(k>>1))/16.0
				var row: int = j+k%2
				var h: float = heights[row]
				if row==1: h+=.008*sin(5*a)+.004*cos(7*a)
				s.add_vertex(Vector3(cos(a)*radii[row],h,sin(a)*radii[row]))
	s.generate_normals()
	s.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = .79
	s.set_material(mat)
	return s.commit()

func _make_tree(model: Node3D):
	var player := model.get_node("AnimationPlayer") as AnimationPlayer
	var library := AnimationLibrary.new()
	var graph := AnimationNodeStateMachine.new()
	for key in ["Walk","LimpL","LimpR","DragL","DragR","Crawl"]:
		var clip := AnimationNodeAnimation.new()
		if key=="Walk":
			clip.animation = "Walk"
		else:
			library.add_animation(key,_stride(player.get_animation("Walk"),key))
			clip.animation = "injury/"+key
		graph.add_node(key,clip)
	player.add_animation_library("injury",library)
	tree = AnimationTree.new()
	tree.name = "InjuryMotion"
	tree.tree_root = graph
	model.add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = false

func moving(enabled: bool, resting := false):
	if not tree: return
	# Keep the resting crawl low. Stop advancing the stride while stationary.
	var freeze := resting and state=="Crawl"
	var use_graph := (enabled or freeze) and state!="Walk"
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if freeze else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	if tree.active==use_graph: return
	tree.active = use_graph
	if use_graph:
		tree.get("parameters/playback").start(state,true)
		if freeze: tree.advance(0.0)

static func _stride(source: Animation, mode: String) -> Animation:
	var clip := source.duplicate() as Animation
	clip.loop_mode = Animation.LOOP_LINEAR
	var crawl := mode=="Crawl"
	var drag := mode.begins_with("Drag")
	var side := mode.right(1)
	for j in clip.get_track_count():
		var bone := String(clip.track_get_path(j).get_subname(0))
		for k in clip.track_get_key_count(j):
			var wave := sin(TAU*clip.track_get_key_time(j,k)/clip.length)
			if bone=="Pelvis" and clip.track_get_type(j)==Animation.TYPE_POSITION_3D:
				var p: Vector3 = clip.track_get_key_value(j,k)
				p.y = .265+.016*wave if crawl else p.y-(.094 if drag else .05)*absf(wave)
				clip.track_set_key_value(j,k,p)
			if clip.track_get_type(j)!=Animation.TYPE_ROTATION_3D: continue
			var q: Quaternion = clip.track_get_key_value(j,k)
			if crawl:
				var swing := wave*(-1 if bone.begins_with("L") else 1)
				if bone=="Pelvis": q = Quaternion(Vector3.RIGHT,1.37)
				elif bone=="Head": q = Quaternion(Vector3.RIGHT,-.79)
				elif bone in ["LArm","RArm"]: q = Quaternion(Vector3.RIGHT,-1.48+.49*swing)
				elif bone in ["LElbow","RElbow"]: q = Quaternion(Vector3.RIGHT,-1.19-.24*swing)
				elif bone in ["LThigh","RThigh"]: q = Quaternion(Vector3.RIGHT,.21+.08*swing)
			elif bone==side+"Thigh":
				q = q.slerp(Quaternion(Vector3.RIGHT,.47 if drag else .22),.82)
			elif bone=="Chest":
				q *= Quaternion(Vector3.BACK,(-1 if side=="L" else 1)*(.12+.07*wave))
			clip.track_set_key_value(j,k,q)
	return clip
