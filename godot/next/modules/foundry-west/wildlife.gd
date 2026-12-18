extends Node3D

const Beast = preload("res://modules/foundry-west/beast.gd")
const Catalog = preload("res://modules/foundry-west/species.gd")
var player: CharacterBody3D
var habitats := {}
var forms := {}
var active := {}
var texture: Texture2D

func populate(grain: Texture2D):
	texture = grain
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Ten clearings per lane. Keep original encounters in their old homes.
	var i := 0
	for x in [-362,-622,-482,-738]:
		for z in [-134,-108,-82,-56,-30,30,56,82,108,134]:
			var kind: String = Catalog.SPECIES.keys()[i]
			var location := Vector2(x,z)
			if kind=="BrownBear": location.y = -122
			if kind=="TimberWolf": location.y = 115
			if kind=="Cougar": location.y = -110
			if x==-482 and abs(z)==30: location.x = -477
			habitats[kind] = location
			forms[kind] = rng.randi_range(0,5)
			i += 1

func spawn(kind: String):
	if active.has(kind): return active[kind]
	var actor := Beast.new()
	actor.name = kind
	add_child(actor)
	actor.setup(kind,habitats[kind],texture,forms[kind])
	active[kind] = actor
	return actor

func stream(target: Vector2):
	var nearest := ""
	var best := 75.0
	for kind in habitats:
		var d := target.distance_to(habitats[kind])
		if active.has(kind):
			if d>95:
				active[kind].queue_free()
				active.erase(kind)
		elif d<best:
			best = d
			nearest = kind
	if nearest!="":
		spawn(nearest)

func _physics_process(delta):
	if not is_instance_valid(player) or not player.enabled:
		return
	var target := Vector2(player.position.x,player.position.z)
	stream(target)
	for actor in active.values():
		actor.advance(delta,target)
