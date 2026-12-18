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
	// Only the first atlas quadrant contains combed hair. Mirror inside
	// its padded bounds instead of repeating the other surface patches.
	vec2 strand_uv = fract(UV*vec2(3.0,1.8))-0.5;
	vec2 fine = texture(fibres,0.02+0.92*abs(strand_uv)).xy-0.5;
	fine *= sign(strand_uv);
	float near_weight = 1.0-smoothstep(1.0,7.0,length(VERTEX));
	NORMAL_MAP = vec3(clamp(nap.xy+0.87*fine*near_weight,vec2(0.0),vec2(1.0)),nap.z);
	// Preserve the black points, white socks and muzzle. The bay pigment
	// needs warm brown midtones even under a saturated sunset.
	vec3 hide = COLOR.rgb*texture(coat,UV).rgb;
	float bay = smoothstep(0.015,0.26,hide.r-hide.g);
	vec3 chestnut = vec3(hide.r*0.68,hide.g+hide.r*0.18,hide.b+hide.r*0.066);
	float hairs = clamp(dot(fine,vec2(2.2,1.4)),-0.34,0.34)*near_weight;
	ALBEDO = mix(hide,chestnut,bay)*(1.0+hairs);
	NORMAL_MAP_DEPTH = 0.76;
	AO = packed_maps.r;
	ROUGHNESS = clamp(packed_maps.g+0.25*fine.x*near_weight,0.52,0.98);
	METALLIC = packed_maps.b;
	SPECULAR = mix(0.17,0.43,packed_maps.b);
	RIM = 0.05;
	RIM_TINT = 0.9;
}
