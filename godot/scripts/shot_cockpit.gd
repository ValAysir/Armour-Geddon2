extends SceneTree
## Test: the cockpit view (view 1) for every vehicle: the 3D window on the
## top 109 rows, the panel from the cockpit pictures, the dials; key 5 the
## chase camera, 1 back.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.ctrl_pressed = mods.contains("c")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/cockpit_%s.png" % name)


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
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	print("view %d, panel shown %s, own vehicle hidden %s" % [w.view, w.panel.visible, not w.vehicle_node.visible])
	await _shot("seeker_lift")
	# Drive forward a little with shields charging: the dials move.
	w.combat.player.power = 40
	w.vehicle.engine = true
	for i in 30:
		w.vehicle.tick(0, 127)
		w._drive(0.1)
	print("dial angles %s (throttle %d, power %d, shields %d)" % [str(w.cockpit.values),
		w.vehicle.throttle, w.combat.player.power, w.combat.player.shields])
	await _shot("seeker_moving")
	var known := Game.map.structures.filter(func(st): return st.known).size()
	print("radar: range step %d, %d dots, box at %s size %s; structures known %d" % [w.cockpit.range_step,
		w.cockpit.dots.size(), str(w.cockpit.radar_at), str(w.cockpit.radar_size), known])
	_key(w, KEY_O)
	_key(w, KEY_O)
	_key(w, KEY_O)
	_key(w, KEY_O)
	w._drive(0.1)
	known = Game.map.structures.filter(func(st): return st.known).size()
	print("O x4: range step %d (%s km), %d dots; structures known %d" % [w.cockpit.range_step,
		Cockpit.RANGE_TEXT[w.cockpit.range_step - 11], w.cockpit.dots.size(), known])
	await _shot("seeker_radar")
	_key(w, KEY_K)
	print("K: range step %d" % w.cockpit.range_step)
	_key(w, KEY_5)
	w._drive(0.1)
	await _shot("seeker_chase")
	print("key 5: view %d, panel %s" % [w.view, w.panel.visible])
	_key(w, KEY_1)
	var names := ["vindicator", "seeker", "groundhog", "transport", "hovajet", "fighter", "bomber", "firefly", "recon"]
	for k in 9:
		w.test_vehicle([0, 1, 2, 3, 4, 6, 5, 7, 8][k])
		if w.plane != null:
			w._fly(0.1)
		else:
			w._drive(0.1)
		print("%s: state %d, %s, dials at %s, eye %s" % [names[k], w.cockpit.state, w.cockpit.picture,
			str(w.cockpit.gauges), str(w.cockpit.eye)])
		await _shot(names[k])
	quit()
