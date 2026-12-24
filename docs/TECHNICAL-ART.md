# Ironclad 3D mobile technical art standard

Use this standard for new work and for audits of existing art. It supersedes earlier
scale and style guidance for the 3D world. Existing assets still need individual
review. The owner approves designs and any exceptions.

## Scope and ownership

The Principal Technical Artist, Architect, Anatomist and Lead Animator owns
concept reference, imaging, modelling, anatomical and structural topology,
UVs, texture packing, skinning, blendshapes and keyframes. Work in the
offline art pipeline. Deliver GLBs, maps, metric dimensions, clip metadata
and test evidence. Claude handles all Godot runtime code, GDScript, network
and server integration. Never change those files as part of art delivery.

Keep approved assets and their consumers intact until handoff. Ask the
owner before changing standards, splitting a module or increasing phone
rendering or memory costs. Give options and costs and wait for approval.
Document the structure of every approved new module or split.

## System and pipeline

Ironclad 3D is a third-person survival PvPvE MMORPG. The GDScript client
lives in `godot/next` and the independent dedicated server in `godot/server`.
Target Android first via [android.sh](../godot/android.sh) and support Windows
via the [client export presets](../godot/next/export_presets.cfg).

| Setting | Ironclad default |
|---|---|
| Engine | Godot 4.7.2 stable with GDScript. Compatibility (`gl_compatibility`) is the active baseline on desktop and Android. For Mobile and Forward+ preset reviews, keep assets usable under Compatibility. |
| Units and axes | 1 engine unit = 1.00 m. Right-handed, +Y up, +X right, −Z player and camera forward. Deliver all new GLBs facing −Z with transforms applied and unit scale (1, 1, 1). Legacy King exports in the separate art branch face +X. Bake a +90° Y conversion into geometry, normals, tangents, skin, bind matrices and motion together for a new handoff. Do not apply it twice. |
| Authoring | Keep Python → glTF 2.0 binary (.glb) → Godot. No specific modeling or rigging editor is required. Preserve editable sources, metre units, bind poses, UVs, vertex channels and clip names. Check scale and forward direction on import. |
| Camera | Third-person orbit. Review at the 1.55 m pivot, 55° field of view and 5 m default distance, including 2 m near and 9 m far. |
| Input | Android touchscreen virtual joystick, one-finger orbit and pinch zoom. Desktop WASD, right-button drag and wheel zoom. Test motion from both viewpoints. |
| Frame pacing | **Sustain a locked 60 FPS on Android without thermal throttling** (16.67 ms per frame). The target needs physical device verification. |
| Visible geometry | **Approximately 500,000–900,000 visible triangles per Android frame**, including terrain, buildings, creatures, foliage and props. Treat the upper end as a planning limit. Spend less when possible. The current per-model policy alone cannot enforce a whole-scene total. |

### Handoff review

Frame the turntable from front, side and overhead with a 1.80 m reference.
Supply local bounds, skeleton hierarchy and bind pose, socket names, UV
channels, bone and triangle totals for each LOD, material slots, clip lengths,
speeds and plant intervals. Verify a clean Godot 4.7.2 import. Label visual
review and physical device measurements separately. Coordinate any pivot,
camera clearance, collision or animation speed mismatch with the owner
and integration team. Keep existing controllers and scenes unchanged.

### Phone and desktop profiles

Texture edges below are pixels. These profiles describe the legacy art library. The iPhone 8 is the low-memory design
reference for future iOS support. The two S10 GPU families need separate checks.

| Hardware | Profile | King colour and normal | King roughness | Horse | Grass |
|---|---|---:|---:|---:|---:|
| iPhone 8 (A11, 2 GB) and unlisted phones | Economy | 1024 | 1024 | 1024 | 512 |
| Galaxy S10 (Adreno 640 or Mali-G76 MP12) | Balanced | 2048 | 1024 | 1024 | 1024 |
| Galaxy S23+ (Adreno 740) | High | 2048 | 1024 | 2048 | 1024 |
| PC, including integrated graphics | High by default | 2048 | 2048 | 2048 | 1024 |

### Android triangle budgets

| Subject | Triangles for the detailed mobile presentation | Bones |
|---|---:|---:|
| Hero humanoid | 18,000–35,000 | 60–75 |
| Large animal | 12,000–25,000 | 25–45 |
| Ambient wildlife | 1,500–4,000 | 25–45 |

Count simultaneous visible layers and equipment. Include all helper and
twist joints. Use lower counts at distance. Existing desktop masters and
legacy tier settings do not override these Android budgets. Flag
boss exceptions for owner review. Keep the 60 FPS target separate from
any result until tested on device under sustained load.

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
| Stair | Riser ≤ 0.18 m, tread ≥ 0.28 m, clear width ≥ 0.91 m |
| Handrail | 0.86–0.96 m high |

Build foundations, plates, headers, framing, sheathing, siding, trim,
hinged doors, windows and hardware as separate submeshes. Put door origins
on the true hinge axis. Measure finished openings after trim. Use clean
two-segment bevels and shared trim-sheet UVs. Check the framing grid,
threshold, stair nosings and handrail against a 1.60–1.80 m person.

## Forest and urban planting kits

- Group 3–7 trees per ecological cluster. Use mature trees 15–22 m tall,
  understory saplings 5–10 m tall and perimeter shrubs 1–2.5 m tall.
- In walkable woods keep lower trunks clear for 2.2–3.0 m under dense
  canopies. Confine 0.5–1.4 m ferns and brambles to 1.0–1.5 m root rings
  around trunks, boulders and fallen logs. Use 0.35–0.60 m log diameters.
  Leave wildlife trails 1.2–1.8 m clear, including projecting branches.
- Town assets share one botanical atlas. Use groundcover 0.05–0.30 m,
  low shrubs 0.45–0.91 m below actual sill height and hedges 1.10–1.65 m.
  Fit 1.22 × 1.22 m sidewalk pits, offset foundations by 0.30 m and
  shape planting for fence lines, curb gutters and cracks in asphalt.

## Meshes, materials and natural forms

- Cite two or three real species per animal design. Record scientific names,
  the primary species, sources for measured dimensions in metres, and what
  each comparison informs. Keep posture, dentition, footfall and body plan
  taxonomically correct for vertebrates and invertebrates. Identify any
  approved fictional size separately from the reference animal.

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

## Shared humanoid and injury layers

Use one high-detail 1.80 m base and one master skeleton across players,
NPCs and all infected appearances. No separate zombie bodies. Use changes
consistent with necrosis, dehydration, rigor, tendon contracture, trauma,
atrophy or plausible hypertrophy. Maintain the height cap in every variant.
No glowing eyes, pustules, exaggerated anatomy or decorative spikes.

| Layer | Export contract |
|---|---|
| Shape keys | `morph_gaunt`, `morph_bloated`, `morph_hunched`, `morph_jaw_trauma` in 0.0–1.0, neutral at zero |
| `trauma_mask.png` | Linear RGBA data with fresh cuts in R, dried blood in G, bruising or livor in B and dirt in A. Preserve alpha as data. Layer over shared skin ORM. |
| Garments | Independent skinned tattered layers on the same Skeleton3D, matching shapes and UVs with alpha-cutout wear |
| Rings | Continuous matched loops on both sides at mid-humerus, mid-forearm, wrist, mid-femur, mid-tibia and ankle |
| Caps | One independently named submesh per site under the retained parent joint. Each must be below 500 triangles including bone end, muscle cross-section and torn cuff. |

Deliver ring IDs, child groups, parent joints, cap names and neutral
visibility to Claude. Inspect the seam under every shape and bent joint.
Claude handles layer selection, hiding or collapsing distal sections,
visibility toggles and state changes after import.

## Rigging and motion

Place true joint pivots and bilateral `forearm_twist` and `calf_twist`
bones on the shared rig. Check volume at elbows, wrists, knees, ankles and
hocks. Keep up to four normalized skin influences per vertex. Keyframe
gravity at 9.81 m/s² along −Y in flight. Show weight, acceleration, momentum,
anticipation, turning lean, follow-through and landing recovery.

| Human locomotion | Target travel speed |
|---|---:|
| Walk | 1.4 m/s |
| Jog | 3.1 m/s |
| Sprint | 6.8 m/s |

Bake either root travel or an in-place cycle. Stride equals cycle duration
times speed. Include injured limp, one-legged drag and crawl cycles.
Use species-specific footfall order for animals. Check world-space
contacts frame by frame after restoring travel to in-place motion. Target
zero sliding through stance. Test slopes and 0.18 m steps separately
during integration. Never infer contact quality from clip names.

## Existing creature art

See the [King art study](https://github.com/kingdru86/ironclad-3d/tree/8bce5700ed6611d303c8a3ce498892dc8f789921/godot/next/modules/beast-kings) for
previously approved mythical sizes and rest poses. Judge the Komodo by
length, bear by stance, Roc by crown height and span independently, and
serpent by coiled footprint. Previous scale studies do not grant new
exceptions. Keep King and other legacy rig conversions separate from live
game assets until their handoffs are reviewed.


## Reference handoff

The [humanoid study](../art/humanoid/README.md) includes a GLB, editable
offline source, channel assignments, cut-ring and clip metadata, and a
validator. It is a review asset outside both applications.
