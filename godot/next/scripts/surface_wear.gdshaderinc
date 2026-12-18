// Local grain and a broken, tapered diagonal split. x = exposed area,
// y = raised edge, z = recessed core. Inputs are two scales of noise.
vec3 wear_mask(vec2 st, float coarse, float fine, float style) {
	float slope = mix(-0.65,0.65,mod(style,2.0));
	float line = st.x + slope*st.y + (fine-0.5)*0.085 + style*0.317;
	float width = style == 5.0 ? 0.093 : (style == 4.0 ? 0.018 : 0.039);
	float cut = abs(fract(line*1.45)-0.5);
	float taper = smoothstep(0.36,0.62,coarse);
	float d = cut/max(0.002,width*taper);
	float rim = (1.0-smoothstep(0.5,1.8,abs(d-1.0)))*taper;
	float split = (1.0-smoothstep(0.22,1.0,d))*taper;
	float patch = coarse*0.77+fine*0.23;
	float bare = smoothstep(0.53,0.64,patch);
	float raw = smoothstep(0.61,0.71,patch);
	if (style==3.0) bare = smoothstep(0.41,0.53,patch);
	if (style==4.0) return vec3(0.0,rim,split*0.24);
	if (style==7.0) raw = smoothstep(0.52,0.64,patch);
	return vec3(bare,rim,max(raw,split));
}

vec3 worn_normal(vec3 pos, vec3 n, float height) {
	vec3 u = dFdx(pos);
	vec3 v = dFdy(pos);
	vec3 a = cross(v,n);
	vec3 b = cross(n,u);
	float area = dot(u,a);
	vec3 slope = (a*dFdx(height)+b*dFdy(height))*sign(area)/max(abs(area),1e-8);
	return normalize(n-slope/max(1.0,2.4*length(slope)));
}
