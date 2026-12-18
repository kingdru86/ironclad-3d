extends RefCounted
## Instance-local locomotion filter. Track weights control excursion from rest.
## Preserve clip lengths, root motion, and the original action resources.
static func apply(player: AnimationPlayer, weights: Dictionary, offsets: Dictionary, hold: float):
	var source := player.get_animation_library("")
	var library := AnimationLibrary.new()
	for clip in source.get_animation_list():
		var anim := source.get_animation(clip)
		if clip in ["Walk","Run","Gallop","Idle"]:
			anim = anim.duplicate()
			for track in anim.get_track_count():
				var path := anim.track_get_path(track)
				if path.get_subname_count()!=1 or anim.track_is_compressed(track): continue
				var bone := str(path.get_subname(0))
				if bone=="Root": continue
				var count := anim.track_get_key_count(track)
				if count==0: continue
				var first: Variant = anim.track_get_key_value(track,0)
				var type := anim.track_get_type(track)
				var weight := float(weights.get(bone,1.0))
				var offset := Quaternion.from_euler(offsets.get(bone,Vector3.ZERO))
				for i in count:
					var value: Variant = anim.track_get_key_value(track,i)
					if type==Animation.TYPE_ROTATION_3D:
						anim.track_set_key_value(track,i,offset*Quaternion.IDENTITY.slerp(value,weight))
					elif type==Animation.TYPE_POSITION_3D:
						anim.track_set_key_value(track,i,first.lerp(value,weight))
				# Delay one side of the stride. Reverse order prevents adjacent
				# keys crossing as their times move toward the end of the loop.
				for i in range(count-1,-1,-1):
					var t := anim.track_get_key_time(track,i)
					if t<=0.0 or t>=anim.length: continue
					var phase := t/anim.length
					var delay := clampf(hold,0,0.24)*anim.length*pow(sin(PI*phase),2)
					anim.track_set_key_time(track,i,t+delay)
		library.add_animation(clip,anim)
	player.remove_animation_library("")
	player.add_animation_library("",library)
