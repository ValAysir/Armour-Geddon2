extends SceneTree
## Port (the modern look): the buildings (models/buildings.gd, World viewer's
## _split_buildings) in the world: base ALPHA (ours, blue), the enemy complex
## with the most round it (red), the same captured, then worn down and partly
## destroyed; the watch from a control tower. Checks that every structure is
## drawn once, in its side's colours, through all of it; prints the triangles
## a frame and how long the models take to make. Screenshots: site_<name>.png.

var w: Node
var ok := true


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _look(from: Vector3, to: Vector3) -> void:
	var sc := WorldMap.GODOT_SCALE
	w.camera.look_at_from_position(from * sc, to * sc)
	w._draw_reshaped()
	w._draw_horizon()


func _save(name: String) -> void:
	await _frames(3)
	print("%s: %d primitives, %d draws" % [name, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	root.get_texture().get_image().save_png("user://selftest/site_%s.png" % name)


## Every structure drawn once, and in the right colours.
func _check(tag: String) -> void:
	var want := {}
	for st in w.map.structures:
		if st.shape >= 0 and st.cls != -1:
			var key: int = st.shape * 4 + w.Buildings.side_of(st.cls)
			want[key] = want.get(key, 0) + 1
	var have := {}
	for key in w._bld_nodes:
		for n in w._bld_nodes[key]:
			if n.visible:
				have[key] = have.get(key, 0) + n.multimesh.instance_count
	var same: bool = want == have
	ok = ok and same
	var sides := [0, 0, 0]
	for key in have:
		sides[key % 4] += have[key]
	print("%s: ours %d, theirs %d, nobody's %d, all drawn once %s" % [tag, sides[0], sides[1], sides[2], "ok" if same else "FAIL"])


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	Display.set_scale(1)
	Display.set_lit(true)
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	s.hour = 10
	s.minute = 30
	s._set_daylight()
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await _frames(3)
	w.combat.enemy.enabled = false
	w.paused = true
	var t := Time.get_ticks_msec()
	var tris := 0
	for id in w.Buildings.SHAPES:
		for far in [false, true]:
			tris += w.Buildings.build(id, 1, far).surface_get_array_len(0) / 3
	print("all the models of one side: %d triangles in %d ms" % [tris, Time.get_ticks_msec() - t])
	var base: WorldMap.Structure = s.bases[0]
	var at := Vector3(base.x, 1500, -base.z)
	_look(at + Vector3(-9000, 5500, 15000), at)
	await _save("base")
	_check("start")
	# The complex with the most round it.
	var hq: WorldMap.Structure = null
	var best := -1
	for st in w.map.structures:
		if st.cls == 29:
			var n := 0
			for o in w.map.structures:
				if o.cell == st.cell and absi(o.x - st.x) < 45000 and absi(o.z - st.z) < 45000:
					n += 1
			if n > best:
				best = n
				hq = st
	var mid := Vector3.ZERO
	var near := []
	for o in w.map.structures:
		if o.cell == hq.cell and absi(o.x - hq.x) < 45000 and absi(o.z - hq.z) < 45000:
			near.append(o)
			mid += Vector3(o.x, 0, -o.z)
	mid /= near.size()
	var far_at := mid + Vector3(-22000, 13000, 40000)
	_look(far_at, mid)
	await _save("enemy")
	_look(Vector3(hq.x - 6500, 3200, -hq.z + 9500), Vector3(hq.x, 500, -hq.z))
	await _save("enemy_close")
	s.hour = 23
	s._set_daylight()
	w._daylight()
	_look(far_at.lerp(mid, 0.3), mid)
	await _save("night")
	s.hour = 10
	s._set_daylight()
	w._daylight()
	s.capture_complex(hq)
	_look(Vector3(hq.x - 6500, 3200, -hq.z + 9500), Vector3(hq.x, 500, -hq.z))
	await _save("captured_close")
	_look(far_at, mid)
	await _save("captured")
	_check("captured")
	# Worn down, some of it gone.
	for i in near.size():
		var o: WorldMap.Structure = near[i]
		if o.health_max >= 8:
			o.health = -1 if i % 3 == 2 else 4
			w.map.reshape(o)
	_look(far_at, mid)
	await _save("damaged")
	_check("damaged")
	# From the tower, over the base.
	var eye := Vector3(base.x, 3584, -base.z)
	_look(eye, eye + Vector3(4000, -900, 9000))
	await _save("from_tower")
	Display.set_lit(false)
	w._draw_horizon()
	w._daylight()
	_look(at + Vector3(-9000, 5500, 15000), at)
	await _frames(3)
	print("original look again: %d buildings of the modern one left %s" % [w._bld.size(), "ok" if w._bld.is_empty() else "FAIL"])
	ok = ok and w._bld.is_empty()
	print("buildings %s" % ["ok" if ok else "FAIL"])
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	quit()
