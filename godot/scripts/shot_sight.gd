extends SceneTree
## Test: the sight (target box, icon drifting to the target and the lock),
## missiles firing only with the lock, and the small screen: V cycles target /
## payload / teleports, Q (W) moves the highlight, E (S) arms or disarms.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/sight_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	a.load[0] = [15, 20, 0]  # shells
	a.load[1] = [12, 4, 0]  # missiles (set directly, as a test)
	a.load[2] = [21, 40, 0]  # mini rockets
	print("launch: %s, load %s" % [s.launch(a, 0), str(a.load)])
	s.ride_up_all()  # off the lift
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	var c: Cockpit = w.cockpit
	var p: Combat.Body = w.combat.player
	print("start: armed %d, display %d, box rect %s, icon rect %s, icon %s, small screen %s, view %s" % [
		p.sel, c.display, str(c.box_rect), str(c.icon_rect), str(c.icon), str(c.screen_rect), str(c.screen_view)])
	w._drive(0.1)
	_key(w, KEY_T, "s")
	print("Shift+T: target %s" % ("structure" if c.target is WorldMap.Structure else str(c.target)))
	var t = c.target
	var th := atan2(-float(t.x - w.vehicle.x), float(t.z - w.vehicle.z))
	w.vehicle.heading = roundi(th / TAU * 2048.0) & 0x7FF  # face it
	var path := []
	var lock_frame := -1
	for i in 40:
		w._drive(0.1)
		if i % 4 == 0:
			path.append([c.icon.x, c.icon.y])
		if c.locked and lock_frame < 0:
			lock_frame = i
	print("icon path %s; box %s at %s; locked at frame %d (%s)" % [str(path), c.box_shown, str(c.box_at),
		lock_frame, c.locked])
	await _shot("locked")
	# Payload display: V, then Q highlights, E arms the missiles.
	_key(w, KEY_V)
	print("V: display %d" % c.display)
	_key(w, KEY_Q)
	_key(w, KEY_Q)
	print("Q x2: highlight %d (%s)" % [c.highlight, w._item_name(w._entries()[c.highlight][0])])
	_key(w, KEY_E)
	print("E: armed %s, icon back to %s" % [w.combat.weapon_name(p.sel), str(c.icon)])
	w._drive(0.1)
	await _shot("payload")
	var shots_before: int = w.combat.shots.filter(func(sh): return sh.state == Combat.S_MISSILE).size()
	# Not locked yet (the icon was reset): the missile does not go.
	w.combat.tick(true, false)
	var early: int = w.combat.shots.filter(func(sh): return sh.state == Combat.S_MISSILE).size()
	for i in 40:
		w._drive(0.1)
	print("lock again: %s" % c.locked)
	for i in 3:
		w.combat.tick(true, false)
	var after: int = w.combat.shots.filter(func(sh): return sh.state == Combat.S_MISSILE).size()
	print("missiles: %d before, %d fired without the lock, %d in the air with it; %d left" % [
		shots_before, early - shots_before, after - early, p.slots[p.sel][2]])
	_key(w, KEY_E)
	print("E again: disarmed, armed index %d" % p.sel)
	_key(w, KEY_V)
	print("V: display %d (teleports)" % c.display)
	w._drive(0.1)
	await _shot("teleports")
	_key(w, KEY_T)
	print("T in the teleport display: back to %d, target kept %s" % [c.display, c.target != null])
	w._drive(0.1)
	await _shot("target")
	# Target behind us: no box, the icon stops at the edge of its rectangle.
	w.vehicle.heading = (w.vehicle.heading + 1024) & 0x7FF
	for i in 40:
		w._drive(0.1)
	print("target behind: box %s, icon %s, locked %s" % [c.box_shown, str(c.icon), c.locked])
	quit()
