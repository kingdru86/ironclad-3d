extends RefCounted
## Realistic Adaptations: the parent module that every realism feature plugs into (Realistic Time
## now; weather, water, nature, animals and pathing later). Each of those is its own module that
## lists `realism` under `requires`, so they load after this one and switch off with it.
##
## This module holds the settings all realism features share. It stores no data. Remove it and every
## module that requires it is switched off with it; the rest of the game is unaffected.
##
## Config `strength` (0 to 100, default 100): how strongly realism features should apply their
## effects, as a percentage that each feature may use to tone itself down on weak servers.

const READS_PER_MINUTE := 120

var strength := 100


## Checks the configuration. Returns a message instead of true when `strength` is out of range.
func module_start(context: Dictionary) -> Variant:
	strength = int(context["config"].get("strength", 100))
	if strength < 0 or strength > 100:
		return "strength must be between 0 and 100"
	return true


func module_stop(_context: Dictionary) -> void:
	pass


## GET /v1/realism/status: the shared settings. Anything else is 404.
func handle(method: String, endpoint: String, _body: Dictionary, context: Dictionary) -> Dictionary:
	if method != "GET" or endpoint.get_slice("?", 0) != "/v1/realism/status":
		return {"code": 404, "body": {"ok": false, "error": "Not found."}}
	if not context["rate"].call("realism:" + str(context["viewer"]), READS_PER_MINUTE, 60):
		return {"code": 429, "body": {"ok": false, "error": "You are refreshing too fast."}}
	return {"code": 200, "body": {"ok": true, "strength": strength}}
