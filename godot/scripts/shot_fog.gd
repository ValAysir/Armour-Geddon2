extends SceneTree
## Test (port only): the far view with fog (Display.far_view, Ctrl+F8) against
## the original's view distance. From a fighter in the air over the first
## base: with the far view, objects past the game's own limits are drawn, and
## the farther ones take the backdrop's colour. Screenshots: fog_off_0..3.png,
## fog_on_0..3.png (four directions from just above the base).

func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var saved_far := Display.far_view
	var saved_scale := Display.scale_index
	var saved_ground := Display.ground_texture
	var saved_sky := Display.sky_texture
	Display.set_scale(1)
	Display.set_ground_texture(false)  # the count below is of objects against the plain ground and sky
	Display.set_sky_texture(false)
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_plane(6, 1756823, -2400325 + 8000, 0)
	w.combat.enemy.enabled = false
	w.plane.on_ground = false
	w.plane.y = -40000
	w.plane.engine = true
	w.views.kind = Views.EXTERNAL_1
	var shots := {}
	var sc := WorldMap.GODOT_SCALE
	var eye := Vector3(1756823, 6000, 2400325 - 30000) * Vector3(sc, sc, -sc)
	for on in [false, true]:
		Display.set_far_view(on)
		await _frames(4)
		w.set_process(false)
		for k in 4:
			var yaw := k * PI / 2
			var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.08)
			w.camera.global_transform = Transform3D(b, eye)
			await _frames(3)
			var img := root.get_texture().get_image()
			img.save_png("user://selftest/fog_%s_%d.png" % ["on" if on else "off", k])
			shots[[on, k]] = img
		w.set_process(true)
	# The far view draws more of the world: more pixels that are neither the
	# sky's nor the ground's own colour in the band along the horizon.
	var counts := {false: 0, true: 0}
	for key in shots:
		var img: Image = shots[key]
		var n := 0
		var h := img.get_height()
		for y in range(int(h * 0.36), int(h * 0.45)):
			for x in range(0, img.get_width(), 2):
				var c := img.get_pixel(x, y)
				if not c.is_equal_approx(w._ground_col) and not c.is_equal_approx(w._sky_col):
					n += 1
		counts[key[0]] += n
	print("along the horizon: original distance %d pixels drawn, far view %d %s" % [counts[false], counts[true],
		"ok" if counts[true] > counts[false] * 1.2 else "FAIL"])
	Display.set_far_view(saved_far)
	Display.set_scale(saved_scale)
	Display.set_ground_texture(saved_ground)
	Display.set_sky_texture(saved_sky)
	quit()
