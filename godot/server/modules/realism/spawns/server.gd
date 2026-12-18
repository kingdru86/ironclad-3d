extends RefCounted
## Realistic Spawns: which creatures may be out at this time of day. A rule says when a kind of
## creature is active; the combat or wildlife module asks this module before it spawns or
## respawns that kind, so day-only and night-only creatures appear without either module
## knowing about the other's details.
##
## Config `rules` is a list of text rules, "kind:when", where `when` is one of
##   any          always out
##   day          the four daylight phases
##   night        the four night phases
##   a+b+c        any of the eight phases by name (morning, mid_morning, afternoon, late_afternoon,
##                evening, late_evening, midnight, pre_dawn), joined with +
## A kind with no rule is out at every time. Rules are checked when the server starts: a mistake
## stops this module with a message and nothing else.
##
## It reads the clock through the "realism.clock" service (Realistic Time). With that module off
## there is no clock, so every kind counts as out at every time and nothing is hidden.
## It stores no data. Route: GET /v1/spawns/active.

const PHASES := ["morning", "mid_morning", "afternoon", "late_afternoon", "evening", "late_evening", "midnight", "pre_dawn"]
const MAX_RULES := 200
const READS_PER_MINUTE := 120

## kind id -> Array of phase names the kind is out in.
var _rules := {}
var _services = null


func module_start(context: Dictionary) -> Variant:
	_services = context["services"]
	var parsed := parse_rules(context["config"].get("rules", []))
	if parsed.has("error"):
		return str(parsed["error"])
	_rules = parsed["rules"]
	return true


func module_stop(_context: Dictionary) -> void:
	_rules = {}


## Turns the rule list into {"rules": {kind: [phases]}} or {"error": message}.
static func parse_rules(list: Variant) -> Dictionary:
	if typeof(list) != TYPE_ARRAY or list.size() > MAX_RULES:
		return {"error": "rules must be a list of at most %d entries" % MAX_RULES}
	var rules := {}
	for entry in list:
		var text := str(entry)
		var parts := text.split(":")
		if typeof(entry) != TYPE_STRING or parts.size() != 2 or parts[0].strip_edges().is_empty():
			return {"error": "rule '%s' must look like kind:when" % text}
		var kind := parts[0].strip_edges()
		if rules.has(kind):
			return {"error": "kind '%s' has two rules" % kind}
		var when := parts[1].strip_edges()
		var phases: Array = []
		if when == "any":
			phases = PHASES.duplicate()
		elif when == "day":
			phases = PHASES.slice(0, 4)
		elif when == "night":
			phases = PHASES.slice(4, 8)
		else:
			for name in when.split("+"):
				if name not in PHASES:
					return {"error": "rule '%s' names an unknown phase '%s'" % [text, name]}
				if name not in phases:
					phases.append(name)
		rules[kind] = phases
	return {"rules": rules}


## True when `kind` may be out during `phase`. A kind without a rule, or an empty phase, is always allowed.
func is_active(kind: String, phase: String) -> bool:
	return phase.is_empty() or not _rules.has(kind) or phase in _rules[kind]


## The phase right now, or "" when there is no clock.
func current_phase() -> String:
	var clock = _services.get_service("realism.clock") if _services != null else null
	if clock == null:
		return ""
	return str(clock.current_state().get("phase", ""))


## The kinds with a rule that are out now: {"phase", "active": [...], "hidden": [...]}.
func snapshot(phase: String) -> Dictionary:
	var active: Array = []
	var hidden: Array = []
	for kind in _rules:
		(active if is_active(kind, phase) else hidden).append(kind)
	active.sort()
	hidden.sort()
	return {"phase": phase, "active": active, "hidden": hidden}


## GET /v1/spawns/active. Anything else is 404.
func handle(method: String, endpoint: String, _body: Dictionary, context: Dictionary) -> Dictionary:
	if method != "GET" or endpoint.get_slice("?", 0) != "/v1/spawns/active":
		return {"code": 404, "body": {"ok": false, "error": "Not found."}}
	if not context["rate"].call("spawns:" + str(context["viewer"]), READS_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "You are refreshing too fast."}}
	var body := snapshot(current_phase())
	body["ok"] = true
	body["clock"] = not str(body["phase"]).is_empty()
	return {"code": 200, "body": body}
