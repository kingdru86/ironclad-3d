# Class files

One JSON file per playable class, written by `python tools/class_template.py add FILE` from the filled-in template
(`docs/classes/CLASS-TEMPLATE.txt`). Plain data, no code. The combat module will read this folder at start, so adding or
removing a class edits no code, and a character whose class is missing fights as the default class.

Status: the template, checker and installer are built and tested. Combat does not read this folder yet; that comes with
the combat split, which waits for the owner's approval. The six master-plan classes still live in
`modules/combat/rules.gd` on the combat branch until then.
