> Reference only: ChatGPT's coding spec from the `feature/anime-art` branch, kept so nothing was lost
> when that branch was merged. The project's rules are in START-HERE.md, AGENTS.md and CLAUDE.md.

# CLAUDE.md — Ironclad 3D Coding-Only Engineering Spec

## 0. SCOPE & PRECEDENCE (CODING ONLY)
* **Your Lane:** Strictly **coding and engine implementation only**—GDScript 2.0, Godot 4.7.2 spatial/canvas shaders, physics controllers, `AnimationTree` state machines, `MultiMeshInstance3D` scattering systems, procedural tools, and `godot/next` ↔ `godot/server` networking.
* **Out of Scope:** Do **not** write 3D sculpting tutorials, Blender modeling walkthroughs, or art-direction prose—our art/animation AI handles all `.glb` modeling, rigging, and keyframe animations.
* **Existing Repo Precedence:** Before editing any code, always read and obey `AGENTS.md`, `docs/`, `godot/server/AUTH_STATUS.md`, and `godot/shared/`. Preserve the reviewed `main` migration baseline (`Godot 4.7.2`), build scripts (`godot/build.sh`, `godot/android.sh`), and `python tools/verify_migration.py`.

---

## 1. ENGINE & CODE STANDARDS
* **Engine:** Godot **4.7.2** | `1.0 unit = 1.00 meter` | Right-handed (`+Y` Up, `-Z` Forward, `+X` Right).
* **Code Style:** Strictly typed **GDScript 2.0** (`class_name`, static types on all variables, parameters, and return values) using Godot **4.7.2** APIs only.
* **Zero-Allocation Hot Paths:** Never allocate `Vector3`, `Transform3D`, `PhysicsRayQueryParameters3D`, or temporary arrays inside `_process()` or `_physics_process()`. Pre-allocate all query objects and buffers in `_ready()` for Android 60 FPS stability.

---

## 2. SHARED METRIC & ARCHITECTURAL CONSTANTS (`godot/shared`)
Enforce exact metric constants (`1.0 unit = 1.00m`) across client physics, procedural builders, and server validation:

```gdscript
const MAX_HUMANOID_HEIGHT: float = 1.80       # 5'11" hard cap unless overridden
const HUMANOID_CAPSULE_RADIUS: float = 0.35
const HUMANOID_CAPSULE_HEIGHT: float = 1.80

const GRAVITY_MPS2: float = 9.81
const HUMAN_WALK_SPEED: float = 1.40
const HUMAN_JOG_SPEED: float = 3.10
const HUMAN_SPRINT_SPEED: float = 6.80

const CEILING_HEIGHT_MIN: float = 2.44        # 8 ft
const CEILING_HEIGHT_MAX: float = 3.05        # 10 ft
const DOOR_WIDTH: float = 0.91                # 36 in
const DOOR_HEIGHT: float = 2.03               # 80 in
const WINDOW_WIDTH: float = 0.91              # 36 in
const WINDOW_HEIGHT_MIN: float = 1.22         # 48 in
const WINDOW_HEIGHT_MAX: float = 1.52         # 60 in
const WINDOW_SILL_HEIGHT: float = 0.84        # ~33 in
const STUD_SPACING_16: float = 0.41           # 16 in OC
const STUD_SPACING_24: float = 0.61           # 24 in OC
const EXTERIOR_WALL_THICKNESS: float = 0.15   # 6 in
const INTERIOR_WALL_THICKNESS: float = 0.11   # 4.5 in
const STAIR_MAX_RISER: float = 0.18           # 7 in
const STAIR_MIN_TREAD: float = 0.28           # 11 in
```

---

## 3. MOVEMENT, CAMERA, IK & ZOMBIE LAYER CONTROLLERS (`godot/next`)
* **Physics-Grounded Locomotion:** Implement inertia-based acceleration, deceleration, mass momentum, velocity-dependent angular turn limits, and `0.18m` stair-step snapping (`floor_max_angle = deg_to_rad(45.0)`, `floor_snap_length = 0.20`) on `CharacterBody3D`.
* **Android Touch & Tight-Space Camera:** Filter virtual joystick inputs with radial deadzones and non-linear response curves. Configure `SpringArm3D` (`margin = 0.15`, shoulder offset, dynamic boom shortening) to navigate `0.91m` doorways and `2.44m` ceilings without clipping.
* **Procedural Foot IK & Body Lean:** Drive `SkeletonModifier3D` / `SkeletonIK3D` foot placement via pre-allocated raycasts (`0.18m` clearance) and apply procedural spine/pelvis tilt proportional to angular velocity and ground slope.
* **Single-Mesh Zombie Layer & Dismemberment API:**
  * Bind directly to the imported `.glb` blendshapes (`morph_gaunt`, `morph_bloated`, `morph_hunched`, `morph_jaw_trauma`) via `set_blend_shape_value()`.
  * Drive packed RGBA trauma masks (`R`=cuts, `G`=dried blood, `B`=bruising, `A`=grime) and skin pallor/wetness via `set_instance_shader_parameter()`.
  * Implement limb loss by scaling amputated child bones on `Skeleton3D`, toggling visibility on `<500`-tri stump-cap sub-meshes, disabling the missing limb's Foot IK solver, and switching `AnimationTree` locomotion states (limp, drag, crawl).

---

## 4. PROCEDURAL FOLIAGE, SHADERS & SERVER AUTHORITY
* **Forest & Urban `MultiMeshInstance3D` Scatterers:**
  * *Forests:* Use layered macro-grove and micro-root-ring `FastNoiseLite` masks to cluster trees (`3–7` per grove) and hug undergrowth (`0.5m–1.4m`) to `1.0m–1.5m` trunk/rock rings while keeping `1.2m–1.8m` game trails clear.
  * *Towns/Cities:* Constrain urban shrub/weed placement to `0.0m–0.45m` distance masks along building foundations, curbs, fencelines, asphalt cracks, and `1.22m × 1.22m` sidewalk tree pits.
* **Mobile Foliage Shader:** Implement GPU vertex-shader wind sway, player/creature leg-push displacement, and camera-proximity dither fade (`0.8m–1.5m`) with strict `visibility_range_begin` / `visibility_range_end` LOD cutoffs.
* **Server Validation (`godot/server`):** Validate client movement deltas, speed caps (`HUMAN_SPRINT_SPEED`), and capsule collisions server-side using `godot/shared` constants.
