extends RefCounted
## Client side of the day and night cycle. The server owns the world clock; this module asks
## for the time of day when the player signs in and every few minutes after that, keeps time on
## its own between answers (using the cycle length the server reports) and sets the sun light and
## the background and ambient light of the 3D world to match. Every player sees the same sky.
##
## Lights in the group "graphics_sun" are the sun; environments in the group "sky_environment" are
## the sky. Before the first answer arrives, and when the server has no world clock, nothing is changed.
## Turning the module off puts the lights and environment back the way they were.

const SkyModel = preload("res://modules/realistic-time/sky_model.gd")
const CLOCK_PATH := "/v1/world/clock"
const REFRESH_SECONDS := 300.0
## The sky is updated this many times a second; it changes slowly, so there is no need for every frame.
const UPDATES_PER_SECOND := 4.0

var synced := false
var _hour_at_sync := 0.0
var _cycle_seconds := 1.0
var _sunrise := 6.0
var _sunset := 18.0
var _synced_at_msec := 0
var _since_refresh := REFRESH_SECONDS
var _since_update := 0.0
## Lights and environments as they were before this module changed them, for turning it off.
var _original := {}


func module_enable(_manager) -> bool:
	var hub = Engine.get_meta("realism_hub") if Engine.has_meta("realism_hub") else null
	if hub != null:
		hub.register("realistic-time", "Realistic Time")
	return true


## Puts back every light and environment this module changed.
func module_disable(_manager) -> bool:
	var hub = Engine.get_meta("realism_hub") if Engine.has_meta("realism_hub") else null
	if hub != null:
		hub.unregister("realistic-time")
	for node in _original:
		if not is_instance_valid(node):
			continue
		var saved: Dictionary = _original[node]
		if node is DirectionalLight3D:
			node.rotation_degrees = saved["rotation"]
			node.light_energy = saved["energy"]
			node.light_color = saved["color"]
		elif node is WorldEnvironment and node.environment != null:
			node.environment.background_color = saved["background"]
			node.environment.ambient_light_energy = saved["ambient"]
	_original = {}
	synced = false
	return true


## Asks for the time when due and updates the world's sky a few times a second.
func app_tick(delta: float, app) -> void:
	if app.remote_auth == null or app.remote_auth.session_token.is_empty():
		synced = false
		_since_refresh = REFRESH_SECONDS
		return
	_since_refresh += delta
	if _since_refresh >= REFRESH_SECONDS:
		_since_refresh = 0.0
		app.remote_auth.call_module(CLOCK_PATH, {}, HTTPClient.METHOD_GET)
	_since_update += delta
	if synced and _since_update >= 1.0 / UPDATES_PER_SECOND:
		_since_update = 0.0
		apply(app.get_tree())


## Takes the server's answer for the clock route. Anything malformed is ignored.
func app_reply(result: Dictionary, _app) -> void:
	if str(result.get("path", "")) != CLOCK_PATH or not result.get("ok", false):
		return
	for key in ["hour", "cycle_seconds", "sunrise", "sunset"]:
		if typeof(result.get(key)) not in [TYPE_INT, TYPE_FLOAT]:
			return
	if float(result["cycle_seconds"]) < 60.0 or float(result["hour"]) < 0.0 or float(result["hour"]) >= 24.0 \
			or float(result["sunrise"]) >= float(result["sunset"]):
		return
	_hour_at_sync = float(result["hour"])
	_cycle_seconds = float(result["cycle_seconds"])
	_sunrise = float(result["sunrise"])
	_sunset = float(result["sunset"])
	_synced_at_msec = Time.get_ticks_msec()
	synced = true


## The in-game hour now: the hour at the last answer plus the time since, at the server's pace.
func current_hour() -> float:
	var elapsed := (Time.get_ticks_msec() - _synced_at_msec) / 1000.0
	return fposmod(_hour_at_sync + elapsed / _cycle_seconds * 24.0, 24.0)


## Sets the sun and environment for the current hour.
func apply(tree: SceneTree) -> void:
	if tree == null:
		return
	var sky := SkyModel.sky_at(current_hour(), _sunrise, _sunset)
	for node in tree.get_nodes_in_group("graphics_sun"):
		if node is DirectionalLight3D:
			if not _original.has(node):
				_original[node] = {"rotation": node.rotation_degrees, "energy": node.light_energy, "color": node.light_color}
			node.rotation_degrees = Vector3(sky["sun_pitch"], sky["sun_yaw"], 0.0)
			node.light_energy = sky["light_energy"]
			node.light_color = sky["light_color"]
	for node in tree.get_nodes_in_group("sky_environment"):
		if node is WorldEnvironment and node.environment != null:
			if not _original.has(node):
				_original[node] = {"background": node.environment.background_color, "ambient": node.environment.ambient_light_energy}
			node.environment.background_color = sky["background_color"]
			node.environment.ambient_light_energy = sky["ambient_energy"]
