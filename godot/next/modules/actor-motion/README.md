# Actor Motion 1.1.0

Optional visual module for Godot 4.7.2. Install this folder and list its manifest after core-world in modules/modules.json. Disable actor-motion at restart for the baseline figures. No server module, persistence or migrations are needed. Removing the module leaves movement, collision, targeting and damage unchanged.

Player.glb, ScrapRaider.glb and RustHound.glb have 75 joints each. Local movement uses the controller velocity and ground state. Remote avatars and monsters use observed displacement. The player controller faces -Z and the imported models face +Z. The module offsets player visuals by half a turn. Walk, Run, Idle and Fall loop. Jump, Land, Attack, Hurt and Down play once. Monsters disappear when the server removes them. Carrion uses the combat module's own attack and gaze controller.

## Extension points

The actor_visuals group contains visual anchors. actor_kind identifies player, rust_hound or scrap_raider. actor_key identifies local, p followed by the peer ID, or m followed by the monster ID. An anchor keeps its controller and physics. The module hides its placeholder meshes and attaches a child for the animated model.

The actor.action event carries key, action and optional focus in world coordinates. Combat sends visual feedback after server hit confirmation. Visual events never change stats or apply damage.

The actor.hold event carries key, model (a res:// .glb path, or "" for none) and an optional hand
("right", the usual one, or "left"). The actor holds that model where the rig's grip bone sits (Blade
under RHand, BladeL under LHand) and turned the same way (the model's blade along +Y with its grip at
the origin). A rig without that bone holds nothing there. Holding something in the right hand shrinks
the rig's own built-in blade away with a SkeletonModifier3D (hide_blade.gd). An empty or invalid path
empties the hand. Requests are remembered, so they also apply to a model installed later.

The actor.body event carries key and model: that actor uses this rig instead of the one for its kind
("" gives the usual one back). The rig needs the same bone and animation names. Whenever a model is
installed, actor.built goes out with key, kind, path and the model node, so another module can dress it.

Models that keep their colours on the mesh are drawn with painted.gdshader. The default material
ignores those colours, which made every character white.

Disable restores the original meshes and disconnects the handler.

## Verification

From godot/next after import, run Godot with --headless --script modules/actor-motion/test.gd. It checks all four local and replicated slots, skeleton counts, clips, combat cues, movement transitions and disable/re-enable behavior.

`actor.hold` takes an optional `grip`: `"upright"` turns the held model a quarter turn to stand up
(crossbows, quivers); omitted, it points ahead like the sword.
`"float"` (orbs) and `"float_read"` (tomes) are for the left hand: the arm reaches out in front with
the palm up and the fingers open, and the item floats about 16 cm above the palm, bobbing gently.
An orb turns slowly; a tome tips back toward the caster like an open page. This needs the rig's
LArm, LElbow, LHand and finger bones (any rig without them holds nothing there), and it works the
same for the local player, other players and townsfolk. Senders prefer `<kind>_float.glb` (a bare
orb, an open tome) when it exists.
`"stand"` carries a bow in either hand the way an archer walks with one: gripped in the closed
hand, standing straight up beside the body with a slight forward lean, string toward the body,
whatever the arm is doing (stand_hold.gd).
`"two_hand"` (sent for the right hand) holds a staff or glaive with both hands: the right hand low
in front of the hip, the left hand 42 cm higher up the shaft, the shaft slanting up across the
body. Both arms are bent onto it with a two-bone reach after each animation step, so walking never
tips it (two_hand_hold.gd). It replaces the arms' own animation while held.

Painted actors and held equipment use Ember lighting.
