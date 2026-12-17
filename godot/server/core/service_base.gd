extends RefCounted
## Base class for the server services: a handle on the shared context plus a few
## one-line shortcuts, so service code reads `accounts`, `_rate(...)` and `_save()`.
## Anything that reaches another service says so explicitly through `ctx`.

const Fields := preload("res://core/request_fields.gd")
const PermissionsType := preload("res://permissions.gd")
const AuditLogType := preload("res://audit_log.gd")
const ProfileRulesType := preload("res://profile_rules.gd")

var ctx


func _init(context) -> void:
	ctx = context


var accounts: Dictionary:
	get:
		return ctx.store.accounts
	set(value):
		ctx.store.accounts = value

var permissions: PermissionsType:
	get:
		return ctx.permissions

var audit: AuditLogType:
	get:
		return ctx.audit

var profile_rules: ProfileRulesType:
	get:
		return ctx.profile_rules

var request_ip: String:
	get:
		return ctx.request_ip


func _fail(code: int, message: String) -> Dictionary:
	return Fields.fail(code, message)


func _rate(bucket: String, limit: int, window: int, consume := true) -> bool:
	return ctx.rates.allow(bucket, limit, window, consume)


func _save() -> bool:
	return ctx.store.save()


## Tells optional modules that something happened. Payloads hold public identifiers only.
func _announce(topic: String, payload: Dictionary) -> void:
	ctx.modules.host.events.publish(topic, payload)


func _int_field(body: Dictionary, key: String, default_value := 0) -> int:
	return Fields.int_field(body, key, default_value)


func _bool_field(body: Dictionary, key: String, default_value := false) -> bool:
	return Fields.bool_field(body, key, default_value)


func _query_param(query: String, key: String) -> String:
	return Fields.query_param(query, key)


func _string_field(body: Dictionary, key: String) -> String:
	return Fields.string_field(body, key)


func _username_from(body: Dictionary) -> String:
	return Fields.username_from(body)


func _valid_username(account_name: String) -> bool:
	return Fields.valid_username(account_name)


func _clean_device(value: String) -> String:
	return Fields.clean_device(value)


func _bearer_token(headers: PackedStringArray) -> String:
	return Fields.bearer_token(headers)


## Saves after a change to one account; if saving fails the account is put back.
func _saved_or_rollback(name: String, previous: Dictionary, body: Dictionary) -> Dictionary:
	if not _save():
		accounts[name] = previous
		return _fail(503, "Account storage unavailable.")
	return {"code": 200, "body": body}
