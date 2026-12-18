// Coordinates are in the undeformed local mesh. Keep the coat locked to skin.
// x is respiration, y and z are signed left/right loads (fore, hind).
uniform vec3 effort = vec3(0.0);
uniform float chest_height = 0.0;
float muscle(vec3 q) {
	float w = max(0.0, 1.0-dot(q,q));
	return w*w;
}
vec3 trunk(vec3 p, float h, vec3 load) {
	float side = sign(p.z);
	float size = h/0.75;
	vec3 q = vec3(p.x,(p.y-h)/size,p.z/size);
	float ribs = muscle((q-vec3(0.16,0.0,0.0))/vec3(0.69,0.52,0.64));
	float fore = muscle((q-vec3(0.51,0.03,0.21*side))/vec3(0.33,0.39,0.32));
	float hind = muscle((q-vec3(-0.55,0.0,0.21*side))/vec3(0.35,0.38,0.32));
	float push = fore*load.y-hind*load.z;
	p.z *= 1.0+0.056*ribs*load.x+0.083*side*push;
	p.y += size*(0.016*ribs*load.x+0.024*side*push);
	p.x += 0.029*side*(fore*load.y+hind*load.z);
	return p;
}
vec3 breast(vec3 p, float span, float contraction) {
	vec3 q = p/span;
	float keel = muscle((q-vec3(0.0,-0.065,-0.10))/vec3(0.235,0.21,0.29));
	p.x *= 1.0+0.11*keel*contraction;
	p.y -= span*0.017*keel*contraction;
	return p;
}
vec3 equine(vec3 p, vec3 load) {
	// Imported horse faces +Z and is authored in metres.
	vec3 q = p.zyx;
	q.y -= 0.08;
	q = trunk(q,1.16,load);
	q.y += 0.08;
	return q.zyx;
}
