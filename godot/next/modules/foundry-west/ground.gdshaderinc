// Metre-space relief. Two neighbouring soils overlap instead of switching tiles.
float soil_zone(vec2 metres, float patch_value, float dirt) {
	return clamp(2.0 + 1.95*sin((metres.x+metres.y*0.32)*0.044) + 0.86*(patch_value-0.5)+0.28*(dirt-0.5),0.0,4.0);
}

float shingle(vec2 metres, float grit) {
	vec2 coord = metres*vec2(8.0,11.0);
	vec3 h = fract(floor(coord).xyx*vec3(0.1031,0.11369,0.13787));
	h += dot(h,h.yzx+19.19);
	vec2 jitter = fract((h.xx+h.yz)*h.zy);
	vec2 p = fract(coord)-0.5-(jitter-0.5)*0.55;
	float radius = 0.09+0.14*jitter.x;
	return (1.0-smoothstep(radius-0.07,radius,length(p)+0.033*(grit-0.5)))*smoothstep(0.22,0.6,jitter.y);
}

void earth_finish(vec2 metres, float zone, float grain, float grit, float rut, float shoulder,
		out vec3 colour, out float relief, out float rough) {
	vec4 weights = smoothstep(vec4(0.0,1.0,2.0,3.0),vec4(1.0,2.0,3.0,4.0),vec4(zone));
	// Five soil families each transition between a dry and a damp finish.
	float wet = smoothstep(0.19,0.82,0.5+0.34*sin(metres.x*0.103+metres.y*0.46)+0.48*(grain-0.5));
	float stones = shingle(metres,grit);
	float fines = shingle(metres.yx*2.9+0.31,grain)*(1.0-smoothstep(0.015,0.044,fwidth(metres.x)+fwidth(metres.y)));
	float flakes_mask = smoothstep(0.52,0.76,grit)*smoothstep(0.38,0.61,grain);

	float flakes = smoothstep(0.31,0.62,grain);
	float crust = 1.0-smoothstep(0.01,0.06,abs(grain-0.4));
	// Loam, red clay, packed ochre, sandy grit, gravel.
	colour = mix(vec3(0.195,0.122,0.074),vec3(0.263,0.145,0.087),weights.x);
	colour = mix(colour,vec3(0.298,0.192,0.106),weights.y);
	colour = mix(colour,vec3(0.345,0.249,0.159),weights.z);
	colour = mix(colour,vec3(0.282,0.236,0.187),weights.w);
	float clay = weights.x-weights.y;
	float aggregate = max(shoulder,0.12+0.26*weights.z+0.62*weights.w);
	colour *= 1.0-0.27*flakes_mask+0.12*(grit-0.5);
	colour += vec3(0.24,0.2,0.158)*fines*(0.65+aggregate);
	colour *= 0.50+0.38*grain+0.40*grit-0.18*rut-0.12*clay*crust;
	colour = mix(colour,vec3(0.45,0.398,0.33)*(0.5+0.7*grain),aggregate*stones);
	relief = mix(0.012*flakes,0.009*grain,weights.x) - 0.003*clay*crust;
	relief += 0.004*grit + 0.005*aggregate*stones - 0.022*rut;
	colour *= mix(vec3(1.07,1.06,1.03),vec3(0.69,0.73,0.79),wet);
	relief += 0.004*fines-0.003*flakes_mask;
	relief *= 1.0-0.32*wet;
	rough = 0.78-0.24*wet+0.15*weights.y+0.06*grit-0.12*rut;
}

// The public styles are shared by the city floor and the architectural trim.
void paving_finish(vec2 uv, bool brick, int style, float grain, float grit,
		float fade, inout vec3 colour, inout float relief, out float rough) {
	vec2 size = vec2(0.72,0.48);
	vec3 tint = vec3(1.0);
	float stagger = 0.5;
	float wear = 0.012;
	bool reclaimed = style >= 5;
	style = style % 5;
	if (brick) {
		size = vec2(0.24,0.12);
		wear = 0.003;
		if (style == 1) {
			// Basket weave: two short bricks alternate with a rotated pair.
			vec2 block = floor(uv/0.24);
			if (mod(block.x+block.y,2.0)>0.5) uv = uv.yx;
			stagger = 0.0;
			tint = vec3(0.84,0.71,0.65);
		} else if (style == 2) {
			uv = uv.yx;
			size = vec2(0.26,0.09);
			stagger = 0.0;
			tint = vec3(0.63,0.73,0.84);
		} else if (style == 3) {
			uv = vec2(uv.x+uv.y,uv.y-uv.x)*0.707107;
			size = vec2(0.28,0.14);
			tint = vec3(1.14,1.31,1.09);
		} else if (style == 4) {
			size = vec2(0.32,0.11);
			stagger = 0.333333;
			tint = vec3(0.76,0.86,1.08);
		}
	} else if (style == 1) {
		size = vec2(0.27,0.19);
		tint = vec3(0.73,0.79,0.89);
	} else if (style == 2) {
		size = vec2(0.56,0.23);
		tint = vec3(0.52,0.65,0.78);
		wear = 0.005;
	} else if (style == 3) {
		size = vec2(0.9);
		tint = vec3(1.27,1.19,1.05);
		stagger = 0.0;
		wear = 0.006;
	} else if (style == 4) {
		size = vec2(0.38,0.38);
		tint = vec3(0.67,0.68,0.79);
		wear = 0.009;
	}
	if (reclaimed) {
		tint *= vec3(0.76,0.85,0.91);
		size *= vec2(0.79,1.15);
		wear *= 1.55;
		stagger = 0.25;
	}
	vec2 grid = (uv + wear*(vec2(grain,grit)-0.5))/size;
	grid.x += fract(floor(grid.y)*stagger);
	vec2 cell = floor(grid);
	vec3 h = fract(vec3(cell.xyx)*vec3(0.1031,0.11369,0.13787));
	h += dot(h,h.yzx+19.19);
	float batch = fract((h.x+h.y)*h.z);
	vec2 edge = (0.5-abs(fract(grid)-0.5))*size;
	float radius = brick ? 0.007 : 0.022;
	float distance_in = radius-length(max(vec2(radius)-edge,vec2(0.0)));
	float bevel = smoothstep(0.001,radius+wear*grit,distance_in);
	float mortar = smoothstep(0.001,0.006+wear*grit,distance_in);
	float chips = smoothstep(0.64,0.80,grit);
	float pit = smoothstep(0.63,0.81,grit+0.08*batch);
	float inclusion = abs(0.66*grain+0.34*grit-0.38-0.18*batch);
	float vein = 1.0-smoothstep(0.008,0.039,inclusion);
	float broken = (1.0-smoothstep(0.003,0.026,distance_in))*pit;
	mortar *= 1.0-0.82*broken;
	float pores = 0.53+0.48*grain+0.32*grit-0.21*chips;
	pores += (brick ? -0.15*pit : 0.22*vein)-0.18*broken;
	relief += fade*(0.00044*vein-0.0009*pit-0.0025*broken);
	vec3 block = colour*tint*pores*(0.81+0.37*batch);
	// Sedimentary layers stop at mortar joints and change dip per block.
	float bed = (uv.y+(batch-0.5)*0.58*uv.x)*95.0+grain*6.7+grit*1.2+batch*11.0;
	float band = sin(bed)*(1.0-smoothstep(1.1,3.05,fwidth(bed)));
	float seam = smoothstep(0.49,0.95,band)*smoothstep(0.31,0.64,grain);
	float mineral = (brick ? 0.0 : 1.0)*mortar;
	block *= 1.0+mineral*(vec3(0.20,0.16,0.095)*seam+0.067*band-0.16*pit);
	relief += fade*mineral*(0.00052*seam-0.0014*pit);
	vec3 joint = brick ? vec3(0.27,0.206,0.146) : vec3(0.108,0.098,0.082);
	joint *= 0.63+0.64*grit;
	colour = mix(colour*tint*0.88,mix(joint,block,mortar),fade);
	relief += fade*((brick ? 0.004 : 0.008)*bevel+0.003*grain-0.002*chips);
	rough = 0.96-0.12*bevel+0.035*grit-0.12*mineral*seam;
}
