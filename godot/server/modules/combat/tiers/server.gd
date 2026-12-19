extends RefCounted
## Combat: Tiers, a sub-module of `combat`. Gives monsters the strength and tricks of their tier, with
## the original IRONCLAD multipliers (a monster names its tier in its definition):
##   regular   as configured
##   elite     life x1.45, damage x1.12, a shield of 18% of its life
##   enhanced  life x1.65, damage x1.18, a shock nova every NOVA_SECONDS while it fights
##   boss      life x2.5, damage x1.25, fire damage that burns; three phases: at 66% and 33% of its
##             life it grows PHASE_GROWTH stronger and sends out a nova
##   uber      life x3.7, damage x1.38, shadow damage that corrupts
##   world     life x5.2, damage x1.48, lightning damage that shocks
## Tiers that hurt with a status (boss, uber, world) apply it to a player on STATUS_CHANCE of their
## hits and to everyone caught in a nova, but only while combat-statuses is running. Burning does
## BURN_SHARE of the hit that lit it each second. A nova hits every living player within NOVA_RADIUS
## metres outside the safe zone, for NOVA_DAMAGE times the monster's damage.
## XP for the tier is already in combat-progression. The phase, nova and status numbers are this
## port's own: the original design names these effects but not their amounts.
## Each monster has its own copy of its kind (the parent makes it when it spawns), so this
## changes only that monster, and a respawn starts it fresh. Monsters already standing when
## the part starts are changed too. Stopping the part leaves them as they are until they respawn.
##
## Switched off, every monster is as configured.

const TIERS := {
	"regular": {"life": 1.0, "damage": 1.0},
	"elite": {"life": 1.45, "damage": 1.12, "shield": 0.18},
	"enhanced": {"life": 1.65, "damage": 1.18, "nova": "shocked"},
	"boss": {"life": 2.5, "damage": 1.25, "type": "fire", "status": "burning", "phases": true},
	"uber": {"life": 3.7, "damage": 1.38, "type": "shadow", "status": "corrupted"},
	"world": {"life": 5.2, "damage": 1.48, "type": "lightning", "status": "shocked"},
}
const NOVA_SECONDS: float = 8.0
const NOVA_RADIUS: float = 6.0
const NOVA_DAMAGE: float = 1.0
const PHASE_AT := [0.66, 0.33]
const PHASE_GROWTH: float = 1.1
const STATUS_CHANCE: float = 0.3
const BURN_SHARE: float = 0.25

var _core: Object
var _id: String = ""


func module_start(context: Dictionary) -> Variant:
	_core = context["services"].get_service("combat.core")
	if _core == null:
		return "the combat module is not running"
	_id = str(context["id"])
	_core.call("add_part", _id, self)
	for mob: Dictionary in _core.get("mobs"):
		combat_mob_spawned(mob)
	return true


func module_stop(_context: Dictionary) -> void:
	if _core != null:
		_core.call("remove_part", _id)
	_core = null


## Hook for the parent: a monster (re)spawned, so give it its tier. Does nothing twice for one copy.
func combat_mob_spawned(mob: Dictionary) -> void:
	var kind: Dictionary = mob["kind"]
	if kind.get("tiered", false):
		return
	var tier: Dictionary = TIERS.get(str(kind.get("tier", "regular")), TIERS["regular"])
	kind["tiered"] = true
	kind["life"] = maxi(int(round(float(kind["life"]) * float(tier["life"]))), 1)
	kind["damage"] = [float(kind["damage"][0]) * float(tier["damage"]), float(kind["damage"][1]) * float(tier["damage"])]
	if tier.has("type") and str(kind.get("type", "physical")) == "physical":
		kind["type"] = tier["type"]
	kind["base_damage"] = kind["damage"].duplicate()
	kind["shield"] = float(kind["life"]) * float(tier.get("shield", 0.0))
	kind["shield_max"] = kind["shield"]
	mob["hp"] = float(kind["life"])
	mob["phase"] = 1
	mob["nova_ms"] = 0


## Hook for the parent: the snapshot shows a monster's tier, shield and boss phase.
func combat_snapshot_mob(mob: Dictionary) -> Dictionary:
	var kind: Dictionary = mob["kind"]
	return {"tier": kind.get("tier", "regular"), "shield": int(ceil(float(kind.get("shield", 0.0)))), "phase": int(mob.get("phase", 1))}


## Hook for the parent: a shield soaks damage first.
func combat_mob_absorb(mob: Dictionary, amount: float) -> float:
	var kind: Dictionary = mob["kind"]
	var shield: float = float(kind.get("shield", 0.0))
	if shield <= 0.0:
		return amount
	var soaked: float = minf(shield, amount)
	kind["shield"] = shield - soaked
	return amount - soaked


## Hook for the parent: a tier that hurts with a status sometimes passes it on.
func combat_monster_hit(mob: Dictionary, peer_id: int, outcome: Dictionary, _now_ms: int) -> void:
	var status: String = _status_of(mob)
	if status.is_empty() or int(outcome["amount"]) <= 0 or _core.get("rng").randf() >= STATUS_CHANCE:
		return
	_afflict(mob, peer_id, status, float(outcome["amount"]))


## Hook for the parent: shields refill at full life, phases follow life, enhanced monsters nova.
func combat_tick(now_ms: int) -> void:
	for mob: Dictionary in _core.get("mobs"):
		if mob["dead_ms"] != 0 or not mob["kind"].get("tiered", false):
			continue
		var kind: Dictionary = mob["kind"]
		var tier: Dictionary = TIERS.get(str(kind.get("tier", "regular")), TIERS["regular"])
		if float(mob["hp"]) >= float(kind["life"]):
			kind["shield"] = kind["shield_max"]
		if tier.get("phases", false):
			_follow_phase(mob, now_ms)
		if tier.has("nova") and mob["target"] != -1:
			if now_ms >= int(mob["nova_ms"]):
				mob["nova_ms"] = now_ms + int(NOVA_SECONDS * 1000.0)
				_nova(mob, now_ms, str(tier["nova"]))


## Sets a boss's phase from its life, growing stronger and novaing on each step down.
func _follow_phase(mob: Dictionary, now_ms: int) -> void:
	var kind: Dictionary = mob["kind"]
	var ratio: float = float(mob["hp"]) / float(kind["life"])
	var phase: int = 1
	for threshold: float in PHASE_AT:
		if ratio <= threshold:
			phase += 1
	var before: int = int(mob["phase"])
	if phase == before:
		return
	mob["phase"] = phase
	var growth: float = pow(PHASE_GROWTH, phase - 1)
	kind["damage"] = [float(kind["base_damage"][0]) * growth, float(kind["base_damage"][1]) * growth]
	if phase > before:
		_nova(mob, now_ms, _status_of(mob))


## A burst that hits every living player near the monster, then afflicts them with `status`.
func _nova(mob: Dictionary, now_ms: int, status: String) -> void:
	var attacker: Dictionary = mob["kind"].duplicate()
	attacker["damage"] = [float(attacker["damage"][0]) * NOVA_DAMAGE, float(attacker["damage"][1]) * NOVA_DAMAGE]
	attacker["hits"] = 1
	for peer_id: int in _core.call("fighters_near", mob["p"], NOVA_RADIUS):
		var outcome: Dictionary = _core.call("hit_player", mob, peer_id, attacker, now_ms)
		if not status.is_empty() and _core.get("fighters")[peer_id]["dead_ms"] == 0:
			_afflict(mob, peer_id, status, float(outcome["amount"]))


func _afflict(_mob: Dictionary, peer_id: int, status: String, dealt: float) -> void:
	var statuses: Variant = _core.get("parts").get("combat-statuses")
	if statuses != null:
		statuses.afflict_player(peer_id, status, 0.0, dealt * BURN_SHARE, -1)


static func _status_of(mob: Dictionary) -> String:
	return str(TIERS.get(str(mob["kind"].get("tier", "regular")), {}).get("status", ""))
