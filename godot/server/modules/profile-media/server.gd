extends RefCounted

## Optional module: profile pictures and cover images.
##
## Uploads are never stored as sent. The server decodes the image, crops and resizes it
## to a fixed size and encodes it again, which guarantees a valid image, bounds the
## storage per account and drops any metadata (such as camera location) the original
## carried. Reading another player's picture follows the same privacy rule as their
## profile.

const KINDS := {
	"avatar": {"size": Vector2i(256, 256), "max_upload": 512 * 1024},
	"cover": {"size": Vector2i(1200, 400), "max_upload": 700 * 1024},
}
## Source images larger than this are refused before they are decoded, so a tiny file
## that expands to gigabytes cannot exhaust the server.
const MAX_SOURCE_DIMENSION := 4096
const MIN_SOURCE_DIMENSION := 32
const MAX_STORED_BYTES := 350000
const UPLOADS_PER_HOUR := 12
const READS_PER_MINUTE := 120
const COVER_JPEG_QUALITY := 0.85

var storage


func initialize(data_directory: String, store = null) -> bool:
	storage = store
	if storage == null:
		storage = preload("res://module_document_store.gd").new()
		if not storage.configure("profile-media", data_directory):
			return false
	return true


func handle(method: String, path: String, body: Dictionary, context: Dictionary) -> Dictionary:
	var route := path.get_slice("?", 0)
	if route == "/v1/media/profile" and method == "GET":
		return _read(path.get_slice("?", 1), context)
	if route == "/v1/media/profile" and method == "POST":
		return _upload(body, context)
	if route == "/v1/media/remove" and method == "POST":
		return _remove(body, context)
	return _fail(404, "Media route not found.")


# --- routes -----------------------------------------------------------------

func _read(query: String, context: Dictionary) -> Dictionary:
	var kind := _query_param(query, "kind")
	if not KINDS.has(kind):
		return _fail(400, "kind must be avatar or cover.")
	var viewer := str(context.viewer)
	if not _allowed(context, "media-read:" + viewer, READS_PER_MINUTE, 60):
		return _fail(429, "Too many picture requests. Slow down a little.")
	var target := _query_param(query, "username").to_lower()
	if target == "":
		target = viewer
	if not _may_view(context, target):
		return _fail(403, "This profile is not visible to you.")
	var loaded := _load(target)
	if not loaded.ok:
		return _fail(503, "Picture storage unavailable.")
	var entry: Dictionary = loaded.data.get(kind, {})
	if entry.is_empty():
		return _fail(404, "No picture set.")
	return {"code": 200, "body": {"ok": true, "media": _public_entry(target, kind, entry, true)}}


func _upload(body: Dictionary, context: Dictionary) -> Dictionary:
	var viewer := str(context.viewer)
	var kind := str(body.get("kind", ""))
	if not KINDS.has(kind):
		return _fail(400, "kind must be avatar or cover.")
	if not _allowed(context, "media-upload:" + viewer, UPLOADS_PER_HOUR, 3600):
		return _fail(429, "Too many picture uploads. Try again later.")
	if not body.get("data", null) is String:
		return _fail(400, "Send the image as base64 text in `data`.")
	var rule: Dictionary = KINDS[kind]
	var encoded: String = body.data
	if encoded.length() > int(rule.max_upload) * 4 / 3 + 16:
		return _fail(400, "That image is too large (limit %d KB)." % (int(rule.max_upload) / 1024))
	var raw := Marshalls.base64_to_raw(encoded)
	if raw.is_empty() or raw.size() > int(rule.max_upload):
		return _fail(400, "That image could not be read.")
	var processed := _process(raw, rule.size, kind == "cover")
	if not processed.ok:
		return _fail(400, str(processed.error))
	var loaded := _load(viewer)
	if not loaded.ok:
		return _fail(503, "Picture storage unavailable.")
	var document: Dictionary = loaded.data
	document[kind] = {
		"data": Marshalls.raw_to_base64(processed.bytes),
		"mime": processed.mime,
		"width": rule.size.x,
		"height": rule.size.y,
		"updated": int(Time.get_unix_time_from_system()),
	}
	if not storage.write_document(_key(viewer), document):
		return _fail(503, "Could not save the picture.")
	return {"code": 200, "body": {"ok": true, "media": _public_entry(viewer, kind, document[kind], false)}}


func _remove(body: Dictionary, context: Dictionary) -> Dictionary:
	var viewer := str(context.viewer)
	var kind := str(body.get("kind", ""))
	if not KINDS.has(kind):
		return _fail(400, "kind must be avatar or cover.")
	var loaded := _load(viewer)
	if not loaded.ok:
		return _fail(503, "Picture storage unavailable.")
	var document: Dictionary = loaded.data
	if document.has(kind):
		document.erase(kind)
		if not storage.write_document(_key(viewer), document):
			return _fail(503, "Could not remove the picture.")
	return {"code": 200, "body": {"ok": true}}


# --- image handling ---------------------------------------------------------

## Validates, decodes, crops, resizes and re-encodes an upload.
## Returns {"ok": true, "bytes": ..., "mime": ...} or {"ok": false, "error": ...}.
func _process(raw: PackedByteArray, target_size: Vector2i, as_jpeg: bool) -> Dictionary:
	var format := _detect_format(raw)
	if format == "":
		return {"ok": false, "error": "Only PNG and JPEG images are accepted."}
	var dimensions := _dimensions(raw, format)
	if dimensions.x < MIN_SOURCE_DIMENSION or dimensions.y < MIN_SOURCE_DIMENSION:
		return {"ok": false, "error": "That image is too small (minimum %d pixels)." % MIN_SOURCE_DIMENSION}
	if dimensions.x > MAX_SOURCE_DIMENSION or dimensions.y > MAX_SOURCE_DIMENSION:
		return {"ok": false, "error": "That image is too large (maximum %d pixels on a side)." % MAX_SOURCE_DIMENSION}
	var image := Image.new()
	var status := image.load_png_from_buffer(raw) if format == "png" else image.load_jpg_from_buffer(raw)
	if status != OK or image.is_empty():
		return {"ok": false, "error": "That image could not be read."}
	_crop_to_aspect(image, float(target_size.x) / float(target_size.y))
	image.resize(target_size.x, target_size.y, Image.INTERPOLATE_LANCZOS)
	var bytes: PackedByteArray
	var mime: String
	if as_jpeg:
		image.convert(Image.FORMAT_RGB8)
		bytes = image.save_jpg_to_buffer(COVER_JPEG_QUALITY)
		mime = "image/jpeg"
	else:
		bytes = image.save_png_to_buffer()
		mime = "image/png"
	if bytes.is_empty() or bytes.size() > MAX_STORED_BYTES:
		return {"ok": false, "error": "That image is too detailed. Try a simpler or smaller one."}
	return {"ok": true, "bytes": bytes, "mime": mime}


func _detect_format(raw: PackedByteArray) -> String:
	if raw.size() > 24 and raw[0] == 0x89 and raw[1] == 0x50 and raw[2] == 0x4E and raw[3] == 0x47:
		return "png"
	if raw.size() > 12 and raw[0] == 0xFF and raw[1] == 0xD8 and raw[2] == 0xFF:
		return "jpeg"
	return ""


## Width and height from the file header, without decoding the pixels.
func _dimensions(raw: PackedByteArray, format: String) -> Vector2i:
	if format == "png":
		var width := (raw[16] << 24) | (raw[17] << 16) | (raw[18] << 8) | raw[19]
		var height := (raw[20] << 24) | (raw[21] << 16) | (raw[22] << 8) | raw[23]
		return Vector2i(width, height)
	return _jpeg_dimensions(raw)


func _jpeg_dimensions(raw: PackedByteArray) -> Vector2i:
	var index := 2
	for _step in 64:
		if index + 9 >= raw.size() or raw[index] != 0xFF:
			break
		var marker := raw[index + 1]
		if marker == 0xFF:
			index += 1
			continue
		var is_frame := marker >= 0xC0 and marker <= 0xCF and marker != 0xC4 and marker != 0xC8 and marker != 0xCC
		if is_frame:
			return Vector2i((raw[index + 7] << 8) | raw[index + 8], (raw[index + 5] << 8) | raw[index + 6])
		index += 2 + ((raw[index + 2] << 8) | raw[index + 3])
	return Vector2i.ZERO


func _crop_to_aspect(image: Image, aspect: float) -> void:
	var width := image.get_width()
	var height := image.get_height()
	var wanted_width := mini(width, int(round(height * aspect)))
	var wanted_height := mini(height, int(round(width / aspect)))
	var region := Rect2i((width - wanted_width) / 2, (height - wanted_height) / 2, wanted_width, wanted_height)
	if region.size != Vector2i(width, height):
		image.copy_from(image.get_region(region))


# --- helpers ----------------------------------------------------------------

func _may_view(context: Dictionary, target: String) -> bool:
	if target == str(context.viewer):
		return true
	var check = context.get("can_view", null)
	return check is Callable and check.is_valid() and bool(check.call(target))


## Uses the server's shared limiter when the host provides one.
func _allowed(context: Dictionary, bucket: String, limit: int, window_seconds: int) -> bool:
	var limiter = context.get("rate", null)
	if not limiter is Callable or not limiter.is_valid():
		return true
	return bool(limiter.call(bucket, limit, window_seconds))


func _key(account_name: String) -> String:
	return "u_" + account_name


func _load(account_name: String) -> Dictionary:
	if not _key(account_name).is_valid_ascii_identifier():
		return {"ok": true, "data": {}}
	return storage.read_document(_key(account_name), {})


func _public_entry(account_name: String, kind: String, entry: Dictionary, with_data: bool) -> Dictionary:
	var result := {
		"username": account_name,
		"kind": kind,
		"mime": str(entry.get("mime", "")),
		"width": int(entry.get("width", 0)),
		"height": int(entry.get("height", 0)),
		"updated": int(entry.get("updated", 0)),
	}
	if with_data:
		result["data"] = str(entry.get("data", ""))
	return result


func _query_param(query: String, key: String) -> String:
	for pair in query.split("&", false):
		if pair.get_slice("=", 0) == key:
			return pair.get_slice("=", 1).uri_decode()
	return ""


func _fail(code: int, message: String) -> Dictionary:
	return {"code": code, "body": {"ok": false, "error": message}}
