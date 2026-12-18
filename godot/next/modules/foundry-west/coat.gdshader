shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform int pattern = 0;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	// Object space keeps the grain on the moving neck. X runs along the back.
	vec2 uv = vec2(local_pos.x+local_pos.z*0.32,local_pos.y+local_pos.z*0.69);
	float mottle = texture(grain,uv*0.32).r;
	float detail = 1.0-smoothstep(2.0,12.0,length(VERTEX));
	float curl = texture(grain,uv*1.63+0.11*mottle).r;
	vec2 flow = vec2(uv.x,uv.y+0.083*sin(uv.x*3.1)+0.041*curl);
	float hair = texture(grain,flow*vec2(1.52,8.6)).r;
	vec3 tone = COLOR.rgb;
	float nap = 0.29*(hair-0.5)+0.22*(curl-0.5);
	if (pattern==1) {
		// Fleece has irregular curls rather than parallel guard hairs.
		nap = 0.59*(curl-0.5)+0.37*(hair-0.5);
	} else if (pattern==2) {
		float spot = texture(grain,uv*0.098+0.019*curl).r+0.09*(mottle-0.5);
		tone = mix(tone,vec3(0.037,0.028,0.023),smoothstep(0.51,0.54,spot));
	} else if (pattern==3) {
		float stripe = sin(uv.x*23.0+2.1*mottle+0.8*sin(uv.y*5.0));
		tone *= 1.0-0.64*smoothstep(0.36,0.82,stripe)*smoothstep(0.82,1.55,local_pos.y);
	} else if (pattern==4) {
		nap *= 0.28;
	}
	float rim = pow(1.0-clamp(abs(dot(VIEW,NORMAL)),0.0,1.0),3.0);
	ALBEDO = tone*(0.77+0.36*mottle+detail*nap);
	ROUGHNESS = clamp(0.73+0.12*mottle-0.17*nap,0.55,1.0);
	EMISSION = tone*rim*(pattern==1 ? 0.13 : 0.052);
}
