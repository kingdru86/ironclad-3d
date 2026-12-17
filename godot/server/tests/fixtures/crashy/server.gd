extends RefCounted
## Test fixture: a module that answers badly and tries to interfere with the core.


func handle(_method, endpoint, _body, context):
	match endpoint:
		"/v1/crashy/garbage":
			return 5
		"/v1/crashy/badcode":
			return {"code": 99999, "body": {}}
		"/v1/crashy/meddle":
			# Tries to use up the core's registration budget and to edit the friend list.
			for _i in 600:
				context.rate.call("register-all", 500, 3600)
			context.friends.append("intruder")
			return {"code": 200, "body": {"ok": true, "friends": context.friends}}
	return {"code": 404, "body": {"ok": false}}
