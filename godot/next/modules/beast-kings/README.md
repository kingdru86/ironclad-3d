# The Five Beast Kings • 0.1.0

Optional static model pack for Godot 4.7 Compatibility. One unit is one metre. The meshes stand on Y=0 and face +X. The two Bear poses are separate studies. They are not frames of a skeletal animation.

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

Keep the whole folder at `res://modules/beast-kings/` including the import settings and import script. The Ironclad client catalog lists `res://modules/beast-kings/manifest.json`. For a standalone Godot art review, import the project and open any GLB as an inherited scene. The editor hook enables vertex paint on all surfaces. Each model has hide and emissive surfaces with generated Godot LODs.

In Ironclad, request the enabled provider with capability `beast_king_models` and call `create_model("roc")` or another key above. The caller owns the returned instance and releases it with its scene. No meshes load at module enable. Unknown keys and disabled providers return null. Disable through the module manager or remove the catalog entry and pack together at a restart boundary.

These are visual studies only. They do not add collision, AI, drops, quests or live spawns. Reserve these models for the hidden optional sanctums. Future encounters must start in slumber, track disturbance and deny free ambush damage before the rampage opener.

## Authoring and testing

From the repository root run `python3 tools/beast_kings.py` with NumPy and SciPy installed. This rewrites all six GLBs. Reimport with `godot --headless --path godot/next --editor --quit`. Run `godot --headless --path godot/next --script modules/beast-kings/test.gd` to check pack lifecycle, imported geometry, normals, colors, dimensions and triangle counts. Shoulder height and axial length are checked during generation.
