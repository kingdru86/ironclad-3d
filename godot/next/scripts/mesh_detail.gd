extends RefCounted
## Shared authoring and runtime targets. Dimensions are in metres, coverage in pixels.
static var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/mesh_budgets.json"))

static func profile(size_m: float, category := "") -> String:
	if settings.triangles.has(category): return category
	for band in settings.size_bands_m:
		if size_m<float(band[0]): return str(band[1])
	return "large"

static func minimum() -> int:
	return clampi(int(settings.mobile_minimum),0,4) if OS.has_feature("mobile") else 0

static func tier(pixels: float, current: int, limit: int, category: String) -> int:
	var edges: Array = settings.get(category+"_pixel_thresholds",settings.pixel_thresholds)
	var margin := float(settings.hysteresis)
	var result := clampi(current,limit,4)
	while result>limit and pixels>float(edges[result-1])*(1+margin):
		result-=1
	while result<4 and pixels<float(edges[result])*(1-margin):
		result+=1
	return result

static func coverage(camera: Camera3D, transform: Transform3D, bounds: AABB) -> float:
	var view := camera.get_camera_transform()
	var box := view.affine_inverse()*transform*bounds
	if box.position.z>=0.0: return 0.0
	if box.end.z>=-camera.near: return INF
	var rect := Rect2()
	for i in 8:
		var p := camera.unproject_position(view*box.get_endpoint(i))
		rect = Rect2(p,Vector2.ZERO) if i==0 else rect.expand(p)
	return maxf(rect.size.x,rect.size.y)

static func imported(root: Node3D, category: String):
	# Imported rigs retain Godot's native screen-error LODs and their skin.
	var targets: Array = settings.triangles[category]
	for mesh in root.find_children("*","MeshInstance3D",true,false):
		var triangles := 0
		for surface in mesh.mesh.get_surface_count():
			triangles += mesh.mesh.surface_get_array_index_len(surface)/3
		mesh.lod_bias = clampf(sqrt(float(targets[minimum()])/maxi(triangles,1)),0.25,2.0)
