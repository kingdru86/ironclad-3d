extends RefCounted
## Shared geometry, distinct profiles. Distances in metres, fork elevations as a fraction of height.
const Geometry = preload("res://modules/foundry-west/geometry.gd")
const SPECIES := [
	{"name":"Oak", "height":7.8, "width":6.8, "diameter":0.61, "fork":0.32, "bark":"998573", "leaf":"61833c"},
	{"name":"Maple", "height":8.7, "width":5.8, "diameter":0.44, "fork":0.37, "bark":"917461", "leaf":"80973c"},
	{"name":"Birch", "height":10.0, "width":4.0, "diameter":0.31, "fork":0.42, "bark":"e0d8bd", "leaf":"9caa51"},
	{"name":"Pine", "height":12.8, "width":5.3, "diameter":0.49, "fork":0.43, "bark":"a56948", "leaf":"478361"},
	{"name":"Spruce", "height":11.6, "width":4.9, "diameter":0.47, "fork":0.20, "bark":"77604e", "leaf":"3e7166"}
]
# The angular interval, lift and lateral bias change the entire branching scaffold.
const FORMS := [
	{"name":"Spiral", "arms":6, "step":137.5, "lift":0.0, "bias":0.0, "reach":1.0},
	{"name":"Forked", "arms":4, "step":166.0, "lift":0.07, "bias":0.06, "reach":1.12},
	{"name":"Windswept", "arms":7, "step":103.0, "lift":0.025, "bias":0.53, "reach":0.92},
	{"name":"Low spreading", "arms":8, "step":96.0, "lift":-0.07, "bias":0.08, "reach":1.21},
	{"name":"Upright", "arms":5, "step":147.0, "lift":0.10, "bias":0.0, "reach":0.75},
	{"name":"Umbrella", "arms":7, "step":149.0, "lift":0.15, "bias":0.0, "reach":1.38, "depth":0.54, "tone":"c49443"},
	{"name":"Twin leaders", "arms":6, "step":177.0, "lift":-0.025, "bias":0.0, "reach":1.05, "depth":0.85, "tone":"3a793d"},
	{"name":"Pendant", "arms":9, "step":123.0, "lift":0.014, "bias":0.06, "reach":1.08, "depth":1.38, "tone":"568476"},
	{"name":"Storm pruned", "arms":3, "step":116.0, "lift":-0.055, "bias":0.82, "reach":0.91, "depth":0.68, "tone":"b6723d"},
	{"name":"Old growth", "arms":10, "step":101.0, "lift":-0.11, "bias":0.13, "reach":1.30, "depth":1.08, "tone":"21462e"}
]

static func plant(g: Geometry, p: Vector3, species: int, variant: int, growth := 1.0, yaw := 0.0):
	var tree: Dictionary = SPECIES[species]
	var form: Dictionary = FORMS[variant]
	var h: float = tree.height * growth
	var w: float = tree.width * growth
	var d: float = tree.diameter * growth
	var needle := species >= 3
	var top := h * (0.91 if needle else 0.79)
	var bark := Color(tree.bark).lightened(0.018 * variant)
	var green := Color(tree.leaf).lerp(Color(form.get("tone",tree.leaf)),0.36)
	var depth_scale: float = form.get("depth",1.0)
	if variant == 9:
		d *= 1.48
		bark = bark.darkened(0.27)
	# Preserve the original 25 ids. Subsequent sets occupy blocks of 25.
	var code := 1 + species * 5 + variant % 5 + 25 * floori(variant / 5.0)
	g.solid(p + Vector3.UP * (top * 0.5 - 0.16), Vector3(d, top + 0.32, d), bark, Geometry.Surface.BARK, code)
	var start := maxf(2.12, h * (tree.fork + form.lift))
	for i in form.arms:
		var t: float = float(i) / form.arms
		var angle := yaw + deg_to_rad(i * form.step)
		var direction: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, angle) + Vector3.RIGHT.rotated(Vector3.UP, yaw) * form.bias
		var span: float = w * form.reach * (0.32 - t * (0.21 if needle else 0.10))
		var base := p + Vector3.UP * lerpf(start, top * 0.94, t)
		var rise := (0.045 if needle else 0.19 - t * 0.08) * h
		if variant == 5:
			rise = h * 0.79 - (base.y-p.y)
		elif variant == 7:
			rise *= -0.28
		var limb := direction * span + Vector3.UP * rise
		var orientation := Basis(Quaternion(Vector3.UP, limb.normalized()))
		g.part(base + limb / 2, Vector3(d * 0.39, limb.length(), d * 0.39), bark, "limb", Geometry.Surface.BARK, orientation, code)
		var tint := green.lightened(0.11 * t + 0.03 * sin(i * 3.7))
		if needle:
			var spread: float = w * (1.0 - 0.68 * t) * form.reach
			var depth := minf(h * 0.36 * depth_scale, p.y + h - base.y)
			var offset: Vector3 = direction * w * (0.045 + form.bias * 0.1) * (1.0 - t)
			if variant == 6:
				offset = direction * w * 0.21
				spread *= 0.73
			elif variant == 8:
				offset = direction * w * 0.15
			g.part(base + offset + Vector3.UP * depth * 0.47, Vector3(spread, depth, spread), tint, "bough", Geometry.Surface.CROWN, Basis(Vector3.UP, angle), code)
		else:
			var depth := h * depth_scale * (0.31 if species == 0 else 0.36)
			g.part(base + limb, Vector3(w * 0.5, depth, w * 0.46), tint, "leaves", Geometry.Surface.CROWN, Basis(Vector3.UP, angle), code)
	if variant == 6:
		for side in [-1,1]:
			var shift: Vector3 = Vector3.RIGHT.rotated(Vector3.UP,yaw) * w * 0.21 * side
			var leader := Vector3.UP * h * 0.42 + shift
			g.part(p+Vector3.UP*h*0.44+leader/2,Vector3(d*0.52,leader.length(),d*0.52),bark,"limb",Geometry.Surface.BARK,Basis(Quaternion(Vector3.UP,leader.normalized())),code)
			g.part(p+Vector3.UP*h*0.85+shift,Vector3(w*0.39,h*0.29,w*0.41),green.lightened(0.09),"bough" if needle else "leaves",Geometry.Surface.CROWN,Basis.IDENTITY,code)
	elif not needle:
		g.part(p + Vector3.UP * h * 0.82, Vector3(w * 0.61, h * 0.36 * depth_scale, w * 0.63), green.lightened(0.13), "leaves", Geometry.Surface.CROWN, Basis.IDENTITY, code)
