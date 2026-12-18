shader_type spatial;
render_mode cull_disabled;
#include "res://modules/foundry-west/anatomy.gdshaderinc"
uniform sampler2D coat : source_color, filter_linear_mipmap;
uniform sampler2D fibres : hint_normal, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap;
void vertex() {
	VERTEX = equine(VERTEX,effort);
}
void fragment() {
	vec3 packed_maps = texture(orm,UV).rgb;
	vec3 nap = texture(fibres,UV).rgb;
	vec3 fine = texture(fibres,UV*3.0).rgb;
	float near_weight = 1.0-smoothstep(1.0,7.0,length(VERTEX));
	NORMAL_MAP = vec3(clamp(nap.xy+0.21*(fine.xy-0.5)*near_weight,vec2(0.0),vec2(1.0)),nap.z);
	ALBEDO = COLOR.rgb*texture(coat,UV).rgb;
	NORMAL_MAP_DEPTH = 0.45;
	AO = packed_maps.r;
	ROUGHNESS = clamp(packed_maps.g+0.08*(fine.x-0.5)*near_weight,0.18,1.0);
	METALLIC = packed_maps.b;
	RIM = 0.08;
	RIM_TINT = 0.9;
}
