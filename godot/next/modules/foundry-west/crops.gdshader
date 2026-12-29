shader_type spatial;
#include "res://modules/foundry-west/fibres.gdshaderinc"
render_mode cull_disabled, world_vertex_coords;
#include "res://modules/foundry-west/growth.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying float corn;
varying float species;
varying float height;
varying vec3 pos;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec4 form = plant_form(INSTANCE_CUSTOM.a, UV2);
	if (INSTANCE_CUSTOM.g > 4.5) {
		// A continuous runner must still meet both neighbours at the seam.
		form = FORMS[int(INSTANCE_CUSTOM.a)];
		float along = VERTEX.z - origin.z;
		float envelope = max(0.0,1.0-0.25*along*along);
		VERTEX.x = origin.x + (VERTEX.x-origin.x)*form.x + envelope*form.z;
		VERTEX.z += envelope*form.w*0.086;
	} else {
		vec2 pivot = (MODEL_MATRIX * vec4(UV2.x,0.0,UV2.y,1.0)).xz;
		vec2 delta = VERTEX.xz - pivot;
		float turn = form.w + (VERTEX.y-origin.y)*form.z;
		vec2 axis = vec2(cos(turn),sin(turn));
		VERTEX.xz = pivot + mat2(axis,vec2(-axis.y,axis.x))*delta*form.x;
		VERTEX.x += (VERTEX.y-origin.y)*form.z;
	}
	tint_shift = form.w * 0.045;
	VERTEX.y = origin.y+(VERTEX.y-origin.y)*form.y;
	stage = grow(VERTEX, origin, INSTANCE_CUSTOM.b, growth_phase);
	species = INSTANCE_CUSTOM.g;
	corn = float(abs(species - 1.0) < 0.5);
	float scale_y = mix(0.78,2.04,corn);
	if (species > 1.5) {
		scale_y = species < 2.5 ? 1.28 : (species < 3.5 ? 1.12 : 0.56);
	}
	if (species > 4.5) {
		scale_y = 0.29;
	}
	// Hide reproductive parts until the third stage, including their stems.
	if (stage < 2.0 && UV.y > 1.5) VERTEX.y = -0.25;
	pos = VERTEX;
	height = clamp(VERTEX.y / scale_y,0.0,1.0);
	float phase = dot(pos.xz,vec2(0.17,0.095)) - TIME * 1.8;
	if (species < 4.5 || (UV.y > 0.5 && UV.y < 1.5)) VERTEX.xz += vec2(1.0,0.36) * sin(phase) * height * height * mix(0.037,0.113,corn);
}
void fragment() {
	vec3 face = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0,1.0,0.0);
	vec3 rind_normal = NORMAL;
	NORMAL = normalize(mix(up,face * sign(dot(up,face)),0.42));
	float relief = 0.0;
	float speck = texture(grain,pos.xy + pos.zy*0.81).r;
	float pores = texture(grain,(pos.xy+pos.zy*0.51)*6.4).r-0.5;
	float nearby = 1.0-smoothstep(2.0,9.0,length(VERTEX));
	float rib = 1.0-smoothstep(0.0,0.095,abs(UV.x-0.5));
	vec3 leaf = mix(vec3(0.068,0.192,0.035),vec3(0.174,0.249,0.041),corn);
	if (species > 1.5) {
		leaf = species < 2.5 ? vec3(0.055,0.21,0.042) : (species < 3.5 ? vec3(0.15,0.235,0.055) : vec3(0.095,0.26,0.051));
	}
	ALBEDO = leaf * (0.34 + height*0.68 + speck*0.33 + rib*0.2);
	if (stage == 0.0) ALBEDO = leaf * (1.05 + rib*0.24 + speck*0.24);
	if (UV.y > 1.5) {
		ALBEDO = mix(vec3(0.31,0.29,0.073),vec3(0.59,0.36,0.075),corn) * (0.78+speck*0.36);
	}
	ROUGHNESS = 0.81;
	if (UV.y > 8.5) {
		ALBEDO = vec3(0.085,0.17,0.023);
	} else if (UV.y > 5.5) {
		NORMAL = normalize(rind_normal);
		float longitude = UV.x * 6.283185;
		float latitude = fract(UV.y) * 2.5;
		if (species < 5.5) {
			vec2 cells = vec2(UV.x*24.0,latitude*13.0) + speck*1.7;
			float net = smoothstep(0.8,0.99,max(cos(cells.x*6.283185),cos(cells.y*6.283185)));
			ALBEDO = mix(vec3(0.56,0.35,0.12),vec3(0.94,0.78,0.42),net);
		} else if (species < 6.5) {
			float stripe = sin(longitude*9.0 + sin(latitude*26.0)*0.36 + speck*1.6);
			ALBEDO = mix(vec3(0.013,0.087,0.02),vec3(0.19,0.42,0.053),smoothstep(-0.45,0.29,stripe));
			ROUGHNESS = 0.44;
		} else {
			ALBEDO = vec3(0.98,0.19,0.012)*(0.83-0.17*cos(longitude*8.0));
		}
		ALBEDO *= 0.83 + speck*0.32;
	} else if (UV.y > 2.5) {
		NORMAL = face;
		if (UV.y < 3.5) {
			ALBEDO = vec3(0.88,0.042,0.012);
			ROUGHNESS = 0.43;
		} else if (UV.y < 4.5) {
			ALBEDO = vec3(0.98,0.94,0.83);
		} else {
			ALBEDO = vec3(0.68,0.41,0.92);
		}
		ALBEDO *= 0.86 + speck*0.24;
	}
	if (species == 4.0 && stage == 3.0 && UV.y < 1.5) {
		ALBEDO = mix(ALBEDO, vec3(0.32,0.23,0.04),0.42);
	}
	if (stage == 2.0 && UV.y > 1.5 && UV.y < 8.5 && species != 4.0) {
		ALBEDO = mix(ALBEDO, vec3(0.09,0.24,0.034)*(0.72+0.55*speck), 0.78);
	}
	if (UV.y > 0.5 && UV.y < 1.5) {
		float side = abs(UV.x-0.5);
		float detail = 1.0-smoothstep(4.0,13.0,length(VERTEX));
		float axial = fract(UV.y)*2.5;
		float line = corn > 0.5 ? UV.x*13.0 : (axial-side*0.45)*8.0;
		float vein = 1.0-smoothstep(0.015,0.105,abs(fract(line)-0.5));
		ALBEDO *= vec3(1.0+tint_shift,1.0+0.48*tint_shift,1.0-tint_shift);
		ALBEDO *= 0.88 + axial*0.17 + detail*(0.31*vein+0.31*rib);
		ALBEDO *= 1.0+nearby*(0.58*pores+0.26*side);
		ROUGHNESS -= 0.16*rib;
		relief = detail*(0.0014*rib+0.00054*vein);
		BACKLIGHT = 0.18*ALBEDO;
	} else if (UV.y > 1.5 && UV.y < 8.5) {
		ALBEDO *= vec3(1.0+tint_shift,1.0-tint_shift*0.66,1.0);
		ALBEDO *= 1.0+nearby*(0.53*pores+0.32*(speck-0.5));
		ROUGHNESS += 0.17*nearby*pores;
		relief = nearby*(0.00065*pores+0.001*speck);
		if (species == 3.0) {
			ALBEDO *= 0.84+texture(grain,pos.xy*7.0+pos.zy*4.0).r*0.3;
		}
	}
	NORMAL = fibre_normal(VERTEX,NORMAL,relief);
	SPECULAR = mix(0.18,0.44,1.0-smoothstep(0.41,0.76,ROUGHNESS));
}

#define EMBER_MATTE
#include "res://materials/ember_light.gdshaderinc"
