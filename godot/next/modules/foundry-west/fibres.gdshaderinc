// View-space surface gradient from relief in metres. Clamp steep slopes on
// tiny triangles so a distant strand cannot produce a full-strength glint.
vec3 fibre_normal(vec3 pos, vec3 n, float height) {
	vec3 u = dFdx(pos);
	vec3 v = dFdy(pos);
	vec3 a = cross(v,n);
	vec3 b = cross(n,u);
	float area = dot(u,a);
	vec3 slope = (a*dFdx(height)+b*dFdy(height))*sign(area)/max(abs(area),1e-8);
	return normalize(n-slope/max(1.0,2.4*length(slope)));
}
