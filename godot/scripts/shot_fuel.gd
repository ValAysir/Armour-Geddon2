extends SceneTree
## Test: fuel. A tank's capacity, burn rate and dial at launch; burning with
## the engine on and at speed; a fuel tank burnt first; running dry (engine
## off, cannot be started); a bomber dropping a fuel pod (falls, rests 0x280
## up); F picks it as second target, 0 / Shift+0 view it; Shift+F refuels
## from it; pods on the tactical map.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/fuel_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	s.launch(a, 0)
	s.ride_up_all()  # off the lift
	var f: Fuel = a.fuel
	print("tank at launch: fuel %d = capacity %d, total %d, rate %d, dial 0x%x, tanks %s" % [
		f.fuel, f.capacity, f.total, f.rate, f.dial(), str(f.tanks)])
	# A fuel tank (item 16) in the load: burnt first.
	var b: Strategy.VehicleSlot = s.slots[1]
	s.items[1].stock -= 1
	s.place_vehicle(b, 1)
	b.load[0] = [16, 1, 0]
	var fb := s.new_fuel(b)
	print("with a fuel tank: tanks %s (capacity %d), in use %d, total %d" % [str(fb.tanks), fb.capacity, fb.tank, fb.total])
	fb.tanks[0] = 10
	fb.burn(200, 0, true, 0)
	print("tank 10 left, burn at speed 200: tank %d, tank in use %d, fuel %d (unchanged %s)" % [
		fb.tanks[0], fb.tank, fb.fuel, fb.fuel == fb.capacity])
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	var v: GroundVehicle = w.vehicle
	var was := f.fuel
	for i in 10:
		w._drive(0.1)
	print("10 frames standing, engine off: used %d" % (was - f.fuel))
	_key(w, KEY_BACKSLASH)
	was = f.fuel
	for i in 10:
		w._drive(0.1)
	print("10 frames standing, engine on: used %d" % (was - f.fuel))
	v.throttle = 100
	for i in 20:
		w._drive(0.1)
	was = f.fuel
	for i in 10:
		w._drive(0.1)
	print("10 frames at speed %d: used %d; dial 0x%x, panel value %d" % [v.speed, was - f.fuel, f.dial(), w.cockpit.values[1]])
	# Nearly dry: the warnings, then out.
	f.fuel = 400
	f.warn_clock = 0x200
	var said := []
	var msgs := []
	for i in 400:
		w._drive(0.1)
		if w.cockpit.message_text(0) != "" and (msgs.is_empty() or msgs[-1] != w.cockpit.message_text(0)):
			msgs.append(w.cockpit.message_text(0))
		if f.fuel == 0:
			break
	print("ran dry: fuel %d, out %s, engine %s, messages %s" % [f.fuel, f.out, v.engine, str(msgs)])
	_key(w, KEY_BACKSLASH)
	print("\\ with no fuel: engine %s" % v.engine)
	await _shot("dry")
	# A bomber drops a fuel pod.
	w.test_vehicle(5)
	var bm: Aircraft = w.plane
	bm.x = v.x
	bm.z = v.z + 0x2000
	bm.y = -30000
	bm.on_ground = false
	var p: Combat.Body = w.combat.player
	var rec := Fuel.DESIGNS + 18 * Fuel.DESIGN_SIZE
	var wsub: int = rec + w.exe.s16(rec + 4)
	p.slots.append([18, Combat.W.FUEL_POD, 2, wsub, 0])
	p.sel = p.slots.size() - 1
	w.combat.sync_air(bm)
	w.combat.tick(true, false)
	var fp: Strategy.Pod = s.fuel_pods[0]
	print("bomber drops a fuel pod: state 0x%x from %d holding %d; left %d" % [fp.state, -fp.y, fp.fuel, p.slots[-1][2]])
	var falls := 0
	while fp.state == Strategy.FUEL_FALLING and falls < 200:
		s.pod_pass()
		falls += 1
	print("fell %d frames; state 0x%x at height %d" % [falls, fp.state, -fp.y])
	# Low down: lost.
	bm.y = -300
	w.combat.sync_air(bm)
	p.reload = 0
	w.combat.tick(true, false)
	print("dropped from 300 up: pods out %d, left %d" % [s.fuel_pods.filter(func(q): return q.state >= 0).size(), p.slots[-1][2]])
	# Back to the slot's tank: F picks the pod, 0 views it.
	w._switch_slot(0)
	if not w.driving or w.slot != 0:
		w._take_slot(0)
	v = w.vehicle
	_key(w, KEY_F, "s")
	print("Shift+F: second target %s" % ("the fuel pod" if w.second == fp else str(w.second)))
	_key(w, KEY_0)
	w._drive(0.1)
	print("0: view kind %d (8)" % w.views.kind)
	await _shot("second_target")
	_key(w, KEY_0, "s")
	w._drive(0.1)
	print("Shift+0: view kind %d (9)" % w.views.kind)
	await _shot("second_target_back")
	_key(w, KEY_1)
	# Shift+F: too far, then next to it.
	v.z = fp.z + 0x8000
	var fuel_now: int = w.fuel.fuel
	_key(w, KEY_F)
	w._drive(0.1)
	print("F 0x%x away: took %d" % [absi(fp.z - v.z), w.fuel.fuel - fuel_now])
	v.x = fp.x
	v.z = fp.z + 0x1000
	fuel_now = w.fuel.fuel
	var pod_had: int = fp.fuel
	_key(w, KEY_F)
	w._drive(0.1)
	print("F next to it: took %d, the pod had %d and has %d" % [w.fuel.fuel - fuel_now, pod_had, fp.fuel])
	quit()
