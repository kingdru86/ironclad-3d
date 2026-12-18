extends RefCounted

# Closed elliptical sections with smooth normals, merged into each animated part.
static func _part(s: SurfaceTool,p: Vector3,r: Vector3,c: Color, steps := 6):
	for j in steps:
		var a := PI*j/steps
		var b := PI*(j+1)/steps
		_ring(s,p+Vector3.UP*r.y*cos(a),p+Vector3.UP*r.y*cos(b),Vector3.RIGHT*r.x,Vector3.BACK*r.z,sin(a),sin(b),c,p,r,steps*2-2)

static func _link(s: SurfaceTool,a: Vector3,b: Vector3,r: float,t: float,c: Color):
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.z)>0.95 else Vector3.BACK).normalized()
	_ring(s,a,b,u,axis.cross(u),r,t,c,Vector3.ZERO,Vector3.ZERO)

static func _ring(s: SurfaceTool,a: Vector3,b: Vector3,u: Vector3,v: Vector3,r: float,t: float,c: Color,center: Vector3,radii: Vector3, count := 10):
	s.set_color(c.srgb_to_linear())
	for i in count:
		var angle := TAU*i/count
		var d := u*cos(angle)+v*sin(angle)
		var e := u*cos(angle+TAU/count)+v*sin(angle+TAU/count)
		for k in [0,1,2,2,1,3]:
			var radial := d if k<2 else e
			var p := a+radial*r if k%2==0 else b+radial*t
			var n := radial if radii==Vector3.ZERO else (p-center)/(radii*radii)
			s.set_normal(n.normalized())
			s.add_vertex(p)

# Smooth longitudinal profiles. A station stores distance along the axis,
# vertical offset, half depth and half width. Reuse vertices at every seam.
static func loft(s: SurfaceTool, origin: Vector3, axis: Vector3, stations: Array, color: Color, sides := 18, steps := 3, fleece := false):
	var lateral := Vector3.RIGHT if absf(axis.z)>0.99 else Vector3.BACK
	var up := lateral.cross(axis).normalized()
	var points := PackedVector3Array()
	var rings := (stations.size()-1)*steps+1
	for j in rings:
		var index := mini(j/steps,stations.size()-2)
		var a: Vector4 = stations[index]
		var b: Vector4 = stations[index+1]
		var q := a.cubic_interpolate(b,stations[maxi(index-1,0)],stations[mini(index+2,stations.size()-1)],float(j)/steps-index)
		for i in sides:
			var angle := TAU*i/sides
			var wobble := 1.0
			if fleece:
				wobble += 0.034*sin(q.x*22+angle*7)+0.025*cos(angle*9-13*q.x)
			points.append(origin+axis*q.x+up*(q.y+maxf(0.0,q.z)*cos(angle)*wobble)+lateral*maxf(q.w,0.0)*sin(angle)*wobble)
	var normals := PackedVector3Array()
	for j in rings:
		for i in sides:
			var tangent := points[j*sides+(i+1)%sides]-points[j*sides+(i+sides-1)%sides]
			var along := points[mini(j+1,rings-1)*sides+i]-points[maxi(j-1,0)*sides+i]
			var n := tangent.cross(along).normalized()
			if j==0 or j==rings-1: n = axis if j>0 else -axis
			normals.append(n)
	s.set_color(color.srgb_to_linear())
	for j in rings-1:
		for i in sides:
			var a := j*sides+i
			var b := j*sides+(i+1)%sides
			var faces := [a,a+sides,b,b,a+sides,b+sides]
			if j==0: faces = [b,a+sides,b+sides]
			elif j==rings-2: faces = [a,a+sides,b]
			for k in faces:
				s.set_normal(normals[k])
				s.add_vertex(points[k])
