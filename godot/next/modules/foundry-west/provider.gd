extends RefCounted
## Foundry West (client): builds the playable map around Foundry City (the village, housing,
## farms, landscape, wildlife and birds) and keeps detail near the player.

const Housing = preload("res://modules/foundry-west/housing.gd")
const Detail = preload("res://modules/foundry-west/detailing.gd")
const Geometry = preload("res://modules/foundry-west/geometry.gd")
const Map = preload("res://modules/foundry-west/map.gd")
const Village = preload("res://modules/foundry-west/village.gd")
const DetailSwitch = preload("res://modules/foundry-west/detail_switch.gd")
const RangeScaler = preload("res://modules/foundry-west/range_scaler.gd")
const Timber := Color("4c3530")
const Stone := Color("737580")
const Chunk := SectorIndex.CHUNK_SIZE_M
var footprints := []
var plans := []
var wildlife: Node3D

## The island maps (column, row) this module builds itself: Foundry City and the mill farmland
## west of it. World-map modules leave them alone.
func built_maps() -> Array:
	return [Vector2i(3, 3), Vector2i(2, 3)]

func build_environment(parent: Node3D, env: Environment) -> Rect2:
	plans.clear()
	var g := Geometry.new(parent)
	g.shapes["wheat"] = Detail.wheat_mesh()
	var land := Rect2(-1.5 * Chunk, -0.5 * Chunk, 2 * Chunk, Chunk)
	g.solid(Vector3(-Chunk / 2, -0.5, 0), Vector3(land.size.x, 1, land.size.y), Color("769451"), Geometry.Surface.GRASS)
	_city(g)
	preload("res://modules/foundry-west/pasture.gd").new().install(g)
	_farms(g)
	var terrain := preload("res://modules/foundry-west/landscape.gd").new()
	terrain.plant(g)
	g.finish()
	var birds := preload("res://modules/foundry-west/birds.gd").new()
	birds.name = "SkyBirds"
	parent.add_child(birds)
	parent.add_child(DetailSwitch.new(birds, 2))
	var residents := preload("res://modules/foundry-west/residents.gd").new()
	residents.name = "ResidentBirds"
	parent.add_child(residents)
	parent.add_child(DetailSwitch.new(residents, 1))
	residents.populate(terrain,g.material.get_shader_parameter("grain"))
	wildlife = preload("res://modules/foundry-west/wildlife.gd").new()
	wildlife.name = "Wildlife"
	parent.add_child(wildlife)
	parent.add_child(DetailSwitch.new(wildlife, 1))
	wildlife.populate(g.material.get_shader_parameter("grain"))
	footprints = g.footprints
	# Lower graphics detail draws distant scenery closer in (see range_scaler.gd).
	parent.add_child(RangeScaler.new())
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
	plans.append_array(Village.build(g, _house))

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
	Village._windmill(g, Vector3(-512, 0, -28))
	for x in Geometry.FIELDS:
		for side in [-1, 1]:
			Detail.field(g, x, side)
