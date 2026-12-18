# Ironclad humanoid · head and neck revision

One clothed frontier worker study for the master player, NPC and infected rig.
Keep the GLB outside the game until the owner approves the look. No application
or runtime files are part of this delivery. See the [art standard](../../docs/TECHNICAL-ART.md).

## Head and neck revision

The throat, jaw, face and scalp now share one continuous strip of quad
rings. A cropped hairline follows the skull. The shoulder slope and
collar rise into a tapered neck. The eyes sit at 1.676 m with 64 mm
between their centres. The crown stays at 1.800 m.

Head, Jaw and Eye bind pivots moved with the sculpt. Import the mesh
and its updated bind pose together. The joint names, hierarchy, four
shape names, seven clips and cut-section tags are unchanged. The UV
packing on the base body was regenerated. Recheck wound placement
before painting any localized trauma detail.

## Export

The binary glTF 2.0 rest pose is 1.800 m from sole to crown at unit scale,
Y up, facing −Z. One 62-joint skin includes paired forearm and calf twist
bones. Body includes hair, boots, belt and an underlayer. Overshirt and
Trousers are removable. Pose and shape controls share the same bind space.

| Mesh | Triangles |
|---|---:|
| Body | 18,544 |
| Overshirt | 2,644 |
| Trousers | 1,540 |
| Dressed with caps hidden | 22,728 |
| Each of 12 caps | 360 |
| Entire export | 27,048 |

This is one detail level. The Python source builds quad strips, including
eye loops, finger sections and extra loops around bending joints, then
triangulates for GLB. Body uses overlapping components within one mesh.
It is not a welded production sculpt. Review shoulder and hip transitions,
facial likeness, hair, cloth intersections and injury art before adoption.

## Layers and rings

Drive the same four weights on all three skinned meshes. Neutral is zero.
Use 0–1 for each of `morph_gaunt`, `morph_bloated`, `morph_hunched` and
`morph_jaw_trauma`. The control names are in each mesh's extras.targetNames.

Body uses linear vertex tints and an embedded 256² skin ORM. The red
channel is occlusion, green roughness and blue metallic. Workwear uses
the embedded 256² cloth_wear.png with MASK cutoff 0.5 and two-sided fabric.
The separate 512² **trauma_mask.png** uses body UV0 and linear RGBA.
Red holds fresh cuts, green dried blood, blue bruises, alpha dirt.
Alpha is data. Preserve all four channels with no premultiplication or
alpha border changes. Use ETC2 RGBA or ASTC for Android imagery after
checking channel bleed. This first mask is a procedural detail study.
Directional wound art and material blending need visual review in the client.

The second UV set stores integer tags divided by four. Read it without
lightmap regeneration. Multiplying by four and rounding gives limb and
section. Limb 0 is retained. Limbs 1–4 are L arm, R arm, L leg, R leg.
Section 0 stays. At a cut, hide faces of that limb with section at least
the corresponding remove_from value. Do this on body and garments.
Each cut duplicates a matched boundary ring so no triangle spans sections.
Scaling only a child bone cannot remove the proximal part of a shaft.

See [handoff.json](handoff.json) for ring centres, radii, retained joints,
cap names and sections. Every cap is a separate rigid child of its retained
joint. Each includes a tissue rim, muscle, bone end and irregular cuff.
**Hide all Cap_ nodes on import for the intact character.** GLB extras
default_visible is metadata, not a portable visibility switch. Enable only
the matching cap after section removal. Claude owns that integration.

## In-place keyframes

| Clip | Seconds | m/s | Travel per cycle |
|---|---:|---:|---:|
| Idle | 3.20 | 0 | 0 m |
| Walk | 0.96 | 1.4 | 1.344 m |
| Jog | 0.68 | 3.1 | 2.108 m |
| Sprint | 0.54 | 6.8 | 3.672 m |
| Limp | 1.16 | 0.75 | 0.870 m |
| Drag | 1.42 | 0.40 | 0.568 m |
| Crawl | 1.52 | 0.32 | 0.4864 m |

Restore travel along −Z. Fractional phase is elapsed cycles plus each
side's phase offset modulo one. Contact runs from zero to stance_fraction.
Limp favours the left leg, Drag plants only the right foot and Crawl uses
alternating wrist targets. Injury speeds are study values. These are
sagittal blocking passes. Refine lateral weight transfer, hand orientation,
toe roll and transitions in a subsequent animation pass.

## Reproduction and checks

From this directory run `python3 build.py` with NumPy and Pillow to
regenerate the files. Run `python3 check.py` to independently inspect
the GLB, weights, bind transforms, cuts, morph limits, triangle counts,
clip endpoints, animated floor clearance, planted ankles and crawl wrist
targets at exported keys. The check samples neutral morph weights for
motion. Interpolation, turn blending, slopes, stairs, injury state changes,
device memory, compression and sustained frame rate need in-engine checks.
