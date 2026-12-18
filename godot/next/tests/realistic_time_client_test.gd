extends SceneTree
## The day and night sky: the look at each time of day, how the module reads the server's answer
## (and refuses bad ones), keeps time between answers, and puts the world back when turned off.

const SkyModel = preload("res://modules/realistic-time/sky_model.gd")
const Provider = preload("res://modules/realistic-time/provider.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	call_deferred("verify")


func verify() -> void:
	var noon := SkyModel.sky_at(12.0, 6.0, 18.0)
	var midnight := SkyModel.sky_at(0.0, 6.0, 18.0)
	var sunrise := SkyModel.sky_at(6.0, 6.0, 18.0)
	check(is_equal_approx(noon["light"], 1.0) and is_equal_approx(noon["light_energy"], SkyModel.DAY_ENERGY), "noon is full light")
	check(midnight["light"] == 0.0 and is_equal_approx(midnight["light_energy"], SkyModel.NIGHT_ENERGY), "midnight is dark but not black")
	check(is_equal_approx(sunrise["light"], 0.5), "sunrise is halfway between night and day")
	check(noon["sun_pitch"] < sunrise["sun_pitch"] and noon["sun_pitch"] < -60.0, "the sun is highest at noon")
	check(SkyModel.sky_at(9.0, 6.0, 18.0)["sun_yaw"] < SkyModel.sky_at(15.0, 6.0, 18.0)["sun_yaw"], "the sun moves from east to west")
	var last := -1.0
	var smooth := true
	for step in 49:
		var value: float = SkyModel.sky_at(step * 0.5, 6.0, 18.0)["light"]
		if last >= 0.0 and absf(value - last) > 0.35:
			smooth = false
		last = value
	check(smooth, "the light never jumps")
	var warm: Color = SkyModel.sky_at(6.0, 6.0, 18.0)["background_color"]
	check(warm.r > warm.b, "sunrise is warm")
	check(SkyModel.sky_at(23.9, 6.0, 18.0)["light"] == 0.0 and SkyModel.sky_at(0.0, 6.0, 18.0)["light"] == 0.0, "the day wraps cleanly past midnight")

	var provider = Provider.new()
	check(not provider.synced, "nothing is synced before the server answers")
	for bad in [{"path": "/v1/world/clock", "ok": true, "hour": "noon", "cycle_seconds": 30000, "sunrise": 6, "sunset": 18},
			{"path": "/v1/world/clock", "ok": true, "hour": 30, "cycle_seconds": 30000, "sunrise": 6, "sunset": 18},
			{"path": "/v1/world/clock", "ok": true, "hour": 5, "cycle_seconds": 1, "sunrise": 6, "sunset": 18},
			{"path": "/v1/world/clock", "ok": true, "hour": 5, "cycle_seconds": 30000, "sunrise": 18, "sunset": 6},
			{"path": "/v1/world/clock", "ok": false},
			{"path": "/v1/other", "ok": true, "hour": 5, "cycle_seconds": 30000, "sunrise": 6, "sunset": 18}]:
		provider.app_reply(bad, null)
	check(not provider.synced, "bad or unrelated answers are ignored")
	provider.app_reply({"path": "/v1/world/clock", "ok": true, "hour": 11.5, "cycle_seconds": 30000.0, "sunrise": 6.0, "sunset": 18.0}, null)
	check(provider.synced and absf(provider.current_hour() - 11.5) < 0.05, "a good answer sets the time")
	provider._synced_at_msec -= 1250 * 1000
	check(absf(provider.current_hour() - 12.5) < 0.05, "time moves on between answers at the server's pace (1,250 s is one in-game hour)")
	provider._hour_at_sync = 23.5
	provider._synced_at_msec = Time.get_ticks_msec() - 1250 * 1000
	check(absf(provider.current_hour() - 0.5) < 0.05, "the hour wraps past midnight")

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	sun.add_to_group("graphics_sun")
	root.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_color = Color("#8db7c7")
	world.environment.ambient_light_energy = 0.7
	world.add_to_group("sky_environment")
	root.add_child(world)
	provider._hour_at_sync = 0.0
	provider._synced_at_msec = Time.get_ticks_msec()
	provider.apply(self)
	check(sun.light_energy < 0.2 and world.environment.ambient_light_energy < 0.25, "at midnight the world is dark")
	provider._hour_at_sync = 12.0
	provider.apply(self)
	check(sun.light_energy > 1.0, "at noon the sun is bright")
	provider.module_disable(null)
	check(is_equal_approx(sun.light_energy, 1.1) and sun.rotation_degrees.is_equal_approx(Vector3(-50, -30, 0)), "turning the module off restores the sun")
	check(world.environment.background_color == Color("#8db7c7") and is_equal_approx(world.environment.ambient_light_energy, 0.7), "and the environment")
	print("Sky: %d failures" % failures)
	quit(1 if failures > 0 else 0)
