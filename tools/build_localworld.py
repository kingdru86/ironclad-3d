#!/usr/bin/env python3
"""Copies the game server into the client project as godot/next/localworld/ so the app can
run a private world on the device (Single Player). Every res:// path in the copy is moved
under res://localworld/ so the server's files never collide with the client's own
(both have a modules/ folder). The copy is generated, never committed (see .gitignore)."""
import pathlib, re, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SERVER = ROOT / "godot" / "server"
SHARED = ROOT / "godot" / "shared"
OUT = ROOT / "godot" / "next" / "localworld"
PREFIX = "res://localworld/"
TEXT = {".gd", ".json", ".tscn"}
SKIP_DIRS = {"tests", ".godot", "__pycache__"}
SKIP_FILES = {"project.godot", "main.gd", "main.tscn", "AUTH_STATUS.md"}


def rewrite(text: str) -> str:
    return re.sub(r"res://(?!localworld/)", PREFIX, text)


def copy_tree(source: pathlib.Path, target: pathlib.Path) -> int:
    count = 0
    for found in sorted(source.rglob("*")) + sorted(path for link in source.iterdir() if link.is_symlink() and link.is_dir() for path in link.rglob("*")):
        path = found
        relative = path.relative_to(source)
        if not path.is_file() or SKIP_DIRS & set(relative.parts) or path.name in SKIP_FILES:
            continue
        if path.suffix in {".uid", ".import"} or path.suffix not in TEXT:
            continue
        destination = target / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(rewrite(path.read_text(encoding="utf-8")), encoding="utf-8")
        count += 1
    return count


def main() -> int:
    if OUT.exists():
        shutil.rmtree(OUT)
    total = copy_tree(SERVER, OUT) + copy_tree(SHARED, OUT / "shared")
    print("local world: %d files into %s" % (total, OUT.relative_to(ROOT)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
