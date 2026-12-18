# The Five Beast Kings • 0.11.3

Optional skinned model pack for Godot 4.7 Compatibility. One unit is one metre. The meshes stand on Y=0 and face +X. The two Bear stances have separate rest poses. Each King has a six-second breathing loop. A transition between stances and combat clips remain future animation work.

| Provider key | Sanctum | Element | Measurement |
|---|---|---|---|
| great_bear | The Hollow Peak | Earth / Tectonic | 2.86 m high on all fours, 4.95 m upright |
| dire_wolf | The Frozen Maw | Ice / Frost | 3.39 m overall height, 5.68 m length |
| elder_komodo | The Ashen Crucible | Fire & Venom | 1.10 m high, 7.80 m long |
| roc | The Eye of the Tempest | Lightning & Wind | 2.30 m foot to crown, 6.40 m wingspan |
| world_serpent | The Sunken Trench | Water / Abyssal Tide | 2.26 m high, 4.25 × 4.80 m coiled footprint |

These are rest-pose mesh bounds at LOD0 in metres, including the Komodo’s tongue.
For a 1.80 m observer use a 1.66 m eye line. The Komodo dragon
carries its jaw at 0.76 m and its eyes at 1.01 m. The wolf
looks out from 2.45 m and the bear from 2.38 m on all fours or 4.47 m upright.
The alert posture moves the neck and skull together with their bind joints,
leaving the feet planted. The generator’s wolf height input precedes the neck lift.
Test both eyes and the Komodo’s lower jaw on all five tiers before approval.
The Roc’s frame is measured from its feet to the top of the skull.
The outer wing reach is set independently of body height. The raised
tips reach 2.81 m and fine crown feathers may extend 3 cm above the skull.
The serpent's dimensions describe the folded pose only. Each asset uses a uniform conversion from sculpt space,
including skin, bind matrices and animation offsets. Both bear poses use
the same scale. Regenerate them together in the order in the generator.
Do not apply the old preview multipliers to the new files.

### Elder Komodo anatomy

Follow the proportions of a Komodo dragon (*Varanus komodoensis*).
Use the side and overhead views together. The art targets below are
projected rest-pose dimensions along +X. They are estimates for a
scaled-up animal, not measurements taken along a live animal’s spine.

| Landmark | Target |
|---|---:|
| Tail tip to vent (Tail0) | 3.69 m |
| Vent to snout | 3.69 m |
| Skull joint to snout, included in the preceding span | 0.67 m |
| Free forked tongue | 0.42 m |
| Cheek and trunk widths | 0.46 m and 0.97 m |

The relative lengths use the [adult sample in Table 1](https://api.jomardpublishing.com/api/main/articles/view?source=storage%2Fjournals%2Fadvances-in-biology-earth-sciences%2Fissues%2Fpdf%2F2025%2Fmorphometric-and-nutritional-assessment-of-komodo-dragons-varanus-komodoensis-ouwens-1912-on-komodo-island-implications-for-size-variation-and-conservation.pdf)
and [individual tail measurements](https://www.mdpi.com/2076-2615/14/15/2142)
as guides. Head length is about 18% of snout-to-vent length. Use the same
tail stations for skin and joints. The shoulder to skull joint span is
about 0.90 m and the crown sits about 10 cm above the shoulders.
Keep the forelimbs bowed, elbows back and hind knees forward. The limb
contours and rig share the same joint centres. Keep the upper jaw as the
second contour for its radial UV mapping. Avoid lifting the head to the
height of a standing human or stretching the neck after skinning.

To rebuild only this animal, run `python3 -c 'from beast_kings import komodo; komodo()'`
from `tools/`, then reimport in Godot. The model test checks all five
tiers for a clear throat, planted feet, eye line and jaw height. The
42-joint count is unchanged. Use the updated rest transforms for new clips.

## Installation and review

Keep the whole folder at `res://modules/beast-kings/` including the import settings and import script. The Ironclad client catalog lists `res://modules/beast-kings/manifest.json`. For a standalone Godot art review, import the project and open any GLB as an inherited scene. The Godot editor import hook and runtime provider use the same hide material settings and external 2K textures. Keep the whole module together when inspecting it. Raw GLBs include vertex paint, non-emissive pigment, UVs and skinning.

In Ironclad, request the enabled provider with capability `beast_king_models` and call `create_model("roc")` or another key above. The caller owns the returned instance and releases it with its scene. No meshes load at module enable. Unknown keys and disabled providers return null. Disable through the module manager or remove the catalog entry and pack together at a restart boundary.

These are visual studies only. They do not add collision, AI, drops, quests or live spawns. Reserve these models for the hidden optional sanctums. Future encounters must start in slumber, track disturbance and deny free ambush damage before the rampage opener.

## Mesh and rig budgets

| Rest pose | LOD0 triangles | Joints |
|---|---:|---:|
| Bear | 199,998 | 40 |
| Reared Bear | 199,978 | 40 |
| Wolf | 199,992 | 45 |
| Komodo | 199,956 | 42 |
| Roc | 199,984 | 44 |
| Serpent | 199,976 | 44 |

The simplified rigs retain primary anatomical chains, jaw, breathing
and muscle drivers. Wing feathers move with the wing. The serpent uses
37 axial controls. The previous 150–300 joint skeletons are incompatible
with this set. Update every mesh tier and rest animation together.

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

Each tier now has three surfaces. Plain vertex paint uses textured hide, a leading `!` in the generator marks matte pigment and irises, and `@` selects low-roughness non-emissive enamel for moist tissue, teeth and beaks. This adds one draw per visible King per material pass. Keep the ordering stable when regenerating. At long range the simplifier retains a representative of each surface while omitting small details. The Kings have contoured lids, pupil shapes and layered brows. Mammal whiskers grow from short-haired muzzle pads. The serpent has overlapping labial plates. The Komodo has a continuous upper lip and short recurved teeth.

### Anatomy and rest motion in 0.5.0

The bear and wolf have shaped hocks, Achilles tendons, forearms and lateral thighs. The Komodo has a throat fold, flanks and five splayed digits of differing lengths per foot. The Roc has paired flight muscles and opposing rear talons. The serpent has a flattened underside and a recessed dorsal line within the original diameter. Surface controls occupy the existing joint budget. The six-second breathing animation includes paired translation tracks with delayed shoulder and thigh response, keel expansion on the Roc and a travelling lateral wave through the serpent neck. Differential offsets cancel before the skull. This is a procedural rest pose study. Running, attacks and extreme flexion still require authored motion and weight review.

The deterministic material generator uses periodic coordinates for the 2048 px textures. Pelt includes long guard hairs, feathers have split vanes, and staggered scutes have raised keels. Each family now has an additional single-channel roughness texture. Profile residency on target phones before increasing the mobile cap.

Historical [Godot Compatibility render sheet](../../../../docs/creature-anatomy.jpg) includes all six King poses with a 1.8 m player and selected fauna at independent camera scales. The fauna are frozen at the contraction test extreme.

### Maximum close-up detail in 0.6.0

The shared King target is 200,000 triangles, with the other tiers unchanged. The bear, wolf and Roc reserve 9,600 tapered locks each at tier zero. Scaled species spend the full budget on surface contours. Whole contours leave a small remainder. Run test.gd to check each native mesh against the configured ceiling.

### Surface maps in 0.7.0

The original 3 m repeat used 2048-square tone, OpenGL normal and roughness maps. The bear and wolf share a crossed undercoat with reflective guard tips. The Roc uses curved barbs, a raised shaft and split vane edges. The Komodo and Serpent share overlapping shields with a raised lip and keel. The procedural generator wraps both the spatial warp and staggered rows. Run tools/king_materials.py from the repository root, reimport in Godot, then run the module tests above. The new maps leave the rig, scales in metres and mesh tiers unchanged.

### Hide, groom and silhouette in 0.8.0

The Elder Komodo has a continuous monitor skull and lip, hooded eyes, an ear opening, loose neck folds, a forked tongue and low basalt scutes with ember seams. The axial skin weights account for the distance from the spine to the outer skin. The Dire Wolf has a continuous collar and muzzle, curved ears and narrower guard locks. The groom follows the surface tangent and blends the lighting normals along each lock. The ice crystals are separate from the mane.

All five Kings use three shared 2048-square material families with mipmaps. Staggered, irregular scale cells replace the rigid shield grid. Directional hair groups and feather barbs have separate pigment and roughness. The generator follows surface distance over curved sections. Nominal repeat lengths are 10.5 m on the Komodo, 7 m on the serpent, 7.2 m on the wolf, 7.8 m on bears and 6.5 m on the Roc. Circumferential repeats round to whole tiles. Polished enamel remains a separate surface. The optional module, authored triangle limits, texture count, rig sizes and mobile tier policy are unchanged.

After regeneration, let Godot finish importing before reviewing the models. Use test.gd to compare imported and runtime finishes on each of the five tiers. Use render_test.gd for breathing and tier transitions. Inspect the snout and jaw, the profile at tier 1 and the distant silhouette at tier 3 under the same lighting. An external GLB viewer displays vertex paint without the Godot texture bindings.

### Animal textures in 0.9.0

The existing nine 2048 px tiles now carry individually tapered guard hairs with banded tips, softer scale hinges with granular keratin and finer feather barbs. Pigment, relief and roughness follow the same features. The pelt brush has a separate deterministic seed. Regenerate all families with python3 tools/king_materials.py, reimport and run the existing material and tier tests. No changes to model sizes, rig or device limits.

### World Serpent and texture selection in 0.10.0

The viper head has a dark eye stripe, narrow mouth, pale labials and a forked tongue. Arc-length markings, lighter abdominal scales and small bioluminescent spots follow the skin of the coil. The dorsal spikes have been removed. The axial length remains 168 m plus a 12 m skull. The tongue projects beyond the skull. All five meshes share the original 300-joint structure and tier budgets.

Keep the maps_1024 directory and res://scripts/texture_detail.gd with the module. The import_hide hook stores material paths. Each fresh client loads either 1K or 2K per texture family. See docs/TEXTURE-QUALITY.md for controls and testing. Finish reimporting all GLBs before running the tests.

### Pelt and plumage in 0.10.1

The Dire Wolf and Great Bear share deeper locks under the fine guard hairs. The Roc uses staggered, overlapping feathers with a raised shaft and curved barbs. Each family bakes the same features into tone, OpenGL normals and roughness. The meshes, draw passes and map dimensions are unchanged.

From the repository root run `python3 tools/king_materials.py` followed by `python3 tools/texture_variants.py`, then `python3 tools/test_king_materials.py` and `sh tools/import_project.sh`. Check the muzzle, brow, shoulder feathers and wing surface at both near and distant zoom with each texture profile. These are surface details and do not change the silhouette.

### Surface detail in 0.10.2

Guard hairs now separate from larger clumps, vane grooves stop at the feather shaft and fine keratin ridges follow the shape of each scale. Pores sit on the exposed crowns. The tone, normal and roughness maps bake these features offline, including the smaller mobile variants. Follow the 0.10.1 rebuild steps. The existing tiers, skinning, sampler counts and model dimensions are unchanged.
