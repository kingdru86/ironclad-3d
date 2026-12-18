# Foundry West 1.0.0

Optional client exploration module for the two central row sectors of Sharktooth Island.
Install the directory and list its manifest in modules/modules.json after core-world.
Disable or remove its catalog entry before restarting to restore the original small world.
No account data, migrations, server permissions or network actions are added.

## World contract

The first enabled world_environment provider in catalog order with
build_environment(root: Node3D, environment: Environment) owns the scene for the
session. Parent generated objects to root and return a Rect2 of local X/Z
movement bounds. Optional build_map(hud, player, status) mounts a survey on
each entry to play. HUD children are discarded with the game screen.
Change providers at restart, not mid-session.

## Exploring

Spawn at Foundry City center. Travel west along the main road through the
gate at local x = -197. Cross into sector_2_3 at x < -250 and turn north
at x = -500 to enter the mill. North is negative local Z. The circular map
stays north up, showing the camera bearing and sector pair above island
coordinates referenced to the southwest corner. The city contains 48 lots,
22 with accessible ground floors including six guildhalls. The mill and
granary are additional buildings. These are blockout interiors. The cellar
dungeon, gameplay services and server enforcement of safe areas are pending.

Both adjacent sectors stay loaded. Static geometry uses district batches,
with smaller, distance-culled grass batches. surface.gdshader uses a seeded
noise texture, per-instance material IDs and a shared wind phase. Only foliage
and crop vertices sway. Static trunks and generated hillside collision remain fixed.
The wider island, streaming and device-specific performance tuning are future work.

Run from the repository root with a clean test user data directory:

    godot --headless --fixed-fps 60 --path godot/next --script modules/foundry-west/test.gd

The test boots with the pack disabled and enabled, checks the map rim, drives
the player through the west gate, and checks the perimeter, hills and doorway.
Use a rendered client to check wind and material appearance.

## 1.1.0 • Short grass

The base terrain, meadow strips and both hills share a dedicated 1024²
turf material with 2 m repeats in world XZ. Albedo is sRGB. Normal is
OpenGL +Y and roughness uses the red channel. Keep mipmaps and texture
repeat enabled. Wind remains on the separate blade geometry. To inspect
the tile under the player, walk north from the west road toward the mill.
