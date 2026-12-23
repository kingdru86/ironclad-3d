extends Node
## One shadow map follows the sun by day and soft moonlight by night.
const CYCLE_SECONDS := 1440.0
var hour := 10.0
var sun: DirectionalLight3D
var sky_env: Environment
## True to use the phone shadow settings on any device (tests and measurements).
var mobile := false

func bind(source: DirectionalLight3D, env: Environment):
	sun = source
	sky_env = env
	sun.shadow_enabled = true
	# Phones draw one shadow pass over a shorter distance; computers get two splits.
	var phone := mobile or OS.has_feature("mobile")
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if phone else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 34.0 if phone else 48.0
	sun.directional_shadow_split_1 = 0.29
	sun.directional_shadow_blend_splits = true
	sun.shadow_normal_bias = 0.58
	sun.shadow_bias = 0.042
	set_hour(hour)

func _process(delta):
	if is_instance_valid(sun):
		set_hour(hour+delta*24.0/CYCLE_SECONDS)

func set_hour(value: float):
	hour = fposmod(value,24.0)
	var phase := (hour-6.0)*TAU/24.0
	var altitude := sin(phase)
	var day := smoothstep(-0.15,0.16,altitude)
	var noon := smoothstep(0.03,0.8,altitude)
	var twilight := smoothstep(0.0,0.15,absf(altitude))
	var arc := fposmod(phase,PI)
	sun.rotation = Vector3(-deg_to_rad(5.0+57.0*absf(altitude)),arc-PI/2,0)
	sun.light_color = Color("acc8ff") if altitude<0.0 else Color("ffb072").lerp(Color("fff9ef"),noon)
	sun.light_energy = twilight*(0.26 if altitude<0.0 else 0.77+0.37*noon)
	sky_env.ambient_light_energy = lerpf(0.31,0.46,day)
	sky_env.ambient_light_color = Color("99b1dc").lerp(Color("dae6ff"),day)
	sky_env.fog_light_color = Color("16243b").lerp(Color("efb890").lerp(Color("8db7c7"),noon),day)
	sky_env.sky.sky_material.set_shader_parameter("daylight",day)
	sky_env.sky.sky_material.set_shader_parameter("noon",noon)
	sky_env.sky.sky_material.set_shader_parameter("disc",twilight)
