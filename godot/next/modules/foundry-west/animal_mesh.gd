extends RefCounted

# Closed elliptical sections with smooth normals, merged into each animated part.
static func _part(s: SurfaceTool,p: Vector3,r: Vector3,c: Color):
	for j in 6:
		var a := PI*j/6
		var b := PI*(j+1)/6
		_ring(s,p+Vector3.UP*r.y*cos(a),p+Vector3.UP*r.y*cos(b),Vector3.RIGHT*r.x,Vector3.BACK*r.z,sin(a),sin(b),c,p,r)

static func _link(s: SurfaceTool,a: Vector3,b: Vector3,r: float,t: float,c: Color):
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.z)>0.95 else Vector3.BACK).normalized()
	_ring(s,a,b,u,axis.cross(u),r,t,c,Vector3.ZERO,Vector3.ZERO)

static func _ring(s: SurfaceTool,a: Vector3,b: Vector3,u: Vector3,v: Vector3,r: float,t: float,c: Color,center: Vector3,radii: Vector3):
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
