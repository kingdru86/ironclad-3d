shader_type spatial;
render_mode cull_disabled;
#include "res://modules/foundry-west/ground.gdshaderinc"
uniform vec4 fields;
uniform sampler2D albedo_tile : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tile : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tile : repeat_enable, filter_linear_mipmap;
uniform sampler2D variation : repeat_enable, filter_linear_mipmap;
uniform vec3 basin;
varying float elevation;
varying vec2 metres;
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	metres = world.xz;
	elevation = world.y;
}
void fragment() {
	vec2 uv = metres * 0.5;
	float patch_value = texture(variation, metres * 0.012).r;
	ALBEDO = texture(albedo_tile, uv).rgb * mix(0.36, 0.58, patch_value);
	ROUGHNESS = max(0.68,texture(roughness_tile, uv).r);
	SPECULAR = 0.16;
	// A rotated, finer sample breaks repetition in the two-metre lawn.
	float nearby = 1.0-smoothstep(3.0,15.0,length(VERTEX));
	vec3 thatch = texture(albedo_tile,vec2(-uv.y,uv.x)*2.37+0.24).rgb;
	float bleached = smoothstep(0.35,0.70,patch_value+0.25*(thatch.g-thatch.r));
	ALBEDO *= mix(vec3(0.83,1.01,0.92),vec3(1.16,0.98,0.86),bleached);
	ALBEDO = mix(ALBEDO,thatch*0.48,0.17*nearby);
	// Project world +X and -Z into view space for the OpenGL +Y detail normal.
	vec2 slope = texture(normal_tile, uv).rg * 2.0 - 1.0;
	vec3 detail = mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, -slope.y);
	// Continuous road shoulders use the same coordinates across districts.
	if (max(abs(metres.x),abs(metres.y)) >= 199.9) {
		float across = min(abs(metres.x), abs(metres.y));
		float drive = max(abs(metres.x + 500.0) - 2.85, abs(metres.y) - 21.0);
		float border = min(across - 4.65, drive + 0.82);
		float dirt = texture(variation, metres * 0.25).r;
		float grit = texture(variation, metres * 1.9).r;
		float breakup = (dirt - 0.5) * 1.25 + (grit - 0.5) * 0.65;
		float weight = 1.0 - smoothstep(-0.95,0.82,border + breakup);
		float shoulder = smoothstep(-1.65,-0.4,border + breakup);
		float rut = 1.0 - smoothstep(0.06,0.25,abs(across - 0.91 + 0.09 * (dirt - 0.5)));
		float zone = soil_zone(metres,patch_value,dirt);
		vec3 clay;
		float road_height;
		float road_rough;
		earth_finish(metres,zone,dirt,grit,rut,shoulder,clay,road_height,road_rough);
		ALBEDO = mix(ALBEDO,clay,weight);
		ROUGHNESS = mix(ROUGHNESS,road_rough,weight);
		detail *= 1.0 - 0.88 * weight;
		float relief = road_height*weight;
		// Soil shares the meadow plane, so shoulders can vary without a mesh seam.
		vec4 field_x = abs(vec4(metres.x) - fields);
		float nearest = min(min(field_x.x, field_x.y), min(field_x.z, field_x.w));
		float perimeter = max(nearest - 45.0, abs(abs(metres.y) - 85.0) - 65.0);
		float soil = 1.0 - smoothstep(-1.4, 0.8, perimeter + breakup * 1.9);
		float furrow = cos(3.14159 * nearest + 0.16 * dirt);
		vec3 earth = mix(vec3(0.198,0.114,0.067),clay,0.47)*(0.51+0.44*dirt+0.36*grit+0.24*furrow);
		ROUGHNESS = mix(ROUGHNESS,0.83+0.09*grit,soil);
		ALBEDO = mix(ALBEDO,earth,soil);
		detail *= 1.0 - soil * 0.84;
		float clods = smoothstep(0.46,0.71,grit+0.15*(dirt-0.5))*nearby;
		ALBEDO *= 1.0+soil*(0.58*clods-0.17*nearby);
		relief += soil * (0.05 * furrow + 0.009 * grit + 0.008*clods);
		// Confine the sand to the actual basin. The hill mesh and the
		// pond meet at basin.z even where the shoreline curves.
		vec2 radial = (metres-basin.xy)*vec2(0.78,1.0);
		float shore = elevation-basin.z;
		float bank = (1.0-smoothstep(21.0,24.0,length(radial)))*
			(1.0-smoothstep(0.38,0.99,shore+0.46*breakup));
		float wet = 1.0-smoothstep(0.015,0.26,shore+0.105*breakup);
		float phase = 34.0*length(radial)+4.2*dirt+1.4*grit;
		float ridges = sin(phase)*(1.0-smoothstep(1.1,3.1,fwidth(phase)));
		float grains = texture(variation,metres*9.0).r-0.5;
		float gravel = smoothstep(0.62,0.81,grit+0.26*grains);
		vec3 sand = mix(vec3(0.53,0.375,0.201),vec3(0.18,0.116,0.063),wet);
		sand *= 0.79+0.32*dirt+nearby*(0.72*grains+0.12*ridges-0.41*gravel);
		ALBEDO = mix(ALBEDO,sand,bank);
		ROUGHNESS = mix(ROUGHNESS,0.91-0.48*wet+0.06*grains,bank);
		SPECULAR += bank*wet*0.15;
		detail *= 1.0-bank;
		relief = mix(relief,nearby*(0.0036*ridges+0.00052*grains+0.004*gravel),bank);
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 u = cross(dy, NORMAL);
		vec3 v = cross(NORMAL, dx);
		float det = dot(dx,u);
		detail -= max(bank,max(weight,soil)) * sign(det) * (dFdx(relief) * u + dFdy(relief) * v) / max(abs(det),0.000001);
	}
	NORMAL = normalize(NORMAL + 0.86 * (detail - NORMAL * dot(detail, NORMAL)));
}
