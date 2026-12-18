shader_type spatial;
#include "res://scripts/surface_wear.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float style;
uniform vec3 tint : source_color;
#include "res://scripts/soft_tissue.gdshaderinc"
uniform int morph = 0;
uniform vec2 contraction;
void vertex(){
	if (morph==1) VERTEX = tissue_response(VERTEX,vec3(0.0,0.74,0.12),0.46,contraction);
	if (morph==2) VERTEX = tissue_response(VERTEX,vec3(0.0,0.746,0.24),0.41,contraction);
}
void fragment(){
	vec2 uv = UV*vec2(2.3,1.45)+style*0.159;
	float n = texture(grain,uv*0.47).r;
	float f = texture(grain,uv*2.4).r;
	if (morph!=0) {
		float hair = texture(grain,uv*vec2(1.4,9.0)+0.06*f).r;
		f += 0.49*(hair-0.5)*(1.0-smoothstep(1.0,6.0,length(VERTEX)));
	}
	vec3 wear = wear_mask(uv,n,f,style);
	vec3 base = COLOR.rgb*tint*(0.77+0.51*f)+tint*0.037;
	base = mix(base,vec3(0.185,0.076,0.055),wear.x*0.72);
	base = mix(base,vec3(0.47,0.31,0.21),wear.y*0.84);
	ALBEDO = mix(base,mix(vec3(0.045,0.004,0.007),vec3(0.38,0.032,0.018),f),wear.z);
	ROUGHNESS = 0.81-0.52*wear.z;
	NORMAL = worn_normal(VERTEX,NORMAL,0.001*f+0.004*wear.y-0.011*wear.z);
}
