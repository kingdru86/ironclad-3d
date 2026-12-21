extends RefCounted

const MODELS := {"player":"Player", "scrap_raider":"ScrapRaider", "rust_hound":"RustHound"}
const LOOPING := ["Idle", "Walk", "Run", "Fall"]
const HideBlade := preload("res://modules/actor-motion/hide_blade.gd")
var actors := {}
var scenes := {}
## Actor key -> model path it should hold ("" or missing = its own built-in blade).
var holds := {}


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
	holds.clear()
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
	anchor.add_child(model)
	var yaw := PI if kind == "player" else 0.0
	model.rotation.y = yaw
	for clip in LOOPING:
		anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	anim.play("Idle")
	actors[anchor.get_instance_id()] = {"model":model, "anim":anim, "anchor":anchor,
		"key":anchor.get_meta("actor_key"), "kind":kind, "yaw":yaw, "originals":originals,
		"speed":0.0, "previous":anchor.global_position, "air":false, "lock":0.0, "down":false, "held":"", "hold":null}
	_apply_hold(actors[anchor.get_instance_id()])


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
	if topic == "actor.hold":
		var path := str(message.get("model", ""))
		holds[str(message.get("key", ""))] = path if path.begins_with("res://") and path.ends_with(".glb") else ""
		for item in actors.values():
			if is_instance_valid(item.model):
				_apply_hold(item)
		return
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
	if anim.current_animation != clip:
		anim.play(clip, 0.095)
	var pace := 1.0
	if clip in ["Walk", "Run"]:
		pace = clampf(item.speed / (5.6 if clip == "Run" else 2.75), 0.52, 1.65)
	anim.speed_scale = pace


## Puts the model this actor should hold in its right hand (hiding the built-in blade), or gives
## the built-in blade back. Only the player rig has the hand and blade bones.
func _apply_hold(item: Dictionary) -> void:
	var wanted := str(holds.get(item.key, ""))
	if wanted == item.held:
		return
	if item.hold != null and is_instance_valid(item.hold):
		item.hold.queue_free()
	item.hold = null
	item.held = ""
	var skeleton: Skeleton3D = null
	for found in item.model.find_children("*", "Skeleton3D", true, false):
		skeleton = found
	if skeleton == null:
		return
	var hand := skeleton.find_bone("RHand")
	var blade := skeleton.find_bone("Blade")
	if wanted.is_empty() or hand < 0 or blade < 0 or not ResourceLoader.exists(wanted):
		return
	var held: Node3D = load(wanted).instantiate()
	var socket := BoneAttachment3D.new()
	socket.name = "HeldItem"
	socket.bone_name = "RHand"
	# The held model's grip sits where the built-in blade's does, turned so its blade (+Y in the
	# file, grip at the origin) runs the same way with its flat facing out.
	var turn := Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, PI * 0.5)
	held.transform = skeleton.get_bone_global_rest(hand).affine_inverse() * skeleton.get_bone_global_rest(blade) * Transform3D(turn, Vector3.ZERO)
	socket.add_child(held)
	var hider := HideBlade.new()
	hider.name = "HideBuiltInBlade"
	skeleton.add_child(socket)
	skeleton.add_child(hider)
	# Both go together, so removing the socket must also remove the hider.
	socket.tree_exiting.connect(func(): if is_instance_valid(hider): hider.queue_free())
	item.hold = socket
	item.held = wanted
