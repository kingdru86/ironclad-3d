# HUD Frames (`hud-frames` 0.2.0)

A UI theme for the in-game HUD in the gothic iron style: a chained iron hotbar frame whose ten
openings sit exactly on the slots (scaled from the slot spacing, so it fits any screen), a chained
ring with a skull on the life and mana orbs, and a skull plate on the MENU button. It only paints over what the core HUD already built (it moves and resizes nothing),
so layout stays in `scripts/screens/hud_layout.gd`.

It also answers two UI slots of the core in-game look (`scripts/screens/game_style.gd`):
- `game.style`: every in-game and pre-game button sits on the iron plate (tinted for hover,
  pressed and disabled); panels and item cells get frames once `art/panel_frame.png` (9-slice,
  48 px corners) and `art/slot_frame.png` (12 px corners) are added.
- `game.logo`: the title screen shows `art/title_logo.png` in place of the lettered title, once added.
- `game.backdrop`: the still picture behind the title (`art/title_background.png`) and the other
  screens before the game (`art/menu_background.png`, else the title picture), once added.
  Without them a dark painted backdrop is drawn; the live world is never shown there.

Switched off, or with its art missing, every replaced style comes back and the plain HUD shows.
Art: `art/` (hotbar_frame, orb_frame, button_plate), from the supplied HUD art; panel_frame,
slot_frame, title_logo, title_background and menu_background are optional.
Tests: `tests/hud_frames_test.gd`.
