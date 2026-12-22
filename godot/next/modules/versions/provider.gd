extends RefCounted
## Game versions (client): shows the round a Seasonal or Blitz character plays in, under the place
## name at the top right ("SEASON 1  •  89d left" or "ROUND 2  •  13d left  •  XP x3  •  DROPS x2"),
## and says it once in the chat when the character enters. Eternal characters see nothing.
## It only listens to the server's "versions" channel; the server decides every rule.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const HudLayout := preload("res://scripts/screens/hud_layout.gd")
const CHANNEL := "versions"

## The last {"op":"round", ...} from the server, with "at" (msec) when it arrived.
var current: Dictionary = {}
var world_override = null
var _app
var _world
var _events
var _session := -1
var _label: Label
var _announced := -1


func module_enable(manager) -> bool:
	_events = manager.event_bus if manager != null else null
	return true


func module_disable(_manager) -> bool:
	if _world != null:
		_world.unlisten(CHANNEL)
	_world = null
	_session = -1
	current = {}
	_drop_label()
	return true


func app_tick(_delta: float, app) -> void:
	_app = app
	var world = _world_provider()
	if world != _world:
		if _world != null:
			_world.unlisten(CHANNEL)
		_world = world
		if _world != null:
			_world.listen(CHANNEL, _message)
	if _world == null or app.screen != ScreenIds.Screen.GAME or not _world.is_online():
		_session = -1
		_drop_label()
		return
	if _session != _world.session:
		_session = _world.session
		current = {}
		_world.send(CHANNEL, {"op": "join"})
	_show()


func _world_provider():
	if world_override != null:
		return world_override
	if _app == null or _app.module_manager.get_state("world-network") != "enabled":
		return null
	return _app.module_manager.modules.get("world-network", {}).get("provider")


func _message(message: Dictionary) -> void:
	if str(message.get("op", "")) != "round":
		return
	current = message.duplicate(true)
	current["at"] = Time.get_ticks_msec()
	var text := describe(current, 0)
	if not text.is_empty() and _announced != _session and _events != null:
		_announced = _session
		_events.publish("chat.line", {"channel": "System", "text": "You play %s: %s. Your character moves to Eternal when it ends." % [
			str(current.get("version", "")), text]})


## The text for `info` after `elapsed_seconds`: "" for Eternal, else the round, time left and
## any rate above 1.
static func describe(info: Dictionary, elapsed_seconds: int) -> String:
	if not (info.get("number") is int or info.get("number") is float) or not (info.get("seconds_left") is int or info.get("seconds_left") is float):
		return ""
	var line := "%s %d  •  %s" % [str(info.get("label", "Round")).to_upper(), int(info["number"]),
		time_left(maxi(int(info["seconds_left"]) - elapsed_seconds, 0))]
	for rate: Array in [["xp_rate", "XP"], ["drop_rate", "DROPS"]]:
		var value: Variant = info.get(rate[0], 1.0)
		if (value is int or value is float) and float(value) > 1.0:
			line += "  •  %s x%s" % [rate[1], str(snappedf(float(value), 0.1)).trim_suffix(".0")]
	return line


## "13d left", "5h left", "20m left", "ending".
static func time_left(seconds: int) -> String:
	if seconds <= 0:
		return "ending"
	if seconds >= 86400:
		return "%dd left" % (seconds / 86400)
	if seconds >= 3600:
		return "%dh left" % (seconds / 3600)
	return "%dm left" % maxi(seconds / 60, 1)


func _show() -> void:
	var hud: Variant = _app.game_screens.game_hud if _app != null else null
	var elapsed := int((Time.get_ticks_msec() - int(current.get("at", 0))) / 1000)
	var text := describe(current, elapsed)
	if not hud is Control or not is_instance_valid(hud) or text.is_empty():
		_drop_label()
		return
	if _label == null or not is_instance_valid(_label) or _label.get_parent() != hud:
		_label = Label.new()
		_label.name = "RoundLabel"
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_theme_font_size_override("font_size", 13)
		if _app.get("game_style") != null:
			_app.game_style.label(_label, "accent", 4)
		hud.add_child(_label)
	_label.text = text
	var view: Vector2 = hud.get_viewport_rect().size
	var s := HudLayout.scale_for(view)
	_label.size = Vector2(360, 22) * s
	# Under the place name, left of the minimap.
	_label.position = Vector2(view.x - HudLayout.EDGE - 170.0 * s - _label.size.x, HudLayout.EDGE + 50.0 * s)


func _drop_label() -> void:
	if _label != null and is_instance_valid(_label):
		_label.queue_free()
	_label = null
