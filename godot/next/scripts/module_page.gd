extends VBoxContainer
## The base for an optional module's page in the community dashboard (Groups, Events,
## Collections, the profile Showcase). It keeps modules small and alike: themed widgets, a status
## line, and a way to send requests to the module's own server routes and hear the answers.
##
## A module's page script extends this file, calls `start(context, "/v1/<module>/")` and
## overrides `handle_reply(result)`. Replies for other modules' routes are never passed on.
## The page stops listening when it leaves the screen.

var transport
var appearance
var route_prefix := ""
var notice: Label


## Connects the page to the app's server connection. `context` is the dashboard context.
func start(context: Dictionary, prefix: String) -> void:
	transport = context.get("transport")
	appearance = context["appearance"]
	route_prefix = prefix
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	notice = label("", 12, "muted")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(notice)
	if transport != null:
		transport.completed.connect(_on_completed)
		tree_exiting.connect(_stop_listening)


## Sends a signed-in request to one of this module's routes. Does nothing when signed out.
func ask(path: String, body: Dictionary = {}, method := HTTPClient.METHOD_POST) -> void:
	if transport != null:
		transport.call_module(path, body, method)


## Called with each reply for this module's routes. Pages override it. The default shows
## the server's message when a request failed.
func handle_reply(result: Dictionary) -> void:
	if not result.get("ok", false):
		say(str(result.get("message", result.get("error", "That did not work."))))


## Shows one line of status text at the top of the page. An empty string clears it.
func say(text: String) -> void:
	notice.text = text


## A page heading in the theme's highlight colour.
func heading(text: String) -> Label:
	return label(text, 20, "highlight")


## A smaller section title.
func section(text: String) -> Label:
	return label(text, 15, "text")


## A themed label. `colour` is a theme token: "text", "muted" or "highlight".
func label(text: String, size: int, colour: String = "text") -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", appearance.token(colour))
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return item


## A button that calls `action` when pressed.
func button(text: String, action: Callable) -> Button:
	var item := Button.new()
	item.text = text
	item.add_theme_font_size_override("font_size", 12)
	item.pressed.connect(action)
	return item


## A single-line text box.
func field(placeholder: String, text: String = "") -> LineEdit:
	var item := LineEdit.new()
	item.placeholder_text = placeholder
	item.text = text
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return item


## A horizontal row holding the given controls.
func row(items: Array) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	for item in items:
		box.add_child(item)
	return box


## Removes and frees everything inside `box`.
func clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


## Passes this module's replies to `handle_reply`.
func _on_completed(result: Dictionary) -> void:
	if str(result.get("path", "")).begins_with(route_prefix):
		handle_reply(result)


## Stops listening to the server connection (the page is leaving the screen).
func _stop_listening() -> void:
	if transport != null and is_instance_valid(transport) and transport.completed.is_connected(_on_completed):
		transport.completed.disconnect(_on_completed)
