# HUD Frames (`hud-frames` 0.1.0)

A UI theme for the in-game HUD in the gothic iron style: a skull plate behind the hotbar, an iron
square on every slot, a chained ring with a skull on the life and mana orbs, and a plate on the
MENU button. It only paints over what the core HUD already built (it moves and resizes nothing),
so layout stays in `scripts/screens/hud_layout.gd`.

Switched off, or with its art missing, every replaced style comes back and the plain HUD shows.
Art: `art/` (bar_plate, button_plate, slot_frame, orb_frame), cut from the supplied frame sheet.
Tests: `tests/hud_frames_test.gd`.
