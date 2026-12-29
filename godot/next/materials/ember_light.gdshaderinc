// Ironclad world lighting, adapted from FancifulCrow's CC0 Stylized Character Shader.
// Only directional light fills shadows. Local lights must fall to zero outside their radius.
void ember_light(vec3 normal, vec3 light_dir, vec3 eye, vec3 radiance, float attenuation,
		bool directional, vec3 pigment, float ember_roughness, inout vec3 diffuse, inout vec3 highlights) {
	float facing = dot(normal, light_dir);
	float band = smoothstep(0.27, 0.71, facing);
	vec3 energy = radiance / PI;
	if (directional) {
		band *= attenuation;
	} else {
		energy *= attenuation;
	}
	vec3 shade = OUTPUT_IS_SRGB ? vec3(0.245, 0.27, 0.39) : vec3(0.049, 0.059, 0.126);
	diffuse += energy * mix(shade, vec3(1.0), band) * mix(0.78, 1.0, max(facing, 0.0));
#ifndef EMBER_MATTE
	float rim = 1.0 - smoothstep(0.10, 0.28, dot(normal, eye));
	float spec = max(dot(normal, normalize(eye + light_dir)), 0.0);
	float glint = smoothstep(0.07, 0.33, pow(spec, 32.0));
	highlights += energy * band * (
		0.055 * rim * mix(pigment, vec3(1.0), 0.33) +
		mix(0.18, 0.012, smoothstep(0.2, 0.8, ember_roughness)) * glint * mix(pigment, vec3(1.0), 0.30));
#endif
}

#ifndef EMBER_WATER
void light() {
	ember_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, LIGHT_IS_DIRECTIONAL,
			ALBEDO, ROUGHNESS, DIFFUSE_LIGHT, SPECULAR_LIGHT);
}
#endif
