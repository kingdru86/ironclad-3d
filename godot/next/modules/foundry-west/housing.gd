extends RefCounted
## Plans use local X and depth from the front facade. Each room opens to the spine.
const G = preload("res://modules/foundry-west/geometry.gd")
const S = G.Surface
const TYPES := [
	["Worker cottage",1,1,10,12],["Weaver house",2,1,11,13],["Mill cottage",1,2,12,15],
	["Forester lodge",2,2,12,16],["Merchant house",3,1,13,17],["Garden house",1,3,14,17],
	["Row house",3,2,12,18],["Harbor house",2,3,14,19],["Town house",3,3,16,22],
	["Boarding house",4,2,16,22],["Farmstead",2,4,17,22],["Courthouse residence",4,3,18,24],
	["Guest lodge",3,4,18,25],["Manor house",4,4,20,26],["Guild residence",5,3,20,28]
]
const CLADDING := ["ashlar","brick","vertical pine","shiplap","logs","corrugated iron","board and batten","diagonal cedar","limewash","fieldstone"]
const PALETTE := ["a69c87","a56851","997453","a5aba0","916044","73848a","78634a","ad7955","d4be99","83827c"]
const OAK := Color("855834")
const DARK := Color("503521")
const LINEN := Color("ddd0b2")

static func plan(kind: int, form: int, lot := Vector2.ZERO) -> Dictionary:
	var spec: Array = TYPES[kind]
	var size := Vector2(spec[3],spec[4]) if lot == Vector2.ZERO else lot
	var shift := (form%5-2)*0.19
	var hall := 1.55+0.08*floori(form/5.0)
	var rooms := []
	for wing in 2:
		var side := wing*2-1
		var count := mini(int(spec[wing+1]),floori((size.y-0.72)/3.1))
		var x := shift+side*hall
		var start := 0.36
		for j in count:
			var end := size.y-0.36
			if j<count-1:
				end = 0.36+(size.y-0.72)*(j+1)/count+0.22*sin(form*1.7+j+wing)
			var entry := (start+end)*0.5+0.13*((form+wing+j)%3-1)
			var use: String = ["bedroom","dining","study","pantry"][(kind+j+form+wing)%4]
			if j==0: use = "bedroom" if wing==form%2 else "dining"
			rooms.append({"wall":x,"side":side,"start":start,"end":end,"door":entry,"use":use})
			start = end
	return {"type":spec[0],"form":form,"size":size,"rooms":rooms,"finish":(kind*3+form)%10}

static func furnish(g: G, center: Vector3, front: int, layout: Dictionary):
	var size: Vector2 = layout.size
	var back := Vector3.FORWARD*front
	var origin := center-back*size.y*0.5
	for room in layout.rooms:
		var side: int = room.side
		var wall: float = room.wall
		var door: float = room.door
		var width: float = size.x*0.5-0.3-absf(wall)
		var axis := Vector3.RIGHT*side
		var base := origin+Vector3.RIGHT*wall
		for strip in [Vector2(room.start,door-0.8),Vector2(door+0.8,room.end)]:
			g.solid(base+back*strip.dot(Vector2(0.5,0.5))+Vector3.UP*1.75,Vector3(0.12,3.5,strip.y-strip.x),LINEN)
		g.solid(base+back*door+Vector3.UP*3.0,Vector3(0.12,1,1.6),DARK,S.WOOD)
		if room.start > 0.4:
			g.solid(base+axis*width/2+back*room.start+Vector3.UP*1.75,Vector3(width,3.5,0.12),LINEN)
		var spot: Vector3 = base+axis*(width-0.79)+back*((room.start+room.end)/2.0)
		_furniture(g,spot,room.use,axis,back,layout.form)
		g.part(base+axis*(width*0.36)+back*door+Vector3.UP*0.055,Vector3(1.12,0.016,1.68),Color("854a3c") if side>0 else Color("416767"))

static func _furniture(g: G, p: Vector3, use: String, axis: Vector3, back: Vector3, form: int):
	if use == "bedroom":
		g.solid(p+Vector3.UP*0.21,Vector3(1.28,0.42,2.12),DARK,S.WOOD)
		g.part(p+Vector3.UP*0.53,Vector3(1.24,0.23,2.04),LINEN)
		g.part(p+Vector3.UP*0.65-back*0.22,Vector3(1.25,0.08,1.56),Color(PALETTE[form%10]))
		g.part(p+back*0.78+Vector3.UP*0.73,Vector3(0.91,0.18,0.38),Color.WHITE)
		g.part(p+back*1.05+Vector3.UP*0.55,Vector3(1.33,1.1,0.1),OAK,"box",S.BOARD)
	elif use == "pantry":
		g.solid(p+axis*0.38+Vector3.UP,Vector3(0.56,2,1.8),DARK,S.BOARD)
		for i in 4:
			g.part(p+axis*0.04+Vector3.UP*(0.34+i*0.45),Vector3(0.17,0.07,1.81),OAK,"box",S.WOOD)
			for j in [-1,0,1]:
				g.part(p+axis*0.04+back*j*0.5+Vector3.UP*(0.5+i*0.45),Vector3(0.2,0.27,0.2),Color(PALETTE[(form+i+j+10)%10]),"round")
	else:
		g.solid(p+Vector3.UP*0.78,Vector3(0.92,0.12,1.72),OAK,S.BOARD)
		for dx in [-1,1]:
			for dz in [-1,1]:
				g.part(p+Vector3(dx*0.37,0.38,dz*0.74),Vector3(0.1,0.76,0.1),DARK,"box",S.WOOD)
		g.solid(p-axis*0.74+Vector3.UP*0.23,Vector3(0.4,0.46,0.54),DARK,S.WOOD)
		if use == "study":
			for i in 3:
				g.part(p+Vector3.UP*(0.88+i*0.078),Vector3(0.29,0.078,0.42),Color(PALETTE[(form+i)%10]))
		else:
			for j in [-1,1]:
				g.part(p+Vector3.UP*0.87+back*j*0.47,Vector3(0.29,0.04,0.29),LINEN,"round")
