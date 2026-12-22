extends SceneTree
## Test (port only): the targeting display (World viewer._auto_target). A
## fighter with missiles armed and three enemy aircraft ahead, on the radar
## (the third past the missile's reach): white boxes on all three, the one in
## reach nearest the centre green and the game's target;
## the lock diamond green, then red once the game's lock icon arrives; after a
## missile is fired that target stays picked though another is moved to the
## centre, until it leaves the window. Screenshots: lock_green.png,
## lock_red.png.

var w: Node
var period := 0.0
var held := {}  # unit -> offset from the fighter, kept there each frame


func _step(n: int) -> void:
	for i in n:
		var a: Aircraft = w.plane
		var p: Combat.Body = w.combat.player
		for u in held:
			var o: Vector3i = held[u]  # along the fighter's axes (it pitches)
			var at := Vector3(a.x, a.y, a.z) + p.right * o.x + p.down * o.y + p.fwd * o.z
			u.x = int(at.x)
			u.y = int(at.y)
			u.z = int(at.z)
			u.life = 1000
		w._update_panel(0)  # the radar's list, made each display frame
		w._fly(period)


func _colour(c: Cockpit, t) -> String:
	for b in c.target_boxes:
		var on: Array = w._target_on_screen(t)
		if not on.is_empty() and b[0] == on[0]:
			return "white" if b[2] == Cockpit.BOX_WHITE else ("green" if b[2] == Cockpit.BOX_GREEN else "red")
	return "none"


func _shot(name: String) -> void:
	# The picture as stepped: no game frames run while it is drawn.
	Engine.time_scale = 0.0
	w.set_process(true)
	for i in 2:
		await process_frame
	w.set_process(false)
	Engine.time_scale = 1.0
	root.get_texture().get_image().save_png("user://selftest/lock_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	_fresh_plane()
	var a: Aircraft = w.plane
	var p: Combat.Body = w.combat.player
	w.views.kind = Views.COCKPIT
	period = w.clock.PERIOD / w.clock.passes
	w.set_process(false)
	w.clock.reset()
	_step(2)
	var reach: int = w.combat.weapon_reach()
	var cp: Cockpit = w.cockpit
	print("  radar: range step %d, box %s centre %s: reaches about %d ahead" % [cp.range_step, cp.radar_size,
		cp.radar_centre, cp.radar_centre.y << (cp.range_step + 1)])
	# Three enemy aircraft ahead (heading 0 looks along +z).
	var units: Array = []
	for b in w.combat.units:
		if not b.active and units.size() < 3:
			units.append(b)
	var offs := [Vector3i(1000, 0, 22000), Vector3i(9000, -1000, 26000), Vector3i(-15000, 2000, 100000)]
	for i in 3:
		var u: Combat.Body = units[i]
		u.active = true
		u.destroyed = false
		u.state = 23
		u.ammo = 0
		u.hp = 1000
		u.size = 0x800
		u.home = w.map.structures[0]
		held[u] = offs[i]
	_step(1)
	var c: Cockpit = w.cockpit
	print("missile reach %d; boxes %d; near the centre %s, off it %s, past reach %s %s" % [reach, c.target_boxes.size(),
		_colour(c, units[0]), _colour(c, units[1]), _colour(c, units[2]),
		"ok" if c.target_boxes.size() == 3 and _colour(c, units[0]) == "green" and _colour(c, units[1]) == "white"
			and _colour(c, units[2]) == "white" and c.target == units[0] and p.lock == units[0] else "FAIL"])
	print("lock diamond before the lock: %s %s" % ["green" if not c.lock_diamond.is_empty() and c.lock_diamond[1] == Cockpit.BOX_GREEN else str(c.lock_diamond),
		"ok" if not c.lock_diamond.is_empty() and c.lock_diamond[1] == Cockpit.BOX_GREEN else "FAIL"])
	await _shot("green")
	var frames := 0
	for i in 60:
		_step(1)
		frames += 1
		if not c.lock_diamond.is_empty() and c.lock_diamond[1] == Cockpit.BOX_RED:
			break
	print("locked after %d frames: diamond and box red %s %s" % [frames, _colour(c, units[0]) == "red",
		"ok" if _colour(c, units[0]) == "red" and w.combat.lock_flag else "FAIL"])
	await _shot("red")
	w.combat._player_fire()
	var fired := 0
	for s in w.combat.shots:
		if s.state == Combat.S_MISSILE and s.target == units[0]:
			fired += 1
	_step(1)
	# Another enemy dead ahead: the target stays the one fired at.
	held[units[1]] = Vector3i(0, 0, 20000)
	_step(2)
	print("fired at it (%d missile): kept with another at the centre: target %s %s" % [fired,
		"the first" if c.target == units[0] else "changed", "ok" if fired == 1 and c.target == units[0] else "FAIL"])
	# The first goes behind: the picking starts again on the one ahead.
	held[units[0]] = Vector3i(0, 0, -80000)
	_step(2)
	print("the first behind us: target now %s %s" % ["the centre one" if c.target == units[1] else str(c.target),
		"ok" if c.target == units[1] else "FAIL"])
	# Messages (port): our shot put on a unit and the game's hit check run.
	var u: Combat.Body = units[1]
	var msgs := [
		_hit_case(u, Combat.S_MISSILE, 0, 0),  # a missile that destroys it
		_hit_case(u, Combat.S_MISSILE, 0, 2000),  # one that only damages it
		_hit_case(u, Combat.S_MISSILE, -1, 2000),  # one that runs out of time
		_hit_case(u, Combat.S_BOLT, 0, 0)]  # a laser bolt that destroys it
	print("messages: missile kill '%s', missile hit '%s', missile miss '%s', laser kill '%s' %s" % (msgs +
		["ok" if msgs == ["AIRCRAFT DESTROYED", "TARGET HIT", "MISSILE MISSED", "AIRCRAFT DESTROYED"] else "FAIL"]))
	_step(1)
	w._compass_frame()
	var top0: int = int(w.compass.position.y)
	w.cockpit.say(0, "AUTOPILOT LOST".to_ascii_buffer(), 0x14)
	_step(1)
	w._compass_frame()
	var top1: int = int(w.compass.position.y)
	w.cockpit.say(0, PackedByteArray(), -1)
	_step(1)
	w._compass_frame()
	print("compass row %d, with a vehicle message at row %d: %d, after it %d %s" % [top0, w.cockpit.message_at[0].y,
		top1, int(w.compass.position.y), "ok" if top0 == 0 and top1 == Compass.TOP and int(w.compass.position.y) == 0 else "FAIL"])
	await _shot("message")
	quit()


## A fighter flying level at 40000 up with four missiles armed (it noses
## over after a while with nobody at the stick).
func _fresh_plane() -> void:
	w._new_plane(6, 3000000, 1000000, 0)
	w.combat.enemy.enabled = false
	var a: Aircraft = w.plane
	a.on_ground = false
	a.y = -40000
	a.engine = true
	a.throttle = a.throttle_max
	var p: Combat.Body = w.combat.player
	p.slots = [[12, Combat.W.MISSILE, 4, Combat.DESIGNS + 12 * Combat.DESIGN_SIZE + 0x1A, 0]]
	p.sel = 0


## One of our shots of `state` with `dmg` 1 on unit `u` (hit points `hp`),
## at `offset` away along x (-1: no hit, the missile goes out of time
## instead; outside the box, a blast where it is); returns the cockpit's message after the hit check and the
## missile's outcome.
func _hit_case(u: Combat.Body, state: int, offset: int, hp: int) -> String:
	var cb: Combat = w.combat
	var c: Cockpit = w.cockpit
	c.note("", -1)
	held.erase(u)
	u.active = true
	u.state = 23
	u.hp = hp
	var sh: Combat.Shot = cb.shots[0]
	sh.state = state
	sh.owner = cb.player
	sh.target = u if state == Combat.S_MISSILE else null
	sh.dmg = 1
	sh.x = u.x + (0 if offset < 0 else offset)
	sh.y = u.y
	sh.z = u.z
	if state == Combat.S_MISSILE:
		cb._missiles[sh] = [u, false]
	if offset < 0:
		sh.state = Combat.S_SPENT
	else:
		cb._direct_hits()
		if sh.state == state and offset > 0:  # not reached: give it a blast instead
			cb._impact(sh, 0, Combat.S_BOOM_ROCKET)
	cb._missile_outcomes()
	sh.state = -1
	return c.hud_note if c.hud_note_frames >= 0 else ""
