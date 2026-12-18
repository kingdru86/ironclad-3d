# Ironclad 3D

Continue development only in kingdru86/ironclad-3d on `development`. The default
`main` branch is the reviewed baseline; do not merge into it without approval.
Never modify the original Ironclad Robot Arena repository during 3D work.

Read docs/MASTER-DEVELOPMENT.md and godot/next/AGENTS.md. Preserve the modular
architecture, approved Community Hub and supplied artwork. Keep optional modules
removable and the client/server independent. Test before claiming completion.
Documentation under docs/design-reference preserves older design context, not
proof of implementation or instructions to operate the original browser game.
Follow CLAUDE.md for the coding-only engineering spec (metric constants, physics,
Android performance and server validation) that applies to every coding agent.

Never commit credentials, player saves, caches, SDKs, engine binaries or compiled
releases. Keep only current and previous validated releases in deployment storage;
never delete unrelated repositories' images. Use `sh godot/build-server.sh` for
Docker builds and its scoped retention policy.
