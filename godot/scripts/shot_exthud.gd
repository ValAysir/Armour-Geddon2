extends SceneTree
## Test (port only): the HUD over the external view 1 (key 5, external_hud.gd).
## A fighter with an enemy ahead: the radar lists it, it is picked, boxed where
## it is in this view's picture, a missile locks; the payload list; a target
## out of the picture gets the arrow; a bomber's landing mark; a tank; the
## aiming cross against shots really fired (bolts, rockets, shells). Not
## shown in the cockpit or the other external views. Screenshots:
## exthud_<name>.png.

var w: Node
var ok := true
var period := 0.0
var held := {}


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _say(what: String, good: bool) -> void:
	ok = ok and good
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _save(name: String) -> void:
	await _frames(3)
	root.get_texture().get_image().save_png("user://selftest/exthud_%s.png" % name)


func _unit(i: int, type: int, at: Vector3i) -> Combat.Body:
	var u: Combat.Body = w.combat.units[i]
	u.active = true
	u.destroyed = false
	u.state = 23
	u.ammo = 0
	u.hp = 1000
	u.home = w.map.structures[0]
	w.combat.enemy._shape(u, type)
	u.heading = 0x300
	w.combat.enemy._set_axes(u)
	held[u] = at
	return u


## `n` game frames of the real flight or drive, the enemies kept at their
## places along our own axes.
func _step(n: int) -> void:
	for i in n:
		var sim = w.plane if w.plane != null else w.vehicle
		var p: Combat.Body = w.combat.player
		for u in held:
			var o: Vector3i = held[u]
			var at := Vector3(sim.x, p.y, sim.z) + p.right * o.x + p.down * o.y + p.fwd * o.z
			u.x = int(at.x)
			u.y = int(at.y) if w.plane != null else -200
			u.z = int(at.z)
			u.life = 1000
		if w.plane != null:
			w._fly(period)
		else:
			w._drive(period)
	w._draw_horizon()


func _fresh_plane(design: int, up: int) -> void:
	held.clear()
	for u in w.combat.units:
		u.active = false
	w._new_plane(design, 1756823, -2400325 + 8000, 0)
	w.plane.on_ground = false
	w.plane.y = -up
	w.plane.engine = true
	w.plane.throttle = 0x400
	w.plane._v = [0, 0, 1400 << 16] if w.plane._v is Array and w.plane._v.size() == 3 else w.plane._v
	w.views.select(Views.EXTERNAL_1)


## Fires the armed weapon and follows the shot by the game's own rules: how far
## it passes from the cross's place (game units), or -1 if nothing left.
func _aim_miss() -> float:
	var cb: Combat = w.combat
	var p: Combat.Body = cb.player
	var place: Vector3 = w._aim_place()[0] / WorldMap.GODOT_SCALE
	for s in cb.shots:
		s.state = -1
	cb._player_fire()
	for i in cb.shots.size():
		var s = cb.shots[i]
		if s.state < 0 or not is_same(s.owner, p):
			continue
		var best := INF
		var was := Vector3(s.x, -s.y, -s.z)
		for f in 700:
			var kept: int = s.state
			cb._shot(s, i)
			var now := Vector3(s.x, -s.y, -s.z)
			best = minf(best, place.distance_to(Geometry3D.get_closest_point_to_segment(place, was, now)))
			was = now
			if s.state != kept:
				break
		s.state = -1
		return best
	return -1.0


func _aim_case(what: String, kind: int, gun: int) -> void:
	var p: Combat.Body = w.combat.player
	for i in p.slots.size():
		if p.slots[i][1] == kind:
			p.sel = i
			p.gun = gun
			w._gun_was = gun  # as if it had been there a game frame ago
			w.cockpit.target = null
			var place: Vector3 = w._aim_place()[0] / WorldMap.GODOT_SCALE
			var away := place.distance_to(Vector3(p.x, -p.y, -p.z))
			var miss := _aim_miss()
			_say("aim, %s, gun %d: %d away, the shot passes %d from it" % [what, gun, away, miss], miss >= 0.0 and miss < maxf(120.0, away * 0.015))
			return
	_say("aim, %s: no such weapon here" % what, false)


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
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	period = w.clock.PERIOD / w.clock.passes
	w.set_process(false)
	w.clock.reset()
	_fresh_plane(6, 30000)
	_step(3)
	var p: Combat.Body = w.combat.player
	for k in p.slots.size():
		if p.slots[k][1] == Combat.W.MISSILE:
			p.sel = k
	p.shields = Combat.SHIELD_MAX * 3 / 4
	p.power = p.power_max / 2
	var u := _unit(0, -0x120, Vector3i(3500, -1500, 24000))
	_unit(1, -0x150, Vector3i(-16000, -500, 60000))
	_step(2)  # (the radar lists it, then it is picked)
	var h = w.external_hud
	var c: Cockpit = w.cockpit
	_say("shown in view 5", h.visible)
	_say("radar: %d contacts, %d listed" % [h.scope["contacts"].size(), c.targets.size() - 1], h.scope["contacts"].size() >= 2)
	_say("picked: %s; weapon %s" % [h.target_text, h.weapon], c.target == u and h.weapon != "")
	await _save("fighter")
	var n := 0
	var gaps := []
	while not h.locked and n < 80:
		_step(1)
		n += 1
		if not h.locked and not h.diamond.is_empty() and h.diamond[1] == Cockpit.BOX_GREEN:
			gaps.append(h.diamond[0].distance_to(w._on_screen(w._drawn_pos(u))))
			if n == 3:
				await _save("locking")
	print("the lock's diamond, green, slides onto the target: %s" % [gaps.map(func(g): return roundi(g))])
	_say("it closes in", gaps.size() > 2 and gaps[-1] < gaps[0] * 0.5)
	for i in 2:
		_step(1)
	w._draw_horizon()
	_say("locked: the diamond red and on the target", h.locked and h.diamond.size() == 2 and h.diamond[1] == Cockpit.BOX_RED
		and h.diamond[0].distance_to(w._on_screen(w._drawn_pos(u))) < 1.5)
	_say("locked after %d frames" % n, h.locked)
	var at = w._on_screen(w._godot_pos(u))
	_say("boxes %d, the target's red and on it" % h.boxes.size(), h.boxes.size() == 2 and at != null
		and h.boxes.any(func(b): return b[0].distance_to(at) < 1.5 and b[2] == Cockpit.BOX_RED))
	await _save("locked")
	for k in p.slots.size():
		if p.slots[k][1] == Combat.W.LASER:
			p.sel = k
	_step(2)
	_say("the laser armed: the lead mark for the picked target, no diamond", h.lead.size() == 2 and h.diamond.is_empty())
	w._payload_next()
	w._payload_next()
	w.combat._port_message("AIRCRAFT DESTROYED")
	_step(1)
	await _save("payload")
	_say("payload list: %d lines, note '%s'" % [h.list.size(), h.note], h.list.size() > 0 and h.note != "")
	# The target off to the side, out of the picture.
	c.display = Cockpit.SHOW_TARGET
	held[u] = Vector3i(-30000, 0, -9000)
	_step(1)
	c.target = u
	w._draw_horizon()
	_say("behind: an arrow to the left, no box on it", h.arrow != null and h.arrow.x < -0.5 and not h.boxes.any(func(q): return q[2] != Cockpit.BOX_WHITE))
	await _save("behind")
	for k in [Views.EXTERNAL_2, Views.EXTERNAL_3, Views.COCKPIT]:
		w.views.select(k)
		w._draw_horizon()
		_say("view kind %d: not shown" % k, not h.visible)
	# The bomber's landing mark.
	_fresh_plane(5, 26000)
	_step(3)
	p = w.combat.player
	h = w.external_hud
	for k in p.slots.size():
		if p.slots[k][1] == Combat.W.BOMB:
			p.sel = k
	_step(12)
	await _save("bomber")
	_say("bomber: %s, landing mark at %s" % [h.weapon, h.bomb], h.bomb != null)
	held.clear()
	w.plane = null  # (as _take_slot and _toggle_drive do)
	w._new_vehicle(1, 1756823, 2400325 + 6000, 0x100)
	w.views.select(Views.EXTERNAL_1)
	_step(3)
	p = w.combat.player
	p.sel = 0
	p.shields = Combat.SHIELD_MAX / 5
	_unit(0, -0x140, Vector3i(1800, 0, 22000))
	_unit(1, -0x140, Vector3i(-9000, 0, 45000))
	_step(3)
	await _save("tank")
	_say("tank: %s, reach %d, target '%s', %d boxes" % [h.weapon, w.combat.weapon_reach(), h.target_text, h.boxes.size()], h.visible and h.boxes.size() == 2)
	held.clear()
	for q in w.combat.units:
		q.active = false
	for g in [0, -60, -200]:
		_aim_case("tank's laser", Combat.W.LASER, g)
	var shells := false
	for d in 5:
		w.plane = null
		w._new_vehicle(d, 1756823, 2400325 + 6000, 0x100)
		w.views.select(Views.EXTERNAL_1)
		_step(2)
		if w.combat.player.slots.any(func(e): return e[1] == Combat.W.SHELLS):
			shells = true
			for g in [-20, -100, -250]:
				_aim_case("design %d's shells" % d, Combat.W.SHELLS, g)
			w.combat.player.gun = -20
			_step(1)
			await _save("shells")
			break
	_say("a vehicle with shells tried", shells)
	_fresh_plane(6, 30000)
	_step(3)
	_aim_case("fighter's rocket", Combat.W.ROCKET, 0)
	_aim_case("fighter's laser", Combat.W.LASER, 0)
	_unit(0, -0x120, Vector3i(300, -100, 24000))
	_step(3)
	await _save("aim_on")
	_say("aim on the target: %s" % str(h.aim), h.aim_kind == h.AIM_ON)
	held[w.combat.units[0]] = Vector3i(5000, -2000, 24000)
	_step(2)
	await _save("aim_off")
	_say("aim off it", h.aim != null and h.aim_kind == h.AIM_SHOT)
	print("external HUD %s" % ["ok" if ok else "FAIL"])
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	quit()
