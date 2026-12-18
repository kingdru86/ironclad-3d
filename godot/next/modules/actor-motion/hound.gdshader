shader_type spatial;
#include "res://scripts/soft_tissue.gdshaderinc"
uniform vec2 contraction;
void vertex(){
	VERTEX = tissue_response(VERTEX,vec3(0.0,0.746,0.24),0.41,contraction);
}
void fragment(){
	float phase = 1380.0*UV.y+11.0*sin(UV.x*34.0)+4.0*sin(UV.y*80.0);
	float guard = sin(phase)*(1.0-smoothstep(0.9,3.1,fwidth(phase)));
	float tuft = sin(phase*0.24)*(1.0-smoothstep(4.0,12.0,fwidth(phase)));
	ALBEDO = COLOR.rgb*(1.0+0.14*guard+0.09*tuft);
	ROUGHNESS = 0.72-0.09*guard-0.04*tuft;
	RIM = 0.09;
	RIM_TINT = 0.86;
}
