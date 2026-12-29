# combat (client)

Draws the monsters the server's `combat` module reports near the player and lets the
player fight them. It rides on the `world-network` module's connection (`listen`/`send`
on channel `combat`) and shows nothing while the world is offline or the module is off.

- Controls: Tab picks the next monster (nearest first); F or 1 attacks the target, or the
  nearest monster within 30 m, and keeps swinging on the class interval; Esc stops. The
  ATTACK button does the same on touch screens.
- Shows: monster bodies by kind with name and life bar, a target frame, floating damage
  numbers (gold for critical hits, red for damage taken, "Dodge"), refusals ("Too far
  away", "No fighting inside Foundry City"), own life in the HP orb and character plate,
  and a respawn panel that stops movement while defeated. The safe zone is outlined on the
  ground in light blue. An XP bar runs along the top of the action bar; earned XP and
  level-ups float above the player, and the character plate shows the current level.
- The server decides every outcome; the client only checks range and the swing interval to
  avoid sending requests it knows would be refused.
- Test: `godot/next/tests/combat_client_test.gd`.

## Carrion 0.1.1

The 75-bone Carrion model faces +Z. Attack snapshots carry clip, serial, elapsed milliseconds, locked heading and prey focus. The client extracts root translation to prevent double movement. Gait cadence follows smoothed ground speed. The eye bones follow the target in skull space. Mesh and maps are imported locally from carrion.glb. Run tests/combat_client_test.gd after importing the project.

## Combat 0.1.2

The optional actor-motion module can animate the Raider, Hound and player figures. Combat supplies actor_visuals anchors and emits actor.action on the event bus for confirmed attacks, hurt reactions and the local player's defeat and recovery. Gameplay also works with the original figures.

## Combat 0.1.3

Snapshots are also published on the event bus as `combat.snapshot` (`me` and the targeted monster's row) for display modules such as combat-hud.

Tap (phone) or left-click (PC) on a monster to target it and start fighting; the fight goes on
until it dies, you press Esc or pick another. Town guards are never targeted.

Creatures use Ember lighting. Target indicators and attack effects retain their own glow.
