extends SceneTree
const Motion = preload("res://modules/actor-motion/provider.gd")
const Monster = preload("res://modules/combat/monster_avatar.gd")
const Decay = preload("res://modules/combat/decay.gd")

func _initialize():
	call_deferred("run")

func run():
	var failures := 0
	for kind in Decay.DAMAGE:
		var colors := {}
		for look in 8:
			var actor := Monster.new(3,kind,"Test",null,look)
			root.add_child(actor)
			var motion := Motion.new()
			if kind!="carrion": motion._install(actor._body,kind)
			var player: AnimationPlayer = actor._body.find_children("*","AnimationPlayer",true,false)[0]
			player.play("Walk")
			player.advance(0.27)
			var rig: Skeleton3D = actor._body.find_children("*","Skeleton3D",true,false)[0]
			var bone: String = Decay.DAMAGE[kind][look]
			if bone!="" and (rig.find_bone(bone)<0 or rig.get_bone_pose_scale(rig.find_bone(bone)).x>0.05):
				printerr("Damage missing during walk ",kind," ",bone)
				failures+=1
			var part: MeshInstance3D = rig.find_children("*","MeshInstance3D",true,false)[0]
			var material: ShaderMaterial = part.get_surface_override_material(0)
			if material.get_shader_parameter("morph")!={"carrion":1,"undead_walker":0,"infected_RustHound":2}[kind]:
				failures+=1
			colors[material.get_shader_parameter("tint")] = true
			actor.free()
		if colors.size()!=8: failures+=1
	print("Rigged appearance failures: ",failures)
	quit(int(failures>0))
