extends RefCounted

static func density(s: SurfaceTool) -> float:
	return float(s.get_meta("density",1.0))

# Closed elliptical sections with smooth normals, merged into each animated part.
static func _part(s: SurfaceTool,p: Vector3,r: Vector3,c: Color, steps := 6):
	if s.has_meta("recipe"): s.get_meta("recipe").append([_part, p, r, c, steps])
	steps = maxi(3,roundi(steps*density(s)))
	for j in steps:
		var a := PI*j/steps
		var b := PI*(j+1)/steps
		_ring(s,p+Vector3.UP*r.y*cos(a),p+Vector3.UP*r.y*cos(b),Vector3.RIGHT*r.x,Vector3.BACK*r.z,sin(a),sin(b),c,p,r,steps*2-2)

static func _link(s: SurfaceTool,a: Vector3,b: Vector3,r: float,t: float,c: Color, sides := 10):
	if s.has_meta("recipe"): s.get_meta("recipe").append([_link, a, b, r, t, c, sides])
	sides = maxi(4,roundi(sides*density(s)))
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.z)>0.95 else Vector3.BACK).normalized()
	_ring(s,a,b,u,axis.cross(u),r,t,c,Vector3.ZERO,Vector3.ZERO,sides)

static func _ring(s: SurfaceTool,a: Vector3,b: Vector3,u: Vector3,v: Vector3,r: float,t: float,c: Color,center: Vector3,radii: Vector3, count := 10):
	s.set_color(c.srgb_to_linear())
	# Skip collapsed triangles at sphere poles and tapered tips in the
	# close-up mesh. Preserve legacy vertex counts for the base recipes.
	var indices := [0,1,2,2,1,3]
	if s.has_meta("close_up"):
		if is_zero_approx(r): indices = [2,1,3]
		elif is_zero_approx(t): indices = [0,1,2]
	for i in count:
		var angle := TAU*i/count
		var d := u*cos(angle)+v*sin(angle)
		var e := u*cos(angle+TAU/count)+v*sin(angle+TAU/count)
		for k in indices:
			var radial := d if k<2 else e
			var p := a+radial*r if k%2==0 else b+radial*t
			var n := radial if radii==Vector3.ZERO else (p-center)/(radii*radii)
			s.set_normal(n.normalized())
			s.add_vertex(p)

# Smooth longitudinal profiles. A station stores distance along the axis,
# vertical offset, half depth and half width. Reuse vertices at every seam.
static func loft(s: SurfaceTool, origin: Vector3, axis: Vector3, stations: Array, color: Color, sides := 18, steps := 3, fleece := false):
	if s.has_meta("recipe"): s.get_meta("recipe").append([loft, origin, axis, stations, color, sides, steps, fleece])
	sides = maxi(5,roundi(sides*density(s)))
	steps = maxi(1,roundi(steps*density(s)))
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
				# Break up the lower hem while keeping a quiet dorsal silhouette.
				var hem := 0.5-0.5*cos(angle)
				var fall := q.x*16.0+sin(angle*3.0)*0.76
				wobble += (.010+.019*hem)*sin(fall+angle*4.0)+.009*cos(angle*6.0-9.0*q.x)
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

# A folded pinna with a concave inner face, a rolled rim and a convex back.
static func ear(s: SurfaceTool, root: Vector3, tip: Vector3, fur: Color):
	if s.has_meta("recipe"): s.get_meta("recipe").append([ear, root, tip, fur])
	var axis := (tip-root).normalized()
	var width := axis.cross(Vector3.RIGHT).normalized()
	var facing := width.cross(axis)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var N := maxi(5,roundi(16*density(s)))
	var ROWS := maxi(3,roundi(10*density(s)))
	for j in ROWS+1:
		var t := float(j)/ROWS
		var radius := 0.098*sqrt(maxf(0,1.0-(2*t-1)*(2*t-1)))*(1.1-0.48*t)
		var center := root.lerp(tip,t)+facing*0.03*sin(PI*t)
		for i in N:
			var a := TAU*i/N
			var x := sin(a)
			var y := cos(a)
			var cup := smoothstep(0.0,0.95,y)
			var depth := 0.62*y-0.79*cup*cup
			points.append(center+radius*(width*x+facing*depth))
			var pink := fur.lerp(Color("bf816f"),0.76)
			colors.append(fur.lerp(pink,cup*smoothstep(0.06,0.43,t)).srgb_to_linear())
	for j in ROWS+1:
		for i in N:
			var across := points[j*N+(i+1)%N]-points[j*N+(i+N-1)%N]
			var along := points[mini(ROWS,j+1)*N+i]-points[maxi(0,j-1)*N+i]
			var n := along.cross(across).normalized()
			if j==0 or j==ROWS: n = -axis if j==0 else axis
			normals.append(n)
	for j in ROWS:
		for i in N:
			var a := j*N+i
			var b := j*N+(i+1)%N
			var indices := [a,b,a+N,b,b+N,a+N]
			if j==0: indices=[b,b+N,a+N]
			if j==ROWS-1: indices=[a,b,a+N]
			for k in indices:
				s.set_color(colors[k])
				s.set_normal(normals[k])
				s.add_vertex(points[k])

# Tapered curved strand for mane locks, forelock and lashes.
static func strand(s: SurfaceTool,start: Vector3,control: Vector3,end: Vector3,width: float,tint: Color, coat_normal := Vector3.ZERO):
	if s.has_meta("recipe"): s.get_meta("recipe").append([strand, start, control, end, width, tint, coat_normal])
	var v := (end-start).normalized()
	var side := v.cross(Vector3.RIGHT if absf(v.z)>0.95 else Vector3.BACK).normalized()
	var n := v.cross(side)
	# Blend a guard lock into the coat at its root. Free-standing hair
	# keeps its own normal, while the two sides of a pelt face outwards.
	if not coat_normal.is_zero_approx():
		if n.dot(coat_normal)<0:
			n = -n
			side = -side
		n = coat_normal.lerp(n,0.16).normalized()
	s.set_normal(n)
	s.set_color(tint.srgb_to_linear())
	var last := start
	var radius := width
	var segments := clampi(roundi(4*density(s)),1,6)
	for step in segments:
		var t := float(step+1)/segments
		var p := start.lerp(control,t).lerp(control.lerp(end,t),t)
		var r := width*(1.0-t*t)
		for pt in [last-side*radius,last+side*radius,p-side*r]:
			s.add_vertex(pt)
		if step<segments-1:
			for pt in [p-side*r,last+side*radius,p+side*r]:
				s.add_vertex(pt)
		last = p
		radius = r
