shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float body_length;
varying vec3 p;
void vertex() {
	p = VERTEX/body_length;
}
void fragment() {
	vec2 uv = vec2(p.x+p.y*0.48,p.z+p.y*0.73);
	float soft = texture(grain,uv*1.21).r;
	float barbs = texture(grain,vec2(uv.x+0.51*uv.y,uv.y)*vec2(7.0,1.1)).r;
	float fine = 1.0-smoothstep(1.0,7.0,length(VERTEX));
	float layer = sin(86.0*uv.y+soft*4.1);
	ALBEDO = COLOR.rgb*(0.88+0.22*soft+fine*(0.32*(barbs-0.5)+0.065*layer));
	ROUGHNESS = 0.67+0.17*soft;
}
