extends RefCounted
## Account storage: loading, normalising, saving and looking up accounts. Hides whether the data lives in a JSON file or a database repository.

var ctx
## Account name -> account record.
var accounts: Dictionary = {}
var path := ""
var repository
var storage_failed := false


func _init(context) -> void:
	ctx = context


func load_all() -> bool:
	var backend := OS.get_environment("AUTH_STORAGE")
	if backend not in ["", "json"]:
		if not backend.is_valid_ascii_identifier():
			return false
		var manifest_path := "res://storage/" + backend + "/manifest.json"
		if not FileAccess.file_exists(manifest_path):
			return false
		var manifest = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if not manifest is Dictionary or manifest.get("core_api", "") != "1":
			return false
		var entrypoint := str(manifest.get("entrypoint", ""))
		if not entrypoint.is_valid_filename() or not entrypoint.ends_with(".gd"):
			return false
		var script_path := manifest_path.get_base_dir().path_join(entrypoint)
		if not ResourceLoader.exists(script_path):
			return false
		var provider_script = load(script_path)
		if not provider_script is Script or not provider_script.can_instantiate():
			return false
		repository = provider_script.new()
		if not repository.has_method("load_accounts") or not repository.has_method("save_accounts"):
			return false
		repository.query_directory = path.path_join("auth_queries")
		var loaded: Dictionary = repository.load_accounts()
		if not loaded.get("ok", false):
			return false
		accounts = loaded.accounts
		if accounts.is_empty() and repository.revision == 0 and FileAccess.file_exists(path.path_join("accounts.json")):
			if OS.get_environment("AUTH_IMPORT_JSON") != "1":
				push_error("Legacy accounts exist. Back them up and explicitly enable AUTH_IMPORT_JSON for import.")
				return false
			if not _load_legacy():
				return false
			if not repository.save_accounts(accounts):
				return false
		return normalize()
	return _load_legacy()


func _load_legacy() -> bool:
	if not FileAccess.file_exists(path.path_join("accounts.json")):
		return true
	var file := FileAccess.open(path.path_join("accounts.json"), FileAccess.READ)
	if not file:
		return false
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return false
	var parsed = parser.data
	if not parsed is Dictionary:
		return false
	accounts = parsed
	return normalize()


func normalize() -> bool:
	for name in accounts:
		if not accounts[name] is Dictionary:
			return false
		if accounts[name].has("token"):
			accounts[name].erase("token")
			accounts[name].token_expires = 0
		if not accounts[name].has("sessions"):
			accounts[name].sessions = []
		if not accounts[name].has("recovery"):
			accounts[name].recovery = []
		if accounts[name].has("token_hash"):
			_import_legacy_session(accounts[name])
		ctx.permissions.sanitize(accounts[name])
		if not accounts[name].has("user_id"):
			accounts[name].user_id = new_user_id()
		if not accounts[name].has("friends"):
			accounts[name].friends = []
		if not accounts[name].has("requests"):
			accounts[name].requests = []
		accounts[name].blocked = _clean_names(accounts[name].get("blocked", []), name)
		ctx.profile_rules.normalize(accounts[name])
	return true


## Converts the single-token format of older accounts into one entry in `sessions`.
func _import_legacy_session(row: Dictionary) -> void:
	var now := int(Time.get_unix_time_from_system())
	var expires := int(row.get("token_expires", 0))
	if str(row.token_hash) != "" and expires > now:
		row.sessions.append({
			"id": ctx.passwords.credentials.token().substr(0, 16),
			"token_hash": str(row.token_hash),
			"created": now,
			"last_seen": now,
			"expires": expires,
			"device": "Earlier session",
		})
	row.erase("token_hash")
	row.erase("token_expires")


func save() -> bool:
	var success := persist()
	if not success:
		storage_failed = true
	return success


func persist() -> bool:
	if repository != null:
		return repository.save_accounts(accounts)
	var file := FileAccess.open(path.path_join("accounts.json.tmp"), FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify(accounts))
	file.flush()
	var success := file.get_error() == OK
	file.close()
	return success and DirAccess.rename_absolute(path.path_join("accounts.json.tmp"), path.path_join("accounts.json")) == OK


func refresh() -> bool:
	if repository != null:
		var current: Dictionary = repository.load_accounts()
		if not current.get("ok", false):
			return false
		accounts = current.accounts
	return true


func resolve_user(value: String) -> String:
	var needle := value.strip_edges().to_lower()
	for name in accounts:
		if name == needle or str(accounts[name].get("user_id", "")).to_lower() == needle:
			return name
	return ""


func new_user_id() -> String:
	var used := {}
	for row in accounts.values():
		used[str(row.get("user_id", ""))] = true
	for attempt in range(100000):
		var digits := []
		while digits.size() < 7:
			var digit := randi() % 10
			if digit not in digits:
				digits.append(digit)
		var value := "%d%d%d-%d%d%d%d" % [digits[0], digits[1], digits[2], digits[3], digits[4], digits[5], digits[6]]
		if value not in used:
			return value
	return "000-0000"


## A list of other account names with duplicates, non-strings and `owner` removed.
func _clean_names(value, owner: String) -> Array:
	var cleaned: Array = []
	if typeof(value) != TYPE_ARRAY:
		return cleaned
	for name in value:
		if typeof(name) == TYPE_STRING and name != owner and name not in cleaned:
			cleaned.append(name)
	return cleaned
