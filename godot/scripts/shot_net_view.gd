extends SceneTree
## Two players: two copies of the game on this machine, what they look like
## (the menu, the partner in the 3D view and on the map; pictures in user://net_view).
## Start both, the host first (they wait for each other at each step, by files
## in the user folder):
##   xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_net_view.gd -- host &
##   xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_net_view.gd -- guest
## A number after it holds every packet back that many milliseconds.

const DIR := "user://net_view"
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


func snap(name: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [DIR, me, name])


func _run() -> void:
	await process_frame
	root.size = Vector2i(960, 600)
	Game.ensure()
	change_scene_to_file("res://strategy.tscn")
	await until(func(): return scene() == "strategy")
	var sc = current_scene
	var s := Game.strategy
	if me == "host":
		sc._two_players()
		await snap("menu")
		click_text(sc.net_panel, "HOST - HOME")
		await snap("hosting")
		Net.public_address = "?"
		await snap("internet")
		Net.public_address = ""
		sc.net_panel.close()
		for e in [[0, 1, 0], [1, 0, 1]]:
			s.items[e[1]].developed = maxi(s.items[e[1]].developed, 0)
			s.place_vehicle(s.slots[e[0]], e[1])
			s.launch(s.slots[e[0]], e[2])
		s.ride_up_all()
		s.slot_sim(s.slots[0], Game.shapes)
		s.slot_sim(s.slots[1], Game.shapes)
		var a = s.slots[0].sim
		var b = s.slots[1].sim
		b.x = a.x + 9000
		b.z = a.z + 22000
		s.slot_keep(1)
		await meet("hosted")
		await until(Net.hosting)
		await meet("in")
		await enter(1)
		await meet("both")
		await meet("snapped")
	else:
		await meet("hosted")
		sc._two_players()
		click_text(sc.net_panel, "JOIN A GAME")
		await until(func(): return not Net.found.is_empty(), 4.0)
		sc.net_panel.address = "192.168.1.20"
		sc.net_panel.pointer = Vector2(228, 138)
		await snap("join")
		sc.net_panel._join("127.0.0.1")
		await until(Net.guest)
		await until(func(): return scene() == "strategy" and current_scene.ops_page == 0)
		s = Game.strategy
		await meet("in")
		current_scene.mode = 0
		await wait(1.0)
		await snap("ops")
		await enter(0)
		current_scene.vehicle.heading = 0
		await meet("both")
		await until(func(): return Net.partner_slot == 1)
		await wait(1.0)
		await until(func(): return Cockpit.blip_phase() == 0)
		await until(func(): return Cockpit.blip_phase() == 1)
		await snap("cockpit")
		await until(func(): return Cockpit.blip_phase() == 0)
		await snap("cockpit_small")
		current_scene.views.select(Views.EXTERNAL_1)
		await wait(0.5)
		await until(func(): return Cockpit.blip_phase() == 0)
		await until(func(): return Cockpit.blip_phase() == 1)
		await snap("external")
		key(KEY_P)
		await wait(0.4)
		await snap("paused")
		key(KEY_P)
		await wait(0.3)
		current_scene._to_screens(Game.SCREEN_TACT)
		await until(func(): return scene() == "strategy")
		await wait(0.5)
		await snap("tact")
		current_scene.hg_slot = 0
		current_scene._hangar_open()
		await wait(0.3)
		await snap("hangar")
		await meet("snapped")
	quit()
