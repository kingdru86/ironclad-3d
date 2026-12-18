# The Five Beast Kings • 0.7.0

Optional skinned model pack for Godot 4.7 Compatibility. One unit is one metre. The meshes stand on Y=0 and face +X. The two Bear stances have separate rest poses. Each King has a six-second breathing loop. A transition between stances and combat clips remain future animation work.

| Provider key | Sanctum | Element | Measurement |
|---|---|---|---|
| great_bear | The Hollow Peak | Earth / Tectonic | 30 m on all fours |
| great_bear_reared | The Hollow Peak | Earth / Tectonic | 55 m upright |
| dire_wolf | The Frozen Maw | Ice / Frost | 25 m at the shoulder, 50 m nose to tail |
| elder_komodo | The Ashen Crucible | Fire & Venom | 16 m high, 65 m long |
| roc | The Eye of the Tempest | Lightning & Wind | 40 m high, 120 m wingspan |
| world_serpent | The Sunken Trench | Water / Abyssal Tide | 8 m body diameter, 180 m along the coil |

The wolf's ears and ice rise above its shoulder. The serpent uses a 168 m curved axial path plus a 12 m head. Its bounding box measures the footprint of the coil.

## Installation and review

Keep the whole folder at `res://modules/beast-kings/` including the import settings and import script. The Ironclad client catalog lists `res://modules/beast-kings/manifest.json`. For a standalone Godot art review, import the project and open any GLB as an inherited scene. The editor hook enables vertex paint on all surfaces. Each model has hide and emissive surfaces with explicit LOD files. Open the provider version for the 2K relief and tone maps. Raw GLBs include vertex paint, emissive material, UVs and skinning.

In Ironclad, request the enabled provider with capability `beast_king_models` and call `create_model("roc")` or another key above. The caller owns the returned instance and releases it with its scene. No meshes load at module enable. Unknown keys and disabled providers return null. Disable through the module manager or remove the catalog entry and pack together at a restart boundary.

These are visual studies only. They do not add collision, AI, drops, quests or live spawns. Reserve these models for the hidden optional sanctums. Future encounters must start in slumber, track disturbance and deny free ambush damage before the rampage opener.

## Mesh and rig budgets

| Rest pose | LOD0 triangles | Joints |
|---|---:|---:|
| Bear | 199,982 | 150 |
| Reared Bear | 199,968 | 150 |
| Wolf | 199,986 | 150 |
| Komodo | 199,988 | 180 |
| Roc | 199,988 | 250 |
| Serpent | 199,986 | 300 |

Each LOD uses four skin influences per vertex. Articulated chains include the spine, jaws, limbs and species-specific tail, wings or coils. Secondary controls follow the nearest primary driver. The breathing test covers small displacements only. Large motion such as a dive or uncoiling needs a separate skinning review.

The client samples projected bounds every 150 ms. At approximately 900, 510, 240 and 105 pixels of coverage it changes to the 75k, 35k, 15k and 5k meshes. A 10% dead band avoids repeated switching at the boundary. The mesh changes on the existing skeleton, preserving playback. Geometry is cached per instance until freed. The full bone palette remains active at each level.

Use `create_model(key, first_tier, minimum_tier)` to choose initial detail and a permanent cost cap. Mobile defaults to LOD1 as the most detailed level. A distant spawn can start at 4 to avoid a full import. These are provisional limits pending profiling on Android hardware. The shared 2048² pelt, scute and feather maps use independent tone, tangent normal and roughness tiles.

## Authoring and testing

Run from the repository root with Python, NumPy, SciPy, Pillow and Godot 4.7 installed.

```sh
python3 tools/king_materials.py
python3 tools/beast_kings.py
godot --headless --path godot/next --editor --quit
godot --headless --path godot/next --script modules/beast-kings/test.gd
godot --path godot/next --rendering-method gl_compatibility --resolution 480x270 --script modules/beast-kings/render_test.gd
```

The generator checks the serpent centreline and diameter, close-up joint use and triangle budgets. The headless test checks lifecycle, all 30 meshes, weights and skeleton reuse. The last test needs a display and compares posed vertex arrays while sweeping an orthographic camera through every tier.

### Shared budgets

Keep `res://scripts/mesh_detail.gd` and `res://scripts/mesh_budgets.json` with the pack. The client reads the zoom thresholds and mobile minimum at startup. The generator uses the king triangle row and any optional species overrides from that same file. Changing the triangle counts of prebuilt assets requires regeneration. Camera zoom always selects existing assets automatically.

### Facial anatomy and materials

Each tier now has three surfaces. Plain vertex paint uses textured hide, a leading `!` in the generator marks luminous veins and irises, and `@` selects low-roughness non-emissive enamel for moist tissue, teeth and beaks. This adds one draw per visible King per material pass. Keep the ordering stable when regenerating. At long range the simplifier retains a representative of each surface while omitting small details. The Kings have contoured lids, pupil shapes and layered brows. Mammal whiskers grow from short-haired muzzle pads. The two reptiles have overlapping labial scales and uneven tooth lengths.

### Anatomy and rest motion in 0.5.0

The bear and wolf have shaped hocks, Achilles tendons, forearms and lateral thighs. The monitor has a throat fold, flanks and five splayed digits of differing lengths per foot. The Roc has paired flight muscles and opposing rear talons. The serpent has a flattened underside and a recessed dorsal line within the original diameter. Surface controls occupy the existing joint budget. The six-second breathing animation includes paired translation tracks with delayed shoulder and thigh response, keel expansion on the Roc and a travelling lateral wave through the serpent neck. Differential offsets cancel before the skull. This is a procedural rest pose study. Running, attacks and extreme flexion still require authored motion and weight review.

The deterministic material generator uses periodic coordinates for the 2048 px textures. Pelt includes long guard hairs, feathers have split vanes, and staggered scutes have raised keels. Each family now has an additional single-channel roughness texture. Profile residency on target phones before increasing the mobile cap.

[Godot Compatibility render sheet](../../../../docs/creature-anatomy.jpg) includes all six King poses with a 1.8 m player and selected fauna at independent camera scales. The fauna are frozen at the contraction test extreme.

### Maximum close-up detail in 0.6.0

The shared King target is 200,000 triangles, with the other tiers unchanged. The bear, wolf and Roc reserve 9,600 tapered locks each at tier zero. Scaled species spend the full budget on surface contours. Whole contours leave a small remainder. Run test.gd to check each native mesh against the configured ceiling.

### Surface maps in 0.7.0

The existing 3 m repeat uses 2048-square tone, OpenGL normal and roughness maps. The bear and wolf share a crossed undercoat with reflective guard tips. The Roc uses curved barbs, a raised shaft and split vane edges. The Komodo and Serpent share overlapping shields with a raised lip and keel. The procedural generator wraps both the spatial warp and staggered rows. Run tools/king_materials.py from the repository root, reimport in Godot, then run the module tests above. The new maps leave the rig, scales in metres and mesh tiers unchanged.
