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
	# A version may only be digits and dots, because it becomes part of a file name.
	assert(service._valid_version("0.2.41") and service._valid_version("v1.0"))
	assert(not service._valid_version("../../evil") and not service._valid_version("1.0/x") and not service._valid_version(""))
	# The configured manifest is asked first, then the account server's own manifest.
	ProjectSettings.set_setting("ironclad/update_manifest_url","https://example.invalid/update.json")
	service.server_url="http://127.0.0.1:1/"
	var asked: Array = service.manifest_candidates()
	assert(asked==["https://example.invalid/update.json","http://127.0.0.1:1/v1/updates/manifest"],str(asked))
	ProjectSettings.set_setting("ironclad/update_manifest_url","")
	assert(service.manifest_candidates()==[service.DEFAULT_MANIFEST_URL,"http://127.0.0.1:1/v1/updates/manifest"],"a build without the setting still asks the release address first")
	assert(service._short_address("https://github.com/a/b/update.json?cache=5")=="github.com/a/b/update.json")
	print("Content update service contract OK")
	quit()
