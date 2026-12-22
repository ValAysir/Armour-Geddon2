extends SceneTree
## Port (the modern look): the terrain beside the original: a hill near the
## start (the nearest of the big hill shapes, SculptedHills), seen from a tank
## in front of it and from the air, by morning and by evening light; the
## desert floor's relief close by; with the argument near, the rock close up. Screenshots: terrain_<view>_<hhmm>_{off,on}.png.

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _time(h: int, m: int) -> void:
	Game.strategy.hour = h
	Game.strategy.minute = m
	Game.strategy._set_daylight()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	Display.set_scale(1)  # 640 x 400: quicker on a software renderer
	Game.ensure()
	Game.started = true
	# The nearest big hill to the start.
	var at := Vector3(1756823, 0, -2400325)
	var best = null
	var best_d := INF
	for it in Game.map.items:
		var id: int = Game.map.draw_shape(it.shape)
		if id in [132, 133, 134, 136, 140]:
			var d := Vector2(it.pos.x - at.x, -it.pos.z - at.z).length()
			if d < best_d and d > 40000:
				best_d = d
				best = it
	var hill_at: Vector3 = best.pos
	hill_at.z = -hill_at.z  # the map's items are in Godot axes: the game's z the other way
	print("hill shape %d at %s, %d away" % [Game.map.draw_shape(best.shape), hill_at, int(best_d)])
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.strategy = Game.strategy
	# A tank 70,000 units short of the hill, facing it.
	var dir := Vector2(at.x - hill_at.x, at.z - hill_at.z).normalized()
	# (with the argument near: 30,000 short, the rock close up)
	var near := OS.get_cmdline_user_args().has("near")
	var short := 30000.0 if near else 75000.0
	var tx := int(hill_at.x + dir.x * short)
	var tz := int(hill_at.z + dir.y * short)
	var heading := (int(round(atan2(-(hill_at.x - tx), (hill_at.z - tz)) / (TAU / 2048.0)))) & 0x7FF
	w._new_vehicle(0, tx, tz, heading)
	w.combat.enemy.enabled = false
	await _frames(3)
	if OS.get_cmdline_user_args().has("look"):
		Display.set_lit(true)
		w.views.select(Views.EXTERNAL_2)
		for k in 6:
			w.views.zoom(KEY_O)
		for a2 in [0, 0x200, 0x400, 0x600]:
			w.views.direction(a2, true, w._heading())
			await _frames(4)
			root.get_texture().get_image().save_png("user://selftest/terrain_look_%d.png" % a2)
		print("vehicle at %d,%d heading %d; hill %s" % [w.vehicle.x, w.vehicle.z, w.vehicle.heading, hill_at])
		quit()
		return
	if near:
		_time(8, 30)
		w.views.select(Views.COCKPIT)
		for on in [false, true]:
			Display.set_lit(on)
			await _frames(5)
			root.get_texture().get_image().save_png("user://selftest/terrain_near_0830_%s.png" % ["on" if on else "off"])
		Display.set_lit(was)
		Display.set_scale(scale_was)
		Display._save()
		print("terrain shots done")
		quit()
		return
	var only_air := OS.get_cmdline_user_args().has("air")  # a software renderer: the views in two runs
	for hm in ([] if only_air else [[8, 30], [17, 45]]):
		_time(hm[0], hm[1])
		w.views.select(Views.COCKPIT)
		for on in ([false, true] if hm[0] < 12 else []):
			Display.set_lit(on)
			await _frames(5)
			root.get_texture().get_image().save_png("user://selftest/terrain_ground_%02d%02d_%s.png" % [hm[0], hm[1], "on" if on else "off"])
		w.views.select(Views.EXTERNAL_1)
		w.views.zoom(KEY_K)
		for on in [false, true]:
			Display.set_lit(on)
			await _frames(5)
			root.get_texture().get_image().save_png("user://selftest/terrain_close_%02d%02d_%s.png" % [hm[0], hm[1], "on" if on else "off"])
	if not only_air:
		Display.set_lit(was)
		Display.set_scale(scale_was)
		Display._save()
		print("terrain shots done")
		quit()
		return
	# From the air, a fighter over the plain toward the hill.
	_time(10, 0)
	w._new_plane(6, tx, tz, heading)
	w.plane.on_ground = false
	w.plane.y = -60000
	w.plane.engine = true
	w.plane.throttle = w.plane.throttle_max
	await _frames(4)
	w.views.select(Views.COCKPIT)
	for on in [false, true]:
		Display.set_lit(on)
		await _frames(5)
		root.get_texture().get_image().save_png("user://selftest/terrain_air_1000_%s.png" % ["on" if on else "off"])
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	print("terrain shots done")
	quit()
