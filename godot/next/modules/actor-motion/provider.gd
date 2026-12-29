extends RefCounted

const Ember = preload("res://materials/ember.gd")
## Actor motion (client): gives every actor in the "actor_visuals" group its rigged, animated model,
## drives its walk, run, jump and attack clips from movement and combat events, and puts what it
## holds in its hands (actor.hold, actor.body).

const MODELS := {"player":"Player", "scrap_raider":"ScrapRaider", "rust_hound":"RustHound", "town_guard":"Player",
	"bandit":"Player", "bandit_chief":"Player"}
const LOOPING := ["Idle", "Walk", "Run", "Fall"]
const HideBlade := preload("res://modules/actor-motion/hide_blade.gd")
const FloatHold := preload("res://modules/actor-motion/float_hold.gd")
const StandHold := preload("res://modules/actor-motion/stand_hold.gd")
const TwoHandHold := preload("res://modules/actor-motion/two_hand_hold.gd")
const Painted := preload("res://modules/actor-motion/painted.gdshader")
## Hand -> [the hand's bone, the bone whose rest pose is the grip].
const HANDS := {"right": ["RHand", "Blade"], "left": ["LHand", "BladeL"]}
var actors := {}
var scenes := {}
## Actor key -> {hand: model path it should hold} (missing = nothing, or its own built-in blade).
var holds := {}
## Actor key -> {hand: grip}: "" holds it like a sword (pointing ahead), "upright" stands it up
## (staves, polearms, bows, crossbows, quivers), "float" floats it above an open left palm (orbs,
## tomes; "float_read" for a tome, tilted like an open page), "stand" carries it standing straight up
## in the closed hand (bows), a bow's string toward the body, and "two_hand" holds a staff or
## polearm with both hands, the shaft slanting across the body. Sent with actor.hold as "grip".
var grips := {}
const UPRIGHT := Basis(Vector3.FORWARD, PI * 0.5)
const GRIPS := ["upright", "float", "float_read", "stand", "two_hand"]
## Actor key -> model path to use instead of the one for its kind.
var bodies := {}
var _events
var _paint_material: ShaderMaterial


func module_enable(manager) -> bool:
	_events = manager.event_bus
	_events.published.connect(_action)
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
	bodies.clear()
	_events = null
	return true


func _install(anchor: Node3D, kind: String) -> void:
	var path := str(bodies.get(str(anchor.get_meta("actor_key")), "res://modules/actor-motion/%s.glb" % MODELS[kind]))
	if not scenes.has(path):
		if not ResourceLoader.exists(path):
			return
		scenes[path] = load(path)
	var model: Node3D = scenes[path].instantiate()
	var anim := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if not anim:
		model.free()
		return
	_paint(model)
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
		"speed":0.0, "previous":anchor.global_position, "air":false, "lock":0.0, "down":false, "held":{}, "sockets":{}}
	_apply_hold(actors[anchor.get_instance_id()])
	if _events != null:
		_events.publish("actor.built", {"key": anchor.get_meta("actor_key"), "kind": kind, "path": path, "model": model})


## These models keep their colours on the mesh, which the default material ignores (they would be white).
func _paint(model: Node3D) -> void:
	if _paint_material == null:
		_paint_material = ShaderMaterial.new()
		_paint_material.shader = Painted
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.mesh.get_surface_count() > 0 and mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR:
			mesh.material_override = _paint_material


## Swaps an actor's model ("" = the one for its kind); it is built again on the next frame.
func _set_body(key: String, path: String) -> void:
	if not (path.begins_with("res://") and path.ends_with(".glb") and ResourceLoader.exists(path)):
		path = ""
	if path == str(bodies.get(key, "")):
		return
	if path.is_empty():
		bodies.erase(key)
	else:
		bodies[key] = path
	for id: int in actors.keys():
		var item: Dictionary = actors[id]
		if item.key != key:
			continue
		if is_instance_valid(item.model):
			item.model.queue_free()
		for original in item.originals:
			if is_instance_valid(original):
				original.visible = true
		actors.erase(id)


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
	if topic == "actor.body":
		_set_body(str(message.get("key", "")), str(message.get("model", "")))
		return
	if topic == "actor.hold":
		var path := str(message.get("model", ""))
		var hand := str(message.get("hand", "right"))
		if not HANDS.has(hand):
			return
		holds.get_or_add(str(message.get("key", "")), {})[hand] = path if path.begins_with("res://") and path.ends_with(".glb") else ""
		grips.get_or_add(str(message.get("key", "")), {})[hand] = str(message.get("grip")) if GRIPS.has(message.get("grip")) else ""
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


## Puts the models this actor should hold in its hands. Holding something in the right hand hides
## the built-in blade; holding nothing gives it back. A rig without the grip bone holds nothing there.
func _apply_hold(item: Dictionary) -> void:
	for hand: String in HANDS:
		var wanted := str(holds.get(item.key, {}).get(hand, ""))
		var grip_kind := str(grips.get(item.key, {}).get(hand, ""))
		if wanted + grip_kind == str(item.held.get(hand, "")):
			continue
		if is_instance_valid(item.sockets.get(hand)):
			item.sockets[hand].queue_free()
		item.sockets.erase(hand)
		item.held.erase(hand)
		var skeleton: Skeleton3D = null
		for found in item.model.find_children("*", "Skeleton3D", true, false):
			skeleton = found
		if skeleton == null or wanted.is_empty() or not ResourceLoader.exists(wanted):
			continue
		if grip_kind.begins_with("float"):
			var floating := _float(skeleton, wanted, hand, grip_kind == "float_read")
			if floating != null:
				item.sockets[hand] = floating
				item.held[hand] = wanted + grip_kind
			continue
		if grip_kind == "two_hand":
			var held_both := _two_hand(skeleton, wanted, hand)
			if held_both != null:
				item.sockets[hand] = held_both
				item.held[hand] = wanted + grip_kind
			continue
		if grip_kind == "stand":
			var carried := _stand(skeleton, wanted, hand)
			if carried != null:
				item.sockets[hand] = carried
				item.held[hand] = wanted + grip_kind
			continue
		var bone := skeleton.find_bone(HANDS[hand][0])
		var grip := skeleton.find_bone(HANDS[hand][1])
		if bone < 0 or grip < 0:
			continue
		var socket := _socket(skeleton, wanted, hand, bone, grip, grip_kind == "upright")
		if socket != null:
			item.sockets[hand] = socket
			item.held[hand] = wanted + grip_kind


## A floating focus: the left hand only, on a rig with the arm and finger bones (null otherwise).
func _float(skeleton: Skeleton3D, wanted: String, hand: String, reading: bool) -> Node3D:
	if hand != "left":
		return null
	var hold := FloatHold.new()
	hold.name = "FloatingItem"
	if not hold.setup(skeleton):
		hold.free()
		return null
	var scene: Variant = load(wanted)
	if not scene is PackedScene:
		hold.free()
		return null
	hold.reading = reading
	hold.item = Ember.imported(scene.instantiate())
	hold.add_child(hold.item)
	skeleton.add_child(hold)
	return hold


## A staff or polearm in both hands (sent for the right hand), on a rig with both arms' bones.
func _two_hand(skeleton: Skeleton3D, wanted: String, hand: String) -> Node3D:
	if hand != "right":
		return null
	var hold := TwoHandHold.new()
	hold.name = "HeldTwoHanded"
	var scene: Variant = load(wanted)
	if not hold.setup(skeleton) or not scene is PackedScene:
		hold.free()
		return null
	hold.item = Ember.imported(scene.instantiate())
	hold.add_child(hold.item)
	skeleton.add_child(hold)
	_hide_blade(skeleton, hold)
	return hold


## A long item carried upright in either hand, on a rig with that hand's bones (null otherwise).
func _stand(skeleton: Skeleton3D, wanted: String, hand: String) -> Node3D:
	var hold := StandHold.new()
	hold.name = "Carried" if hand == "right" else "CarriedLeft"
	var scene: Variant = load(wanted)
	if not hold.setup(skeleton, "R" if hand == "right" else "L") or not scene is PackedScene:
		hold.free()
		return null
	hold.item = Ember.imported(scene.instantiate())
	hold.add_child(hold.item)
	skeleton.add_child(hold)
	if hand == "right":
		_hide_blade(skeleton, hold)
	return hold


## The held model on a bone socket, or null when the model file cannot be loaded.
func _socket(skeleton: Skeleton3D, wanted: String, hand: String, bone: int, grip: int, upright := false) -> BoneAttachment3D:
	var scene: Variant = load(wanted)
	if not scene is PackedScene:
		return null
	var held := Ember.imported(scene.instantiate())
	var socket := BoneAttachment3D.new()
	socket.name = "HeldItem" if hand == "right" else "HeldItemLeft"
	socket.bone_name = HANDS[hand][0]
	# The held model's grip sits where the built-in blade's does, turned so its blade (+Y in the
	# file, grip at the origin) runs the same way with its flat facing out.
	var turn := Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, PI * 0.5)
	held.transform = skeleton.get_bone_global_rest(bone).affine_inverse() * skeleton.get_bone_global_rest(grip) * Transform3D(turn, Vector3.ZERO)
	if upright:
		held.transform *= Transform3D(UPRIGHT, Vector3.ZERO)
	socket.add_child(held)
	skeleton.add_child(socket)
	if hand == "right":
		_hide_blade(skeleton, socket)
	return socket


## Hides the rig's own blade while `holder` holds something in the right hand.
func _hide_blade(skeleton: Skeleton3D, holder: Node) -> void:
	var hider := HideBlade.new()
	hider.name = "HideBuiltInBlade"
	skeleton.add_child(hider)
	# Both go together, so removing the holder must also remove the hider.
	holder.tree_exiting.connect(func(): if is_instance_valid(hider): hider.queue_free())
