shader_type spatial;
render_mode cull_disabled;
#include "res://modules/foundry-west/fibres.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D hide_map : source_color, hint_default_white;
uniform bool imported = false;
uniform bool eye = false;
uniform vec2 shuffle = vec2(0.0);
uniform float frequency = 1.0;
varying vec3 p;
void vertex() {
	p = VERTEX*frequency;
	float foot = (1.0-smoothstep(0.12,0.86,VERTEX.y))*smoothstep(0.3,0.48,abs(VERTEX.x));
	float pair_sign = sign(VERTEX.x*VERTEX.z);
	VERTEX.x += shuffle.x*foot*pair_sign;
	VERTEX.y += max(0.0,shuffle.y*pair_sign)*foot*(pair_sign>0.0 ? 0.012 : 0.058);
}
void fragment() {
	vec2 st = vec2(p.x+p.z*0.43,p.y-p.z*0.68);
	float n = texture(grain,st*0.41).r;
	float scab = texture(grain,st*1.37+n*0.15).r;
	float fibre = texture(grain,st*vec2(2.5,8.5)+scab*0.09).r;
	vec3 base = COLOR.rgb;
	if (imported) base *= texture(hide_map,UV).rgb;
	float value = dot(base,vec3(0.28,0.57,0.15));
	vec3 hide = mix(base,vec3(value),0.65)*vec3(0.59,0.73,0.53)+vec3(0.028,0.042,0.029);
	float lesion = smoothstep(0.60,0.68,n*0.68+scab*0.32);
	float tear = abs(sin(31.0*st.x+12.0*st.y+scab*4.0));
	float seam = (1.0-smoothstep(0.05,0.23,tear))*smoothstep(0.49,0.66,n);
	vec3 raw = mix(vec3(0.085,0.009,0.012),vec3(0.54,0.063,0.03),scab);
	ALBEDO = mix(hide*(0.65+0.6*fibre),raw,max(lesion,seam));
	ROUGHNESS = 0.86-0.49*lesion;
	NORMAL = fibre_normal(VERTEX,NORMAL,(0.0018*fibre-0.006*lesion-0.003*seam)/frequency);
	if (eye || (!imported && base.r>0.95 && base.b>0.95 && base.g<0.05)) {
		ALBEDO = vec3(1.0,0.22,0.015);
		EMISSION = vec3(2.6,0.18,0.015);
	}
}
