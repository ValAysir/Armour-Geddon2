extends SceneTree
## Test (port only): the modern look's weapons and explosions (models/weapons.gd,
## scripts/effects.gd, World viewer._effects_frame). A tank and a fighter fire
## every kind of shot and things blow up: each shot has its model, moves between
## game frames and starts one explosion of the right size where the game ends it;
## smoke, trails, wrecks; a crowded battle's particles; and the original look
## as it was. Screenshots: weapons_<name>.png.  Argument: a part's name only.

var w: Node
var bad := 0
const DT := 1.0 / 30.0


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s  %s" % ["ok  " if good else "FAIL", what])


func _run(seconds: float) -> void:
	for i in roundi(seconds / DT):
		if w.plane != null:
			w._fly(DT)
		else:
			w._drive(DT)


func _save(name: String) -> void:
	w._draw_horizon()
	for i in 2:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/weapons_%s.png" % name)


func _time(h: int, m: int) -> void:
	Game.strategy.hour = h
	Game.strategy.minute = m
	Game.strategy._set_daylight()


func _clear() -> void:
	for u in w.combat.units:
		u.active = false
	for s in w.combat.shots:
		s.state = -1


func _tank(design := 0, heading := 0x100) -> void:
	_clear()
	w.plane = null
	w._new_vehicle(design, 1756823 + 60000, 2400325 + 90000, heading)
	w.views.select(Views.EXTERNAL_1)
	_run(0.3)


func _plane(design: int, up := 30000) -> void:
	_clear()
	w._new_plane(design, 1756823, -2400325 + 8000, 0)
	w.plane.on_ground = false
	w.plane.y = -up
	w.plane.engine = true
	w.plane.throttle = 0x400
	w.plane._v = [0, 0, 1400 << 16] if w.plane._v is Array and w.plane._v.size() == 3 else w.plane._v
	w.views.select(Views.EXTERNAL_1)
	_run(0.3)


## A shot record of ours or theirs at a place along the player's axes.
func _shot(i: int, right: int, up: int, ahead: int) -> Combat.Shot:
	var p: Combat.Body = w.combat.player
	var s: Combat.Shot = w.combat.shots[i]
	s.x = p.x + int(p.right.x * right + p.fwd.x * ahead)
	s.z = p.z + int(p.right.z * right + p.fwd.z * ahead)
	s.y = mini(p.y - up, 0) if w.plane != null else -up
	w.combat._copy_axes(s)
	s.owner = p if i < 20 else null
	s.life = 200
	s.vel = Vector3i.ZERO
	return s


func _arm(kind: int) -> bool:
	var p: Combat.Body = w.combat.player
	for i in p.slots.size():
		if p.slots[i][1] == kind and p.slots[i][2] > 0:
			p.sel = i
			return true
	return false


func _boom(kind: int, right: int, ahead: int, up := 0) -> void:
	var s := _shot(5, right, up, ahead)
	w.combat._explode(s, kind)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var only := ""
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			only = a
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	Display.set_scale(4 if only != "" else 1)
	Display.set_lit(true)
	Game.ensure()
	Game.started = true
	_time(10, 30)
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	w.set_process(false)
	w.clock.reset()
	if only in ["", "bomb"]:
		_tank()
		_boom(Combat.S_BOOM_BOMB, 900, 6500)
		_run(DT)
		_say("a bomb's explosion: one, large (%s)" % [w.fx.booms], w.fx.booms.size() == 1 and w.fx.booms[0][1] == Effects.LARGE)
		for k in [0.1, 0.3, 0.6, 1.2, 2.4]:
			while w.fx.now < w.fx.get_meta("t0", w.fx.now) + k and w.fx.has_meta("t0"):
				_run(DT)
			if not w.fx.has_meta("t0"):
				w.fx.set_meta("t0", w.fx.now)
				_run(0.1)
			await _save("bomb_%d" % int(k * 1000))
		_say("the game's explosion is over, nothing more started", w.combat.shots[5].state < 0 and w.fx.booms.size() == 1)
	if only in ["", "night"]:
		_time(23, 0)
		_tank()
		_boom(Combat.S_BOOM_BOMB, 900, 6500)
		_run(0.3)
		await _save("night_bomb")
		_time(10, 30)
	if only in ["", "tank"]:
		_tank(0)
		w.combat.player.gun = -24
		_arm(Combat.W.SHELLS)
		w.combat._player_fire()
		_run(DT * 2)
		await _save("shell_fired")
		w.fx.booms.clear()
		_run(3.0)
		_say("a shell on the ground: one explosion, large (%s)" % [w.fx.booms], w.fx.booms.size() == 1 and w.fx.booms[0][1] == Effects.LARGE)
		_run(3.0)
		w.combat.player.gun = -8
		_arm(Combat.W.LASER)
		w.combat._player_fire()
		_run(DT * 2)
		await _save("laser")
		for i in 6:
			_run(0.1)
			w.combat._player_fire()
		_run(DT)
		await _save("laser_burst")
	if only in ["", "fighter"]:
		_plane(6)
		_arm(Combat.W.ROCKET)
		w.combat._player_fire()
		_run(0.3)
		await _save("rocket_300")
		var moves := []
		var n0: Vector3 = w.shot_nodes[0].position
		for i in 6:
			_run(DT)
			moves.append(w.shot_nodes[0].position.distance_to(n0))
			n0 = w.shot_nodes[0].position
		_say("a rocket moves every display frame: %s" % [moves.map(func(m): return snappedf(m, 0.1))], moves.min() > 1.0 and moves.max() < moves.min() * 1.6)
		_run(0.3)
		await _save("rocket_800")
		w._weapon_view()
		_run(0.1)
		await _save("rocket_camera")
		_plane(6)
		_arm(Combat.W.MISSILE)
		w.combat._player_fire()
		_run(0.5)
		await _save("missile")
		_run(2.0)
		w.decoy_pressed = true
		_run(0.6)
		await _save("flare")
	if only in ["", "enemy"]:
		_plane(6)
		var u: Combat.Body = w.combat.units[0]
		var p: Combat.Body = w.combat.player
		u.active = true
		u.state = 23
		u.hp = 5
		u.home = w.map.structures[0]
		w.combat.enemy._shape(u, -0x120)
		w.combat.enemy._set_axes(u)
		for k in 5:  # its bolts coming at us
			var s := _shot(20 + k, -300 + 60 * k, 200, 2500 + 1700 * k)
			s.state = Combat.S_BOLT
			s.shape_off = -0x68
			s.vel = Vector3i(0, 0, 0)
		u.x = p.x + 1800
		u.y = p.y - 300
		u.z = p.z + 9000
		_run(DT)
		await _save("enemy_bolts")
		w.fx.booms.clear()
		w.combat._destroy_unit(u)
		_run(0.35)
		await _save("kill")
		_run(0.7)
		await _save("kill_falling")
		_say("an enemy killed: an explosion as it is hit (%s)" % [w.fx.booms], w.fx.booms.size() >= 1 and w.fx.booms[0][1] == Effects.MIDDLE)
	if only in ["", "wreck"]:
		_tank(1)
		w.fx.booms.clear()
		w._wreck_start("destroyed")
		_run(0.6)
		await _save("wreck")
		_say("our wreck: it explodes and smokes (%s)" % [w.fx.booms.map(func(b): return b[1])], w.fx.booms.size() >= 1)
		w.wreck = null
	if only in ["", "pods"]:
		_tank(1)
		var st: Strategy = Game.strategy
		var p: Combat.Body = w.combat.player
		for k in 2:
			var pod: Strategy.Pod = st.pods[k]
			pod.state = 0
			pod.x = p.x + int(p.fwd.x * 5000 + p.right.x * (900 - 2600 * k))
			pod.z = p.z + int(p.fwd.z * 5000 + p.right.z * (900 - 2600 * k))
			pod.y = -649
			pod.count = 10 if k == 1 else -1
		var f: Strategy.Pod = st.fuel_pods[0]
		f.state = 0
		f.x = p.x + int(p.fwd.x * 2600 + p.right.x * 1100)
		f.z = p.z + int(p.fwd.z * 2600 + p.right.z * 1100)
		f.y = -98
		w._draw_pods()
		await _save("pods")
		for pod in st.pods + st.fuel_pods:
			pod.state = -1
	if only in ["", "battle"]:
		_tank(0)
		var before: int = w.fx.started
		var worst := 0
		for i in 90:
			if i % 3 == 0:
				_boom([Combat.S_BOOM_BOMB, Combat.S_BOOM_ROCKET, Combat.S_BOOM_LASER][(i / 3) % 3], -3000 + (i * 977) % 6000, 5000 + (i * 1733) % 9000)
				w.fx.trail(self, Vector3(i * 9.0, 20, 0), Effects.ROCKET)
			var t := Time.get_ticks_usec()
			w._draw_combat()
			worst = maxi(worst, Time.get_ticks_usec() - t)
			_run(DT)
		print("      a crowded battle: %d particles in 3 seconds (of %d at once), the slowest frame's script %.1f ms" % [w.fx.started - before, Effects.COUNT, worst / 1000.0])
		await _save("battle")
	if only == "":
		_tank(0)
		Display.set_lit(false)
		_run(DT)
		w._draw_horizon()
		_boom(Combat.S_BOOM_BOMB, 900, 5000)
		var n: int = w.fx.started
		_run(0.4)
		_say("the original look: its own explosion shape, no effects", w.shot_nodes[5].visible and w.fx.started == n)
		await _save("original")
	print("weapons: %d failed" % bad)
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	quit()
