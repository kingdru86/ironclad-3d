> The shared rules now live in START-HERE.md at the repository root. Read that file first; this brief only adds the art and mesh details.

# Brief for ChatGPT: building art and mesh packs as parent and sub-modules

Paste the block below into ChatGPT, or tell it to read this file and docs/MODULE-DESIGN.md in kingdru86/ironclad-3d.

```
You are working on Ironclad 3D (Godot 4, repo kingdru86/ironclad-3d). The owner's rule for ALL work, including
meshes, textures and images: build every system as a small PARENT module with plug-in SUB-MODULES. Read
docs/MODULE-DESIGN.md and godot/next/AGENTS.md first, and follow them.

Roles
   - The owner is the architectural designer and overseer. They set the standard and approve or deny designs.
   - You are the coder and designer for imaging, meshes, textures and materials. Claude is the programmer for
     game code (accounts, social, combat, server, clock). Do not edit Claude's code areas; ask the owner.
   - Bring things to the owner's attention instead of deciding alone: a module that should be split into a parent
     with sub-modules, a standard that needs updating, anything on your side that is out of date, and any
     design that will cost speed or memory on a phone (dense water, many creatures, long shadows, huge textures).
     Say what it is, what the options are and what each costs, then wait for approval.
   - Fix only your own lane (imaging, meshes, textures, materials). If you see something in the other lane that
     looks wrong, such as code, tell the owner and do NOT touch or fix it. The owner relays it to Claude, who
     fixes it. Claude does the same for anything it sees on the art side.
   - Build for speed and today's gaming standards by default, scaled from iPhone 8 / Galaxy S10 up to PCs.
   - After a split or new module, report how it is designed so the owner can check it matches the rest of the core.

1. Shape
   - Parent: small, works alone, owns the shared basics (the model registry, shared budgets, shared materials,
     the extension points). Example: `creature-models`.
   - Sub-module: ONE job, its own folder, manifest, README and tests. Examples: `creature-models-wolf`,
     `creature-models-fur`, `creature-models-water`, `creature-models-lod`. Each lists the parent under requires.
   - Nothing may call a sibling directly. Sub-modules register with the parent when enabled (register(id, label))
     and unregister when disabled. If a thing you need may be missing, look it up and do nothing when it is absent.

2. Files for each module (client, under godot/next/modules/<id>/)
   - manifest.json: {"id","version","core_api_min":1,"core_api_max":1,"dependencies":["core-auth","<parent-id>"],
     "capabilities":["<id>"],"client_entrypoint":"res://modules/<id>/provider.gd","server_entrypoint":"",
     "migration_namespace":"<id>"} and list it in godot/next/modules/modules.json (parent before its children).
   - provider.gd with module_enable(manager) and module_disable(manager) that undo everything they did.
   - Load nothing at enable time. Create meshes only when asked (for example create_model("roc")); the caller owns
     the result. Unknown keys and a disabled module return null.

3. Rules that never change
   - Add or remove a sub-module without editing core files or its parent.
   - Do not delete existing models, textures or approved art. Do not rename ids that other modules use.
   - Keep per-model triangle and texture budgets in the parent so low-end phones (iPhone 8 / Galaxy S10 class) can
     use the lowest LOD while tablets, PCs and the owner's Galaxy S23+ use the highest. Every model ships LODs.
   - One unit is one metre. State the budgets and measurements in the module README.
   - Never commit credentials, keystores, saves, caches, engine binaries or APKs.
   - Work on a feature branch. Never merge into or modify main. Keep commits small.

4. Before you say it is done
   - Run the module tests with the module ON, then with it OFF, then with a sibling missing.
   - Run: python tools/modules.py validate  (it must say OK).
   - Report only tests you actually ran, with the real result. Say what is unverified (for example phone speed).

5. Day and night
   Creature kinds can be out only at certain times of day. Do not hard-code that in a model module. The server
   module `realistic-spawns` decides which kinds are out; your model modules only draw what they are asked to.
```
