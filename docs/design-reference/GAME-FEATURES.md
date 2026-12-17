# IRONCLAD game features

## Saved loadouts

Each robot can save five named equipment layouts. A loadout stores item IDs for all equipped slots in the existing account-owned `robot_saves` payload. Save, equip, and delete operations run through `/api/items`; ordinary build saves cannot alter the inventory or loadout list. Applying a loadout rechecks item ownership, required components, and the two Crafted Mythic limit.

## Reactor abilities and match results

`Q` activates Player 01's reactor ability; `O` activates Player 02's. Touch controls include a Core button. Fusion Cell restores energy, Singularity Core briefly increases damage, and Immortal Heart projects a temporary shield. Each has a 12 second cooldown. The match report tracks hits, damage by type, criticals, healing, core contributions, Void marks, and vent damage across rounds.

## Arenas

The Foundry retains the original four cover blocks. Crossfire opens two long lanes. Reactor Core has two heat vents that damage robots standing in them. The chosen map is saved with Player 01's build. NPC pathing receives the selected map's cover geometry.

## Online friend rooms

Both players sign in and save a Player 01 robot. A host creates an eight character code and a guest joins it. D1 stores the room, the two account-owned robot snapshots, guest controls, and host match state. The host runs the existing combat simulation and sends state to the guest roughly four times per second; the guest sends controls at the same rate. The room code grants access only to its two authenticated participants. Rooms expire after 20 minutes without host updates. Friend matches are unranked and host authoritative. This is private code play, with no public matchmaking or leaderboard.

## Existing equipment balance

New item stat ranges, drop weights, and several workshop odds remain unset as documented in `ITEM-SYSTEM.md`. These additions do not change those values.
