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
	NORMAL_MAP = vec3(clamp(nap.xy+0.32*(fine.xy-0.5)*near_weight,vec2(0.0),vec2(1.0)),nap.z);
	// Preserve the black points, white socks and muzzle. The bay pigment
	// needs warm brown midtones even under a saturated sunset.
	vec3 hide = COLOR.rgb*texture(coat,UV).rgb;
	float bay = smoothstep(0.015,0.26,hide.r-hide.g);
	vec3 chestnut = vec3(hide.r*0.68,hide.g+hide.r*0.18,hide.b+hide.r*0.066);
	float hairs = dot(fine.xy-0.5,vec2(0.95,0.72))*near_weight;
	ALBEDO = mix(hide,chestnut,bay)*(1.0+hairs);
	NORMAL_MAP_DEPTH = 0.54;
	AO = packed_maps.r;
	ROUGHNESS = clamp(packed_maps.g+0.15*(fine.x-0.5)*near_weight,0.52,0.98);
	METALLIC = packed_maps.b;
	SPECULAR = mix(0.17,0.43,packed_maps.b);
	RIM = 0.05;
	RIM_TINT = 0.9;
}
