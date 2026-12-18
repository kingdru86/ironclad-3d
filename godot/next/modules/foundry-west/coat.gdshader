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
	vec2 uv = vec2(local_pos.x+local_pos.z*0.32,local_pos.y+local_pos.z*0.69);
	float mottle = texture(grain,uv*0.32).r;
	float detail = 1.0-smoothstep(2.0,12.0,length(VERTEX));
	float curl = texture(grain,uv*1.63+0.11*mottle).r;
	// Lay the coat downwards around the scapula, then back along the ribs.
	float shoulder = exp(-12.0*(local_pos.x-0.48)*(local_pos.x-0.48));
	float lay = torso ? 0.12*shoulder*(1.0-smoothstep(0.55,1.35,local_pos.y)) : 0.0;
	vec2 flow = vec2(uv.x,uv.y+0.083*sin(uv.x*3.1)+0.041*curl-lay);
	float hair = texture(grain,flow*vec2(1.52,8.6)).r;
	vec3 tone = COLOR.rgb;
	float tufts = texture(grain,flow*vec2(0.56,3.65)+0.04*curl).r;
	float nap = 0.58*(hair-0.5)+0.28*(curl-0.5)+0.43*(tufts-0.5);
	// Fine guard hairs follow the coat flow, filtered at subpixel widths.
	float strand = 890.0*flow.y+12.0*tufts+2.5*curl;
	float resolved = 1.0-smoothstep(1.1,3.1,fwidth(strand));
	// Underfur crosses the long hairs in clumps. Filter each frequency separately.
	float under = 407.0*flow.y+78.0*flow.x+9.0*curl;
	float visible = 1.0-smoothstep(1.1,3.1,fwidth(under));
	nap += 0.16*sin(strand)*resolved+0.12*sin(under)*visible;
	nap += 0.24*(tufts-hair)*detail;
	// Broken guard hairs and darker roots over a softer bed of down.
	float root = texture(grain,flow*vec2(0.72,17.0)+vec2(mark_offset,0.03*tufts)).r;
	float guard = smoothstep(0.53,0.75,root)*detail;
	float tips = smoothstep(0.45,0.76,hair+0.24*(curl-0.5));
	nap += 0.31*guard-0.07*detail+0.2*(tips-0.31)*resolved;
	tone *= mix(vec3(0.95,0.92,0.88),vec3(1.13,1.16,1.18),tips*detail);
	// Guard tips sit above the undercoat, but their highlights disappear
	// before a strand becomes narrower than the pixel footprint.
	float height = 0.00145*nap+0.00042*guard*resolved;
	float sheen = 0.07;
	if (torso) {
		// Countershading and darker fetlocks follow the animal, not the sun.
		tone *= mix(vec3(1.26,1.19,1.11),vec3(0.92,0.94,0.98),smoothstep(0.74,1.4,local_pos.y));
		if (dark_legs) tone *= 0.23+0.77*smoothstep(0.35,0.84,local_pos.y+0.14*(curl-0.5));
	}
	if (pattern==8) {
		float mantle = smoothstep(0.75,0.91,local_pos.y+0.08*(curl-0.5)-0.20*local_pos.x*local_pos.x);
		tone *= 1.0-0.80*mantle;
	} else if (pattern==9) {
		tone *= 1.0-0.83*smoothstep(-0.25,0.25,sin(31.0*local_pos.x+0.5*curl));
	} else if (pattern>=5) {
		vec2 cell = fract(uv*vec2(6.0,7.0)+mark_offset+0.42*vec2(mottle,curl))-0.5;
		float radius = length(cell);
		float mask = (1.0-smoothstep(0.19,0.25,radius))*smoothstep(0.53,0.76,local_pos.y);
		if (pattern==7) {
			// Open, uneven rosettes on the back become small spots on the limbs.
			float flank = torso ? smoothstep(0.34,0.67,local_pos.y) : 0.0;
			float r = radius+0.12*(tufts-0.5);
			float patch = 1.0-smoothstep(0.18+0.13*flank,0.23+0.13*flank,r);
			float inner = 1.0-smoothstep(0.095,0.19,r);
			mask = patch*(1.0-0.88*inner*flank)*smoothstep(0.26,0.46,curl+0.13*cell.y);
			mask *= torso ? 1.0 : 0.68;
		}
		tone = mix(tone,pattern==6 ? vec3(0.86,0.76,0.54) : vec3(0.025,0.016,0.01),mask);
	}
	if (pattern==1) {
		// Fleece has irregular curls rather than parallel guard hairs.
		float lock = texture(grain,uv*0.73+0.069*curl).r;
		nap = 0.76*(curl-0.5)+0.38*(hair-0.5)+0.72*(lock-0.5);
		height = 0.0032*lock+0.0012*curl;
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
		nap = 0.13*nap+0.31*pores+0.15*guard-0.16*crease;
		tone *= vec3(0.87,1.17,1.24)*mix(vec3(1.03,0.88,0.83),vec3(1.0,1.16,1.12),mottle);
		height = 0.0005*pores-0.0016*crease+0.00032*guard;
		sheen = 0.035;
	}
	float face = abs(dot(VIEW,NORMAL));
	float gloss = 1.0-smoothstep(0.002,0.012,max(tone.r,max(tone.g,tone.b)));
	NORMAL = fibre_normal(VERTEX,NORMAL,height*detail*(1.0-gloss));
	float pale = smoothstep(0.28,0.9,max(tone.r,max(tone.g,tone.b)));
	ALBEDO = mix(tone,vec3(dot(tone,vec3(0.3,0.57,0.13))),0.085)*(0.94+0.35*mottle+detail*nap*0.82)*(1.0-0.37*pale);
	ALBEDO += 0.022*sqrt(tone);
	ROUGHNESS = mix(clamp(0.77+0.13*mottle-detail*(0.15*nap+0.068*guard),0.61,0.97),0.23,gloss);
	SPECULAR = mix(0.16,0.63,gloss);
	RIM = sheen*(1.0-gloss)*(1.0-face*0.45);
	RIM_TINT = 0.84;
}
