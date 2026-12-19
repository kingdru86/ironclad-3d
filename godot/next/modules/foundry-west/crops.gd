extends RefCounted
## One instanced four-metre row segment. UV.x measures distance across the
## midrib and UV.y distinguishes stems, leaf blades and fruit.
const BEDS := [["pumpkin","potato"],["soybean",["cantaloupe","watermelon"]],["wheat","cotton"],["corn","tomato"]]
# Shader indices and nominal plant heights in metres.
const PLANTS := {"soybean":0,"corn":1,"tomato":2,"cotton":3,"potato":4,"cantaloupe":5,"watermelon":6,"pumpkin":7}
const HEIGHTS := {"soybean":0.78,"corn":2.04,"wheat":1.04,"tomato":1.28,"cotton":1.12,"potato":0.56,"cantaloupe":1.0,"watermelon":1.0,"pumpkin":1.0}

# A row-specific permutation cycles through all ten forms before repeating.
# The plant pivot in UV2 further offsets each plant within the row mesh.
static func form_at(field: int, row: int, side: int, segment: int) -> int:
	var seed_id := hash(Vector3i(field,row,side))
	var stride: int = [1,3,7,9][seed_id % 4]
	return (seed_id % 10 + stride*segment) % 10

static func build(kind: String, distant := false) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	if PLANTS[kind] >= 5:
		_vine_row(mesh,kind,distant)
		return mesh.commit()
	if PLANTS[kind] >= 2:
		_bush_row(mesh, kind, distant)
		return mesh.commit()
	var corn := kind == "corn"
	var count := 8 if corn else 14
	var rng := RandomNumberGenerator.new()
	rng.seed = 824 if corn else 617
	for i in count:
		var base := Vector3(rng.randf_range(-0.12,0.12),0,(i+0.5)*4.0/count-2)
		mesh.set_uv2(Vector2(base.x,base.z))
		var h := rng.randf_range(0.88,1.08)
		var top := base + Vector3.UP*h
		for side in [Vector3.RIGHT, Vector3.BACK]:
			_ribbon(mesh,base,top,side*0.023,side*0.009,0)
		var angle := rng.randf_range(0,TAU)
		if distant:
			var side := Vector3.RIGHT.rotated(Vector3.UP, angle)
			for axis in [side,side.cross(Vector3.UP)]:
				var half: Vector3 = axis * (0.38 if corn else 0.44)
				var mid := base.lerp(top,0.6)
				_ribbon(mesh,base,mid,half*0.12,half,1)
				_ribbon(mesh,mid,top,half,Vector3.ZERO,1)
			if corn:
				_ribbon(mesh,top,top+Vector3.UP*0.093,Vector3.RIGHT*0.04,Vector3.ZERO,2)
			continue
		for j in (8 if corn else 5):
			var dir := Vector3.RIGHT.rotated(Vector3.UP,angle + j*(2.92 if corn else 2.4))
			var joint := base.lerp(top,0.17+j*(0.099 if corn else 0.17))
			if corn:
				var elbow := joint + dir*0.26 + Vector3.UP*0.16
				var width := dir.cross(Vector3.UP)*0.063
				_ribbon(mesh,joint,elbow,width*0.3,width,1)
				_ribbon(mesh,elbow,elbow+dir*0.34-Vector3.UP*0.12,width,Vector3.ZERO,1)
			else:
				var node := joint + dir*0.205 + Vector3.UP*0.08
				_ribbon(mesh,joint,node,Vector3.UP*0.011,Vector3.UP*0.006,0)
				for fork in [-1,0,1]:
					var leaf := dir.rotated(Vector3.UP,fork*1.08)
					var mid := node + leaf*0.136 + Vector3.UP*0.07
					var width := leaf.cross(Vector3.UP)*0.084
					_ribbon(mesh,node,mid,Vector3.ZERO,width,1)
					_ribbon(mesh,mid,mid+leaf*0.156-Vector3.UP*0.045,width,Vector3.ZERO,1)
		if corn:
			for j in [-1,0,1]:
				_ribbon(mesh,top,top+Vector3(0.084*j,0.09-absf(j)*0.03,0),Vector3.RIGHT*0.016,Vector3.ZERO,2)
			var cob := base.lerp(top,0.54)
			var ear := cob+Vector3(0.1,0.14,0)
			for axis in [Vector3.RIGHT,Vector3.BACK]:
				_ribbon(mesh,cob,ear,axis*0.048,axis*0.021,2)
				for side in [-1,1]:
					_ribbon(mesh,cob,ear.lerp(cob,0.28)+axis*side*0.077,axis*0.044,Vector3.ZERO,1)
		else:
			for j in [-1,1]:
				_ribbon(mesh,base.lerp(top,0.56),base.lerp(top,0.41)+Vector3(0.072*j,0,0),Vector3.RIGHT*0.018,Vector3.ZERO,2)
	return mesh.commit()

static func _ribbon(mesh: SurfaceTool, a: Vector3, b: Vector3, w: Vector3, v: Vector3, kind: int):
	var indices := [0,1,2, 1,3,2]
	if w == Vector3.ZERO:
		indices = [1,3,2]
	elif v == Vector3.ZERO:
		indices = [0,1,2]
	var points := [a-w,a+w,b-v,b+v]
	for i in indices:
		var point_tip: bool = (i < 2 and w == Vector3.ZERO) or (i >= 2 and v == Vector3.ZERO)
		var tag := float(kind)
		if kind == 1:
			# Encode distance along the leaf for vein detail without another texture.
			tag += 0.2 if i >= 2 else 0.0
			if v == Vector3.ZERO:
				tag += 0.2
		mesh.set_uv(Vector2(0.5 if point_tip else float(i % 2),tag))
		mesh.set_normal(Vector3.UP)
		mesh.add_vertex(points[i])

# Build a shared row at unit height. Compensate for the row transform so
# fruit stays round even on shorter plants.
static func _bush_row(mesh: SurfaceTool, kind: String, distant: bool):
	var rng := RandomNumberGenerator.new()
	rng.seed = 913 + int(PLANTS[kind])
	var count := 10 if kind == "potato" else 7
	var vertical := Vector3.UP / float(HEIGHTS[kind])
	for i in count:
		var root := Vector3(rng.randf_range(-0.07,0.07),0,(i+0.5)*4.0/count-2)
		mesh.set_uv2(Vector2(root.x,root.z))
		var top := root + Vector3.UP * rng.randf_range(0.87,1.06)
		var angle := rng.randf_range(0,TAU)
		_ribbon(mesh,root,top,Vector3.RIGHT*0.018,Vector3.RIGHT*0.005,0)
		if distant:
			for axis in [Vector3.RIGHT,Vector3.BACK]:
				var mid := root.lerp(top,0.58)
				_ribbon(mesh,root,mid,axis*0.09,axis*0.39,1)
				_ribbon(mesh,mid,top,axis*0.39,Vector3.ZERO,1)
		for j in 6:
			var out := Vector3.RIGHT.rotated(Vector3.UP,angle+j*2.4)
			var side := out.cross(Vector3.UP)
			var joint := root.lerp(top,0.14+j*0.135)
			var tip := joint + out*(0.31-j*0.023) + Vector3.UP*0.15
			if not distant:
				_ribbon(mesh,joint,tip,side*0.012,side*0.006,0)
				for fork in [-1,0,1]:
					var dir := out.rotated(Vector3.UP,fork*0.98)
					var start := joint.lerp(tip,1.0 if fork == 0 else 0.68)
					var width := dir.cross(Vector3.UP)*(0.12 if kind == "cotton" else 0.078)
					var mid := start+dir*0.11+vertical*0.04
					_ribbon(mesh,start,mid,Vector3.ZERO,width,1)
					_ribbon(mesh,mid,mid+dir*0.13-vertical*0.08,width,Vector3.ZERO,1)
			if kind == "potato":
				if j == 5:
					var flower := tip + vertical*0.085
					_ribbon(mesh,tip,flower,side*0.005,side*0.003,9)
					for petal in (3 if distant else 5):
						var ray := out.rotated(Vector3.UP,TAU*petal/(3 if distant else 5))
						_ribbon(mesh,flower,flower+ray*0.042+vertical*0.023,Vector3.ZERO,ray.cross(Vector3.UP)*0.023,5)
			elif j % 2 == 1:
				var center := tip + side*0.09 - vertical*0.12 if kind == "tomato" else tip + vertical*0.046
				var tag := 3 if kind == "tomato" else 4
				if distant:
					_ribbon(mesh,center-vertical*0.06,center+vertical*0.06,side*0.066,side*0.066,tag)
				elif kind == "tomato":
					_ribbon(mesh,tip,center,out*0.007,out*0.004,9)
					_ball(mesh,center,vertical,0.064,tag)
					var cap := center + vertical*0.064
					for k in 5:
						var ray := side.rotated(Vector3.UP,TAU*k/5.0)
						_ribbon(mesh,cap,cap+ray*0.045-vertical*0.016,ray.cross(Vector3.UP)*0.012,Vector3.ZERO,9)
				else:
					for lobe in 3:
						_ball(mesh,center+out.rotated(Vector3.UP,TAU*lobe/3)*0.032,vertical,0.046,tag)

static func _ball(mesh: SurfaceTool, center: Vector3, up: Vector3, radius: float, tag: int):
	for i in 5:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/5)
		var edge := center+dir*radius*0.809
		var width := dir.cross(Vector3.UP)*radius*0.588
		if tag == 3:
			var lower := edge.lerp(center,0.26)-up*radius*0.65
			var upper := lower+up*radius*1.3
			_ribbon(mesh,center-up*radius,lower,Vector3.ZERO,width*0.74,tag)
			_ribbon(mesh,lower,edge,width*0.74,width,tag)
			_ribbon(mesh,edge,upper,width,width*0.74,tag)
			_ribbon(mesh,upper,center+up*radius,width*0.74,Vector3.ZERO,tag)
		else:
			_ribbon(mesh,center-up*radius,edge,Vector3.ZERO,width,tag)
			_ribbon(mesh,edge,center+up*radius,width,Vector3.ZERO,tag)

# Vine rows are modeled directly in metres. Both detail levels share anchors.
const RADII := {
	"cantaloupe": Vector3(0.115,0.11,0.115),
	"watermelon": Vector3(0.142,0.14,0.24),
	"pumpkin": Vector3(0.204,0.167,0.204)
}

static func _vine_row(mesh: SurfaceTool, kind: String, distant: bool):
	var previous := Vector3(0,0.025,-2)
	for i in 16:
		var root := Vector3(sin(i*PI/4.0)*0.15,0.025,-2+(i+1)*0.25)
		mesh.set_uv2(Vector2(root.x,root.z))
		var side := Vector3.RIGHT if i%2 else Vector3.LEFT
		var direction := side.rotated(Vector3.UP,0.45*sin(i*2.3))
		var width := direction.cross(Vector3.UP)
		var node := root + direction*(0.26+0.09*sin(i*1.7)) + Vector3.UP*(0.14+0.04*cos(i))
		if not distant:
			_ribbon(mesh,previous,root,Vector3.RIGHT*0.014,Vector3.RIGHT*0.014,0)
			_ribbon(mesh,root,node,width*0.012,width*0.008,0)
		previous = root
		var leaf_width := 0.13 if kind == "watermelon" else 0.19
		if not distant:
			var inner := root.lerp(node,0.55)
			var spread := direction * leaf_width*0.7
			var blade := inner + width*0.14 + Vector3.UP*0.092
			_ribbon(mesh,inner,blade,Vector3.ZERO,spread,1)
			_ribbon(mesh,blade,blade+width*0.12-Vector3.UP*0.055,spread,Vector3.ZERO,1)
		for lobe in ([0] if distant else [-1,0,1]):
			var ray := direction.rotated(Vector3.UP,lobe*0.88)
			var across := ray.cross(Vector3.UP)*leaf_width*(1.65 if distant else 0.62)
			var mid := node + ray*0.135 + Vector3.UP*0.048
			_ribbon(mesh,node,mid,Vector3.ZERO,across,1)
			_ribbon(mesh,mid,mid+ray*0.145-Vector3.UP*0.085,across,Vector3.ZERO,1)
		if i in [1,6,11]:
			var radii: Vector3 = RADII[kind]*(1.0+0.11*sin(i*2.0))
			var base := root - side*(0.33+0.06*cos(i))
			base.y = 0
			_fruit(mesh,kind,base,radii,distant)
			if not distant:
				_ribbon(mesh,root,base+Vector3.UP*0.04,width*0.014,width*0.014,9)
				if kind == "pumpkin":
					var stem := base+Vector3.UP*radii.y*1.82
					for axis in [Vector3.RIGHT,Vector3.BACK]:
						_ribbon(mesh,stem,stem+Vector3(0.026,0.122,0),axis*0.028,axis*0.014,9)

# UV.x follows longitude. The fractional part of UV.y carries latitude.
static func _fruit(mesh: SurfaceTool, kind: String, base: Vector3, radius: Vector3, distant: bool):
	var slices := 6 if distant else (24 if kind == "pumpkin" else 12)
	var rings := 3 if distant else 6
	var center := base + Vector3.UP*radius.y
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var coords := PackedVector2Array()
	for j in rings+1:
		var v := float(j)/rings
		var lat := PI*(v-0.5)
		for i in slices+1:
			var u := float(i)/slices
			var angle := TAU*u
			var unit := Vector3(cos(angle)*cos(lat),sin(lat),sin(angle)*cos(lat))
			if kind == "watermelon":
				unit = Vector3(unit.x,unit.z,unit.y)
			var point := unit*radius
			if kind == "pumpkin":
				point *= 1.0-0.11*pow(absf(unit.y),6.0)-0.095*cos(angle*8)*cos(lat)
				point.y += radius.y*0.11
			normals.append((unit/radius).normalized())
			coords.append(Vector2(u,PLANTS[kind]+1+v*0.4))
			points.append(center+point)
			if i > 0 and j > 0:
				var k := points.size()-1
				var below := k-slices-1
				var indices := []
				if j > 1:
					indices.append_array([below-1,below,k])
				if j < rings:
					indices.append_array([below-1,k,k-1])
				for idx in indices:
					mesh.set_normal(normals[idx])
					mesh.set_uv(coords[idx])
					mesh.add_vertex(points[idx])
