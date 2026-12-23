extends RefCounted
## Height, spread and leaf habit vary by planting. Names are visual archetypes.
const BUSHES = ["Blackberry","Raspberry","Gooseberry","Currant","Blueberry","Elder","Dog rose","Wild cherry","Sea buckthorn","Honeysuckle","Hawthorn","Barberry","Snowberry","Sloe","Salmonberry"]
const SHRUBS = ["Boxwood","Juniper","Heather","Gorse","Sage","Rosemary","Lavender","Holly","Laurel","Spirea","Dogwood","Privet","Witch hazel","Sumac","Dwarf fir"]
const FLOWERS = ["Daisy","Poppy","Buttercup","Cornflower","Aster","Marigold","Clover","Bluebell","Foxglove","Lupine","Yarrow","Fireweed","Chicory","Sunflower","Cosmos","Flax","Chrysanthemum","Primrose","Violet","Anemone","Peony","Crocus","Daffodil","Tulip","Wild phlox","Coneflower","Iris","Forget-me-not","Mallow","Campion"]
const HEADS = [13,5,5,10,13,12,12,6,5,6,6,4,10,16,8,5,14,5,5,7,11,6,6,6,5,11,6,5,5,5]
const PETALS = ["fff4dc","e93623","ffca24","5378da","b48cde","ee9220","df84ab","626bdc","dc6091","775dc1","f4eacb","ed61aa","6a96f2","f9b41a","fb9dba","8cb3ff","e69e43","fff08a","8347c4","fffefa","e57b99","9673cc","f4d736","ea6144","eb98c6","ba5891","8663ce","66baf8","dd8fc5","f35b91"]
const FRUIT = ["352339","cf2846","a7b449","ac2433","5364a3","422853","f68089","9c2933","ec9638","ffe197","962430","b53133","fff3dc","544973","e18727"]
const GREENS = ["426032","59823c","689041","3b6337","44714f","5e8039","547232","294d38","88a45f","669345","56743b","833c32","67996c","4d683a","355c42"]

var clusters := {}
var forms := {}
var mat := ShaderMaterial.new()
var rng := RandomNumberGenerator.new()
## How far away plants are drawn (metres): flowers and bushes. Small plants cast no shadows: the
## shadow pass would draw every leaf again, and on phones that cost more than the plants themselves.
const FLOWER_RANGE_M := 34.0
const BUSH_RANGE_M := 62.0
## Leaves on each bush branch.
const LEAVES := 6

func populate(g,land):
	mat.shader = preload("res://modules/foundry-west/flora.gdshader")
	mat.set_shader_parameter("grain",g.turf.get_shader_parameter("variation"))
	rng.seed = 9091
	for species in 60:
		var mesh := build(species)
		for form in 10:
			var x := rng.randf_range(-742,-274)
			var z := rng.randf_range(155,237) * (-1 if form%2 else 1)
			if form<4:
				z = (13.5+form*0.76)*(-1 if form%2 else 1)
				if absf(x+500)<16: x += 32
			elif form==4:
				x = (43 if species%2 else -43)+rng.randf_range(-3,3)
				z = (1 if species%3 else -1)*rng.randf_range(17,171)
			elif form==5:
				var angle := TAU*species/60.0
				x = -415+29*cos(angle)
				z = -205+23*sin(angle)
			if land.shore_distance(Vector2(x,z))<20: z = -170
			for j in (6 if species>=30 else 1):
				var p := Vector2(x,z)+Vector2.from_angle(rng.randf_range(0,TAU))*rng.randf_range(0.0,0.85)
				var at := Vector3(p.x,land._ground_y(p.x,p.y),p.y)
				var key := Vector3i(species,floori(p.x/64),floori(p.y/64))
				if not clusters.has(key): clusters[key]=[]
				var scale_x := 0.76+0.05*((form*7)%10)
				var basis := Basis(Vector3.UP,rng.randf_range(0,TAU))*Basis.from_scale(Vector3(scale_x,0.76+0.052*form,scale_x))
				clusters[key].append([Transform3D(basis,at),form,mesh])
	for key in clusters:
		var entries: Array = clusters[key]
		var mm := MultiMesh.new()
		mm.mesh = entries[0][2]
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.instance_count = entries.size()
		for i in entries.size():
			mm.set_instance_transform(i,entries[i][0])
			mm.set_instance_custom_data(i,Color(entries[i][1],0,0))
			forms[10*key.x+entries[i][1]]=true
		var patch := MultiMeshInstance3D.new()
		patch.multimesh = mm
		patch.material_override = mat
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.visibility_range_end = FLOWER_RANGE_M if key.x>=30 else BUSH_RANGE_M
		g.root.add_child(patch)
	g.root.set_meta("flora_forms",forms.size())
	clusters.clear()

func build(id: int) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var k := id%15
	var leaf := Color(GREENS[k])
	if id<30:
		var bush := id<15
		var height := (0.84 if bush else 0.46)+0.057*((k*7)%13)
		var width := (0.66 if bush else 0.43)+0.048*(k%6)
		var branches := 9+k%6
		for b in branches:
			var side := Vector3.RIGHT.rotated(Vector3.UP,b*2.4)
			var t := (b+1.0)/branches
			var tip := side*width*sqrt(t)+Vector3.UP*height*(1.0-t*(0.24+0.09*(k%5)))
			_blade(s,Vector3.ZERO,tip,side.cross(Vector3.UP)*0.032,Color("684634"))
			for j in LEAVES:
				var base := tip*(0.22+0.13*j)
				var axis := side.rotated(Vector3.UP,j*2.4)
				var end := base+axis*width*0.49+Vector3.UP*height*(0.06+0.07*(j%3))
				_blade(s,base,end,axis.cross(Vector3.UP)*width*(0.1+0.036*(k%5)),leaf.lightened(0.03*j))
				if j==LEAVES-2 and (bush or k in [2,3,6,7,9]):
					_head(s,base,Color(FRUIT[k]),5,0.05,0.045)
	else:
		var n := id-30
		var height := 0.26+0.036*((n*7)%11)
		var spike := n in [7,8,9,11]
		if spike or n==13: height += 0.51
		var top := Vector3(0.05*sin(n),height,0.044)
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			_blade(s,Vector3.ZERO,top,axis*0.012,leaf)
		for j in 5:
			var axis := Vector3.RIGHT.rotated(Vector3.UP,2.4*j)
			var base := top*(0.08+j*0.095)
			_blade(s,base,base+axis*0.142+Vector3.UP*0.09,axis.cross(Vector3.UP)*(0.018+0.009*(n%4)),leaf)
		for j in (6 if spike else 1):
			var head := top*(1.0-j*0.065)
			var cup := 0.069 if spike or n in [18,21,22,23] else 0.014
			_head(s,head,Color(PETALS[n]),HEADS[n],0.14 if n==13 else 0.055+0.009*(n%5),cup)
	return s.commit()

func _head(s: SurfaceTool,p: Vector3,color: Color,count: int,r: float,cup: float):
	for i in count:
		var ray := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/count)
		_blade(s,p,p+ray*r+Vector3.UP*cup,ray.cross(Vector3.UP)*r*minf(0.5,2.8/count),color)
	_blade(s,p-Vector3.RIGHT*r*0.32+Vector3.UP*0.019,p+Vector3.RIGHT*r*0.32+Vector3.UP*0.019,Vector3.BACK*r*0.36,Color("e39729"))

func _blade(s: SurfaceTool,a: Vector3,b: Vector3,w: Vector3,color: Color):
	var mid := a.lerp(b,0.52)
	var points := [a,mid+w,b,mid-w]
	var normal := (b-a).cross(w).normalized()
	var uv := [Vector2(0.5,0),Vector2(0,0.5),Vector2(0.5,1),Vector2(1,0.5)]
	for i in [0,1,2,0,2,3]:
		s.set_color(color.srgb_to_linear())
		s.set_normal(normal)
		s.set_uv(uv[i])
		s.add_vertex(points[i])
