shader_type spatial;
render_mode cull_disabled;
#include "res://modules/foundry-west/ground.gdshaderinc"
#include "res://modules/foundry-west/timber.gdshaderinc"
uniform sampler2D canopy : repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
// Painted bark per tree family (0 oak, 1 maple, 2 birch, 3 conifer, 4 the fifth) and its height
// for relief; without them the bark is drawn from the grain noise as before.
uniform bool use_bark_tiles = false;
uniform sampler2D bark0 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bark1 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bark2 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bark3 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bark4 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bark0_relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D bark1_relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D bark2_relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D bark3_relief : repeat_enable, filter_linear_mipmap;
uniform sampler2D bark4_relief : repeat_enable, filter_linear_mipmap;
// The bark texture's height up the trunk for one turn round it.
const float BARK_ASPECT = 3.0;
varying vec3 world;
varying vec3 axis;
varying flat float surface;
varying float tip;
varying flat float tree_form;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = abs(MODEL_NORMAL_MATRIX * NORMAL);
	surface = INSTANCE_CUSTOM.r;
	tree_form = INSTANCE_CUSTOM.g;
	if (surface > 4.5 && surface < 5.5) {
		// Break up the outline of the crown without adding transparent overdraw.
		VERTEX *= 1.0 + 0.075 * sin(dot(VERTEX, vec3(18.0, 14.0, 11.0)) + MODEL_MATRIX[3].x);
	}
	tip = 0.0;
	// The same travelling gust hits grass, leaves and grain at different strengths.
	if ((surface >= 4.5 && surface < 7.5) || (surface > 10.5 && surface < 11.5)) {
		float phase = dot(world.xz, vec2(0.17, 0.095)) - TIME * 1.8;
		float gust = sin(phase) + 0.35 * sin(phase * 2.1 + TIME);
		tip = clamp(VERTEX.y + 0.5, 0.0, 1.0);
		float bend = 0.09 * tip * tip;
		if (surface < 5.5 || (surface > 10.5 && surface < 11.5)) {
			bend = 0.045 + 0.13 * tip;
		}
		if ((surface > 10.5 && surface < 11.5)) {
			bend += 0.018 * sin(6.0 * TIME + world.x * 7.0 + world.z * 4.0);
			float fade = smoothstep(16.0, 23.0, distance(world, CAMERA_POSITION_WORLD));
			VERTEX *= 1.0 - 0.60 * fade;
		}
		vec3 displacement = vec3(1.0, 0.0, 0.42) * gust * bend;
		VERTEX += (inverse(MODEL_MATRIX) * vec4(displacement, 0.0)).xyz;
	}
}

void fragment() {
	vec2 uv = axis.y > max(axis.x, axis.z) ? world.xz : vec2(axis.x > axis.z ? world.z : world.x, world.y);
	float finish_id = mod(floor(abs(MODEL_MATRIX[3].x)*3.0+abs(MODEL_MATRIX[3].z)*1.7+abs(MODEL_MATRIX[3].y)*7.0),10.0);
	float n = texture(grain, uv * 0.18).r;
	float fleck = texture(grain,uv*(1.43+0.045*finish_id)+finish_id*0.117).r;
	vec3 base = COLOR.rgb;
	float bump = 0.002 * fleck;
	float range_fade = 1.0 - smoothstep(8.0, 36.0, length(VERTEX));
	float rough = 0.93;
	SPECULAR = 0.24;
	float closeup = 1.0-smoothstep(3.0,14.0,length(VERTEX));
	float dust = texture(grain,uv*6.35+0.12*n).r;
	float grain_delta = (dust-0.5)*closeup;
	base *= 1.0+0.29*grain_delta;
	bump += 0.00085*grain_delta;
	if (surface > 16.5) {
		// Siding IDs select ten cuts and ten weathering profiles.
		int cut = int(tree_form);
		if (cut == 0 || cut == 1 || cut == 9) {
			paving_finish(uv,cut==1,int(finish_id),n,fleck,range_fade,base,bump,rough);
		} else if (cut == 8) {
			base *= 0.6 + 0.48*n+0.17*fleck;
			bump += n*0.007;
			base *= 1.0+0.52*grain_delta;
		} else {
			vec2 plank = cut==2 || cut==6 ? uv.yx : uv;
			if (cut == 7) plank = vec2(uv.x+uv.y,uv.y-uv.x)*0.707107;
			float scale = cut == 4 ? 0.32 : (cut == 5 ? 0.16 : 0.23);
			float row = plank.y/scale;
			float t = fract(row);
			float fibre = texture(grain,plank*vec2(0.075,1.65)+floor(row)*0.16).r;
			if (cut != 5) {
				wood_finish(grain,plank,finish_id+floor(row),closeup,base,bump);
			} else {
				float rust = smoothstep(0.58,0.81,0.45*n+0.35*fleck+0.20*dust);
				base = mix(base,vec3(0.29,0.087,0.021),rust);
				rough = 0.42+rust*0.48;
				METALLIC = 0.61*(1.0-rust);
			}
			float line = smoothstep(0.88,0.99,t);
			float profile = cut == 4 ? sqrt(max(0.0,4.0*t*(1.0-t))) : t;
			if (cut == 6) profile = smoothstep(0.73,0.8,t);
			if (cut == 5) profile = 0.5+0.5*cos(row*6.283185);
			base *= 0.51+0.39*fibre+0.23*fleck+0.15*profile-0.28*line;
			bump += (profile*(cut==4 ? 0.095 : 0.017)+0.004*fibre-0.005*line)*range_fade;
		}
	} else if (surface > 15.5 || (surface > 12.5 && surface < 13.5)) {
		vec2 board = surface > 15.5 ? vec2(UV.x * 14.0, world.y) : vec2(uv.x * 5.2, uv.y);
		wood_finish(grain,vec2(board.y,board.x*0.19),finish_id,closeup,base,bump);
		float join = smoothstep(0.425, 0.5, abs(fract(board.x) - 0.5));
		float fibre = texture(grain, vec2(board.x * 0.44, board.y * 0.067 + n * 0.025)).r;
		base *= 0.42 + 0.58 * fibre + 0.18 * fleck - 0.31 * join * range_fade;
		bump += 0.004 * fibre - 0.004 * join;
	} else if (surface > 14.5) {
		SPECULAR = 0.63;
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		vec2 pane = abs(fract(uv*vec2(2.1,1.85)+0.02*fleck)-0.5);
		float lead = smoothstep(0.46,0.49,max(pane.x,pane.y));
		float streak = texture(grain,uv*vec2(0.87,0.087)).r;
		base *= (0.32+0.45*fract(world.y/4.0)+0.27*streak)*(1.0-0.76*lead);
		bump += lead*0.004;
		EMISSION = vec3(0.11,0.17,0.22) * (0.3 + fresnel);
		vec3 reflected = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		float sky = smoothstep(-0.14,0.18,reflected.y+0.09*(streak-0.5));
		float edge = smoothstep(0.34,0.46,max(pane.x,pane.y));
		EMISSION += mix(vec3(0.014,0.024,0.023),vec3(0.115,0.196,0.265),sky)*(1.0-lead)*(0.8+0.2*streak);
		EMISSION *= 1.0-0.55*lead;
		rough = 0.19+edge*0.24+grain_delta*0.12;
	} else if (surface > 13.5) {
		float oxide = smoothstep(0.59, 0.76, n * 0.75 + fleck * 0.25);
		base = mix(base, vec3(0.25,0.08,0.035), oxide);
		float pits = smoothstep(0.61,0.78,dust)*closeup;
		base *= 1.0-0.45*oxide*pits;
		bump += 0.002 * oxide - 0.002*pits;
		rough = 0.38 + 0.5 * oxide;
		METALLIC = 0.68*(1.0-oxide);
	} else if (surface > 11.5) {
		paving_finish(uv,true,int(tree_form),n,fleck,range_fade,base,bump,rough);
	} else if ((surface > 10.5 && surface < 11.5)) {
		if (!FRONT_FACING) { NORMAL = -NORMAL; }
		base *= (0.30 + 0.68 * UV.x) * (0.44 + 0.82 * tip);
		float rib = 1.0-smoothstep(0.0,0.115,UV2.x);
		float branch = (UV2.y-0.21*UV2.x)*7.0;
		float vein = 1.0-smoothstep(0.015,0.115,abs(fract(branch)-0.5));
		float resolved = 1.0-smoothstep(0.18,0.62,fwidth(branch));
		base *= 1.0+closeup*(0.62*rib+0.24*vein*resolved+0.21*UV2.x+0.41*(fleck-0.5));
		bump = 0.0006*closeup*(rib+vein*resolved*0.35);
		rough = 0.64+0.1*fleck;
		BACKLIGHT = 0.21*base;
	} else if (surface < 0.5) {
		base *= 0.59 + 0.22 * n + 0.13 * fleck;
		base *= 1.0+0.49*grain_delta;
		bump += 0.005 * n + 0.0015*grain_delta;
	} else if (surface > 8.5 && surface < 9.5) {
		// Cylinder side wraps once. Integer repeats keep the grain continuous.
		float species = floor(mod(tree_form - 1.0, 25.0) / 5.0);
		float form = mod(tree_form - 1.0, 5.0) + 5.0 * floor((tree_form - 1.0) / 25.0);
		vec2 bark = vec2(UV.x + form * 0.193, UV.y * (0.7 + form * 0.073));
		bool birch = species == 2.0;
		if (use_bark_tiles) {
			// Explicit derivatives: the family differs per tree, so each sample sits in a branch.
			vec2 at = vec2(UV.x * 2.0 + form * 0.193, UV.y * BARK_ASPECT * (0.8 + form * 0.07));
			vec2 ddx = dFdx(at);
			vec2 ddy = dFdy(at);
			vec3 painted;
			float height;
			if (species < 0.5) { painted = textureGrad(bark0, at, ddx, ddy).rgb; height = textureGrad(bark0_relief, at, ddx, ddy).r; }
			else if (species < 1.5) { painted = textureGrad(bark1, at, ddx, ddy).rgb; height = textureGrad(bark1_relief, at, ddx, ddy).r; }
			else if (species < 2.5) { painted = textureGrad(bark2, at, ddx, ddy).rgb; height = textureGrad(bark2_relief, at, ddx, ddy).r; }
			else if (species < 3.5) { painted = textureGrad(bark3, at, ddx, ddy).rgb; height = textureGrad(bark3_relief, at, ddx, ddy).r; }
			else { painted = textureGrad(bark4, at, ddx, ddy).rgb; height = textureGrad(bark4_relief, at, ddx, ddy).r; }
			base = painted * (0.92 + 0.08 * fleck);
			bump = 0.012 * (height - 0.5);
		} else {
		float growth = texture(grain, bark).r;
		// Warp grain around a knot, taking the short way around the UV seam.
		vec2 knot = fract(bark * vec2(1.0, 2.0) + vec2(0.22, 0.47)) - 0.5;
		float radius = length(knot * vec2(1.45, 0.90));
		float ring = (1.0 - smoothstep(0.025, 0.105, radius)) * range_fade;
		bark.x += knot.x * ring * 1.2;
		float knot_detail = ring * (0.4 + 0.3 * cos(radius * 246.0));
		bark.x += 0.025 * growth + 0.005 * texture(grain, bark * 3.0).r;
		float flake = texture(grain, bark * vec2(2.0, 0.91)).r;
		float fibre = texture(grain, bark * vec2(6.0, 1.75)).r;
		float ridge = smoothstep(0.22, 0.69, flake * 0.78 + growth * 0.22);
		float crack = smoothstep(0.26, 0.61, fibre);
		float splits = texture(grain, bark * vec2(12.0, 2.1) + fibre * 0.06).r;
		float grain_line = smoothstep(0.25, 0.46, splits);
		float plates = smoothstep(0.27, 0.47, flake + 0.12 * (fibre - 0.5));
		base *= 0.61 + 0.24 * plates + 0.23 * grain_line + 0.11 * fleck;
		base *= 0.58 + 0.36 * ridge + 0.14 * crack + 0.17 * growth;
		bump = 0.008 * ridge + 0.0015 * crack + 0.0007 * fibre + 0.0011 * grain_line + 0.002 * plates;
		if (!birch) {
			float fissure = smoothstep(0.54,0.78,0.65*(1.0-flake)+0.35*(1.0-fibre));
			float thread = texture(grain,bark*vec2(23.0,2.7)+growth*0.22).r;
			base *= 1.0+closeup*(0.85*(thread-0.5)-0.44*fissure+0.27*plates);
			bump += closeup*(0.0024*thread-0.005*fissure);
			base *= 1.0 - 0.63 * knot_detail;
			bump -= 0.005 * knot_detail;
		}
		if (birch) {
			float lenticel = smoothstep(0.67, 0.8, texture(grain, bark * vec2(1.0, 13.0)).r);
			base *= 0.83 - 0.53 * lenticel;
			bump = bump * 0.35 - 0.002 * lenticel;
		}
		}
	} else if (surface < 1.5 || surface > 9.5) {
		int style = int(tree_form);
		if (surface > 9.5) style = int(finish_id);
		if (surface < 1.5 && style == 0 && world.x<0.0) style = 5;
		vec2 paving_uv = uv;
		if (surface < 1.5 && style == 1) {
			float lateral = min(abs(world.x),abs(world.z));
			// Inset gutter and edging share the street plane to avoid depth flicker.
			if (lateral > 4.6) style = 4;
			else if (lateral > 4.14) style = 2;
			if (style != 1 && abs(world.z) > abs(world.x)) paving_uv = uv.yx;
		}
		if (surface < 1.5 && style>0 && style<5 && world.z < -0.01) style += 5;
		paving_finish(paving_uv,false,style,n,fleck,range_fade,base,bump,rough);
		// Worn paving gives way to the same dirt used just outside the gate.
		float gate = max(abs(world.x),abs(world.z));
		if (surface < 1.5 && gate > 193.0 && min(abs(world.x),abs(world.z)) < 5.0) {
			float dirt = texture(grain,uv*0.25).r;
			float grit = texture(grain,uv*1.9).r;
			float zone = soil_zone(uv,texture(grain,uv*0.012).r,dirt);
			float rut = 1.0-smoothstep(0.06,0.25,abs(min(abs(world.x),abs(world.z))-0.91+0.09*(dirt-0.5)));
			vec3 earth;
			float depth;
			float finish;
			earth_finish(uv,zone,dirt,grit,rut,0.0,earth,depth,finish);
			float wear = smoothstep(194.4,199.1,gate+1.5*(dirt-0.5));
			base = mix(base,earth,wear);
			bump = mix(bump,depth,wear);
			rough = mix(rough,finish,wear);
		}
	} else if (surface > 7.5) {
		vec2 tile = uv * vec2(2.5,3.7);
		tile += 0.055 * (n - 0.5) + 0.01 * (fleck - 0.5);
		tile.x += mod(floor(tile.y), 2.0) * 0.5;
		float shade = texture(grain, floor(tile) * 0.115).r;
		vec2 edge = abs(fract(tile) - 0.5);
		float seam = smoothstep(0.42, 0.495, max(edge.x, edge.y));
		base *= mix(0.69, 0.48 + shade * 0.4 - seam * 0.33, range_fade) + 0.21 * fleck;
		float lip = smoothstep(0.65,0.94,fract(tile.y))*(1.0-seam);
		base *= 1.0+range_fade*(0.17*lip-0.23*smoothstep(0.65,0.84,fleck));
		bump += 0.006 * n - 0.013 * seam + 0.008*lip;
	} else if (surface < 3.5) {
		vec2 timber = uv * vec2(1.85, 0.068);
		float rings = texture(grain, timber + n * 0.045).r;
		wood_finish(grain,uv.yx,finish_id,closeup,base,bump);
		float fibre = sin(uv.x * 185.0 + rings * 7.0) * range_fade*(1.0-smoothstep(0.006,0.016,fwidth(uv.x)));
		bump += fibre * 0.0006;
		base *= 0.42 + 0.06 * fibre + 0.63 * rings + 0.31 * fleck;
		bump += 0.006 * rings;
		rough = 0.67+0.17*rings;
	} else if (surface < 4.5) {
		float gravel = smoothstep(0.61, 0.78, fleck);
		float rut = abs(abs(abs(world.x) < 5.0 ? world.x : world.z) - 0.86);
		float wheel = 1.0 - smoothstep(0.06, 0.22, rut + (n - 0.5) * 0.14);
		base *= 0.33 + 0.46 * n + 0.2 * fleck + 0.12 * gravel - 0.08 * wheel;
		bump += 0.009 * n + 0.006 * gravel - 0.025 * wheel;
		rough -= wheel * 0.14;
	} else if (surface < 5.5) {
		// One linear RGBA mask holds oak, maple, birch and conifer foliage.
		int channel = clamp(int(floor(mod(tree_form - 1.0, 25.0) / 5.0)), 0, 3);
		vec3 weights = pow(axis, vec3(5.0));
		weights /= max(dot(weights, vec3(1.0)), 0.0001);
		vec3 grid = world * (channel == 3 ? 0.95 : 0.66);
		float leaves = dot(weights, vec3(texture(canopy, grid.zy)[channel],
			texture(canopy, grid.xz)[channel], texture(canopy, grid.xy)[channel]));
		base *= (0.71 + tip * 0.47) * (0.49 + 0.65 * n) * (0.22 + 1.32 * leaves);
		base *= 1.0+closeup*(0.43*(fleck-0.5)+0.28*(leaves-0.5));
		bump = 0.018 * (leaves + n)+0.002*fleck;
		rough = 0.76;
	} else {
		base *= (0.5 + 0.75 * tip) * (0.37 + n * 0.82 + fleck * 0.37);
		bump += 0.023 * n + 0.009 * fleck;
	}
	// Derive a view-space surface gradient from relief measured in metres.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 a = cross(dy, NORMAL);
	vec3 b = cross(NORMAL, dx);
	float det = dot(dx, a);
	vec3 grad = dFdx(bump) * a + dFdy(bump) * b;
	NORMAL = normalize(NORMAL - range_fade * sign(det) * grad / max(abs(det), 0.0000001));
	ALBEDO = base;
	ROUGHNESS = clamp(rough,0.12,1.0);
}
