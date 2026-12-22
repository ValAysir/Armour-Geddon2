extends SceneTree
## Port (the modern look): the computer's models (models/enemy_*.gd) in the
## world. Each enemy unit held in front of the camera near base ALPHA; then an
## emplacement from the map with its cupola closed, and with its turret up;
## then the computer's forces let loose for a while against a tank. Prints
## which stand-in each unit got, how many triangles a frame takes and, at the
## end, what came. Screenshots: enemy_<name>.png, enemy_line.png. With the
## argument off: the original look.

const UNITS := {"fighter": -0x120, "bomber": -0x128, "hover": -0x150, "tank": -0x140, "patrol": -0x138, "cruise": 0x1B8}
var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _look(from: Vector3, to: Vector3) -> void:
	var sc := WorldMap.GODOT_SCALE
	w.camera.look_at_from_position(from * sc, to * sc)
	w._draw_combat()
	w._draw_horizon()


func _save(name: String) -> void:
	await _frames(3)
	root.get_texture().get_image().save_png("user://selftest/enemy_%s.png" % name)


func _hold(i: int, type: int, at: Vector3, heading: int) -> Combat.Body:
	var u: Combat.Body = w.combat.units[i]
	u.active = true
	u.state = 21
	w.combat.enemy._shape(u, type)
	u.x = int(at.x)
	u.y = int(-at.y)
	u.z = int(-at.z)
	u.pitch = 0
	u.roll = 0
	u.heading = heading
	w.combat.enemy._set_axes(u)
	return u


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	Display.set_scale(1)
	Display.set_lit(not OS.get_cmdline_user_args().has("off"))
	Game.ensure()
	Game.started = true
	Game.strategy.hour = 10
	Game.strategy.minute = 30
	Game.strategy._set_daylight()
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await _frames(3)
	w.combat.enemy.enabled = false
	w.paused = true
	var ok := true
	var base := Vector3(1756823, 0, -2400325 + 12000)
	var i := 0
	for name in UNITS:
		var ground: bool = name == "tank"
		var at := base + Vector3((i % 3 - 1) * 2300.0, 180.0 if ground else 900.0 + 1100.0 * (i / 3), 0)
		_hold(i, UNITS[name], at, 0x480)
		_look(at + Vector3(-700, 500 if ground else 250, 2300) * (0.4 if name == "cruise" else 1.0), at)
		var mesh: Mesh = w.unit_nodes[i].mesh
		var modern: bool = mesh != null and mesh.surface_get_material(0).has_meta("modern")
		ok = ok and modern == Display.lit
		await _save(name)
		print("%s: shape %d, %s" % [name, w.map.shape_for_type(UNITS[name]), "modern" if modern else "original"])
		i += 1
	_look(base + Vector3(-1500, 1500, 6500), base + Vector3(0, 1100, 0))
	await _save("line")
	for u in w.combat.units:
		u.active = false
	# An emplacement: closed, then its turret up and turned aside.
	for st in w.map.structures:
		if st.shape == 201:
			var at := Vector3(st.x, 300, -st.z)
			_look(at + Vector3(-900, 500, 1300), at)
			await _save("emplacement")
			w.combat._spawn_turret(st, w.combat.player)
			for u in w.combat.units:
				if u.active:
					u.heading = 0x500
					w.combat.enemy._set_axes(u)
			_look(at + Vector3(-900, 500, 1300), at)
			await _save("turret")
			break
	for u in w.combat.units:
		u.active = false
	# The real thing: a parked tank, the directors on.
	w.paused = false
	w._toggle_drive()
	w.strategy = Game.strategy
	w._new_vehicle(1, int(base.x), int(-base.z), 0x100)
	w.combat.enemy.enabled = true
	await _frames(3)
	print("primitives a frame: %d" % Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var seen := {}
	for f in 6000:  # game frames, the world alone
		w.combat.enemy.wave_timer = mini(w.combat.enemy.wave_timer, 40)
		w._world_frame(false, false)
		for u in w.combat.units:
			if u.active:
				seen[w.map.shape_for_type(u.shape_off)] = true
	w._draw_combat()
	var ids := seen.keys()
	ids.sort()
	print("the computer sent shapes %s" % [ids])
	print("enemy models %s" % ["ok" if ok else "FAIL"])
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	quit()
