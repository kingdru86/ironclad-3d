shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tile : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tile : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tile : repeat_enable, filter_linear_mipmap;
uniform sampler2D variation : repeat_enable, filter_linear_mipmap;
varying vec2 metres;
void vertex() {
	metres = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 uv = metres * 0.5;
	float patch_value = texture(variation, metres * 0.012).r;
	ALBEDO = texture(albedo_tile, uv).rgb * mix(0.36, 0.58, patch_value);
	ROUGHNESS = texture(roughness_tile, uv).r;
	// Project world +X and -Z into view space for the OpenGL +Y detail normal.
	vec2 slope = texture(normal_tile, uv).rg * 2.0 - 1.0;
	vec3 detail = mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, -slope.y);
	NORMAL = normalize(NORMAL + 0.72 * (detail - NORMAL * dot(detail, NORMAL)));
}
