# Texture quality for Foundry West and the Beast Kings

The visual packs share a load-time policy in `res://scripts/texture_detail.gd`. Each owns its materials, import hooks and maps. The helper has no dependencies on either pack. Removing one leaves the other usable. No server, gameplay or account changes are required.

## Defaults

All numbers are square texture edge lengths in pixels. King colour and normal maps share the same size. The horse uses colour, normal and a single packed occlusion/roughness/metallic map. Grass uses colour, normal and roughness.

| Automatic selection | Profile | King colour/normal | King roughness | Horse | Grass |
| --- | --- | ---: | ---: | ---: | ---: |
| iPhone 8 and unrecognized mobile models | Economy | 1024 | 1024 | 1024 | 512 |
| Galaxy S10 (SM-G973 family) | Balanced | 2048 | 1024 | 1024 | 1024 |
| Galaxy S23+ (SM-S916 family) | High | 2048 | 1024 | 2048 | 1024 |
| Desktop | High | 2048 | 2048 | 2048 | 1024 |

The phone roughness limit applies even with a forced High profile. Desktop Balanced uses 2048 for King roughness. These are initial targets based on model names, not measured performance ratings. Set one custom Godot export feature (`textures_economy`, `textures_balanced` or `textures_high`) to pin a build. For local comparisons set `IRONCLAD_TEXTURE_PROFILE` to `economy`, `balanced` or `high` before launch. An export feature wins over the environment. Restart between tests.

## Material loading

- Imported materials store paths in a serialized binding. The post-import scripts exclude actual texture references from saved mesh dependencies. This lets the material load only the selected files. Regenerate the imports after changing the hooks. Older cached imports can still reference full textures until reimported.
- The bear and wolf share a pelt set, the Komodo and serpent share scales, and the Roc uses plumes. Each King keeps the selected material through all five mesh tiers. Grass selects maps when creating its shader material. The pig and sheep use their existing procedural grain sampler for bristles, skin folds and fleece. These changes add shader arithmetic to those coats without extra texture reads or render passes.
- The renderer uses mipmaps as distance changes. There is no per-frame resizing, texture swapping on zoom or runtime upscaling. The desktop master size stays at the authored resolution.
- Export all resources in the installed packs, including the maps_1024 and grass/maps_512 directories. The paths are dynamic. Missing smaller versions fall back to their masters, which costs memory. Verify variants after any change to export filters.

## Rebuilding and checking

From the repository root with Python, Pillow, NumPy and Godot 4.7.2 available, regenerate only when the source tiles change. Keep the master PNGs. The 15 variant PNGs add about 13.24 MiB to source assets. Export sizes depend on the platform. The bake averages colours in linear light, normalizes the averaged OpenGL normals, uses root mean square roughness and preserves linear occlusion and metallic channels.

```sh
python3 -B tools/texture_variants.py
sh tools/import_project.sh
for preset in economy balanced high
do
    export IRONCLAD_TEXTURE_PROFILE="$preset"
    godot --headless --path godot/next --script modules/foundry-west/test_textures.gd
    godot --headless --path godot/next --script modules/beast-kings/test.gd
    godot --path godot/next --rendering-method gl_compatibility --audio-driver Dummy --script "$PWD/tools/texture_audit.gd"
done
unset IRONCLAD_TEXTURE_PROFILE
```

The audit needs a display and both art packs. It reads back 15 distinct maps including mip levels. On Linux with Mesa llvmpipe and Godot Compatibility, the totals were 34.33 MiB (Economy), 101.33 MiB (Balanced) and 137.33 MiB (High). These are decoded image sizes across all five sets, independent of how many would be visible together. They do not measure total GPU memory, frame time or mobile texture compression. Keep readback out of gameplay.

For physical validation use the same resolution, camera path, light and animal count before and after. Check grass at grazing angles, inspect a single King up close and at distance, then cross mesh thresholds repeatedly. Compare cold startup, peak memory and median and 95th percentile frame times on the iPhone 8, both Galaxy S10 chipsets and the S23+ after warm-up and again after ten minutes. Use a lower forced profile if the higher one regresses frame time or memory headroom.

## Surface detail checks

Keep the Foundry West grain mask at 256 × 256 L8 with eight mip levels below the base. The 87,381 bytes returned by Godot include all levels. This figure is separate from the 15-map audit total. Reuse the same resource for scenery and infected coats. It saves a second mask when both are visible. Source PNG file sizes can change even when loaded texture dimensions and formats stay fixed.

For art review, compare a matching camera position, time of day, resolution, material selection and visible geometry. Record draw calls and primitives alongside frame times. Turn slowly past tree bark, sunlit water, roof seams and feather edges to check for shimmer. Fixed-step captures show appearance only. The 60 FPS target requires sustained device testing with a 16.67 ms frame budget. For each phone record device, renderer, resolution, active profile, visible triangles, draw calls, frame-time percentiles and thermal state before and after the change. A desktop texture readback measures neither peak device memory nor frame rate.
