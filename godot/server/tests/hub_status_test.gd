extends SceneTree

# Server status: population from world-network when it runs, uptime, and the maintenance notice
# (staff only, checked, saved, cleared, and "maintenance" once its time has come).
# Run: godot --headless --path godot/server --script tests/hub_status_test.gd

const ItemsTest := preload("res://tests/items_test.gd")
const Status := preload("res://modules/server-status/server.gd")

var failures := 0


class FullStore:
	extends "res://tests/items_test.gd".FakeStore
	var full := false

	func write_document(key: String, value: Dictionary) -> bool:
		return false if full else super(key, value)


class FakeWorld:
	func population() -> Dictionary:
		return {"total": 3, "worlds": {"Eternal": 2, "Seasonal": 1}, "max": 200}


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func context(viewer: String, permissions: Array = []) -> Dictionary:
	return {"viewer": viewer, "friends": [], "permissions": permissions, "rate": func(_key, _count, _window): return true}


func _init() -> void:
	var services := ItemsTest.FakeServices.new()
	var store := FullStore.new()
	var status := Status.new()
	check(status.module_start({"id": "server-status", "services": services, "config": {}, "documents": store}) == true, "starts without world-network")
	var summary: Dictionary = status.handle("GET", "/v1/status/summary", {}, context("ann"))["body"]
	check(summary["ok"] and summary["status"] == "online" and summary["maintenance"] == null and not summary.has("population"), "no population without the world")
	services.services["world.players"] = FakeWorld.new()
	summary = status.handle("GET", "/v1/status/summary", {}, context("ann"))["body"]
	check(summary["population"]["total"] == 3 and summary["population"]["worlds"]["Seasonal"] == 1, "population per game version")
	var later := Time.get_unix_time_from_system() + 3600
	check(status.handle("POST", "/v1/status/maintenance", {"message": "Patch"}, context("ann", ["content.moderate"]))["code"] == 403, "only server staff post notices")
	var staff := context("root", ["server.manage"])
	check(status.handle("POST", "/v1/status/maintenance", {"message": "Patch 0.5 tonight", "starts_at": later}, staff)["code"] == 200, "staff post a notice")
	summary = status.handle("GET", "/v1/status/summary", {}, context("ann"))["body"]
	check(summary["maintenance"]["message"] == "Patch 0.5 tonight" and summary["status"] == "online", "a coming notice is shown while still online")
	for bad: Dictionary in [{"message": ""}, {"message": "x".repeat(201)}, {"message": "Bad\u202e"}, {"message": "ok", "starts_at": "soon"}, {"message": "ok", "starts_at": later + 90 * 86400}, {"message": 5}]:
		check(status.handle("POST", "/v1/status/maintenance", bad, staff)["code"] == 400, "bad notices are refused: %s" % str(bad).left(40))
	# Saved: a restart keeps the notice.
	var again := Status.new()
	again.module_start({"id": "server-status", "services": services, "config": {}, "documents": store})
	check(again.handle("GET", "/v1/status/summary", {}, context("ann"))["body"]["maintenance"]["message"] == "Patch 0.5 tonight", "the notice survives a restart")
	again.handle("POST", "/v1/status/maintenance", {"message": "Down now"}, staff)
	check(again.handle("GET", "/v1/status/summary", {}, context("ann"))["body"]["status"] == "maintenance", "status is maintenance once it starts")
	check(again.handle("POST", "/v1/status/maintenance", {"clear": true}, staff)["code"] == 200 and again.handle("GET", "/v1/status/summary", {}, context("ann"))["body"]["maintenance"] == null, "staff clear the notice")
	check(again.handle("GET", "/v1/status/other", {}, context("ann"))["code"] == 404, "unknown routes")
	store.full = true
	check(again.handle("POST", "/v1/status/maintenance", {"message": "x"}, staff)["code"] == 503 and again.handle("GET", "/v1/status/summary", {}, context("ann"))["body"]["maintenance"] == null, "a failed save changes nothing")
	print("status test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
