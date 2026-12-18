shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	vec2 uv = vec2(local_pos.x+local_pos.z*0.7,local_pos.y);
	float mottling = texture(grain,uv*0.26).r;
	float hair = texture(grain,uv*vec2(4.8,0.75)+0.22*mottling).r;
	ALBEDO = COLOR.rgb*(0.66+0.39*mottling+0.27*hair);
	ROUGHNESS = 0.74+0.16*mottling;
}
