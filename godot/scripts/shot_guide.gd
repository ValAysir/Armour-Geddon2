extends SceneTree
## The pictures of the README's guide (docs/images): the modern look from the
## external view, with none of the original's artwork in it. Slow without a
## graphics card (minutes a picture).
##   godot -s scripts/shot_guide.gd -- [hud | l1 | r1 | plane ...] --game-dir=<folder>
## Saved as user://selftest/guide_<name>.png.

var w: Node


func _want(name: String) -> bool:
	var a := Array(OS.get_cmdline_user_args()).filter(func(x): return not x.begins_with("--"))
	return a.is_empty() or a.has(name)


func _save(name: String) -> void:
	var t := Time.get_ticks_msec()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/guide_%s.png" % name)
	print("%s: %.0f s" % [name, (Time.get_ticks_msec() - t) / 1000.0])


func _unit(i: int, state: int, shape: int, at: Vector3i, heading: int) -> Combat.Body:
	var u: Combat.Body = w.combat.units[i]
	u.active = true
	u.destroyed = false
	u.state = state
	u.ammo = 0
	u.hp = 9
	u.life = 1000
	u.home = w.map.structures[0]
	w.combat.enemy._shape(u, shape)
	u.heading = heading
	w.combat.enemy._set_axes(u)
	u.x = at.x
	u.y = at.y
	u.z = at.z
	w._unit_prev[i] = null
	return u


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	root.size = Vector2i(1280, 800)
	Display.scale_index = 4
	Display.names = true
	Display.compass = true
	Display.set_lit(true)
	Game.ensure()
	Game.started = true
	Game.strategy.hour = 9
	Game.strategy.minute = 30
	Game.strategy._set_daylight()
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	w.set_process(false)
	w.clock.reset()
	var period: float = w.clock.PERIOD / w.clock.passes
	for st in w.map.structures:  # an enemy HQ that can be driven up to
		if st.cls != 29 or st.dead:
			continue
		for u in w.combat.units:
			u.active = false
		w.plane = null
		w._new_vehicle(1, st.x - 1500, st.z - 17000, 0)
		w.views.select(Views.EXTERNAL_1)
		for i in 3:
			w._drive(period)
		if w.wreck == null and w.driving:
			break
		w.wreck = null
		w.driving = true
	var sim = w.vehicle
	var p: Combat.Body = w.combat.player
	p.shields = Combat.SHIELD_MAX * 3 / 4
	p.power = p.power_max / 2
	p.sel = 0
	sim.throttle = 0x200
	w._drive(period)
	_unit(0, 16, -0x140, Vector3i(sim.x + 3000, -200, sim.z + 9500), 0x300)
	_unit(1, 23, -0x120, Vector3i(sim.x - 4500, -4200, sim.z + 15000), 0x500)
	_unit(2, 14, -0x140, Vector3i(sim.x - 36000, -200, sim.z - 16000), 0x100)
	var m = w.combat.shots[21]  # a missile coming in, on the radar
	m.state = Combat.S_MISSILE
	m.x = sim.x + 42000
	m.y = -3000
	m.z = sim.z + 5000
	m.fwd = Vector3(-1, 0, -0.1).normalized()
	w.cockpit.target = w.combat.units[0]
	w._payload_next()
	w._update_panel(sim.throttle)
	w._draw_combat()
	w._draw_horizon()
	if _want("hud"):
		await _save("hud")
	if _want("l1"):
		w.radial.open("CONTROL", w.control_items(true), w.control_icons(true))
		w.radial.pick(Vector2(0.7, -0.7))
		await _save("l1")
	if _want("r1"):
		var st: Strategy = w.strategy
		var was := []
		for k in 5:  # three up, two in the hangar, one place empty
			was.append([st.slots[k].design, st.slots[k].deployed])
			st.slots[k].design = [1, 6, 4, 0, 7][k]
			st.slots[k].deployed = k < 3
		w.radial.open_vehicles(st)
		for k in 5:
			st.slots[k].design = was[k][0]
			st.slots[k].deployed = was[k][1]
		w.radial.pick(Vector2(0.87, -0.5))
		await _save("r1")
	quit()
