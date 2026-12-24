# Notifications client (`notifications` 1.2.0)

While a player is signed in it polls `/v1/notifications/list` every 30 seconds. The list
(ALERTS) opens from **MENU > SYSTEM > ALERTS** in the game (the core's `hud.system.alerts`
slot, titled `ALERTS (n)` with the unread count) and from the bell in the community's top bar.
There is no floating button. The list closes off the community and game screens. Entries mark
themselves read and take the player where they point; settings mute kinds of notification.
Switched off, SYSTEM has no ALERTS entry. Tests: `tests/notifications_bell_test.gd`,
`tests/system_menu_test.gd`.

1.3.0: UI slot `hub.count.NOTIFICATIONS` → the unread count, for the community's top bar badge.
