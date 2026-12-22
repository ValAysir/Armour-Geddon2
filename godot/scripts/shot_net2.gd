extends SceneTree
## Two players, the rest of it: a guest that launches, flies, comes back on a
## lift, teleports, refuels, loses a vehicle on a lift; strangers and nonsense.
## Start both, the host first (they wait for each other at each step, by files
## in the user folder):
##   godot --headless -s scripts/shot_net2.gd -- host &
##   godot --headless -s scripts/shot_net2.gd -- guest
## A number after it holds every packet back that many milliseconds.

const DIR := "user://net_test2"
var me := ""
var them := ""
var fails := 0


func _check(what: String, ok: bool) -> void:
	if not ok:
		fails += 1
	print("%-5s %s  %s" % [me, "ok  " if ok else "FAIL", what])


func _init() -> void:
	me = OS.get_cmdline_user_args()[0]
	if OS.get_cmdline_user_args().size() > 1:  # milliseconds each way
		Net.test_lag = OS.get_cmdline_user_args()[1].to_int()
	them = "guest" if me == "host" else "host"
	DirAccess.make_dir_recursive_absolute(DIR)
	if me == "host":
		for f in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR + "/" + f)
	_run.call_deferred()


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Until `what` holds, at most `seconds`.
func until(what: Callable, seconds := 15.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await process_frame
	return false


func put(name: String, v) -> void:
	var f := FileAccess.open("%s/%s.tmp" % [DIR, name], FileAccess.WRITE)
	f.store_var(v)
	f.close()
	DirAccess.rename_absolute("%s/%s.tmp" % [DIR, name], "%s/%s" % [DIR, name])


func got(name: String) -> Variant:
	if not await until(func(): return FileAccess.file_exists(DIR + "/" + name), 60.0):
		print(me, " gave up waiting for ", name)
		quit(1)
		return null
	return FileAccess.open(DIR + "/" + name, FileAccess.READ).get_var()


## Both arrive here before either goes on; each gets what the other brought.
func meet(step: String, v = true) -> Variant:
	put("%s_%s" % [step, me], v)
	return await got("%s_%s" % [step, them])


func scene() -> String:
	return current_scene.scene_file_path.get_file().get_basename() if current_scene != null else ""


func enter(k: int) -> void:
	Game.launch_slot = k
	change_scene_to_file("res://world_viewer.tscn")
	await until(func(): return scene() == "world_viewer" and current_scene.slot == k)


func key(k: int, down := true, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)


func differences(a: Dictionary, b: Dictionary) -> String:
	var d := NetState.diff(a, b)
	var out := ""
	for sec in d:
		out += " %s" % sec if d[sec] == null else " %s%s" % [sec, d[sec].keys()]
	return out.substr(0, 700)


func click_text(p: NetPanel, text: String) -> void:
	p._lay_out()
	for b in p.buttons:
		if b[1].begins_with(text):
			p.click(b[0].get_center())
			return
	_check("a button " + text, false)


func _run() -> void:
	await process_frame
	Game.ensure()
	change_scene_to_file("res://strategy.tscn")
	await until(func(): return scene() == "strategy")
	var s: Strategy
	if me == "host":
		Net.host(false)
		Game.started = true
		s = Game.strategy
		for i in 9:
			s.items[i].stock = 5
			s.items[i].developed = maxi(s.items[i].developed, 0)
		s.items[9].stock = 50
		s.items[9].developed = maxi(s.items[9].developed, 0)
		await meet("hosted")
		# Strangers first: another version, nonsense, silence.
		await meet("strangers")
		_check("nobody got in", Net.state == Net.WAITING)
		_check("then the guest", await until(Net.hosting))
	else:
		await meet("hosted")
		for what in [{"t": "hi", "v": 999, "exe": Net._exe_mark(), "name": "X"}, {"t": "hi", "v": Net.PROTOCOL, "exe": "x"}, {"t": "me"},
				{"t": 7}, {"x": []}]:
			var p := ENetMultiplayerPeer.new()
			p.create_client("127.0.0.1", Net.PORT)
			p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
			await until(func():
				p.poll()
				return p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, 3.0)
			p.set_target_peer(1)
			p.put_packet(var_to_bytes(what))
			p.put_packet(PackedByteArray([1, 2, 3]))
			var junk := PackedByteArray()
			for i in 3000:
				junk.append(randi() & 0xFF)
			junk[0] = TYPE_DICTIONARY
			p.put_packet(junk)
			var said := {"why": ""}
			await until(func():
				p.poll()
				while p.get_available_packet_count() > 0:
					said["why"] = bytes_to_var(p.get_packet()).get("why", "")
				return said["why"] != "", 1.0)
			if what.has("v"):
				_check("refused: %s" % said["why"], "DIFFERENT" in said["why"])
			p.close()
		await meet("strangers")
		Net.join("127.0.0.1")
		_check("joined", await until(Net.guest))
		await until(func(): return scene() == "strategy" and current_scene.ops_page == 0)
	s = Game.strategy
	if me == "guest":
		var p := ENetMultiplayerPeer.new()  # a third
		p.create_client("127.0.0.1", Net.PORT)
		p.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
		await until(func():
			p.poll()
			return p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, 3.0)
		p.set_target_peer(1)
		p.put_packet(var_to_bytes({"t": "hi", "v": Net.PROTOCOL, "exe": Net._exe_mark(), "name": "THIRD"}))
		var third := {"why": ""}
		await until(func():
			p.poll()
			while p.get_available_packet_count() > 0:
				third["why"] = bytes_to_var(p.get_packet()).get("why", "")
			return third["why"] != "", 2.0)
		_check("a third is refused: " + third["why"], "TWO PLAYERS" in third["why"])
		p.close()
		# The guest's hands on wrong things: nothing breaks.
		for a in [["set_order", [99, 0, 0, 1]], ["set_order", ["a", 0, 0, 1]], ["launch", [0, 0]], ["nothing", []], ["place_weapon", [0, 9, 5, 3]],
				["route", [0, [[1, 2, 3]]]], ["mini", [7, 3]], ["take_dump", [2, 5]]]:
			Net._send({"t": "do", "n": 0, "name": a[0], "args": a[1]}, 1)
		for d in [{"t": "take", "k": 77}, {"t": "take", "k": "x"}, {"t": "lost", "kind": 4}, {"t": "know", "list": [-1, "a", 99999999]}, {"t": "me", "v": 5}]:
			Net._send(d, 1)
		await wait(0.5 + Net.test_lag / 300.0)
		_check("still linked after that", Net.guest())
	await meet("nonsense")
	# --- the hangar: a vehicle fitted out and sent up by clicks -----------------------------
	if me == "guest":
		var sc = current_scene
		var stock: int = s.items[1].stock
		sc.hg_slot = 0
		sc._hangar_open()
		while sc._hangar_item() != 1 and sc.hg_list < 12:
			sc.hg_list += 1
		sc.focus_on(sc.HG_STORES)
		sc._hangar_a()
		_check("a tank in the box", s.slots[0].design == 1)
		while sc._hangar_item() != 9 and sc.hg_list < 30:
			sc.hg_list += 1
		sc.focus_on(sc.HG_STORES)
		sc._hangar_a()
		await wait(0.5 + Net.test_lag / 300.0)
		_check("still there with a weapon", s.slots[0].design == 1 and s.items[1].stock == stock - 1
			and s.slots[0].load.any(func(e): return e[1] > 0))
		await meet("fitted", s.slots[0].load)
		sc._lift(0)
		_check("up the lift", await until(func(): return scene() == "world_viewer" and current_scene.slot == 0, 3.0))
		_check("riding", current_scene._riding())
		_check("at the top", await until(func(): return not current_scene._riding(), 12.0))
		await wait(0.5)
		_check("on the ground here (%d, %d)" % [s.slots[0].sim.altitude, s.slots[0].sim._base_altitude], s.slots[0].sim.altitude == s.slots[0].sim._base_altitude)
		await meet("up", [s.slots[0].sim.x, s.slots[0].sim.z, s.slots[0].sim.altitude])
	else:
		var l = await meet("fitted")
		_check("the same vehicle and load here", s.slots[0].design == 1 and s.slots[0].load == l)
		var at = await meet("up")
		await wait(0.3)
		_check("on the ground at the same place here", s.slots[0].lift == 0 and at == [s.slots[0].sim.x, s.slots[0].sim.z, s.slots[0].sim.altitude])
	# --- a fuel pod --------------------------------------------------------------------------
	if me == "host":
		var v = s.slots[0].sim
		s.drop_fuel_pod(v.x + 1000, -5000, v.z, 100000)
		await meet("pod")
		await meet("pod2")
		_check("the pod gave some", s.fuel_pods[0].fuel < 100000)
	else:
		await meet("pod")
		await wait(3.0)
		var f: Fuel = current_scene.fuel
		f.fuel = f.capacity / 2
		await wait(0.5 + Net.test_lag / 200.0)
		var was := f.fuel
		current_scene._refuel = true
		await wait(0.6 + Net.test_lag / 300.0)
		_check("fuel taken (%d)" % (f.fuel - was), f.fuel > was)
		await meet("pod2")
	# --- back down the lift ---------------------------------------------------------------------
	if me == "guest":
		_check("onto the lift again", current_scene._lift_key())
		_check("down in the base: OPS", await until(func(): return scene() == "strategy", 15.0))
		_check("the vehicle is in its slot", s.slots[0].design == 1 and not s.slots[0].deployed)
		await meet("down")
	else:
		await meet("down")
		_check("the vehicle is back here", s.slots[0].design == 1 and not s.slots[0].deployed and Net.partner_slot == -1)
	# --- flying ------------------------------------------------------------------------------------
	if me == "guest":
		s.slots[1].load = []
		Net.act("take_pack", [6])
		Net.act("place_vehicle", [1, 6])
		_check("the fighter goes up", Net.act("launch", [1, 1]))
		await enter(1)
		await until(func(): return not current_scene._riding(), 12.0)
		var pl = current_scene.plane
		pl.x = 3000000  # open ground, as shot_fly.gd
		pl.z = 1000000
		key(KEY_BACKSLASH)
		await wait(0.2)
		pl.throttle = 0x400
		await until(func(): return pl.forward_speed > 1100 or scene() != "world_viewer", 20.0)
		key(KEY_S)
		await until(func(): return not pl.on_ground or scene() != "world_viewer", 10.0)
		await wait(0.3)
		key(KEY_S, false)
		await until(func(): return pl.y < -9000 or scene() != "world_viewer", 20.0)
		_check("in the air (%d up, %d fast)" % [-pl.y, pl.forward_speed], pl.y < -5000)
		await meet("air")
		await wait(1.0)
		await meet("air2", [pl.x, pl.y, pl.z])
		# Left in the air: it goes on by itself at the host's.
		current_scene._next_target(false)
		current_scene._to_screens(Game.SCREEN_TACT)
		await until(func(): return scene() == "strategy")
		await meet("left")
		await wait(3.0)
		await meet("left2")
		_check("back into it", s.slots[1].design == 6)
		await enter(1)
		_check("still flying", current_scene.plane.y < -1000)
	else:
		await meet("air")
		# How evenly the guest's fighter moves here.
		var last: Vector3 = Vector3(s.slots[1].sim.x, s.slots[1].sim.y, s.slots[1].sim.z)
		var still := 0
		for i in 10:
			await wait(0.1)
			var now := Vector3(s.slots[1].sim.x, s.slots[1].sim.y, s.slots[1].sim.z)
			if now == last:
				still += 1
			last = now
		_check("it moves here all the time (%d of 10 stood still)" % still, still <= 2)
		await meet("air2")
		await meet("left")
		var at0 := Vector2(s.slots[1].sim.x, s.slots[1].sim.z)
		await meet("left2")
		_check("it flew on without its pilot", at0.distance_to(Vector2(s.slots[1].sim.x, s.slots[1].sim.z)) > 5000)
	# --- destroyed on a lift; and the guest gone while on one ------------------------------------------
	if me == "guest":
		current_scene._to_screens(Game.SCREEN_OPS)
		await until(func(): return scene() == "strategy")
		_check("the tank up again", Net.act("launch", [0, 0]))
		await enter(0)
		await wait(1.5)
		_check("riding once more", current_scene._riding())
		current_scene._self_destruct()
		_check("lost on the lift: OPS", await until(func(): return scene() == "strategy", 20.0))
		await wait(0.5)
		_check("the slot is empty", s.slots[0].design < 0)
		await meet("lift")
		Net.act("take_pack", [0])
		Net.act("place_vehicle", [0, 0])
		_check("another goes up", Net.act("launch", [0, 0]))
		await enter(0)
		await meet("lift2")
		await wait(1.5)
		Net.leave()
		await wait(1.0)
		_check("the guest plays on alone", Net.state == Net.OFF and scene() == "world_viewer" and current_scene.slot == 0)
		var t0: int = s._blank + s.minute * 1000
		await wait(1.0)
		_check("and its world runs", s._blank + s.minute * 1000 != t0)
		_check("to the top", await until(func(): return not current_scene._riding(), 12.0))
	else:
		await meet("lift")
		_check("the slot is empty here", s.slots[0].design < 0)
		await meet("lift2")
		_check("the host is alone", await until(func(): return Net.state == Net.WAITING, 15.0))
		_check("the lift brings the vehicle up", await until(func(): return s.slots[0].lift == 0, 12.0))
		_check("and it is free", s.slots[0].deployed and Net.partner_slot == -1)
	await meet("bye")
	print("%s  %d failed" % [me, fails])
	quit()
