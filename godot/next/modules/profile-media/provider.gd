extends RefCounted

## Profile pictures and covers. Talks to the server module of the same name and keeps
## the decoded textures in memory. Removing this module removes the editor and the
## pictures; the rest of the profile keeps working.

signal changed

const AVATAR_SIZE := Vector2i(256, 256)
const COVER_SIZE := Vector2i(1200, 400)
const COVER_JPEG_QUALITY := 0.85

const Editor := preload("editor.gd")
const View := preload("view.gd")
const Banner := preload("banner.gd")

var transport
var viewer := ""
var message := ""
## "username/kind" -> ImageTexture
var textures: Dictionary = {}
## "username/kind" -> true while a request for it is outstanding or answered "none".
var requested: Dictionary = {}


func module_enable(manager) -> bool:
	return manager.register_ui("profile-media", "profile.media-editor", build_editor) \
		and manager.register_ui("profile-media", "profile.media-view", build_view) \
		and manager.register_ui("profile-media", "profile.banner", build_banner)


func module_disable(_manager) -> bool:
	if transport != null and is_instance_valid(transport) and transport.completed.is_connected(_on_response):
		transport.completed.disconnect(_on_response)
	transport = null
	return true


func configure(context: Dictionary) -> void:
	viewer = str(context.account.get("username", ""))
	if transport != context.get("transport"):
		module_disable(null)
		transport = context.get("transport")
		if transport != null:
			transport.completed.connect(_on_response)


func build_editor(context: Dictionary):
	configure(context)
	var editor := Editor.new()
	editor.provider = self
	return editor


func build_view(context: Dictionary):
	configure(context)
	var view := View.new()
	view.provider = self
	view.username = str(context.get("media_username", viewer))
	return view


## The "profile.banner" slot: a player's cover as a banner (context "media_username").
func build_banner(context: Dictionary):
	configure(context)
	var banner := Banner.new()
	banner.provider = self
	banner.username = str(context.get("media_username", viewer))
	return banner


func texture(username: String, kind: String) -> Texture2D:
	return textures.get(_key(username, kind))


## Asks the server for a picture once; later calls for the same one do nothing.
func request(username: String, kind: String) -> void:
	var key := _key(username, kind)
	if requested.has(key) or transport == null or transport.session_token.is_empty():
		return
	requested[key] = true
	transport.request_json("/v1/media/profile?username=%s&kind=%s" % [username.uri_encode(), kind], {}, true, HTTPClient.METHOD_GET)


## Reads an image file, shrinks it to the final shape and uploads it.
func upload_file(path: String, kind: String) -> void:
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		_say("That file is not an image Ironclad can read.")
		return
	var prepared := prepare(image, kind)
	if transport == null or transport.session_token.is_empty():
		_say("Sign in to change your pictures.")
		return
	_say("Uploading…")
	transport.request_json("/v1/media/profile", {"kind": kind, "data": Marshalls.raw_to_base64(prepared)})


func remove(kind: String) -> void:
	if transport == null or transport.session_token.is_empty():
		return
	transport.request_json("/v1/media/remove", {"kind": kind})


## Crops to the target shape, resizes and encodes: PNG for portraits, JPEG for covers.
## Phone photos are several megabytes, so this keeps the upload small.
func prepare(image: Image, kind: String) -> PackedByteArray:
	var target := AVATAR_SIZE if kind == "avatar" else COVER_SIZE
	var aspect := float(target.x) / float(target.y)
	var width := image.get_width()
	var height := image.get_height()
	var crop_width := mini(width, int(round(height * aspect)))
	var crop_height := mini(height, int(round(width / aspect)))
	var cropped := image.get_region(Rect2i((width - crop_width) / 2, (height - crop_height) / 2, crop_width, crop_height))
	cropped.resize(target.x, target.y, Image.INTERPOLATE_LANCZOS)
	if kind == "avatar":
		return cropped.save_png_to_buffer()
	cropped.convert(Image.FORMAT_RGB8)
	return cropped.save_jpg_to_buffer(COVER_JPEG_QUALITY)


func _on_response(result: Dictionary) -> void:
	var path := str(result.get("path", ""))
	if not path.begins_with("/v1/media/"):
		return
	if not result.get("ok", false):
		# "No picture set" is normal, not an error worth showing.
		if int(result.get("status", 0)) != 404:
			_say(str(result.get("message", "Picture request failed.")))
		return
	if path.begins_with("/v1/media/remove"):
		textures.clear()
		requested.clear()
		_say("Picture removed.")
		return
	var media: Dictionary = result.get("media", {})
	if media.is_empty():
		return
	if media.has("data"):
		_store_texture(media)
	else:
		# Upload accepted: fetch the stored version so what is shown is what is saved.
		requested.erase(_key(viewer, str(media.kind)))
		request(viewer, str(media.kind))
		_say("Picture saved.")


func _store_texture(media: Dictionary) -> void:
	var bytes := Marshalls.base64_to_raw(str(media.data))
	var image := Image.new()
	var status := image.load_png_from_buffer(bytes) if str(media.mime) == "image/png" else image.load_jpg_from_buffer(bytes)
	if status != OK:
		return
	textures[_key(str(media.username), str(media.kind))] = ImageTexture.create_from_image(image)
	changed.emit()


func _say(text: String) -> void:
	message = text
	changed.emit()


func _key(username: String, kind: String) -> String:
	return username + "/" + kind
