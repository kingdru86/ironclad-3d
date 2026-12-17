extends SceneTree

# Used by tools/test_tls_http.py (not a *_test.gd, so the plain suite skips it).
# Env: TLS_PROBE_URL=https://localhost:PORT  TLS_PROBE_CA=/path/ca.pem  (optional)
func _initialize(): call_deferred("run")

func run():
	var service=load("res://scripts/remote_auth_service.gd").new()
	root.add_child(service)
	service.api_url=OS.get_environment("TLS_PROBE_URL")
	var ca=OS.get_environment("TLS_PROBE_CA")
	if ca!="": ProjectSettings.set_setting("ironclad/tls_ca_path",ca)
	service.request_register("probe_"+str(randi()%100000),"Probe-password-123")
	var result:Dictionary=await service.completed
	print("PROBE ok=",result.get("ok",false)," message=",result.get("message",""))
	quit(0 if result.get("ok",false) else 3)
