# Messenger family

The pop-out messenger is one parent module and four parts. Each part is its own module with its
own switch; it lists `messenger` as its dependency and lives in a sub-folder here.

| Module | Folder | What it adds | Switched off |
|---|---|---|---|
| `messenger` (parent) | `./` | The launcher, the buddy-list frame (menus, your name and status, Profile button, status line), the themed window, one polling loop, closing everything on sign-out | No messenger at all |
| `messenger-friends` | `friends/` | The "Messenger" tab with your friends, the Add and IM buttons, the Contacts menu, "Show offline friends", friend requests from a room | No friends tab; ADD FRIEND in rooms is hidden |
| `messenger-im` | `im/` | Private chat windows, the unread count on the launcher, "Pop up new messages", refreshing the built-in Messages page | No chat windows; double-clicking a friend does nothing |
| `messenger-rooms` | `rooms/` | The "Chat Rooms" tab, creating a room, room windows | No rooms tab |
| `messenger-reports` | `reports/` | The reason picker and REPORT LAST under each chat window | No report controls |

The friend records and their routes (`/v1/friends`) stay in core; the friends part only shows them.
The staff review queue for reports belongs to the staff console.

## How the parts plug in

The parent publishes a hub (`provider.gd`, Engine metadata `messenger_hub`). A part registers when
it is switched on and unregisters when switched off. The desktop (`messenger_desktop.gd`) calls
these optional methods on the registered parts, always in the order friends, im, rooms, reports:

| Hook | When |
|---|---|
| `messenger_buddy(buddy, desktop)` | the buddy list is built: add tabs, tools, menus, View switches |
| `messenger_refresh(desktop)` | the buddy list opens and every 20 seconds |
| `messenger_poll(delta, desktop)` | every frame while not too many requests are waiting |
| `messenger_reply(result, desktop)` | a server reply arrived |
| `messenger_close(desktop)` | the session ended: free your windows |
| `messenger_open_chat(name, desktop)` | someone wants a private chat (im) |
| `messenger_befriend(name, desktop)` | someone wants to send a friend request (friends) |
| `messenger_chat_tools(window, desktop)` | a chat window was built (reports) |
| `messenger_chat_notice(text, desktop)` | show a line in every chat window (im) |
| `messenger_page_tick(delta, transport, peer)` | every frame, for the built-in Messages page (im) |

Parts never call each other. A room's double-click on a member asks the desktop to open a chat;
the desktop asks whichever part offers chats and does nothing when none does. When a part comes
or goes, the open buddy list is built again so it only shows what is switched on.

## Unchanged

Routes, data keys, the window's look, the order of tabs, menus and toolbar buttons, and the
`app.messenger_desktop` / `app.messenger_active()` entry points used by core and the
notifications bell.

## Tests

- `tests/messenger_family_test.gd`: the parent alone, all parts, each part with only the parent,
  a part switched off while its windows are open, and the module manager's start and stop order.
- `tests/messenger_windows_test.gd`: the chat and room windows themselves.
