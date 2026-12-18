shader_type spatial;
uniform sampler2D wounds : filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tile : filter_linear_mipmap, repeat_enable;
// R cuts, G blood, B bruises, A dirt. Freshness blends dried and fresh blood.
instance uniform vec4 amounts = vec4(0.);
instance uniform vec4 finish = vec4(0.); // pallor, wetness, freshness, UV offset
instance uniform vec4 cuts = vec4(0.); // L arm, R arm, L leg, R leg
void vertex() {
	int limb = int(round(UV2.x*4.0));
	float limit = cuts[clamp(limb-1,0,3)];
	// The baker splits vertices at rings so entire distal triangles collapse.
	if (limb>0 && limit>0.5 && round(UV2.y*4.0)>=limit) {
		VERTEX = vec3(0.0);
	}
}
void fragment() {
	vec2 tiled = UV*3.5 + vec2(finish.w,finish.w*.37);
	vec4 mask = texture(wounds,tiled)*amounts;
	vec3 orm = texture(orm_tile,UV*3.5).rgb;
	vec3 tone = COLOR.rgb;
	float v = dot(tone,vec3(.28,.60,.12));
	tone = mix(tone,vec3(v)*vec3(.83,.91,.69),finish.x);
	tone *= mix(vec3(1.),vec3(.61,.39,.54),mask.b);
	tone *= 1.-.55*mask.a;
	vec3 blood = mix(vec3(.068,.022,.014),vec3(.32,.021,.014),finish.z);
	ALBEDO = mix(tone,blood,max(mask.r,mask.g));
	AO = orm.r;
	ROUGHNESS = clamp(orm.g-finish.y*(.18+.46*mask.g),.21,1.);
	METALLIC = orm.b;
}
