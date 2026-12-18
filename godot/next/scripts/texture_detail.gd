@tool
extends StandardMaterial3D
## Store paths, never a full-resolution texture dependency on an imported mesh.
## Profiles are evaluated on load. Moving the camera only changes hardware mips.
const LIMITS := {
	"economy": {"animal":1024,"king":1024,"ground":512},
	"balanced": {"animal":1024,"king":2048,"ground":1024},
	"high": {"animal":2048,"king":2048,"ground":1024},
}
const SLOTS := ["albedo_texture","normal_texture","roughness_texture","ao_texture","metallic_texture"]

static func select_profile(model: String, mobile: bool, override_name: String) -> String:
	if LIMITS.has(override_name): return override_name
	if not mobile: return "high"
	# Unlisted phones, including both iPhone 8 models, use the smallest set.
	var name := model.to_lower().strip_edges()
	if name.begins_with("sm-s916") or name=="galaxy s23+": return "high"
	if name.begins_with("sm-g973") or name=="galaxy s10": return "balanced"
	return "economy"

static func profile() -> String:
	var preset := OS.get_environment("IRONCLAD_TEXTURE_PROFILE").to_lower()
	for key in LIMITS:
		if OS.has_feature("textures_"+key): preset=key
	return select_profile(OS.get_model_name(),OS.has_feature("mobile"),preset)

static func edge_for(path: String, category: String, requested: String, mobile: bool) -> int:
	# Spend mobile bandwidth on the visible scale, hair and feather relief.
	if category=="king" and mobile and path.ends_with("_rough.png"): return 1024
	return int(LIMITS[requested][category])

static func choose(path: String, category: String, requested: String) -> String:
	var size := edge_for(path,category,requested,OS.has_feature("mobile"))
	var master := 1024 if category=="ground" else 2048
	if size >= master: return path
	var reduced := path.get_base_dir().path_join("maps_%d"%size).path_join(path.get_file())
	return reduced if ResourceLoader.exists(reduced) else path

@export_storage var binding: Dictionary:
	set(value):
		binding = value
		if value.is_empty(): return
		var selected := profile()
		for slot in value.maps:
			if slot in SLOTS:
				set(slot,load(choose(value.maps[slot],value.category,selected)))

func _validate_property(property: Dictionary) -> void:
	if property.name in SLOTS:
		property.usage &= ~PROPERTY_USAGE_STORAGE
