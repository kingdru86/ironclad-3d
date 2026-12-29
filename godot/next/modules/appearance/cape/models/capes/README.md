# capes — art only

All meshes are in metres, +Y up, +Z forward, with one surface and one material; albedo vertex colors and a single embedded 512×512 roughness/metal mask. Metallic factor 0.68.

| File | Bounds X × Y × Z (m) | Triangles | Bytes | Pivot |
|---|---|---:|---:|---|
| `cape02.glb` | 0.740 × 1.059 × 0.484 | 995 | 219,336 | Body origin (rest pose) |
| `cape03.glb` | 0.740 × 1.132 × 0.484 | 440 | 106,112 | Body origin (rest pose) |

Both capes use 85 joints (76 body plus nine Cape_L/C/R chain joints), exactly as cape01. Runtime cape motion and clipping still need testing.

Structural checks passed; preview rendered in Blender. Runtime integration and Android performance are unverified.
