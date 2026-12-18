shader_type spatial;
render_mode cull_disabled;
#include "res://modules/foundry-west/anatomy.gdshaderinc"
#include "res://modules/foundry-west/fibres.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool torso = false;
uniform bool dark_legs = false;
uniform int pattern = 0;
uniform float mark_offset = 0.0;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
	if (chest_height>0.0) VERTEX = trunk(VERTEX,chest_height,effort);
}
void fragment() {
	// Object space keeps the grain on the moving neck. X runs along the back.
	// Fold around the spine. A shallow transverse projection keeps hairs
	// running along the flanks instead of turning into pores on curved parts.
	vec2 uv = vec2(local_pos.x+local_pos.z*0.16,local_pos.y+abs(local_pos.z)*0.34);
	// Half alpha tags leg geometry. Rotate the groom with the joint.
	vec2 groom = COLOR.a<0.75 ? vec2(uv.y,-uv.x+0.18*uv.y) : uv;
	float mottle = texture(grain,uv*0.30+mark_offset).r;
	float detail = 1.0-smoothstep(2.0,12.0,length(VERTEX));
	float curl = texture(grain,uv*1.20+0.035*mottle).r;
	float shoulder = exp(-10.0*(local_pos.x-0.48)*(local_pos.x-0.48));
	float lay = torso ? 0.085*shoulder*(1.0-smoothstep(0.55,1.35,local_pos.y)) : 0.0;
	vec2 flow = vec2(groom.x,groom.y+0.038*sin(groom.x*3.1)+0.014*mottle+0.004*curl-lay);
	// Long locks, shorter undercoat and very fine banded tips. Only the
	// low frequencies bend the fibres, so the ridges stay combed together.
	float tufts = texture(grain,flow*vec2(0.39,3.6)).r;
	float hair = texture(grain,flow*vec2(1.28,13.7)+vec2(0.0,0.009*tufts)).r;
	float root = texture(grain,flow*vec2(1.33,24.0)+vec2(mark_offset,0.012*mottle)).r;
	float strand = 1450.0*flow.y+8.0*tufts+3.6*curl;
	float resolved = 1.0-smoothstep(1.1,3.1,fwidth(strand));
	float under = 625.0*flow.y+30.0*flow.x+7.0*tufts;
	float visible = 1.0-smoothstep(1.1,3.1,fwidth(under));
	float guard = smoothstep(0.54,0.78,root)*detail;
	float tips = smoothstep(0.48,0.77,hair+0.16*(curl-0.5));
	float filaments = 0.18*sin(strand)*resolved*curl+0.115*sin(under)*visible*mottle;
	float nap = 0.32*(tufts-0.5)+0.42*(hair-0.5)+0.18*(curl-0.5)+filaments+0.31*guard-0.069;
	vec3 tone = COLOR.rgb*mix(vec3(0.96,0.94,0.93),vec3(1.16,1.15,1.13),tips*detail);
	float height = 0.00052*nap+0.00017*guard*resolved;
	float sheen = 0.058;
	if (torso) {
		// Dark saddle over lighter flanks, broken by the local coat grain.
		float back = smoothstep(0.56,1.08,local_pos.y+0.10*(tufts-0.5));
		tone *= mix(vec3(1.36,1.32,1.28),vec3(0.74,0.78,0.82),back);
		if (dark_legs) tone *= 0.23+0.77*smoothstep(0.35,0.84,local_pos.y+0.14*(curl-0.5));
	}
	if (pattern==8) {
		float mantle = smoothstep(0.75,0.91,local_pos.y+0.08*(curl-0.5)-0.20*local_pos.x*local_pos.x);
		tone *= 1.0-0.80*mantle;
	} else if (pattern==9) {
		tone *= 1.0-0.83*smoothstep(-0.25,0.25,sin(31.0*local_pos.x+0.5*curl));
	} else if (pattern>=5) {
		vec2 cells = uv*vec2(6.0,7.0)+mark_offset+0.32*vec2(mottle,0.6*curl+0.4*mottle);
		cells.x += floor(cells.y)*0.48;
		vec2 cell = fract(cells)-0.5;
		float radius = length(cell);
		float mask = (1.0-smoothstep(0.15,0.23,radius))*smoothstep(0.53,0.76,local_pos.y);
		if (pattern==7) {
			// Open, uneven rosettes on the back become small spots on the limbs.
			float flank = torso ? smoothstep(0.34,0.67,local_pos.y) : 0.0;
			float r = radius+0.06*(tufts-0.5)+0.032*(hair-0.5);
			float patch = 1.0-smoothstep(0.18+0.13*flank,0.23+0.13*flank,r);
			float inner = 1.0-smoothstep(0.095,0.19,r);
			mask = patch*(1.0-0.88*inner*flank)*smoothstep(0.23,0.48,curl+0.13*cell.y);
			mask *= torso ? 1.0 : 0.68;
		}
		tone = mix(tone,pattern==6 ? vec3(0.86,0.76,0.54) : vec3(0.035,0.024,0.018),mask);
	}
	if (pattern==1) {
		// Fleece has irregular curls rather than parallel guard hairs.
		float lock = texture(grain,uv*0.95+0.026*curl).r;
		float crimp = 1.0-abs(2.0*lock-1.0);
		nap = 0.36*(curl-0.5)+0.16*(hair-0.5)+0.32*(crimp-0.65)+0.23*filaments;
		height = 0.00125*crimp+0.0011*curl;
		sheen = 0.12;
	} else if (pattern==2) {
		float spot = texture(grain,uv*0.098+0.019*curl).r+0.09*(mottle-0.5);
		tone = mix(tone,vec3(0.037,0.028,0.023),smoothstep(0.51,0.54,spot));
	} else if (pattern==3) {
		float stripe = sin(uv.x*23.0+2.1*mottle+0.8*sin(uv.y*5.0));
		tone *= 1.0-0.64*smoothstep(0.36,0.82,stripe)*smoothstep(0.82,1.55,local_pos.y);
	} else if (pattern==4) {
		// Bare hide with sparse bristles and shallow, soft folds.
		float pores = texture(grain,uv*8.7).r-0.5;
		float fold = 98.0*(uv.x+0.18*uv.y)+6.0*mottle+2.3*curl;
		float crease = smoothstep(0.57,1.0,cos(fold))*(1.0-smoothstep(0.7,2.9,fwidth(fold)));
		crease *= smoothstep(0.42,0.73,curl);
		nap = 0.16*nap+0.19*pores+0.14*guard-0.13*crease;
		tone *= vec3(0.87,1.17,1.24)*mix(vec3(1.03,0.88,0.83),vec3(1.0,1.16,1.12),mottle);
		height = 0.00024*pores-0.0008*crease+0.00021*guard;
		sheen = 0.035;
	}
	float face = abs(dot(VIEW,NORMAL));
	float gloss = 1.0-smoothstep(0.002,0.012,max(tone.r,max(tone.g,tone.b)));
	NORMAL = fibre_normal(VERTEX,NORMAL,height*detail*(1.0-gloss));
	float pale = smoothstep(0.28,0.9,max(tone.r,max(tone.g,tone.b)));
	ALBEDO = mix(tone,vec3(dot(tone,vec3(0.3,0.57,0.13))),0.19)*(0.98+0.22*mottle+detail*nap*0.91)*(1.0-0.37*pale);
	ALBEDO += 0.022*sqrt(tone);
	ROUGHNESS = mix(clamp(0.77+0.13*mottle-detail*(0.15*nap+0.068*guard),0.61,0.97),0.23,gloss);
	SPECULAR = mix(0.16,0.63,gloss);
	RIM = sheen*(1.0-gloss)*(1.0-face*0.45);
	RIM_TINT = 0.84;
}
