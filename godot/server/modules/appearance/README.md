# Appearance 0.1.0 (server)

Keeps what every character looks like and tells everyone on the "looks" channel. The messages and the
calls for parts are at the top of `server.gd`.

- `appearance`: the body (male or female) and the saved picks, one document per character
  (`look_<character key>`). Setting `change_later` (on) lets players change their look after creation.
- `appearance-skin`, `appearance-hair`: one list of allowed values each, in the manifest settings. The
  client's colours use the same ids; its test checks that the lists match.
- `appearance-gear`, `appearance-cape`: what is worn, read from the items module. The event
  `items.worn_changed` {peer} from items-equipment says when to look again.

A client can only send listed values. Others see an item's slot, model and rarity, never its stats.
Switching a part off drops its bit from every look; what players picked is kept.

Tests: from `godot/server`, `--script tests/appearance_test.gd`.
