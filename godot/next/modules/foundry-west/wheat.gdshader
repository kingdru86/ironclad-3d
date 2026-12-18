shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
uniform sampler2D heads : repeat_enable, filter_linear_mipmap;
varying float ripeness;
void vertex() {
	float height = 1.0 - UV.y;
	float phase = dot(VERTEX.xz,vec2(0.17,0.095)) - TIME * 1.8;
	ripeness = 0.85 + 0.15 * sin(VERTEX.z + VERTEX.x * 0.62);
	VERTEX.x += height * height * 0.09 * (sin(phase) + 0.35 * sin(2.1 * phase + TIME));
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	float seed = texture(heads, UV).r;
	float strand = sin(182.0 * UV.x + UV.y * 6.0) * 0.065;
	// Keep gaps between stems when mipmaps soften the near-ground mask.
	float root = smoothstep(0.53, 0.90, UV.y);
	float stalk = abs(fract(UV.x * 88.0 + 0.24 * sin(UV.x * 143.0 + UV.y * 9.0)) - 0.5);
	ALPHA = seed * (1.0 - root * smoothstep(0.13, 0.39, stalk));
	ALPHA_SCISSOR_THRESHOLD = 0.15;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 stem = mix(vec3(0.105,0.079,0.028), vec3(0.36,0.26,0.071), 1.0 - UV.y);
	ALBEDO = mix(stem,vec3(0.56,0.40,0.144), smoothstep(0.55,0.85,seed)) * (ripeness + strand);
	ROUGHNESS = 0.89;
}
