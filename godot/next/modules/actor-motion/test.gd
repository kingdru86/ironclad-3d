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
	check(str(local.held.get("right", "")).ends_with("sword.glb"), "remembers what it holds")
	for item in provider.actors.values():
		if item.key != "local":
			check(item.held.is_empty(), "other actors are untouched")
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"res://modules/items/models/sword.glb"})
	check(rig.get_children().filter(func(c): return c.name.begins_with("HeldItem")).size() == 1, "holding the same model again adds nothing")
	var ahead: Vector3 = rig.get_node("HeldItem").get_child(0).transform.basis.y
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"res://modules/items/models/sword.glb", "grip":"upright"})
	await process_frame
	check(absf(ahead.dot(local.sockets["right"].get_child(0).transform.basis.y)) < 0.01, "an upright grip turns the held model a quarter turn")
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"res://modules/items/models/sword.glb"})
	await process_frame
	await process_frame
	await process_frame
	var hider = rig.get_node("HideBuiltInBlade")
	check(hider is SkeletonModifier3D and hider.active and rig.find_bone("Blade") >= 0, "a skeleton modifier shrinks the built-in blade after each animation step")
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"user://evil.glb"})
	await process_frame
	check(local.held.is_empty() and rig.get_node_or_null("HeldItem") == null, "a path outside the game gives the built-in blade back")
	await process_frame
	check(rig.get_node_or_null("HideBuiltInBlade") == null, "and stops hiding it")
	# A float grip: the orb floats above the open left palm; only the left hand floats things.
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"left", "model":"res://modules/items/models/orb.glb", "grip":"float"})
	var floating = rig.get_node_or_null("FloatingItem")
	check(floating is SkeletonModifier3D and is_instance_valid(floating.item) and not floating.reading, "a float grip floats the orb above the left palm")
	await process_frame
	await process_frame
	var palm: Vector3 = rig.get_bone_global_pose(rig.find_bone("LHand")).origin
	check(floating.item.position.y > palm.y, "and it floats above the hand")
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"left", "model":"res://modules/items/models/tome.glb", "grip":"float_read"})
	await process_frame
	var reader = local.sockets.get("left")
	check(reader != null and reader != floating and reader.reading, "a tome floats open, tilted like a page being read")
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"left", "model":"res://modules/items/models/orb.glb", "grip":"spin"})
	await process_frame
	check(local.held.get("left", "") == "", "an unknown grip falls back to the plain one, which this rig cannot hold")
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"right", "model":"res://modules/items/models/orb.glb", "grip":"float"})
	check(not local.held.has("right"), "the right hand never floats an item")
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"right", "model":""})
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"left", "model":""})
	await process_frame
	check(rig.get_node_or_null("FloatingItem") == null, "letting go removes the floating item")
	# A bow: carried standing straight up at the palm, whatever the arm does, string to the body.
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"right", "model":"res://modules/items/models/bow.glb", "grip":"stand"})
	var carried = local.sockets.get("right")
	check(carried is SkeletonModifier3D and is_instance_valid(carried.item), "a stand grip carries the bow in the right hand")
	await process_frame
	await process_frame
	var limbs: Vector3 = carried.item.transform.basis.y.normalized()
	var up_rest: Vector3 = (rig.get_bone_global_rest(rig.find_bone("Head")).origin - rig.get_bone_global_rest(rig.find_bone("Pelvis")).origin).normalized()
	check(limbs.dot(up_rest) > 0.95, "the bow stands straight up (only a slight lean)")
	var palm_at: Vector3 = rig.get_bone_global_pose(rig.find_bone("RHand")).origin
	check(carried.item.position.distance_to(palm_at) < 0.15, "it sits in the hand")
	check(rig.get_node_or_null("HideBuiltInBlade") != null, "and the rig's own blade is hidden while it is held")
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"right", "model":""})
	await process_frame
	check(rig.get_node_or_null("Carried") == null, "letting go removes the bow")
	# A staff: held in both hands, the shaft slanting up across the body.
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"right", "model":"res://modules/items/models/staff.glb", "grip":"two_hand"})
	var both = local.sockets.get("right")
	check(both is SkeletonModifier3D and is_instance_valid(both.item), "a two_hand grip holds the staff")
	await process_frame
	await process_frame
	var right_hand: Vector3 = both.hands[0]
	var left_hand: Vector3 = both.hands[1]
	var shaft_at: Vector3 = both.item.position
	var shaft: Vector3 = both.item.transform.basis.y.normalized()
	var off_shaft := func(p: Vector3) -> float: return ((p - shaft_at) - shaft * (p - shaft_at).dot(shaft)).length()
	check(off_shaft.call(right_hand) < 0.12 and off_shaft.call(left_hand) < 0.12, "both hands are on the shaft (%.2f, %.2f m off)" % [off_shaft.call(right_hand), off_shaft.call(left_hand)])
	check(left_hand.y > right_hand.y, "the left hand holds higher up")
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"left", "model":"res://modules/items/models/staff.glb", "grip":"two_hand"})
	check(not local.held.has("left"), "a two-handed hold is sent for the right hand only")
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"right", "model":""})
	await process_frame
	check(rig.get_node_or_null("HeldTwoHanded") == null, "letting go removes it")
	# actor.body: another model for one actor; what it holds carries over, and the left hand works on a rig that has the bone.
	var built := []
	manager.event_bus.published.connect(func(topic, message): if topic == "actor.built": built.append(message))
	manager.event_bus.publish("actor.hold", {"key":"local", "model":"res://modules/items/models/sword.glb"})
	manager.event_bus.publish("actor.hold", {"key":"local", "hand":"left", "model":"res://modules/items/models/sword.glb"})
	check(not local.held.has("left"), "a rig without a left grip holds nothing there")
	manager.event_bus.publish("actor.body", {"key":"local", "model":"res://modules/appearance/bodies/male_lod1.glb"})
	provider.app_tick(0.1,self)
	local = provider.actors[player.model.get_instance_id()]
	check(built.size() == 1 and built[0].key == "local" and built[0].model == local.model, "tells others about the new model")
	check(local.held.size() == 2, "both hands hold a sword")
	manager.event_bus.publish("actor.body", {"key":"local", "model":"user://evil.glb"})
	provider.app_tick(0.1,self)
	local = provider.actors[player.model.get_instance_id()]
	check(built.size() == 2 and str(built[1].path).ends_with("actor-motion/Player.glb"), "a path outside the game gives the usual model back")
	for item in provider.actors.values():
		for mesh in item.model.find_children("*","MeshInstance3D",true,false):
			if mesh.get_parent() is Skeleton3D:
				check(mesh.material_override is ShaderMaterial, "shows its own colours")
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
