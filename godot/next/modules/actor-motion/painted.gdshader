shader_type spatial;
// Shows a model's own vertex colours. glTF stores them linear, and the Compatibility renderer
// reads vertex colours as sRGB, so they are turned back here.

void fragment() {
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(1.0 / 2.2));
	METALLIC = 0.18;
	ROUGHNESS = 0.55;
}

#include "res://materials/ember_light.gdshaderinc"
