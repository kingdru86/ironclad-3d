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
	for actor in [remote, hound, raider]:
		root.add_child(actor)
	provider.app_tick(0.1,self)
	check(provider.actors.size() == 4, "local, remote, hound and raider")
	for item in provider.actors.values():
		var rig: Skeleton3D = item.model.find_children("*","Skeleton3D",true,false)[0]
		check(rig.get_bone_count() == 75, "bone count")
		for clip in ["Walk","Run","Idle","Jump","Fall","Land","Attack","Hurt","Down"]:
			check(item.anim.has_animation(clip), clip)
		var before := rig.get_bone_global_pose(5)
		item.anim.play("Run")
		item.anim.advance(0.13)
		check(not rig.get_bone_global_pose(5).is_equal_approx(before), "pose responds")
		manager.event_bus.publish("actor.action", {"key":item.key, "action":"Attack", "focus":Vector3(1,0,1)})
		check(item.anim.current_animation == "Attack", "combat cue")
		item.lock = 0.0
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
	# actor.hold: the local player holds the sword; the built-in blade is hidden; "" gives it back.
	var rig: Skeleton3D = local.model.find_children("*","Skeleton3D",true,false)[0]
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"res://modules/items/models/sword.glb"})
	check(rig.get_node_or_null("HeldItem") != null and rig.get_node_or_null("HideBuiltInBlade") != null, "holds the sword and hides the built-in blade")
	check(local.held.ends_with("sword.glb"), "remembers what it holds")
	for item in provider.actors.values():
		if item.key != "local":
			check(item.held == "", "other actors are untouched")
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"res://modules/items/models/sword.glb"})
	check(rig.get_children().filter(func(c): return c.name.begins_with("HeldItem")).size() == 1, "holding the same model again adds nothing")
	await process_frame
	await process_frame
	var hider = rig.get_node("HideBuiltInBlade")
	check(hider is SkeletonModifier3D and hider.active and rig.find_bone("Blade") >= 0, "a skeleton modifier shrinks the built-in blade after each animation step")
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"user://evil.glb"})
	await process_frame
	check(local.held == "" and rig.get_node_or_null("HeldItem") == null, "a path outside the game gives the built-in blade back")
	await process_frame
	check(rig.get_node_or_null("HideBuiltInBlade") == null, "and stops hiding it")
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"res://modules/items/models/sword.glb"})
	manager.disable("actor-motion")
	check(player.model.get_child(0).visible and provider.actors.is_empty(),"restore originals")
	manager.enable("actor-motion")
	manager.modules["actor-motion"].provider.app_tick(0.1,self)
	check(not player.model.get_child(0).visible,"restore rig")
	manager.disable("actor-motion")
	for actor in [remote,hound,raider,player]:
		actor.free()
	print("Actor motion failures: ", failures)
	quit(1 if failures else 0)
