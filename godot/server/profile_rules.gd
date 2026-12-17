extends RefCounted

## Rules for the editable parts of a profile and for who may see them. Pure data in,
## data out: it knows nothing about sockets or storage, so it is easy to test.

const PRIVACY_LEVELS := ["public", "friends", "private"]
const DEFAULT_PRIVACY := "public"
const MAX_DISPLAY_NAME := 32
const MAX_STATUS := 80
const MAX_BIO := 500

const FIELD_LIMITS := {
	"display_name": {"max": MAX_DISPLAY_NAME, "label": "Display name", "multiline": false},
	"status": {"max": MAX_STATUS, "label": "Status", "multiline": false},
	"bio": {"max": MAX_BIO, "label": "Bio", "multiline": true},
}


## Checks a profile update from a client. Only fields that are present are changed.
## Returns {"ok": true, "fields": {...}} or {"ok": false, "error": message}.
func validate_update(body: Dictionary) -> Dictionary:
	var fields := {}
	for key in FIELD_LIMITS:
		if not body.has(key):
			continue
		var rule: Dictionary = FIELD_LIMITS[key]
		if not body[key] is String:
			return {"ok": false, "error": "%s must be text." % rule.label}
		var text := clean_text(body[key], rule.multiline)
		if text.length() > int(rule.max):
			return {"ok": false, "error": "%s is limited to %d characters." % [rule.label, rule.max]}
		fields[key] = text
	if body.has("privacy"):
		if not body.privacy is String or body.privacy not in PRIVACY_LEVELS:
			return {"ok": false, "error": "Privacy must be public, friends or private."}
		fields["privacy"] = body.privacy
	return {"ok": true, "fields": fields}


## Removes control characters (and, for single-line fields, line breaks) and trims.
func clean_text(value: String, multiline: bool) -> String:
	var text := ""
	for character in value.replace("\r\n", "\n").replace("\r", "\n"):
		var code: int = character.unicode_at(0)
		if code == 10 and multiline:
			text += character
		elif code >= 32 and code != 127:
			text += character
	return text.strip_edges()


## Who may see a full profile.
func can_view(privacy: String, is_self: bool, is_friend: bool, is_moderator: bool) -> bool:
	if is_self or is_moderator:
		return true
	match privacy:
		"public":
			return true
		"friends":
			return is_friend
	return false


## Why a profile is hidden, for the error message.
func hidden_reason(privacy: String) -> String:
	return "This profile is private." if privacy == "private" else "This profile is visible to friends only."


## Brings stored profile data into the current shape: all fields present, within the
## limits, and a valid privacy level (anything unrecognised becomes the safer "friends").
func normalize(account: Dictionary) -> void:
	for key in FIELD_LIMITS:
		var rule: Dictionary = FIELD_LIMITS[key]
		var text := clean_text(str(account.get(key, "")), rule.multiline)
		account[key] = text.substr(0, int(rule.max))
	var privacy := str(account.get("privacy", DEFAULT_PRIVACY))
	account["privacy"] = privacy if privacy in PRIVACY_LEVELS else "friends"
