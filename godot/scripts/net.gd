class_name Net
extends Node
## Port: two players over a network, one campaign (the original's serial link,
## 0xFA36; docs/superpowers/specs/2026-12-22-two-player-design.md).
##
## The host's machine runs the world as in a one player game. After each pass
## it sends the guest what changed (NetState), and the guest puts that into its
## own copy instead of running a pass, so its 3D view and screens draw a game
## as ever. Each player's machine runs the vehicle that player drives: the
## guest sends its vehicle, fire and flare once a game frame; shots, damage,
## enemies and the economy are the host's. What the guest changes on the screens
## (act) is done on its copy at once and sent to be done on the host's, whose
## answer is final.
##
## Static, so that scripts and tests read it without the scene tree; the
## autoload "NetNode" (this script) moves the packets every display frame.

const PROTOCOL := 1
const PORT := 41994
const SEARCH_PORT := 41995
const MAX_PACKET := 2000000
const QUEUE := 3  # game frames kept waiting before the oldest are hurried through
const SCREEN_PASSES := 5  # on the screens a pass a vertical blank (50 a second): one in five is sent
const CONFIG := "user://net.cfg"

enum { OFF, WAITING, JOINING, LINKED }
static var state := OFF
static var is_host := false
static var my_slot := -1  # the vehicle driven here (-1: none)
static var partner_slot := -1  # 0xFCFC: the partner's
static var paused := false
static var partner := ""  # the partner's name
static var notice := ""  # the last thing to tell the player about the link
static var public_address := ""  # hosting for the internet: what to give the partner
static var found: Array = []  # [name, address, busy], from search()
static var view_wreck: Wreck = null  # the wreck this machine's 3D view is playing (WorldViewer.wreck)
static var last_address := ""
static var _node: Net

static var _peer: ENetMultiplayerPeer
static var _partner_id := 0
static var _greeted := {}  # host: peers connected but not yet let in -> when
static var _sent := {}  # host: the last capture sent
static var _mirror := {}  # guest: the same, as received
static var _queue: Array = []  # host: the guest's vehicle packets; guest: the host's passes
static var _starved := true
static var _events: Array = []
static var _passes := 0
static var _again := 0  # the section to send whole next
static var _smoke_from := 0
static var _was_held := {}  # host: what the guest's record held before the pass
static var _in_pass := false
static var _for_guest := 0  # host: >0 while something is done on the guest's behalf only
static var _acting := false
static var _act_n := 0  # guest: actions sent; host: the last one done
static var _known: Array = []
static var _guest_mini := 0  # the guest's own +$72 (Combat.mini_reload)
static var _fire := false
static var _press := false  # the partner pressed it since the last pass (Combat.tick)
static var _decoy := false
static var _lock := false
static var _search: PacketPeerUDP
static var _answer: PacketPeerUDP
static var _next_search := 0.0
static var _upnp: Thread
static var test_lag := 0  # tests: milliseconds every packet is held back here
static var _held: Array = []


static func linked() -> bool:
	return state == LINKED


static func hosting() -> bool:
	return state == LINKED and is_host


static func guest() -> bool:
	return state == LINKED and not is_host


## The partner is in this vehicle (0x1205E, 0x16E3A: it cannot be picked).
static func taken(k: int) -> bool:
	return linked() and k >= 0 and k == partner_slot


## The world runs at the 3D view's pace: somebody is driving.
static func slow() -> bool:
	return linked() and (my_slot >= 0 or partner_slot >= 0)


# --- Starting and ending -----------------------------------------------------------

## Waits for a partner; "" or what went wrong. The game goes on meanwhile.
static func host(internet := false, port := PORT) -> String:
	leave()
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_server(port, 4) != OK:
		_peer = null
		return "CANNOT HOST: IS A GAME ALREADY HOSTED HERE?"
	_peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	_peer.peer_connected.connect(func(id): _greeted[id] = Time.get_ticks_msec())
	_peer.peer_disconnected.connect(_gone)
	is_host = true
	state = WAITING
	_answer = PacketPeerUDP.new()
	if _answer.bind(SEARCH_PORT) != OK:
		_answer = null  # it can still be joined by its address
	public_address = ""
	if internet:
		public_address = "..."
		_upnp = Thread.new()
		_upnp.start(_open_router.bind(port))
	return ""


static func join(address: String) -> String:
	leave()
	address = address.strip_edges()
	var port := PORT
	var c := address.rfind(":")
	if c > 0 and address.count(":") == 1:
		port = address.substr(c + 1).to_int()
		address = address.substr(0, c)
	if address == "" or port < 1 or port > 65535:
		return "THAT IS NOT AN ADDRESS"
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(address, port) != OK:
		_peer = null
		return "CANNOT REACH THAT ADDRESS"
	_peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	_peer.peer_connected.connect(func(_id): _send({"t": "hi", "v": PROTOCOL, "exe": _exe_mark(), "name": my_name()}, 1))
	_peer.peer_disconnected.connect(_gone)
	is_host = false
	state = JOINING
	last_address = address if port == PORT else "%s:%d" % [address, port]
	return ""


## Ends the link. A guest that was playing goes on alone with its copy.
static func leave(why := "") -> void:
	var was := state
	var was_guest := guest()
	stop_search()
	if _peer != null:
		if state == LINKED:
			_send({"t": "bye", "why": why}, _partner_id)
			_peer.poll()
		_peer.close()
		_peer = null
	if _answer != null:
		_answer.close()
		_answer = null
	if _upnp != null:
		if _upnp.is_started():
			_upnp.wait_to_finish()
		_upnp = null
	if public_address != "":
		_shut_router()
		public_address = ""
	if was_guest:
		_alone()
	state = OFF
	is_host = false
	if was != OFF:
		_forget_partner()


static func _forget_partner() -> void:
	_held.clear()
	partner_slot = -1
	partner = ""
	paused = false
	_partner_id = 0
	_sent = {}
	_mirror = {}
	_queue.clear()
	_events.clear()
	_known.clear()
	_act_n = 0
	_starved = true
	_was_ahead = false
	busy = false


## A guest whose host has gone runs the world itself from here: the links a
## save's loader makes too (WorldSave.restore).
static func _alone() -> void:
	while not _queue.is_empty():
		_take(_queue.pop_front())
	for u in Game.combat.units:
		if u.active and u.home != null and u.home.index >= 0 and u.home.index < Game.map.structures.size() \
				and Game.map.structures[u.home.index] == u.home:
			u.home.unit = u


static func _gone(id: int) -> void:
	_greeted.erase(id)
	if is_host:
		if id == _partner_id:
			_release_partner()
			_forget_partner()
			state = WAITING
			_say("PLAYER 2 HAS LEFT")
		return
	if state == JOINING:
		if notice == "" or notice.begins_with("JOINING"):
			notice = "NO ANSWER FROM THAT ADDRESS"
		_drop()
	elif state == LINKED:
		_drop()
		_say("CONNECTION LOST - PLAYING ON ALONE")


## The guest's end without telling the host (it has gone).
static func _drop() -> void:
	if guest():
		_alone()
	if _peer != null:
		_peer.close.call_deferred()
	_peer = null
	state = OFF
	_forget_partner()


## The partner's vehicle goes on by itself, as one that has been left does.
static func _release_partner() -> void:
	while not _queue.is_empty():
		_guest_vehicle(_queue.pop_front())
	if partner_slot >= 0:
		Game.combat.sync_load(partner_slot)
		Game.strategy.slot_keep(partner_slot)
		for x in ["m", "f", "p", "v"]:
			_sent.erase("%s%d" % [x, partner_slot])
	partner_slot = -1
	_fire = false
	_press = false
	_decoy = false


static func my_name() -> String:
	for v in ["COMPUTERNAME", "HOSTNAME"]:
		if OS.get_environment(v) != "":
			return OS.get_environment(v).to_upper().substr(0, 20)
	return "PLAYER"


static var _mark := ""
static func _exe_mark() -> String:
	if _mark == "":
		_mark = FileAccess.get_md5(GameFiles.path("AG2.EXE"))
	return _mark


static func _say(text: String) -> void:
	notice = text
	if _node != null:
		_node.show_notice(text)


# --- Finding games on the home network -----------------------------------------------

static func search() -> void:
	stop_search()
	found = []
	_search = PacketPeerUDP.new()
	_search.set_broadcast_enabled(true)
	_search.bind(0)
	_next_search = 0.0


static func stop_search() -> void:
	if _search != null:
		_search.close()
		_search = null


static func _search_frame(delta: float) -> void:
	if _answer != null:
		while _answer.get_available_packet_count() > 0:
			var q := _answer.get_packet()
			if q.size() < 64 and q.get_string_from_ascii() == "AG2 GAMES?":
				_answer.set_dest_address(_answer.get_packet_ip(), _answer.get_packet_port())
				_answer.put_packet(var_to_bytes(["AG2", PROTOCOL, my_name(), _peer.host.get_local_port() if _peer != null else PORT, state == LINKED]))
	if _search == null:
		return
	_next_search -= delta
	if _next_search <= 0.0:
		_next_search = 1.0
		for to in ["255.255.255.255", "127.0.0.1"]:
			_search.set_dest_address(to, SEARCH_PORT)
			_search.put_packet("AG2 GAMES?".to_ascii_buffer())
	while _search.get_available_packet_count() > 0:
		var b := _search.get_packet()
		if b.size() > 256:
			continue
		var a = bytes_to_var(b)
		if not a is Array or a.size() != 5 or not a[0] is String or a[0] != "AG2" or not a[2] is String \
				or not a[3] is int or not a[4] is bool:
			continue
		var at := _search.get_packet_ip()
		if a[3] != PORT:
			at += ":%d" % a[3]
		var row := [a[2].substr(0, 20), at, a[4]]
		found = found.filter(func(f): return f[1] != at and f[0] != row[0])
		found.append(row)


## This machine's addresses on the home network.
static func home_addresses() -> Array:
	var out := []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and (a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172.")):
			out.append(a)
	return out


## Asks the router to let the partner in (UPnP); in a thread, it takes seconds.
static func _open_router(port: int) -> void:
	var u := UPNP.new()
	var got := ""
	if u.discover(3000, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() != null \
			and u.get_gateway().is_valid_gateway():
		if u.add_port_mapping(port, port, "Armour-Geddon II", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS:
			got = u.query_external_address()
	_router_done.call_deferred(got, u if got != "" else null, port)


static var _router: UPNP
static var _router_port := 0
static func _router_done(got: String, u: UPNP, port: int) -> void:
	if state == OFF or not is_host:
		if u != null:
			u.delete_port_mapping(port, "UDP")
		return
	_router = u
	_router_port = port
	public_address = got if got != "" else "?"


static func _shut_router() -> void:
	if _router != null:
		_router.delete_port_mapping(_router_port, "UDP")
	_router = null


# --- Packets -----------------------------------------------------------------------

static func _send(d: Dictionary, to: int) -> void:
	if _peer == null:
		return
	_peer.set_target_peer(to)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_peer.put_packet(var_to_bytes(d))


## Every display frame, whatever scene is on.
static func pump(delta: float) -> void:
	_search_frame(delta)
	if _peer == null:
		return
	_peer.poll()
	while _peer != null and _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		var b := _peer.get_packet()
		if b.size() > MAX_PACKET or b.size() < 8 or b.decode_u8(0) != TYPE_DICTIONARY:
			continue
		var d = bytes_to_var(b)  # plain values only: objects are refused
		if not d is Dictionary or not d.get("t") is String:
			continue
		_held.append([Time.get_ticks_msec() + test_lag, from, d])
	while not _held.is_empty() and _held[0][0] <= Time.get_ticks_msec():
		var h: Array = _held.pop_front()
		if is_host:
			_from_guest(h[1], h[2])
		elif h[1] == 1:
			_from_host(h[2])
	if _peer == null:
		return
	if is_host:
		for id in _greeted.keys():  # connected but said nothing
			if Time.get_ticks_msec() - _greeted[id] > 5000:
				_greeted.erase(id)
				_peer.disconnect_peer(id)
	elif _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_gone(1)


static func _refuse(id: int, why: String) -> void:
	_send({"t": "no", "why": why}, id)
	_greeted[id] = Time.get_ticks_msec() - 4500  # time for it to arrive


static func _from_guest(id: int, d: Dictionary) -> void:
	if id != _partner_id:
		if d["t"] != "hi" or not _greeted.has(id):
			return
		if d.get("v") != PROTOCOL:
			_refuse(id, "THE OTHER GAME IS A DIFFERENT VERSION")
		elif d.get("exe") != _exe_mark():
			_refuse(id, "THE OTHER GAME HAS A DIFFERENT AG2.EXE")
		elif state == LINKED:
			_refuse(id, "THAT GAME ALREADY HAS TWO PLAYERS")
		elif not Game.started or Game.ended():
			_refuse(id, "THAT GAME IS OVER")
		else:
			_greeted.erase(id)
			_partner_id = id
			state = LINKED
			partner = d.get("name").substr(0, 20) if d.get("name") is String else "PLAYER 2"
			_peer.get_peer(id).set_timeout(0, 4000, 10000)
			send_game()
			_say("%s HAS JOINED" % partner)
		return
	match d["t"]:
		"me":
			if partner_slot >= 0 and _queue.size() < 50:
				_queue.append(d)
		"take":
			var k = d.get("k")
			if not k is int:
				return
			if k < 0 or k >= Strategy.SLOTS or k == my_slot or not Game.strategy.slots[k].deployed:
				_send({"t": "deny", "k": k}, id)
				return
			_release_partner()
			partner_slot = k
		"leave":
			_release_partner()
		"lost":
			var kind = d.get("kind")
			if partner_slot >= 0 and kind is String and Wreck.MESSAGES.has(kind):
				var v := Game.strategy.slots[partner_slot]
				_release_partner()
				if v.design < 0 or not v.deployed or v.wreck != null or v.dead_in_lift or v.lost_by != "":
					return
				if v.lift != 0:  # 0x19D48: on its lift
					v.dead_in_lift = true
					Game.combat.players[Game.strategy.slots.find(v)].destroyed = true
					Game.strategy.log_event(Wreck.MESSAGES["lift"], Game.strategy.slots.find(v))
				else:
					v.lost_by = kind
		"do":
			if d.get("name") is String and d.get("args") is Array and d.get("n") is int:
				_for_guest += 1
				_do(d["name"], d["args"], true)
				_for_guest -= 1
				_act_n = d["n"]
				for sec in _sent.keys():  # the answer: these whole, whatever came of it
					if sec.rstrip("0123456789") in TOUCHES.get(d["name"], []):
						_sent.erase(sec)
				if d["name"] == "take_dump" and _sent.has("st") and d["args"].size() == 2:
					_sent["st"].erase(d["args"][1])
		"know":
			if d.get("list") is Array:
				for n in d["list"]:
					if n is int and n >= 0 and n < Game.map.structures.size():
						Game.map.structures[n].known = true
		"pause":
			paused = d.get("on") == true
		"bye":
			_peer.disconnect_peer(id)


static func _from_host(d: Dictionary) -> void:
	match d["t"]:
		"no":
			notice = str(d.get("why", "REFUSED"))
			_drop()
		"all":
			_new_game(d)
		"w":
			if state == LINKED:
				_queue.append(d)
		"deny":
			if d.get("k") is int and d["k"] == my_slot:
				my_slot = -1
				_say("THE OTHER PLAYER HAS THAT VEHICLE")
				_to_ops()
		"pause":
			paused = d.get("on") == true
		"bye":
			var why := str(d.get("why", ""))
			_drop()
			_say(why if why != "" else "THE HOST HAS LEFT - PLAYING ON ALONE")
			if why != "" and not Game.ended():  # (the end of the campaign plays out here too)
				Game.end_game()
				_to_ops()


## Host: the whole game to the partner, as it joins and after a load.
static func send_game() -> void:
	if not hosting():
		return
	_release_partner()
	_queue.clear()
	_events.clear()
	_act_n = 0
	_sent = NetState.capture(my_slot, view_wreck)
	_send({"t": "all", "pick": Game.map.launch_pick, "difficulty": Game.difficulty, "floor": Game.difficulty_floor,
		"testers": Game.testers, "d": _sent, "hs": my_slot, "paused": paused, "name": my_name()}, _partner_id)


static func _new_game(d: Dictionary) -> void:
	_forget_partner()
	_partner_id = 1
	partner = str(d["name"])
	partner_slot = d["hs"]
	paused = d["paused"]
	my_slot = -1
	Game.difficulty = PackedInt32Array(d["difficulty"])
	Game.difficulty_floor = d["floor"]
	Game.testers = d["testers"]
	Game.new_map(d["pick"])
	Game.strategy = Strategy.new(Game.exe, Game.map)
	Game._new_combat()
	state = LINKED
	_peer.get_peer(1).set_timeout(0, 4000, 10000)
	NetState.merge(_mirror, d["d"])
	NetState.apply(d["d"], _mirror, -1, [], true)
	Game.started = true
	Game.last_slot = -1
	Game.launch_slot = -1
	Game.watch = false
	_say("PLAYING WITH %s" % partner)
	_to_ops()


static func _to_ops() -> void:
	Game.screen = Game.SCREEN_OPS
	Game.last_slot = -1
	Game.launch_slot = -1
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.current_scene != null:
		tree.change_scene_to_file.call_deferred("res://strategy.tscn")


# --- A world pass ------------------------------------------------------------------

## Host, before a pass: the guest's vehicle as it is now.
static func before_pass() -> void:
	if not hosting():
		return
	_in_pass = true
	_smoke_from = Game.combat.new_smoke.size()
	_decoy = false
	if partner_slot >= 0:
		var v := Game.strategy.slots[partner_slot]
		if v.design < 0 or not v.deployed:  # recycled, retrieved or gone
			_queue.clear()
			partner_slot = -1
		elif not _queue.is_empty():
			_guest_vehicle(_queue.pop_front())
			while _queue.size() > QUEUE:
				_guest_vehicle(_queue.pop_front())
	_was_held = {}
	if partner_slot >= 0:
		var b := Game.combat.players[partner_slot]
		for n in ["sel", "power", "cloaked"]:
			_was_held[n] = b.get(n)


static func _guest_vehicle(d: Dictionary) -> void:
	_fire = d.get("fire") == true
	_press = _press or d.get("press") == true
	_decoy = _decoy or d.get("decoy") == true
	_lock = d.get("locked") == true
	if d.get("v") is Dictionary:
		NetState.apply_vehicle(partner_slot, d["v"])


## Host, in the pass where our own fire button is read: the partner's
## (0x1D0D4..0x1D120, the second vehicle's).
static func guest_fire() -> void:
	if not hosting() or partner_slot < 0:
		return
	_for_guest += 1
	Game.combat.fire_for(partner_slot, _fire or _press, _decoy, _lock, _press)
	_press = false
	_for_guest -= 1


## Host, after a pass: what has changed goes to the guest.
static func after_pass() -> void:
	if not hosting():
		return
	_in_pass = false
	var c := Game.combat
	for e in c.new_smoke.slice(_smoke_from):
		_events.append(["smoke", e[0], e[1]])
	if partner_slot >= 0:  # what a hit changed of what the guest holds
		var b := c.players[partner_slot]
		for n in _was_held:
			if b.get(n) != _was_held[n]:
				_events.append(["set", n, b.get(n)])
	_passes += 1
	if not slow() and _passes % SCREEN_PASSES != 0 and not Game.ended():
		return
	# One section whole each time, in turn (all of them in about 10 seconds), so
	# that no difference can last, and without a burst a slow line would feel.
	# The structures are left out: they are big, and only take_dump touches them
	# on the guest's side (_from_guest).
	if not _sent.is_empty():
		_again = (_again + 1) % _sent.size()
		var sec: String = _sent.keys()[_again]
		if sec != "st":
			_sent.erase(sec)
	var now := NetState.capture(my_slot, view_wreck)
	_send({"t": "w", "d": NetState.diff(_sent, now), "ev": _events, "hs": my_slot, "ack": _act_n}, _partner_id)
	_sent = now
	_events = []


## Guest, in place of a pass: the next of the host's, and our vehicle to it.
static func guest_pass(driven: int, fire: bool, decoy: bool, press := false) -> void:
	if driven < 0 and Game.combat.players.has(Game.combat.player):
		Game.combat.release()
	if driven < 0:  # the screens and the tower watch: all there is
		while not _queue.is_empty():
			_take(_queue.pop_front())
	else:
		# A pass a frame, as they were made; after a gap one is kept in hand, so
		# that a late one does not stop everything again.
		if _starved and _queue.size() >= 2:
			_starved = false
		if not _starved:
			if _queue.is_empty():
				_starved = true
			else:
				_take(_queue.pop_front())
				while _queue.size() > QUEUE:
					_take(_queue.pop_front())
	if not _known.is_empty():
		_send({"t": "know", "list": _known}, 1)
		_known = []
	if driven >= 0 and driven == my_slot:
		_send({"t": "me", "v": NetState.vehicle(driven), "fire": fire, "press": press, "decoy": decoy, "locked": Game.combat.lock_flag}, 1)


static func _take(d: Dictionary) -> void:
	var s := Game.strategy
	partner_slot = d["hs"]
	NetState.merge(_mirror, d["d"])
	# What we have just changed shows as we left it until the host has done it too.
	var ours: bool = d["ack"] < _act_n or busy
	NetState.apply(d["d"], _mirror, my_slot, HELD if ours else [])
	if not ours and _was_ahead:
		var whole := {}
		for sec in _mirror:
			if sec.rstrip("0123456789") in HELD:
				whole[sec] = _mirror[sec]
		NetState.apply(whole, _mirror, my_slot)
	_was_ahead = ours
	if my_slot >= 0:
		var v := s.slots[my_slot]
		if v.design < 0 or not v.deployed:  # retrieved, recycled or refused
			s.retrieved.append(my_slot)
			my_slot = -1
	for e in d["ev"]:
		match e[0]:
			"msg":
				Game.message_bytes(e[1], e[2], e[3])
			"say":
				s.say(e[1])
			"note":
				if Game.combat.on_note.is_valid():
					Game.combat.on_note.call(e[1])
			"speech":
				if Game.combat.on_speech.is_valid():
					Game.combat.on_speech.call(e[1])
			"judder":
				Game.combat.judder = Combat.JUDDER_FRAMES
			"jettison":
				if Game.combat.on_jettison.is_valid():
					Game.combat.on_jettison.call(e[1])
			"fired":
				Game.combat.fired_at = Game.combat.player.lock
			"smoke":
				if Game.combat.new_smoke.size() < Combat.PUFFS:
					Game.combat.new_smoke.append([e[1], e[2]])
			"set":
				if my_slot >= 0:
					Game.combat.players[my_slot].set(e[1], e[2])


## Something to show or play: `mine_too` false when it was for the guest alone.
## True when this machine should show it itself.
static func event(kind: String, args: Array) -> bool:
	if not hosting():
		return true
	if _for_guest > 0:
		_events.append([kind] + args)
		return false
	if _in_pass and kind in ["msg", "say"]:
		_events.append([kind] + args)
	return true


## For the guest's record only (Combat.is_driven).
static func to_guest(kind: String, args := []) -> void:
	if hosting():
		_events.append([kind] + args)


# --- Driving -----------------------------------------------------------------------

## We are in slot k's vehicle from now on.
static func take(k: int) -> void:
	my_slot = k
	if guest():
		_starved = true
		_send({"t": "take", "k": k}, 1)


static func release() -> void:
	if guest() and my_slot >= 0:
		_send({"t": "me", "v": NetState.vehicle(my_slot), "fire": false, "decoy": false, "locked": false}, 1)
		_send({"t": "leave"}, 1)
	my_slot = -1


## The guest's vehicle was wrecked here: the host plays its wreck out too.
## (`riding`: on a lift, which takes it down; we stay with it.)
static func lost(kind: String, riding := false) -> void:
	if guest() and my_slot >= 0:
		_send({"t": "lost", "kind": kind}, 1)
		if not riding:
			my_slot = -1


static func know(st: WorldMap.Structure) -> void:
	if guest():
		_known.append(st.index)


static func toggle_pause() -> void:
	paused = not paused
	_send({"t": "pause", "on": paused}, _partner_id)


# --- What a player does to the shared game --------------------------------------------

## The sections (NetState) an action changes.
const TOUCHES := {
	"link_mine": ["mi", "fa"], "unlink_mine": ["mi", "fa"], "set_order": ["fa"], "order_step": ["fa"],
	"recycle": ["i", "mi"], "scientists": ["i", "s"], "take_pack": ["i"], "put_pack": ["i"],
	"place_vehicle": ["v", "i"], "place_weapon": ["v", "i"], "remove_weapon": ["v", "i"], "remove_vehicle": ["v", "i"],
	"launch": ["v", "lf", "f", "s"], "route": ["v"], "teleport": ["pod"], "pod_gone": ["pod"], "refuel": ["fp"],
	"take_dump": ["s"], "retrieve": ["v", "lf"], "recycle_slot": ["v", "i", "mi"], "log": [], "mini": [],
}
const HELD := ["i", "fa", "mi", "v", "lf", "pod", "fp"]
static var _was_ahead := false
static var busy := false  # a route point is being dragged on the hub: it stays under the mouse


## Does it here, and on the host's game when we are the guest.
static func act(name: String, args: Array) -> Variant:
	_acting = true
	var r = _do(name, args, false)
	_acting = false
	if guest() and not (r is int and r < 0) and not (r is bool and not r):
		if not TOUCHES[name].is_empty():
			_act_n += 1
		_send({"t": "do", "n": _act_n, "name": name, "args": args}, 1)
	return r


static func _index(v, n: int) -> bool:
	return v is int and v >= 0 and v < n


## The action itself. `remote`: it came from the guest, so nothing about its
## arguments is taken for granted, and it may no longer apply.
static func _do(name: String, a: Array, remote: bool) -> Variant:
	var s := Game.strategy
	var kinds: String = ARGS.get(name, "?")
	if a.size() != kinds.length():
		return false
	var limit := {"m": s.mines.size(), "f": s.factories.size(), "i": s.items.size(), "k": Strategy.SLOTS,
		"q": 3, "p": s.pods.size(), "t": Game.map.structures.size(), "u": Game.combat.units.size(), "h": 16}
	for n in a.size():
		var c := kinds[n]
		if limit.has(c) and not _index(a[n], limit[c]):
			return false
		if c == "n" and not (a[n] is int):
			return false
		if c == "v" and not (a[n] is Vector2i):
			return false
		if c == "r" and not (a[n] is Array):
			return false
	match name:
		"link_mine":
			return s.link_mine(s.mines[a[0]], s.factories[a[1]])
		"unlink_mine":
			s.unlink_mine(s.mines[a[0]])
		"set_order":
			s.set_order(s.factories[a[0]], a[1], a[2], clampi(a[3], 0, 99))
		"order_step":
			var q: Array = s.factories[a[0]].queue[a[1]]
			if a[2] > 0 and q[0] >= 0 and q[1] < 99:
				q[1] += 1
			elif a[2] < 0 and q[1] > 0:
				q[1] -= 1
		"recycle":
			return s.recycle(a[0])
		"scientists":
			s.assign_scientists(a[0], signi(a[1]))
		"take_pack":
			return s.take_pack(a[0])
		"put_pack":
			s.items[a[0]].stock += clampi(a[1], 0, 9999)
		"place_vehicle":
			if a[1] >= Strategy.VEHICLE_ITEMS:
				return false
			if s.slots[a[0]].design >= 0:
				if remote:
					s.items[a[1]].stock += 1  # the partner has filled it: back to the stores
				return false
			s.place_vehicle(s.slots[a[0]], a[1])
		"place_weapon":
			var at: int = -1 if s.slots[a[0]].deployed or s.items[a[1]].developed < 0 else s.place_weapon(s.slots[a[0]], a[1], clampi(a[2], 0, 9999), a[3])
			if at < 0 and remote:
				s.items[a[1]].stock += clampi(a[2], 0, 9999)
			return at
		"remove_weapon":
			var v := s.slots[a[0]]
			if v.design < 0 or v.deployed or a[1] >= v.load.size():
				return false
			s.remove_weapon(v, a[1])
		"remove_vehicle":
			s.remove_vehicle(s.slots[a[0]])
		"launch":
			return s.slots[a[0]].design >= 0 and s.launch(s.slots[a[0]], a[1])
		"route":
			var r: Array = a[1]
			if r.is_empty() or r.size() > Strategy.ROUTE_POINTS :
				return false
			for p in r:
				if not p is Array or p.size() != 4 or not p.all(func(x): return x is int):
					return false
			s.slots[a[0]].route = r.duplicate(true)
		"teleport":
			s.pods[a[0]].count = 0x19
			s.pods[a[1]].count = 0x1E
		"pod_gone":
			s.pods[a[0]].state = -1
		"refuel":
			if remote and a[0] != partner_slot:
				return -1
			var f: Fuel = s.slots[a[0]].fuel
			var took := s.refuel(f, a[1], a[2], a[3]) if f != null else -1
			return took if took > 0 else -1
		"take_dump":
			var st := Game.map.structures[a[1]]
			if st.dead or (remote and a[0] != partner_slot) or s.slots[a[0]].fuel == null:
				return false
			s.take_dump(st, s.slots[a[0]].fuel)
		"retrieve":
			if s.slots[a[0]].design < 0 or not s.slots[a[0]].deployed or (remote and a[0] != partner_slot):
				return -1
			return s.retrieve_on_lift(a[0], a[1], a[2], a[3])
		"recycle_slot":
			if a[0] == (my_slot if remote else partner_slot) and linked():
				return false
			return s.recycle_slot(a[0])
		"log":
			if remote and not (a[0] in [Strategy.LOG_TARGET, Strategy.LOG_LOST, Strategy.LOG_DISENGAGED]):
				return false
			if remote:
				s.log_event(a[0], a[1])
		"mini":
			if remote and partner_slot >= 0:
				Game.combat.mini_for(partner_slot, a[0], Game.combat.units[a[1]])
		_:
			return false
	return true


## The arguments of each, a letter apiece: m mine, f factory, i item, k slot,
## q one of three, p pod, t structure, u unit, h hardpoint, n a number, v a
## place on the screen, r a route.
const ARGS := {
	"link_mine": "mf", "unlink_mine": "m", "set_order": "fqin", "order_step": "fqn", "recycle": "i", "scientists": "in",
	"take_pack": "i", "put_pack": "in", "place_vehicle": "ki", "place_weapon": "kinv", "remove_weapon": "kh",
	"remove_vehicle": "k", "launch": "kq", "route": "kr", "teleport": "pp", "pod_gone": "p", "refuel": "knnn",
	"take_dump": "kt", "retrieve": "knnn", "recycle_slot": "k", "log": "nk", "mini": "hu",
}


## The log is the host's; a guest's own entries (its autopilot's) are asked for.
## True when the event is to be logged here.
static func log_here(template: int, slot: int) -> bool:
	if not guest():
		return true
	if not _acting and slot >= 0 and slot == my_slot and template in [Strategy.LOG_TARGET, Strategy.LOG_LOST, Strategy.LOG_DISENGAGED]:
		act("log", [template, slot])
	return false


# --- The autoload: packets, the notice --------------------------------------------------

var _label := Label.new()
var _left := 0.0


func _ready() -> void:
	_node = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100  # the packets before the scenes' frames
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 3)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(0, 24)
	_label.size = Vector2(320, 12)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	layer.add_child(_label)
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG) == OK:
		last_address = str(cfg.get_value("net", "address", ""))


func show_notice(text: String) -> void:
	_label.text = text
	_left = 4.0


func _process(delta: float) -> void:
	pump(delta)
	_left -= delta
	if paused and linked():
		_label.text = "GAME PAUSED"
	_label.visible = _left > 0.0 or (paused and linked())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _node == self:
			leave()


static func keep_address() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("net", "address", last_address)
	cfg.save(CONFIG)
