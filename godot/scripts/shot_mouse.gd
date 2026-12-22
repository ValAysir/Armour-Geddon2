extends SceneTree
## Test (port only): mouse control while driving. Right button held and the
## mouse moved steers (a tank turns and its gun rises with the mouse up; a
## fighter's nose goes down, as a stick), a quick right click arms the highlighted weapon,
## the wheel steps through the payload, the left button fires. Screenshot:
## mouse_tank.png.

func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _button(w: Node, b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	w._unhandled_input(e)


func _move(w: Node, d: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = d
	w._unhandled_input(e)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	# At the original's resolution: the flight part counts on the game clock's
	# frames, which a slower render would stretch (Display).
	var saved := Display.scale_index
	Display.set_scale(0)
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_vehicle(0, 1756823, -2400325 + 8000, 0)
	w.combat.enemy.enabled = false
	var p: Combat.Body = w.combat.player
	p.slots = [[9, Combat.W.LASER, 1, Combat.DESIGNS + 9 * Combat.DESIGN_SIZE + 0x1A, 1],
		[10, Combat.W.LASER, 4, Combat.DESIGNS + 10 * Combat.DESIGN_SIZE + 0x1A, 2]]
	p.sel = -1
	await _frames(3)
	var h0: int = w.vehicle.heading
	var g0: int = p.gun
	_button(w, MOUSE_BUTTON_RIGHT, true)
	print("pointer captured while held: %s" % ("ok" if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else "FAIL (headless?)"))
	for i in 20:
		_move(w, Vector2(6, -6))
		await process_frame
	_button(w, MOUSE_BUTTON_RIGHT, false)
	var turned: int = (w.vehicle.heading - h0) & 0xFFFF
	print("tank: heading %d -> %d, gun %d -> %d %s" % [h0, w.vehicle.heading, g0, p.gun,
		"ok" if turned != 0 and p.gun < g0 else "FAIL"])
	print("pointer back after release: %s" % ("ok" if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else "FAIL"))
	var c: Cockpit = w.cockpit
	c.highlight = -1
	_button(w, MOUSE_BUTTON_WHEEL_DOWN, true)
	_button(w, MOUSE_BUTTON_WHEEL_DOWN, true)
	var after_down := c.highlight
	_button(w, MOUSE_BUTTON_WHEEL_DOWN, true)
	_button(w, MOUSE_BUTTON_WHEEL_UP, true)
	print("wheel: payload shown %s, highlight %d after down, %d after down and up %s" % [
		c.display == Cockpit.SHOW_PAYLOAD, after_down, c.highlight,
		"ok" if c.display == Cockpit.SHOW_PAYLOAD and after_down >= 0 and c.highlight == after_down else "FAIL"])
	_button(w, MOUSE_BUTTON_RIGHT, true)
	_button(w, MOUSE_BUTTON_RIGHT, false)
	print("right click arms: sel %d %s" % [p.sel, "ok" if p.sel >= 0 else "FAIL"])
	_button(w, MOUSE_BUTTON_LEFT, true)
	print("left button fires: %s" % ("ok" if w._mouse_fire else "FAIL"))
	await _frames(2)
	root.get_texture().get_image().save_png("user://selftest/mouse_tank.png")
	_button(w, MOUSE_BUTTON_LEFT, false)
	w._new_plane(6, 3000000, 1000000, 0)
	w.plane.on_ground = false
	w.plane.y = -33000
	await _frames(3)
	# The flight steps a fixed number of game frames itself (the viewer's own
	# update paused), so the result does not depend on how fast frames draw.
	var results := []
	var period: float = w.clock.PERIOD / w.clock.passes
	for dy in [0, -8, 8]:
		w.set_process(true)
		w._new_plane(6, 3000000, 1000000, 0)
		w.plane.on_ground = false
		w.plane.y = -150000
		w.plane.engine = true
		w.plane.throttle = w.plane.throttle_max
		w.set_process(false)
		w.clock.reset()
		for i in 60:
			w._fly(period)
		var p0: int = w.plane.pitch
		_button(w, MOUSE_BUTTON_RIGHT, true)
		for i in 12:
			_move(w, Vector2(0, dy))
			w._fly(period)
		_button(w, MOUSE_BUTTON_RIGHT, false)
		var d: int = w.plane.pitch - p0
		if d > 0x400:
			d -= 0x800
		results.append(d)
		print("  (forward speed %d)" % w.plane.forward_speed)
	# Positive pitch is the nose down: mouse up (inverted, as a stick) must
	# bring it more down than no mouse, mouse down less.
	print("fighter: pitch change with no mouse %d, mouse up %d, mouse down %d %s" % [results[0], results[1],
		results[2], "ok" if results[1] > results[0] and results[2] < results[0] else "FAIL"])
	quit()
