extends RefCounted
## What each fixed preset sets, and how the individual values reach the running game.
## "auto" has no row here: it belongs to the fps-guard part.

const GraphicsSettings = preload("res://modules/performance-guard/graphics_settings.gd")

const TABLE := {
	"battery": {"max_fps": 30, "render_scale": 0.7, "shadows": 0, "anti_aliasing": 0},
	"low": {"max_fps": 60, "render_scale": 0.75, "shadows": 0, "anti_aliasing": 0},
	"medium": {"max_fps": 60, "render_scale": 0.9, "shadows": 1, "anti_aliasing": 1},
	"high": {"max_fps": 90, "render_scale": 1.0, "shadows": 2, "anti_aliasing": 2},
	"ultra": {"max_fps": 0, "render_scale": 1.0, "shadows": 2, "anti_aliasing": 3},
}


## Copies a preset's values into `settings`. Ids without a row (such as "auto") change nothing.
static func fill(settings, id: String) -> void:
	if not TABLE.has(id):
		return
	for key in TABLE[id]:
		settings.set(key, TABLE[id][key])


## True when the individual values are exactly those of the chosen preset.
static func matches(settings) -> bool:
	if not TABLE.has(settings.preset):
		return true
	for key in TABLE[settings.preset]:
		if not is_equal_approx(float(settings.get(key)), float(TABLE[settings.preset][key])):
			return false
	return true


## Applies the values to the running game: frame cap, 3D resolution, anti-aliasing and the sun's
## shadows (lights in the group "graphics_sun"). Does nothing under "auto".
static func apply(settings, viewport: Viewport, tree: SceneTree) -> void:
	if settings.is_auto() or viewport == null:
		return
	Engine.max_fps = settings.max_fps
	viewport.scaling_3d_scale = settings.render_scale
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][settings.anti_aliasing]
	# FXAA exists only in the Forward+ and Mobile renderers; the Compatibility renderer ignores it.
	var has_fxaa := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if settings.anti_aliasing == 1 and has_fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	if tree == null:
		return
	for light in tree.get_nodes_in_group("graphics_sun"):
		if light is DirectionalLight3D:
			light.shadow_enabled = settings.shadows > 0
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if settings.shadows == 1 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
