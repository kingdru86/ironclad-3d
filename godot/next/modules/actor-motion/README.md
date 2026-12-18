# Actor Motion 1.1.0

Optional visual module for Godot 4.7.2. Install this folder and list its manifest after core-world in modules/modules.json. Disable actor-motion at restart for the baseline figures. No server module, persistence or migrations are needed. Removing the module leaves movement, collision, targeting and damage unchanged.

Player.glb and ScrapRaider.glb use 75 joints. RustHound.glb uses 45. Local movement uses the controller velocity and ground state. Remote avatars and monsters use observed displacement. The player controller faces -Z and the imported models face +Z. The module offsets player visuals by half a turn. Walk, Run, Idle and Fall loop. Jump, Land, Attack, Hurt and Down play once. Monsters disappear when the server removes them. Carrion uses the combat module's own attack and gaze controller.

## Extension points

The actor_visuals group contains visual anchors. actor_kind identifies player, rust_hound or scrap_raider. actor_key identifies local, p followed by the peer ID, or m followed by the monster ID. An anchor keeps its controller and physics. The module hides its placeholder meshes and attaches a child for the animated model.

The actor.action event carries key, action and optional focus in world coordinates. Combat sends visual feedback after server hit confirmation. Visual events never change stats or apply damage. Disable restores the original meshes and disconnects the handler.

## Verification

From godot/next after import, run Godot with --headless --script modules/actor-motion/test.gd. It checks all four local and replicated slots, skeleton counts, clips, combat cues, movement transitions and disable/re-enable behavior.

## 1.0.1 • Undead actors

The infected Rust Hound and ordinary walker reuse the Rust Hound and
Scrap Raider rigs with per-instance discolored materials. Disabling this
module restores the default combat shapes. Tests include both new aliases.

### Infected locomotion

The undead walker and infected Rust Hound use instance-local copies of idle and movement clips. The shared gait filter limits joint travel, holds one part of the stride longer and preserves the loop duration. Only use its rotation weights on tracks with identity rest rotations. The material overrides also read the models' vertex colors. Run `godot --headless --script tests/undead_gait_test.gd` from godot/next.

Optional anchor metadata `dress_model` is a trusted local Callable taking the replacement Node3D. It runs once after motion setup and before attachment. Use instance overrides to preserve shared model resources.

Non-player imported rigs use the shared medium target to bias Godot's native screen-space LOD selection. The original imported triangle count remains the upper bound. This leaves player detail unchanged.

The Rust Hound uses clip phase for chest, shoulder and hip deformation and a filtered directional coat. A dress_model callback may return its replacement ShaderMaterial to receive the same contraction parameter. The infected hound has a reduced range.

### Rust Hound close-ups in 1.0.6

The shared living and infected mesh now has 50,000 triangles, retaining four normalized weights, all 75 joints and the original animation data. This historical build predates the 45-joint conversion. To rebuild its source in a clean checkout with NumPy, run from the repository root.

```sh
git show cb95f4f:godot/next/modules/actor-motion/RustHound.glb > /tmp/original-hound.glb
python3 tools/refine_hound.py /tmp/original-hound.glb
```

### Rust Hound coat in 1.0.7

The dry coat uses distinct directions for the undercoat and longer hairs. Each frequency fades as it approaches a pixel, limiting highlights on distant fur without changing the imported rig or adding a sampler.

### Rust Hound coat in 1.0.8

Two filtered strand frequencies overlap to break up the bright tips in the coat. The existing vertex pigment is slightly desaturated. No additional texture or pass is needed.

### Shared raider and walker in 1.1.0

The living raider and infected walker share one 1.80 m ScrapRaider mesh.
The player keeps its existing rig. The walker receives the local dress
index through the visual anchor. No gameplay, network or save data changes.
The presentation layer exposes these controls.

- `set_layers` takes three vectors in the 0–1 range. Morph channels are
  necrosis, gauntness, bloating and trauma. Mask channels are cuts, blood,
  bruises and grime. Finish controls pallor, wetness, blood freshness
  and texture offset. All walkers share two 256 px maps and one material.
- `set_cuts` takes left arm, right arm, left leg and right leg.
  Zero leaves the limb intact. Values 1–3 select mid-humerus, mid-forearm
  and wrist or mid-femur, mid-tibia and ankle. UV2 stores limb and section.
  Preserve the split rings and joint weights on reimport. Distal triangles
  collapse in the vertex shader. A shared 208-triangle cap follows each
  active ring via BoneAttachment3D. Hidden geometry still costs vertex work.
- Leg injuries create a local AnimationTree for limp, drag or crawl.
  A stationary crawler holds its pose. Action clips take priority.
  These are visual states only. Run the module test, test_trauma.gd and
  the undead gait test after importing.

To rebuild from the repository root use NumPy, SciPy and Pillow.

```sh
src=$(mktemp -d)
git show f677563:godot/next/modules/actor-motion/ScrapRaider.glb > "$src/ScrapRaider.glb"
git show f677563:godot/next/modules/actor-motion/RustHound.glb > "$src/RustHound.glb"
git show f677563:godot/next/modules/foundry-west/BayHorse.glb > "$src/BayHorse.glb"
python3 tools/mobile_skins.py "$src"
python3 tools/walker_art.py "$src/ScrapRaider.glb"
```
