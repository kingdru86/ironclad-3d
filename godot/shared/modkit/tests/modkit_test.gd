extends SceneTree
## Unit tests for the module kernel. Run from either project:
##   godot --headless --path godot/server --script modkit/tests/modkit_test.gd

const Semver := preload("res://modkit/semver.gd")
const Manifest := preload("res://modkit/manifest.gd")
const Host := preload("res://modkit/host.gd")
const StateStore := preload("res://modkit/state_store.gd")

var failures: int = 0
var checks: int = 0
var log_lines: Array = []


class Provider:
	extends RefCounted
	var log: Array
	var label: String
	var fail_start: bool = false
	var fail_migration: String = ""
	var service: RefCounted = RefCounted.new()
	var heard: Array = []

	func module_migrate(step: String, _context: Dictionary) -> Variant:
		if step == fail_migration:
			return "boom"
		log.append("%s:migrate:%s" % [label, step])
		return true

	func module_start(context: Dictionary) -> Variant:
		if fail_start:
			return {"ok": false, "error": "cannot start"}
		log.append("%s:start" % label)
		for name in context["manifest"]["provides"]:
			context["services"].register(label, name, service)
		context["events"].subscribe(label, "game.*", func(topic: String, _p: Dictionary) -> void: heard.append(topic))
		return true

	func module_stop(_context: Dictionary) -> void:
		log.append("%s:stop" % label)


var providers: Dictionary = {}


func _init() -> void:
	for name in ["switch_state.json", "migration_state.json"]:
		DirAccess.remove_absolute(OS.get_environment("AUTH_TEST_DIR").path_join(name))
	test_semver()
	test_manifest()
	test_events_and_services()
	test_lifecycle()
	test_resolution_failures()
	test_operator_switches()
	test_remove_and_restore()
	test_migrations_and_state()
	test_remote_compatibility()
	print("modkit: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func make_host(store: StateStore = null) -> Host:
	var host := Host.new("server", 1, store)
	host.loader = func(manifest: Dictionary) -> Object:
		var provider := Provider.new()
		provider.log = log_lines
		provider.label = manifest["id"]
		providers[manifest["id"]] = provider
		return provider
	return host


func module(id: String, extra: Dictionary = {}) -> Dictionary:
	var raw: Dictionary = {"id": id, "version": "1.0.0", "entrypoint": "res://x.gd"}
	raw.merge(extra, true)
	return raw


func test_semver() -> void:
	check(Semver.is_valid("1.2.3") and not Semver.is_valid("1.2") and not Semver.is_valid("a.b.c"), "semver parse")
	check(not Semver.is_valid(5) and not Semver.is_valid("1.2.3.4") and not Semver.is_valid("1..3"), "semver rejects junk")
	check(Semver.compare("1.10.0", "1.9.9") == 1 and Semver.compare("2.0.0", "10.0.0") == -1, "semver compares numerically")
	check(Semver.satisfies("1.4.0", "^1.2.0") and not Semver.satisfies("2.0.0", "^1.2.0"), "caret range")
	check(Semver.satisfies("1.2.9", "~1.2.0") and not Semver.satisfies("1.3.0", "~1.2.0"), "tilde range")
	check(Semver.satisfies("1.5.0", ">=1.0.0,<2.0.0") and not Semver.satisfies("2.0.0", ">=1.0.0,<2.0.0"), "combined range")
	check(Semver.satisfies("0.0.1", "*") and Semver.satisfies("1.0.0", "1.0.0"), "wildcard and exact")
	check(not Semver.satisfies("1.0.0", "bogus") and not Semver.satisfies("bad", "*"), "invalid inputs never match")


func test_manifest() -> void:
	var legacy_client: Dictionary = Manifest.normalize({
		"id": "profile-media", "version": "1.0.0", "core_api_min": 1, "core_api_max": 1,
		"dependencies": ["core-auth"], "client_entrypoint": "res://modules/a.gd", "server_entrypoint": "",
	}, "client")
	check(legacy_client["ok"] and legacy_client["manifest"]["requires"] == {"core-auth": "*"}, "legacy client dependencies map to requires")
	check(legacy_client["manifest"]["entrypoint"] == "res://modules/a.gd", "legacy client entrypoint")
	var legacy_server: Dictionary = Manifest.normalize({
		"id": "profile-media", "version": "1.0.0", "core_api": 1, "entrypoint": "server.gd",
		"route_prefix": "/v1/media/", "max_request_bytes": 1000000,
	}, "server")
	check(not legacy_server["ok"], "relative server entrypoints are rejected (must be res://)")
	var modern: Dictionary = Manifest.normalize({
		"id": "friends", "version": "2.1.0", "core_api": {"min": 1, "max": 2},
		"requires": {"accounts": ">=1.0.0"}, "provides": ["friends.graph"],
		"config": {"defaults": {"limit": 100}, "schema": {"limit": "int"}},
		"routes": {"prefix": "/v1/friends/", "max_request_bytes": 100000},
	}, "server")
	check(modern["ok"] and modern["manifest"]["routes"]["prefix"] == "/v1/friends/", "v2 manifest parses")
	for bad in [
		{"id": "Bad Id", "version": "1.0.0"},
		{"id": "ok-id", "version": "1"},
		{"id": "ok-id", "version": "1.0.0", "requires": {"x": "nonsense"}},
		{"id": "ok-id", "version": "1.0.0", "requires": {"ok-id": "*"}},
		{"id": "ok-id", "version": "1.0.0", "core_api": {"min": 3, "max": 1}},
		{"id": "ok-id", "version": "1.0.0", "entrypoint": "res://../../etc"},
		{"id": "ok-id", "version": "1.0.0", "routes": {"prefix": "/admin/"}},
		{"id": "ok-id", "version": "1.0.0", "migrations": ["../x"]},
		{"id": "ok-id", "version": "1.0.0", "config": {"schema": {"a": "weird"}}},
	]:
		check(not Manifest.normalize(bad, "server")["ok"], "rejects " + JSON.stringify(bad))
	check(not Manifest.normalize("text", "server")["ok"] and not Manifest.normalize(null, "server")["ok"], "non-object manifest")


func test_events_and_services() -> void:
	var host := make_host()
	var heard: Array = []
	check(host.events.subscribe("a", "x.*", func(topic: String, _p: Dictionary) -> void: heard.append(topic)), "subscribe wildcard")
	host.events.subscribe("b", "x.one", func(topic: String, _p: Dictionary) -> void: heard.append("b:" + topic))
	check(host.events.publish("x.one") == 2 and host.events.publish("x.two") == 1, "topic matching")
	check(host.events.publish("y.one") == 0 and host.events.publish("BAD") == 0, "no match and invalid topic")
	check(not host.events.subscribe("a", "bad pattern*", func(_t, _p) -> void: pass), "bad pattern refused")
	host.events.unsubscribe_owner("a")
	check(host.events.publish("x.two") == 0 and host.events.subscriber_count() == 1, "owner cleanup")
	var thing := RefCounted.new()
	check(host.services.register("m", "thing.main", thing) and not host.services.register("n", "thing.main", thing), "one provider per service")
	check(host.services.get_service("thing.main") == thing and host.services.get_service("nope") == null, "lookup and absence")
	host.services.unregister_owner("m")
	check(not host.services.has_service("thing.main"), "services removed with owner")


func test_lifecycle() -> void:
	log_lines.clear()
	var host := make_host()
	host.register(module("base", {"provides": ["base.api"]}))
	host.register(module("feature", {"requires": {"base": "^1.0.0"}, "uses": ["base.api"]}))
	host.enable_all()
	check(host.is_enabled("base") and host.is_enabled("feature"), "both enabled")
	check(log_lines.find("base:start") < log_lines.find("feature:start"), "dependencies start first")
	check(host.services.has_service("base.api"), "declared service registered")
	check(host.events.publish("game.tick") == 2, "modules subscribed through context")
	host.disable("base")
	check(host.state_of("base") == "disabled" and host.state_of("feature") == "blocked", "disable blocks dependents only")
	check(not host.services.has_service("base.api") and host.events.publish("game.tick") == 0, "disable removes services and events")
	check(log_lines.has("feature:stop") and log_lines.has("base:stop"), "stop hooks ran")
	host.enable("base")
	check(host.is_enabled("base") and host.is_enabled("feature"), "re-enable restores dependents")
	host.shutdown()


func test_resolution_failures() -> void:
	var host := make_host()
	host.register(module("needs-missing", {"requires": {"ghost": "*"}}))
	host.register(module("old-dep", {"version": "1.0.0"}))
	host.register(module("wants-new", {"requires": {"old-dep": ">=2.0.0"}}))
	host.register(module("future", {"core_api": {"min": 2, "max": 3}}))
	host.register(module("cycle-a", {"requires": {"cycle-b": "*"}}))
	host.register(module("cycle-b", {"requires": {"cycle-a": "*"}}))
	host.register(module("crash"))
	providers.clear()
	host.register(module("after-crash", {"requires": {"crash": "*"}}))
	host.register(module("healthy"))
	host.register(module("bad config", {}))
	host.register(module("rival-a", {"conflicts": ["rival-b"]}))
	host.register(module("rival-b"))
	host.register(module("tuned", {"config": {"defaults": {"n": 1}, "schema": {"n": "int"}}}))
	host.config_overrides = {"tuned": {"n": "text"}}
	var crash_loader: Callable = host.loader
	host.loader = func(manifest: Dictionary) -> Object:
		var provider: Object = crash_loader.call(manifest)
		if manifest["id"] == "crash":
			provider.fail_start = true
		return provider
	host.enable_all()
	check(host.state_of("needs-missing") == "blocked" and "ghost" in host.reason_of("needs-missing"), "missing dependency blocks")
	check(host.state_of("wants-new") == "blocked" and "found 1.0.0" in host.reason_of("wants-new"), "version range blocks")
	check(host.state_of("future") == "blocked" and "core API" in host.reason_of("future"), "core api range blocks")
	check(host.state_of("cycle-a") == "blocked" and host.state_of("cycle-b") == "blocked", "cycles blocked, not looping")
	check(host.state_of("crash") == "failed" and host.state_of("after-crash") == "blocked", "failure blocks only dependents")
	check(host.is_enabled("healthy") and host.is_enabled("old-dep"), "unrelated modules still run")
	var failed_labels: Array = host.ids().filter(func(label: String) -> bool: return host.state_of(label) == "failed" and label.begins_with("invalid-"))
	check(failed_labels.size() == 1, "invalid manifest recorded as failed without crashing")
	check(not (host.is_enabled("rival-a") and host.is_enabled("rival-b")), "conflicting modules never both run")
	check(host.state_of("tuned") == "failed" and "setting 'n'" in host.reason_of("tuned"), "invalid config fails only that module")
	check(not host.register(module("healthy"))["ok"], "duplicate id refused")
	host.shutdown()


func test_operator_switches() -> void:
	var path: String = OS.get_environment("AUTH_TEST_DIR").path_join("switch_state.json")
	var host := make_host(StateStore.new(path))
	host.register(module("solo"))
	host.enable_all()
	host.disable("solo")
	var restarted := make_host(StateStore.new(path))
	restarted.register(module("solo"))
	restarted.enable_all()
	check(restarted.state_of("solo") == "disabled", "disabled state survives restart")
	restarted.enable("solo")
	check(restarted.is_enabled("solo"), "operator can enable again")
	check(not restarted.disable("ghost") and not restarted.enable("ghost"), "unknown ids refused")


func test_remove_and_restore() -> void:
	log_lines.clear()
	var host := make_host()
	host.register(module("core-thing", {"provides": ["core.thing"]}))
	host.register(module("addon", {"requires": {"core-thing": "*"}}))
	host.enable_all()
	host.unregister("core-thing")
	check(host.state_of("core-thing") == "absent" and host.state_of("addon") == "blocked", "removal blocks dependents gracefully")
	check(not host.services.has_service("core.thing"), "removed module's services are gone")
	host.register(module("core-thing", {"provides": ["core.thing"]}))
	host.reconcile()
	check(host.is_enabled("core-thing") and host.is_enabled("addon"), "restoring the module restores dependents")


func test_migrations_and_state() -> void:
	var path: String = OS.get_environment("AUTH_TEST_DIR").path_join("migration_state.json")
	log_lines.clear()
	var host := make_host(StateStore.new(path))
	host.register(module("db", {"migrations": ["001_init", "002_index"]}))
	host.enable_all()
	check(log_lines.has("db:migrate:001_init") and log_lines.has("db:migrate:002_index"), "migrations ran in order")
	log_lines.clear()
	var again := make_host(StateStore.new(path))
	again.register(module("db", {"version": "1.1.0", "migrations": ["001_init", "002_index", "003_more"]}))
	again.enable_all()
	check(log_lines.has("db:migrate:003_more") and not log_lines.has("db:migrate:001_init"), "only new migrations run after restart")
	var downgrade := make_host(StateStore.new(path))
	downgrade.register(module("db", {"version": "1.0.0"}))
	downgrade.enable_all()
	check(downgrade.state_of("db") == "blocked" and "newer" in downgrade.reason_of("db"), "older code refuses newer data")
	var broken := make_host()
	broken.loader = func(manifest: Dictionary) -> Object:
		var provider := Provider.new()
		provider.log = log_lines
		provider.label = manifest["id"]
		provider.fail_migration = "001_init"
		return provider
	broken.register(module("fragile", {"migrations": ["001_init"]}))
	broken.enable_all()
	check(broken.state_of("fragile") == "failed" and "boom" in broken.reason_of("fragile"), "failed migration fails the module")
	check(broken.state_store.applied_migrations("fragile").is_empty(), "failed step is not recorded")


func test_remote_compatibility() -> void:
	var host := make_host()
	host.register(module("media-ui", {"remote": {"media": ">=1.0.0,<2.0.0"}}))
	host.set_remote_modules({})
	check(host.state_of("media-ui") == "blocked", "client blocked when server lacks module")
	host.set_remote_modules({"media": "2.0.0"})
	check(host.state_of("media-ui") == "blocked" and "other side has 2.0.0" in host.reason_of("media-ui"), "client blocked on incompatible server version")
	host.set_remote_modules({"media": "1.3.0"})
	check(host.is_enabled("media-ui"), "client enabled when server matches")
	host.set_remote_modules(null)
	check(host.is_enabled("media-ui"), "unknown remote skips the check")
