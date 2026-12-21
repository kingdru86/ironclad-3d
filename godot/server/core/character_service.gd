extends "res://core/service_base.gd"
## The account's character list, up to MAX_CHARACTERS, each with its own name. Gameplay data lives in `payload`, which this
## service stores but does not interpret.

const MAX_CHARACTERS := 5
const MAX_NAME_LENGTH := 24
const MAX_CLASS_LENGTH := 32
const MAX_PAYLOAD_BYTES := 4096


## GET /v1/characters lists; POST /v1/characters adds one, with a random `id` so a later character
## of the same name never takes over a deleted one's saved data.
func handle(method: String, username: String, body: Dictionary) -> Dictionary:
	var account: Dictionary = accounts[username]
	if method == "POST":
		var problem := _validate(account, body)
		if problem != "":
			return _fail(400, problem)
		account.characters.append({
			"name": _clean(_string_field(body, "name"), MAX_NAME_LENGTH),
			"class": _clean(_class_of(body), MAX_CLASS_LENGTH),
			"payload": body.get("payload", {}),
			"id": Crypto.new().generate_random_bytes(8).hex_encode(),
		})
		_save()
	return {"code": 200, "body": {"ok": true, "characters": account.characters}}


## POST /v1/characters/delete {"name"}: removes that character from the account. Data modules saved
## under the character's key is kept (never silently deleted), but no new character reaches it.
func delete(username: String, body: Dictionary) -> Dictionary:
	var account: Dictionary = accounts[username]
	var name := _string_field(body, "name").strip_edges()
	for index in account.characters.size():
		if str(account.characters[index].get("name", "")) == name and not name.is_empty():
			account.characters.remove_at(index)
			_save()
			return {"code": 200, "body": {"ok": true, "characters": account.characters}}
	return _fail(404, "That character is not on your account.")


func _validate(account: Dictionary, body: Dictionary) -> String:
	if account.characters.size() >= MAX_CHARACTERS:
		return "You can have up to %d characters." % MAX_CHARACTERS
	var name := _clean(_string_field(body, "name"), MAX_NAME_LENGTH)
	if name.is_empty():
		return "Give your character a name of up to %d characters." % MAX_NAME_LENGTH
	for existing: Dictionary in account.characters:
		if str(existing.get("name", "")).to_lower() == name.to_lower():
			return "You already have a character called %s." % name
	if _clean(_class_of(body), MAX_CLASS_LENGTH).is_empty():
		return "Choose a class."
	var payload: Variant = body.get("payload", {})
	if not payload is Dictionary or JSON.stringify(payload).length() > MAX_PAYLOAD_BYTES:
		return "Character data must be an object under %d bytes." % MAX_PAYLOAD_BYTES
	return ""


## The requested class: "Warrior" when absent, "" (invalid) when not text.
func _class_of(body: Dictionary) -> String:
	return _string_field(body, "class") if body.has("class") else "Warrior"


## Printable text only, trimmed and capped.
func _clean(value: String, limit: int) -> String:
	var cleaned := ""
	for character in value.strip_edges().substr(0, limit):
		var code: int = character.unicode_at(0)
		if code >= 32 and code != 127:
			cleaned += character
	return cleaned
