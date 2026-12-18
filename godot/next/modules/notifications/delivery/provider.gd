extends RefCounted
## Notifications part "delivery": brings the player's notifications from the server. While a
## player is signed in it asks for the list every POLL_SECONDS (and at once after signing in),
## and again after every change (read, clear, settings) so the store matches the server.
## Without this part nothing is fetched and the store stays empty.

const NotificationsHub = preload("res://modules/notifications/provider.gd")
const ID := "notifications-delivery"
const POLL_SECONDS := 30.0

var _elapsed := POLL_SECONDS


## Joins notifications. Does nothing when the notifications module is off.
func module_enable(_manager) -> bool:
	_elapsed = POLL_SECONDS
	var hub = NotificationsHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves notifications.
func module_disable(_manager) -> bool:
	var hub = NotificationsHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true


## Asks for the list when it is due. Signing out resets the timer, so the next sign-in asks at once.
func notifications_tick(delta: float, _app, hub) -> void:
	if not hub.signed_in():
		_elapsed = POLL_SECONDS
		return
	_elapsed += delta
	if _elapsed >= POLL_SECONDS:
		_elapsed = 0.0
		hub.request_list()


## After a successful change the list is asked for again.
func notifications_reply(result: Dictionary, hub) -> void:
	if result.get("ok", false) and str(result.get("path", "")) != NotificationsHub.LIST_PATH:
		hub.request_list()
