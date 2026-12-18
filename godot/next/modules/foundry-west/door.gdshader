shader_type spatial;
#include "res://modules/foundry-west/timber.gdshaderinc"
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec4 stain : source_color;
uniform vec2 extent;
uniform float seed;
void fragment() {
	vec2 p = UV*extent;
	vec3 colour = stain.rgb;
	float relief = 0.0;
	float fade = 1.0-smoothstep(4.0,17.0,length(VERTEX));
	wood_finish(grain, extent.x>extent.y ? p : p.yx, seed, fade, colour, relief);
	float bevel = smoothstep(0.0,0.005,min(p.x,extent.x-p.x));
	ALBEDO = colour*mix(1.0,0.52+0.48*bevel,fade);
	// Wax catches the exposed grain, leaving the recesses dull.
	ROUGHNESS = 0.87-0.09*bevel-clamp(relief*36.0,-0.065,0.065);
	SPECULAR = 0.19;
	vec3 u = cross(dFdy(VERTEX),NORMAL);
	vec3 v = cross(NORMAL,dFdx(VERTEX));
	float det = dot(dFdx(VERTEX),u);
	NORMAL = normalize(NORMAL-sign(det)*(dFdx(relief)*u+dFdy(relief)*v)/max(abs(det),0.0000001));
}
