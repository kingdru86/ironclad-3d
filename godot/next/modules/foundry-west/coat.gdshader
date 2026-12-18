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
	// Wider locks hold their colour in the middle distance. Offset the
	// coarse and fine fibres together so the tips follow the same parting.
	float tufts = texture(grain,flow*vec2(0.47,2.7)).r;
	float hair = texture(grain,flow*vec2(0.89,10.5)+vec2(0.0,0.056*tufts)).r;
	float root = texture(grain,flow*vec2(1.62,19.0)+vec2(mark_offset,0.084*tufts)).r;
	float strand = 1340.0*flow.y+18.0*tufts+8.0*hair;
	float resolved = 1.0-smoothstep(0.83,2.87,fwidth(strand));
	// Only the finest hairs need a synthetic ridge. Let mip filtering
	// handle the two sampled layers of short fur underneath.
	float guard = smoothstep(0.50,0.76,root)*detail;
	float tips = smoothstep(0.46,0.74,hair+0.21*(curl-0.5));
	float filaments = 0.245*sin(strand)*resolved*hair+0.24*(root-0.5);
	float nap = 0.47*(tufts-0.5)+0.54*(hair-0.5)+0.14*(curl-0.5)+filaments+0.21*guard-0.052;
	vec3 tone = COLOR.rgb*mix(vec3(0.93,0.91,0.90),vec3(1.26,1.24,1.21),tips*detail);
	float height = 0.00047*nap+0.00014*guard*resolved;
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
		// Rounded locks overlap. Cream fleece carries the crimp, while
		// the darker muzzle, ears and shins retain short guard hair.
		float wool = smoothstep(0.39,0.72,COLOR.g);
		// Broad hanging staples and soft, low amplitude crimp. Use the same
		// mip chain as the short coat so distant fleece resolves to cream.
		vec2 staple = uv*vec2(.43,.22)+vec2(curl,mottle)*.046;
		float lock = texture(grain,staple).r;
		float roots = smoothstep(.27,.72,lock);
		float crimp = hair-.5;
		nap = mix(.22*nap,.082*(roots-.5)+.19*crimp+.064*(curl-.5),wool);
		tone = mix(tone,COLOR.rgb*(1.065+.033*roots),wool);
		height = mix(.14*height,.00026*roots+.000102*crimp,wool);
		sheen = mix(.035,.085,wool);
		} else if (pattern==2) {
		float spot = texture(grain,uv*0.098+0.019*curl).r+0.09*(mottle-0.5);
		tone = mix(tone,vec3(0.037,0.028,0.023),smoothstep(0.51,0.54,spot));
	} else if (pattern==3) {
		float stripe = sin(uv.x*23.0+2.1*mottle+0.8*sin(uv.y*5.0));
		tone *= 1.0-0.64*smoothstep(0.36,0.82,stripe)*smoothstep(0.82,1.55,local_pos.y);
	} else if (pattern==4) {
		// Mottled skin, fine pores, translucent bristles and soft neck
		// creases. The rooting disc carries an opaque vertex tag of 0.85.
		float pores = texture(grain,uv*9.4).r-0.5;
		float fold = 68.0*(uv.x+0.11*uv.y)+4.0*mottle+1.8*curl;
		float crease = smoothstep(0.63,1.0,cos(fold))*(1.0-smoothstep(0.7,2.9,fwidth(fold)));
		crease *= smoothstep(0.44,0.74,curl);
		float bristle = guard*smoothstep(0.47,0.72,tufts);
		nap = 0.07*nap+0.095*pores+0.16*bristle-0.085*crease;
		tone *= mix(vec3(0.97,1.06,1.10),vec3(0.91,1.20,1.23),mottle);
		height = 0.00013*pores-0.00047*crease+0.00028*bristle;
		sheen = 0.027;
	}
	float face = abs(dot(VIEW,NORMAL));
	float gloss = 1.0-smoothstep(0.002,0.012,max(tone.r,max(tone.g,tone.b)));
	if (pattern==4 && abs(COLOR.a-0.85)<0.02) gloss = 0.46;
	NORMAL = fibre_normal(VERTEX,NORMAL,height*detail*(1.0-gloss));
	float pale = smoothstep(0.28,0.9,max(tone.r,max(tone.g,tone.b)));
	ALBEDO = mix(tone,vec3(dot(tone,vec3(0.3,0.57,0.13))),0.19)*(0.98+0.22*mottle+detail*nap*0.68)*(1.0-0.37*pale);
	ALBEDO += 0.022*sqrt(tone);
	ROUGHNESS = mix(clamp(0.77+0.13*mottle-detail*(0.15*nap+0.068*guard),0.61,0.97),0.23,gloss);
	SPECULAR = mix(0.16,0.63,gloss);
	RIM = sheen*(1.0-gloss)*(1.0-face*0.45);
	RIM_TINT = 0.84;
}
