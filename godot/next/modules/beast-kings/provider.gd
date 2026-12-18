extends RefCounted
## Presentation only. Never register these models as normal wilderness spawns.
const MODELS := {
	"great_bear": "GreatBear",
	"great_bear_reared": "GreatBearReared",
	"dire_wolf": "DireWolf",
	"elder_komodo": "ElderKomodo",
	"roc": "Roc",
	"world_serpent": "WorldSerpent"
}
var enabled := false

func module_enable(_manager) -> bool:
	enabled = true
	return true

func module_disable(_manager) -> bool:
	enabled = false
	return true

## The caller owns the instance. Do not accept file paths from the network.
const Detail = preload("res://modules/beast-kings/detail.gd")

func create_model(key: String, first_tier := 0, minimum_tier := -1) -> Node3D:
	if not enabled or not MODELS.has(key):
		return null
	var limit := clampi(minimum_tier,0,4)
	if minimum_tier<0 and OS.has_feature("mobile"): limit = 1
	var tier := clampi(first_tier,limit,4)
	var path := Detail.path_for(MODELS[key],tier)
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if not scene: return null
	var actor := scene.instantiate() as Node3D
	var detail := Detail.new()
	detail.name = "Detail"
	actor.add_child(detail)
	detail.setup(MODELS[key],actor.find_children("*","MeshInstance3D",true,false)[0],tier,limit)
	var player := actor.get_node("AnimationPlayer") as AnimationPlayer
	player.get_animation("Breathe").loop_mode = Animation.LOOP_LINEAR
	player.play("Breathe")
	return actor
