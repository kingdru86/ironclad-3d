# floating-foci — art only

All meshes are in metres, +Y up, +Z forward, with one surface and one material; albedo vertex colors and a single embedded 512×512 roughness/metal mask. Metallic factor 0.68.

| File | Bounds X × Y × Z (m) | Triangles | Bytes | Pivot |
|---|---|---:|---:|---|
| `orb_float.glb` | 0.183 × 0.183 × 0.180 | 1092 | 147,472 | Centre |
| `tome_float.glb` | 0.251 × 0.180 × 0.049 | 104 | 17,012 | Middle of spine |

Orb has a restrained emissive material; renderer bloom is not assumed. Tome pages face +Z. Neither model has a handle.

Structural checks passed; preview rendered in Blender. Runtime integration and Android performance are unverified.
