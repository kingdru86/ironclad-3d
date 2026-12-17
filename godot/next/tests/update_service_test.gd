extends SceneTree

const UpdateServiceType=preload("res://scripts/update_service.gd")

func _initialize():
	var service=UpdateServiceType.new()
	assert(service._is_newer("0.1.1","0.1.0"))
	assert(service._is_newer("1.0.0","0.9.9"))
	assert(not service._is_newer("0.1.0","0.1.0"))
	assert(not service._is_newer("0.0.9","0.1.0"))
	assert(service._valid_manifest({"product":"ironclad-new-world","version":"0.1.1","content_url":"https://example.invalid/content.pck","sha256":"abc"}))
	assert(not service._valid_manifest({"product":"other","version":"0.1.1","content_url":"x","sha256":"abc"}))
	service.development_mode=true
	assert(service.development_mode)
	print("Content update service contract OK")
	quit()
