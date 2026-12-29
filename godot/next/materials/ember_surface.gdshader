shader_type spatial;
render_mode cull_disabled;

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool textured = false;
uniform bool vertex_paint = false;
uniform bool linear_paint = false;
uniform vec3 glow : source_color = vec3(0.0);
uniform float rough = 0.85;
uniform float metal = 0.0;
uniform vec2 uv_scale = vec2(1.0);
uniform bool world_tile = false;
uniform sampler2D relief : hint_normal;
uniform float depth = 0.0;
uniform sampler2D orm : hint_default_white;
uniform bool packed_map = false;
varying vec2 coords;
varying vec3 dye;

void vertex() {
	coords = (world_tile ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz : UV) * uv_scale;
	dye = vertex_paint ? COLOR.rgb : vec3(1.0);
	if (vertex_paint && linear_paint && OUTPUT_IS_SRGB) {
		dye = mix(dye * 12.92, 1.055 * pow(max(dye, vec3(0.0)), vec3(1.0/2.4)) - 0.055, step(vec3(0.0031308), dye));
	} else if (vertex_paint && !linear_paint && !OUTPUT_IS_SRGB) {
		dye = mix(dye / 12.92, pow((dye + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), dye));
	}
}

void fragment() {
	ALBEDO = tint.rgb * dye;
	if (textured) {
		ALBEDO *= texture(paint, coords).rgb;
	}
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
	if (packed_map) {
		vec3 channels = texture(orm, coords).rgb;
		AO = channels.r;
		ROUGHNESS *= channels.g;
		METALLIC *= channels.b;
	}
	NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	if (depth > 0.0) {
		NORMAL_MAP = texture(relief, coords).rgb;
		NORMAL_MAP_DEPTH = depth;
	}
}
#include "res://materials/ember_light.gdshaderinc"
