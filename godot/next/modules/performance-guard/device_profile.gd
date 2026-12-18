extends RefCounted
## Which class of device the game is running on: "LOW", "MID" or "ULTRA". Shared by the
## performance-guard family so every part sizes its work for the same device.
##
##   LOW   - legacy phones (an iPhone 8 or older, and anything with less than `mid_ram_mb` of
##           memory or a low-end GPU). The oldest phones the game supports.
##   MID   - phones such as the Galaxy S10 and most tablets.
##   ULTRA - high-memory tablets and PCs.
## PCs and tablets need only 4 cores for ULTRA; phones need `min_cores_for_ultra`.
## When the platform does not report its memory the device counts as MID, not LOW.

const ULTRA_RAM_MB := 7000
const MID_RAM_MB := 4500
const MIN_CPU_CORES_FOR_ULTRA := 6
## Parts of GPU names that mark a low-end graphics chip (compared in lower case).
const LOW_END_GPUS: Array[String] = ["mali-g5", "mali-g3", "adreno 5", "adreno 61", "powervr"]


## The profile for a device. `ram_mb` is -1 when unknown.
static func profile_for(ram_mb: int, cpu_cores: int, gpu: String, is_mobile: bool,
		mid_ram_mb: int = MID_RAM_MB, ultra_ram_mb: int = ULTRA_RAM_MB,
		min_cores_for_ultra: int = MIN_CPU_CORES_FOR_ULTRA) -> String:
	var low_end_gpu := is_low_end_gpu(gpu)
	if ram_mb < 0:
		return "LOW" if low_end_gpu else "MID"
	if low_end_gpu or ram_mb < mid_ram_mb:
		return "LOW"
	var needed_cores := min_cores_for_ultra if is_mobile else 4
	if ram_mb >= ultra_ram_mb and cpu_cores >= needed_cores:
		return "ULTRA"
	return "MID"


## True when the GPU name belongs to a low-end graphics chip.
static func is_low_end_gpu(gpu: String) -> bool:
	var gpu_name := gpu.to_lower()
	for marker in LOW_END_GPUS:
		if marker in gpu_name:
			return true
	return false


## This device's memory in MB, or -1 when the platform does not report it.
static func physical_ram_mb() -> int:
	var physical_bytes := int(OS.get_memory_info().get("physical", -1))
	return physical_bytes / (1024 * 1024) if physical_bytes > 0 else -1


## Reads this device's memory, processor count and GPU name and returns its profile.
static func detect(mid_ram_mb: int = MID_RAM_MB, ultra_ram_mb: int = ULTRA_RAM_MB,
		min_cores_for_ultra: int = MIN_CPU_CORES_FOR_ULTRA) -> String:
	return profile_for(physical_ram_mb(), OS.get_processor_count(), RenderingServer.get_video_adapter_name(),
		OS.has_feature("mobile"), mid_ram_mb, ultra_ram_mb, min_cores_for_ultra)
