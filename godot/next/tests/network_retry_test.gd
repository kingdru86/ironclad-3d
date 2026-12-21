extends SceneTree
## Which failed requests are tried again: only reads, only connection failures, a limited number of times.

const Service = preload("res://scripts/remote_auth_service.gd")
var failures := 0


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _initialize() -> void:
	check(Service.should_retry(HTTPClient.METHOD_GET, HTTPRequest.RESULT_CANT_CONNECT, 0), "a read that could not connect is retried")
	check(Service.should_retry(HTTPClient.METHOD_GET, HTTPRequest.RESULT_TIMEOUT, 1), "a read that timed out is retried a second time")
	check(not Service.should_retry(HTTPClient.METHOD_GET, HTTPRequest.RESULT_TIMEOUT, 2), "retries stop after two")
	check(not Service.should_retry(HTTPClient.METHOD_POST, HTTPRequest.RESULT_CANT_CONNECT, 0), "a write is never retried (it may have happened)")
	check(not Service.should_retry(HTTPClient.METHOD_GET, HTTPRequest.RESULT_SUCCESS, 0), "a reply from the server is not retried")
	check(not Service.should_retry(HTTPClient.METHOD_GET, HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED, 0), "other failures are not retried")
	print("Network retry: %d failures" % failures)
	quit(1 if failures > 0 else 0)
