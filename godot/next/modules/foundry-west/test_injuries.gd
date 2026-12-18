extends SceneTree
const Factory = preload("res://modules/foundry-west/provider.gd")
var failures := 0

func _initialize():
	call_deferred("run")

func run():
	var factory := Factory.new()
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../server/modules/combat/manifest.json")).config.defaults
	var count := 0
	for group in cfg.spawns:
		for code in group.get("variants",{}):
			if code=="infected_RustHound": continue
			var colors := {}
			for i in 8:
				var actor = factory.monster_appearance(code,19,i)
				root.add_child(actor)
				actor.drive(0.11,2.0)
				actor.strike()
				actor.drive(0.14,3.1)
				colors[actor.material.get_shader_parameter("tint")] = true
				if actor.look!=i or actor.material.get_shader_parameter("style")!=i: failures+=1
				if actor.wild:
					if actor.wild.eyes[0].visible==(i==0): failures+=1
					if actor.wild.paws[2].visible==(i==1): failures+=1
					if actor.wild.shins[1].visible==(i==2): failures+=1
				actor.free()
				count+=1
			if colors.size()!=8: failures+=1
	print("Tested ",count," infected fauna appearances, failures ",failures)
	quit(int(failures>0 or count!=520))
