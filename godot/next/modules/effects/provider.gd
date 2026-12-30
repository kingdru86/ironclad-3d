extends RefCounted
## Effects, client side: plays the effect for every skill cast near the player. Listens for
## "combat.cast_seen" {"id", "level", "from", "to", "caster"} (published by the combat module when
## the server reports a cast) and adds the effect for that skill and level to the world. Skills with
## no effect, or casts before the world is shown, are skipped. Without this module casts still work;
## they just show nothing.

const SKILL_SCRIPT := preload("res://modules/effects/skill.gd")
const CLASSES := ["warrior", "trojan", "archer", "paladin", "cleric"]
## The Sorcerer's skills each have their own script.
const SCRIPTS := {
	"thunder": preload("res://modules/effects/thunder.gd"),
	"fireball": preload("res://modules/effects/fireball.gd"),
	"frost_nova": preload("res://modules/effects/frost_nova.gd"),
	"mana_shield": preload("res://modules/effects/mana_shield.gd"),
	"chain_lightning": preload("res://modules/effects/chain_lightning.gd"),
}
## Older skills shown with the effect of a newer one.
const ALIASES := {"shock_burst": "chain_lightning", "repair_pulse": "heal", "phase_drive": "bloodlust"}
const HAND_M := 1.4
const CHEST_M := 1.1
## How long Mana Shield shows when the server does not say.
const SHIELD_S := 6.0

var _events
var _app
## Every recipe from the class files, by skill id.
var _recipes: Dictionary = {}


func module_enable(manager) -> bool:
	for cls: String in CLASSES:
		_recipes.merge(load("res://modules/effects/skills/%s.gd" % cls).SKILLS)
	if manager != null:
		_events = manager.event_bus
		_events.published.connect(_on_event)
	return true


func module_disable(_manager) -> bool:
	if _events != null and _events.published.is_connected(_on_event):
		_events.published.disconnect(_on_event)
	_events = null
	_app = null
	return true


func app_tick(_delta: float, app) -> void:
	_app = app


## True if `id` (or the skill it stands for) has an effect.
func has_effect(id: String) -> bool:
	var skill: String = ALIASES.get(id, id)
	return SCRIPTS.has(skill) or _recipes.has(skill)


func _on_event(topic: String, payload: Dictionary) -> void:
	if topic == "combat.cast_seen" and _app != null and _app.world_root != null:
		show(_app.world_root, payload)


## Adds the effect for the cast in `payload` under `world`. Returns it, or null if there is none.
func show(world: Node3D, payload: Dictionary) -> Node3D:
	var skill: String = ALIASES.get(str(payload.get("id", "")), str(payload.get("id", "")))
	var level := int(payload.get("level", 1))
	var from: Vector3 = payload.get("from", Vector3.ZERO)
	var to: Vector3 = payload.get("to", from)
	if not has_effect(skill):
		return null
	var fx: Node3D = SCRIPTS[skill].new() if SCRIPTS.has(skill) else SKILL_SCRIPT.new()
	world.add_child(fx)
	var caster: Node3D = payload.get("caster") if payload.get("caster") is Node3D else _stand_in(fx, from, to)
	match skill:
		"thunder":
			fx.strike(to, level)
		"fireball":
			fx.cast(from + Vector3.UP * HAND_M, to + Vector3.UP * CHEST_M, level)
		"frost_nova":
			fx.cast(from, level)
		"mana_shield":
			fx.cast(caster, level, SHIELD_S)
		"chain_lightning":
			fx.cast(from + Vector3.UP * HAND_M, [to + Vector3.UP * CHEST_M], level)
		_:
			fx.play(_recipes[skill], level, caster, to, [to])
	return fx


## Someone else's cast: a marker where they stand, facing the target, freed with the effect.
static func _stand_in(fx: Node3D, from: Vector3, to: Vector3) -> Node3D:
	var marker := Node3D.new()
	fx.add_child(marker)
	marker.global_position = from
	var flat := Vector3(to.x, from.y, to.z)
	if flat.distance_to(from) > 0.1:
		marker.look_at(flat, Vector3.UP)
	return marker
