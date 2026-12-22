extends SceneTree
## Test (port only): the lead mark (Combat.lead, World viewer._cockpit_lead and
## the external view 1's). An enemy is put on a crossing course so that a shot
## fired now, straight along the nose or the gun as it is, meets it n frames
## on: the mark must be on the sight (cockpit) and on the cross (external),
## and a shot really fired must be inside its hit box then, while the target
## itself is well away from the sight. Then: no mark where there should be
## none, and the enemies' speed words against how they really move.
## Screenshots: lead_<name>.png.

var w: Node
var bad := 0
var period := 0.0


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s  %s" % ["ok  " if good else "FAIL", what])


func _save(name: String) -> void:
	# The view laid out and drawn as stepped: no game frames run meanwhile.
	Engine.time_scale = 0.0
	await process_frame  # (from the next frame on)
	w.clock.reset()
	w.set_process(true)
	for i in 3:
		await process_frame
	w.set_process(false)
	Engine.time_scale = 1.0
	root.get_texture().get_image().save_png("user://selftest/lead_%s.png" % name)


func _step(n: int) -> void:
	for i in n:
		if w.plane != null:
			w._fly(period)
		else:
			w._drive(period)


func _clear() -> void:
	for u in w.combat.units:
		u.active = false
	for s in w.combat.shots:
		s.state = -1


func _unit(type: int) -> Combat.Body:
	var u: Combat.Body = w.combat.units[0]
	u.active = true
	u.destroyed = false
	u.state = 23
	u.ammo = 0
	u.hp = 1000
	u.life = 1000
	u.home = w.map.structures[0]
	w.combat.enemy._shape(u, type)
	w.combat.enemy._set_axes(u)
	return u


func _look(view: int) -> void:
	w.views.select(view)
	w.cockpit.target = w.combat.units[0]
	w._sticky = w.combat.units[0]
	w._auto_target()
	w._sight()
	w._draw_horizon()


func _case(what: String, kind: int, n: int, vel: Vector3i, type: int, picture := "") -> void:
	_clear()
	var cb: Combat = w.combat
	var p: Combat.Body = cb.player
	p.sel = -1
	for i in p.slots.size():
		if p.slots[i][1] == kind:
			p.sel = i
	if p.sel < 0:
		_say("%s: no such weapon here" % what, false)
		return
	var way := cb.shot_travel()
	n = mini(n, way.size() - 1)
	var u := _unit(type)
	var axis: Vector3 = p.fwd if p.aircraft else cb._axes(p.gun, p.heading, 0)[2]
	var m := p.muzzle
	var hit := Vector3(p.x, p.y, p.z) + p.right * m.x + p.down * m.y + p.fwd * m.z + axis * way[n] + Vector3(0, cb.shot_drop(n), 0)
	u.vel = vel
	u.x = int(hit.x) - vel.x * n
	u.y = int(hit.y) - vel.y * n
	u.z = int(hit.z) - vel.z * n
	u.heading = int(atan2(-vel.x, vel.z) * 1024 / PI) & 0x7FF
	cb.enemy._set_axes(u)
	_look(Views.COCKPIT)
	var l: Array = w.cockpit.lead_mark
	_say("%s, %d frames on, %d away: cockpit mark %s, target at %s" % [what, n, int(hit.distance_to(Vector3(p.x, p.y, p.z))), l.slice(0, 2), l[2] if l.size() > 2 else null],
		not l.is_empty() and l[1])
	if picture != "":
		await _save(picture + "_cockpit")
	_look(Views.EXTERNAL_1)
	var h = w.external_hud
	_say("%s: external mark %s, cross %s" % [what, h.lead, h.aim], h.lead.size() == 2 and h.aim_kind == h.AIM_ON)
	if picture != "":
		await _save(picture + "_external")
	if picture != "":  # off it: the mark in amber, where to bring the sight
		var kept := Vector3i(u.x, u.y, u.z)
		var aside := hit.distance_to(Vector3(p.x, p.y, p.z)) * 0.15
		u.x += int(p.right.x * aside)
		u.z += int(p.right.z * aside)
		u.y -= int(aside * 0.4)
		_look(Views.COCKPIT)
		_say("%s: the sight's picture not stretched" % what, w.sight_rect.size == Vector2(320, Cockpit.WINDOW_H))
		_say("%s, sight off it: not on" % what, not w.cockpit.lead_mark.is_empty() and not w.cockpit.lead_mark[1])
		await _save(picture + "_off_cockpit")
		_look(Views.EXTERNAL_1)
		_say("%s, cross off it: not on" % what, h.lead.size() == 2 and h.aim_kind == h.AIM_SHOT)
		await _save(picture + "_off_external")
		u.x = kept.x
		u.y = kept.y
		u.z = kept.z
	cb._player_fire()
	var got := false
	for i in cb.shots.size():
		var s = cb.shots[i]
		if s.state < 0 or not is_same(s.owner, p):
			continue
		var best := 1 << 30
		for f in n + 3:
			u.x += u.vel.x
			u.y += u.vel.y
			u.z += u.vel.z
			cb._shot(s, i)
			best = mini(best, maxi(absi(s.x - u.x), maxi(absi(s.y - u.y), absi(s.z - u.z))))
			if s.state < 0 or s.state >= Combat.LIVE_LIMIT:
				break
		got = best < u.size
		_say("%s: the shot comes within %d of it (hit box %d); it had moved %d" % [what, best, u.size, int(Vector3(vel).length() * n)], got)
		break
	if not got:
		_say("%s: fired" % what, false)


func _plane(design: int) -> void:
	_clear()
	w._new_plane(design, 1756823, -2400325 + 8000, 0)
	w.plane.on_ground = false
	w.plane.y = -30000
	w.plane.engine = true
	w.plane.throttle = 0x400
	w.plane._v = [0, 0, 1400 << 16] if w.plane._v is Array and w.plane._v.size() == 3 else w.plane._v
	_step(3)


func _car(design: int, gun: int) -> void:
	_clear()
	w.plane = null
	w._new_vehicle(design, 1756823, 2400325 + 6000, 0x100)
	_step(3)
	w.combat.player.gun = gun
	w._gun_was = gun  # as if it had been there a game frame ago


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	Display.set_scale(2)
	Display.set_lit(true)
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
	_plane(6)
	await _case("fighter's laser", Combat.W.LASER, 8, Vector3i(900, 0, 300), -0x120, "laser")
	await _case("fighter's rocket", Combat.W.ROCKET, 14, Vector3i(-700, 100, 500), -0x120, "rocket")
	await _case("fighter's rocket, far", Combat.W.ROCKET, 45, Vector3i(-300, 0, 900), -0x120)
	_look(Views.COCKPIT)
	w.views.look = 0x200
	w._auto_target()
	_say("looking to the side: no mark", w.cockpit.lead_mark.is_empty())
	w.views.look = 0
	for i in w.combat.player.slots.size():
		if w.combat.player.slots[i][1] == Combat.W.MISSILE:
			w.combat.player.sel = i
	w._auto_target()
	_say("a missile armed: no mark", w.cockpit.lead_mark.is_empty())
	for d in 9:
		if w.combat.LOADOUTS[d].has(21):
			if d < 5:
				_car(d, 0)
			else:
				_plane(d)
			await _case("design %d's mini rocket" % d, Combat.W.MINI_ROCKET, 25, Vector3i(250, 0, 250), -0x140)
			break
	_car(1, -12)
	await _case("light tank's laser", Combat.W.LASER, 6, Vector3i(350, 0, 0), -0x140, "tank_laser")
	for d in 5:
		_car(d, -24)
		if w.combat.player.slots.any(func(e): return e[1] == Combat.W.SHELLS):
			await _case("design %d's shells at a tank" % d, Combat.W.SHELLS, 25, Vector3i(-300, 0, 200), -0x140, "shells")
			w.combat.player.gun = -120
			w._gun_was = -120
			await _case("design %d's shells at an aircraft" % d, Combat.W.SHELLS, 30, Vector3i(500, 0, 300), -0x120, "shells_air")
			break
	# Too far, and something of ours.
	_look(Views.EXTERNAL_1)
	w.combat.units[0].z += 3000000
	_say("out of reach: no mark", w._lead().is_empty())
	# The speed words are how they move (aircraft, hover, tank, patrol states).
	for e in [[23, -0x120], [21, -0x150], [14, -0x140], [16, -0x140], [17, -0x140]]:
		var u := _unit(e[1])
		var p: Combat.Body = w.combat.player
		u.state = e[0]
		u.hp = 9 if e[0] == 21 else 1000  # (or it turns for home)
		u.ammo = -1
		u.x = p.x + 90000
		u.z = p.z + 120000
		u.y = -9000 if e[0] >= 21 else -200
		u.speed = 0x190
		u.speed_max = 0x3E8
		u.target = p
		var off := 0
		var moved := 0
		for f in 20:
			var a := Vector3i(u.x, u.y, u.z)
			w.combat.enemy.unit(u)
			if not u.active or u.state != e[0]:
				break
			var d := Vector3i(u.x, u.y, u.z) - a
			moved += absi(d.x) + absi(d.z)
			off = maxi(off, maxi(absi(d.x - u.vel.x), absi(d.z - u.vel.z)))
		_say("state %d: moved %d, off its speed words by %d at most" % [e[0], moved, off], off <= 1 and moved > 0)
	print("lead mark: %d failed" % bad)
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	quit()
