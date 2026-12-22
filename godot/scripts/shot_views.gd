extends SceneTree
## Test: the messages in the cockpit, the views and their keys, the teleport
## pods (first pod, display, teleport, a bomber dropping one), the recycle
## pod and the mini missiles.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	e.alt_pressed = mods.contains("a")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/views_%s.png" % name)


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
	a.load[0] = [15, 20, 0]
	print("launch: %s %s" % [s.launch(a, 0), s.launch(b, 1)])
	s.ride_up_all()  # off the lift
	var pod0: Strategy.Pod = s.pods[0]
	print("first pod: state 0x%x at %d,%d height %d" % [pod0.state, pod0.x, pod0.z, -pod0.y])
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	var c: Cockpit = w.cockpit
	var v: GroundVehicle = w.vehicle
	print("status line shown %s; message '%s' for %d frames at %s" % [w.label.visible, c.message_text(0),
		c.message_frames[0], str(c.message_at[0])])
	w._drive(0.1)
	await _shot("message")
	# Looking round in the cockpit.
	_key(w, KEY_KP_4)
	var path := []
	for i in 12:
		w._drive(0.1)
		path.append(w.views.look)
	print("keypad 4: look goes %s" % str(path))
	await _shot("look_left")
	_key(w, KEY_KP_8, "s")
	print("Shift+keypad 8: look %d at once" % w.views.look)
	_key(w, KEY_BRACKETLEFT)
	_key(w, KEY_SEMICOLON)
	print("[ then ;: look target %d" % w.views.look_to)
	_key(w, KEY_KP_8, "s")
	# The other views.
	_key(w, KEY_BACKSLASH)
	for i in 30:
		v.tick(0, 127)
		w._drive(0.1)
	for kv in [[KEY_2, "nose"], [KEY_3, "satellite"], [KEY_5, "external1"], [KEY_6, "external2"],
			[KEY_7, "external3"], [KEY_8, "flyby"], [KEY_QUOTELEFT, "tower"]]:
		_key(w, kv[0])
		for i in 10:
			w._drive(0.1)
		var cam: Vector3 = w.camera.position / WorldMap.GODOT_SCALE
		print("%s: kind %d, camera %d,%d,%d from the vehicle, panel %s, own vehicle drawn %s" % [kv[1], w.view,
			int(cam.x - v.x), int(cam.y - v.altitude), int(-cam.z - v.z), w.panel.visible, w.vehicle_node.visible])
		await _shot(kv[1])
	_key(w, KEY_5)
	_key(w, KEY_I)
	_key(w, KEY_U)
	print("external 1, I and U: back %d up %d" % [w.views.back, w.views.up])
	_key(w, KEY_K)
	_key(w, KEY_3)
	_key(w, KEY_J)
	print("satellite, J: height %d" % w.views.height)
	_key(w, KEY_9)
	print("9 without a target: kind %d" % w.view)
	_key(w, KEY_1)
	w._drive(0.1)
	_key(w, KEY_T, "s")
	_key(w, KEY_9)
	w._drive(0.1)
	print("Shift+T then 9: kind %d" % w.view)
	await _shot("target")
	c.target.dead = true
	w._drive(0.1)
	w._drive(0.1)
	print("target gone: back to kind %d" % w.view)
	_key(w, KEY_1)
	# Weapon view: arm the shells, fire, 4.
	_key(w, KEY_V)
	_key(w, KEY_Q)
	_key(w, KEY_E)
	w.combat.tick(true, false)
	_key(w, KEY_4)
	w._drive(0.1)
	print("shell fired, 4: kind %d, following a shot %s" % [w.view, w.views.shot != null])
	await _shot("weapon")
	for i in 150:
		w._drive(0.1)
	print("the shell has gone: kind %d" % w.view)

	# Teleport: let the first pod land, drive under it, pick the other pod.
	for i in 80:
		w._drive(0.1)
	print("first pod: state 0x%x, %d above the ground" % [pod0.state, -pod0.y])
	var pod1 = s.drop_pod(v.x + 0x40000, -3000, v.z + 0x30000)
	for i in 40:
		w._drive(0.1)
	v.throttle = 0
	v.speed = 0
	v.x = pod0.x + 0x100
	v.z = pod0.z - 0x100
	_key(w, KEY_V)  # payload -> teleports
	_key(w, KEY_Q)
	_key(w, KEY_Q)
	w._drive(0.1)
	await _shot("teleports")
	print("display %d, highlighted pod %d (pod 2 at %d,%d)" % [c.display, c.pod, pod1.x, pod1.z])
	_key(w, KEY_E)
	var frames := 0
	var lit := 0
	while w._teleport != null and frames < 60:
		w._drive(0.1)
		frames += 1
		lit += 1 if pod0.count >= 0 and pod0.count <= 0x14 else 0
	print("E: '%s'; arrived after %d frames at %d,%d (pod lit for %d of them)" % [c.message_text(0), frames,
		v.x, v.z, lit])
	_key(w, KEY_E)
	print("E again where we are (a vehicle within 0xF00 of that pod: us): teleport started %s" % (w._teleport != null))
	w._teleport_key(true)
	print("Shift+E on pod %d: pods left %d" % [c.pod + 1, s.pods.filter(func(p): return p.state >= 0).size()])

	# Recycle: slot 2's tank next to us.
	b.sim = null
	b.x = v.x + 0x1000
	b.z = v.z
	s.slot_sim(b, Game.shapes)
	var stock: int = s.items[1].stock
	w._recycle()
	print("recycle pod: slot 2 design %d, deployed %s; message '%s'" % [b.design, b.deployed, c.message_text(0)])

	# Mini missiles: slot 3's tank carries four; a turret comes up nearby.
	var d: Strategy.VehicleSlot = s.slots[2]
	s.items[1].stock -= 1
	s.place_vehicle(d, 1)
	d.load[0] = [22, 4, 0]
	s.launch(d, 0)
	s.ride_up_all()  # off the lift
	w._switch_slot(2)
	v = w.vehicle
	c = w.cockpit
	var p: Combat.Body = w.combat.player
	for st in Game.map.structures:
		if st.spawns > 0 and not st.dead:
			w.combat._spawn_turret(st, w.combat.player)
			if w.combat.units.any(func(u): return u.active):
				break
	var unit = null
	for u in w.combat.units:
		if u.active:
			unit = u
	if unit == null:
		print("no turret came up")
	else:
		v.x = unit.x - 0x20000
		v.z = unit.z
		_key(w, KEY_V)
		_key(w, KEY_Q)
		_key(w, KEY_E)
		var left := []
		var flying := 0
		for i in 120:
			w._drive(0.1)
			if i % 30 == 29:
				left.append(p.slots[0][2])
			flying = maxi(flying, w.combat.shots.filter(func(sh): return sh.state == Combat.S_MISSILE and sh.target == unit).size())
		print("mini missiles armed (%s): left after each 30 frames %s; most in the air at the turret %d; turret alive %s" % [
			w._item_name(p.slots[0][0]), str(left), flying, unit.active and unit.state != Combat.S_WRECK])
	# A bomber drops a teleport pod.
	w.test_vehicle(5)
	var bm: Aircraft = w.plane
	bm.y = -30000
	bm.on_ground = false
	p = w.combat.player
	p.slots.append([17, Combat.W.TELEPORT, 1, p.slots[0][3], 0])
	p.sel = p.slots.size() - 1
	w.combat.sync_air(bm)
	w.combat.tick(true, false)
	var np = null
	for q in s.pods:
		if q.state == Strategy.POD_FALLING:
			np = q
	print("bomber drops a pod: %s, left %d" % ["falling from %d" % -np.y if np != null else "none", p.slots[-1][2]])
	quit()
