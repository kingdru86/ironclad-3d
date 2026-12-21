# Actor Motion 1.0.0

Optional visual module for Godot 4.7.2. Install this folder and list its manifest after core-world in modules/modules.json. Disable actor-motion at restart for the baseline figures. No server module, persistence or migrations are needed. Removing the module leaves movement, collision, targeting and damage unchanged.

Player.glb, ScrapRaider.glb and RustHound.glb have 75 joints each. Local movement uses the controller velocity and ground state. Remote avatars and monsters use observed displacement. The player controller faces -Z and the imported models face +Z. The module offsets player visuals by half a turn. Walk, Run, Idle and Fall loop. Jump, Land, Attack, Hurt and Down play once. Monsters disappear when the server removes them. Carrion uses the combat module's own attack and gaze controller.

## Extension points

The actor_visuals group contains visual anchors. actor_kind identifies player, rust_hound or scrap_raider. actor_key identifies local, p followed by the peer ID, or m followed by the monster ID. An anchor keeps its controller and physics. The module hides its placeholder meshes and attaches a child for the animated model.

The actor.action event carries key, action and optional focus in world coordinates. Combat sends visual feedback after server hit confirmation. Visual events never change stats or apply damage.

The actor.hold event carries key and model (a res:// .glb path, or "" for none). A player-rig actor
holds that model in its right hand, placed where the rig's own built-in blade sits and turned the
same way (the model's blade along +Y with its grip at the origin), and the built-in blade is shrunk
away by a SkeletonModifier3D (hide_blade.gd). An empty or invalid path gives the built-in blade back.
The request is remembered, so it also applies to a model installed later. Disable restores the original meshes and disconnects the handler.

## Verification

From godot/next after import, run Godot with --headless --script modules/actor-motion/test.gd. It checks all four local and replicated slots, skeleton counts, clips, combat cues, movement transitions and disable/re-enable behavior.
