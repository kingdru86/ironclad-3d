extends RefCounted
## Shared geometry, distinct profiles. Distances in metres, fork elevations as a fraction of height.
const Geometry = preload("res://modules/foundry-west/geometry.gd")
const SPECIES := [
	{"name":"Oak", "height":7.8, "width":6.8, "diameter":0.61, "fork":0.32, "bark":"998573", "leaf":"61833c"},
	{"name":"Maple", "height":8.7, "width":5.8, "diameter":0.44, "fork":0.37, "bark":"917461", "leaf":"80973c"},
	{"name":"Birch", "height":10.0, "width":4.0, "diameter":0.31, "fork":0.42, "bark":"e0d8bd", "leaf":"9caa51"},
	{"name":"Pine", "height":12.8, "width":5.3, "diameter":0.49, "fork":0.43, "bark":"a56948", "leaf":"478361"},
	{"name":"Spruce", "height":11.6, "width":4.9, "diameter":0.47, "fork":0.20, "bark":"77604e", "leaf":"3e7166"},
	{"name":"Willow", "height":8.6, "width":7.4, "diameter":0.59, "fork":0.37, "bark":"736049", "leaf":"94aa52"},
	{"name":"Poplar", "height":13.4, "width":3.1, "diameter":0.38, "fork":0.23, "bark":"918e77", "leaf":"86a244"},
	{"name":"Elm", "height":10.3, "width":7.3, "diameter":0.58, "fork":0.4, "bark":"695042", "leaf":"517d32"},
	{"name":"Cherry", "height":6.3, "width":5.3, "diameter":0.37, "fork":0.34, "bark":"603d38", "leaf":"e893a2"},
	{"name":"Beech", "height":10.8, "width":7.2, "diameter":0.67, "fork":0.26, "bark":"968f86", "leaf":"a45632"},
	{"name":"Aspen", "height":11.4, "width":4.2, "diameter":0.32, "fork":0.46, "bark":"e4dfc9", "leaf":"dab432"},
	{"name":"Cedar", "height":11.2, "width":8.1, "diameter":0.65, "fork":0.29, "bark":"805642", "leaf":"397572"},
	{"name":"Fir", "height":14.1, "width":5.8, "diameter":0.56, "fork":0.13, "bark":"706457", "leaf":"235146"},
	{"name":"Larch", "height":12.2, "width":5.6, "diameter":0.43, "fork":0.32, "bark":"947054", "leaf":"c39236"},
	{"name":"Cypress", "height":10.6, "width":2.4, "diameter":0.33, "fork":0.18, "bark":"785844", "leaf":"325739"}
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
	var needle := species in [3,4,11,12,13,14]
	var top := h * (0.91 if needle else 0.79)
	if species == 6 or species == 14:
		top = h * 0.94
	var bark := Color(tree.bark).lightened(0.018 * variant)
	var green := Color(tree.leaf).lerp(Color(form.get("tone",tree.leaf)),0.36)
	var depth_scale: float = form.get("depth",1.0)
	if variant == 9:
		d *= 1.48
		bark = bark.darkened(0.27)
	# Five species per block of 50. Keep the first 50 IDs stable.
	var code := 1 + floori(species / 5.0) * 50 + (species % 5) * 5 + variant % 5 + 25 * floori(variant / 5.0)
	g.solid(p + Vector3.UP * (top * 0.5 - 0.16), Vector3(d, top + 0.32, d), bark, Geometry.Surface.BARK, code)
	var start := maxf(2.12, h * (tree.fork + form.lift))
	var arms: int = form.arms
	if species in [6,12,14]:
		arms += 3
	for i in arms:
		var t: float = float(i) / arms
		var angle := yaw + deg_to_rad(i * form.step)
		var direction: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, angle) + Vector3.RIGHT.rotated(Vector3.UP, yaw) * form.bias
		var span: float = w * form.reach * (0.32 - t * (0.21 if needle else 0.10))
		var base := p + Vector3.UP * lerpf(start, top * 0.94, t)
		var rise := (0.045 if needle else 0.19 - t * 0.08) * h
		if variant == 5:
			rise = h * 0.79 - (base.y-p.y)
		elif variant == 7:
			rise *= -0.28
		match species:
			5: # Arching limbs under the curtain of leaves.
				rise = maxf(rise + h*0.075, h*0.56-(base.y-p.y))
			6,14:
				span *= 0.48
				rise *= 1.45
			7: # Vase scaffold, widest at the tips.
				span *= 1.28
				rise = (h * 0.84 - (base.y - p.y)) * 0.85
			8:
				span *= 1.18
				rise *= 0.7
			9:
				span *= 1.2 - t * 0.62
			10:
				span *= 0.77
				rise *= 1.28
		var limb := direction * span + Vector3.UP * rise
		if variant == 2:
			limb += Vector3.RIGHT.rotated(Vector3.UP,yaw) * (h * 0.12 * t)
		if variant == 1 and species in [6,14]:
			limb += Vector3.RIGHT.rotated(Vector3.UP,yaw) * w * (0.36 if i%2 else -0.36)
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
			match species:
				11: # Flat shelves, extending along the branch.
					offset += direction * span * 0.55
					depth *= 0.46
					spread *= 0.87
				12:
					spread *= 1.18 - t * 0.42
					depth *= 1.13
				13:
					depth *= 0.58
					offset += direction * span * 0.39
					spread *= 0.86
				14:
					spread *= 0.85 + t * 0.77
					offset *= 0.55
					depth *= 1.32
			if variant == 2 or (variant == 1 and species == 14):
				offset = Vector3(limb.x,0,limb.z)*0.86
			if variant == 3:
				spread *= 1.38 - t * 0.55
			if variant == 7:
				spread *= 1.22
			g.part(base + offset + Vector3.UP * depth * 0.47, Vector3(spread, depth, spread), tint, "bough", Geometry.Surface.CROWN, Basis(Vector3.UP, angle), code)
		else:
			var depth := h * depth_scale * (0.31 if species == 0 else 0.36)
			var center := base + limb
			var radius := w * 0.5
			match species:
				5:
					depth = h*(0.16+0.055*sin(angle))
					radius *= 0.73
					var drop := (center.y-p.y-1.25)*(0.86+0.13*cos(angle))
					g.part(center,Vector3(radius,drop,radius),tint,"willow",Geometry.Surface.SPRAY,Basis(Vector3.UP,angle),code)
				6:
					depth *= 1.26
					radius *= 0.88 * form.reach
				7,8:
					depth *= 0.68
					radius *= 1.14
				9:
					radius *= 1.35 - t * 0.56
				10:
					radius *= 0.82
					depth *= 0.78
			g.part(center, Vector3(radius, depth, radius * 0.92), tint, "leaves", Geometry.Surface.CROWN, Basis(Vector3.UP, angle), code)
	if variant == 6:
		for side in [-1,1]:
			var shift: Vector3 = Vector3.RIGHT.rotated(Vector3.UP,yaw) * w * 0.21 * side
			var leader := Vector3.UP * h * 0.42 + shift
			g.part(p+Vector3.UP*h*0.44+leader/2,Vector3(d*0.52,leader.length(),d*0.52),bark,"limb",Geometry.Surface.BARK,Basis(Quaternion(Vector3.UP,leader.normalized())),code)
			g.part(p+Vector3.UP*h*0.85+shift,Vector3(w*0.39,h*0.29,w*0.41),green.lightened(0.09),"bough" if needle else "leaves",Geometry.Surface.CROWN,Basis.IDENTITY,code)
	elif species == 5:
		g.part(p+Vector3.UP*h*0.81,Vector3(w*0.52,h*0.19,w*0.47),green,"leaves",Geometry.Surface.CROWN,Basis.IDENTITY,code)
	elif not needle:
		g.part(p + Vector3.UP * h * 0.82, Vector3(w * 0.61, h * 0.36 * depth_scale, w * 0.63), green.lightened(0.13), "leaves", Geometry.Surface.CROWN, Basis.IDENTITY, code)
