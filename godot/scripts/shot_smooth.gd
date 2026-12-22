extends SceneTree
## Test (port): the external and cockpit views turn smoothly between game
## frames. The game turns a view (+$A0, +$1C) once a frame (Views.tick); the
## port draws at the display's rate, blending the vehicle between frames, so
## the view's angle is blended too (Views.blend) or the background jumps 10
## times a second while the vehicle, centred, looks smooth. A tank turning
## in the external view (5) and in the cockpit looking round ([ ]), drawn
## 60 times a second: the camera turns every display frame, and no step is
## more than about twice and a half the average. The ground vehicle's
## height is blended too (prev_altitude).

var w: Node


func _key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## The camera's yaw steps over `n` display frames of 1/60 s.
func _steps(n: int) -> Array:
	var out := []
	var last: float = w.camera.global_transform.basis.get_euler().y
	for i in n:
		w._process(1.0 / 60.0)
		var y: float = w.camera.global_transform.basis.get_euler().y
		out.append(absf(wrapf(y - last, -PI, PI)))
		last = y
	return out


func _judge(name: String, steps: Array) -> void:
	while not steps.is_empty() and steps[0] < 1e-6:  # until the next game frame starts it
		steps.pop_front()
	var total := 0.0
	var big := 0.0
	var still := 0
	for d in steps:
		total += d
		big = maxf(big, d)
		if d < 1e-6:
			still += 1
	var mean := total / steps.size()
	print("%s: %d display frames, mean turn %.5f rad, largest %.5f (%.1fx), still frames %d %s" % [
		name, steps.size(), mean, big, big / maxf(mean, 1e-9), still,
		"ok" if mean > 0.0005 and big < mean * 2.5 and still == 0 else "FAIL"])


func _init() -> void:
	await process_frame
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	w._new_vehicle(1, 2600000, 1400000, 0)
	w.set_process(false)
	w.views.kind = Views.EXTERNAL_1
	w.vehicle.throttle = 0x200
	for i in 60:
		w._process(1.0 / 60.0)
	_key(KEY_D, true)
	for i in 30:
		w._process(1.0 / 60.0)
	_judge("external view, turning", _steps(48))
	_key(KEY_D, false)
	# The cockpit, looking round to the left.
	w.views.kind = Views.COCKPIT
	for i in 10:
		w._process(1.0 / 60.0)
	w.views.rotate(0x100)
	_judge("cockpit, looking round", _steps(12))  # (it eases to a stop after)
	print("height blended: prev_altitude kept with the vehicle's (%.0f against %d) %s" % [w.prev_altitude,
		w.vehicle.altitude, "ok" if absf(w.prev_altitude - w.vehicle.altitude) < 2000 else "FAIL"])
	quit()
