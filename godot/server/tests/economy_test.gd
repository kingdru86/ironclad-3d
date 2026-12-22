extends SceneTree

# The economy parent (city treasury, its channel) and its recovery shelf, wired to the real items
# module and death bag through the real module event bus. Stand-ins come from items_test.gd.
# Run: godot --headless --path godot/server --script tests/economy_test.gd

const ItemsTest := preload("res://tests/items_test.gd")
const Items := preload("res://modules/items/server.gd")
const Gear := preload("res://modules/items/gear.gd")
const DeathBag := preload("res://modules/items/deathbag/server.gd")
const Economy := preload("res://modules/economy/server.gd")
const Recovery := preload("res://modules/economy/recovery/server.gd")
const Events := preload("res://modkit/events.gd")

var failures := 0


class World extends ItemsTest.FakeWorld:
	func user_of(peer_id: int) -> String:
		return "user%d" % peer_id


class BrokenStore extends ItemsTest.FakeStore:
	func _init() -> void:
		broken = true


class Rig:
	var realtime := ItemsTest.FakeRealtime.new()
	var world := World.new()
	var services := ItemsTest.FakeServices.new()
	var combat := ItemsTest.FakeCombat.new()
	var events := Events.new()
	var items
	var economy
	var recovery
	var deathbag
	var treasury_store := ItemsTest.FakeStore.new()
	var shelf_store := ItemsTest.FakeStore.new()
	var bag_store := ItemsTest.FakeStore.new()
	var notices: Array = []


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _init() -> void:
	test_treasury()
	test_channel()
	test_values()
	test_shelf()
	test_restarts()
	test_manifests()
	print("economy test: ", "PASS" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)


func items_defaults() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://modules/items/manifest.json"))["config"]["defaults"]


func start(with_recovery := true) -> Rig:
	var rig := Rig.new()
	rig.services.services = {"core.realtime": rig.realtime, "world.players": rig.world, "combat.core": rig.combat}
	rig.items = Items.new()
	check(rig.items.module_start({"id": "items", "services": rig.services, "config": items_defaults(), "documents": rig.bag_store}) == true, "items start")
	rig.economy = Economy.new()
	check(rig.economy.module_start({"id": "economy", "services": rig.services, "config": {}, "documents": rig.treasury_store}) == true, "the economy starts")
	rig.deathbag = DeathBag.new()
	check(rig.deathbag.module_start({"id": "items-deathbag", "services": rig.services, "config": {}, "documents": ItemsTest.FakeStore.new(), "events": rig.events}) == true, "the death bag starts")
	if with_recovery:
		rig.recovery = Recovery.new()
		check(rig.recovery.module_start({"id": "economy-recovery", "services": rig.services, "config": {}, "documents": rig.shelf_store, "events": rig.events}) == true, "the recovery shelf starts")
	rig.events.subscribe("test", "notify.send", func(_topic, payload): rig.notices.append(payload))
	return rig


func join(rig: Rig, peer_id: int, key: String) -> void:
	rig.world.here[peer_id] = key
	rig.items.realtime_join(peer_id, "user%d" % peer_id, {"op": "join"})
	rig.economy.realtime_join(peer_id, "user%d" % peer_id, {"op": "join"})


func gear(slot: String, rarity: int, level: int, kind := "") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return Gear.make(slot, 0, rarity, level, rng, [], kind if not kind.is_empty() else ("sword" if slot == "weapon" else ""))


func op(rig: Rig, peer_id: int, message: Dictionary) -> void:
	rig.economy.players[peer_id]["op_ms"] = 0
	rig.economy.realtime_message(peer_id, "user%d" % peer_id, message)


## Player 1 dies carrying a helm, a sword and 7 potions; the remains then run out of time.
func lose_kit(rig: Rig) -> void:
	rig.items.add_gear(1, gear("head", 2, 20))
	rig.items.add_gear(1, gear("weapon", 4, 40))
	rig.items.add_item(1, "heal_potion", 7)
	rig.deathbag.combat_player_killed(1, Vector3(50, 0, 50))
	for id: int in rig.deathbag.remains:
		rig.deathbag.remains[id]["gone_ms"] = 0
	rig.deathbag.items_tick(5.0)


func test_treasury() -> void:
	var rig := start(false)
	var treasury = rig.economy
	check(treasury.balance() == 0 and treasury.ledger().is_empty(), "the treasury starts empty")
	check(treasury.deposit(120, "test", "first") == 120 and treasury.deposit(30, "test", "second") == 150, "deposits add up")
	check(treasury.ledger()[0]["note"] == "second" and treasury.ledger()[1]["amount"] == 120, "the ledger lists the newest first")
	for bad: Variant in [0, -5, null, "100", 2_000_000_000, [1]]:
		check(treasury.deposit(bad, "test") == -1, "a deposit of %s is refused" % str(bad))
	check(treasury.balance() == 150, "refused deposits change nothing")
	check(not treasury.spend(151, "guards") and treasury.spend(50, "guards", "night watch") and treasury.balance() == 100, "spending needs enough gold")
	check(treasury.ledger()[0]["amount"] == -50, "spending is recorded as a negative amount")
	check(treasury.deposit(5, "x".repeat(500), "y".repeat(500)) == 105 and treasury.ledger()[0]["note"].length() == Economy.MAX_NOTE, "long sources and notes are cut short")
	for i in 60:
		treasury.deposit(1, "loop")
	check(treasury.ledger().size() == treasury.ledger_rows, "the ledger keeps only its last rows")
	# It is saved, and a new start reads it back.
	var again = Economy.new()
	check(again.module_start({"id": "economy", "services": _services_for(rig), "config": {}, "documents": rig.treasury_store}) == true and again.balance() == 165, "the balance survives a restart: %d" % again.balance())
	# A store that cannot be read stops the start instead of overwriting the treasury.
	var blocked = Economy.new()
	var broken := BrokenStore.new()
	check(blocked.module_start({"id": "economy", "services": _services_for(rig), "config": {}, "documents": broken}) is String and broken.writes == 0, "an unreadable treasury is never overwritten")


## Fresh services sharing the rig's realtime and world (so a second economy can register).
func _services_for(rig: Rig) -> Object:
	var services := ItemsTest.FakeServices.new()
	services.services = {"core.realtime": ItemsTest.FakeRealtime.new(), "world.players": rig.world}
	return services


func test_channel() -> void:
	var rig := start(false)
	check(rig.economy.realtime_join(9, "user9", {"op": "join"}) is String, "joining needs a character in the world")
	check(rig.economy.realtime_join(9, "user9", {"op": "hello"}) is String, "the first message must be join")
	rig.world.here[1] = "p_one"
	check(rig.economy.realtime_join(1, "user1", {"op": "join"}) == true, "a player in the world joins")
	check(rig.realtime.last(1, "treasury").get("balance") == 0, "joining sends the treasury")
	rig.economy.deposit(40, "test")
	op(rig, 1, {"op": "treasury"})
	check(rig.realtime.last(1, "treasury")["balance"] == 40 and rig.realtime.last(1, "treasury")["recent"].size() == 1, "the treasury can be asked for again")
	op(rig, 1, {"op": "nonsense"})
	check(rig.realtime.last(1, "denied")["reason"] == "op", "an op nobody knows is refused")
	rig.economy.realtime_message(1, "user1", {"op": "treasury"})
	rig.economy.realtime_message(1, "user1", {"op": "treasury"})
	check(rig.realtime.last(1, "denied")["reason"] == "busy", "asking too fast is refused")
	rig.economy.realtime_leave(1, "user1")
	check(not rig.economy.players.has(1), "leaving forgets the player")


func test_values() -> void:
	var rig := start()
	var shelf = rig.recovery
	var values: Array = []
	for rarity in 5:
		values.append(shelf.value_of({"id": "gear", "gear": gear("head", rarity, 20)}))
	check(values == [48, 72, 120, 192, 288], "gear value climbs with rarity: %s" % str(values))
	check(shelf.value_of({"id": "gear", "gear": gear("head", 0, 40)}) > values[0], "and with item level")
	check(shelf.value_of({"id": "heal_potion", "qty": 7}) == 7 * int(items_defaults()["items"]["heal_potion"]["sell"]), "potions are worth their sell price each")
	for bad: Variant in [{"id": "gear", "gear": {"level": "x", "rarity": null}}, {"id": "nothing"}, {"id": "heal_potion", "qty": -4}]:
		check(shelf.value_of(bad) >= 1, "odd items are still worth at least 1: %s" % str(bad))


func test_shelf() -> void:
	var rig := start()
	join(rig, 1, "p_one")
	join(rig, 2, "p_two")
	lose_kit(rig)
	var shelf = rig.recovery
	check(rig.deathbag.remains.is_empty() and shelf.listings.size() == 3, "expired remains move to the shelf: %d listings" % shelf.listings.size())
	check(rig.notices.size() == 1 and rig.notices[0]["to"] == "user1" and "3 of your lost items" in rig.notices[0]["text"], "the owner is notified: %s" % str(rig.notices))
	# What each player sees.
	op(rig, 1, {"op": "recovery"})
	var mine: Dictionary = rig.realtime.last(1, "recovery")
	check(mine["mine"].size() == 3 and mine["market"].is_empty(), "the owner sees their 3 items to buy back")
	check(mine["mine"].all(func(view): return view["seconds_left"] > 86000 and view["item"].has("name")), "each with its name and about 24 hours left")
	op(rig, 2, {"op": "recovery"})
	check(rig.realtime.last(2, "recovery")["mine"].is_empty() and rig.realtime.last(2, "recovery")["market"].is_empty(), "others see nothing during the buy-back time")
	var helm_id: int = -1
	var sword_id: int = -1
	var potion_id: int = -1
	for id: int in shelf.listings:
		var item: Dictionary = shelf.listings[id]["item"]
		if item.get("gear") is Dictionary:
			if item["gear"]["slot"] == "head":
				helm_id = id
			else:
				sword_id = id
		else:
			potion_id = id
	# Buying back.
	op(rig, 2, {"op": "recovery_buy", "id": helm_id})
	check(rig.realtime.last(2, "denied")["reason"] == "not_yours", "only the owner may buy during the buy-back time")
	op(rig, 1, {"op": "recovery_buy", "id": helm_id})
	check(rig.realtime.last(1, "denied")["reason"] == "gold", "without the gold it is refused")
	rig.items.add_gold(1, 1000)
	var price: int = shelf.price_of(shelf.listings[helm_id], Time.get_unix_time_from_system())
	op(rig, 1, {"op": "recovery_buy", "id": helm_id})
	check(rig.items.gold_of(1) == 1000 - price and rig.items.bag_of(1)["slots"].size() == 1, "buying back costs its value and returns the helm: price %d" % price)
	check(rig.economy.balance() == price and rig.economy.ledger()[0]["source"] == "buyback", "the gold goes to the city treasury as a buy-back")
	check(rig.realtime.last(1, "recovery_bought")["price"] == price and not shelf.listings.has(helm_id), "the buyer is told and the listing is gone")
	op(rig, 1, {"op": "recovery_buy", "id": helm_id})
	check(rig.realtime.last(1, "denied")["reason"] == "gone", "the same listing cannot be bought twice")
	for bad: Variant in ["7", null, -1, 99999, 1.5e20]:
		op(rig, 1, {"op": "recovery_buy", "id": bad})
		check(rig.realtime.last(1, "denied")["reason"] == "gone", "a bad id is refused: %s" % str(bad))
	# After the buy-back time anyone may buy, at a higher price.
	for id: int in shelf.listings:
		shelf.listings[id]["owner_until"] = Time.get_unix_time_from_system() - 1.0
	op(rig, 2, {"op": "recovery"})
	var market: Array = rig.realtime.last(2, "recovery")["market"]
	check(market.size() == 2 and market.all(func(view): return view["owner"] == "Hero1"), "then everyone sees the market, with whose items they were")
	var sale: int = shelf.price_of(shelf.listings[sword_id], Time.get_unix_time_from_system())
	check(sale == int(round(shelf.listings[sword_id]["value"] * 1.5)), "the market price is 1.5x the value")
	rig.items.add_gold(2, 5000)
	var cap: int = rig.items.capacity
	for i in cap:
		rig.items.add_item(2, "heal_potion" if i % 2 == 0 else "mana_potion", 99)
	op(rig, 2, {"op": "recovery_buy", "id": sword_id})
	check(rig.realtime.last(2, "denied")["reason"] == "full" and rig.items.gold_of(2) == 5000, "a full bag is refused before any gold is taken")
	rig.items.bag_of(2)["slots"] = []
	var before: int = rig.economy.balance()
	op(rig, 2, {"op": "recovery_buy", "id": sword_id})
	check(rig.items.gold_of(2) == 5000 - sale and rig.economy.balance() == before + sale and rig.economy.ledger()[0]["source"] == "recovery sale", "a stranger buys the sword; the treasury gets the sale")
	# What nobody buys is sold off for a quarter of its value.
	var left: int = shelf.listings[potion_id]["value"]
	before = rig.economy.balance()
	check(shelf.clear_unsold(Time.get_unix_time_from_system()) == 0, "nothing is sold off before its time")
	check(shelf.clear_unsold(Time.get_unix_time_from_system() + 8.0 * 86400.0) == int(round(left * 0.25)) and shelf.listings.is_empty(), "unsold items are sold to traders")
	check(rig.economy.balance() == before + int(round(left * 0.25)) and rig.economy.ledger()[0]["source"] == "unsold", "for the treasury")
	# Odd payloads put nothing on the shelf.
	for bad: Variant in [null, "x", {}, {"items": "x"}, {"items": [null, 5, {"qty": 3}]}]:
		check(shelf.shelve(bad) == 0, "nothing is shelved from %s" % str(bad))
	# A full shelf sells new arrivals straight to traders.
	shelf.max_listings = 1
	shelf.shelve({"user": "user1", "owner": "Hero1", "owner_key": "p_one", "items": [{"id": "heal_potion", "qty": 4}, {"id": "heal_potion", "qty": 40}]})
	check(shelf.listings.size() == 1 and rig.economy.ledger()[0]["note"] == "lost items, shelf full", "when the shelf is full the rest is sold off")


func test_restarts() -> void:
	var rig := start()
	join(rig, 1, "p_one")
	lose_kit(rig)
	var count: int = rig.recovery.listings.size()
	var again = Recovery.new()
	var services := ItemsTest.FakeServices.new()
	services.services = rig.services.services
	check(again.module_start({"id": "economy-recovery", "services": services, "config": {}, "documents": rig.shelf_store, "events": Events.new()}) == true and again.listings.size() == count, "the shelf survives a restart")
	again.shelve({"user": "user1", "owner": "Hero1", "owner_key": "p_one", "items": [{"id": "heal_potion", "qty": 1}]})
	check(again.listings.keys().max() > rig.recovery.listings.keys().max(), "new listings never reuse an old id")
	var blocked = Recovery.new()
	var broken := BrokenStore.new()
	check(blocked.module_start({"id": "economy-recovery", "services": services, "config": {}, "documents": broken}) is String and broken.writes == 0, "an unreadable shelf is never overwritten")
	# Remains whose time ran out while the server was down are shelved when it starts again.
	var store := ItemsTest.FakeStore.new()
	store.docs["remains"] = {"next": 2, "remains": [{"id": 1, "p": [0, 0, 0], "owner": "Hero3", "owner_key": "p_three", "user": "user3",
		"gone_unix": Time.get_unix_time_from_system() - 60.0, "items": [{"uid": 1, "id": "heal_potion", "qty": 2}]}]}
	var heard: Array = []
	var events := Events.new()
	events.subscribe("test", "items.remains_expired", func(_topic, payload): heard.append(payload))
	var bag = DeathBag.new()
	check(bag.module_start({"id": "items-deathbag", "services": rig.services, "config": {}, "documents": store, "events": events}) == true, "the death bag starts with old remains")
	check(heard.size() == 1 and heard[0]["user"] == "user3" and bag.remains.is_empty() and store.docs["remains"]["remains"].is_empty(), "remains that ran out while it was down are announced and cleared")
	# Without the recovery shelf, expiring remains are announced to nobody and simply vanish.
	var bare := start(false)
	join(bare, 1, "p_one")
	lose_kit(bare)
	check(bare.deathbag.remains.is_empty() and bare.economy.balance() == 0, "without the shelf, expiry works as before")


func test_manifests() -> void:
	var parent: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/economy/manifest.json"))
	var part: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://modules/economy/recovery/manifest.json"))
	check(part["requires"]["economy"] == "^" + parent["version"], "the shelf requires its parent's version")
	check(part["config"]["defaults"]["buyback_hours"] == 24 and part["config"]["defaults"]["sale_days"] == 7, "shipped with 24 hours to buy back and 7 days on the market")
	var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string("res://modules/catalog.json"))
	check("res://modules/economy/manifest.json" in catalog and "res://modules/economy/recovery/manifest.json" in catalog, "both are in the catalog")
