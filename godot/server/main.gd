extends "res://shared/link.gd"
## The original 2.5D arena server (ENet): players, enemies, drops and saving on a fixed tick.
## It also hosts the HTTP API child (auth_http.gd), which runs the module server.

var db = preload("store.gd").new()
var bus = preload("modules.gd").new()
var grids = range(World.MAPS.size()).map(World.grid)
var players = {}
var limits = {}
var enemies = []
var drops = []
var elapsed = 0.0
var tick = 0
@onready var auth_http:Node = $AuthHttp

func _ready():
	if not auth_http.start():
		push_error("Failed to start HTTP auth service")
		get_tree().quit(1)
		return
	if DirAccess.dir_exists_absolute("res://plugins"):
		for file in DirAccess.get_files_at("res://plugins"):
			if file.ends_with(".gd") and not bus.register(load("res://plugins/"+file).new()):
				get_tree().quit(1)
				return
	if not bus.start() or not db.open() or peer.create_server(port, 32) != OK:
		push_error("Failed to start arena")
		get_tree().quit(1)
		return
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_disconnected.connect(disconnect_pilot)
	for pos in [Vector2i(6,8),Vector2i(12,5),Vector2i(11,13)]:
		enemies.append({pos=pos, spawn=pos, hp=3, wake=0})
	print("Arena ready ", port, " HTTP auth ", auth_http.port, ("  HTTPS auth %d" % auth_http.https_port) if auth_http.https_port != 0 else "")
	for address in IP.get_local_addresses():
		if address.contains(".") and not address.contains(":") and not address.begins_with("127."):
			print("LAN endpoint candidate ",address,"  UDP ",port)

func _exit_tree():
	bus.stop()

func disconnect_pilot(id):
	players.erase(id)
	limits.erase(id)

func persist(p):
	if not db.save(p.key,p):
		push_error("Cannot save character")
		get_tree().quit(1)

func arrival():
	var occupied={}
	for other in players.values():
		if other.zone==0:
			occupied[other.pos]=true
	for tile in [World.HOME,Vector2i(32,32),Vector2i(30,30),Vector2i(32,30)]:
		if tile not in occupied:
			return tile
	# Expand outward for larger parties.
	for radius in range(0,7,2):
		for x in range(-radius,radius+1,2):
			for y in range(-radius,radius+1,2):
				var tile=World.HOME+Vector2i(x,y)
				if tile not in occupied and tile!=World.GATE and not World.blocked(0,tile):
					return tile
	# Fill any remaining walkable spaces when the spaced plots are occupied.
	for x in World.SIZE:
		for y in World.SIZE:
			var tile=Vector2i(x,y)
			if tile not in occupied and tile!=World.GATE and not World.blocked(0,tile):
				return tile
	return World.HOME

func login(id, data):
	var parts = data.split("|")
	if parts.size()!=3 or parts[0].length()!=64 or not parts[0].is_valid_hex_number() \
			or not parts[1].is_valid_ascii_identifier() or parts[1].length()>14 or parts[2] not in ["1","2"]:
		return
	var name_tag = parts[1]+"-"+parts[2]
	var key = name_tag
	var proof = parts[0].sha256_text()
	if db.records.get("@"+parts[1], proof) != proof or players.values().any(func(p): return p.key == key):
		notice.rpc_id(id,"Pilot unavailable")
		return
	db.records["@"+parts[1]] = proof
	var row = db.records.get(key)
	if row==null:
		var spawn=arrival()
		row=[0,spawn.x,spawn.y,10,0,World.SIZE]
	var pos = Vector2i(int(row[1]),int(row[2]))
	if int(row[0])==0:
		pos=World.restore_city(pos,row.size()==5)
	var p = {key=key, zone=int(row[0]), pos=pos, target=pos, hp=int(row[3]),
		scrap=int(row[4]), class_id=class_for(key), wake=tick+15, action=""}
	players[id] = p
	persist(p)
	notice.rpc_id(id,"Welcome "+key)

func class_for(key: String) -> String:
	var classes=["Warrior","Trojan","Archer","Sorcerer"]
	return classes[absi(key.hash())%classes.size()]

func level_for(p) -> int:
	return 1+int(p.scrap/5)

func gear_for(p) -> String:
	return "endgame" if level_for(p)>=4 else ("reinforced" if level_for(p)>=2 else "starter")

func receive(id, version, command, data):
	limits[id] = limits.get(id,0)+1
	if limits[id]>8 or data.length()>96 or command.length()>12:
		return
	if version != VERSION:
		notice.rpc_id(id,"Protocol mismatch")
		return
	if not players.has(id):
		if command=="login":
			login(id,data)
		return
	if command=="leave":
		disconnect_pilot(id)
		return
	var p = players[id]
	if p.hp<=0:
		return
	if command=="stall" and p.zone==0:
		var slot=World.STALLS.find(p.pos)
		if data=="close":
			p.erase("stall")
		elif data=="open" and slot>=0 and p.target==p.pos and not market().has(slot):
			p.stall=slot
	elif command=="move":
		var xy = data.split(",")
		if xy.size()==2 and Array(xy).all(func(n): return n.length()<=3 and n.is_valid_int()):
			var goal = Vector2i(int(xy[0]),int(xy[1]))
			if not World.blocked(p.zone,goal):
				p.target = goal
	elif command in ["attack","take","travel"]:
		p.action = command

# Ownership lives on the session so leaving also frees the plot.
func market():
	var owners={}
	for pilot in players.values():
		if pilot.has("stall"):
			owners[pilot.stall]=pilot.key
	return owners

func step(zone, pos, target):
	var path = grids[zone].get_id_path(pos,target)
	return path[1] if path.size()>1 else pos

func act(p):
	if p.hp<=0:
		if tick>=p.wake:
			p.hp=10
			p.zone=0
			p.pos=World.HOME
			p.target=p.pos
			persist(p)
		return
	var old = p.pos
	if p.pos!=p.target:
		# A destination may be hundreds of steps away. Solve once per route.
		if p.get("route_end")!=p.target or p.get("route_from")!=p.pos or p.get("route_zone")!=p.zone:
			p.route=grids[p.zone].get_id_path(p.pos,p.target)
			p.route_end=p.target
			p.route_zone=p.zone
			p.cursor=1
		if p.cursor<p.route.size():
			p.pos=p.route[p.cursor]
			p.cursor+=1
			p.route_from=p.pos
		else:
			p.target=p.pos
	if p.zone==0 and p.pos==World.REPAIR and p.hp<10:
		p.hp=10
		if old==p.pos:
			persist(p)
	var span = World.bridge_at(p.zone,p.pos)
	if not span.is_empty() and p.pos==World.far_end(span):
		p.zone=span.to
		p.pos=span.landing
		p.target=p.pos
	elif p.zone in [0,1] and p.action=="travel" and p.pos == [World.GATE,World.ENTRY][p.zone]:
		p.zone=1-p.zone
		p.pos=[World.GATE,World.ENTRY][p.zone]
		p.target=p.pos
	elif p.zone==1 and p.action=="attack":
		for e in enemies:
			if e.hp>0 and e.pos.distance_to(p.pos)<=1.5:
				e.hp-=1
				if e.hp==0:
					e.wake=tick+40
					drops.append({pos=e.pos, expires=tick+150})
				break
	elif p.zone==1 and p.action=="take":
		for d in drops:
			if d.pos.distance_to(p.pos)<=1.5:
				drops.erase(d)
				p.scrap+=1
				persist(p)
				bus.event.emit("salvage",p.key)
				break
	p.action=""
	if old!=p.pos:
		p.erase("stall")
		persist(p)
		if p.zone==0 and p.pos==p.target:
			var id=World.entrance_at(p.pos)
			if not id.is_empty():
				bus.event.emit("building_arrival",{plot=id,pilot=p.key})

func hunt(e):
	if e.hp<=0:
		if tick>=e.wake:
			e.pos=e.spawn
			e.hp=3
		return
	var nearest = null
	var distance = 6.0
	for p in players.values():
		var dist = p.pos.distance_to(e.pos)
		if p.zone==1 and p.hp>0 and dist<distance:
			nearest=p
			distance=dist
	if nearest==null:
		e.pos=step(1,e.pos,e.spawn)
	elif distance>1.5:
		e.pos=step(1,e.pos,nearest.pos)
	elif tick%5==0:
		nearest.hp-=2
		if nearest.hp==0:
			nearest.wake=tick+15
		persist(nearest)

func _process(delta):
	elapsed+=delta
	if elapsed<0.2:
		return
	elapsed=0
	tick+=1
	limits.clear()
	drops=drops.filter(func(d): return d.expires>tick)
	for p in players.values():
		act(p)
	for e in enemies:
		hunt(e)
	var minute = World.city_minute(Time.get_unix_time_from_system())
	var stalls=market()
	for id in players:
		var p=players[id]
		var visible={}
		for other in players.values():
			if other.zone==p.zone:
				visible[other.key]=[other.pos,other.hp,other.get("class_id",class_for(other.key)),level_for(other),gear_for(other)]
		snapshot.rpc_id(id,{minute=minute, me=p.key, zone=p.zone, pilots=visible, scrap=p.scrap,
			stalls=stalls if p.zone==0 else {}, bots=enemies if p.zone==1 else [], loot=drops if p.zone==1 else []})
