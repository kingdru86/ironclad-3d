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
func create_model(key: String) -> Node3D:
	if not enabled or not MODELS.has(key):
		return null
	var path := "res://modules/beast-kings/%s.glb" % MODELS[key]
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D if scene else null
