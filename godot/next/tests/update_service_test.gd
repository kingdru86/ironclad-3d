extends SceneTree

const UpdateServiceType=preload("res://scripts/update_service.gd")

func _initialize():
	_run()

func _run():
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
	root.add_child(service)
	await process_frame
	# Every step is reported, and the screen's view follows it and lets go when it is removed.
	var view=service.make_status_view(Color.WHITE)
	root.add_child(view)
	var label:Label=view.get_child(0)
	var bar:=view.get_child(1) as ProgressBar
	service._say("Looking for updates…")
	assert(label.text=="Looking for updates…" and not bar.visible)
	service.working=true
	service._progress(0.42)
	assert(bar.visible and is_equal_approx(bar.value,0.42))
	service._progress(-1.0)
	assert(not bar.visible)
	service._fail("Content package download failed (404).")
	assert(label.text.begins_with("Content package download failed") and not service.working)
	var reopened=service.make_status_view(Color.WHITE)
	assert(reopened.get_child(0).text==service.last_status)
	reopened.free()
	view.free()
	service._say("after the screen closed")
	# The download is checked from the file in pieces and matches a one-shot hash.
	var path="user://update_test.bin"
	var data=PackedByteArray()
	data.resize(service.HASH_CHUNK*2+123)
	for i in data.size():
		data[i]=i%251
	var file=FileAccess.open(path,FileAccess.WRITE)
	file.store_buffer(data)
	file.close()
	var expected=service._sha256(data)
	var got:String=await service._sha256_of_file(path)
	assert(got==expected,"piecewise hash differs: "+got)
	assert(await service._sha256_of_file("user://missing.bin")=="")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	# Installing: a good file is verified, moved into place and recorded; a bad one is deleted and reported.
	service.development_mode=false
	service.working=true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(service.DOWNLOAD_DIR))
	var pack:String=service._pack_path("9.9.9")
	var part=FileAccess.open(pack+".part",FileAccess.WRITE)
	part.store_buffer(data)
	part.close()
	service.manifest={"version":"9.9.9","sha256":"0".repeat(64)}
	await service._install_downloaded(pack,"9.9.9")
	assert(not FileAccess.file_exists(pack+".part") and not FileAccess.file_exists(pack),"a bad file is deleted")
	assert(service.last_status.begins_with("Content package verification failed") and not service.working)
	part=FileAccess.open(pack+".part",FileAccess.WRITE)
	part.store_buffer(data)
	part.close()
	service.manifest={"version":"9.9.9","sha256":expected}
	var applied:=[]
	service.update_applied.connect(func(version): applied.append(version))
	var saved_cfg:=FileAccess.file_exists(service.VERSION_PREFS)
	await service._install_downloaded(pack,"9.9.9")
	assert(applied==["9.9.9"] and FileAccess.file_exists(pack),"a good file is installed")
	assert(service.last_status.begins_with("Update 9.9.9"),service.last_status)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pack))
	if not saved_cfg:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(service.VERSION_PREFS))
	# A second press while one check is running does nothing new.
	service.working=true
	service.check_for_updates()
	assert(service.last_status.begins_with("Already working"))
	print("Content update service contract OK")
	quit()
