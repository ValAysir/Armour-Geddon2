extends SceneTree
## Test (port mapping): an aircraft's keys through Godot's input. A and D are
## the rudder (the heading swings, opposite ways), "," and "." bank it
## (the roll changes), the Amiga's keys the other way round, so the mouse and
## WASD can turn and use the rudder together.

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


func _fresh(w: Node) -> Aircraft:
	w._new_plane(6, 3000000, 1000000, 0)
	var a: Aircraft = w.plane
	a.on_ground = false
	a.y = -150000
	a.engine = true
	a.throttle = a.throttle_max
	return a


func _init() -> void:
	await process_frame
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	var a := _fresh(w)
	for i in 30:
		await process_frame
	var r0 := a.roll
	var h0 := a.heading
	await _hold(KEY_PERIOD, 12)
	var rolled: int = absi(Combat._word((a.roll - r0) << 5) >> 5)
	print(". held: roll %d -> %d (banks) %s" % [r0, a.roll, "ok" if rolled > 8 else "FAIL"])
	a = _fresh(w)
	for i in 30:
		await process_frame
	r0 = a.roll
	h0 = a.heading
	await _hold(KEY_D, 12)
	var turned: int = Combat._word((a.heading - h0) << 5) >> 5
	a = _fresh(w)
	for i in 30:
		await process_frame
	h0 = a.heading
	await _hold(KEY_A, 12)
	var back: int = Combat._word((a.heading - h0) << 5) >> 5
	print("D held: heading change %d; A held: %d (the rudder, opposite ways) %s" % [turned, back,
		"ok" if turned != 0 and back != 0 and signi(turned) != signi(back) else "FAIL"])
	quit()
