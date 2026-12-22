# Messenger client (`messenger` 1.2.0)

A pop-out messenger: buddy list, one window per conversation and chat rooms, in the game's
iron window frame. It opens from **SOCIAL > MESSENGER** in the game, which shows unread
messages as `MESSENGER (n)` (`unread_total`). There is no floating launcher button. It polls
only while the module is on and a player is signed in, and closes everything on sign-out.
Tests: `tests/messenger_windows_test.gd`, `tests/system_menu_test.gd`.
