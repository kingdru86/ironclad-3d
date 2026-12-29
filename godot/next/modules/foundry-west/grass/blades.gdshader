shader_type spatial;
#include "res://modules/foundry-west/fibres.gdshaderinc"
render_mode cull_disabled, world_vertex_coords;
void vertex() {
	vec2 p = VERTEX.xz;
	float dist = distance(CAMERA_POSITION_WORLD.xz, p);
	float fade = 1.0 - (UV2.x > 0.5 ? smoothstep(4.6, 7.6, dist) : smoothstep(7.5, 11.6, dist));
	float gust = sin(dot(p, vec2(0.17, 0.095)) - TIME * 1.8) + 0.28 * sin(p.y * 5.1 - TIME * 3.4);
	VERTEX.xz += vec2(0.032, 0.015) * gust * UV.y * UV.y;
	VERTEX.y = (VERTEX.y + 0.04) * fade - 0.04;
	NORMAL = normalize(vec3(0.15 * gust, 1.0, 0.2 * sin(p.x * 13.0)));
}
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float ridge = 1.0 - smoothstep(0.0, 0.14, abs(UV.x - 0.5));
	ALBEDO = COLOR.rgb * (0.26 + 0.46 * UV.y) * (0.88 + 0.15 * UV.x + 0.13 * ridge);
	float visible = 1.0-smoothstep(0.09,0.38,fwidth(UV.x));
	float stripes = sin(UV.x*19.0+UV.y*0.83);
	float straw = smoothstep(0.74,1.0,UV.y);
	ALBEDO *= vec3(1.0+0.22*straw,1.0,1.0-0.18*straw)*(1.0+visible*(0.13*stripes+0.22*ridge));
	NORMAL = fibre_normal(VERTEX,NORMAL,visible*(0.00042*ridge+0.00011*stripes));
	SPECULAR = 0.17;
	BACKLIGHT = 0.15*ALBEDO;
	ROUGHNESS = 0.82-0.16*ridge;
}

#define EMBER_MATTE
#include "res://materials/ember_light.gdshaderinc"
