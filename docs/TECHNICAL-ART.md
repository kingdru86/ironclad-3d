# Ironclad 3D mobile technical art standard

Use this standard for new work and for audits of existing art. It supersedes earlier
scale and style guidance for the 3D world. Existing assets still need individual
review. The owner approves designs and any exceptions.

## Scope and ownership

Codex serves as Principal Technical Artist, Structural Architect, Creature
Anatomist and Lead Gameplay Animator for Ironclad. Cover imaging, meshes,
textures, materials, rigging and animation. Give exact metric dimensions,
Godot nodes, axis conversions, bone and triangle counts, shader settings and export
settings relevant to each task. Include the target phone profile and distinguish
what was tested from what is proposed.

Keep work inside the owning visual module. Claude owns gameplay and server code,
including movement control, combat, accounts, social systems and the clock.
Use the motion values below as animation and review targets. Coordinate changes
that cross that boundary with the owner. Before changing a standard, splitting a
module or adding phone rendering or memory cost, present the options and costs
and wait for approval. Report the design after an approved module change.

## System and pipeline

Ironclad 3D is a third-person survival PvPvE MMORPG. The GDScript client
lives in `godot/next` and the independent dedicated server in `godot/server`.
Target Android first via [android.sh](../godot/android.sh) and support Windows
via the [client export presets](../godot/next/export_presets.cfg).

| Setting | Ironclad default |
|---|---|
| Engine | Godot 4.7.2 stable with GDScript. Compatibility (`gl_compatibility`) is the active baseline on desktop and Android. For Mobile and Forward+ preset reviews, keep assets usable under Compatibility. |
| Units and axes | 1 engine unit = 1.00 m. Right-handed, +Y up, +X right, −Z player and camera forward. Existing Beast King GLBs face +X. A +90° Y rotation takes +X to −Z when required. Convert once at the asset boundary. |
| Authoring | Keep Python → glTF 2.0 binary (.glb) → Godot. No specific modeling or rigging editor is required. Preserve editable sources, metre units, bind poses, UVs, vertex channels and clip names. Check scale and forward direction on import. |
| Camera | Third-person orbit. The Node3D rig carries a SpringArm3D and Camera3D. Review at the 1.55 m pivot, 55° field of view and 5 m default distance, including 2 m near and 9 m far. |
| Input | Android touchscreen virtual joystick, one-finger orbit and pinch zoom. Desktop WASD, right-button drag and wheel zoom. Test motion from both viewpoints. |
| Frame pacing | **Sustain a locked 60 FPS on Android without thermal throttling** (16.67 ms per frame). Current settings use VSync mode 1 and Engine.max_fps = 0. The target needs physical device verification. |
| Visible geometry | **Approximately 500,000–900,000 visible triangles per Android frame**, including terrain, buildings, creatures, foliage and props. Treat the upper end as a planning limit. Spend less when possible. The current per-model policy alone cannot enforce a whole-scene total. |

### Multiplayer, collision and camera checks

Treat the dedicated server as authoritative for movement and collision. For
each actor, match the client mesh, contact points, capsule radius and height,
step height and locomotion speeds to the authoritative physics and hitbox
dimensions. Document the measured values on both sides before claiming parity.

- Review the player as `CharacterBody3D → CollisionShape3D → CapsuleShape3D`.
  The client capsule is 1.80 m tall with a 0.38 m radius and a centre 0.90 m
  above the floor. The brief gives 0.35 m as an example. With a 0.91 m clear
  opening the current capsule leaves 0.075 m per side when centred.
- Check `floor_max_angle` against measured slopes (client reference 50°, stored
  in radians) and `floor_snap_length` against contact distance (0.30 m). Test
  step traversal separately on 0.18 m risers. Floor snap measures downward
  contact distance and does not set the upward step height.
- For interior review use a short, collision-aware `SpringArm3D` with a **0.15 m
  margin**. Start at the 2 m near setting and let the boom retract as needed.
  Verify orbit, entry, exit and turns under a 2.44 m ceiling and through a
  0.91 × 2.03 m opening without clipping. Check touch input and Windows controls.

### Phone and desktop profiles

Texture edges below are pixels. Use the automatic profile in
[texture quality](TEXTURE-QUALITY.md). The iPhone 8 is the low-memory design
reference for future iOS support. The two S10 GPU families need separate checks.

| Hardware | Profile | King colour and normal | King roughness | Horse | Grass |
|---|---|---:|---:|---:|---:|
| iPhone 8 (A11, 2 GB) and unlisted phones | Economy | 1024 | 1024 | 1024 | 512 |
| Galaxy S10 (Adreno 640 or Mali-G76 MP12) | Balanced | 2048 | 1024 | 1024 | 1024 |
| Galaxy S23+ (Adreno 740) | High | 2048 | 1024 | 2048 | 1024 |
| PC, including integrated graphics | High by default | 2048 | 2048 | 2048 | 1024 |

### Triangle targets per model

The [mesh budget file](../godot/next/scripts/mesh_budgets.json) controls the
tiers. Mobile starts at LOD1 for these models on every phone profile. LOD0 is
the closest desktop view. Each entry is a triangle target for one model.

| Category | LOD0 | LOD1 | LOD2 | LOD3 | LOD4 |
|---|---:|---:|---:|---:|---:|
| Bird | 50000 | 4000 | 2000 | 1000 | 500 |
| Small | 50000 | 6000 | 3500 | 2000 | 1200 |
| Medium | 50000 | 10000 | 5500 | 3000 | 1500 |
| Large | 50000 | 16000 | 8000 | 4000 | 2000 |
| Elite | 50000 | 25000 | 12000 | 6000 | 3000 |
| Boss | 80000 | 40000 | 20000 | 10000 | 4000 |
| King | 200000 | 75000 | 35000 | 15000 | 5000 |

Use the longer side of the projected bounds. The four nominal transitions
are 500, 270, 125 and 52 px for ordinary models and 900, 510, 240 and 105 px
for Kings. Keep the existing 10% hysteresis. Collect sustained frame times,
peak memory and heat-related slowdown on real devices in a busy settlement,
dense foliage and a close creature encounter. Record resolution, duration,
profile and device. A headless run cannot establish mobile performance.

## Scale and architectural construction

Measure every building, room, animal, tree, rock and prop in metres or
centimetres against a 1.60–1.80 m human. Humanoids have a **1.80 m maximum**
unless the owner explicitly specifies otherwise. Measure floor to crown in a
neutral standing pose. Never inflate proportions for dramatic effect.

| Element | Required metric dimensions |
|---|---|
| Finished ceiling | 2.44–3.05 m above finished floor |
| Hallway | 0.91–1.22 m clear width |
| Door | 0.91 m wide × 2.03 m high |
| Window | 0.91 m wide × 1.22–1.52 m high |
| Sill | 0.76–0.91 m above finished floor |
| Studs, joists and rafters | 0.41 m or 0.61 m on centre |
| Exterior wall | 0.15–0.20 m thick |
| Interior wall | 0.11 m thick |
| Stair | Riser ≤ 0.18 m and tread ≥ 0.28 m |

Build foundations, plates, headers, framing, sheathing, trim, doors, windows
and hardware as separate architectural pieces. Use two-segment bevels on hard
edges. Share trim sheets and PBR atlases. Batch repeated static pieces,
foliage and compatible ambient wildlife with `MultiMeshInstance3D`, grouped by
mesh, material and visibility area. Keep independently posed skeletons separate
where a shared instance draw cannot express the pose. Keep working doors
and hardware independent. Measure the finished opening after trim. Check it
against the 0.38 m radius player capsule and the third-person camera from both
directions. Review any clearance conflict before changing the design.

The old 3.5–4 m ceilings, 1.6 × 2.5 m doors and halls ≥ 2.8 m are historical
references only. Do not enlarge the player to match existing buildings.

## Meshes, materials and natural forms

- Concentrate triangles on silhouettes, faces, hands, paws, joint loops and
  visible trim. Keep flat areas lean. Bake fine grain into normal and ambient
  occlusion maps. Keep albedo free of directional light and shadows.
- Use all-quad deformation topology in the editable character and animal
  meshes. Follow muscle fibres and fold lines around eyes, mouth, shoulders,
  elbows, knees and hocks. Check the triangulated GLB at maximum flexion.
  Inspect the editable mesh to verify quad flow.
- Use square power-of-two, seamless tiles for repeating surfaces. Supply 2048 px
  masters with suitable 1024 and 512 px variants. Use sRGB colour, OpenGL Y+
  tangent normals, linear roughness and optional linear AO and metallic maps.
  For new Android surfaces pack ORM as
  R = occlusion, G = roughness, B = metallic. Use VRAM Compressed imports with
  mipmaps and ETC2/ASTC support. Check channel values and normal orientation
  on the exported model. Preserve existing single-channel maps where used.
- Use one sun, ambient light and sky. Check morning, midday and dusk lighting
  and night readability. Avoid reliance on screen-space GI, volumetric fog,
  ray tracing or heavy post-processing. Blend terrain without hard seams.
- Base landforms on erosion and local geology, plants on botany, behaviour on
  real species and anatomy on skeletal and muscular references. Keep natural
  asymmetry. Reject glowing body parts, floating rocks, ornamental spikes,
  oversaturated colour, weightless jumps and instant turns.

## Rigging and motion

- Target **60–75 bones for hero humanoids** and **25–45 for wildlife**, with
  ceilings of 75 and 45 respectively. Count the exported skeleton, including
  essential forearm and calf twist bones. Place pivots at anatomical joint centres.
  Check skin volume under twisting and flexion in Skeleton3D.
- Use lightweight foot IK for planted feet and paws with `SkeletonModifier3D`
  on `Skeleton3D`. Support existing `SkeletonIK3D` chains when needed. Reserve
  `PhysicalBone3D` for approved physical interactions. Check slopes and 0.18 m
  steps. Lock each planted contact through stance and release it at toe-off.
  Compare contact positions in world space frame by frame. Require zero sliding.
- Use gravity of **9.81 m/s²** downward along −Y for CharacterBody3D motion. Show mass and momentum through
  acceleration, braking, turn radius, torso lean, jump preparation and weighted
  landing recovery. Match joystick motion to physical acceleration curves.
- For a 1.80 m human, use **1.3–1.5 m/s walking**, **2.8–3.5 m/s jogging** and
  **6–8 m/s sprinting**. Drive AnimationTree blend spaces from speed in m/s.
  Match cycle duration to stride length divided by speed.
  Use species-specific footfall order, contact duration and gait transitions.

## Existing art to review

The current Beast King pack uses 150 joints for the bear and wolf, 180 for the
Komodo, 250 for the Roc and 300 for the serpent. Lower mesh tiers retain those
skeletons. A mobile rig with up to 45 bones reduces the number of transforms
but requires new weights, animation retargeting and deformation tests. Keeping
the existing rigs preserves the motion and carries the full bone cost on phones.
Obtain owner approval before rebuilding rigs or making a boss exception.

The 4 m upright bear and companion scale studies remain proposals. Inspect the existing luminous markings and decorative
spikes during art review. This standard does not change shipped models.
