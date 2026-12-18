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
	vec2 rows = vec2(uv.x*10.0,uv.y*7.0)+0.15*soft;
	// Separate the flight feathers from the smaller breast coverts.
	// Alpha stores the distance to a flight feather's own central shaft.
	float flight = 1.0-step(0.95,COLOR.a);
	float lateral = mix(abs(fract(rows.x+floor(rows.y)*0.5)-0.5),0.55556*COLOR.a,flight);
	float arc = fract(rows.y)+1.38*lateral*lateral;
	float fringe = smoothstep(0.81,0.98,arc)*(1.0-smoothstep(0.98,1.08,arc));
	float shaft = 1.0-smoothstep(0.008,0.056,lateral);
	float layer = 0.23*shaft-0.35*fringe*(1.0-flight)+0.23*(barbs-0.5);
	float feathered = 1.0-smoothstep(0.21,0.35,-p.z);
	// Curve the barb bundles toward the tip. Taper them into irregular
	// breaks at the edge instead of drawing lines straight across the web.
	float along = mix(uv.y,abs(p.x)*0.61+p.z*0.84,flight);
	float rake = along-lateral*(0.036+0.055*lateral);
	float comb = 534.0*rake+4.3*barbs;
	layer += 0.205*sin(comb)*(1.0-smoothstep(0.8,2.82,fwidth(comb)));
	float vane = texture(grain,vec2(uv.x*1.5,rake*16.0)).r;
	float edge = smoothstep(0.12,0.45,lateral);
	float splits = smoothstep(0.57,0.81,vane)*edge;
	layer += 0.32*(vane-0.5)*edge;
	layer += flight*(0.22*shaft-0.55*splits+0.24*(vane-0.5)-0.23*lateral);
	float relief = fine*feathered*(0.00081*layer+0.00019*soft);
	NORMAL = fibre_normal(VERTEX,NORMAL,relief);
	ALBEDO = (COLOR.rgb+0.17*sqrt(COLOR.rgb)*wing)*(0.87+0.19*soft+fine*(0.25*(barbs-0.5)+feathered*layer));
	ROUGHNESS = clamp(0.71+0.15*soft-fine*(0.16*layer+0.094*shaft),0.52,0.96);
	SPECULAR = 0.17+0.08*shaft*fine;
	RIM = 0.09;
	RIM_TINT = 0.88;
}
