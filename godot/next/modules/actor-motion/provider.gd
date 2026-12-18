extends RefCounted

const MODELS := {"player":"Player", "scrap_raider":"ScrapRaider", "rust_hound":"RustHound", "infected_RustHound":"RustHound", "undead_walker":"ScrapRaider"}
const LOOPING := ["Idle", "Walk", "Run", "Fall"]
var actors := {}
var scenes := {}


func module_enable(manager) -> bool:
	manager.event_bus.published.connect(_action)
	return true


func module_disable(manager) -> bool:
	if manager.event_bus.published.is_connected(_action):
		manager.event_bus.published.disconnect(_action)
	for item in actors.values():
		if is_instance_valid(item.model):
			item.model.free()
		for original in item.originals:
			if is_instance_valid(original):
				original.visible = true
	actors.clear()
	scenes.clear()
	return true


func _install(anchor: Node3D, kind: String) -> void:
	if not scenes.has(kind):
		var path := "res://modules/actor-motion/%s.glb" % MODELS[kind]
		if not ResourceLoader.exists(path):
			return
		scenes[kind] = load(path)
	var model: Node3D = scenes[kind].instantiate()
	var anim := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if not anim:
		model.free()
		return
	var originals := []
	for part in anchor.get_children():
		if part is MeshInstance3D and part.visible:
			originals.append(part)
			part.hide()
	if kind in ["infected_RustHound","undead_walker"]:
		var weights := {"Pelvis":0.42,"Spine":0.18,"Chest":0.25,"Neck":0.16,"Head":0.2,
			"UpperChest":0.15,"RArm":0.23,"LArm":0.42,"RElbow":0.2,"LElbow":0.28,
			"RKnee":0.34,"LKnee":0.76,"Back":0.16,"Nape":0.12,
			"ForeRLower":0.35,"HindRLower":0.4,"ForeLLower":0.75,"HindLLower":0.7}
		var offsets := {"Head":Vector3(0.15,0.0,0.19),"Chest":Vector3(0.12,0,0.045)}
		if kind=="undead_walker":
			offsets["RArm"] = Vector3(-0.62,0,0.09)
			offsets["LArm"] = Vector3(-0.35,0,-0.08)
		preload("res://scripts/gait_filter.gd").apply(anim,weights,offsets,0.19)
		for part in model.find_children("*","MeshInstance3D",true,false):
			for i in part.mesh.get_surface_count():
				var source = part.get_active_material(i)
				if source is StandardMaterial3D:
					var decay = source.duplicate()
					decay.vertex_color_use_as_albedo = true
					decay.albedo_color = Color("859a78")
					decay.emission_enabled = true
					decay.emission = Color("381313")
					part.set_surface_override_material(i,decay)
	var injury
	var style := 0
	var tissue: ShaderMaterial
	if kind == "rust_hound":
		var mesh: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
		tissue = ShaderMaterial.new()
		tissue.shader = preload("res://modules/actor-motion/hound.gdshader")
		mesh.set_surface_override_material(0,tissue)
	if anchor.has_meta("dress_model"):
		var dress: Callable = anchor.get_meta("dress_model")
		if dress.is_valid():
			var params := dress.get_bound_arguments()
			if kind=="undead_walker" and not params.is_empty() and params.back() is int:
				style = params.back()
			var dressed = dress.call(model)
			if kind in ["rust_hound","infected_RustHound"] and dressed is ShaderMaterial:
				tissue = dressed
	if kind!="player":
		preload("res://scripts/mesh_detail.gd").imported(model,"medium")
	anchor.add_child(model)
	var yaw := PI if kind == "player" else 0.0
	model.rotation.y = yaw
	for clip in LOOPING:
		anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if kind=="undead_walker":
		injury = preload("res://modules/actor-motion/trauma.gd").new()
		injury.install(model,style)
	anim.play("Idle")
	actors[anchor.get_instance_id()] = {"model":model, "anim":anim, "anchor":anchor,
		"key":anchor.get_meta("actor_key"), "kind":kind, "yaw":yaw, "originals":originals,
		"tissue":tissue, "injury":injury, "speed":0.0, "previous":anchor.global_position, "air":false, "lock":0.0, "down":false}


func app_tick(delta: float, app) -> void:
	if not is_instance_valid(app.player) or not app.player.is_inside_tree():
		return
	for anchor in app.player.get_tree().get_nodes_in_group("actor_visuals"):
		var kind := str(anchor.get_meta("actor_kind", ""))
		if MODELS.has(kind) and not actors.has(anchor.get_instance_id()):
			_install(anchor, kind)
	for id in actors.keys():
		var item: Dictionary = actors[id]
		if not is_instance_valid(item.model):
			actors.erase(id)
		elif item.model.is_visible_in_tree():
			_drive(item, delta)


func _action(topic: String, message: Dictionary) -> void:
	if topic != "actor.action":
		return
	for item in actors.values():
		if item.key != message.get("key") or not is_instance_valid(item.model):
			continue
		var clip := str(message.get("action"))
		if clip not in ["Attack", "Hurt", "Idle", "Down"]:
			continue
		if item.down and clip != "Idle":
			continue
		if clip == "Hurt" and item.anim.current_animation == "Attack" and item.lock > 0.0:
			continue
		item.down = clip == "Down"
		var focus: Variant = message.get("focus")
		if clip == "Attack" and focus is Vector3:
			var diff: Vector3 = item.anchor.to_local(focus)
			if Vector2(diff.x, diff.z).length() > 0.01:
				item.model.rotation.y = atan2(diff.x, diff.z)
		if item.injury: item.injury.moving(false)
		item.anim.speed_scale = 1.0
		item.anim.play(clip, 0.075)
		item.anim.seek(0.0)
		item.lock = 0.0 if clip == "Idle" else item.anim.get_animation(clip).length


func _drive(item: Dictionary, delta: float) -> void:
	var anchor: Node3D = item.anchor
	var actor := anchor.get_parent()
	var anim: AnimationPlayer = item.anim
	var shift: Vector3 = anchor.global_position - item.previous
	item.previous = anchor.global_position
	var speed := Vector2(shift.x, shift.z).length() / maxf(delta, 0.001)
	var vertical := shift.y / maxf(delta, 0.001)
	var airborne: bool = item.kind == "player" and absf(vertical) > 0.65 and shift.length() < 2.0
	if actor is CharacterBody3D:
		speed = Vector2(actor.velocity.x, actor.velocity.z).length()
		vertical = actor.velocity.y
		airborne = not actor.is_on_floor() and actor.enabled
	elif shift.length() > 2.0:
		speed = 0
	item.speed = lerpf(item.speed, speed, 1.0 - exp(-12.0 * delta))
	item.lock = maxf(0.0, item.lock - delta)
	var landed: bool = item.air and not airborne
	item.air = airborne
	if item.tissue and not item.down and anim.is_playing():
		var cycle := TAU*anim.current_animation_position/maxf(anim.current_animation_length,0.01)
		var strength := 0.27 if item.kind=="infected_RustHound" else 1.0
		var loading := 0.12 if anim.current_animation=="Idle" else 1.0
		item.tissue.set_shader_parameter("contraction",Vector2(sin(cycle),cos(cycle)*loading)*strength)
	if item.down or item.lock > 0:
		return
	item.model.rotation.y = lerp_angle(item.model.rotation.y, item.yaw, 1.0 - exp(-13.0 * delta))
	var clip := "Idle"
	if airborne:
		clip = "Jump" if vertical > 0.3 else "Fall"
	elif landed:
		clip = "Land"
		item.lock = 0.19
	elif item.speed > (4.35 if anim.current_animation == "Run" else 4.7):
		clip = "Run"
	elif item.speed > 0.17:
		clip = "Walk"
	if item.injury:
		item.injury.moving(clip in ["Walk","Run"], clip=="Idle")
		if item.injury.tree and item.injury.tree.active: return
	if anim.current_animation != clip or (item.injury and not anim.is_playing()):
		anim.play(clip, 0.095)
	var pace := 1.0
	if clip in ["Walk", "Run"]:
		pace = clampf(item.speed / (5.6 if clip == "Run" else 2.75), 0.52, 1.65)
	anim.speed_scale = pace
