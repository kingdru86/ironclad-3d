#!/bin/sh
set -eu
cd "$(dirname "$0")"
case ${1-} in client|server) ;; *) exit 2;; esac
out=build/$1
source=$1
entry=main.gd
if [ "$1" = client ]; then source=next; entry=scripts/bootstrap.gd; fi
rm -rf "$out"
mkdir -p "$out"
# modkit is a symlink to shared/modkit in both projects; copy its real files.
cp -RL "$source"/* "$out/"
cp -R shared "$out/"
rm -rf "$out/shared/modkit"
if [ "$1" = server ] && [ "${NO_PLUGINS:-0}" = 0 ]; then
    cp -R plugins "$out/"
fi
godot --headless --path "$out" --editor --quit
godot --headless --path "$out" --check-only --script "$entry"
