#!/bin/sh
set -eu
cd "$(dirname "$0")"
./build.sh client
godot --headless --path build/client --import
godot --headless --path build/client --export-debug Android "$PWD/build/Ironclad.apk"
