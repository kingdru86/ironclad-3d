extends RefCounted

const Housing = preload("res://modules/foundry-west/housing.gd")
const Detail = preload("res://modules/foundry-west/detailing.gd")
const Geometry = preload("res://modules/foundry-west/geometry.gd")
const Map = preload("res://modules/foundry-west/map.gd")
const Timber := Color("4c3530")
const Stone := Color("737580")
const Brass := Color("dda354")
const City := WorldConfig.SAFE_CITY_FOOTPRINT_M
const Chunk := SectorIndex.CHUNK_SIZE_M
var footprints := []
var plans := []
var wildlife: Node3D

func build_environment(parent: Node3D, env: Environment) -> Rect2:
	plans.clear()
	var g := Geometry.new(parent)
	g.shapes["wheat"] = Detail.wheat_mesh()
	var land := Rect2(-1.5 * Chunk, -0.5 * Chunk, 2 * Chunk, Chunk)
	g.solid(Vector3(-Chunk / 2, -0.5, 0), Vector3(land.size.x, 1, land.size.y), Color("769451"), Geometry.Surface.GRASS)
	g.part(Vector3(0, -0.04, 0), Vector3(City.x, 0.1, City.y), Color("94877a"), "box", Geometry.Surface.PAVING)
	g.part(Vector3(0, -0.03, 0), Vector3(400, 0.1, 10), Color("ae9c85"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 1)
	g.part(Vector3(0, -0.025, 0), Vector3(10, 0.1, 400), Color("ae9c85"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 1)
	g.part(Vector3(0, -0.01, 0), Vector3(15.4, 0.1, 18), Color("9e978e"), "box", Geometry.Surface.PAVING, Basis.IDENTITY, 3)
	_city(g)
	_cottage_rows(g)
	preload("res://modules/foundry-west/pasture.gd").new().install(g)
	_farms(g)
	var terrain := preload("res://modules/foundry-west/landscape.gd").new()
	terrain.plant(g)
	g.finish()
	var birds := preload("res://modules/foundry-west/birds.gd").new()
	birds.grain = g.material.get_shader_parameter("grain")
	birds.name = "SkyBirds"
	parent.add_child(birds)
	var residents := preload("res://modules/foundry-west/residents.gd").new()
	residents.name = "ResidentBirds"
	parent.add_child(residents)
	residents.populate(terrain,g.material.get_shader_parameter("grain"))
	wildlife = preload("res://modules/foundry-west/wildlife.gd").new()
	wildlife.name = "Wildlife"
	parent.add_child(wildlife)
	wildlife.populate(g.material.get_shader_parameter("grain"))
	footprints = g.footprints
	env.fog_enabled = true
	env.fog_density = 0.004
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://modules/foundry-west/sky.gdshader")
	sky.set_shader_parameter("cloud_noise",g.turf.get_shader_parameter("variation"))
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d7e6ff")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.sky.sky_material = sky
	env.tonemap_exposure = 0.78
	env.fog_light_color = env.background_color
	env.ambient_light_energy = 0.46
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	return land.grow(-1)

func configure_lighting(parent: Node3D, sun: DirectionalLight3D, env: Environment):
	var daylight := preload("res://modules/foundry-west/daylight.gd").new()
	daylight.name = "Daylight"
	daylight.bind(sun,env)
	parent.add_child(daylight)

func build_map(hud: Control, player: CharacterBody3D, status: Label):
	wildlife.player = player
	var map := Map.new()
	map.player = player
	map.status = status
	map.footprints = footprints
	hud.add_child(map)

func _city(g: Geometry):
	for side in [-1, 1]:
		for half in [-1, 1]:
			g.solid(Vector3(side * 199, 3, half * 102), Vector3(2, 6, 196), Stone)
			g.solid(Vector3(half * 102, 3, side * 199), Vector3(196, 6, 2), Stone)
			g.solid(Vector3(side * 197, 5, half * 7), Vector3(6, 10, 6), Stone)
			g.solid(Vector3(half * 7, 5, side * 197), Vector3(6, 10, 6), Stone)
		g.solid(Vector3(side * 197, 6, 0), Vector3(5, 3, 8), Timber)
		g.solid(Vector3(0, 6, side * 197), Vector3(8, 3, 5), Timber)
	Detail.fortifications(g)
	var lots := ["farmhouse", "apartment", "clinic", "blacksmith", "manor", "tannery"]
	var halls := WorldConfig.CLASS_GUILDHALLS
	for row in 6:
		var z: int = [-152, -86, -26, 26, 86, 152][row]
		for col in 8:
			var x: int = [-166, -117, -67, -24, 24, 67, 117, 166][col]
			var kind: String = lots[(row + col) % lots.size()]
			var size: Vector3 = WorldConfig.BUILDING_DIMENSIONS[kind]
			var title := ""
			if row in [1, 2, 3] and col in [3, 4]:
				var spec: Dictionary = halls[(row - 1) * 2 + col - 3]
				size = spec.size
				title = spec.name
			elif row == 2 and col == 2:
				title = "Foundry Bank"
			elif row == 2 and col == 5:
				title = "Market Hall"
			var open := col in [3, 4] or (col in [2, 5] and row in [1, 2, 3, 4]) or (row == 2 and col in [0, 7])
			var residential := title.is_empty() and kind in ["farmhouse","manor","apartment"]
			var layout := {}
			if residential:
				var id := plans.size()
				layout = Housing.plan(id%15,6 if id==15 else (row*8+col)%15,Vector2(size.x,size.z))
				plans.append(layout)
				open = true
			_house(g, Vector3(x, 0, z), size, open, title, layout)
			# Brick entry courts rest just above the flagstone plane.
			var apron := Vector3(x,0.006,z-signi(z)*(size.z*0.5+1.44))
			g.part(apron,Vector3(minf(size.x,9.6),0.022,2.88),Color("aa674a"),"box",Geometry.Surface.BRICK,Basis.IDENTITY,(row+col*3)%10)
			if kind == "blacksmith" and title.is_empty():
				for offset in [-3, 0, 3]:
					Detail.chimney(g, Vector3(x+offset,0,z), 17.0 + offset)
	for x in range(-180, 181, 20):
		for side in [-1, 1]:
			var p := Vector3(x, 0, side * 6)
			if x == 0:
				p.x = side * 6
			g.solid(p + Vector3.UP * 2, Vector3(0.24, 4, 0.24), Timber)
			g.part(p + Vector3.UP * 0.24, Vector3(0.51, 0.48, 0.51), Stone)
			for y in [0.55, 3.58, 4.36]:
				g.part(p + Vector3.UP * y, Vector3(0.62, 0.09, 0.62), Timber)
			g.part(p + Vector3.UP * 4, Vector3(0.55, 0.75, 0.55), Color("ffcc73"))
			g.part(p + Vector3.UP * 4.5, Vector3(0.8, 0.32, 0.8), Timber, "pine")
			g.part(p + Vector3(0.55, 2.8, 0), Vector3(0.92, 1.6, 0.09), Color("9b2739"))
			g.part(p + Vector3(0.55, 3.6, 0), Vector3(1.3, 0.12, 0.15), Brass)

func _house(g: Geometry, p: Vector3, size: Vector3, open: bool, title := "", layout := {}):
	var w := size.x
	var d := size.z
	var h := size.y - minf(2.4, size.y - 3.8)
	var front := 1 if p.z < 0 else -1
	var face := p + Vector3(0, 0, front * (d / 2 - 0.15))
	var brick := int(absf(p.x) + absf(p.z)) % 3 == 0 or p.x < -200
	var plaster := Color("ab674c") if brick else (Color("cab693") if open else Color("9a8b84"))
	var finish := Geometry.Surface.BRICK if brick else Geometry.Surface.PLASTER
	var style: int = layout.get("finish",1 if brick else 8)
	if not layout.is_empty():
		plaster = Color(Housing.PALETTE[style])
		finish = Geometry.Surface.SIDING
		Housing.furnish(g,p,front,layout)
	Detail.building(g, p, size, h, face, front, open)
	if title != "" and w >= 12:
		Detail.barrel(g, face + Vector3(2.63,0,front*1.12))
		Detail.crate(g, face + Vector3(-3.48,0,front*1.21))
		Detail.barrel(g, face + Vector3(-2.37,0,front*1.08))
	g.footprints.append(Rect2(Vector2(p.x, p.z) - Vector2(w, d) / 2, Vector2(w, d)))
	if open:
		preload("res://modules/foundry-west/door.gd").new().install(g.root,face,front,Timber,g.material.get_shader_parameter("grain"))
		var door := WorldConfig.STANDARD_DOOR
		var wing := (w - door.x) / 2
		for side in [-1, 1]:
			g.solid(p + Vector3(side * (w / 2 - 0.15), h / 2, 0), Vector3(0.3, h, d - 0.6), plaster, finish, style)
			g.solid(face + Vector3(side * (wing + door.x) / 2, h / 2, 0), Vector3(wing, h, 0.3), plaster, finish, style)
		g.solid(p + Vector3(0, h / 2, -front * (d / 2 - 0.15)), Vector3(w, h, 0.3), plaster, finish, style)
		g.solid(face + Vector3(0, (h + door.y) / 2, 0), Vector3(door.x, h - door.y, 0.3), Timber)
		g.solid(p + Vector3.UP * 3.65, Vector3(w - 0.6, 0.3, d - 0.6), Timber)
	else:
		g.solid(p + Vector3.UP * h / 2, Vector3(w, h, d), plaster, finish, style)
		g.part(face + Vector3(0, 1.25, front * 0.17), Vector3(1.6, 2.5, 0.1), Timber)
	for x in [-w / 2, -0.91, 0.91, w / 2]:
		g.part(face + Vector3(x, h / 2, front * 0.2), Vector3(0.22, h, 0.25), Timber)
	for side in [-1, 1]:
		for y in [0.36, h - 0.22]:
			g.part(p + Vector3(side * w / 2, y, 0), Vector3(0.26, 0.38, d), Timber)
		for bay in range(-int(d / 2) + 3, int(d / 2), 5):
			var pane := p + Vector3(side * (w / 2 + 0.1), 2, bay)
			g.part(pane, Vector3(0.2, 2, 1.55), Timber)
			g.part(pane + Vector3.RIGHT * side * 0.12, Vector3(0.1, 1.7, 1.28), Color("769097"), "box", Geometry.Surface.GLASS)
			g.part(pane + Vector3.RIGHT * side * 0.2, Vector3(0.1, 1.75, 0.1), Timber)
			g.part(pane + Vector3.RIGHT * side * 0.2, Vector3(0.1, 0.1, 1.3), Timber)
	for level in range(0, floori(h - 2), 4):
		for side in [-1, 1]:
			var glass := face + Vector3(side * w * 0.28, level + 1.8, front * 0.2)
			g.part(glass + Vector3(0, -0.95, front * 0.11), Vector3(1.83, 0.14, 0.48), Stone)
			g.part(glass + Vector3(0, 0.98, front * 0.08), Vector3(1.72, 0.16, 0.38), Timber)
			g.part(glass + Vector3(0, 0, front * 0.15), Vector3(1.32, 0.09, 0.08), Timber)
			g.part(glass, Vector3(1.45, 1.8, 0.14), Timber)
			g.part(glass + Vector3(0, 0, front * 0.09), Vector3(1.2, 1.52, 0.08), Color("769097"), "box", Geometry.Surface.GLASS)
			g.part(glass + Vector3(0, 0, front * 0.15), Vector3(0.1, 1.6, 0.08), Timber)
	for y in [0.36, h - 0.22]:
		for side in [-1, 1]:
			g.part(face + Vector3(side * (w + 2) / 4, y, front * 0.21), Vector3((w - 2) / 2, 0.38, 0.22), Timber)
	g.part(p + Vector3.UP * size.y, Vector3(0.36, 0.22, d + 1.1), Timber)
	g.part(p + Vector3.UP * h, Vector3(w + 0.6, 0.3, d + 0.6), Timber)
	g.part(p + Vector3.UP * (size.y + h) / 2, Vector3(w + 1, size.y - h, d + 1), Color("344955") if open else Color("963f30"), "gable")
	if title != "":
		g.part(face + Vector3(0, 3.12, front * 0.4), Vector3(6, 0.8, 0.2), Timber)
		g.sign_at(face + Vector3(0, 3.12, front * 0.52), title, front > 0)

func _farms(g: Geometry):
	_house(g, Vector3(-500, 0, -30), WorldConfig.BUILDING_DIMENSIONS.lumber_mill, true, "Old Mill Cellar")
	_house(g, Vector3(-500, 0, 30), WorldConfig.BUILDING_DIMENSIONS.barn_silo, true, "Granary")
	g.solid(Vector3(-512, 7, -28), Vector3(6, 14, 6), Color("ded0a6"))
	g.part(Vector3(-512, 16, -28), Vector3(10, 4, 10), Color("803e30"), "pine")
	var rotor := Node3D.new()
	rotor.position = Vector3(-512, 10, -24)
	g.root.add_child(rotor)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = i * PI / 2
		rotor.add_child(arm)
		for blade in [false, true]:
			var piece := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.3, 5, 0.12) if blade else Vector3(0.24, 8, 0.24)
			piece.mesh = box
			piece.position = Vector3(0.7, 5.4, 0) if blade else Vector3(0, 4, 0)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("e5cda1") if blade else Timber
			piece.material_override = mat
			arm.add_child(piece)
	rotor.create_tween().set_loops().tween_property(rotor, "rotation:z", TAU, 18.0).from(0.0)
	for x in Geometry.FIELDS:
		for side in [-1, 1]:
			Detail.field(g, x, side)

func _cottage_rows(g: Geometry):
	var names := ["Wren Cottage","Orchard House","Flax House","Hearth Cottage","Willow House","Millstone House"]
	for i in 6:
		var front := 1 if i<3 else -1
		var center := Vector3([-117,-67,67][i%3],0,-57*front)
		var layout := Housing.plan(i%4,8+i)
		var size := Vector3(layout.size.x,6.4+0.31*(i%3),layout.size.y)
		plans.append(layout)
		_house(g,center,size,true,names[i],layout)
		var apron := center+Vector3(0,0.006,front*(size.z/2+1.45))
		g.part(apron,Vector3(8.6,0.022,2.9),Color("97624b"),"box",Geometry.Surface.BRICK,Basis.IDENTITY,3+i)
		Detail.barrel(g,apron+Vector3(2.78,0,front*0.66))
		var stack := center+Vector3(2.15,size.y-1.0,-front*2)
		g.part(stack,Vector3(0.84,3.0,0.78),Color("955442"),"box",Geometry.Surface.BRICK)
		g.part(stack+Vector3.UP*1.49,Vector3(1.02,0.16,0.96),Stone)

var infected_grain: Texture2D

func monster_visual(code: String, id: int) -> Node3D:
	return monster_appearance(code,id,id%8)

func monster_appearance(code: String, id: int, look: int) -> Node3D:
	const Infected = preload("res://modules/foundry-west/infected.gd")
	if not code.begins_with("infected_"): return null
	var species := code.trim_prefix("infected_")
	if not Infected.supports(species): return null
	if infected_grain == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.065
		var tile := noise.get_seamless_image(256,256)
		tile.generate_mipmaps()
		infected_grain = ImageTexture.create_from_image(tile)
	return Infected.new(species,id,infected_grain,look)
