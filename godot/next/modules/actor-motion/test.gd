extends SceneTree

const Player := preload("res://scripts/player_controller.gd")
const Remote := preload("res://modules/world-network/remote_avatar.gd")
const Monster := preload("res://modules/combat/monster_avatar.gd")
const Manager := preload("res://scripts/module_manager.gd")
var failures := 0
var player: CharacterBody3D


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var manager := Manager.new()
	manager.initialize_catalog("res://modules/modules.json", {"core-world":RefCounted.new(), "core-auth":RefCounted.new(), "core-social":RefCounted.new()})
	var provider = manager.modules["actor-motion"].provider
	player = Player.new()
	root.add_child(player)
	var remote := Remote.new("Peer", "Warrior", 9)
	var hound := Monster.new(2,"rust_hound","Hound")
	var raider := Monster.new(3,"scrap_raider","Raider")
	var infected := Monster.new(4,"infected_RustHound","Zombie Rust Hound")
	var walker := Monster.new(5,"undead_walker","Zombie")
	for actor in [remote, hound, raider, infected, walker]:
		root.add_child(actor)
	provider.app_tick(0.1,self)
	check(provider.actors.size() == 6, "local, remote, hound and raider")
	for item in provider.actors.values():
		var rig: Skeleton3D = item.model.find_children("*","Skeleton3D",true,false)[0]
		check(rig.get_bone_count() == (45 if item.kind in ["rust_hound","infected_RustHound"] else 75), "bone count")
		for clip in ["Walk","Run","Idle","Jump","Fall","Land","Attack","Hurt","Down"]:
			check(item.anim.has_animation(clip), clip)
		if item.kind in ["rust_hound","infected_RustHound"]:
			var part: MeshInstance3D = rig.find_children("*","MeshInstance3D",true,false)[0]
			var arrays := part.mesh.surface_get_arrays(0)
			check(arrays[Mesh.ARRAY_INDEX].size()==150000,"50k hound")
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			for i in range(0,weights.size(),4):
				if absf(weights[i]+weights[i+1]+weights[i+2]+weights[i+3]-1.0)>0.001:
					check(false,"hound skin normalization")
					break
			var skin: ShaderMaterial = item.tissue
			check(skin!=null and skin.get_shader_parameter("contraction") is Vector2,"hound tissue response")
			if item.kind=="infected_RustHound": check(skin.get_shader_parameter("morph")==2,"decayed skin")
		var before := rig.get_bone_global_pose(5)
		item.anim.play("Run")
		item.anim.advance(0.13)
		check(not rig.get_bone_global_pose(5).is_equal_approx(before), "pose responds")
		manager.event_bus.publish("actor.action", {"key":item.key, "action":"Attack", "focus":Vector3(1,0,1)})
		check(item.anim.current_animation == "Attack", "combat cue")
		item.lock = 0.0
		if item.kind=="undead_walker":
			item.injury.set_cuts(Vector4(0,0,1,0))
			provider._drive(item,.1)
			check(item.injury.tree.active,"low resting pose")
			check(item.injury.tree.get("parameters/playback").get_current_node()=="Crawl","resting crawl")
			item.anchor.position.x+=.28
			provider._drive(item,.1)
			check(item.injury.tree.callback_mode_process==AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE,"crawl resumes")
			manager.event_bus.publish("actor.action", {"key":item.key, "action":"Hurt"})
			check(not item.injury.tree.active and item.anim.current_animation=="Hurt","action override")
	var local = provider.actors[player.model.get_instance_id()]
	player.velocity = Vector3(0,0,4)
	provider.app_tick(0.25,self)
	check(local.anim.current_animation == "Walk","walking")
	player.velocity = Vector3(0,0,7)
	provider.app_tick(0.25,self)
	check(local.anim.current_animation == "Run","running")
	player.enabled = true
	player.velocity = Vector3.UP * 3
	provider.app_tick(0.1,self)
	check(local.anim.current_animation == "Jump","takeoff")
	player.velocity = Vector3.DOWN * 3
	provider.app_tick(0.1,self)
	check(local.anim.current_animation == "Fall","falling")
	player.enabled = false
	provider.app_tick(0.1,self)
	check(local.anim.current_animation == "Land","landing")
	manager.disable("actor-motion")
	check(player.model.get_child(0).visible and provider.actors.is_empty(),"restore originals")
	manager.enable("actor-motion")
	manager.modules["actor-motion"].provider.app_tick(0.1,self)
	check(not player.model.get_child(0).visible,"restore rig")
	manager.disable("actor-motion")
	for actor in [remote,hound,raider,infected,walker,player]:
		actor.free()
	print("Actor motion failures: ", failures)
	quit(1 if failures else 0)
