// Ironclad adaptation of FancifulCrow's Stylized Character Shader (CC0).
shader_type spatial;
render_mode cull_disabled;

// The wardrobe combines geometry into one draw. UV2.x marks hair before dye swaps.
varying float hair;

void vertex() {
	hair = UV2.x;
}

void fragment() {
	// Wardrobe and cape colors are already sRGB in Compatibility.
	vec3 tint = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		tint = mix(tint / 12.92, pow((tint + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), tint));
	}
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.095, 0.325, facing);
	vec3 energy = LIGHT_COLOR / PI;
	vec3 shade = OUTPUT_IS_SRGB ? vec3(0.69, 0.63, 0.76) : vec3(0.434, 0.355, 0.538);
	// Sun shadows retain a painted fill. Lamps must fade completely outside their range.
	if (LIGHT_IS_DIRECTIONAL) {
		lit *= ATTENUATION;
	} else {
		energy *= ATTENUATION;
	}
	DIFFUSE_LIGHT += energy * mix(shade, vec3(1.0), lit) * mix(0.78, 1.0, max(facing, 0.0));
	float rim = 1.0 - smoothstep(0.135, 0.345, dot(NORMAL, VIEW));
	float highlight = max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0);
	float spec = smoothstep(0.07, 0.33, pow(highlight, 32.0));
	SPECULAR_LIGHT += lit * energy * (
		rim * mix(0.09, 0.22, hair) * mix(ALBEDO, vec3(1.0), 0.33) +
		spec * mix(0.012, 0.15, hair) * mix(ALBEDO, vec3(1.0), 0.30));
}
