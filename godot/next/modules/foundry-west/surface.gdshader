shader_type spatial;
render_mode specular_disabled, cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 world;
varying vec3 axis;
varying flat float surface;
varying float tip;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = abs(MODEL_NORMAL_MATRIX * NORMAL);
	surface = INSTANCE_CUSTOM.r;
	tip = 0.0;
	// The same travelling gust hits grass, leaves and grain at different strengths.
	if (surface >= 4.5 && surface < 7.5) {
		float phase = dot(world.xz, vec2(0.17, 0.095)) - TIME * 1.8;
		float gust = sin(phase) + 0.35 * sin(phase * 2.1 + TIME);
		tip = clamp(VERTEX.y + 0.5, 0.0, 1.0);
		float bend = 0.09 * tip * tip;
		if (surface < 5.5) {
			bend = 0.045 + 0.13 * tip;
		}
		vec3 displacement = vec3(1.0, 0.0, 0.42) * gust * bend;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(displacement, 0.0)).xyz;
	}
}

void fragment() {
	vec2 uv = axis.y > max(axis.x, axis.z) ? world.xz : vec2(axis.x > axis.z ? world.z : world.x, world.y);
	float n = texture(grain, uv * 0.18).r;
	float fleck = texture(grain, uv * 1.63).r;
	float broad = texture(grain, uv * 0.014).r;
	vec3 base = COLOR.rgb;
	if (surface < 0.5) {
		// Limewash and stone.
		base *= 0.63 + 0.17 * n + 0.13 * fleck;
	} else if (surface < 1.5 || (surface > 7.5 && surface < 8.5)) {
		vec2 tile = uv * (surface > 7.5 ? vec2(2.5, 3.7) : vec2(1.25, 2.0));
		tile.x += mod(floor(tile.y), 2.0) * 0.5;
		float shade = texture(grain, floor(tile) * 0.115).r;
		vec2 edge = abs(fract(tile + 0.03 * (n - 0.5)) - 0.5);
		float seam = smoothstep(0.45, 0.5, max(edge.x, edge.y));
		base *= mix(0.52 + shade * 0.35 - seam * 0.31, 0.7, smoothstep(10.0, 38.0, length(VERTEX))) + 0.2 * fleck;
	} else if (surface < 2.5) {
		// Meadow with patches of dry grass.
		base = mix(vec3(0.045, 0.108, 0.026), vec3(0.41, 0.42, 0.09), broad * 0.62 + n * 0.38);
		base *= 0.51 + fleck * 0.55;
	} else if (surface < 3.5) {
		base *= 0.53 + 0.35 * texture(grain, uv * vec2(1.7, 0.09)).r + 0.28 * fleck;
	} else if (surface < 4.5) {
		base *= 0.46 + 0.26 * n + 0.21 * fleck;
	} else {
		base *= (0.52 + 0.8 * tip) * (0.5 + n * 0.6 + fleck * 0.24);
	}
	ALBEDO = base;
	ROUGHNESS = 0.95;
}
