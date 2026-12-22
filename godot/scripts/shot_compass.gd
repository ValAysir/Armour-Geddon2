extends SceneTree
## Test (port only): the compass strip (Compass, N). Facing north and east it
## reads 0 and 90 degrees; an enemy unit straight ahead shows as a marker at
## the strip's centre and gets the brackets; N hides the strip and shows it
## again. Screenshots: compass_cockpit.png, compass_outside.png.

func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(w: Node, k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	w._unhandled_input(e)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var saved := Display.compass
	Display.compass = true
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_vehicle(0, 1756823, -2400325 + 8000, 0)
	w.combat.enemy.enabled = false
	w.views.kind = Views.EXTERNAL_1
	await _frames(3)
	w.set_process(false)
	var sc := WorldMap.GODOT_SCALE
	var eye := Vector3(1756823, 3000, 2400325 - 40000)
	var at := Vector3(eye.x, eye.y, -eye.z) * sc
	var c: Compass = w.compass
	var reads := []
	for yaw in [0.0, -PI / 2]:  # Godot's -z is north; turning right by 90 degrees faces east
		w.camera.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
		await _frames(2)
		reads.append(c.bearing)
	print("bearing facing north %.1f, east %.1f %s" % [reads[0], reads[1],
		"ok" if absf(reads[0]) < 1.0 and absf(reads[1] - 90.0) < 1.0 else "FAIL"])
	# An enemy unit 200,000 north of the eye, which faces north again.
	var u: Combat.Body = null
	for b in w.combat.units:
		if not b.active:
			u = b
			break
	u.active = true
	u.destroyed = false
	u.x = int(eye.x)
	u.z = int(eye.z) + 200000
	w.camera.global_transform = Transform3D(Basis.IDENTITY, at)
	await _frames(2)
	var found := false
	for m in c.markers:
		if m[2] == Compass.Kind.ENEMY and absf(c.strip_x(m[0]) - Compass.WIDTH * 0.5) < 1.0:
			found = true
	print("enemy ahead at the strip's centre: %s (%d markers) %s" % [found, c.markers.size(), "ok" if found else "FAIL"])
	root.get_texture().get_image().save_png("user://selftest/compass_outside.png")
	# Facing north-east: N falls left of the centre, clear of the marker.
	w.camera.global_transform = Transform3D(Basis(Vector3.UP, -PI / 4), at)
	await _frames(2)
	var img := root.get_texture().get_image()
	var k := float(img.get_width()) / 320.0
	var nx := (320 - Compass.WIDTH) / 2 + c.strip_x(0.0)
	var lit := 0
	for y in range(int((Compass.TOP + 2) * k), int((Compass.TOP + 7) * k)):
		for x in range(int((nx - 3) * k), int((nx + 3) * k)):
			var px := img.get_pixel(x, y)
			if px.r > 0.8 and px.g < 0.5:
				lit += 1
	print("the N in the HUD colour at bearing 0: %d pixels %s" % [lit, "ok" if lit > 4 else "FAIL"])
	img.save_png("user://selftest/compass_northeast.png")
	_key(w, KEY_N)
	await _frames(2)
	var hidden: bool = not c.visible
	_key(w, KEY_N)
	await _frames(2)
	print("N hides and shows it: %s %s" % [hidden and c.visible, "ok" if hidden and c.visible else "FAIL"])
	w.views.kind = Views.COCKPIT
	w.set_process(true)
	await _frames(4)
	root.get_texture().get_image().save_png("user://selftest/compass_cockpit.png")
	Display.compass = saved
	quit()
