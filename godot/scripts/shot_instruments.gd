extends SceneTree
## Test: the panel's compass tape, heading and decoy counter, the target
## direction arrows, the waypoint text over the world, and the bomb sight
## (with a real bomb dropped to compare).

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
	root.get_texture().get_image().save_png("user://selftest/instruments_%s.png" % name)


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
	a.route.append([a.route[0][0] + 4, a.route[0][1] - 3, 0, 0])
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	var c: Cockpit = w.cockpit
	print("light tank: arrows at %s, compass %s, heading text %s, decoys text %s, waypoint text %s" % [
		str(c.arrow_at), str(c.compass_rect), c.heading_code.hex_encode(), c.decoy_code.hex_encode(),
		c.waypoint_code.hex_encode()])
	var out := []
	for h in [0, 0x200, 0x400, 0x600]:
		w.vehicle.heading = h
		w._drive(0.1)
		out.append("%d: %d deg, tape %d" % [h, c.degrees, c.compass])
	print("headings: %s" % ", ".join(out))
	# A target: arrows by where it is.
	_key(w, KEY_T, "s")
	var t = c.target
	var th := atan2(-float(t.x - w.vehicle.x), float(t.z - w.vehicle.z))
	var face := roundi(th / TAU * 2048.0) & 0x7FF
	var names := {0: "ahead", 0x80: "right", 0x100: "left", 0x180: "above", 0x300: "below",
		0x200: "above right", 0x280: "above left", 0x380: "below right", 0x400: "below left"}
	out = []
	for turn in [0, 0x100, -0x100, 0x400]:
		w.vehicle.heading = (face + turn) & 0x7FF
		w._drive(0.1)
		out.append("%+d -> %s" % [turn, names[c.arrow]])
	print("target %d m away; arrows: %s" % [int(GameClock.metres(maxi(absi(t.x - w.vehicle.x), absi(t.z - w.vehicle.z)))),
		", ".join(out)])
	w.vehicle.heading = (face + 0x100) & 0x7FF
	_key(w, KEY_A, "a")
	_key(w, KEY_A, "a")
	w._drive(0.1)
	print("Alt+A x2: waypoint %d, range %d (x 128 units); decoys %d" % [c.waypoint, c.waypoint_range, c.decoys])
	await _shot("tank")
	# Bomber over open ground with bombs armed: the bomb sight, then a real bomb.
	w.test_vehicle(5)
	var b: Aircraft = w.plane
	b.y = -20000
	b.on_ground = false
	b._set_ground_axes()
	b._v = [int(b.fwd.x * 1400) << 16, 0, int(b.fwd.z * 1400) << 16]  # along the nose
	b.speed = Aircraft.MAX_THROTTLE
	b.throttle = Aircraft.MAX_THROTTLE
	var p: Combat.Body = w.combat.player
	for i in p.slots.size():
		if p.slots[i][1] == Combat.W.BOMB:
			p.sel = i
	for i in 3:
		w._fly(0.1)
	c = w.cockpit
	print("bomber, %s armed: bomb sight at %s (window), height %d, speed %d" % [w.combat.weapon_name(p.sel),
		str(c.bomb_point), -b.y, b.velocity().z])
	await _shot("bomber")
	# Predicted ground point, then drop one and see where it lands.
	var vel := b.velocity()
	var d2 := 0
	var d3 := 0
	var d0 := vel.y
	while true:
		d2 += 50
		d3 += d2
		d0 += 50
		if d0 >= 500:
			break
	var tt := (-b.y + d3) / 500
	var predicted := Vector2i(b.x + vel.x * tt, b.z + vel.z * tt)
	w.combat.sync_air(b)
	w.combat.tick(true, false)
	var bomb: Combat.Shot = null
	for sh in w.combat.shots:
		if sh.state == Combat.S_BOMB:
			bomb = sh
	var frames := 0
	var last := Vector2i.ZERO
	while bomb != null and bomb.state == Combat.S_BOMB and frames < 400:
		last = Vector2i(bomb.x, bomb.z)
		w.combat.tick(false, false)
		frames += 1
	print("bomb: predicted %d frames, landed after %d, %d m from the predicted point (the bombs also lose 1/256 of their speed a frame)" % [
		tt, frames, int(GameClock.metres((Vector2(last) - Vector2(predicted)).length()))])
	quit()
