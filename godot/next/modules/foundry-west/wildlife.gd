extends Node3D
## Wild animals in their habitats: each roams near home, warns or hunts players who come close,
## and returns home. Visual and local only; the server owns monsters that fight.

const Beast = preload("res://modules/foundry-west/beast.gd")
# Home, defensive warning distance (zero for hunters), pursuit radius, speed, shoulder height, coat
const HABITATS := {
	"BrownBear": [Vector2(-362,-122), 10.0, 5.0, 5.4, 1.24, "795039"],
	"WildBoar": [Vector2(-362,108), 8.0, 4.0, 5.8, 0.86, "594439"],
	"TimberWolf": [Vector2(-622,115), 0.0, 17.0, 6.1, 0.81, "827e75"],
	"Cougar": [Vector2(-622,-110), 0.0, 20.0, 6.7, 0.73, "bf844f"]
}
var player: CharacterBody3D

func populate(grain: Texture2D):
	for species in HABITATS:
		var actor := Beast.new()
		actor.name = species
		add_child(actor)
		actor.setup(species,HABITATS[species],grain)

func _physics_process(delta):
	if not is_instance_valid(player) or not player.enabled:
		return
	var target := Vector2(player.position.x,player.position.z)
	for actor in get_children():
		actor.advance(delta,target)
