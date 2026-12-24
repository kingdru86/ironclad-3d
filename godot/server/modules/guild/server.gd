extends RefCounted
## Guilds, a parent module. Characters (not accounts) join a guild, and a guild belongs to one game
## version: an Eternal guild only holds Eternal characters, a Seasonal guild only Seasonal ones.
##
## Ranks: one "leader", any number of "officer"s, the rest "member"s.
##   - Anyone without a guild may found one (the name is unique, letters, digits and spaces).
##   - Leader and officers invite characters who are online in the same version; an invite waits
##     until it is accepted, declined or INVITE_DAYS pass.
##   - Officers remove members; the leader removes anyone, promotes members to officer, demotes
##     officers, hands the guild to another member, writes the notice and disbands the guild.
##   - Founding and joining publish "activity.milestone" {user, kind "guild", milestone, title, text};
##     every change of a character's guild or rank publishes "guild.membership" {key, guild, name, rank}.
##   - Members may leave; the leader leaves by handing the guild on (or disbanding it), except when
##     they are the last member, which disbands it.
## Everything is decided here; the client only asks.
##
## Channel "guild":
##   client: {"op":"join"}  {"op":"view"}  {"op":"create","name"}  {"op":"invite","name"}
##           {"op":"accept","guild"}  {"op":"decline","guild"}  {"op":"leave"}  {"op":"disband"}
##           {"op":"kick","name"}  {"op":"promote","name"}  {"op":"demote","name"}
##           {"op":"transfer","name"}  {"op":"notice","text"}
##           any other op is offered to the parts (guild_op), such as {"op":"chat"}
##   server: {"op":"guild","guild":null|{"id","name","world","notice","members":[{"name","class","rank","online"}]},
##            "rank":"", "invites":[{"guild","name","from"}], "max":50}
##           {"op":"invited","guild","name","from"}   a new invite arrived
##           {"op":"denied","reason"}                 see REASONS in the client for the list
## Service "guild.core" (other modules and parts): guild_of(key), online_members(guild_id),
## member(peer_id), send_to, deny, add_part, remove_part.
## Parts may implement guild_op(peer_id, message) -> bool and guild_left(peer_id).
## All guilds are one document ("guilds"), so removing the module leaves core data untouched.

const CHANNEL := "guild"
const SERVICE := "guild.core"
const SAVE_KEY := "guilds"
const HOOKS := ["guild_op", "guild_left"]
const RANKS := ["leader", "officer", "member"]
const MIN_OP_MS: int = 150
const MIN_NAME := 3
const MAX_NAME := 20
const MAX_NOTICE := 120
const MAX_GUILDS := 500
const MAX_INVITES := 10
const INVITE_DAYS := 7

var max_members := 50
## {"next": int, "guilds": {id: {"id","name","world","created","notice","members": {key: {...}}}},
##  "invites": {key: [{"guild","from","at"}]}}
var data: Dictionary = {"next": 1, "guilds": {}, "invites": {}}
var parts: Dictionary = {}
## Peer id -> {"key","name","class","user","world","op_ms"} for characters on this channel.
var players: Dictionary = {}
var _hooks: Dictionary = {}
var _realtime
var _world
var _documents
var _id := "guild"
var _events


func _init() -> void:
	_rebuild_hooks()


func module_start(context: Dictionary) -> Variant:
	_realtime = context["services"].get_service("core.realtime")
	_world = context["services"].get_service("world.players")
	if _realtime == null or _world == null:
		return "core.realtime and world.players are required"
	max_members = clampi(int(context.get("config", {}).get("max_members", max_members)), 2, 500)
	_documents = context.get("documents")
	_events = context.get("events")
	if not _load():
		return "the guilds could not be read"
	_id = str(context["id"])
	if _events != null:
		# Characters of a version whose round ended now play Eternal, and so do their guilds.
		_events.subscribe(_id, "versions.round_ended", func(_topic, payload): move_guilds(str(payload.get("version", "")), "Eternal"))
		_events.subscribe(_id, "search.query", _on_search)
	if not _realtime.register_channel(context["id"], CHANNEL, self):
		return "the realtime channel \"guild\" is already taken"
	if context["services"].has_method("register") and not context["services"].register(context["id"], SERVICE, self):
		_realtime.unregister_channel(CHANNEL)
		return "the service \"%s\" is already taken" % SERVICE
	return true


func module_stop(_context: Dictionary) -> void:
	players.clear()
	if _events != null:
		_events.unsubscribe_owner(_id)
	if _realtime != null:
		_realtime.unregister_channel(CHANNEL)


func add_part(id: String, part: Object) -> void:
	parts[id] = part
	_rebuild_hooks()


func remove_part(id: String) -> void:
	parts.erase(id)
	_rebuild_hooks()


func _rebuild_hooks() -> void:
	_hooks.clear()
	for hook: String in HOOKS:
		_hooks[hook] = parts.values().filter(func(part: Object) -> bool: return part.has_method(hook))


# --- service ------------------------------------------------------------------

## The guild the character `key` is in, or {}.
## Community search: guilds whose name holds the query.
func _on_search(_topic: String, asked: Dictionary) -> void:
	var query := str(asked.get("query", ""))
	for guild: Dictionary in data["guilds"].values():
		if query in str(guild["name"]).to_lower() and asked.get("add") is Callable:
			asked["add"].call({"kind": "guild", "id": guild["id"], "title": guild["name"],
				"subtitle": "%d members • %s" % [guild["members"].size(), guild["world"]]})


func guild_of(key: String) -> Dictionary:
	for guild: Dictionary in data["guilds"].values():
		if guild["members"].has(key):
			return guild
	return {}


## The peers of the guild's members who are on the channel now.
func online_members(guild_id: String) -> Array:
	var guild: Dictionary = data["guilds"].get(guild_id, {})
	if guild.is_empty():
		return []
	return players.keys().filter(func(peer_id: int) -> bool: return guild["members"].has(players[peer_id]["key"]))


## {"key","name","guild","rank"} for a peer on the channel, or {} when it is not on it.
func member(peer_id: int) -> Dictionary:
	if not players.has(peer_id):
		return {}
	var player: Dictionary = players[peer_id]
	var guild := guild_of(player["key"])
	return {"key": player["key"], "name": player["name"], "guild": str(guild.get("id", "")),
		"rank": str(guild["members"][player["key"]]["rank"]) if not guild.is_empty() else ""}


func send_to(peer_id: int, message: Dictionary) -> void:
	if players.has(peer_id):
		_realtime.send(peer_id, CHANNEL, message)


func deny(peer_id: int, reason: String) -> void:
	send_to(peer_id, {"op": "denied", "reason": reason})


## Moves every guild of version `from_world` to `to_world` (when a round ends). Returns how many.
func move_guilds(from_world: String, to_world: String) -> int:
	var moving: Array = data["guilds"].values().filter(func(guild: Dictionary) -> bool: return guild["world"] == from_world)
	if moving.is_empty() or from_world == to_world:
		return 0
	var before := data.duplicate(true)
	for guild: Dictionary in moving:
		guild["world"] = to_world
	if not _save():
		data = before
		return 0
	return moving.size()


# --- the channel --------------------------------------------------------------

func realtime_join(peer_id: int, user: String, message: Dictionary) -> Variant:
	if message.get("op", "") != "join":
		return "Join the guild channel first."
	if not _world.in_world(peer_id):
		return "Join the world first."
	players[peer_id] = {"key": _world.key_of(peer_id), "name": _world.name_of(peer_id), "class": _world.class_of(peer_id),
		"user": user, "world": _world.world_of(peer_id), "op_ms": 0}
	_refresh_member(players[peer_id])
	_drop_old_invites()
	if _events != null:
		var joined_guild := guild_of(players[peer_id]["key"])
		_events.publish("guild.membership", {"key": players[peer_id]["key"], "guild": str(joined_guild.get("id", "")),
			"name": str(joined_guild.get("name", "")), "rank": _rank(joined_guild, players[peer_id]["key"]) if not joined_guild.is_empty() else ""})
	send_to(peer_id, view(peer_id))
	_tell_guild(guild_of(players[peer_id]["key"]))
	return true


func realtime_message(peer_id: int, _user: String, message: Dictionary) -> void:
	var player: Dictionary = players.get(peer_id, {})
	if player.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(player["op_ms"]) < MIN_OP_MS:
		deny(peer_id, "busy")
		return
	player["op_ms"] = now
	var op := str(message.get("op", ""))
	var reason := ""
	match op:
		"view":
			send_to(peer_id, view(peer_id))
			return
		"create": reason = _create(player, message.get("name"))
		"invite": reason = _invite(player, message.get("name"))
		"accept": reason = _accept(player, message.get("guild"))
		"decline": reason = _decline(player, message.get("guild"))
		"leave": reason = _leave(player)
		"disband": reason = _disband(player)
		"kick": reason = _kick(player, message.get("name"))
		"promote": reason = _set_rank(player, message.get("name"), "officer")
		"demote": reason = _set_rank(player, message.get("name"), "member")
		"transfer": reason = _transfer(player, message.get("name"))
		"notice": reason = _notice(player, message.get("text"))
		_:
			for part: Object in _hooks["guild_op"]:
				if part.call("guild_op", peer_id, message) == true:
					return
			reason = "op"
	if not reason.is_empty():
		deny(peer_id, reason)
	elif players.has(peer_id):
		# The one who acted always sees the result, also when they are no longer in the guild.
		send_to(peer_id, view(peer_id))


func realtime_tick(_delta: float) -> void:
	pass


func realtime_leave(peer_id: int, _user: String) -> void:
	var player: Dictionary = players.get(peer_id, {})
	players.erase(peer_id)
	if not player.is_empty():
		for part: Object in _hooks["guild_left"]:
			part.call("guild_left", peer_id)
		_tell_guild(guild_of(player["key"]))


## What `peer_id` sees: their guild (with who is online), their rank and their invites.
func view(peer_id: int) -> Dictionary:
	var player: Dictionary = players[peer_id]
	var guild := guild_of(player["key"])
	var invites: Array = []
	for invite: Dictionary in data["invites"].get(player["key"], []):
		var invited_to: Dictionary = data["guilds"].get(invite["guild"], {})
		if not invited_to.is_empty():
			invites.append({"guild": invite["guild"], "name": invited_to["name"], "from": invite["from"]})
	var shown: Variant = null
	if not guild.is_empty():
		var online: Array = players.values().map(func(other: Dictionary) -> String: return other["key"])
		var roster: Array = []
		for key: String in guild["members"]:
			var entry: Dictionary = guild["members"][key]
			roster.append({"name": entry["name"], "class": entry["class"], "rank": entry["rank"], "online": key in online})
		roster.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var order_a := RANKS.find(a["rank"])
			var order_b := RANKS.find(b["rank"])
			return order_a < order_b if order_a != order_b else str(a["name"]).naturalnocasecmp_to(b["name"]) < 0)
		shown = {"id": guild["id"], "name": guild["name"], "world": guild["world"], "notice": guild["notice"], "members": roster}
	return {"op": "guild", "guild": shown, "rank": str(guild["members"][player["key"]]["rank"]) if not guild.is_empty() else "",
		"invites": invites, "max": max_members}


# --- actions (each returns "" when done, or the reason it was refused) -----------

func _create(player: Dictionary, name: Variant) -> String:
	if not guild_of(player["key"]).is_empty():
		return "in_guild"
	var clean := clean_name(name)
	if clean.is_empty():
		return "name"
	if data["guilds"].size() >= MAX_GUILDS:
		return "full"
	for guild: Dictionary in data["guilds"].values():
		if str(guild["name"]).to_lower() == clean.to_lower():
			return "taken"
	var id := "g%d" % int(data["next"])
	var before := data.duplicate(true)
	data["next"] = int(data["next"]) + 1
	data["guilds"][id] = {"id": id, "name": clean, "world": player["world"], "notice": "",
		"created": int(Time.get_unix_time_from_system()), "members": {}}
	_add_member(data["guilds"][id], player, "leader")
	var reason := _commit(before, data["guilds"][id])
	if reason.is_empty():
		_milestone(player, "guild_founded", "Founded %s" % clean, "%s founded the guild %s." % [player["name"], clean])
	return reason


func _invite(player: Dictionary, name: Variant) -> String:
	var guild := guild_of(player["key"])
	if guild.is_empty():
		return "no_guild"
	if _rank(guild, player["key"]) == "member":
		return "rank"
	if guild["members"].size() >= max_members:
		return "guild_full"
	var target_peer: int = _world.peer_named(str(name)) if name is String else -1
	if target_peer < 0:
		return "offline"
	var target_key: String = _world.key_of(target_peer)
	if target_key == player["key"] or not guild_of(target_key).is_empty():
		return "in_guild"
	if _world.world_of(target_peer) != guild["world"]:
		return "version"
	var waiting: Array = data["invites"].get(target_key, [])
	if waiting.any(func(invite: Dictionary) -> bool: return invite["guild"] == guild["id"]):
		return "invited"
	if waiting.size() >= MAX_INVITES:
		return "invites_full"
	var before := data.duplicate(true)
	waiting.append({"guild": guild["id"], "from": player["name"], "at": int(Time.get_unix_time_from_system())})
	data["invites"][target_key] = waiting
	var reason := _commit(before, guild)
	if reason.is_empty():
		send_to(target_peer, {"op": "invited", "guild": guild["id"], "name": guild["name"], "from": player["name"]})
		send_to(target_peer, view(target_peer))
		if _events != null:
			_events.publish("notify.send", {"to": _world.user_of(target_peer), "kind": "group",
				"text": "%s invited %s to the guild %s." % [player["name"], _world.name_of(target_peer), guild["name"]]})
	return reason


func _accept(player: Dictionary, guild_id: Variant) -> String:
	var invite := _take_invite(player["key"], guild_id)
	if invite.is_empty():
		return "no_invite"
	var guild: Dictionary = data["guilds"].get(invite["guild"], {})
	if guild.is_empty():
		return "gone"
	if not guild_of(player["key"]).is_empty():
		return "in_guild"
	if guild["world"] != player["world"]:
		return "version"
	if guild["members"].size() >= max_members:
		return "guild_full"
	var before := data.duplicate(true)
	data["invites"][player["key"]] = data["invites"].get(player["key"], []).filter(
		func(other: Dictionary) -> bool: return other["guild"] != guild["id"])
	_add_member(guild, player, "member")
	var reason := _commit(before, guild)
	if reason.is_empty():
		_milestone(player, "guild_joined", "Joined %s" % guild["name"], "%s joined the guild %s." % [player["name"], guild["name"]])
	return reason


func _decline(player: Dictionary, guild_id: Variant) -> String:
	if _take_invite(player["key"], guild_id).is_empty():
		return "no_invite"
	var before := data.duplicate(true)
	data["invites"][player["key"]] = data["invites"][player["key"]].filter(
		func(other: Dictionary) -> bool: return other["guild"] != str(guild_id))
	return _commit(before, {})


func _leave(player: Dictionary) -> String:
	var guild := guild_of(player["key"])
	if guild.is_empty():
		return "no_guild"
	if _rank(guild, player["key"]) == "leader":
		if guild["members"].size() > 1:
			return "leader_leave"
		return _disband(player)
	var before := data.duplicate(true)
	guild["members"].erase(player["key"])
	return _commit(before, guild)


func _disband(player: Dictionary) -> String:
	var guild := guild_of(player["key"])
	if guild.is_empty():
		return "no_guild"
	if _rank(guild, player["key"]) != "leader":
		return "rank"
	var before := data.duplicate(true)
	var had: Array = online_members(guild["id"])
	data["guilds"].erase(guild["id"])
	for key: String in data["invites"]:
		data["invites"][key] = data["invites"][key].filter(func(invite: Dictionary) -> bool: return invite["guild"] != guild["id"])
	var reason := _commit(before, {})
	if reason.is_empty():
		for peer_id: int in had:
			send_to(peer_id, view(peer_id))
	return reason


func _kick(player: Dictionary, name: Variant) -> String:
	var guild := guild_of(player["key"])
	var target := _member_named(guild, name)
	if guild.is_empty() or target.is_empty():
		return "no_member"
	var mine := _rank(guild, player["key"])
	var theirs := _rank(guild, target)
	if target == player["key"] or mine == "member" or (mine == "officer" and theirs != "member"):
		return "rank"
	var before := data.duplicate(true)
	guild["members"].erase(target)
	var reason := _commit(before, guild)
	if reason.is_empty():
		for peer_id: int in players:
			if players[peer_id]["key"] == target:
				send_to(peer_id, view(peer_id))
	return reason


func _set_rank(player: Dictionary, name: Variant, rank: String) -> String:
	var guild := guild_of(player["key"])
	var target := _member_named(guild, name)
	if guild.is_empty() or target.is_empty():
		return "no_member"
	if _rank(guild, player["key"]) != "leader" or target == player["key"]:
		return "rank"
	var before := data.duplicate(true)
	guild["members"][target]["rank"] = rank
	return _commit(before, guild)


func _transfer(player: Dictionary, name: Variant) -> String:
	var guild := guild_of(player["key"])
	var target := _member_named(guild, name)
	if guild.is_empty() or target.is_empty():
		return "no_member"
	if _rank(guild, player["key"]) != "leader" or target == player["key"]:
		return "rank"
	var before := data.duplicate(true)
	guild["members"][target]["rank"] = "leader"
	guild["members"][player["key"]]["rank"] = "officer"
	return _commit(before, guild)


func _notice(player: Dictionary, text: Variant) -> String:
	var guild := guild_of(player["key"])
	if guild.is_empty():
		return "no_guild"
	if _rank(guild, player["key"]) == "member":
		return "rank"
	var clean: Variant = clean_text(text, MAX_NOTICE)
	if clean == null:
		return "text"
	var before := data.duplicate(true)
	guild["notice"] = clean
	return _commit(before, guild)


# --- helpers ------------------------------------------------------------------

## A game milestone for the activity feed ("activity.milestone", kind "guild"); the feed decides
## whether to show it.
func _milestone(player: Dictionary, milestone: String, title: String, text: String) -> void:
	if _events != null:
		_events.publish("activity.milestone", {"user": player["user"], "kind": "guild", "milestone": milestone, "value": 1, "title": title, "text": text,
			"guild": str(guild_of(player["key"]).get("name", ""))})

func _add_member(guild: Dictionary, player: Dictionary, rank: String) -> void:
	guild["members"][player["key"]] = {"name": player["name"], "class": player["class"], "rank": rank,
		"joined": int(Time.get_unix_time_from_system())}


func _rank(guild: Dictionary, key: String) -> String:
	return str(guild["members"].get(key, {}).get("rank", ""))


## The key of the guild member called `name` (any letter case), or "".
func _member_named(guild: Dictionary, name: Variant) -> String:
	if guild.is_empty() or not name is String:
		return ""
	for key: String in guild["members"]:
		if str(guild["members"][key]["name"]).to_lower() == name.strip_edges().to_lower():
			return key
	return ""


func _take_invite(key: String, guild_id: Variant) -> Dictionary:
	if not guild_id is String:
		return {}
	for invite: Dictionary in data["invites"].get(key, []):
		if invite["guild"] == guild_id:
			return invite
	return {}


## Keeps a member's stored name and class current (a class can change on rebirth).
func _refresh_member(player: Dictionary) -> void:
	var guild := guild_of(player["key"])
	if guild.is_empty():
		return
	var entry: Dictionary = guild["members"][player["key"]]
	if entry["name"] != player["name"] or entry["class"] != player["class"]:
		var before := data.duplicate(true)
		entry["name"] = player["name"]
		entry["class"] = player["class"]
		_commit(before, {})


func _drop_old_invites() -> void:
	var oldest := int(Time.get_unix_time_from_system()) - INVITE_DAYS * 86400
	for key: String in data["invites"].keys():
		data["invites"][key] = data["invites"][key].filter(func(invite: Dictionary) -> bool:
			return int(invite["at"]) >= oldest and data["guilds"].has(invite["guild"]))
		if data["invites"][key].is_empty():
			data["invites"].erase(key)


## Saves; on failure puts `before` back and refuses. On success sends the new view to the guild
## and announces every character whose guild or rank changed.
func _commit(before: Dictionary, guild: Dictionary) -> String:
	if not _save():
		data = before
		return "unavailable"
	_tell_guild(guild)
	_announce_changes(before)
	return ""


## "guild.membership" {key, guild, name, rank} for each character whose guild or rank differs from
## `before` (guild "" when it has none now), for modules that show it (identity).
func _announce_changes(before: Dictionary) -> void:
	if _events == null:
		return
	var was := _memberships(before)
	var now := _memberships(data)
	for key: String in was.keys() + now.keys():
		if was.get(key) != now.get(key):
			var entry: Array = now.get(key, ["", "", ""])
			_events.publish("guild.membership", {"key": key, "guild": entry[0], "name": entry[1], "rank": entry[2]})
			was[key] = now.get(key)


## Character key -> [guild id, guild name, rank] for every member in `state`.
static func _memberships(state: Dictionary) -> Dictionary:
	var found := {}
	for guild: Dictionary in state["guilds"].values():
		for key: String in guild["members"]:
			found[key] = [guild["id"], guild["name"], guild["members"][key]["rank"]]
	return found


func _tell_guild(guild: Dictionary) -> void:
	if guild.is_empty():
		return
	for peer_id: int in online_members(guild["id"]):
		send_to(peer_id, view(peer_id))


## A guild name: letters, digits and single spaces, MIN_NAME to MAX_NAME long; "" when not allowed.
static func clean_name(value: Variant) -> String:
	if not value is String:
		return ""
	var text: String = " ".join(value.strip_edges().split(" ", false))
	if text.length() < MIN_NAME or text.length() > MAX_NAME:
		return ""
	for character in text:
		if not (character == " " or character.is_valid_identifier() or character.is_valid_int()) or character == "_":
			return ""
	return text


## Free text up to `limit` characters; null when it holds control or direction-override characters.
static func clean_text(value: Variant, limit: int) -> Variant:
	if not value is String:
		return null
	for character: String in value:
		var code := character.unicode_at(0)
		if code < 32 or code == 127 or (code >= 0x202A and code <= 0x202E) or (code >= 0x2066 and code <= 0x2069):
			return null
	var text: String = value.strip_edges()
	return text if text.length() <= limit else null


# --- saving -------------------------------------------------------------------

## Loads the guilds. False when the saved copy exists but cannot be read (so nothing overwrites it).
func _load() -> bool:
	if _documents == null:
		return true
	var read: Variant = _documents.read_document(SAVE_KEY, {})
	if not read is Dictionary or read.get("ok") != true:
		return false
	var saved: Variant = read.get("data", {})
	if not saved is Dictionary:
		return true
	data["next"] = maxi(1, int(saved.get("next", 1))) if (saved.get("next") is int or saved.get("next") is float) else 1
	for id: Variant in (saved.get("guilds", {}) if saved.get("guilds") is Dictionary else {}):
		var guild: Variant = saved["guilds"][id]
		if _valid_guild(guild):
			data["guilds"][str(id)] = guild
	for key: Variant in (saved.get("invites", {}) if saved.get("invites") is Dictionary else {}):
		if saved["invites"][key] is Array:
			data["invites"][str(key)] = saved["invites"][key].filter(func(invite: Variant) -> bool:
				return invite is Dictionary and invite.get("guild") is String and invite.get("from") is String and (invite.get("at") is int or invite.get("at") is float))
	return true


## A saved guild with the fields this module reads, and members it can show; others are skipped.
static func _valid_guild(guild: Variant) -> bool:
	if not guild is Dictionary or not guild.get("members") is Dictionary or guild["members"].is_empty():
		return false
	for field: String in ["id", "name", "world", "notice"]:
		if not guild.get(field) is String:
			return false
	for entry: Variant in guild["members"].values():
		if not entry is Dictionary or not entry.get("name") is String or not entry.get("class") is String or not str(entry.get("rank")) in RANKS:
			return false
	return true


func _save() -> bool:
	if _documents == null:
		return true
	return _documents.write_document(SAVE_KEY, data) == true
