extends RefCounted
## The player's graphics choices: a preset id (Auto, Battery saver, Low, Medium, High, Ultra) and
## the individual values, which the player can change one by one. This is only the stored data:
## what a preset sets lives in the graphics-presets part, and "auto" belongs to the fps-guard part.
##
## Saved in a small file on the device (user://graphics.cfg). Loading never trusts the file: every
## value is checked and anything unknown or out of range falls back to the default.

const PRESETS: Array[String] = ["auto", "battery", "low", "medium", "high", "ultra"]
const PRESET_LABELS := {"auto": "Auto", "battery": "Battery saver", "low": "Low", "medium": "Medium", "high": "High", "ultra": "Ultra"}
## Frame caps offered to the player; 0 means no cap.
const FPS_CHOICES: Array[int] = [30, 60, 90, 120, 0]
const SHADOW_LABELS: Array[String] = ["Off", "Low", "High"]
const AA_LABELS: Array[String] = ["Off", "FXAA", "MSAA 2x", "MSAA 4x"]
const MIN_SCALE := 0.5
## The individual values saved beside the preset id.
const VALUE_KEYS: Array[String] = ["max_fps", "render_scale", "shadows", "anti_aliasing", "show_fps"]

var preset := "auto"
var max_fps := 0
var render_scale := 1.0
var shadows := 2
var anti_aliasing := 0
var show_fps := false


## True when the frame guard decides the detail level (the "auto" preset).
func is_auto() -> bool:
	return preset == "auto"


## The first preset a device is given when it has never saved a choice: always "auto".
static func default_preset() -> String:
	return "auto"


## Changes one setting. Returns false for an unknown key or a bad value.
func change(key: String, value: Variant) -> bool:
	match key:
		"max_fps":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or int(value) not in FPS_CHOICES:
				return false
			max_fps = int(value)
		"render_scale":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
				return false
			render_scale = clampf(float(value), MIN_SCALE, 1.0)
		"shadows":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or int(value) < 0 or int(value) >= SHADOW_LABELS.size():
				return false
			shadows = int(value)
		"anti_aliasing":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or int(value) < 0 or int(value) >= AA_LABELS.size():
				return false
			anti_aliasing = int(value)
		"show_fps":
			if typeof(value) != TYPE_BOOL:
				return false
			show_fps = value
		_:
			return false
	return true


## Reads the saved choices. A missing or damaged file leaves the defaults. Returns true when a file was read.
func load_from(path: String) -> bool:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return false
	var saved: Variant = file.get_value("graphics", "preset", "auto")
	preset = saved if typeof(saved) == TYPE_STRING and saved in PRESETS else "auto"
	for key in VALUE_KEYS:
		change(key, file.get_value("graphics", key, get(key)))
	return true


## Saves the choices. False when the file could not be written.
func save_to(path: String) -> bool:
	var file := ConfigFile.new()
	file.set_value("graphics", "preset", preset)
	for key in VALUE_KEYS:
		file.set_value("graphics", key, get(key))
	return file.save(path) == OK


## The individual values as {key: value}, for putting them back later with `restore`.
func snapshot() -> Dictionary:
	var saved := {"preset": preset}
	for key in VALUE_KEYS:
		saved[key] = get(key)
	return saved


## Puts back values taken with `snapshot`.
func restore(saved: Dictionary) -> void:
	for key in VALUE_KEYS:
		if saved.has(key):
			set(key, saved[key])
	if str(saved.get("preset", "")) in PRESETS:
		preset = saved["preset"]
