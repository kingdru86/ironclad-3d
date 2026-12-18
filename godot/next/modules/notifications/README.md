# Notifications family (client)

The client side of notifications is one parent module and three parts. Each part is its own
module with its own switch; it lists `notifications` as its dependency and lives in a sub-folder here.
The server module (`godot/server/modules/notifications/`) is unchanged: same routes, same data.

| Module | Folder | What it does | Switched off |
|---|---|---|---|
| `notifications` (parent) | `./` | Keeps the latest list, unread count and muted kinds; sends the read, clear and settings requests | No notifications at all |
| `notifications-delivery` | `delivery/` | Fetches the list while signed in: at once, every 30 seconds, and after every change | Nothing is fetched; the bell stays empty |
| `notifications-bell` | `bell/` | The ALERTS button with the unread count and the list it opens | No bell; the dashboard's Notifications button shows its plain page |
| `notifications-rules` | `rules/` | The per-kind "Tell me about" switches, and where each kind of entry takes you | No switches; choosing an entry only marks it read |

## How the parts plug in

The parent publishes a hub (`provider.gd`, Engine metadata `notifications_hub`) with the store
(`items`, `unread`, `muted`), a `changed` signal, and the requests (`request_list`, `mark_read`,
`clear_all`, `set_muted`). It calls these optional methods on the parts, in the order delivery,
bell, rules:

| Hook | When |
|---|---|
| `notifications_tick(delta, app, hub)` | every frame |
| `notifications_reply(result, hub)` | a `/v1/notifications/` reply arrived (after the store took a list) |
| `notifications_open_panel(hub)` | the dashboard's Notifications button was pressed |
| `notifications_settings(container, hub)` | the bell's list is built: add settings controls |
| `notifications_open_entry(item, hub)` | an entry was chosen (the parent has marked it read) |

Parts never call each other.

## Unchanged

Routes, data keys, the bell's look and position, the entry rows, the switches, and the
`open_panel()` entry point the dashboard uses.

## Tests

`tests/notifications_bell_test.gd`: everything on, the parent alone, each part with only the
parent, a part without its parent, and the module manager's start and stop order.
