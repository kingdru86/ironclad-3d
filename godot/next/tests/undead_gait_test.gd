extends SceneTree

const Motion = preload("res://modules/actor-motion/provider.gd")
const Monster = preload("res://modules/combat/monster_avatar.gd")
const Factory = preload("res://modules/foundry-west/provider.gd")
var failures := 0

func check(ok: bool, label: String):
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func compare(player: AnimationPlayer, path: String, joint: String, action: String):
	var original = load(path).instantiate()
	var clips: AnimationPlayer = original.get_node("AnimationPlayer")
	var healthy := clips.get_animation("Walk")
	var stiff := player.get_animation("Walk")
	check(healthy!=stiff and is_equal_approx(healthy.length,stiff.length),path+" isolated clip, same duration")
	check(player.get_animation(action)==clips.get_animation(action),path+" unchanged action")
	var limited := false
	for i in healthy.get_track_count():
		if not str(healthy.track_get_path(i)).ends_with(":"+joint): continue
		for k in healthy.track_get_key_count(i):
			var a: Quaternion = healthy.track_get_key_value(i,k)
			var b: Quaternion = stiff.track_get_key_value(i,k)
			if a.get_angle()>0.02 and b.get_angle()<a.get_angle()*0.65: limited = true
			if k>0:
				check(stiff.track_get_key_time(i,k)>stiff.track_get_key_time(i,k-1),"ordered stride")
	check(limited,path+" limited joint travel")
	original.free()

func _initialize():
	call_deferred("verify")

func verify():
	var motion := Motion.new()
	for row in [["undead_walker","ScrapRaider","RKnee"],["infected_RustHound","RustHound","ForeRLower"]]:
		var actor := Monster.new(1,row[0],"Test")
		root.add_child(actor)
		motion._install(actor._body,row[0])
		compare(motion.actors[actor._body.get_instance_id()].anim,"res://modules/actor-motion/"+row[1]+".glb",row[2],"Attack")
		actor.free()
	var carrion := Monster.new(2,"carrion","Test")
	compare(carrion._anim,"res://modules/combat/carrion.glb","ArmRLower","Bite")
	carrion.free()
	var factory := Factory.new()
	var horse := factory.monster_visual("infected_Horse",1)
	compare(horse.stock.motion,"res://modules/foundry-west/BayHorse.glb","ForeRKnee","Graze")
	horse.free()
	var wolf := factory.monster_visual("infected_TimberWolf",1)
	var peak := [0.0,0.0]
	for tick in 120:
		wolf.drive(1.0/60,1.3)
		for i in 2:
			var paw: Node3D = wolf.wild.paws[i]
			var at: Transform3D = wolf.wild.rig.transform * wolf.wild.legs[i].transform * wolf.wild.shins[i].transform * paw.transform
			peak[i] = maxf(peak[i],at.origin.y/wolf.wild.rig.scale.y)
	check(peak[0]+0.025<peak[1],"one diagonal drags")
	wolf.free()
	var bird := factory.monster_visual("infected_Raven",1)
	bird.drive(0.1,2)
	check(absf(bird.bird.get_child(1).rotation.z-0.22)<0.13,"restricted wing")
	bird.free()
	var cow := factory.monster_visual("infected_Cow",1)
	cow.drive(0.1,2)
	check(cow.stock_body.get_shader_parameter("shuffle")!=Vector2.ZERO,"stock shuffle")
	cow.free()
	print("Undead gait failures: ", failures)
	quit(int(failures>0))
