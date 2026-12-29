shader_type spatial;
#include "res://modules/foundry-west/fibres.gdshaderinc"
render_mode cull_disabled;
uniform sampler2D grain: repeat_enable,filter_linear_mipmap;
varying vec3 p;
varying flat float form;
void vertex(){
	form = INSTANCE_CUSTOM.r;
	VERTEX.x += (form-4.5)*0.026*VERTEX.y*VERTEX.y;
	p = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float gust = sin(dot(p.xz,vec2(0.17,0.095))-1.8*TIME);
	VERTEX.xz += vec2(0.049,0.018)*gust*VERTEX.y;
}
void fragment(){
	vec3 up = mat3(VIEW_MATRIX)*vec3(0.0,1.0,0.0);
	NORMAL = normalize(up+0.44*NORMAL*sign(dot(NORMAL,up)));
	float vein = smoothstep(0.45,0.5,0.5-abs(UV.x-0.5));
	float noise_value = texture(grain,(p.xy+p.zy)*0.84+form*0.193).r;
	ALBEDO = COLOR.rgb*(0.52+0.36*UV.y+0.36*noise_value+vein*0.19)*vec3(0.8+0.044*form,1.0,1.12-0.026*form);
	float lateral = abs(UV.x-0.5);
	float channels = (UV.y-0.53*lateral)*7.0;
	float ribs = 1.0-smoothstep(0.01,0.15,abs(fract(channels)-0.5));
	float sharp = 1.0-smoothstep(0.18,0.62,fwidth(channels));
	ALBEDO *= 1.0+sharp*(0.3*ribs+0.24*vein+0.36*(noise_value-0.5));
	NORMAL = fibre_normal(VERTEX,NORMAL,sharp*(0.00082*vein+0.00038*ribs+0.00019*noise_value));
	SPECULAR = 0.21;
	BACKLIGHT = 0.19*ALBEDO;
	ROUGHNESS = 0.78-0.16*vein;
}

#define EMBER_MATTE
#include "res://materials/ember_light.gdshaderinc"
