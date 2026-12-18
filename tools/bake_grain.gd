extends SceneTree
## Offline linear height mask for Foundry West. Run from the repository root with
## godot --headless --path godot/next --script "$PWD/tools/bake_grain.gd"
const EDGE := 256
const OUT := "res://modules/foundry-west/grain.png"

func band(seed_value: int, frequency: float, octaves: int) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	return noise.get_seamless_image(EDGE, EDGE)

func _initialize():
	# Keep the original broad field for road shoulders, wet patches and clouds.
	# Subtract a local mean from the fine bands so they dissolve in distant mips.
	var field := band(0, 0.075, 5)
	var chips := band(817, 0.135, 2)
	var pores := band(119, 0.325, 2)
	var cuts := Image.create(EDGE, EDGE, false, Image.FORMAT_L8)
	for y in EDGE:
		for x in EDGE:
			var c := chips.get_pixel(x,y).r
			var p := pores.get_pixel(x,y).r
			var lip := smoothstep(0.04,0.25,absf(c-0.52))
			var edge := smoothstep(0.56,0.85,p)
			var v := 0.51 + 0.34*(c-0.5) + 0.38*(lip-0.6) - 0.3*edge
			cuts.set_pixel(x,y,Color(v,v,v))
	for y in EDGE:
		for x in EDGE:
			var broad := field.get_pixel(x,y).r
			var mean := 0.0
			for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				mean += cuts.get_pixel(posmod(x+2*step.x,EDGE),posmod(y+2*step.y,EDGE)).r*0.25
			var grain := cuts.get_pixel(x,y).r-mean
			var value := clampf(broad + 0.29*grain,0.0,1.0)
			field.set_pixel(x,y,Color(value,value,value))
	quit(field.save_png(OUT))
