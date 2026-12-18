// Local +Z longitudinal axis. Each volume fades to zero with a continuous slope.
float tissue_weight(vec3 q) {
	float w = max(0.0,1.0-dot(q,q));
	return w*w;
}
vec3 tissue_response(vec3 p, vec3 center, float width, vec2 contraction) {
	vec3 q = p-center;
	float side = sign(q.x);
	float chest = tissue_weight(q/vec3(width,0.42,0.43));
	float shoulder = tissue_weight((q-vec3(side*0.13,-0.03,0.31-center.z))/vec3(0.24,0.36,0.24));
	float hip = tissue_weight((q-vec3(side*0.12,-0.06,-0.40-center.z))/vec3(0.22,0.31,0.22));
	float load = side*contraction.y;
	p.x += q.x*(chest*(0.055+0.042*contraction.x)+shoulder*(0.09+0.07*load)+hip*(0.08-0.05*load));
	p.y += 0.015*contraction.x*chest+0.018*load*(shoulder-hip);
	return p;
}
