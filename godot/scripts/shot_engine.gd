extends SceneTree
## Test: engine (\), brake (Backspace) and target selection (T, Shift+T) in
## the cockpit, with their lights (E, B, autopilot), the radar's target list,
## the target blinking, the missiles' lock, and the engine rules for the
## tracked, hover and aircraft models.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	e.alt_pressed = mods.contains("a")
	target._unhandled_input(e)


func _frames(w: Node, n: int, sx := 0, sy := 0) -> void:
	for i in n:
		if w.plane != null:
			w._fly(0.1)
		else:
			w._drive(0.1)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	var b: Strategy.VehicleSlot = s.slots[1]
	for v in [a, b]:
		s.items[1].stock -= 1
		s.place_vehicle(v, 1)
	print("launch: %s %s" % [s.launch(a, 0), s.launch(b, 1)])
	s.ride_up_all()  # off the lift
	# Put slot 2 a few hundred metres from slot 1, so the radar lists it.
	b.x = a.x + 0x8000
	b.z = a.z + 0x10000
	b.sim = null
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	var v: GroundVehicle = w.vehicle
	print("launched: engine %s, E light %s" % [v.engine, w.cockpit.light_on[Cockpit.LIGHT_E]])
	var h := v.heading
	for i in 10:
		v.tick(127, 127)
	print("engine off, stick full: throttle %d, heading %d -> %d (tracked: no turn standing still)" % [
		v.throttle, h, v.heading])
	_key(w, KEY_BACKSLASH)
	w._drive(0.1)
	for i in 10:
		v.tick(127, 127)
	print("\\: engine %s, E light %s; stick: throttle %d, heading %d" % [v.engine,
		w.cockpit.light_on[Cockpit.LIGHT_E], v.throttle, v.heading])
	for i in 20:
		v.tick(0, 0)
	var sp := v.speed
	_key(w, KEY_BACKSLASH)
	for i in 20:
		v.tick(0, 127)
	print("\\ again: engine %s, throttle %d, speed %d -> %d" % [v.engine, v.throttle, sp, v.speed])
	_key(w, KEY_BACKSLASH)
	# Targets: what the radar listed, T steps the vehicles, Shift+T the structures.
	w._drive(0.1)
	var c: Cockpit = w.cockpit
	var kinds := c.targets.map(func(t): return "-" if t == null else ("S" if t is WorldMap.Structure else "V"))
	print("radar list: %s" % "".join(kinds))
	_key(w, KEY_T)
	w._drive(0.1)
	print("T: target is slot 2's record %s, lock is it %s" % [
		c.target == w.combat.players[1], w.combat.player.lock == w.combat.players[1]])
	_key(w, KEY_T)
	print("T again: past the vehicles -> none: %s" % (c.target == null))
	_key(w, KEY_T, "s")
	w._drive(0.1)
	var st = c.target
	print("Shift+T: structure %s, class %d, %d m; missile lock on it %s" % [st is WorldMap.Structure,
		st.cls if st != null else -1, int(GameClock.metres(maxi(absi(st.x - v.x), absi(st.z - v.z)))) if st != null else -1,
		w.combat.player.lock == st])
	var blinks := []
	for i in 16:
		w._drive(0.1)
		blinks.append(c.dots.size())
	print("dots over 16 frames (the target blinks): %s" % str(blinks))
	print("target text: %s" % w._autopilot_text())
	_key(w, KEY_T, "s")
	print("Shift+T again: %s" % ("structure" if c.target is WorldMap.Structure else "none"))
	var was = c.target
	was.dead = true
	w._drive(0.1)
	print("a dead target is dropped: %s, lock %s" % [c.target == null, w.combat.player.lock])
	was.dead = false
	# Autopilot light.
	a.route.append([a.route[0][0] + 4, a.route[0][1] - 3, 0, 0])
	_key(w, KEY_A, "a")
	w._drive(0.1)
	print("Alt+A: autopilot light %s" % c.light_on[Cockpit.LIGHT_AUTO])
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("user://selftest/engine_lights.png")
	# Hovajet: off, it sits; on, it rises to 0x96.
	w.test_vehicle(4)
	var hv: GroundVehicle = w.vehicle
	hv.engine = false
	for i in 10:
		hv.tick(0, 0)
	var h0 := hv.hover
	hv.engine = true
	for i in 30:
		hv.tick(0, 0)
	print("Hovajet: engine off hover %d, on %d" % [h0, hv.hover])
	# Fighter: the brake in the air.
	var drag := []
	for brake in [false, true]:
		var f := Aircraft.new(Game.exe, Game.map, Game.shapes, 6)
		f.x = a.x
		f.z = a.z
		f.y = -200000
		f.on_ground = false
		f._set_ground_axes()
		f._v = [0, 0, 1500 << 16]
		f.throttle = 0x400
		f.speed = 0x400
		f.brake = brake
		for i in 20:
			f.tick(0, 0, 0, 0)
		drag.append(f.forward_speed)
	print("fighter after 2 s at full power from 1500: forward speed %d without brake, %d with" % drag)
	w.test_vehicle(6)
	_key(w, KEY_BACKSPACE)
	w._fly(0.1)
	print("Backspace in the fighter: brake %s, B light %s" % [w.plane.brake, w.cockpit.light_on[Cockpit.LIGHT_B]])
	# Save keeps the engine of a slot vehicle.
	var d := s.save_state()
	Game.load_game(d)
	print("saved slot 1 engine %s" % Game.strategy.slots[0].engine)
	quit()
