shader_type sky;
render_mode disable_fog;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;
uniform float daylight = 1.0;
uniform float noon = 1.0;
uniform float disc = 1.0;
void sky() {
	vec3 ray = EYEDIR;
	vec3 sun = normalize(LIGHT0_DIRECTION);
	float elevation = max(ray.y,0.0);
	vec3 skyblue = mix(vec3(0.80,0.835,0.86),vec3(0.048,0.225,0.52),pow(elevation,0.46));
	float angle = max(0.0,dot(sun,ray));
	skyblue = mix(vec3(0.92,0.345,0.118),skyblue,noon+(1.0-noon)*smoothstep(0.0,0.52,elevation));
	skyblue = mix(mix(vec3(0.039,0.054,0.105),vec3(0.004,0.008,0.032),elevation),skyblue,daylight);
	skyblue += disc*mix(vec3(0.09,0.12,0.21),vec3(1.0,0.82,0.55),daylight)*(0.18*pow(angle,12.0)+1.35*pow(angle,520.0)+8.0*smoothstep(0.99977,0.99986,angle));
	vec2 uv = ray.xz/(elevation+0.095)*0.055 - vec2(0.0014,0.00051)*TIME;
	float cloud = texture(cloud_noise,uv).r*0.62 + texture(cloud_noise,uv*2.45+0.27).r*0.26 + texture(cloud_noise,uv*6.3).r*0.12;
	float wisp = texture(cloud_noise,uv*vec2(7.4,16.3)+0.52).r-0.5;
	cloud += 0.087*wisp*smoothstep(0.12,0.43,elevation);
	float rim = texture(cloud_noise,uv+sun.xz*0.011).r;
	float cover = smoothstep(0.48,0.68,cloud)*smoothstep(0.015,0.24,elevation);
	vec3 light = mix(vec3(0.48,0.57,0.69),vec3(1.48,1.42,1.30),smoothstep(-0.23,0.24,cloud-rim+0.12*wisp));
	// Denser cloud cores transmit less sun at a grazing angle.
	light *= 1.0-0.24*smoothstep(0.55,0.86,cloud)*(1.0-0.55*angle);
	light *= mix(vec3(0.047,0.066,0.106),mix(vec3(1.0,0.56,0.36),vec3(1.0),noon),daylight);
	COLOR = mix(skyblue,light+daylight*disc*vec3(0.48)*pow(angle,7.0),cover*0.89);
}
