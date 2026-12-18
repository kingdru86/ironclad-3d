shader_type spatial;
#include "res://modules/foundry-west/fibres.gdshaderinc"
render_mode cull_disabled, world_vertex_coords;
#include "res://modules/foundry-west/growth.gdshaderinc"
uniform sampler2D heads : repeat_enable, filter_linear_mipmap;
varying float ripeness;
void vertex() {
	vec4 form = plant_form(INSTANCE_CUSTOM.a, UV2);
	tint_shift = form.w*0.05;
	vec3 origin = MODEL_MATRIX[3].xyz;
	VERTEX.x += form.z*(VERTEX.y-origin.y);
	VERTEX.y = origin.y + (VERTEX.y-origin.y)*form.y;
	UV.x = UV.x/form.x + form.w;
	stage = grow(VERTEX, MODEL_MATRIX[3].xyz, INSTANCE_CUSTOM.b, growth_phase);
	float height = 1.0 - UV.y;
	float phase = dot(VERTEX.xz,vec2(0.17,0.095)) - TIME * 1.8;
	ripeness = 0.85 + 0.15 * sin(VERTEX.z + VERTEX.x * 0.62);
	VERTEX.x += (0.16 + stage*0.28) * height * height * 0.09 * (sin(phase) + 0.35 * sin(2.1 * phase + TIME));
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec2 sample_uv = UV;
	if (stage < 2.0) sample_uv.y = mix(0.38, 1.0, UV.y);
	float seed = texture(heads, sample_uv).r;
	float fibre_phase = 182.0*UV.x+UV.y*6.0;
	float resolved = 1.0-smoothstep(0.9,3.1,fwidth(fibre_phase));
	float strand = sin(fibre_phase)*0.065*resolved;
	// Keep gaps between stems when mipmaps soften the near-ground mask.
	float root = smoothstep(0.53, 0.90, UV.y);
	float stalk = abs(fract(UV.x * 88.0 + 0.24 * sin(UV.x * 143.0 + UV.y * 9.0)) - 0.5);
	ALPHA = seed * (1.0 - root * smoothstep(0.13, 0.39, stalk));
	if (stage < 2.0) {
		float tip = 0.11 + 0.16 * sin(floor(UV.x*44.0)*4.75);
		float blade = abs(fract(UV.x*44.0+0.16*sin(UV.y*4.0+UV.x*81.0))-0.5);
		ALPHA = smoothstep(tip,tip+0.15,UV.y) * (1.0-smoothstep(0.04,0.14+0.22*UV.y,blade));
	}
	ALPHA_SCISSOR_THRESHOLD = 0.15;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 stem = mix(vec3(0.105,0.079,0.028), vec3(0.36,0.26,0.071), 1.0 - UV.y);
	ALBEDO = mix(stem,vec3(0.56,0.40,0.144), smoothstep(0.55,0.85,seed)) * (ripeness + strand);
	if (stage < 3.0) {
		vec3 green = mix(vec3(0.045,0.12,0.015),vec3(0.24,0.39,0.06),1.0-UV.y);
		ALBEDO = mix(green*(ripeness+strand), ALBEDO, stage == 2.0 ? 0.48 : 0.0);
	}
	float awn = sin(UV.x*540.0+UV.y*37.0)*0.06*(1.0-UV.y)*resolved*resolved;
	ALBEDO *= vec3(1.0+tint_shift,1.0+tint_shift*0.55,1.0-tint_shift) * (1.0+awn);
	float husk = (UV.y+abs(stalk)*0.05)*28.0;
	float kernel = sin(husk*6.283185)*(1.0-smoothstep(0.12,0.45,fwidth(husk)));
	ALBEDO *= 1.0+0.23*kernel*(1.0-root)*smoothstep(0.35,0.82,seed);
	NORMAL = fibre_normal(VERTEX,NORMAL,0.00136*seed+0.00057*kernel*(1.0-root));
	SPECULAR = 0.19;
	BACKLIGHT = 0.16*ALBEDO;
	ROUGHNESS = 0.91-0.09*seed-0.035*kernel;
}
