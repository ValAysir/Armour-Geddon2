extends SceneTree
## Test: the cockpit's two message channels with the game's own texts:
## positions and indents, the option keys' texts with their digits, Shift+V,
## a vehicle reaching a waypoint, "AUTOPILOT LOST", a base badly damaged,
## a transport unloading materials at a launch pad ("UNLOADING", then
## "EMPTY"), and that the port's own texts no longer show. Also the target
## display's picture, Shift+F1-F6 and the radar range kept per vehicle.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(w: Node, name: String) -> void:
	w._drive(0.1)
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/messages_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	s.launch(a, 0)
	s.ride_up_all()
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w._drive(0.1)
	var c: Cockpit = w.cockpit
	var p: Combat.Body = w.combat.player
	print("after launch: channel 0 '%s' (no PILOTED message)" % c.message_text(0))
	_key(w, KEY_F8)
	print("F8: '%s', bytes %s, %d frames, at %s" % [c.message_text(0), c.message[0].hex_encode(), c.message_frames[0], c.message_at[0]])
	await _shot(w, "view_level")
	_key(w, KEY_V, "s")
	print("Shift+V: bytes %s (0x0D name %d, number)" % [c.message[0].hex_encode(), c.message[0][2]])
	await _shot(w, "shift_v")
	s.target_reached(2, 3)
	print("slot 3 at waypoint 3: '%s' %d frames" % [c.message_text(0), c.message_frames[0]])
	s.target_reached(1, 7)
	print("slot 2 at a beacon: '%s'" % c.message_text(0))
	s.slots[0].sim.target = 5
	s.slot_target(0)
	print("waypoint 5 past the route: '%s'" % c.message_text(0))
	_key(w, KEY_B)
	print("B: channel 0 still '%s' (the game has no beacon message)" % c.message_text(0))
	var base: WorldMap.Structure = s.bases[0]
	base.health = 9
	w.combat._hurt_structure(base, 2)
	print("base at %d: channel 1 '%s' %d frames, at %s" % [base.health, c.message_text(1), c.message_frames[1], c.message_at[1]])
	await _shot(w, "base_damaged")
	# The target display's picture: a structure, then a computer unit.
	_key(w, KEY_T, "s")
	w._drive(0.1)
	print("Shift+T: target %s" % c.target)
	await _shot(w, "target_structure")
	# One of our own vehicles as the target, turned a quarter.
	var b: Strategy.VehicleSlot = s.slots[1]
	s.items[1].stock -= 1
	s.place_vehicle(b, 1)
	s.launch(b, 1)
	s.ride_up_all()
	b.x = a.x + 0x1000
	b.z = a.z + 0x2000
	b.heading = 0x200
	b.sim = null
	for i in 3:
		w._drive(0.1)
	c.target = w.combat.players[1]
	w._drive(0.1)
	print("our slot 2 as target: kept %s, picture shown %s at %s" % [c.target == w.combat.players[1],
		w.screen_model.rect.visible, w.screen_model.node.position])
	await _shot(w, "target_unit")
	# Shift+F2: slot 2's record as the second target; 0 views it; Shift+F1 (us) clears.
	_key(w, KEY_F2, "s")
	print("Shift+F2: second is slot 2's record %s (+$9C %d)" % [w.second == w.combat.players[1], w.watch_slot])
	_key(w, KEY_0)
	w._drive(0.1)
	print("0: view kind %d" % w.views.kind)
	await _shot(w, "watch_slot2")
	_key(w, KEY_1)
	_key(w, KEY_F1, "s")
	print("Shift+F1 (the driven one): second %s, +$9C %d" % [w.second, w.watch_slot])
	# The radar range is the record's (+$AA).
	_key(w, KEY_O)
	_key(w, KEY_O)
	var r1 := c.range_step
	_key(w, KEY_F2)
	w._drive(0.1)
	var r2: int = w.cockpit.range_step
	_key(w, KEY_F1)
	w._drive(0.1)
	print("range: slot 1 set to %d, slot 2 has %d, back in slot 1 %d" % [r1, r2, w.cockpit.range_step])
	c = w.cockpit
	p = w.combat.player
	# A transport with materials at a launch pad (class 3).
	var pad: WorldMap.Structure = null
	for st in w.map.structures:
		if st.cls == 3 or st.cls == 19:  # an enemy pad (19) becomes ours (3) when its complex is taken
			pad = st
			break
	if pad != null:
		pad.cls = 3
		pad.trigger = true
		pad.spawns = maxi(pad.spawns, 1)
	p.state = 3
	p.slots = [[23, 5, 2, 0, -1, false, false]]
	p.sel = 0
	var m0 := s.materials
	if pad != null:
		p.x = (pad.box[0] + pad.box[1]) / 2
		p.z = (pad.box[2] + pad.box[3]) / 2
		for i in 3:
			pad.timer = -1
			w.combat._triggers_for(p)
			print("pad: '%s', materials +0x%x, left %d, pad timer %d" % [c.message_text(1), s.materials - m0, p.slots[0][2], pad.timer])
	else:
		print("no launch pad on the map")
	quit()
