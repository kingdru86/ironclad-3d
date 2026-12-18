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
