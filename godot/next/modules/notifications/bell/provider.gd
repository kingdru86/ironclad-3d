extends RefCounted
## Notifications part "bell": the ALERTS button (bottom right, above the messenger launcher)
## with the unread count, and the list it opens. It shows while a player is signed in.
## Without this part there is no bell; the dashboard's Notifications button shows its plain page.

const NotificationsHub = preload("res://modules/notifications/provider.gd")
const NotificationBell = preload("res://modules/notifications/bell/notification_bell.gd")
const ID := "notifications-bell"

var bell


## Joins notifications. Does nothing when the notifications module is off.
func module_enable(_manager) -> bool:
	var hub = NotificationsHub.hub()
	if hub != null:
		hub.register(ID, self)
	return true


## Leaves notifications and removes the bell.
func module_disable(_manager) -> bool:
	_remove_bell()
	var hub = NotificationsHub.hub()
	if hub != null:
		hub.unregister(ID)
	return true


## Shows the bell while signed in and removes it when signed out.
func notifications_tick(_delta: float, app, hub) -> void:
	if not hub.signed_in():
		_remove_bell()
		return
	if bell == null or not is_instance_valid(bell):
		bell = NotificationBell.new()
		app.add_child(bell)
		bell.setup(app, hub)


## Opens the list. False when there is no bell (nobody is signed in).
func notifications_open_panel(_hub) -> bool:
	if bell == null or not is_instance_valid(bell):
		return false
	bell.open_panel()
	return true


func _remove_bell() -> void:
	if bell != null and is_instance_valid(bell):
		bell.queue_free()
	bell = null
