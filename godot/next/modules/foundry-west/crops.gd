extends RefCounted
## One instanced four-metre row segment. UV.x measures distance across the
## midrib and UV.y distinguishes stems, leaf blades and fruit.
const BEDS := [["corn","soybean"],["soybean","wheat"],["wheat","corn"],["corn","soybean"]]

static func build(kind: String, distant := false) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corn := kind == "corn"
	var count := 8 if corn else 14
	var rng := RandomNumberGenerator.new()
	rng.seed = 824 if corn else 617
	for i in count:
		var base := Vector3(rng.randf_range(-0.12,0.12),0,(i+0.5)*4.0/count-2)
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
			_ribbon(mesh,cob,cob+Vector3(0.1,0.14,0),Vector3.RIGHT*0.05,Vector3.RIGHT*0.024,2)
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
		mesh.set_uv(Vector2(0.5 if point_tip else float(i % 2),kind))
		mesh.set_normal(Vector3.UP)
		mesh.add_vertex(points[i])
