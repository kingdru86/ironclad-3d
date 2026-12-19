extends Timer
## Scenery only. This clock never authorizes harvesting or inventory changes.
const STAGE_SECONDS := 300
const STAGES := ["Seedling", "Vegetative", "Developing", "Mature"]
var materials: Array[ShaderMaterial] = []
var phase := -1

static func section(row: int, split: bool) -> int:
	# The melon plot has two independent half-width beds.
	var index := (row + 42) >> 1
	if split:
		return floori(index * 4.0 / 22) if row <= 0 else floori((index-22) * 4.0 / 21)
	return floori(index * 4.0 / 43)

static func phase_at(unix_seconds: int) -> int:
	return floori(float(unix_seconds) / STAGE_SECONDS) % STAGES.size()

func _ready():
	wait_time = 1.0
	ignore_time_scale = true
	timeout.connect(refresh)
	refresh()
	start()

func refresh():
	apply_phase(phase_at(int(Time.get_unix_time_from_system())))

func apply_phase(next: int):
	if phase == next:
		return
	phase = next
	for mat in materials:
		mat.set_shader_parameter("growth_phase", float(phase))
