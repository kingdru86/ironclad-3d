shader_type spatial;
#include "res://scripts/soft_tissue.gdshaderinc"
uniform vec2 contraction;
void vertex(){
	VERTEX = tissue_response(VERTEX,vec3(0.0,0.746,0.24),0.41,contraction);
}
void fragment(){
	float phase = 1780.0*UV.y+14.0*sin(UV.x*28.0)+6.0*sin(UV.y*62.0);
	float guard = sin(phase)*(1.0-smoothstep(0.9,3.1,fwidth(phase)));
	// The undercoat crosses the long guard hairs without introducing a
	// second texture. Suppress both frequencies outside their visible range.
	float under = phase*0.29+42.0*UV.x;
	float tuft = sin(under)*(1.0-smoothstep(1.0,3.1,fwidth(under)));
	// Narrow, uneven bright tips over a darker bed of short hair.
	float tips = max(0.0,guard)*max(0.0,tuft);
	vec3 coat = mix(COLOR.rgb,vec3(dot(COLOR.rgb,vec3(0.28,0.58,0.14))),0.16);
	ALBEDO = coat*(0.99+0.12*guard+0.13*tuft+0.32*tips);
	ROUGHNESS = 0.84-0.062*guard-0.05*tuft-0.065*tips;
	SPECULAR = 0.16;
	RIM = 0.09;
	RIM_TINT = 0.86;
}
