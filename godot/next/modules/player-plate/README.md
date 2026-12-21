# Player Plate (`player-plate` 0.1.0)

The top-left plate of the in-game HUD: a round portrait with the character's level on a badge,
and beside it three slanted rows: **Power** (Battle Power of the gear worn), the character's
**name**, and its **class** with how many timed **effects** are on it. Tapping the portrait opens
the character sheet. It uses the core in-game look (`scripts/screens/game_style.gd`).

It only displays what other modules publish, so each part falls back on its own:

| Shows | From | Without it |
|---|---|---|
| level, effects | `combat.snapshot` (combat client) | level 1, Effects x0 |
| Power | `items.worn` (items client) | Power 0 |
| portrait | the `profile.avatar` UI slot (profile-avatars) | the class initial |
| opens the sheet | core `hud.open` {"panel": "character"} | nothing happens |

Switched off, the top-left corner is empty again. It stores nothing.
Rules (layout, text) are in `plate_model.gd`. Tests: `tests/player_plate_test.gd`.
