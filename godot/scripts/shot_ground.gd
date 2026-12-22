extends SceneTree
## Test (port only): the textured ground and sky (Backdrop,
## Display.ground_texture, Ctrl+F7; Display.sky_texture, Ctrl+F6). From a tank's cockpit and from above a fighter, the ground
## below the horizon is textured with the option on (its pixels vary) and
## the game's plain colour with it off; the ground marks (0xEAA4, the blue
## dots) are left out while it is on. From the air the sky above the
## horizon is textured too (no pixels left in the game's plain sky colour),
## and plain with it off. Screenshots: ground_on_tank.png,
## ground_off_tank.png, ground_on_air.png, ground_off_air.png, and
## sky_up.png (looking 25 degrees up at the cloud deck).

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## The spread of the colours in the lower part of the 3D picture (the ground
## in front): the mean distance from their mean, and the share of pixels
## that are exactly the horizon's ground colour.
func _ground_stats(img: Image, y0: float, y1: float, plain_col := Color.BLACK) -> Array:
	if plain_col == Color.BLACK:
		plain_col = w._ground_col
	var cols: Array[Color] = []
	var h := img.get_height()
	for y in range(int(h * y0), int(h * y1), 3):
		for x in range(int(img.get_width() * 0.05), int(img.get_width() * 0.95), 3):
			cols.append(img.get_pixel(x, y))
	var m := Color(0, 0, 0)
	for c in cols:
		m += c
	m /= cols.size()
	var spread := 0.0
	var plain := 0
	for c in cols:
		spread += Vector3(c.r - m.r, c.g - m.g, c.b - m.b).length()
		if c.is_equal_approx(plain_col):
			plain += 1
	return [spread / cols.size(), float(plain) / cols.size()]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var saved := Display.ground_texture
	var saved_sky := Display.sky_texture
	var saved_scale := Display.scale_index
	Display.set_scale(1)
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	var results := {}
	for where in ["tank", "air"]:
		if where == "tank":
			w._new_vehicle(1, 2600000, 1400000, 0)
			w.views.kind = Views.COCKPIT
		else:
			w._new_plane(6, 2600000, 1400000, 0)
			w.plane.on_ground = false
			w.plane.y = -60000
			w.plane.engine = true
			w.views.kind = Views.EXTERNAL_1
		for on in [true, false]:
			Display.set_ground_texture(on)
			Display.set_sky_texture(on)
			await _frames(6)
			var img := root.get_texture().get_image()
			img.save_png("user://selftest/ground_%s_%s.png" % ["on" if on else "off", where])
			# The cockpit's window is the top 109 of 200 rows; under its horizon.
			var st := _ground_stats(img, 0.36, 0.52) if where == "tank" else _ground_stats(img, 0.62, 0.95)
			results[[where, on]] = st + [w.cockpit.ground_dots.size()]
			if where == "air":
				results[["sky", on]] = _ground_stats(img, 0.12, 0.62, w._sky_col)
	for where in ["tank", "air"]:
		var a: Array = results[[where, true]]
		var b: Array = results[[where, false]]
		print("%s: textured spread %.3f, plain %.0f%%, marks %d; off: spread %.3f, plain %.0f%%, marks %d %s" % [
			where, a[0], a[1] * 100, a[2], b[0], b[1] * 100, b[2],
			"ok" if a[1] < 0.05 and a[2] == 0 and b[1] > 0.5 and b[2] > 0 else "FAIL"])
	var a: Array = results[["sky", true]]
	var b: Array = results[["sky", false]]
	print("sky: textured plain %.0f%%; off: plain %.0f%% %s" % [a[1] * 100, b[1] * 100,
		"ok" if a[1] < 0.05 and b[1] > 0.6 else "FAIL"])
	# Looking up at the cloud deck.
	Display.set_sky_texture(true)
	await _frames(2)
	w.set_process(false)
	var cam: Camera3D = w.camera
	var o := cam.global_position
	cam.global_transform = Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, deg_to_rad(25)), o)
	w._draw_horizon()
	await _frames(3)
	var up := root.get_texture().get_image()
	up.save_png("user://selftest/sky_up.png")
	w.set_process(true)
	Display.set_ground_texture(saved)
	Display.set_sky_texture(saved_sky)
	Display.set_scale(saved_scale)
	quit()
