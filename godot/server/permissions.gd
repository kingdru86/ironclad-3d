extends RefCounted

## Server-side permission policy.
##
## Every decision is made from data the server holds (`user_level` and the
## per-account `permissions` overrides). Nothing a client sends is ever used.
##
## A permission is allowed when, in order:
##   1. it is known (unknown names are never granted),
##   2. the account does not have it in its `deny` list,
##   3. the account has it in its `grant` list, or
##   4. the account's level is at least the level the permission requires.

const LEVEL_PLAYER := 10
const LEVEL_STAFF := 20
const LEVEL_MODERATOR := 30
const LEVEL_ADMINISTRATOR := 40

## 15, 25 and 35 are reserved for future ranks and cannot be assigned.
const ASSIGNABLE_LEVELS := [10, 20, 30, 40]
const RESERVED_LEVELS := [15, 25, 35]

## Minimum level for each permission. Operators may raise or lower these with a
## PERMISSIONS_FILE, except for the locked ones below.
const DEFAULT_REQUIRED_LEVEL := {
	"accounts.read": 20,
	"accounts.set_level": 40,
	"permissions.manage": 40,
	"audit.read": 30,
	"reports.review": 30,
	"content.moderate": 30,
	"server.manage": 40,
	"items.manage": 40,
}

## Control over levels and permissions themselves always needs an administrator and
## cannot be granted, denied or reconfigured, so the system cannot lock itself out
## or be talked into escalating privileges.
const LOCKED_TO_ADMINISTRATOR := ["accounts.set_level", "permissions.manage"]

var required: Dictionary = DEFAULT_REQUIRED_LEVEL.duplicate()


func is_known(permission: String) -> bool:
	return required.has(permission)


func is_locked(permission: String) -> bool:
	return permission in LOCKED_TO_ADMINISTRATOR


func is_assignable_level(level: int) -> bool:
	return level in ASSIGNABLE_LEVELS


## True for levels the server will keep on an account (assignable or reserved).
func is_valid_level(level: int) -> bool:
	return level in ASSIGNABLE_LEVELS or level in RESERVED_LEVELS


func allowed(account: Dictionary, permission: String) -> bool:
	if not required.has(permission):
		return false
	var overrides := overrides_of(account)
	if permission in overrides.deny:
		return false
	if permission in overrides.grant and not is_locked(permission):
		return true
	return level_of(account) >= int(required[permission])


## Permissions an account holds right now, sorted for stable output.
func effective(account: Dictionary) -> Array:
	var held: Array = []
	for permission in required:
		if allowed(account, permission):
			held.append(permission)
	held.sort()
	return held


func level_of(account: Dictionary) -> int:
	var level := int(account.get("user_level", LEVEL_PLAYER))
	return level if is_valid_level(level) else LEVEL_PLAYER


## The grant/deny lists of an account, always well formed.
func overrides_of(account: Dictionary) -> Dictionary:
	var stored = account.get("permissions", {})
	var result := {"grant": [], "deny": []}
	if not stored is Dictionary:
		return result
	for effect in ["grant", "deny"]:
		var names = stored.get(effect, [])
		if not names is Array:
			continue
		for name in names:
			if is_known(str(name)) and str(name) not in result[effect]:
				result[effect].append(str(name))
	return result


## Replaces unknown or malformed stored data with safe values. Returns true when
## the account was changed.
func sanitize(account: Dictionary) -> bool:
	var changed := false
	if not is_valid_level(int(account.get("user_level", LEVEL_PLAYER))):
		account["user_level"] = level_of(account)
		changed = true
	var clean := overrides_of(account)
	if account.get("permissions", null) != clean:
		account["permissions"] = clean
		changed = true
	return changed


## Sets one override. `effect` is "grant", "deny" or "clear".
func apply_override(account: Dictionary, permission: String, effect: String) -> void:
	var overrides := overrides_of(account)
	overrides.grant.erase(permission)
	overrides.deny.erase(permission)
	if effect == "grant":
		overrides.grant.append(permission)
	elif effect == "deny":
		overrides.deny.append(permission)
	account["permissions"] = overrides


## Applies operator overrides from a JSON file of {"permission.name": level}.
## Returns an error message, or "" when the file is valid. A bad file must stop
## the server rather than silently weaken the policy.
func load_overrides(file_path: String) -> String:
	if not FileAccess.file_exists(file_path):
		return "PERMISSIONS_FILE does not exist: " + file_path
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if not parsed is Dictionary:
		return "PERMISSIONS_FILE must contain a JSON object."
	var updated := required.duplicate()
	for permission in parsed:
		if not is_known(str(permission)):
			return "PERMISSIONS_FILE names an unknown permission: " + str(permission)
		if is_locked(str(permission)):
			return "PERMISSIONS_FILE cannot change locked permission: " + str(permission)
		var level = parsed[permission]
		if not level is float and not level is int:
			return "PERMISSIONS_FILE level for %s must be a number." % permission
		if not is_assignable_level(int(level)):
			return "PERMISSIONS_FILE level for %s must be 10, 20, 30 or 40." % permission
		updated[str(permission)] = int(level)
	required = updated
	return ""
