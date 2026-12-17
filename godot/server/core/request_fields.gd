extends RefCounted
## Stateless helpers for reading HTTP requests and building replies.
##
## JSON can put any type in any field, and GDScript's int() and bool() raise errors on
## some of them, so every numeric or boolean field is read through int_field and
## bool_field; anything of the wrong type becomes the default.


static func fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}


static func int_field(body: Dictionary, key: String, default_value := 0) -> int:
	var value = body.get(key, default_value)
	if value is float and is_finite(value) and absf(value) < 1.0e9:
		return int(value)
	if value is int:
		return clampi(value, -1000000000, 1000000000)
	if value is String and value.is_valid_int() and value.length() < 10:
		return int(value)
	return default_value


static func bool_field(body: Dictionary, key: String, default_value := false) -> bool:
	var value = body.get(key, default_value)
	return value if value is bool else default_value


## A string field, or "" when it is missing or not a string. str() would turn a list or
## number into text and accept it (for example as a password), so credentials never use it.
static func string_field(body: Dictionary, key: String) -> String:
	var value = body.get(key, "")
	return value if value is String else ""


## Value of one query-string parameter, URL-decoded ("" when absent).
static func query_param(query: String, key: String) -> String:
	for pair in query.split("&", false):
		if pair.get_slice("=", 0) == key:
			return pair.get_slice("=", 1).uri_decode()
	return ""


## Value of one request header ("" when absent). `name` must be lowercase.
static func header(headers: PackedStringArray, name: String) -> String:
	for line in headers:
		if line.to_lower().begins_with(name + ":"):
			return line.substr(line.find(":") + 1).strip_edges()
	return ""


## Bearer token from the Authorization header ("" when absent).
static func bearer_token(headers: PackedStringArray) -> String:
	return header(headers, "authorization").trim_prefix("Bearer ").strip_edges()


## Usernames are lowercased and capped so an attacker cannot build huge rate-limit keys.
static func username_from(body: Dictionary) -> String:
	return string_field(body, "username").strip_edges().to_lower().substr(0, 64)


static func valid_username(account_name: String) -> bool:
	return account_name.is_valid_ascii_identifier() and account_name.length() >= 3 and account_name.length() <= 24


## A short printable device label (control characters removed).
static func clean_device(value: String) -> String:
	var cleaned := ""
	for character in value.strip_edges().substr(0, 40):
		var code: int = character.unicode_at(0)
		if code >= 32 and code != 127:
			cleaned += character
	return cleaned if cleaned != "" else "Unknown device"


## Integer environment variable; unset or blank values use the default.
static func env_int(name: String, default_value: int) -> int:
	var raw := OS.get_environment(name).strip_edges()
	return int(raw) if raw.is_valid_int() else default_value
