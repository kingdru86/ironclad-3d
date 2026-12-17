# Ironclad New World module boundaries

The free core owns the application lifecycle, scene transitions, server contract,
player identity, world/session state, save schema, and plugin registry.

Optional modules must communicate through stable interfaces rather than reaching
into another module's scene tree. This keeps commercial packs replaceable and
allows the core client to remain usable without them.

## Extension points

- `ui_theme`: title, login, character, HUD, inventory, and social presentation
- `world_generator`: seeded environment templates and points of interest
- `enemy_pack`: enemy definitions, behaviors, and loot references
- `profession_pack`: skills, recipes, stations, and resource tables
- `content_pack`: maps, dungeons, quests, and seasonal events
- `cosmetic_pack`: character looks, pets, mounts, and effects
- `social_provider`: friends, parties, guilds, and chat integrations

The authentication module remembers only the username and, when explicitly
enabled, a renewable device session token. It never stores a plaintext
password. Native biometric providers can register a `BiometricAuth` singleton
and use the same `biometric_login()` contract; builds without that bridge show
a protected Device Unlock fallback instead of pretending biometrics are active.

Each plugin should expose metadata, a version, required core API version, and
an install-safe registration function. The core must continue to boot when an
optional plugin is missing.

## Module manager contract

`scripts/module_manager.gd` owns catalog/manifest discovery, validation, core
API compatibility, dependency ordering (including cycle detection),
enable/disable state, lifecycle callbacks, configuration loading, migration
discovery and module events. Call `initialize_catalog()` at a restart boundary
to discover a catalog, load each module's `config.json`, publish pending
migrations, and enable modules in dependency order. Providers may implement
`module_enable(manager)`, `module_disable(manager)` and
`module_migrate(manager, pending_files)`; absent providers are valid for
content-only or server-only manifests.

Manifests live under `modules/<module-id>/manifest.json` and declare their
stable id, semantic version, compatible core API range, dependencies,
capabilities, entrypoints and migration namespace. Configuration and migration
paths may be explicit (`config_path`, `migration_path`) or are inferred beside
the manifest. Disabling is dependency-safe and preserves module-owned data;
hot reload is intentionally not supported yet. The event bus publishes
lifecycle events without modules reaching into another module's scene tree.
Run `godot --headless --path . --script tests/module_manager_test.gd` to
exercise the contract.

Keep proprietary assets and premium logic outside the free core repository.

## Player controller and camera contract (core-world 0.2.0)

`scripts/player_controller.gd` (`PlayerController`) is the core movement
contract: a `CharacterBody3D` with a 1.8 m / 0.38 m capsule taken from
`WorldConfig`, camera-relative walk and sprint, buffered jump with coyote time,
gravity, optional world bounds and fall recovery. Modules drive it through
`enabled`, `move_input`, `touch_move`, `sprint_input`, `camera_yaw`,
`request_jump()` and `teleport()`, and observe `jumped` / `landed`. It holds no
combat, UI or network logic; an authoritative transport reads `position`,
`velocity` and `facing_yaw` and may set `use_input_actions = false` to feed it
remote or replayed input.

`scripts/third_person_camera.gd` (`ThirdPersonCamera`) is an orbit rig with a
`SpringArm3D` that shortens against geometry on the world physics layer. Right
mouse drag orbits, the wheel or a pinch zooms, and a one-finger touch drag orbits.

Physics layers are defined once in `WorldConfig`: layer 1 is static world
geometry, layer 2 is the player. World builders must put anything solid on
`PHYSICS_LAYER_WORLD` (see `solid_cube()` in `bootstrap.gd`). The `jump` and
`sprint` input actions are registered at runtime if the project does not define
them. Test: `tests/player_controller_test.gd`.
