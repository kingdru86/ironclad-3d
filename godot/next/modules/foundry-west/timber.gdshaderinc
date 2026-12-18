// Coordinates in metres, X along the grain. Distort annual rings around knots.
void wood_finish(sampler2D source, vec2 p, float seed, float fade,
		inout vec3 colour, inout float height) {
	vec2 plane = p + vec2(seed*0.73, seed*0.23);
	float warp = texture(source, plane*vec2(0.09,0.48)).r;
	vec2 eye = fract(plane*vec2(0.54,2.4)+warp*0.08)-0.5;
	float radius = length(eye*vec2(1.7,1.0));
	float knot = 1.0-smoothstep(0.035,0.21,radius);
	plane.y += 0.024*warp + 0.21*eye.y*knot;
	float phase = plane.y*370.0 + warp*3.2 + 1.4*sin(plane.x*3.0);
	float grain = texture(source,plane*vec2(0.19,4.8)).r;
	float rings = sin(phase)*(1.0-smoothstep(1.3,3.1,fwidth(phase)));
	float split = smoothstep(0.67,0.83,grain);
	float dark = 0.38*split+knot*(0.26+0.17*cos(radius*93.0));
	colour *= 1.0+fade*(0.52*(grain-0.5)+0.115*rings-dark);
	height += fade*(0.002*grain+0.00034*rings-0.002*dark);
}
