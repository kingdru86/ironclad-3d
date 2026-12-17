extends "res://core/service_base.gd"
## Sign-in sessions: creation, lookup by token, and per-account session lists.

const SESSION_LIFETIME_SECONDS := 2592000
const MAX_SESSIONS := 10

## token digest -> account name. A shortcut only: every hit is re-checked against the
## account, so a stale entry (revoked session, rolled-back save) can never grant access.
var _index: Dictionary = {}


func create(account_name: String, device: String) -> String:
	var token: String = ctx.passwords.credentials.token()
	var now := int(Time.get_unix_time_from_system())
	var sessions: Array = []
	for item in accounts[account_name].get("sessions", []):
		if int(item.expires) > now:
			sessions.append(item)
	sessions.append({
		"id": ctx.passwords.credentials.token().substr(0, 16),
		"token_hash": token.sha256_text(),
		"created": now,
		"last_seen": now,
		"expires": now + SESSION_LIFETIME_SECONDS,
		"device": device if device != "" else "Unknown device",
	})
	while sessions.size() > MAX_SESSIONS:
		sessions.pop_front()
	accounts[account_name].sessions = sessions
	_index[token.sha256_text()] = account_name
	for legacy_key in ["token_hash", "token_expires", "token"]:
		accounts[account_name].erase(legacy_key)
	return token


func find(token: String) -> Dictionary:
	if token.length() != 64 or not token.is_valid_hex_number():
		return {}
	var digest := token.sha256_text()
	var now := Time.get_unix_time_from_system()
	var remembered: String = _index.get(digest, "")
	if remembered != "" and accounts.has(remembered):
		var hit := _match(remembered, digest, now)
		if not hit.is_empty():
			return hit
		_index.erase(digest)
	for name in accounts:
		var found := _match(name, digest, now)
		if not found.is_empty():
			_index[digest] = name
			return found
	return {}


func _match(name: String, digest: String, now: float) -> Dictionary:
	for item in accounts[name].get("sessions", []):
		if str(item.get("token_hash", "")) == digest and int(item.get("expires", 0)) > now:
			return {"user": name, "session": item}
	return {}


func user_for_token(token: String) -> String:
	return str(find(token).get("user", ""))


func except_ids(row: Dictionary, ids: Array) -> Array:
	var result: Array = []
	for item in row.get("sessions", []):
		if str(item.id) not in ids:
			result.append(item)
	return result


func only_ids(row: Dictionary, ids: Array) -> Array:
	var result: Array = []
	for item in row.get("sessions", []):
		if str(item.id) in ids:
			result.append(item)
	return result


func has_active(row: Dictionary) -> bool:
	for item in row.get("sessions", []):
		if int(item.get("expires", 0)) > Time.get_unix_time_from_system():
			return true
	return false
