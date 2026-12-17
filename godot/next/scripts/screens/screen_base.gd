extends RefCounted
## Shared plumbing for screen scripts: a handle on the app shell, its state, and shortcuts to the UI kit.
## Screens read and write app state (`content`, `screen`, ...) as if it were their own.

const ScreenIds := preload("res://scripts/screens/screen_ids.gd")
const PlayerControllerType = preload("res://scripts/player_controller.gd")
const ThirdPersonCameraType = preload("res://scripts/third_person_camera.gd")

var app


func _init(shell) -> void:
	app = shell


var appearance:
	get:
		return app.appearance
	set(value):
		app.appearance = value

var screen: int:
	get:
		return app.screen
	set(value):
		app.screen = value

var ui: CanvasLayer:
	get:
		return app.ui
	set(value):
		app.ui = value

var content: VBoxContainer:
	get:
		return app.content
	set(value):
		app.content = value

var player: PlayerControllerType:
	get:
		return app.player
	set(value):
		app.player = value

var camera_rig: ThirdPersonCameraType:
	get:
		return app.camera_rig
	set(value):
		app.camera_rig = value

var world_root: Node3D:
	get:
		return app.world_root
	set(value):
		app.world_root = value

var status: Label:
	get:
		return app.status
	set(value):
		app.status = value

var selected_class: String:
	get:
		return app.selected_class
	set(value):
		app.selected_class = value

var selected_server: String:
	get:
		return app.selected_server
	set(value):
		app.selected_server = value

var touch_move: Vector2:
	get:
		return app.touch_move
	set(value):
		app.touch_move = value

var movement_enabled: bool:
	get:
		return app.movement_enabled
	set(value):
		app.movement_enabled = value

var social:
	get:
		return app.social
	set(value):
		app.social = value

var characters:
	get:
		return app.characters
	set(value):
		app.characters = value

var auth:
	get:
		return app.auth
	set(value):
		app.auth = value

var module_manager:
	get:
		return app.module_manager
	set(value):
		app.module_manager = value

var update_service:
	get:
		return app.update_service
	set(value):
		app.update_service = value

var remote_auth:
	get:
		return app.remote_auth
	set(value):
		app.remote_auth = value

var pending_auth_message: Label:
	get:
		return app.pending_auth_message
	set(value):
		app.pending_auth_message = value

var pending_auth_mode: String:
	get:
		return app.pending_auth_mode
	set(value):
		app.pending_auth_mode = value

var login_notice: String:
	get:
		return app.login_notice
	set(value):
		app.login_notice = value

var pending_profile_message: Label:
	get:
		return app.pending_profile_message
	set(value):
		app.pending_profile_message = value

var viewing_player: String:
	get:
		return app.viewing_player
	set(value):
		app.viewing_player = value


func clear_ui():
	app.ui_kit.clear_ui()


func add_version_label():
	app.ui_kit.add_version_label()


func panel_style(color: Color, border: Color) -> StyleBoxFlat:
	return app.ui_kit.panel_style(color, border)


func control_style(color: Color, border: Color, radius := 6, border_width := 2) -> StyleBoxFlat:
	return app.ui_kit.control_style(color, border, radius, border_width)


func begin_card(card_size:Vector2):
	app.ui_kit.begin_card(card_size)


func add_message_label() -> Label:
	return app.ui_kit.add_message_label()


func add_title(text: String, size: int, color:Color):
	app.ui_kit.add_title(text, size, color)


func add_button(text: String, callback: Callable):
	app.ui_kit.add_button(text, callback)


func add_field(placeholder: String, secret := false, text := "", height := 42) -> LineEdit:
	return app.ui_kit.add_field(placeholder, secret, text, height)


func add_caption(text: String):
	app.ui_kit.add_caption(text)


func add_spacer(amount: int):
	app.ui_kit.add_spacer(amount)


func add_social_card(parent:Control, heading: String, body: String, action_text: String):
	app.ui_kit.add_social_card(parent, heading, body, action_text)


func add_hud_panel(parent:Control, position:Vector2, size:Vector2, title: String, body: String):
	app.ui_kit.add_hud_panel(parent, position, size, title, body)
