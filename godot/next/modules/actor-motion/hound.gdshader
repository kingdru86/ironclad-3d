shader_type spatial;
#include "res://scripts/soft_tissue.gdshaderinc"
uniform vec2 contraction;
void vertex(){
	VERTEX = tissue_response(VERTEX,vec3(0.0,0.746,0.24),0.41,contraction);
}
void fragment(){
	float phase = 1380.0*UV.y+11.0*sin(UV.x*34.0)+4.0*sin(UV.y*80.0);
	float guard = sin(phase)*(1.0-smoothstep(0.9,3.1,fwidth(phase)));
	// The undercoat crosses the long guard hairs without introducing a
	// second texture. Suppress both frequencies outside their visible range.
	float under = phase*0.24+32.0*UV.x;
	float tuft = sin(under)*(1.0-smoothstep(1.0,3.1,fwidth(under)));
	ALBEDO = COLOR.rgb*(1.0+0.14*guard+0.09*tuft);
	ROUGHNESS = 0.84-0.085*guard-0.05*tuft;
	SPECULAR = 0.16;
	RIM = 0.09;
	RIM_TINT = 0.86;
}
