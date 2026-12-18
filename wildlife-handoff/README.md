# Ironclad 3D wildlife handoff

## Carrion

![Carrion in the animation viewer](carrion.png)

[Gameplay GLB](../godot/next/modules/combat/carrion.glb) · [Close-up GLB](Carrion.glb)

The rigs contain 75 bones. Both versions face +Z with Y up. The gameplay mesh uses 80,500 triangles and the close-up mesh uses 218,132. Both include Idle, Walk, Run, Bite, Claw Swipe, Pounce and Roar. Use the embedded material with vertex color multiplication. Aim EyeL and EyeR in skull space. Pounce travels 1.25 m on Root. Extract this translation if the game moves the actor.

This branch is based on the combat checkout at 6bbab72. Combat 0.1.1 includes server-controlled alternate spawns, attack timing, gaze and movement playback. The default is a 25% roll on each northwest hound slot at spawn and respawn. The client and server combat tests and UDP world test passed on Godot 4.7.2. The combat server test reported leftover resources on shutdown. Use the individual assets and adapt the integration for divergent Foundry West builds. Avoid replacing the Wildlife controller or overwriting newer work.

## Bay horse

![Bay horse in the animation viewer](horse.png)

[Horse GLB](../godot/next/modules/foundry-west/BayHorse.glb)

This replacement candidate was modeled from the paddock reference. Its 75 bones include articulated legs, fetlocks, hooves, neck, ears, mane and tail. The horse has 84,856 triangles. Preserve the game's actor origin, pathing and paddock limits. All eight clips loop in place. Match Walk, Trot and Gallop to approximately 1.15, 3.18 and 7.93 m/s at playback rate 1. Use Idle, Graze, Paw, Alert and Swish while standing. Test the hoof contacts and grazing height on local terrain. The replacement has been viewed in a standalone player and is installed in the Foundry West South Paddock.
