#!/bin/sh
# Imports the Godot client project so scripts and assets can be loaded headless.
# A first import in a clean checkout can crash a worker thread inside Godot's
# importer (seen on CI runners as "signal 11"). Each attempt keeps what it already
# imported, so a few attempts finish the job. Fails only if all attempts crash.
set -u
python3 tools/build_localworld.py || exit 1
for attempt in 1 2 3 4; do
    if godot --headless --path godot/next --editor --quit; then
        exit 0
    fi
    echo "Godot import attempt $attempt did not finish; retrying" >&2
done
exit 1
