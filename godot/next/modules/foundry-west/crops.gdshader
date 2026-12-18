shader_type spatial;
render_mode cull_disabled, specular_disabled, world_vertex_coords;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying float corn;
varying float species;
varying float height;
varying vec3 pos;
void vertex() {
	species = INSTANCE_CUSTOM.g;
	corn = float(abs(species - 1.0) < 0.5);
	float scale_y = mix(0.78,2.04,corn);
	if (species > 1.5) {
		scale_y = species < 2.5 ? 1.28 : (species < 3.5 ? 1.12 : 0.56);
	}
	pos = VERTEX;
	height = clamp(VERTEX.y / scale_y,0.0,1.0);
	float phase = dot(pos.xz,vec2(0.17,0.095)) - TIME * 1.8;
	VERTEX.xz += vec2(1.0,0.36) * sin(phase) * height * height * mix(0.037,0.113,corn);
}
void fragment() {
	vec3 face = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0,1.0,0.0);
	NORMAL = normalize(mix(up,face * sign(dot(up,face)),0.42));
	float speck = texture(grain,pos.xy + pos.zy*0.81).r;
	float rib = 1.0-smoothstep(0.0,0.095,abs(UV.x-0.5));
	vec3 leaf = mix(vec3(0.068,0.192,0.035),vec3(0.174,0.249,0.041),corn);
	if (species > 1.5) {
		leaf = species < 2.5 ? vec3(0.055,0.21,0.042) : (species < 3.5 ? vec3(0.15,0.235,0.055) : vec3(0.095,0.26,0.051));
	}
	ALBEDO = leaf * (0.34 + height*0.68 + speck*0.33 + rib*0.2);
	if (UV.y > 1.5) {
		ALBEDO = mix(vec3(0.31,0.29,0.073),vec3(0.59,0.36,0.075),corn) * (0.78+speck*0.36);
	}
	ROUGHNESS = 0.81;
	if (UV.y > 2.5) {
		NORMAL = face;
		if (UV.y < 3.5) {
			ALBEDO = vec3(0.88,0.042,0.012);
			ROUGHNESS = 0.43;
		} else if (UV.y < 4.5) {
			ALBEDO = vec3(0.98,0.94,0.83);
		} else {
			ALBEDO = vec3(0.68,0.41,0.92);
		}
		ALBEDO *= 0.86 + speck*0.24;
	}
}
