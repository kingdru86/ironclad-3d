extends SceneTree

const AdminServiceType=preload("res://scripts/admin_service.gd")

func _initialize():
	var admin=AdminServiceType.new()
	var changed=[false]
	admin.audit_event.connect(func(_entry): changed[0]=true)
	admin.register_command("server.status","server.read",func(_payload): return {"ok":true,"online":true})
	admin.register_command("server.stop","server.control",func(_payload): return {"ok":true})
	assert(admin.issue_session("owner-1","owner","abcdefghijklmnopqrstuvwxyz123456"))
	assert(admin.execute("abcdefghijklmnopqrstuvwxyz123456","server.status").ok)
	assert(admin.execute("abcdefghijklmnopqrstuvwxyz123456","server.stop").ok)
	assert(changed[0])
	admin.revoke_session("abcdefghijklmnopqrstuvwxyz123456")
	assert(not admin.execute("abcdefghijklmnopqrstuvwxyz123456","server.status").ok)
	print("Admin permission contract OK")
	quit()
