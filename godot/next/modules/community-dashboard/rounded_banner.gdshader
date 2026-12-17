shader_type canvas_item;
uniform float aspect=3.0;
uniform float radius=0.055;
void fragment() {
	vec2 p=abs((UV-vec2(0.5))*vec2(aspect,1.0));
	vec2 q=p-(vec2(aspect,1.0)*0.5-vec2(radius));
	float distance=length(max(q,vec2(0.0)))-radius;
	vec4 pixel=texture(TEXTURE,UV);
	pixel.a*=1.0-smoothstep(0.0,0.003,distance);
	COLOR=pixel;
}
