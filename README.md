# Game Collections module (`library` 1.0.0)

A plug-in module pair for the Ironclad module host (Godot 4): a per-player **game library**
with favourites and named **collections**, and the **Collections** page that shows it.
Taken out of Ironclad: New World on 2026-12-22, unchanged, to be offered on its own.

## What it does

- A server-side catalog of registered games (module config `catalog`).
- Each player adds games from the catalog to their library, stars favourites and saves named
  collections of their games. Everything is private to the player.
- Limits and validation on the server: unknown games, bad names (control characters, over 32
  characters), duplicates and other players' libraries are refused; removing a game takes it
  out of every collection.

## Contents

| Path | What it is |
|---|---|
| `server/modules/library/` | Server module (route prefix `/v1/library/`), manifest and code |
| `client/modules/library/` | Client module: provider and the Collections page |
| `client/scripts/module_page.gd` | Base class the page extends (from the host project) |
| `tests/library_page_test.gd` | Client page test against a stand-in connection |
| `tests/library_http_section.py` | The HTTP checks, for the host project's test harness |

## Server API (signed-in player)

`GET /v1/library/mine` → `{games:[{id,name,available,favorite}], catalog:[{id,name}], collections:[{name,games}]}`
`POST /v1/library/add {game_id}` · `/remove {game_id}` · `/favorite {game_id, favorite: bool}`
`POST /v1/library/collection/save {name, games:[ids]}` · `/collection/delete {name}`

## Installing in a host project

1. Copy `server/modules/library` into the server's `modules/` and add its manifest to `catalog.json`.
2. Copy `client/modules/library` into the client's `modules/` and add its manifest to `modules.json`.
   The page extends `res://scripts/module_page.gd`; copy `client/scripts/module_page.gd` if the
   host has no such base.
3. The client registers the UI slot `page.library`; open it from the host's navigation.
4. Data lives in the module's own document (namespace `library`); removing the module keeps it.

Requires the host's `core-auth` (signed-in player) and the module host's document store.
