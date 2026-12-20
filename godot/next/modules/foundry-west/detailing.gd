extends RefCounted
## Repeated architectural details use the district batches and share one material.
const Geometry = preload("res://modules/foundry-west/geometry.gd")
const S = Geometry.Surface
const OAK := Color("795336")
const TRIM := Color("49352c")
const IRON := Color("445257")
const BLOCK := Color("8e8779")
const SLATE := Color("475663")

static func building(g: Geometry, p: Vector3, size: Vector3, wall: float, face: Vector3, front: int, enterable: bool):
	var w := size.x
	var d := size.z
	var ridge := size.y - wall
	var slope := atan2(ridge, w * 0.5 + 0.5)
	var run := Vector2(w * 0.5 + 0.5, ridge).length()
	var awning := Color("436660") if enterable else Color("8b4432")
	for side in [-1,1]:
		# Plinths stop short of the doorway, including their caps.
		var half := face + Vector3(side * (w + 2.0) / 4, 0, front * 0.24)
		g.part(half + Vector3.UP * 0.33, Vector3(w * 0.5 - 1, 0.66, 0.29), BLOCK, "box", S.MASONRY)
		g.part(half + Vector3.UP * 0.69, Vector3(w * 0.5 - 0.94, 0.09, 0.36), TRIM, "box", S.WOOD)
		g.part(p + Vector3(side * w * 0.5, 0.33, 0), Vector3(0.37, 0.66, d), BLOCK, "box", S.MASONRY)
		g.part(p + Vector3(side * (w * 0.5 + 0.42), wall - 0.08, 0), Vector3(0.2, 0.22, d+1), IRON, "box", S.IRON)
		for end in [-1, 1]:
			g.part(p + Vector3(side * (w+1) / 4, wall + ridge/2, end * (d/2+0.54)), Vector3(run,0.24,0.16), TRIM, "box", S.WOOD, Basis(Vector3.BACK, -side*slope))
			g.part(p + Vector3(side*(w/2+0.21), wall/2, end*(d/2-0.38)), Vector3(0.13,wall,0.13), IRON,"round",S.IRON)
		for z in range(-int(d/2)+1,int(d/2),2):
			g.part(p + Vector3(side*(w/2+0.22),wall-0.43,z),Vector3(0.14,0.84,0.14),OAK,"box",S.WOOD,Basis(Vector3.BACK,-side*0.65))
		for level in range(0, floori(wall - 2), 4):
			var center := face + Vector3(side * w * 0.28,level+1.8,front*0.36)
			for offset in [-1,1]:
				var shutter := center + Vector3(offset*1.06,0,0)
				g.part(shutter,Vector3(0.59,1.67,0.1),awning,"box",S.BOARD)
				for y in [-0.53,0.53]:
					g.part(shutter + Vector3(0,y,front*0.08),Vector3(0.59,0.082,0.065),TRIM,"box",S.WOOD)
		if enterable:
			var post := face + Vector3(side*1.53,0,front*1.61)
			g.solid(post + Vector3.UP*1.35,Vector3(0.16,2.7,0.16),OAK,S.WOOD)
			g.part(post + Vector3.UP*0.21,Vector3(0.29,0.42,0.29),BLOCK,"box",S.MASONRY)
			g.part(post + Vector3(0,2.4,-front*0.32),Vector3(0.13,0.96,0.13),TRIM,"box",S.WOOD,Basis(Vector3.RIGHT,-front*0.78))
		else:
			for y in [0.42,2.04]:
				g.part(face + Vector3(0,y,front*0.26),Vector3(1.6,0.12,0.06),OAK,"box",S.WOOD)
	if enterable:
		g.part(face + Vector3(0,2.78,front*0.96),Vector3(3.62,0.13,1.92),awning,"box",S.BOARD,Basis(Vector3.RIGHT,front*0.135))
		g.part(face + Vector3(0,2.64,front*1.88),Vector3(3.66,0.17,0.12),TRIM,"box",S.WOOD)
		g.part(p + Vector3.UP*0.003,Vector3(w-0.6,0.08,d-0.6),OAK,"box",S.BOARD)
	# Gable vent and slatted cover.
	if ridge > 1.35:
		var vent := face + Vector3(0,wall+ridge*0.42,front*0.69)
		g.part(vent,Vector3(1.18,0.78,0.12),TRIM,"box",S.WOOD)
		for i in range(-2,3):
			g.part(vent+Vector3(0,i*0.135,front*0.09),Vector3(1.03,0.067,0.09),OAK,"box",S.WOOD)

static func chimney(g: Geometry, pos: Vector3, height: float):
	g.part(pos + Vector3.UP * height/2,Vector3(1.75,height,1.75),Color("984c37"),"round",S.BRICK)
	for y in [height*0.55,height*0.8,height-0.38]:
		g.part(pos + Vector3.UP*y, Vector3(1.87,0.21,1.87),IRON,"round",S.IRON)
	g.part(pos + Vector3.UP*height,Vector3(2.02,0.27,2.02),BLOCK,"round",S.MASONRY)

static func barrel(g: Geometry, p: Vector3):
	g.solid(p + Vector3.UP*0.49, Vector3(0.75,0.98,0.75),OAK,S.STAVE)
	for y in [0.09,0.34,0.66,0.92]:
		g.part(p + Vector3.UP*y, Vector3(0.78,0.059,0.78),IRON,"round",S.IRON)
	g.part(p + Vector3.UP*0.99,Vector3(0.69,0.035,0.69),Color("966c41"),"round",S.BOARD)

static func crate(g: Geometry, p: Vector3):
	g.solid(p+Vector3.UP*0.47,Vector3(1.12,0.94,0.92),OAK,S.BOARD)
	for side in [-1,1]:
		for end in [-1,1]:
			g.part(p+Vector3(side*0.53,0.47,end*0.45),Vector3(0.11,0.96,0.11),TRIM,"box",S.WOOD)
		for y in [0.06,0.9]:
			g.part(p+Vector3(0,y,side*0.48),Vector3(1.12,0.095,0.07),TRIM,"box",S.WOOD)
		g.part(p+Vector3(0,0.47,side*0.49),Vector3(1.22,0.095,0.08),Color("b88c54"),"box",S.WOOD,Basis(Vector3.BACK,0.68))

# One row segment, repeated along Z. Cross strips keep stalks visible end-on.
static func wheat_mesh() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in [-1,0,1]:
		for j in 4:
			var shift := Vector3(row*0.36,0,j-1.5)
			var sway := 0.09 * sin(row * 5.0 + j * 2.0)
			_strip(mesh,shift,Vector3.BACK,1.0+sway,0.5*j + row*0.23)
	for j in 4:
		_strip(mesh,Vector3(0,0,j-1.65),Vector3.RIGHT,0.91+0.1*sin(j),j*0.14)
	return mesh.commit()

static func _strip(mesh: SurfaceTool, p: Vector3, direction: Vector3, h: float, u: float):
	for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		mesh.set_uv2(Vector2(p.x,p.z))
		mesh.set_uv(Vector2(uv.x * 0.5 + u,uv.y))
		mesh.set_normal(Vector3.UP)
		mesh.add_vertex(p + direction * (uv.x-0.5) + Vector3.UP * (1.0-uv.y)*h)

static func field(g: Geometry, x: int, side: int):
	const Crops = preload("res://modules/foundry-west/crops.gd")
	var bed = Crops.BEDS[Geometry.FIELDS.find(x)][int(side > 0)]
	for row in range(-42,43,2):
		var crop: String = bed[int(row > 0)] if bed is Array else bed
		var section := preload("res://modules/foundry-west/growth.gd").section(row, bed is Array)
		var scale_y: float = Crops.HEIGHTS[crop]
		var rotation := Basis.IDENTITY
		if crop in Crops.RADII and row % 4 != 0:
			rotation = Basis(Vector3.UP, PI)
		for segment in 31:
			var height := scale_y * (1.0 + 0.085 * sin(row * 1.7 + segment))
			g.part(Vector3(x+row,0.02,side*(25+segment*4)),Vector3(1,height,1),Color.WHITE,crop,S.CROP,rotation,Crops.PLANTS.get(crop,0),section,Crops.form_at(x,row,side,segment))
	# Leave a six-metre gap in the frontage for carts.
	for half in [-1,1]:
		for i in 15:
			var post := Vector3(x + half * (3+i*3),0,side*19.9)
			g.part(post+Vector3.UP*0.59,Vector3(0.15,1.18,0.15),OAK,"box",S.WOOD)
			if i < 14:
				for y in [0.42,0.90]:
					g.part(post + Vector3(half*1.5,y,-side*0.09),Vector3(3,0.12,0.08),OAK,"box",S.WOOD)
		var fence := StaticBody3D.new()
		fence.collision_layer = WorldConfig.PHYSICS_LAYER_WORLD
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(42.15,1.1,0.25)
		col.shape = box
		fence.add_child(col)
		fence.position = Vector3(x+half*24,0.55,side*19.86)
		g.root.add_child(fence)

static func fortifications(g: Geometry):
	var half := WorldConfig.SAFE_CITY_HALF_M
	for side in [-1,1]:
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			var along: Vector3 = axis.rotated(Vector3.UP,PI/2)
			for h in [-1,1]:
				var center: Vector3 = axis*side*(half-1) + along*h*(half+4)/2
				g.part(center + Vector3.UP*5.94, axis*2.34 + along.abs()*(half-4) + Vector3.UP*0.34, BLOCK,"box",S.MASONRY)
				var tower: Vector3 = axis*side*(half-3) + along*h*7
				for y in [0.52,7.65,9.94]:
					g.part(tower+Vector3.UP*y, Vector3(6.46,0.44,6.46),BLOCK,"box",S.MASONRY)
				for outside in [-1,1]:
					var anchor: Vector3 = tower + axis*outside*3.17
					g.part(anchor + Vector3.UP*5.6,axis*0.09+along.abs()*1.64+Vector3.UP*3.7,Color("923033"))
					g.part(anchor + Vector3.UP*7.42,axis*0.16+along.abs()*2.1+Vector3.UP*0.15,OAK,"box",S.WOOD)
					g.part(anchor + Vector3.UP*5.68 + axis*outside*0.07,axis*0.06+along.abs()*0.23+Vector3.UP*2.1,Color("d69a45"))
				for i in range(13,int(half)-3,4):
					g.part(axis*side*(half-1)+along*h*i+Vector3.UP*6.55,Vector3(1.8,1.02,1.8),BLOCK,"box",S.MASONRY)
