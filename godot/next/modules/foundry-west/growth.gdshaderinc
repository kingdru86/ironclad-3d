// Blue stores the sowing offset for a contiguous group of rows.
uniform float growth_phase = 0.0;
varying flat float stage;

float grow(inout vec3 point, vec3 root, float offset, float phase) {
	float step_id = mod(offset + phase, 4.0);
	float height_ratio = step_id == 0.0 ? 0.17 : (step_id == 1.0 ? 0.47 : (step_id == 2.0 ? 0.82 : 1.0));
	float spread = step_id == 0.0 ? 0.34 : (step_id == 1.0 ? 0.68 : (step_id == 2.0 ? 0.90 : 1.0));
	point.xy = root.xy + (point.xy - root.xy) * vec2(spread, height_ratio);
	return step_id;
}

// Width, stature, lean and twist. Keep one shared MultiMesh per crop batch.
const vec4 FORMS[10] = {
	vec4(0.79,1.12, 0.03, 0.21), vec4(1.19,0.85,-0.10, 1.36),
	vec4(0.96,0.97, 0.19,-0.91), vec4(1.10,1.06,-0.17, 2.55),
	vec4(0.87,0.81, 0.08,-2.01), vec4(1.22,1.10, 0.04, 0.82),
	vec4(0.92,1.17,-0.06,-1.34), vec4(1.05,0.91, 0.13, 2.02),
	vec4(0.84,1.02,-0.20,-2.70), vec4(1.14,0.96, 0.00, 3.08)
};
varying flat float tint_shift;

vec4 plant_form(float seed_id, vec2 pivot) {
	int index = int(mod(seed_id + floor(pivot.y*17.0 + pivot.x*23.0 + 55.0),10.0));
	return FORMS[index];
}
