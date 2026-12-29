# touch-controls (client) 0.1.0

Phone controls for the 3D world.

- **Move:** put a finger anywhere on the left half of the screen; the first touch point is the
  centre of an invisible stick, drag to walk (up is forward).
- **Look:** drag on the right half to turn the camera. Both thumbs work at once.
- **Skills:** the hotbar holds the spells this character has learned (events `combat.spells` and
  the snapshot's `spells`), in the order Thunder, Heal, Shock Burst, Repair Pulse, Phase Drive;
  learning one rebinds it. Slots cast when tapped and grey out while cooling down. Casting goes through the combat client (event `combat.cast`).
- Buttons and panels take their own touches first; only touches the interface leaves alone
  reach the stick and the look area.
- While the module is on, the old arrow pad is not built, and Jump and Attack move to the
  right thumb. Turn the module off to get the old pad back.
- Test: `godot/next/tests/touch_controls_test.gd`.
