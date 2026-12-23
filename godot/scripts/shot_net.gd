extends SceneTree
## Two players: two copies of the game on this machine, through the real scenes.
## Start both, the host first (they wait for each other at each step, by files
## in the user folder):
##   godot --headless -s scripts/shot_net.gd -- host &
##   godot --headless -s scripts/shot_net.gd -- guest
## A number after it holds every packet back that many milliseconds.

const DIR := "user://net_test"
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
	# --- joining, by the menu -----------------------------------------------------
	var sc = current_scene
	var s: Strategy
	if me == "host":
		sc.mouse = Vector2i(sc._rects(sc.OPS_PLAYERS)[1].get_center())
		sc._ops_click()
		_check("2 PLAYERS opens the menu", sc.net_panel.visible)
		click_text(sc.net_panel, "HOST - HOME")
		_check("hosting starts the game " + sc.net_panel.message, Net.state == Net.WAITING and Game.started)
		s = Game.strategy
		for e in [[0, 1, 0], [1, 6, 1], [2, 0, 2], [3, 7, 1]]:
			s.items[e[1]].stock = 3
			s.items[e[1]].developed = maxi(s.items[e[1]].developed, 0)
			s.place_vehicle(s.slots[e[0]], e[1])
			for h in s.hardpoints(e[1]).size():
				s.items[9].stock = 9
				s.items[9].developed = maxi(s.items[9].developed, 0)
				s.place_weapon(s.slots[e[0]], 9, 9, s.hardpoint_rect(e[1], h).position)
			s.launch(s.slots[e[0]], e[2])
		s.ride_up_all()
		await meet("hosted")
		_check("the guest is in", await until(Net.hosting))
	else:
		await meet("hosted")
		sc._two_players()
		click_text(sc.net_panel, "JOIN A GAME")
		_check("the game is found by itself", await until(func(): return not Net.found.is_empty(), 5.0))
		sc.net_panel.address = "127.0.0.1"
		click_text(sc.net_panel, "JOIN")
		_check("joined " + sc.net_panel.message, await until(Net.guest))
		await until(func(): return scene() == "strategy" and current_scene != null and current_scene.ops_page == 0)
	s = Game.strategy
	# --- the same game ----------------------------------------------------------------
	await wait(3.0)
	Net.paused = true  # each stops where it is
	await wait(0.5)
	if me == "host":
		Net._passes = Net.SCREEN_PASSES - 1  # one pass in five is sent from the screens: send this one
		Net.after_pass()
		await meet("same", NetState.capture())
	else:
		var theirs = await meet("same")
		await wait(0.5)
		while not Net._queue.is_empty():
			Net._take(Net._queue.pop_front())
		var t := differences(theirs, NetState.capture())
		_check("both have the same game" + t, t == "")
	await meet("same2")
	Net.paused = false
	# --- the guest at the screens -------------------------------------------------------
	if me == "guest":
		sc = current_scene
		s.items[2].developed = maxi(s.items[2].developed, 0)
		Net.act("set_order", [0, 0, 2, 1])
		for i in 4:
			Net.act("order_step", [0, 0, 1])
		var ours: Strategy.Mine = null
		for m in s.mines:
			if m.site.cls == 5:
				ours = m
		var f: Strategy.Factory = s.factories.filter(func(x): return x.site.cls == 4)[0]
		Net.act("link_mine", [ours.index, f.index])
		Net.act("route", [2, [[0x1A, 0xB7, 0, 0], [80, 90, 0, 0]]])
		Net.act("scientists", [s.items.filter(func(x): return x.researching >= 0)[0].index, 1])
		_check("it shows here at once", s.factories[0].queue[0] == [2, 5])
		await wait(0.6)
		_check("and stays %s %d" % [s.factories[0].queue, ours.factory], s.factories[0].queue[0] == [2, 5] and ours.factory == f.index)
		await meet("screens", [ours.index, f.index, s.scientists])
	else:
		var v = await meet("screens")
		_check("the guest's order, link, route and scientist are here %s %d %d %d" % [s.factories[0].queue, s.mines[v[0]].factory, s.slots[2].route.size(), s.scientists], s.factories[0].queue[0] == [2, 5]
			and s.mines[v[0]].factory == v[1] and s.slots[2].route.size() == 2 and s.scientists == v[2])
	# --- driving ----------------------------------------------------------------------
	if me == "guest":
		await enter(0)
		var wv = current_scene
		await meet("driving")
		if not wv.vehicle.engine:
			key(KEY_BACKSLASH)
		wv.vehicle.throttle = 0x300
		await wait(4.0)
		var at := Vector2i(wv.vehicle.x, wv.vehicle.z)
		_check("the guest's tank moves (%d)" % wv.vehicle.speed, wv.vehicle.speed > 100)
		var prev: float = wv.vehicle_node.position.length()
		wv.combat.player.sel = 0
		wv._mouse_fire = true
		_check("its shots come back to it", await until(func(): return wv.combat.shots.slice(10, 20).any(func(x): return x.state >= 0), 2.0))
		await wait(1.0)
		wv._mouse_fire = false
		await meet("drove", [wv.vehicle.x, wv.vehicle.z, wv.combat.player.slots.map(func(x): return x[2])])
	else:
		await meet("driving")
		_check("the host knows who drives", await until(func(): return Net.partner_slot == 0))
		var seen := {}
		var low := false
		var t0 := Time.get_ticks_msec()
		var x0: int = s.slots[0].sim.x + s.slots[0].sim.z
		while not FileAccess.file_exists(DIR + "/drove_guest"):
			for i in 20:
				if Game.combat.shots[i].state >= 0:
					seen[i] = true
			await process_frame
		var g = await meet("drove", true)
		var v = s.slots[0].sim
		await wait(0.3)
		_check("the host has the tank where it is (off by %d)" % maxi(absi(v.x - g[0]), absi(v.z - g[1])),
			maxi(absi(v.x - g[0]), absi(v.z - g[1])) < 6000 and v.x + v.z != x0)
		_check("the guest's shots are 10-19 %s" % [seen.keys()], not seen.is_empty() and seen.keys().all(func(i): return i >= 10))
		# The host cannot take it.
		current_scene._enter(0)
		await wait(0.3)
		_check("the host is refused the guest's tank", scene() == "strategy")
	await meet("refused")
	# --- the host drives too: they see each other ----------------------------------------
	if me == "host":
		await enter(2)
		var wv = current_scene
		await meet("both")
		key(KEY_BACKSLASH)
		wv.vehicle.throttle = 0x200
		await wait(2.0)
		_check("the guest's vehicle is drawn", wv.slot_nodes[0].visible)
		wv._compass_frame()
		_check("and on the compass", wv.compass.markers.any(func(m): return m[2] == Compass.Kind.PARTNER))
		wv.vehicle.x = s.slots[0].sim.x + 9000  # beside it, within the radar's range
		wv.vehicle.z = s.slots[0].sim.z + 22000
		await wait(0.5)
		_check("and its mark on the external view's", wv._radar_contacts()["contacts"].any(func(d): return d[0] == RadarScope.Kind.PARTNER))
		_check("and has its blip on the radar", wv.cockpit.dots.any(func(d): return d[2] == Cockpit.DOT_PARTNER and d.size() == 4))
		await meet("both2", [wv.vehicle.x, wv.vehicle.z])
	else:
		await meet("both")
		var wv = current_scene
		await until(func(): return Net.partner_slot == 2)
		# How evenly the host's vehicle moves here, display frame by display frame.
		await wait(1.0)
		var h = await meet("both2")
		await wait(0.3)
		var v = s.slots[2].sim
		_check("the guest has the host's vehicle where it is (off by %d)" % maxi(absi(v.x - h[0]), absi(v.z - h[1])),
			maxi(absi(v.x - h[0]), absi(v.z - h[1])) < 6000)
		_check("and draws it", wv.slot_nodes[2].visible)
		key(KEY_F3)
		await wait(0.2)
		_check("the guest is refused the host's vehicle", wv.slot == 0)
	await meet("both3")
	# --- pause ------------------------------------------------------------------------
	if me == "guest":
		key(KEY_P)
		await wait(0.5)
		_check("paused", Net.paused)
		await meet("pause")
		await meet("pause2")
	else:
		await meet("pause")
		await wait(0.3)
		var blank := [s._blank, Game.combat._trigger_next]
		await wait(0.6)
		_check("the guest's pause stops the host", Net.paused and blank == [s._blank, Game.combat._trigger_next])
		key(KEY_P)
		await wait(0.3)
		_check("and the host ends it", not Net.paused)
		await meet("pause2")
	# --- the guest's vehicle is lost ------------------------------------------------------
	if me == "guest":
		current_scene._self_destruct()
		await meet("lost")
		_check("the guest is back at OPS", await until(func(): return scene() == "strategy", 20.0))
		await wait(1.0)
		_check("its slot is empty", s.slots[0].design < 0)
		await meet("lost2")
	else:
		await meet("lost")
		_check("the host sees the wreck", await until(func(): return s.slots[0].wreck != null, 3.0))
		_check("and then nothing", await until(func(): return s.slots[0].design < 0, 20.0))
		_check("nobody drives it", Net.partner_slot == -1)
		await meet("lost2")
	# --- destroyed by the host's world ------------------------------------------------------
	if me == "guest":
		await enter(1)
		await meet("shot")
		_check("shot down: back at OPS", await until(func(): return scene() == "strategy", 30.0))
		await meet("shot2")
	else:
		await meet("shot")
		await until(func(): return Net.partner_slot == 1)
		await wait(0.5)
		Game.combat.players[1].destroyed = true
		await meet("shot2")
		await wait(1.0)
		_check("the fighter's slot is empty here", s.slots[1].design < 0)
	# --- both at the same moment ------------------------------------------------------------
	if me == "host":
		current_scene._to_screens(Game.SCREEN_OPS)
		await until(func(): return scene() == "strategy")
	await meet("race")
	Game.launch_slot = 3
	change_scene_to_file("res://world_viewer.tscn")
	await wait(2.0)
	if me == "host":
		_check("both at once: the host has it", scene() == "world_viewer" and Net.my_slot == 3 and Net.partner_slot == -1)
	else:
		_check("both at once: the guest is at OPS", scene() == "strategy" and Net.my_slot == -1)
	await meet("race2")
	# --- the guest goes without a word while it drives -----------------------------------------
	if me == "guest":
		await enter(2)
		await meet("gone")
		await wait(0.5)
		# The cable pulled out: nothing said, the host has to notice.
		Net._peer = null
		await got("gone2_host")
		Net.state = Net.OFF
		Net._forget_partner()
		_check("joining again: " + Net.join("127.0.0.1"), await until(Net.guest))
		await until(func(): return scene() == "strategy")
		s = Game.strategy
		await meet("again")
	else:
		await meet("gone")
		_check("the host notices", await until(func(): return Net.state == Net.WAITING, 15.0))
		_check("the vehicle is free", Net.partner_slot == -1 and s.slots[2].design == 0)
		put("gone2_host", true)
		_check("the guest is back", await until(Net.hosting))
		await meet("again")
	# --- saving and loading -------------------------------------------------------------------
	if me == "host":
		current_scene.quick_save()
		await wait(1.0)
		s.scientists += 7
		current_scene.quick_load_now()
		await until(func(): return scene() == "world_viewer" and Game.strategy != s)
		s = Game.strategy
		await meet("load", s.scientists)
	else:
		await enter(2)
		current_scene.quick_save()
		_check("only the host saves", current_scene.port_note == "ONLY THE HOST CAN SAVE")
		var n = await meet("load")
		await wait(1.0)
		_check("the guest goes along with the load", Game.strategy != s and Game.strategy.scientists == n and scene() == "strategy")
		s = Game.strategy
	# --- the end --------------------------------------------------------------------------------
	await meet("end")
	if me == "host":
		s.outcome = 1
		_check("the host's end", await until(func(): return scene() == "game_over"))
	else:
		_check("the guest sees the end too", await until(func(): return scene() == "game_over"))
	await wait(1.0)
	if me == "host":
		current_scene._finish()
	else:
		await wait(1.0)
		_check("and goes on seeing it when the host moves on", scene() == "game_over" and Net.state == Net.OFF)
	await meet("bye")
	print("%s  %d failed" % [me, fails])
	quit()
