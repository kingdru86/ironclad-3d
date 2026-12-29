shader_type spatial;
render_mode cull_disabled,world_vertex_coords;
varying vec2 position_xz;
varying float depth;
varying float rise;
varying vec2 gradient;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
// Finite-depth gravity waves. The two components travel with and across the gust.
float swell(vec2 p,vec2 dir,float wavelength,float amplitude,float d,inout vec2 slope) {
	float k = 6.283185/wavelength;
	float omega = sqrt(9.81*k*tanh(k*d));
	float phase = k*dot(dir,p)-omega*TIME;
	slope += amplitude*k*cos(phase)*dir;
	return amplitude*sin(phase);
}
void vertex(){
	position_xz = VERTEX.xz;
	depth = UV.x;
	float strength = smoothstep(0.0,0.65,depth)*(0.78+0.22*sin(dot(VERTEX.xz,vec2(0.17,0.095))-1.8*TIME));
	vec2 slope = vec2(0.0);
	float wave = swell(VERTEX.xz,normalize(vec2(1.0,0.36)),3.3,0.034,0.85,slope);
	wave += swell(VERTEX.xz,normalize(vec2(0.7,-0.48)),1.7,0.024,0.85,slope);
	wave += swell(VERTEX.xz,normalize(vec2(0.35,0.88)),2.54,0.023,0.85,slope);
	wave += swell(VERTEX.xz,normalize(vec2(1.0,-0.16)),4.72,0.020,0.85,slope);
	rise = wave*strength;
	VERTEX.y += rise;
	gradient = slope*strength;
}
void fragment(){
	vec2 drift = vec2(0.14,0.05)*TIME;
	vec2 chop = vec2(texture(noise_map,position_xz*vec2(0.23,0.11)-drift).r,texture(noise_map,position_xz.yx*0.31-drift.yx*1.44).r)-0.5;
	vec2 short_wave = vec2(texture(noise_map,position_xz*vec2(1.26,0.44)-drift*1.9).r,
		texture(noise_map,position_xz.yx*vec2(1.1,0.51)-drift.yx*1.7).r)-0.5;
	float nearby = 1.0-smoothstep(4.0,23.0,length(VERTEX));
	vec2 slope = gradient+(chop*0.29+short_wave*0.27*nearby)*smoothstep(0.0,0.28,depth);
	vec3 n = normalize(vec3(-slope.x,1.0,-slope.y));
	NORMAL = mat3(VIEW_MATRIX)*n;
	float fresnel = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	vec3 water = mix(vec3(0.22,0.28,0.17),vec3(0.014,0.117,0.14),smoothstep(0.0,0.77,depth+chop.x*0.09));
	float foam = 1.0-smoothstep(0.0,0.09,abs(depth-0.08+chop.y*0.17));
	foam *= smoothstep(0.11,0.62,0.43+short_wave.x+chop.x);
	ALBEDO = mix(water,vec3(0.16,0.31,0.39),fresnel)+vec3(foam*0.075);
	ALBEDO *= 1.0+0.22*nearby*short_wave.y;
	ROUGHNESS = 0.24+0.09*chop.x+0.1*short_wave.x*nearby;
	float crest = smoothstep(0.0,0.05,rise+0.026*chop.x);
	ROUGHNESS = mix(ROUGHNESS,0.105,crest);
	SPECULAR = 0.45+0.48*crest;
}

// The displaced height controls exposure. Only sunlit facets facing
// the eye glint, with a broader sheen on the sides of the ripples.
#define EMBER_WATER
#include "res://materials/ember_light.gdshaderinc"
void light() {
	float facing = max(dot(NORMAL,LIGHT),0.0);
	vec3 halfway = normalize(LIGHT+VIEW);
	float alignment = max(dot(NORMAL,halfway),0.0);
	float peak = smoothstep(-0.006,0.046,rise);
	float sheen = pow(alignment,34.0)*0.055;
	float sparkle = pow(alignment,455.0)*1.48;
	ember_light(NORMAL, LIGHT, VIEW, LIGHT_COLOR, ATTENUATION, LIGHT_IS_DIRECTIONAL,
			ALBEDO, ROUGHNESS, DIFFUSE_LIGHT, SPECULAR_LIGHT);
	SPECULAR_LIGHT += LIGHT_COLOR*ATTENUATION*facing*(sheen+sparkle)*(0.028+peak);
}
