extends SceneTree
## Test: keys pressed through Godot's input (Input.parse_input_event, as from
## the keyboard), both the one-press keys and the held ones the game polls
## (Tab / Caps Lock gun, + / - throttle, W/S, comma / period rudder, Space fire).

func _press(k: int, down: bool, mods := "") -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.shift_pressed = mods.contains("s")
	e.ctrl_pressed = mods.contains("c")
	e.alt_pressed = mods.contains("a")
	Input.parse_input_event(e)


func _tap(k: int, mods := "") -> void:
	_press(k, true, mods)
	await process_frame
	_press(k, false, mods)
	await process_frame


func _hold(k: int, frames: int) -> void:
	_press(k, true)
	for i in frames:
		await physics_frame
		await process_frame
	_press(k, false)
	await process_frame


func _init() -> void:
	Game.ensure()
	print("main scene: %s" % ProjectSettings.get_setting("application/run/main_scene"))
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	a.load[0] = [15, 20, 0]
	a.load[2] = [21, 40, 0]
	s.launch(a, 0)
	s.ride_up_all()  # off the lift
	var p0: Array = a.route[0]
	a.route.append([p0[0] + 4, p0[1] - 3, 0, 0])
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	var p: Combat.Body = w.combat.player
	await _hold(KEY_W, 5)
	print("W held, engine off: throttle %d" % w.vehicle.throttle)
	await _tap(KEY_BACKSLASH)
	print("\\: engine %s" % w.vehicle.engine)
	var f0: int = w.clock.frame
	await _hold(KEY_W, 3)
	var n: int = w.clock.frame - f0
	var t1: int = w.vehicle.throttle
	print("W tapped for %d game frames: throttle %d (step %d a frame) %s" % [n, t1, w.GROUND_THROTTLE_STEP,
		"ok" if t1 % w.GROUND_THROTTLE_STEP == 0 and t1 > 0 and t1 <= n * w.GROUND_THROTTLE_STEP and t1 < 0x400 else "FAIL"])
	await _hold(KEY_W, 60)
	print("W held: throttle %d" % w.vehicle.throttle)
	await _hold(KEY_MINUS, 20)
	print("- held: throttle %d" % w.vehicle.throttle)
	await _hold(KEY_EQUAL, 5)
	print("+ held: throttle %d" % w.vehicle.throttle)
	var h: int = w.vehicle.heading
	await _hold(KEY_D, 10)
	print("D held: heading %d -> %d" % [h, w.vehicle.heading])
	await _hold(KEY_TAB, 10)
	print("Tab held: gun %d (scene %s)" % [p.gun, current_scene.name])
	await _hold(KEY_CAPSLOCK, 5)
	print("Caps Lock held: gun %d" % p.gun)
	await _tap(KEY_Q)
	await _tap(KEY_Q)
	await _tap(KEY_E)
	print("Q, Q, E: armed %s" % w.combat.weapon_name(p.sel))
	var ammo: int = p.slots[p.sel][2] if p.sel >= 0 else -1
	await _hold(KEY_SPACE, 10)
	print("Space held: %s ammo %d -> %d" % [w.combat.weapon_name(p.sel), ammo, p.slots[p.sel][2] if p.sel >= 0 else -1])
	await _tap(KEY_INSERT)
	print("Insert: shield charge %d" % p.power)
	await _tap(KEY_A, "a")
	print("Alt+A: autopilot target %d" % w.vehicle.target)
	await _tap(KEY_A, "s")
	print("Shift+A: autopilot target %d" % w.vehicle.target)
	await _tap(KEY_B)
	print("B: beacon %s" % a.beacon)
	await _tap(KEY_O)
	print("O: radar range %d" % w.cockpit.range_step)
	await _tap(KEY_5)
	print("5: view %d" % w.view)
	await _tap(KEY_1)
	print("1: view %d" % w.view)
	await _tap(KEY_T, "s")
	print("Shift+T: target %s" % w.cockpit.target)
	await _tap(KEY_BACKSPACE)
	print("Backspace: B light %s" % w.cockpit.light_on[Cockpit.LIGHT_B])
	await _tap(KEY_P)
	print("P: paused %s" % w.paused)
	await _tap(KEY_P)
	await _tap(KEY_ESCAPE)
	for i in 3:
		await process_frame
	print("Esc: %s mode %d" % [current_scene.name, current_scene.mode])
	await _tap(KEY_TAB)
	for i in 3:
		await process_frame
	print("Tab on OPS: %s slot %d" % [current_scene.name, current_scene.slot])
	quit()
