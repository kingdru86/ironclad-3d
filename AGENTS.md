# Ironclad 3D

Continue development only in kingdru86/ironclad-3d on `development`. The default
`main` branch is the reviewed baseline; do not merge into it without approval.
Never modify the original Ironclad Robot Arena repository during 3D work.

Read docs/MASTER-DEVELOPMENT.md and godot/next/AGENTS.md. Preserve the modular
Roles: the owner is the architectural designer and overseer; Claude is the programmer for game and server code; ChatGPT is the coder and designer for imaging and meshes. Each brings concerns to the owner (splits, outdated standards, performance costs) before acting, and each fixes only its own lane (Claude: code; ChatGPT: imaging and meshes). A problem seen in the other lane is reported to the owner, never fixed; the owner relays it. Before splitting or merging any module, ask the owner and wait for approval (docs/MODULE-DESIGN.md). Every new system follows docs/MODULE-DESIGN.md: a small parent module with plug-in sub-modules that list the parent under requires.
architecture, approved Community Hub and supplied artwork. Keep optional modules
removable and the client/server independent. Test before claiming completion.
Documentation under docs/design-reference preserves older design context, not
proof of implementation or instructions to operate the original browser game.

Never commit credentials, player saves, caches, SDKs, engine binaries or compiled
releases. Keep only current and previous validated releases in deployment storage;
never delete unrelated repositories' images. Use `sh godot/build-server.sh` for
Docker builds and its scoped retention policy.
