extends RefCounted
## Client side of notifications. While a player is signed in it asks the server for their
## notifications every POLL_SECONDS. The list (notification_bell.gd) opens from MENU > SYSTEM >
## ALERTS in the game (the core's "hud.system.alerts" slot, titled with the unread count) and
## from the bell in the community's top bar. Without this module there is no ALERTS entry and
## nothing else changes.

const NotificationBell = preload("res://modules/notifications/notification_bell.gd")
const POLL_SECONDS := 30.0

var _bell
var _elapsed := POLL_SECONDS


## Starts the module and adds SYSTEM > ALERTS. The list is made at the next tick once a player
## is signed in.
func module_enable(manager) -> bool:
	_elapsed = POLL_SECONDS
	if manager != null:
		manager.register_ui("notifications", "hud.system.alerts", func(_context):
			var title: String = _bell.title() if _bell != null and is_instance_valid(_bell) else "ALERTS"
			return {"title": title, "open": open_panel})
		# The unread count for the community's top bar.
		manager.register_ui("notifications", "hub.count.NOTIFICATIONS", func(_context):
			return _bell.unread() if _bell != null and is_instance_valid(_bell) else 0)
	return true


## Stops the module and removes the bell. Nothing is saved on the client.
func module_disable(_manager) -> bool:
	_remove_bell()
	return true


## Called every frame by the app. Keeps the list while signed in (closing it off the community
## and game screens), removes it when signed out, and refreshes it when it is due.
func app_tick(delta: float, app) -> void:
	if app.remote_auth == null or app.remote_auth.session_token.is_empty():
		_remove_bell()
		_elapsed = POLL_SECONDS
		return
	if _bell == null or not is_instance_valid(_bell):
		_bell = NotificationBell.new()
		app.add_child(_bell)
		_bell.setup(app)
	# An app without screens (tests, tools) never closes it.
	var screen: Variant = app.get("screen")
	if screen != null:
		_bell.show_for(int(screen))
	_elapsed += delta
	if _elapsed >= POLL_SECONDS:
		_elapsed = 0.0
		_bell.refresh()


## Called by the app with every server reply. Only /v1/notifications/ replies are used.
func app_reply(result: Dictionary, _app) -> void:
	if _bell != null and is_instance_valid(_bell) and str(result.get("path", "")).begins_with("/v1/notifications/"):
		_bell.on_reply(result)


## Opens the list. Returns false when there is no bell (nobody is signed in), so the caller
## can show something else.
func open_panel() -> bool:
	if _bell == null or not is_instance_valid(_bell):
		return false
	_bell.open_panel()
	return true


## Frees the bell, if there is one.
func _remove_bell() -> void:
	if _bell != null and is_instance_valid(_bell):
		_bell.queue_free()
	_bell = null
