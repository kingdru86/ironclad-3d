shader_type spatial;
render_mode cull_disabled;
#include "res://modules/foundry-west/anatomy.gdshaderinc"
#include "res://modules/foundry-west/fibres.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float body_length;
varying vec3 p;
void vertex() {
	p = VERTEX/body_length;
	VERTEX = breast(VERTEX,body_length,effort.x);
}
void fragment() {
	vec2 uv = vec2(p.x+p.y*0.48,p.z+p.y*0.73);
	// The outer wing grows laterally. Align the vane rows to the sweep.
	float wing = smoothstep(0.14,0.42,abs(p.x));
	uv = mix(uv,vec2(p.z-0.18*abs(p.x),abs(p.x)+0.29*p.z),wing);
	float soft = texture(grain,uv*1.21).r;
	float barbs = texture(grain,vec2(uv.x+0.51*uv.y,uv.y)*vec2(7.0,1.1)).r;
	float fine = 1.0-smoothstep(1.0,7.0,length(VERTEX));
	// Stagger rows of curved feather ends, with short barbs on either side.
	vec2 rows = vec2(uv.x*13.0,uv.y*9.0)+0.09*soft;
	// A flight feather has its own centreline, even at the folding wrist.
	float flight = 1.0-step(0.95,COLOR.a);
	float lateral = mix(fract(rows.x+floor(rows.y)*0.5)-0.5,0.55556*COLOR.a,flight);
	float arc = fract(rows.y)+0.95*lateral*lateral;
	float fringe = smoothstep(0.83,0.98,arc)*(1.0-smoothstep(0.98,1.08,arc));
	float shaft = 1.0-smoothstep(0.01,0.07,abs(lateral));
	float layer = 0.16*shaft-0.25*fringe*(1.0-flight)+0.25*(barbs-0.5);
	float feathered = 1.0-smoothstep(0.21,0.35,-p.z);
	float along = mix(uv.y,abs(p.x)*0.61+p.z*0.84,flight);
	float comb = 673.0*(along-0.061*abs(lateral))+2.3*barbs;
	layer += 0.18*sin(comb)*(1.0-smoothstep(1.0,3.1,fwidth(comb)));
	float vane = texture(grain,vec2(uv.x*2.7,along*18.0-abs(lateral)*1.10)).r;
	layer += 0.24*(vane-0.5)*smoothstep(0.1,0.43,abs(lateral));
	float splits = smoothstep(0.60,0.79,vane)*smoothstep(0.18,0.46,abs(lateral));
	layer += flight*(0.13*shaft-0.4*splits+0.23*(vane-0.5)-0.18*abs(lateral));
	float relief = fine*feathered*(0.00062*layer+0.00024*soft);
	NORMAL = fibre_normal(VERTEX,NORMAL,relief);
	ALBEDO = (COLOR.rgb+0.11*sqrt(COLOR.rgb)*wing)*(0.87+0.19*soft+fine*(0.25*(barbs-0.5)+feathered*layer));
	ROUGHNESS = clamp(0.71+0.15*soft-fine*(0.11*layer+0.105*shaft),0.52,0.96);
	SPECULAR = 0.17+0.08*shaft*fine;
	RIM = 0.09;
	RIM_TINT = 0.88;
}
