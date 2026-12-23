extends SceneTree
## Test (port only): the sharp HUD: the radar's kinds of mark (RadarScope), the
## names near the sight (Names, HudKit.labels), the cockpit's glass in the
## modern look. Screenshots, when not --headless: hud2_<name>.png (those named
## after --, or all).

var w: Node
var bad := 0


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _save(name: String) -> void:
	var only := OS.get_cmdline_user_args()  # the pictures wanted: all of them take long here
	if not only.is_empty() and not only.has(name):
		return
	for i in 3:
		await process_frame
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("user://selftest/hud2_%s.png" % name)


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
	return u


func _kinds() -> Dictionary:
	var out := {}
	for c in w.external_hud.scope["contacts"]:
		out[c[0]] = out.get(c[0], 0) + 1
	return out


func _step(n: int) -> void:
	var period: float = w.clock.PERIOD / w.clock.passes
	for i in n:
		if w.plane != null:
			w._fly(period)
		else:
			w._drive(period)
	w._draw_horizon()


## A tank of ours `back` south of the first structure of class `cls`, facing it.
func _by(cls: int, back: int) -> WorldMap.Structure:
	for st in w.map.structures:
		if st.cls == cls and not st.dead:
			for u in w.combat.units:
				u.active = false
			w.plane = null
			w._new_vehicle(1, st.x, st.z - back, 0)
			w.views.select(Views.EXTERNAL_1)
			_step(3)
			if w.wreck != null or not w.driving:  # (in the water)
				w.wreck = null
				w.driving = true
				continue
			return st
	return null


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1280, 800)
	var was: bool = Display.lit
	Display.names = true
	Display.set_lit(false)
	Game.ensure()
	Game.started = true
	Game.strategy.hour = 10
	Game.strategy._set_daylight()
	var exe: AmigaExe = Game.exe
	var wrong := []
	for pair in [[0, "OUR BASE"], [20, "ENEMY FACTORY"], [29, "ENEMY HQ"], [47, "ENEMY LASER TURRET"], [48, "ENEMY VERTICAL MISSILE LAUNCHER"],
			[52, "ENEMY ROCKET TURRET"], [55, "BOOBY TRAP"], [56, ""], [-1, ""]]:
		if Names.by_class(exe, pair[0]) != pair[1]:
			wrong.append([pair, Names.by_class(exe, pair[0])])
	_say("names by class %s" % str(wrong), wrong.is_empty())
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	w.set_process(false)
	w.clock.reset()
	var h = w.external_hud
	var unnamed := {}
	for st in w.map.structures:
		if st.cls >= 0 and w._name_of(st) == "":
			unnamed[st.cls] = unnamed.get(st.cls, 0) + 1
	print("structures without a name, by class: ", unnamed)
	_say("only traps and minefields go unnamed", unnamed.keys().all(func(k): return k in [Names.BOOBY_TRAP, Names.MINEFIELD]))
	var K := RadarScope.Kind
	var hq := _by(29, 26000)
	_step(3)
	var sim = w.vehicle
	_unit(0, 16, -0x140, Vector3i(sim.x + 5000, -200, sim.z + 14000), 0x300)
	_unit(1, 23, -0x120, Vector3i(sim.x - 16000, -5000, sim.z + 26000), 0x500)
	_unit(2, 14, -0x140, Vector3i(sim.x - 9000, -200, sim.z - 6000), 0x100)
	_unit(3, 24, -0x150, Vector3i(sim.x + 14000, -3000, sim.z - 9000), 0x700)
	_unit(4, 23, -0x120, Vector3i(sim.x + 60000, -5000, sim.z + 40000), 0x500)
	var s = w.combat.shots[21]
	s.state = Combat.S_MISSILE
	s.x = sim.x - 5000
	s.y = -1500
	s.z = sim.z + 9000
	s.fwd = Vector3(0.4, 0, -0.9)
	w.cockpit.target = w.combat.units[0]
	w._draw_horizon()
	print("kinds near the HQ: ", _kinds(), "  reach ", h.scope["reach"], " count ", h.scope["count"])
	print("labels: ", h.labels.map(func(l): return l.slice(1)))
	for k in [K.TANK, K.AIRCRAFT, K.HOVER, K.CRUISE, K.MISSILE, K.BASE]:
		_say("radar kind %d there" % k, _kinds().has(k))
	var tank = h.scope["contacts"].filter(func(c): return c[0] == K.TANK)[0]
	_say("the tank ahead and right, ringed as the target: %s" % str(tank), tank[4] and tank[1].x > 0 and tank[1].y > 0)
	_say("five of theirs in reach", h.scope["count"] == 5)
	_say("three names at most, the target's first with its health", h.labels.size() <= 3 and h.labels[0][4] and h.labels[0][5] >= 0.0)
	await _save("ext_hq")
	var names: bool = Display.names
	var strip: bool = Display.compass
	var e := InputEventKey.new()
	e.keycode = KEY_N
	e.shift_pressed = true
	e.pressed = true
	w._unhandled_input(e)
	w._draw_horizon()
	_say("Shift+N: names off, the compass left alone", Display.names != names and h.labels.is_empty() == names and Display.compass == strip)
	w._unhandled_input(e)
	w._draw_horizon()
	_say("and on again", Display.names == names and h.labels.is_empty() != names)
	w.radial.open("CONTROL", w.control_items(true), w.control_icons(true))
	w.radial.chosen = 6
	_say("the L1 menu's last item: %s" % w.radial.items[6], w.radial.items[6] == "NAMES: OFF")
	await _save("radial")
	w.radial.close()
	w.combat.player.scanner = 15
	var blanked := 0
	for i in 40:
		w._radar()
		w._draw_horizon()
		blanked += 1 if h.scope["blank"] else 0
	_say("the scanner hit: blank %d of 40" % blanked, blanked > 20)
	w.combat.player.scanner = 0
	w._radar()
	w._draw_horizon()
	_say("and back", not h.scope["blank"])
	w.combat.shots[21].state = -1
	hq = _by(52, 9000)
	_step(3)
	await _save("ext_turret")
	print("turret labels: ", h.labels.map(func(l): return l.slice(1)))
	hq = _by(0, 9000)
	_step(3)
	await _save("ext_base")
	hq = _by(20, 30000)
	w.combat.player.sel = 0
	_unit(0, 23, -0x140, Vector3i(w.vehicle.x + 300, -200, w.vehicle.z + 22000), 0x300)
	w.cockpit.target = w.combat.units[0]
	_step(2)
	print("the tank after two passes: active %s, state %d, destroyed %s" % [w.combat.units[0].active, w.combat.units[0].state, w.combat.units[0].destroyed])
	await _save("ext_armed")
	# The cockpit: the original's glass, then the sharp one (the modern look's, over the plain world: it is slow here).
	hq = _by(29, 20000)
	_step(3)
	_unit(0, 23, -0x140, Vector3i(w.vehicle.x + 1500, -200, w.vehicle.z + 12000), 0x300)
	w.cockpit.target = w.combat.units[0]
	w.combat.player.sel = 0
	w.views.select(Views.COCKPIT)
	_step(1)
	_say("original look: the glass as it was", not w.cockpit.sharp and w.marks.texts.is_empty())
	await _save("cockpit_old")
	Display.lit = true
	_step(1)
	_say("modern look: drawn sharp, %d texts, %d names" % [w.marks.texts.size(), w.marks.labels.size()], w.cockpit.sharp and w.marks.texts.size() >= 2 and w.marks.labels.size() >= 1)
	Display.lit = false  # (the plain world draws faster here)
	w.glass_shown = true
	_step(1)
	await _save("cockpit_tank")
	Display.lit = true
	w.glass_shown = false
	w._new_plane(6, w.vehicle.x, w.vehicle.z - 9000, 0)
	w.plane.on_ground = false
	w.plane.y = -9000
	w.plane.engine = true
	w.plane.throttle = 0x400
	w.views.select(Views.COCKPIT)
	w.combat._port_message("AIRCRAFT DESTROYED")
	_step(3)
	_say("an aircraft's height tape", not w.marks.tape.is_empty())
	Display.lit = false  # (the plain world draws faster here)
	w.glass_shown = true
	_step(1)
	await _save("cockpit_plane")
	Display.lit = true
	var t0 := Time.get_ticks_usec()
	for i in 200:
		w._radar_contacts()
		w._name_labels(w._in_window, Vector2(160, 54))
	print("radar and names: %d us a display frame, %d structures" % [(Time.get_ticks_usec() - t0) / 200, w.map.structures.size()])
	print("sharp HUD: %d failed" % bad)
	Display.set_lit(was)
	quit()
