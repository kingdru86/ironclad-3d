shader_type spatial;
render_mode cull_disabled;
#include "res://modules/foundry-west/anatomy.gdshaderinc"
#include "res://scripts/surface_wear.gdshaderinc"
uniform float style;
uniform vec3 tint : source_color;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D hide_map : source_color, hint_default_white;
uniform bool imported = false;
uniform bool eye = false;
uniform vec2 shuffle = vec2(0.0);
uniform float frequency = 1.0;
varying vec3 p;
void vertex() {
	p = VERTEX*frequency;
	if (imported) VERTEX = equine(VERTEX,effort);
	else if (chest_height>0.0) VERTEX = trunk(VERTEX,chest_height,effort);
	else if (chest_height<0.0) VERTEX = breast(VERTEX,1.0/frequency,effort.x);
	float foot = (1.0-smoothstep(0.12,0.86,VERTEX.y))*smoothstep(0.3,0.48,abs(VERTEX.x));
	float pair_sign = sign(VERTEX.x*VERTEX.z);
	VERTEX.x += shuffle.x*foot*pair_sign;
	VERTEX.y += max(0.0,shuffle.y*pair_sign)*foot*(pair_sign>0.0 ? 0.012 : 0.058);
}
void fragment() {
	vec2 st = vec2(p.x+p.z*0.43,p.y-p.z*0.68)+style*0.159;
	if (imported) st = UV*vec2(3.0,1.7)+style*0.159;
	float n = texture(grain,st*0.41).r;
	float scab = texture(grain,st*1.37+n*0.15).r;
	float bristle = texture(grain,st*vec2(0.82,19.0)+n*0.035).r;
	float fibre = texture(grain,st*vec2(0.52,6.5)+scab*0.012).r;
	fibre += (bristle-0.5)*0.76*(1.0-smoothstep(1.0,7.0,length(VERTEX)));
	vec3 base = COLOR.rgb;
	if (imported) base *= texture(hide_map,UV).rgb;
	float value = dot(base,vec3(0.28,0.57,0.15));
	vec3 hide = mix(base,vec3(value),0.65)*vec3(0.53,0.57,0.46)+vec3(0.028,0.042,0.029);
	vec3 wear = wear_mask(st,n,scab,style);
	vec3 skin = mix(hide*(0.65+0.6*fibre)*tint*1.8,vec3(0.22,0.107,0.064),wear.x*0.82);
	skin = mix(skin,vec3(0.52,0.35,0.24),wear.y*0.88);
	vec3 raw = mix(vec3(0.052,0.004,0.008),vec3(0.41,0.042,0.026),scab);
	ALBEDO = mix(skin,raw,wear.z);
	// Dry hair and crust stay matte around the exposed tissue.
	ROUGHNESS = mix(0.92-0.11*fibre,0.46+0.12*scab,wear.z);
	SPECULAR = mix(0.14,0.36,wear.z);
	NORMAL = worn_normal(VERTEX,NORMAL,(0.00094*fibre+0.004*wear.y-0.011*wear.z)/frequency);
	if (eye || (!imported && base.r>0.95 && base.b>0.95 && base.g<0.05)) {
		ALBEDO = vec3(.31,.29,.218);
		ROUGHNESS = .31;
		SPECULAR = .26;
	}
}
