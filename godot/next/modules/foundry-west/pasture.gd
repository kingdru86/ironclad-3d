extends Node3D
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
	_animal(Vector3(-3,0,-2.4),0.5,Color("9c502d"),true)
	_animal(Vector3(3,0,-1.4),2.55,Color("d0b18a"),true)
	for i in 4:
		_animal(Vector3(-5.4+3.3*i,0,2.3+sin(i*2.0)),i*1.8,CREAM,false)

func _process(delta):
	var cam := get_viewport().get_camera_3d()
	if not cam or cam.global_position.distance_squared_to(global_position)>4900: return
	clock += delta
	for i in necks.size():
		var phase := clock*(0.63+0.044*i)+i*2.2
		necks[i].rotation.z = -smoothstep(-0.62,0.78,sin(phase))*(1.78 if i<2 else 1.19)+0.035*sin(5.0*phase)
		necks[i].rotation.y = 0.16*sin(phase*1.4)

func _animal(at: Vector3, yaw: float, fur: Color, horse: bool):
	var skin := fur if horse else Color("59463d")
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = at
	pivot.rotation.y = yaw
	pivot.scale = Vector3.ONE*(1.0 if horse else 0.56)
	pivot.set_meta("stock","horse" if horse else "sheep")
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	_part(body,Vector3(0,1.16,0),Vector3(0.91,0.425,0.375) if horse else Vector3(0.96,0.56,0.5),fur)
	for side in [-1,1]:
		for end in [-1,1]:
			var hip := Vector3(end*0.55,1.13,side*0.19)
			var knee := hip+Vector3(-0.12 if end<0 else 0.04,-0.59,0)
			var foot := Vector3(hip.x+0.065*side,0.12,hip.z)
			_part(body,hip,Vector3(0.31,0.46,0.21),fur)
			_link(body,hip,knee,0.19,0.081,skin)
			_link(body,knee,foot,0.085,0.06,DARK if horse else skin)
			_part(body,foot,Vector3(0.086,0.09,0.076),CREAM if side==end else skin)
			_part(body,foot+Vector3(0.024,-0.065,0),Vector3(0.106,0.065,0.093),DARK)
	if horse:
		_link(body,Vector3(-0.74,1.43,0),Vector3(-1.02,1.1,0),0.09,0.115,DARK)
		_link(body,Vector3(-1.02,1.1,0),Vector3(-1.12,0.28,0),0.125,0.046,DARK)
	else:
		for i in 36:
			var a := TAU*(i%9)/9
			_part(body,Vector3(-0.57+0.38*floori(i/9.0),1.16+0.397*sin(a+0.19*i),0.34*cos(a+0.19*i)),Vector3(0.305,0.21,0.215),fur)
	_finish(body,pivot)
	var neck := Node3D.new()
	pivot.add_child(neck)
	neck.position = Vector3(0.49,1.16,0)
	necks.append(neck)
	var head := SurfaceTool.new()
	head.begin(Mesh.PRIMITIVE_TRIANGLES)
	var poll := Vector3(0.52,0.76,0) if horse else Vector3(0.58,0.37,0)
	var nose := poll+Vector3(0.42,-0.33,0)
	_link(head,Vector3.ZERO,poll,0.34,0.17,skin)
	if horse:
		_link(head,Vector3(-0.084,0.28,0),poll+Vector3(-0.11,0.06,0),0.13,0.079,DARK)
	_part(head,poll,Vector3(0.226,0.245,0.169),skin)
	_link(head,poll,nose,0.18,0.119,skin)
	_part(head,nose,Vector3(0.16,0.119,0.136),Color("473538"))
	for side in [-1,1]:
		var ear := poll+Vector3(-0.04,0.14,side*0.084)
		_link(head,ear,ear+Vector3(0.045,0.24 if horse else -0.06,side*(0.072 if horse else 0.26)),0.071,0.012,skin)
		_part(head,poll+Vector3(0.123,0.018,side*0.143),Vector3(0.045,0.032,0.024),Color("110f0e"))
		_part(head,nose+Vector3(0.086,0.02,side*0.106),Vector3(0.041,0.026,0.019),DARK)
	_finish(head,neck)

func _finish(s: SurfaceTool, parent: Node3D):
	var part := MeshInstance3D.new()
	part.mesh = s.commit()
	part.material_override = coat
	part.visibility_range_end = 73
	parent.add_child(part)

# Closed elliptical sections with smooth normals, merged into each animated part.
func _part(s: SurfaceTool,p: Vector3,r: Vector3,c: Color):
	for j in 6:
		var a := PI*j/6
		var b := PI*(j+1)/6
		_ring(s,p+Vector3.UP*r.y*cos(a),p+Vector3.UP*r.y*cos(b),Vector3.RIGHT*r.x,Vector3.BACK*r.z,sin(a),sin(b),c,p,r)

func _link(s: SurfaceTool,a: Vector3,b: Vector3,r: float,t: float,c: Color):
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.BACK).normalized()
	_ring(s,a,b,u,axis.cross(u),r,t,c,Vector3.ZERO,Vector3.ZERO)

func _ring(s: SurfaceTool,a: Vector3,b: Vector3,u: Vector3,v: Vector3,r: float,t: float,c: Color,center: Vector3,radii: Vector3):
	s.set_color(c.srgb_to_linear())
	for i in 10:
		var angle := TAU*i/10
		var d := u*cos(angle)+v*sin(angle)
		var e := u*cos(angle+TAU/10)+v*sin(angle+TAU/10)
		for k in [0,1,2,2,1,3]:
			var radial := d if k<2 else e
			var p := a+radial*r if k%2==0 else b+radial*t
			var n := radial if radii==Vector3.ZERO else (p-center)/(radii*radii)
			s.set_normal(n.normalized())
			s.add_vertex(p)
