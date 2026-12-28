extends RefCounted
## The player's graphics choices: a preset (Auto, Battery saver, Low, Medium, High, Ultra) and
## the individual settings it sets, which the player can then change one by one.
##
## Saved in a small file on the device (user://graphics.cfg). Loading never trusts the file: every
## value is checked and anything unknown or out of range falls back to the default.
## "Auto" hands control to the performance guard, which adjusts detail while playing.

const PRESETS := ["auto", "battery", "low", "medium", "high", "ultra"]
const PRESET_LABELS := {"auto": "Auto", "battery": "Battery saver", "low": "Low", "medium": "Medium", "high": "High", "ultra": "Ultra"}
## Frame caps offered to the player; 0 means no cap.
const FPS_CHOICES := [30, 60, 90, 120, 0]
const SHADOW_LABELS := ["Off", "Low", "High"]
const AA_LABELS := ["Off", "FXAA", "MSAA 2x", "MSAA 4x"]
## How much of the world is drawn: grass, wildlife, birds and how far away detail is shown.
const DETAIL_LABELS := ["Very low", "Low", "Medium", "High"]
## The full world, used when nothing has chosen otherwise.
const DETAIL_FULL := 3
const MIN_SCALE := 0.5

## What each fixed preset sets. "auto" is handled by the guard and has no table row.
const TABLE := {
	"battery": {"max_fps": 30, "render_scale": 0.7, "shadows": 0, "anti_aliasing": 0, "world_detail": 0},
	"low": {"max_fps": 60, "render_scale": 0.75, "shadows": 0, "anti_aliasing": 0, "world_detail": 1},
	"medium": {"max_fps": 60, "render_scale": 0.9, "shadows": 1, "anti_aliasing": 1, "world_detail": 2},
	"high": {"max_fps": 90, "render_scale": 1.0, "shadows": 2, "anti_aliasing": 2, "world_detail": 3},
	"ultra": {"max_fps": 0, "render_scale": 1.0, "shadows": 2, "anti_aliasing": 3, "world_detail": 3},
}

## The settings kept in the file besides the preset.
const SAVED := ["max_fps", "render_scale", "shadows", "anti_aliasing", "world_detail", "show_fps"]

var preset := "auto"
var max_fps := 0
var render_scale := 1.0
var shadows := 2
var anti_aliasing := 0
var show_fps := false
var world_detail := DETAIL_FULL


## True when the guard decides the detail level (the "auto" preset).
func is_auto() -> bool:
	return preset == "auto"


## Chooses a preset and copies its values into the individual settings. Unknown presets are refused.
func choose_preset(id: String) -> bool:
	if id not in PRESETS:
		return false
	preset = id
	if TABLE.has(id):
		for key in TABLE[id]:
			set(key, TABLE[id][key])
	return true


## The first preset a device is given when it has never saved a choice: always "auto".
static func default_preset() -> String:
	return "auto"


## Changes one setting. The preset is then no longer exact, so it is shown as custom by
## the page (`matches_preset()` is false). Returns false for an unknown key or a bad value.
func change(key: String, value) -> bool:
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
		"world_detail":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or int(value) < 0 or int(value) >= DETAIL_LABELS.size():
				return false
			world_detail = int(value)
		"show_fps":
			if typeof(value) != TYPE_BOOL:
				return false
			show_fps = value
		_:
			return false
	return true


## True when the individual settings are exactly those of the chosen preset.
func matches_preset() -> bool:
	if not TABLE.has(preset):
		return true
	for key in TABLE[preset]:
		if not is_equal_approx(float(get(key)), float(TABLE[preset][key])):
			return false
	return true


## Reads the saved choices. A missing or damaged file leaves the defaults. Returns true when a file was read.
func load_from(path: String) -> bool:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return false
	var saved = file.get_value("graphics", "preset", "auto")
	preset = saved if typeof(saved) == TYPE_STRING and saved in PRESETS else "auto"
	for key in SAVED:
		change(key, file.get_value("graphics", key, get(key)))
	return true


## Saves the choices. False when the file could not be written.
func save_to(path: String) -> bool:
	var file := ConfigFile.new()
	file.set_value("graphics", "preset", preset)
	for key in SAVED:
		file.set_value("graphics", key, get(key))
	return file.save(path) == OK


## Applies the choices to the running game: frame cap, 3D resolution, anti-aliasing and the
## sun's shadows (lights in the group "graphics_sun"). Does nothing for "auto", whose values
## belong to the guard.
func apply(viewport: Viewport, tree: SceneTree) -> void:
	if is_auto() or viewport == null:
		return
	Engine.max_fps = max_fps
	viewport.scaling_3d_scale = render_scale
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][anti_aliasing]
	# FXAA exists only in the Forward+ and Mobile renderers; the Compatibility renderer ignores it.
	var has_fxaa := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if anti_aliasing == 1 and has_fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	if tree == null:
		return
	for light in tree.get_nodes_in_group("graphics_sun"):
		if light is DirectionalLight3D:
			light.shadow_enabled = shadows > 0
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if shadows == 1 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
