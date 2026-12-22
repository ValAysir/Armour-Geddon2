extends SceneTree
## Test (port only, the modern look): the helicopter's rotor (and the airship's
## propellers) turn while its
## engine runs, winds down to a stop when it is off, and holds still while
## paused. Headless: the turn is the node's rotor_angle (modern_model.gdshader).

var w: Node
var fails := 0


func _check(what: String, good: bool) -> void:
	print("%s %s" % [what, "ok" if good else "FAIL"])
	if not good:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _angle() -> float:
	return w.vehicle_node.get_meta("rotor_angle", 0.0)


func _init() -> void:
	await process_frame
	var was: bool = Display.lit
	Display.set_lit(true)
	Game.ensure()
	Game.started = true
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.strategy = Game.strategy
	w._new_plane(7, 1756823, -2392325, 0x100)
	w.combat.enemy.enabled = false
	await _frames(2)
	_check("the helicopter's model has a rotor", w.vehicle_node.mesh != null and w.vehicle_node.mesh.has_meta("rotor"))
	w.plane.engine = false
	for i in 600:  # it winds down (it turned a little while the scene loaded)
		if is_zero_approx(w.vehicle_node.get_meta("rotor_speed", 0.0)):
			break
		await process_frame
	var still := _angle()
	await _frames(5)
	_check("engine off: the rotor still (%.3f -> %.3f, speed %.3f, engine %s)" % [still, _angle(), w.vehicle_node.get_meta("rotor_speed", 0.0), w.plane.engine], _angle() == still)
	w.plane.engine = true
	await _frames(90)
	var a0 := _angle()
	var s0: float = w.vehicle_node.get_meta("rotor_speed", 0.0)
	await _frames(5)
	_check("engine on: the rotor turns (speed %.1f, %.2f -> %.2f)" % [s0, a0, _angle()], s0 > 0.0 and _angle() != a0)
	_check("the shader gets the turn", is_equal_approx(w.vehicle_node.get_instance_shader_parameter("rotor_angle"), _angle()))
	w.paused = true
	var p0 := _angle()
	await _frames(10)
	_check("paused: the rotor holds still", _angle() == p0)
	w.paused = false
	w.plane.engine = false
	await _frames(300)
	var e0 := _angle()
	await _frames(5)
	_check("engine off again: wound down to a stop (speed %.2f)" % w.vehicle_node.get_meta("rotor_speed", 0.0),
		is_zero_approx(w.vehicle_node.get_meta("rotor_speed", 0.0)) and _angle() == e0)
	# The airship's propellers turn the same way.
	w._new_plane(8, 1756823, -2392325, 0x100)
	w.plane.engine = true
	await _frames(60)
	var b0 := _angle()
	await _frames(5)
	_check("the airship: its propellers turn with the engine on (%.2f -> %.2f)" % [b0, _angle()],
		w.vehicle_node.mesh != null and w.vehicle_node.mesh.has_meta("rotor") and _angle() != b0)
	Display.set_lit(was)
	Display._save()
	print("rotor: %s" % ("all ok" if fails == 0 else "%d FAILED" % fails))
	quit()
