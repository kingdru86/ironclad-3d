extends RefCounted
## Combat (PvE) parent module: monsters in the wilderness, player attacks, damage, death,
## respawn and life regeneration. The server decides every outcome; clients only ask to attack.
##
## The parent works alone. Everything beyond the basics is a sub-module that requires
## `combat` and plugs in through the "combat.core" service this module provides (see
## docs/MODULE-DESIGN.md, "parent modules with plug-in sub-modules"):
##   - combat-classes (classes/): the six master-plan class stat blocks. Without it every
##     player fights with FALLBACK_FIGHTER as class "Fighter".
##   - combat-critical (critical/): critical strikes. Without it no hit is critical.
##   - combat-attack-speed (attack-speed/): each fighter's swing interval and the network
##     grace. Without it every player swings every `base_swing_seconds`, with no grace.
##   - combat-progression (progression/): XP, levels, kill rewards and saving them. Without it
##     everyone stays level 1 and "ready" reports xp 0 and next 0.
##   - combat-attributes (attributes/): Strength, Intelligence, Willpower and Dexterity (10 each plus a
##     class profile), feeding armor, resistance rating, energy regeneration, healing, overpower, critical
##     chance and dodge. Without it stats are the class block alone.
##   - combat-damage (damage/): overpower, vulnerable, per-type power and the lucky roll. Without it a hit
##     is just the roll, mitigation and any critical.
##   - combat-defense (defense/): the layered armor and resistance formula (replacing the parent's simple
##     one) and block. Without it armor guards physical hits and resistance the rest.
##   - combat-energy (energy/): Energy, the resource every swing spends, and the Mana Potion. Without it
##     swings are free.
##   - combat-statuses (statuses/): vulnerable, burning, chilled, shocked, poisoned, corrupted and staggered,
##     as timed rows on a player's stats or a monster's kind. Without it nothing is afflicted.
##   - combat-tiers (tiers/): enemy tiers (elite shield, enhanced shock nova, boss phases and fire, uber
##     shadow and corruption, world lightning and shock). Without it every monster is as configured.
##   - combat-vitality (vitality/): life on hit, Lucky Repair and lifesteal. Without it a hit heals nobody.
##   - combat-shields (shields/): Barrier and Fortify, which soak monster damage before life.
##     Without it all damage goes to life.
## A sub-module calls `add_part(id, self)` when it starts and `remove_part(id)` when it stops.
## The parent then calls whichever of these hooks the part has (a part implements only the ones
## for its job; a missing part means the parent's default, never an error):
##   combat_class(requested: String) -> Dictionary        {"id", "stats"} or {} (first part wins)
##   combat_mitigation(defender, type, attacker_level) -> float   share of damage blocked (first part wins)
##   combat_stats(stats, fighter)                         adds to a player's finished stat block (every part)
##   combat_message(peer_id, fighter, message, now_ms) -> Variant   null if the message is not this part's, "" if handled, else the reason it is denied
##   combat_healing_scale(fighter) -> float             multiplies life a player is healed (every part)
##   combat_mob_spawned(mob)                              a monster was (re)spawned: its kind is its own copy, so a part may change it (every part)
##   combat_mob_absorb(mob, amount) -> float             what is left of damage to a monster after shields (chained)
##   combat_monster_hit(mob, peer_id, outcome, now_ms)           after a monster's hit on a player (every part)
##   combat_snapshot_me(fighter) -> Dictionary           extra fields for the player's own part of the snapshot (every part)
##   combat_snapshot_mob(mob) -> Dictionary              extra fields for each monster in the snapshot (every part)
##   combat_speed_scale(kind) -> float                    multiplies a monster's speed (every part)
##   combat_before_attack(peer_id, fighter) -> String     "" to allow the swing, else the reason it is refused; runs once the swing is otherwise allowed (first refusal wins)
##   combat_player_hit(peer_id, fighter, outcome, dealt)  after a player's swing landed on a monster (every part)
##   combat_absorb(fighter, amount) -> float              damage left after a part soaks some (chained, every part)
##   combat_modify_hit(attacker, defender, hit, rng)      changes one landed hit (every part); `hit` holds
##                                                        "amount", "crit" and "type" (the damage type)
##   combat_swing_seconds(fighter) -> float               seconds between swings (first part wins)
##   combat_swing_grace_ms() -> int                       early-arrival allowance (first part wins)
##   combat_fighter_joining(peer_id, fighter)             before stats are computed (every part)
##   combat_ready_fields(fighter) -> Dictionary           merged into "ready" (every part)
##   combat_fighter_leaving(peer_id, fighter)             before the fighter is forgotten (every part)
##   combat_monster_killed(mob)                           before the kill credit is cleared (every part)
##   combat_player_killed(peer_id, where)                 a player just died (where: Vector3 or null; every part)
##   combat_tick(now_ms)                                  once per simulation step (every part)
##   combat_mob_step(mob, delta, now_ms) -> bool          true when the part moved this monster itself this
##                                                        step (town guards); the parent then leaves it alone
##   combat_mob_idle(mob, delta, now_ms)                  a living monster with nobody to chase (roaming)
##   combat_attack_refused(peer_id, fighter, reason, target)   a player's attack was refused (every part)
##   combat_parent_stopping()                             when this module stops (every part)
##
## Needs the world-network module: positions come from its "world.players" service, so a
## player can only hit what the server agrees is in reach. Runs on the core realtime
## channel "combat" (same UDP connection and peer ids as "world").
##
## Rules enforced here:
##   - A player joins combat only after joining the world. Life is full on every join: it is
##     not saved yet.
##   - An attack is accepted only when the attacker is alive and outside the safe zone, the
##     target monster is alive, the ground distance is within the fighter's range plus
##     `range_slack_m` (at most half the range, so fists stay close), and the swing interval has
##     passed since the last accepted attack.
##     Refused attacks are answered with "denied" and a reason.
##   - Monsters wait at home, chase the nearest living player outside the safe zone within
##     their aggro radius (or whoever hit them), attack in range on their own interval, give
##     up and walk home at full life when the target is dead, gone or in the safe zone, or
##     when they are pulled further than their leash from home. Dead monsters come back at
##     home after their respawn time. Monsters move in straight lines; there is no pathing.
##   - Players regain `regen_per_second` of their life each second after `regen_delay`
##     seconds without taking damage. A dead player cannot attack and monsters ignore it;
##     after `respawn_seconds` it may ask to respawn, which restores its life and sends it
##     to the world spawn point.
##
## Messages on channel "combat" (JSON objects; positions are [x, y, z] in metres). The shapes
## are the same whichever sub-modules run:
##   client: {"op":"join"}                     after joining "world"
##           {"op":"attack","target":<monster id>}
##           {"op":"respawn"}
##           {"op":"sheet"}                    asks for the character sheet
##   server: {"op":"ready","class","level","xp","next","life","range","interval","respawn",
##                    "safe":{"center":[x,z],"half_extent"}}
##           {"op":"snap","me":{"hp","max","dead","lvl"},"mobs":[{"id","k","n","p","hp","max","lvl"}],
##                    "players":[{"id","hp","max","lvl"}]}       unreliable, nearest first
##           {"op":"hit","src","dst","amount","crit","dodged","hp","max"}
##                    src/dst are "p<peer id>" for players and "m<monster id>" for monsters
##           {"op":"sheet","class","level","attributes","stats"}   the reply to "sheet"
##           {"op":"die","who"}  {"op":"denied","reason"}  {"op":"respawned","hp","max"}
##           {"op":"xp","gain","level","xp","next"}           sent by combat-progression
##           {"op":"level","who","level","hp","max"}          to everyone near a level-up

const Rules := preload("res://modules/combat/rules.gd")
const CHANNEL := "combat"
const SERVICE := "combat.core"
const MAX_SNAPSHOT_MOBS := 12
const MAX_SNAPSHOT_PLAYERS := 8
## The stat block every player fights with while combat-classes is off.
const FALLBACK_CLASS := "Fighter"
const FALLBACK_FIGHTER := {"life": 260, "armor": 220, "resistance": 60, "damage": [22, 30], "type": "physical",
	"hits": 1, "range": 2.5, "interval": 1.2, "crit": 0.05, "dodge": 0.03}
## Every hook a part may implement. `_hooks` keeps, per hook, the parts that have it, in the
## order they were added, so the simulation step allocates nothing to find them.
const HOOKS := ["combat_class", "combat_mitigation", "combat_stats", "combat_player_hit", "combat_absorb", "combat_modify_hit", "combat_before_attack", "combat_speed_scale", "combat_message", "combat_healing_scale", "combat_mob_spawned", "combat_mob_absorb", "combat_monster_hit", "combat_snapshot_me", "combat_snapshot_mob", "combat_swing_seconds", "combat_swing_grace_ms",
	"combat_fighter_joining", "combat_ready_fields", "combat_sheet", "combat_fighter_leaving", "combat_monster_killed",
	"combat_player_killed", "combat_tick", "combat_parent_stopping", "combat_mob_step", "combat_mob_idle", "combat_attack_refused"]

var _realtime
var _world
var rng := RandomNumberGenerator.new()
## Settings, read from the manifest defaults or MODULE_CONFIG in module_start.
var safe_center := Vector2.ZERO
var safe_half_extent := 200.0
var range_slack_m := 1.0
var respawn_seconds := 5.0
var regen_delay := 6.0
var regen_per_second := 0.04
var interest_radius := 60.0
var snapshot_seconds := 0.1
var base_swing_seconds := 1.2
## The parent's document store. combat-progression keeps its saves here, so they stay in the
## "combat" namespace they have always had. Null when the host gives no store.
var documents

## peer id -> {"class", "stats", "hp" (float), "dead_ms" (0 alive), "swing_ms", "hurt_ms",
##             "level"}; parts may add their own keys (progression adds "key", "xp", "dirty",
##             "saved_ms").
var fighters: Dictionary = {}
## Every monster: {"id", "k" (kind id), "kind", "home", "p", "hp", "target" (peer id or -1),
##                 "swing_ms", "dead_ms" (0 alive), "returning", "hurt_by" (peer id -> damage dealt)}
var mobs: Array = []
## Part id -> part object, in the order the parts were added.
var parts: Dictionary = {}
var _hooks: Dictionary = {}
var _since_snapshot := 0.0


func _init() -> void:
	_rebuild_hooks()


## Reads the settings, places the monsters, claims the "combat" channel and offers "combat.core".
func module_start(context: Dictionary) -> Variant:
	_realtime = context["services"].get_service("core.realtime")
	_world = context["services"].get_service("world.players")
	if _realtime == null or _world == null:
		return "core.realtime and world.players are required"
	var config: Dictionary = context["config"]
	var center: Variant = config.get("safe_center", [0.0, 0.0])
	if typeof(center) == TYPE_ARRAY and center.size() == 2 and Rules._numbers(center):
		safe_center = Vector2(float(center[0]), float(center[1]))
	safe_half_extent = clampf(Rules._number(config.get("safe_half_extent"), 200.0), 0.0, 100000.0)
	range_slack_m = clampf(Rules._number(config.get("range_slack_m"), 1.0), 0.0, 10.0)
	respawn_seconds = clampf(Rules._number(config.get("respawn_seconds"), 5.0), 0.0, 600.0)
	regen_delay = clampf(Rules._number(config.get("regen_delay"), 6.0), 0.0, 600.0)
	regen_per_second = clampf(Rules._number(config.get("regen_per_second"), 0.04), 0.0, 1.0)
	interest_radius = clampf(Rules._number(config.get("interest_radius"), 60.0), 5.0, 1000.0)
	snapshot_seconds = 1.0 / clampf(Rules._number(config.get("snapshot_hz"), 10.0), 1.0, 30.0)
	base_swing_seconds = clampf(Rules._number(config.get("base_swing_seconds"), 1.2), 0.2, 30.0)
	documents = context.get("documents")
	var problem := place_monsters(config.get("monsters", {}), config.get("spawns", []))
	if not problem.is_empty():
		return problem
	fighters.clear()
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"combat\" is already taken"
	if context["services"].has_method("register") and not context["services"].register(context["id"], SERVICE, self):
		_realtime.unregister_channel(CHANNEL)
		return "the service \"%s\" is already taken" % SERVICE
	return true


func module_stop(_context: Dictionary) -> void:
	for part: Object in _hooks["combat_parent_stopping"]:
		part.call("combat_parent_stopping")
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)
	fighters.clear()
	mobs.clear()
	# Parts hold the parent through "combat.core"; letting go of them breaks that cycle. The host
	# starts them again after the parent when it restarts.
	parts.clear()
	_rebuild_hooks()


# --- parts ------------------------------------------------------------------

## Plugs a sub-module in under its module id. Adding the same id again replaces it.
func add_part(id: String, part: Object) -> void:
	parts[id] = part
	_rebuild_hooks()


## Unplugs a sub-module. The parent's defaults take over for whatever it did.
func remove_part(id: String) -> void:
	parts.erase(id)
	_rebuild_hooks()


func _rebuild_hooks() -> void:
	_hooks.clear()
	for hook: String in HOOKS:
		var having: Array = []
		for part: Object in parts.values():
			if part.has_method(hook):
				having.append(part)
		_hooks[hook] = having


## The class id and stat block (before level scaling) for a player who chose `requested`.
func class_block(requested: String) -> Dictionary:
	for part: Object in _hooks["combat_class"]:
		var found: Dictionary = part.call("combat_class", requested)
		if not found.is_empty():
			return found
	return {"id": FALLBACK_CLASS, "stats": FALLBACK_FIGHTER}


## The stat block of `fighter` at its level: its class block scaled, then every part's
## `combat_stats` hook adds to it (attributes, gear and buffs all add into the same numbers).
func build_stats(fighter: Dictionary) -> Dictionary:
	var stats: Dictionary = Rules.scaled(class_block(str(fighter["class"]))["stats"], int(fighter["level"]))
	for part: Object in _hooks["combat_stats"]:
		part.call("combat_stats", stats, fighter)
	return stats


## The part that replaces the armor/resistance formula, or null when the parent's own applies.
func mitigator() -> Object:
	for part: Object in _hooks["combat_mitigation"]:
		return part
	return null


## What is left of `amount` damage to `fighter` after every shield part soaked some.
func absorb_damage(fighter: Dictionary, amount: float) -> float:
	for part: Object in _hooks["combat_absorb"]:
		amount = maxf(float(part.call("combat_absorb", fighter, amount)), 0.0)
	return amount


## Seconds between two swings of `fighter`.
func swing_seconds(fighter: Dictionary) -> float:
	for part: Object in _hooks["combat_swing_seconds"]:
		return float(part.call("combat_swing_seconds", fighter))
	return base_swing_seconds


## How much earlier than its swing interval an attack may arrive and still count, in ms.
func swing_grace_ms() -> int:
	for part: Object in _hooks["combat_swing_grace_ms"]:
		return int(part.call("combat_swing_grace_ms"))
	return 0


## Sets `peer_id` to `level`: rescales its class stats, refills its life when alive and tells
## everyone nearby. For combat-progression; does nothing for an unknown fighter.
func set_level(peer_id: int, level: int) -> void:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty():
		return
	fighter["level"] = maxi(level, 1)
	fighter["stats"] = build_stats(fighter)
	if fighter["dead_ms"] == 0:
		fighter["hp"] = float(fighter["stats"]["life"])
	var here: Variant = _world.position_of(peer_id)
	if here != null:
		_broadcast_near(here, {"op": "level", "who": "p%d" % peer_id, "level": fighter["level"],
			"hp": int(ceil(fighter["hp"])), "max": fighter["stats"]["life"]})


## Sends a reliable message on the combat channel to one player. For parts.
func send(peer_id: int, message: Dictionary) -> void:
	_realtime.send(peer_id, CHANNEL, message)


## Sends a reliable message on the combat channel to every player near `peer_id`, them included.
## For parts: something others should see happen there.
func broadcast_from(peer_id: int, message: Dictionary) -> void:
	var where: Variant = _world.position_of(peer_id)
	if where != null:
		_broadcast_near(where, message)


## Forgets a fighter without running the leaving hooks. For combat-progression, when the same
## character rejoins under a new peer id before the old one is dropped.
func forget_fighter(peer_id: int) -> void:
	fighters.erase(peer_id)


## Builds the monster list from kind definitions and spawn groups. Returns "" or a problem.
## A spawn group {"kind", "p": [x, y, z], "count", "radius"} puts `count` monsters evenly
## on a circle of `radius` metres around `p`.
func place_monsters(kinds: Variant, spawns: Variant) -> String:
	mobs.clear()
	if not kinds is Dictionary or typeof(spawns) != TYPE_ARRAY:
		return "monsters must be an object and spawns a list"
	var checked := {}
	for kind_id in kinds:
		var kind: Dictionary = Rules.monster_kind(kinds[kind_id])
		if kind.is_empty():
			return "monster kind '%s' is invalid" % kind_id
		checked[str(kind_id)] = kind
	for group in spawns:
		if not group is Dictionary or not checked.has(str(group.get("kind", ""))):
			return "every spawn needs a known kind"
		var alternate := str(group.get("alternate", group["kind"]))
		var chance := Rules._number(group.get("chance"), 0.0)
		if not checked.has(alternate) or chance < 0.0 or chance > 1.0:
			return "invalid alternate spawn kind or chance"
		var at: Variant = group.get("p")
		if typeof(at) != TYPE_ARRAY or at.size() != 3 or not Rules._numbers(at):
			return "every spawn needs a position [x, y, z]"
		var count := clampi(int(Rules._number(group.get("count"), 1.0)), 1, 200)
		var radius := clampf(Rules._number(group.get("radius"), 0.0), 0.0, 500.0)
		for index in count:
			var angle := TAU * index / count
			var home := Vector3(float(at[0]) + cos(angle) * radius, float(at[1]), float(at[2]) + sin(angle) * radius)
			var pool := {str(group["kind"]): checked[str(group["kind"])], alternate: checked[alternate]}
			var kind: Dictionary = checked[str(group["kind"])]
			mobs.append({"id": mobs.size() + 1, "k": str(group["kind"]), "kind": kind, "home": home, "p": home,
				"hp": float(kind["life"]), "target": -1, "swing_ms": 0, "dead_ms": 0, "returning": false, "hurt_by": {}, "last_hit_by": -1,
				"pool": pool, "base": str(group["kind"]), "alt": alternate, "chance": chance,
				"roam": clampf(Rules._number(group.get("roam"), -1.0), -1.0, 200.0)})
			_roll_spawn(mobs.back())
	return ""


## Adds a monster a part owns (town guards): `kind` is a full monster kind (checked like the
## manifest's), `home` where it stands. Returns the monster, or {} when the kind is invalid.
func add_mob(owner: String, kind_id: String, kind: Dictionary, home: Vector3) -> Dictionary:
	var checked: Dictionary = Rules.monster_kind(kind)
	if checked.is_empty():
		return {}
	for key: String in kind:
		if not checked.has(key):
			checked[key] = kind[key]  # extra fields the owner reads (the parent ignores them)
	var mob := {"id": mobs.size() + 1, "k": kind_id, "kind": checked, "home": home, "p": home, "hp": float(checked["life"]),
		"target": -1, "swing_ms": 0, "dead_ms": 0, "returning": false, "hurt_by": {}, "last_hit_by": -1,
		"pool": {kind_id: checked}, "base": kind_id, "alt": kind_id, "chance": 0.0, "roam": 0.0, "owner": owner}
	mobs.append(mob)
	_roll_spawn(mob)
	return mob


## Takes away every monster a part added. Monster ids are their place in the list, so the rest
## are numbered again (clients see them leave and come back).
func remove_mobs(owner: String) -> void:
	var kept: Array = mobs.filter(func(mob): return str(mob.get("owner", "")) != owner)
	if kept.size() == mobs.size():
		return
	mobs = kept
	for index in mobs.size():
		mobs[index]["id"] = index + 1


func _roll_spawn(mob: Dictionary) -> void:
	var alt := float(mob.chance) >= 1.0 or (float(mob.chance) > 0.0 and rng.randf() < float(mob.chance))
	mob.k = mob.alt if alt else mob.base
	mob.kind = mob.pool[mob.k].duplicate()
	mob.hp = float(mob.kind.life)
	mob.swing_ms = 0
	mob.motion = {}
	mob.pace = 0.0
	mob.leap_ready = 0
	mob.last_hit_by = -1
	for part: Object in _hooks["combat_mob_spawned"]:
		part.call("combat_mob_spawned", mob)


# --- realtime ---------------------------------------------------------------

func realtime_join(peer_id: int, _user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join combat first."
	if not _world.in_world(peer_id):
		return "Join the world first."
	var block: Dictionary = class_block(_world.class_of(peer_id))
	var fighter := {"class": str(block["id"]), "stats": {}, "hp": 0.0, "dead_ms": 0, "swing_ms": 0, "hurt_ms": 0,
		"level": 1}
	for part: Object in _hooks["combat_fighter_joining"]:
		part.call("combat_fighter_joining", peer_id, fighter)
	fighter["level"] = maxi(int(fighter["level"]), 1)
	fighter["stats"] = build_stats(fighter)
	fighter["hp"] = float(fighter["stats"]["life"])
	fighters[peer_id] = fighter
	var ready := {"op": "ready", "class": fighter["class"], "level": fighter["level"], "xp": 0, "next": 0,
		"life": fighter["stats"]["life"], "range": fighter["stats"]["range"], "interval": swing_seconds(fighter),
		"respawn": respawn_seconds, "safe": {"center": [safe_center.x, safe_center.y], "half_extent": safe_half_extent}}
	for part: Object in _hooks["combat_ready_fields"]:
		ready.merge(part.call("combat_ready_fields", fighter), true)
	_realtime.send(peer_id, CHANNEL, ready)
	return true


func realtime_message(peer_id: int, _user: String, message: Dictionary) -> void:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty():
		return
	match message.get("op", ""):
		"attack":
			var reason := attack(peer_id, message.get("target"), Time.get_ticks_msec())
			if not reason.is_empty():
				_realtime.send(peer_id, CHANNEL, {"op": "denied", "reason": reason})
				for part: Object in _hooks["combat_attack_refused"]:
					part.call("combat_attack_refused", peer_id, fighter, reason, message.get("target"))
		"respawn":
			respawn(peer_id, Time.get_ticks_msec())
		"sheet":
			_realtime.send(peer_id, CHANNEL, sheet_for(fighter))
		_:
			for part: Object in _hooks["combat_message"]:
				var verdict: Variant = part.call("combat_message", peer_id, fighter, message, Time.get_ticks_msec())
				if verdict == null:
					continue
				if not str(verdict).is_empty():
					_realtime.send(peer_id, CHANNEL, {"op": "denied", "reason": str(verdict)})
				return


func realtime_leave(peer_id: int, _user: String) -> void:
	if fighters.has(peer_id):
		for part: Object in _hooks["combat_fighter_leaving"]:
			part.call("combat_fighter_leaving", peer_id, fighters[peer_id])
	fighters.erase(peer_id)
	for mob in mobs:
		if mob["target"] == peer_id:
			_give_up(mob)


func realtime_tick(delta: float) -> void:
	step(delta, Time.get_ticks_msec())
	_since_snapshot += delta
	if _since_snapshot >= snapshot_seconds:
		_since_snapshot = 0.0
		for peer_id in fighters:
			_realtime.send(peer_id, CHANNEL, snapshot_for(peer_id), false)


# --- rules in time ----------------------------------------------------------

## One player attack at server time `now_ms`. Returns "" when it was carried out, or why not.
func attack(peer_id: int, target: Variant, now_ms: int) -> String:
	var fighter: Dictionary = fighters.get(peer_id, {})
	var aimed: Variant = aim(peer_id, target)
	if aimed is String:
		return aimed
	var mob: Dictionary = aimed
	if now_ms < int(fighter["swing_ms"]) - swing_grace_ms():
		return "cooldown"
	for part: Object in _hooks["combat_before_attack"]:
		var refused := str(part.call("combat_before_attack", peer_id, fighter))
		if not refused.is_empty():
			return refused
	fighter["swing_ms"] = now_ms + int(swing_seconds(fighter) * 1000.0)
	strike(peer_id, mob, fighter["stats"], now_ms)
	return ""


## Checks that `peer_id` may hit `target` (a monster id) right now with a weapon of its own range.
## Returns the monster, or the reason it cannot: "dead", "target", "safe" or "range".
## `reach` overrides the weapon's range (spells reach further than the weapon held).
func aim(peer_id: int, target: Variant, reach_m := -1.0) -> Variant:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty() or fighter["dead_ms"] != 0:
		return "dead"
	if typeof(target) not in [TYPE_INT, TYPE_FLOAT]:
		return "target"
	var mob: Dictionary = mob_by_id(int(target))
	if mob.is_empty() or mob["dead_ms"] != 0:
		return "target"
	var here: Variant = _world.position_of(peer_id)
	if here == null:
		return "target"
	# No fighting inside the walls: neither from there nor at anything standing there.
	if in_safe_zone(here) or in_safe_zone(mob["p"]):
		return "safe"
	# The slack covers movement between position updates; at fist reach it is halved at most.
	var reach := float(fighter["stats"]["range"]) if reach_m <= 0.0 else reach_m
	if _flat(here, mob["p"]) > reach + minf(range_slack_m, reach * 0.5):
		return "range"
	return mob


## One hit of `attacker` (a stat block: the player's own, or a skill's) from `peer_id` on `mob`: rolls
## it, takes the life, tells the parts and clients, and finishes the monster if it died. Returns the
## outcome ({"amount", "hits"}). Callers have already checked range, cooldown and cost.
func strike(peer_id: int, mob: Dictionary, attacker: Dictionary, now_ms: int) -> Dictionary:
	var fighter: Dictionary = fighters[peer_id]
	var outcome: Dictionary = Rules.resolve(attacker, mob["kind"], rng, _hooks["combat_modify_hit"], mitigator())
	var taken: float = absorb_mob(mob, float(outcome["amount"]))
	var dealt := minf(taken, float(mob["hp"]))
	mob["hp"] = maxf(float(mob["hp"]) - taken, 0.0)
	for part: Object in _hooks["combat_player_hit"]:
		part.call("combat_player_hit", peer_id, fighter, outcome, dealt)
	if dealt > 0.0:
		mob["hurt_by"][peer_id] = float(mob["hurt_by"].get(peer_id, 0.0)) + dealt
	mob["last_hit_by"] = peer_id
	if mob["target"] == -1 and not mob["returning"]:
		mob["target"] = peer_id
	_announce_hit("p%d" % peer_id, "m%d" % mob["id"], outcome, mob["hp"], mob["kind"]["life"], mob["p"])
	kill_mob(mob, now_ms)
	return outcome


## One hit of monster `attacker` on monster `target` (town guards on intruders, and later camps at war):
## rolls it against the target's kind, takes the life through its shields, tells clients, and
## finishes it if it died. No player is credited. Returns the outcome ({"amount", "hits"}).
func mob_hits_mob(attacker: Dictionary, target: Dictionary, now_ms: int) -> Dictionary:
	var outcome: Dictionary = Rules.resolve(attacker["kind"], target["kind"], rng, [], mitigator())
	target["hp"] = maxf(float(target["hp"]) - absorb_mob(target, float(outcome["amount"])), 0.0)
	target["last_hit_by"] = -1
	_announce_hit("m%d" % attacker["id"], "m%d" % target["id"], outcome, target["hp"], target["kind"]["life"], target["p"])
	kill_mob(target, now_ms)
	return outcome


## What is left of `amount` damage to `mob` after the parts that shield monsters (every part, in order).
func absorb_mob(mob: Dictionary, amount: float) -> float:
	for part: Object in _hooks["combat_mob_absorb"]:
		amount = float(part.call("combat_mob_absorb", mob, amount))
	return amount


## One monster hit on player `peer_id` by `attacker` (the monster's own kind, or a copy with other
## damage for a special attack): rolls it, takes the life through shields, tells clients and parts, and
## finishes the player if they died. Returns the outcome ({"amount", "hits"}).
func hit_player(mob: Dictionary, peer_id: int, attacker: Dictionary, now_ms: int) -> Dictionary:
	var prey: Dictionary = fighters[peer_id]
	var outcome: Dictionary = Rules.resolve(attacker, prey["stats"], rng, _hooks["combat_modify_hit"], mitigator())
	prey["hp"] = maxf(float(prey["hp"]) - absorb_damage(prey, float(outcome["amount"])), 0.0)
	if outcome["amount"] > 0:
		prey["hurt_ms"] = now_ms
	var there: Variant = _world.position_of(peer_id)
	_announce_hit("m%d" % mob["id"], "p%d" % peer_id, outcome, prey["hp"], prey["stats"]["life"],
		there if there != null else mob["p"])
	for part: Object in _hooks["combat_monster_hit"]:
		part.call("combat_monster_hit", mob, peer_id, outcome, now_ms)
	kill_player(peer_id, now_ms)
	return outcome


## The living players within `radius` metres of `point`, outside the safe zone.
func fighters_near(point: Vector3, radius: float) -> Array:
	var found: Array = []
	for peer_id: int in fighters:
		var there: Variant = _world.position_of(peer_id)
		if there != null and fighters[peer_id]["dead_ms"] == 0 and not in_safe_zone(there) and _flat(point, there) <= radius:
			found.append(peer_id)
	return found


## Gives `amount` of life to a living player after the parts' healing scales (corruption), never
## above maximum life. Returns the life actually restored.
func heal_player(peer_id: int, amount: float) -> float:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty() or fighter["dead_ms"] != 0 or not is_finite(amount) or amount <= 0.0:
		return 0.0
	for part: Object in _hooks["combat_healing_scale"]:
		amount *= clampf(float(part.call("combat_healing_scale", fighter)), 0.0, 10.0)
	var before := float(fighter["hp"])
	fighter["hp"] = minf(float(fighter["stats"]["life"]), before + amount)
	return float(fighter["hp"]) - before


## `mob["last_hit_by"]` is the peer id of the last player whose hit or effect hurt it (-1 for none), for
## parts that reward the killer. Marks a monster whose life has run out as dead, tells nearby clients and the parts. Does nothing
## for a monster that still has life or is already dead. Call it after taking life from a monster.
func kill_mob(mob: Dictionary, now_ms: int) -> void:
	if float(mob["hp"]) > 0.0 or mob["dead_ms"] != 0:
		return
	mob["dead_ms"] = now_ms
	mob["target"] = -1
	_broadcast_near(mob["p"], {"op": "die", "who": "m%d" % mob["id"]})
	for part: Object in _hooks["combat_monster_killed"]:
		part.call("combat_monster_killed", mob)
	mob["hurt_by"] = {}


## Marks a player whose life has run out as dead and makes monsters stop chasing them. Does nothing
## for a player who still has life or is already dead. Call it after taking life from a player.
func kill_player(peer_id: int, now_ms: int) -> void:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty() or float(fighter["hp"]) > 0.0 or fighter["dead_ms"] != 0:
		return
	fighter["dead_ms"] = now_ms
	var there: Variant = _world.position_of(peer_id)
	if there != null:
		_broadcast_near(there, {"op": "die", "who": "p%d" % peer_id})
	for mob in mobs:
		if mob["target"] == peer_id:
			_give_up(mob)
	for part: Object in _hooks["combat_player_killed"]:
		part.call("combat_player_killed", peer_id, there)


## How fast a monster moves now, after the parts' speed scales (chilled, staggered).
func mob_speed(mob: Dictionary) -> float:
	var speed := float(mob["kind"]["speed"])
	for part: Object in _hooks["combat_speed_scale"]:
		speed *= clampf(float(part.call("combat_speed_scale", mob["kind"])), 0.0, 2.0)
	return speed


## Brings a dead player back at the spawn point once `respawn_seconds` have passed.
func respawn(peer_id: int, now_ms: int) -> bool:
	var fighter: Dictionary = fighters.get(peer_id, {})
	if fighter.is_empty() or fighter["dead_ms"] == 0 or now_ms - int(fighter["dead_ms"]) < respawn_seconds * 1000.0:
		return false
	fighter["dead_ms"] = 0
	fighter["hp"] = float(fighter["stats"]["life"])
	fighter["hurt_ms"] = 0
	_world.send_home(peer_id)
	_realtime.send(peer_id, CHANNEL, {"op": "respawned", "hp": fighter["stats"]["life"], "max": fighter["stats"]["life"]})
	return true


## Advances monsters, parts and life regeneration by `delta` seconds, at server time `now_ms`.
func step(delta: float, now_ms: int) -> void:
	for peer_id in fighters.keys():
		if not _world.in_world(peer_id):
			realtime_leave(peer_id, "")
	for mob in mobs:
		_step_mob(mob, delta, now_ms)
	for part: Object in _hooks["combat_tick"]:
		part.call("combat_tick", now_ms)
	for fighter in fighters.values():
		if fighter["dead_ms"] == 0 and now_ms - int(fighter["hurt_ms"]) >= regen_delay * 1000.0:
			var life := float(fighter["stats"]["life"])
			fighter["hp"] = minf(life, float(fighter["hp"]) + life * regen_per_second * delta
				+ clampf(float(fighter["stats"].get("life_regen", 0.0)), 0.0, 1000.0) * delta)


func _step_mob(mob: Dictionary, delta: float, now_ms: int) -> void:
	for part: Object in _hooks["combat_mob_step"]:
		if part.call("combat_mob_step", mob, delta, now_ms):
			return
	var before: Vector3 = mob["p"]
	_think(mob, delta, now_ms)
	# Monsters never walk into town: one that would is turned back home.
	if mob["dead_ms"] == 0 and in_safe_zone(mob["p"]) and not in_safe_zone(before):
		mob["p"] = before
		_give_up(mob)


func _think(mob: Dictionary, delta: float, now_ms: int) -> void:
	var kind: Dictionary = mob["kind"]
	if mob["dead_ms"] != 0:
		if now_ms - int(mob["dead_ms"]) >= float(kind["respawn"]) * 1000.0:
			mob["dead_ms"] = 0
			_roll_spawn(mob)
			mob["p"] = mob["home"]
			mob["target"] = -1
			mob["returning"] = false
			mob["hurt_by"] = {}
		return
	if mob["target"] != -1 and not _can_chase(mob, int(mob["target"])):
		_give_up(mob)
	if mob["returning"]:
		mob["p"] = _toward(mob["p"], mob["home"], mob_speed(mob) * delta)
		if _flat(mob["p"], mob["home"]) < 0.5:
			mob["returning"] = false
			mob["hp"] = float(kind["life"])
			mob["hurt_by"] = {}
		return
	if mob["target"] == -1:
		mob["target"] = _nearest_prey(mob)
		if mob["target"] == -1:
			for part: Object in _hooks["combat_mob_idle"]:
				part.call("combat_mob_idle", mob, delta, now_ms)
			return
	var prey: Dictionary = fighters[mob["target"]]
	var there: Vector3 = _world.position_of(mob["target"])
	var distance := _flat(mob["p"], there)
	if mob.k == "carrion":
		if not _carrion_contact(mob, there, distance, delta, now_ms):
			return
	elif distance > float(kind["range"]):
		mob["p"] = _toward(mob["p"], there, minf(mob_speed(mob) * delta, distance - float(kind["range"]) * 0.8))
		return
	if mob.k != "carrion" and now_ms < int(mob["swing_ms"]):
		return
	if mob.k != "carrion":
		mob["swing_ms"] = now_ms + int(float(kind["interval"]) * 1000.0)
	hit_player(mob, int(mob["target"]), kind, now_ms)
	if prey["hp"] <= 0.0:
		_give_up(mob)


# Attacks lock their heading at windup. Never apply damage from a client event.
func _carrion_contact(mob: Dictionary, there: Vector3, gap: float, delta: float, now: int) -> bool:
	var action: Dictionary = mob.motion
	var reach := float(mob.kind.range)
	if not action.is_empty():
		var age := now - int(action.start)
		action.age = age
		if action.clip == "Pounce":
			var phase := clampf((age - 310.0) / 648.0, 0.0, 1.0)
			var next: Vector3 = action.origin.lerp(action.landing, phase)
			if in_safe_zone(next) or _flat(next, mob.home) > float(mob.kind.leash):
				_give_up(mob)
				return false
			mob.p = next
		if age >= int(action.contact) and not action.spent:
			action.spent = true
			var offset: Vector3 = there - mob.p
			offset.y = 0.0
			return offset.length() <= reach and offset.dot(action.forward) >= 0.0
		if age >= int(action.duration):
			mob.motion = {}
		return false

	var leap := gap > 2.2 and gap <= 3.65 and now >= int(mob.leap_ready)
	if now >= int(mob.swing_ms) and (leap or gap <= reach):
		var clip := "Pounce" if leap else ("Claw Swipe" if rng.randf() < 0.55 else "Bite")
		var facing := Vector3(there.x - mob.p.x, 0, there.z - mob.p.z).normalized()
		mob.motion = {"clip": clip, "start": now, "age": 0, "spent": false, "forward": facing,
			"origin": mob.p, "landing": _toward(mob.p, there, gap - 1.1),
			"contact": 958 if leap else (535 if clip == "Claw Swipe" else 510),
			"duration": 1350 if leap else (1050 if clip == "Claw Swipe" else 900)}
		mob.swing_ms = now + int(float(mob.kind.interval) * 1000.0)
		mob.pace = 0.0
		if leap:
			mob.leap_ready = now + 5500
		return false
	var remaining := maxf(0.0, gap - reach * 0.84)
	var desired := minf(float(mob.kind.speed), sqrt(14.0 * remaining))
	mob.pace = move_toward(float(mob.pace), desired, 9.0 * delta)
	mob.p = _toward(mob.p, there, minf(remaining, mob.pace * delta))
	return false


## True while `mob` may keep chasing `peer_id`: alive, in the world, outside the safe zone
## and with the monster inside its leash.
func _can_chase(mob: Dictionary, peer_id: int) -> bool:
	var prey: Dictionary = fighters.get(peer_id, {})
	var there: Variant = _world.position_of(peer_id)
	return not prey.is_empty() and prey["dead_ms"] == 0 and there != null and not in_safe_zone(there) \
		and _flat(mob["p"], mob["home"]) <= float(mob["kind"]["leash"])


## The nearest living player outside the safe zone within the monster's aggro radius, or -1.
func _nearest_prey(mob: Dictionary) -> int:
	var best := -1
	var best_distance := float(mob["kind"]["aggro"])
	for peer_id in fighters:
		if fighters[peer_id]["dead_ms"] != 0:
			continue
		var there: Variant = _world.position_of(peer_id)
		if there == null or in_safe_zone(there):
			continue
		var distance := _flat(mob["p"], there)
		if distance <= best_distance:
			best = peer_id
			best_distance = distance
	return best


func _give_up(mob: Dictionary) -> void:
	mob.motion = {}
	mob.pace = 0.0
	mob["target"] = -1
	mob["returning"] = _flat(mob["p"], mob["home"]) >= 0.5 or float(mob["hp"]) < float(mob["kind"]["life"])


## A saved document of `key` as plain data: the real store answers {"ok","data"}, a simple one
## answers the data itself. {} when there is none. For parts that save per character.
func read_saved(key: String) -> Dictionary:
	if documents == null:
		return {}
	var raw: Variant = documents.read_document(key, {})
	if raw is Dictionary and raw.has("ok") and raw.get("data") is Dictionary:
		return raw["data"]
	return raw if raw is Dictionary else {}


## Writes a document for `key`. False when there is no store or the write failed.
func write_saved(key: String, data: Dictionary) -> bool:
	return documents != null and documents.write_document(key, data)


# --- views ------------------------------------------------------------------

## The character sheet a client asks for with {"op":"sheet"}: the class, level, attributes and
## every numeric stat the parts have set, so a new part's stats show up without changes here.
func sheet_for(fighter: Dictionary) -> Dictionary:
	var numbers := {}
	for key: String in fighter["stats"]:
		var value: Variant = fighter["stats"][key]
		if value is float or value is int:
			numbers[key] = value
		elif value is Array and value.size() == 2 and (value[0] is float or value[0] is int):
			numbers[key] = [value[0], value[1]]
		elif value is Dictionary:
			var inner := {}
			for name: String in value:
				if value[name] is float or value[name] is int:
					inner[name] = value[name]
			numbers[key] = inner
	var sheet := {"op": "sheet", "class": fighter["class"], "level": fighter["level"], "attributes": fighter.get("attributes", {}),
		"stats": numbers}
	for part: Object in _hooks["combat_sheet"]:
		sheet.merge(part.call("combat_sheet", fighter), true)
	return sheet


## What `peer_id` sees: its own life, then nearby monsters and players, nearest first.
func snapshot_for(peer_id: int) -> Dictionary:
	var fighter: Dictionary = fighters[peer_id]
	var me := {"hp": int(ceil(fighter["hp"])), "max": fighter["stats"]["life"], "dead": fighter["dead_ms"] != 0,
		"lvl": fighter["level"]}
	for part: Object in _hooks["combat_snapshot_me"]:
		me.merge(part.call("combat_snapshot_me", fighter), true)
	var here: Variant = _world.position_of(peer_id)
	if here == null:
		return {"op": "snap", "me": me, "mobs": [], "players": []}
	var near: Array = []
	for mob in mobs:
		var distance := _flat(here, mob["p"])
		if mob["dead_ms"] == 0 and distance <= interest_radius:
			near.append([distance, mob])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var shown: Array = []
	for entry in near.slice(0, MAX_SNAPSHOT_MOBS):
		var mob: Dictionary = entry[1]
		shown.append({"id": mob["id"], "k": mob["k"], "n": mob["kind"]["name"], "p": _array(mob["p"]),
			"hp": int(ceil(mob["hp"])), "max": mob["kind"]["life"], "lvl": mob["kind"]["level"]})
		for part: Object in _hooks["combat_snapshot_mob"]:
			shown.back().merge(part.call("combat_snapshot_mob", mob), true)
		if mob.k == "carrion" and mob.target != -1:
			var row: Dictionary = shown.back()
			var focus: Variant = _world.position_of(mob.target)
			if focus != null:
				row["focus"] = _array(focus)
			if not mob.motion.is_empty():
				row["clip"] = mob.motion.clip
				row["age"] = mob.motion.age
				row["serial"] = mob.motion.start
				row["face"] = _array(mob.motion.forward)
	var others: Array = []
	for other_id in fighters:
		var there: Variant = _world.position_of(other_id)
		if other_id != peer_id and there != null and _flat(here, there) <= interest_radius:
			others.append([_flat(here, there), other_id])
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var players: Array = []
	for entry in others.slice(0, MAX_SNAPSHOT_PLAYERS):
		var other: Dictionary = fighters[entry[1]]
		players.append({"id": entry[1], "hp": int(ceil(other["hp"])), "max": other["stats"]["life"], "lvl": other["level"]})
	return {"op": "snap", "me": me, "mobs": shown, "players": players}


func mob_by_id(id: int) -> Dictionary:
	return mobs[id - 1] if id >= 1 and id <= mobs.size() else {}


## Where the server has a player (Vector3), or null when they are not in the world.
func player_position(peer_id: int) -> Variant:
	return _world.position_of(peer_id) if _world != null else null


func in_safe_zone(position: Vector3) -> bool:
	return absf(position.x - safe_center.x) <= safe_half_extent and absf(position.z - safe_center.y) <= safe_half_extent


func _announce_hit(source: String, target: String, outcome: Dictionary, hp: float, life: int, where: Vector3) -> void:
	var crit := false
	var dodged := true
	for hit in outcome["hits"]:
		crit = crit or hit["crit"]
		dodged = dodged and hit["dodged"]
	_broadcast_near(where, {"op": "hit", "src": source, "dst": target, "amount": outcome["amount"], "crit": crit,
		"dodged": dodged, "hp": int(ceil(hp)), "max": life})


## Sends a reliable message to every fighter within interest_radius of `where`.
func _broadcast_near(where: Vector3, message: Dictionary) -> void:
	for peer_id in fighters:
		var there: Variant = _world.position_of(peer_id)
		if there != null and _flat(there, where) <= interest_radius:
			_realtime.send(peer_id, CHANNEL, message)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## `from` moved `step` metres toward `to` on the ground plane, never past it.
static func _toward(from: Vector3, to: Vector3, step: float) -> Vector3:
	var gap := Vector2(to.x - from.x, to.z - from.z)
	if step <= 0.0 or gap.length() < 0.0001:
		return from
	var moved := gap.limit_length(step)
	return Vector3(from.x + moved.x, from.y, from.z + moved.y)


static func _array(position: Vector3) -> Array:
	return [snappedf(position.x, 0.01), snappedf(position.y, 0.01), snappedf(position.z, 0.01)]
