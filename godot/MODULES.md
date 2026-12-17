# Server modules

Place a trusted standalone RefCounted script in plugins/. The server discovers every .gd file there before accepting connections. Use a unique string id, an array named requires containing other module IDs and start(bus) and stop(bus) methods. Look up dependencies through bus.registry. Duplicate IDs, missing dependencies and cycles abort startup. Dependencies start first and stop last.

See [ledger](plugins/ledger.gd). Subscribe to bus.event in start and disconnect in stop. The salvage event carries the collecting pilot's public character tag after a pickup. Callbacks run synchronously on the simulation thread. Keep them short and avoid sensitive data. Plugins have full process privileges.

Run `NO_PLUGINS=1 ./build.sh server` to omit all plugins. Rebuild normally to restore the console ledger. Both builds use identical client code.

## Reusing city buildings

The plot ID links collision and navigation in shared/world.gd to the name, appearance and arrival text in client/city_directory.gd. Keep the ID, origin and entrance stable. Rename a venue by changing its title and description. Choose an existing style with a compatible roof height when reskinning it.

| Plot ID | Initial venue | Style |
|---|---|---|
| west_01 | Guild Hall | banners |
| east_01 | Archive | dome |
| south_01 | Market | stalls |
| east_02 | Inn | inn |

Subscribe to the server bus in a plugin to react when a pilot finishes moving to an entrance.

```gdscript
func record(topic, data):
    if topic == "building_arrival" and data.plot == "south_01":
        print(data.pilot, " reached the market")
```

The event fires once when the destination is reached. Passing through an entrance, reconnecting there and standing still do not trigger it. Treat it as an arrival notification only. Future purchases or other state changes require a separate validated request.

## Optional feature modules (client and server)

Game plugins above are one mechanism; optional social and account features use the
module kernel described in [docs/MODULE-ARCHITECTURE.md](../docs/MODULE-ARCHITECTURE.md):
manifest v2, versions and dependencies, lifecycle, services, events, settings,
migrations and `tools/modules.py`. Start a new one with `python3 tools/new_module.py my-module`.
