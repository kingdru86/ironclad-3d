extends SceneTree

## Effects: every Sorcerer skill plays at each of its five levels and frees itself; levels outside
## the table are clamped to it; the sun and camera are back as they were afterwards, also when two
## effects overlap; Chain Lightning reaches only as many targets as its level; Mana Shield follows
## its holder, takes hits without breaking and frees itself once shattered. Every recipe of the
## other classes plays through skill.gd at each level, has five level names and frees itself.

const Thunder := preload("res://modules/effects/thunder.gd")
const Fireball := preload("res://modules/effects/fireball.gd")
const FrostNova := preload("res://modules/effects/frost_nova.gd")
const ManaShield := preload("res://modules/effects/mana_shield.gd")
const ChainLightning := preload("res://modules/effects/chain_lightning.gd")
const Skill := preload("res://modules/effects/skill.gd")
const CLASSES := ["warrior", "trojan", "archer", "paladin", "cleric"]
const SUN_ENERGY := 1.3

var failures := 0


class _Manager:
	var event_bus
	func _init(bus) -> void:
		event_bus = bus


class _App:
	var world_root: Node3D
var world: Node3D
var sun: DirectionalLight3D
var camera: Camera3D


func check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		failures += 1
		print("FAIL: ", what)


## Waits until `node` has freed itself, up to `seconds` of game time. True if it did.
func gone(node: Variant, seconds: float) -> bool:
	var waited := 0.0
	while is_instance_valid(node) and waited < seconds:
		await process_frame
		waited += root.get_process_delta_time()
	return not is_instance_valid(node)


func spawn(script: GDScript) -> Node3D:
	var fx: Node3D = script.new()
	world.add_child(fx)
	return fx


func play(script: GDScript, level: int) -> Node3D:
	var fx := spawn(script)
	var foes := [Vector3(4, 1.1, 0), Vector3(6, 1.1, 2), Vector3(8, 1.1, -1), Vector3(9, 1.1, 3), Vector3(11, 1.1, 0), Vector3(12, 1.1, 2)]
	if script == Thunder:
		fx.strike(Vector3(4, 0, 0), level)
	elif script == Fireball:
		fx.cast(Vector3(0, 1.4, 0), foes[0], level)
	elif script == FrostNova:
		fx.cast(Vector3.ZERO, level)
	elif script == ChainLightning:
		fx.cast(Vector3(0, 1.4, 0), foes, level)
	else:
		var holder := Node3D.new()
		world.add_child(holder)
		fx.cast(holder, level, 0.5)
	return fx


func _init() -> void:
	await process_frame
	Engine.max_fps = 60
	# Play effects ten times faster: the test checks they finish and clean up, not how they look.
	Engine.time_scale = 10.0
	world = Node3D.new()
	root.add_child(world)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 3, 10)
	camera.current = true
	sun = DirectionalLight3D.new()
	sun.light_energy = SUN_ENERGY
	world.add_child(sun)
	await process_frame
	for script: GDScript in [Thunder, Fireball, FrostNova, ManaShield, ChainLightning]:
		var name: String = script.resource_path.get_file().get_basename()
		check(script.LEVELS.size() == 5, "%s has five levels" % name)
		for level in [1, 2, 3, 4, 5]:
			var fx := play(script, level)
			check(fx.spec == script.LEVELS[level], "%s level %d uses its row" % [name, level])
			check(await gone(fx, 6.0), "%s level %d frees itself" % [name, level])
		check(is_equal_approx(sun.light_energy, SUN_ENERGY) and camera.h_offset == 0.0 and camera.v_offset == 0.0,
			"%s leaves the sun and camera as they were" % name)
	var low := play(Thunder, 0)
	var high := play(Thunder, 9)
	check(low.spec == Thunder.LEVELS[1] and high.spec == Thunder.LEVELS[5], "levels outside the table are clamped to it")
	for i in 20:
		await process_frame
	check(sun.light_energy < SUN_ENERGY, "a strike nearby dims the sun")
	await gone(low, 6.0)
	check(sun.light_energy < SUN_ENERGY, "the sun stays dim while the other strike still wants it")
	await gone(high, 6.0)
	check(is_equal_approx(sun.light_energy, SUN_ENERGY) and not sun.has_meta("vfx_sun_dims"), "two overlapping strikes leave the sun as it was")
	for level in [1, 2, 3, 4, 5]:
		var chain := play(ChainLightning, level)
		check(chain._points.size() == 1 + int(ChainLightning.LEVELS[level]["reach"]), "Chain Lightning level %d reaches %d targets" % [level, ChainLightning.LEVELS[level]["reach"]])
		chain.queue_free()
	var holder := Node3D.new()
	world.add_child(holder)
	var shield := spawn(ManaShield)
	shield.cast(holder, 3, 10.0)
	await process_frame
	holder.position = Vector3(5, 0, 2)
	shield.hit(Vector3(9, 1, 2))
	for i in 3:
		await process_frame
	check(shield._shell.position.distance_to(Vector3(5, ManaShield.CENTRE_M, 2)) < 0.01, "Mana Shield follows its holder")
	check(is_instance_valid(shield) and shield._broke_at < 0.0, "a hit ripples the shield without breaking it")
	shield.shatter()
	check(await gone(shield, 3.0), "a shattered shield frees itself")
	var caster := Node3D.new()
	world.add_child(caster)
	var foes := [Vector3(8, 0, 0), Vector3(8, 0, 2), Vector3(8, 0, -2)]
	for cls: String in CLASSES:
		var book: Dictionary = load("res://modules/effects/skills/%s.gd" % cls).SKILLS
		check(book.size() == 5, "%s has five skills" % cls)
		for id: String in book:
			var recipe: Dictionary = book[id]
			check(recipe["levels"].size() == 5 and recipe["glow"].size() == 5, "%s has five level names and colours" % id)
			var all_freed := true
			for level in [1, 2, 3, 4, 5]:
				var fx := spawn(Skill)
				fx.play(recipe, level, caster, foes[0], foes)
				all_freed = await gone(fx, 8.0) and all_freed
			check(all_freed, "%s plays and frees itself at every level" % id)
	check(is_equal_approx(sun.light_energy, SUN_ENERGY) and camera.h_offset == 0.0, "the class skills leave the sun and camera as they were")
	# The client part: a reported cast plays its skill's effect; an unknown skill shows nothing.
	var provider: RefCounted = load("res://modules/effects/provider.gd").new()
	var bus := IroncladEventBus.new()
	provider.module_enable(_Manager.new(bus))
	var app := _App.new()
	app.world_root = world
	provider.app_tick(0.016, app)
	var before := world.get_child_count()
	bus.publish("combat.cast_seen", {"id": "thunder", "level": 3, "from": Vector3.ZERO, "to": Vector3(6, 0, 0)})
	var thunder: Node = world.get_child(world.get_child_count() - 1)
	check(world.get_child_count() == before + 1 and thunder.get_script() == Thunder and thunder.spec == Thunder.LEVELS[3], "a Thunder cast plays Thunder at its level")
	bus.publish("combat.cast_seen", {"id": "heal", "level": 1, "from": Vector3.ZERO, "to": Vector3.ZERO, "caster": caster})
	var heal: Node = world.get_child(world.get_child_count() - 1)
	check(heal.get_script() == Skill and heal._caster == caster, "a Heal cast plays the Heal recipe on the caster")
	bus.publish("combat.cast_seen", {"id": "repair_pulse", "level": 1, "from": Vector3.ZERO, "to": Vector3(3, 0, 0)})
	check(world.get_child(world.get_child_count() - 1).get_script() == Skill, "an older skill borrows a newer one's effect")
	var count := world.get_child_count()
	bus.publish("combat.cast_seen", {"id": "nope", "level": 1, "from": Vector3.ZERO, "to": Vector3.ZERO})
	check(world.get_child_count() == count, "a skill with no effect shows nothing")
	provider.module_disable(null)
	bus.publish("combat.cast_seen", {"id": "thunder", "level": 1, "from": Vector3.ZERO, "to": Vector3.ZERO})
	check(world.get_child_count() == count, "switched off, casts show nothing")
	print("RESULT: ", "FAIL" if failures else "PASS", " (", failures, " failures)")
	quit(1 if failures else 0)
