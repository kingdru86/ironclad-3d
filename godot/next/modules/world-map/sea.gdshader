shader_type spatial;

void fragment() {
	ALBEDO = vec3(0.06, 0.18, 0.24);
	ALPHA = 0.9;
	ROUGHNESS = 0.15;
	METALLIC = 0.2;
}
#include "res://materials/ember_light.gdshaderinc"
