extends SceneTree
## Test: the day / night palettes in the 3D view (world, cockpit panel), the
## night sight's greens and the satellite view's palette.

func _key(target: Object, k: int) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/daylight_%s.png" % name)


func _hex(c: Color) -> String:
	return "%x%x%x" % [c.r8 / 17, c.g8 / 17, c.b8 / 17]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	a.load[0] = [14, 1, 0]  # night sight
	s.launch(a, 0)
	s.ride_up_all()  # off the lift
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	for t in [[12, 0, "day"], [20, 50, "dusk"], [23, 0, "night"], [6, 40, "dawn"]]:
		s.hour = t[0]
		s.minute = t[1]
		s._set_daylight()
		var t0 := Time.get_ticks_msec()
		w._drive(0.1)
		var ms := Time.get_ticks_msec() - t0
		var wp: PackedColorArray = w._world_pal()
		var pp: PackedColorArray = w._panel_pal()
		print("%02d:%02d step %d: sky %s ground %s, panel 1 %s, panel 12 %s (the switch took %d ms)" % [t[0], t[1],
			s.daylight, _hex(wp[9]), _hex(wp[8]), _hex(pp[1]), _hex(pp[12]), ms])
		await _shot(t[2])
	s.hour = 23
	s._set_daylight()
	w._drive(0.1)
	_key(w, KEY_V)
	_key(w, KEY_Q)
	_key(w, KEY_E)
	w._drive(0.1)
	var lines := [w.night_line]
	for i in 2:
		w._drive(0.1)
		lines.append(w.night_line)
	print("night sight on: %s, the greens' line %s (4 a blank, 20 a game frame)" % [w._night_sight(), lines])
	await _shot("night_sight_wipe")
	for i in 12:
		w._drive(0.1)
	print("night sight: line %d, sky %s (the world's colours stay; the window is remapped)" % [w.night_line, _hex(w._world_pal()[9])])
	await _shot("night_sight")
	_key(w, KEY_5)
	w._drive(0.1)
	print("external view with it on: sky %s" % _hex(w._world_pal()[9]))
	_key(w, KEY_3)
	w._drive(0.1)
	print("satellite view: ground %s" % _hex(w._world_pal()[8]))
	await _shot("satellite")
	# The clock itself moves the step: 19:50 -> 20:10.
	_key(w, KEY_1)
	_key(w, KEY_E)
	s.hour = 19
	s.minute = 50
	s._set_daylight()
	var steps := [s.daylight]
	for i in 40:
		s.vblank(75)
		w._drive(0.1)
		if steps[-1] != s.daylight:
			steps.append(s.daylight)
	print("19:50 on for 40 game minutes: steps %s, world key %s" % [str(steps), str(w._pal_key)])
	quit()
