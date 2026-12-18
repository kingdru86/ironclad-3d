// Coordinates in metres, X along the grain. Distort annual rings around knots.
void wood_finish(sampler2D source, vec2 p, float seed, float fade,
		inout vec3 colour, inout float height) {
	vec2 plane = p + vec2(seed*0.73, seed*0.23);
	float warp = texture(source, plane*vec2(0.09,0.48)).r;
	vec2 eye = fract(plane*vec2(0.54,2.4)+warp*0.08)-0.5;
	float radius = length(eye*vec2(1.7,1.0));
	float knot = 1.0-smoothstep(0.035,0.21,radius);
	plane.y += 0.018*warp + 0.24*eye.y*knot;
	float phase = plane.y*316.0 + warp*2.7 + 1.4*sin(plane.x*3.0);
	float grain = texture(source,plane*vec2(0.19,4.8)).r;
	float rings = sin(phase)*(1.0-smoothstep(1.3,3.1,fwidth(phase)));
	// Latewood follows the warped ring path. Interrupt checks at fibre ends.
	float pore = texture(source,plane*vec2(0.43,9.7)).r;
	float late = smoothstep(0.55,0.94,rings)*(0.48+0.52*pore);
	float split = smoothstep(0.63,0.79,grain)*smoothstep(0.39,0.63,warp+0.21*pore);
	float ray = smoothstep(0.64,0.81,pore)*(1.0-split);
	colour *= 1.0+fade*(vec3(0.27,0.25,0.20)*ray-vec3(0.12,0.19,0.22)*late);
	height += fade*(0.00045*late-0.0006*ray-0.0018*split);
	float dark = 0.46*split+knot*(0.26+0.17*cos(radius*93.0));
	colour *= 1.0+fade*(0.64*(grain-0.5)+0.155*rings-dark);
	height += fade*(0.00145*grain+0.00043*rings-0.002*dark);
}
