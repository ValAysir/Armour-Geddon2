extends SceneTree
## Test: system damage (0x19AC6, table 0x19B1A). Each of the 16 cases on a
## driven tank; a hit through the shields (log, shields, screen shake); the
## engine limit on the throttle; Help limited by the power generator; the
## fuel leak in the burn; the steering's pull and wander; the scanner going
## blank; the hardpoint classes (weapons halved, night sight and cloaker
## destroyed and switched off, mini missiles leaking, the recycle pod
## untouched); an undriven vehicle's damage reaching its sim.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 2:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/damage_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var c: Combat = Game.combat
	for k in 2:
		s.items[1].stock = maxi(s.items[1].stock, 1)
		s.items[1].stock -= 1
		s.place_vehicle(s.slots[k], 1)
	# Tank 0: shells, a night sight, a cloaker, a recycle pod, mini missiles.
	s.slots[0].load = [[15, 20, 0], [14, 1, 0], [19, 1, 0], [20, 1, 0], [22, 4, 0], [-1, 0, 0], [-1, 0, 0], [-1, 0, 0]]
	print("launch: %s %s" % [s.launch(s.slots[0], 0), s.launch(s.slots[1], 1)])
	s.ride_up_all()  # off the lifts
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.set_process(false)
	c.enemy.enabled = false
	w._drive(0.1)
	var p: Combat.Body = c.player
	# Each case by its random word (& 0x3C).
	for case in 16:
		var b := c.new_body(1, s.slots[0].load)
		b.z = 0
		c._system_hit(b, case << 2)
		var what := []
		if b.throttle_max != 0x400: what.append("engine limit 0x%x" % b.throttle_max)
		if b.leak != 0: what.append("leak 0x%x" % b.leak)
		if b.scanner != 0: what.append("scanner %d" % b.scanner)
		if b.power_max != Combat.POWER_MAX: what.append("power max 0x%x" % b.power_max)
		if b.bias != [0, 0]: what.append("steering pull %s" % str(b.bias))
		var hp := []
		for e in b.slots:
			if e[5] or e[6]:
				hp.append("item %d count %d%s" % [e[0], e[2], " destroyed" if e[6] else " damaged"])
		if not hp.is_empty(): what.append("hardpoint: " + ", ".join(hp))
		print("case %2d: %s" % [case, ", ".join(what) if not what.is_empty() else "nothing"])
	# Repeated hits: the engine dies after 8, the generator after 5, the pulls grow.
	var b2 := c.new_body(1, null)
	for i in 9:
		c._system_hit(b2, 0)
	for i in 5:
		c._system_hit(b2, 3 << 2)
	c._system_hit(b2, (7 << 2) | 0x80)
	c._system_hit(b2, 7 << 2)
	c._system_hit(b2, 8 << 2)
	c._system_hit(b2, 8 << 2)
	print("9 engine hits: limit 0x%x dead %s; 5 generator hits: max 0x%x dead %s; pulls %s" % [
		b2.throttle_max, b2.engine_dead, b2.power_max, b2.power_dead, str(b2.bias)])
	# Hardpoints in turn from z & 7: the shells halve 20 -> 10 -> 5 -> 2 -> 1 -> 0.
	var b3 := c.new_body(1, s.slots[0].load)
	b3.z = 0
	var seq := []
	for i in 6:
		c._hardpoint_hit(b3)
		seq.append(b3.slots[0][2])
	print("shells hit six times from hardpoint 0: %s, destroyed %s" % [str(seq), b3.slots[0][6]])
	print("the sixth went on to the next hardpoint with something: night sight %s" % str(b3.slots[1].slice(5)))
	b3 = c.new_body(1, s.slots[0].load)
	b3.z = 1
	c._hardpoint_hit(b3)
	b3.z = 2
	b3.cloaked = true
	c._hardpoint_hit(b3)
	b3.z = 3
	c._hardpoint_hit(b3)
	b3.z = 4
	c._hardpoint_hit(b3)
	print("z 1 night sight %s, z 2 cloaker %s (cloaked %s), z 3 recycle pod %s, z 4 mini missiles %s leak 0x%x" % [
		str(b3.slots[1].slice(5)), str(b3.slots[2].slice(5)), b3.cloaked, str(b3.slots[3].slice(5)),
		str(b3.slots[4].slice(5)), b3.leak])
	b3.z = 0
	c._hardpoint_hit(b3)
	print("all of them done for, from 0 it goes on to the next with something: mini missiles count %d" % b3.slots[4][2])
	# A damaging hit on the driven tank through _hurt_player.
	p.shields = 0
	var log0: int = s.log_entries.size()
	c._hurt_player(p, 0x200)
	print("hit through the shields: hull 0x%x, systems hit %d, shields %d, log %s, message '%s', judder %d" % [
		p.hull, p.systems_hit, p.shields, "0x%x" % s.log_entries[-1][0] if s.log_entries.size() > log0 else "-",
		s.messages[-1], c.judder])
	var offsets := []
	for i in 18:
		w._judder(0.02)
		offsets.append(int(w._layer.offset.x))
	print("screen offset per blank: %s" % str(offsets))
	# The engine limit on the driven tank.
	var v: GroundVehicle = w.vehicle
	p.throttle_max = 0x100
	v.engine = true
	v.throttle = 0x300
	w._drive(0.1)
	print("engine limited to 0x100: throttle 0x%x" % v.throttle)
	p.throttle_max = 0x400
	# Help: power up to the generator's limit.
	p.power_max = 0x10
	p.power = 0
	for i in 8:
		_key(w, KEY_INSERT)
	print("generator max 0x10: power after 8 x Help = 0x%x" % p.power)
	p.power = 0
	p.power_max = Combat.POWER_MAX
	# The leak in the burn.
	v.throttle = 0
	v.speed = 0
	v.engine = false
	var f: Fuel = w.fuel
	var was := f.fuel
	w._drive(0.1)
	var no_leak := was - f.fuel
	p.leak = 0x15E * 3
	was = f.fuel
	w._drive(0.1)
	print("standing, engine off: fuel a frame %d without a leak, %d with 3 hits on the fuel system" % [no_leak, was - f.fuel])
	p.leak = 0
	# The steering: a small pull settles, a big one wanders.
	p.bias = [-6, 0]
	p.drift = [0, 0]
	var xs := []
	for i in 9:
		xs.append(c.steer(p, 0, 0).x)
	p.bias = [0x30, 0]
	p.drift = [0, 0]
	p.drift_to = [0, 0]
	var wander := []
	for i in 60:
		wander.append(c.steer(p, 0, 0).x)
	print("steering pull -6 from straight: %s" % str(xs))
	print("steering pull 0x30, the stick's offset over 60 frames: min %d max %d (last %s)" % [wander.min(), wander.max(), str(wander.slice(50))])
	p.bias = [0, 0]
	p.drift = [0, 0]
	# The scanner: blank how often?
	var blank := [0, 0, 0, 0]
	for n in 4:
		p.scanner = n + 1 if n > 0 else 1
		for i in 200:
			if p.scanner > 0 and (c._rand() & 0xF) < ((p.scanner << 2) & 0xFF):
				blank[n] += 1
	print("scanner hits 1..4: blank in %s of 200 frames" % str(blank))
	p.scanner = 0
	# Night sight and cloaker destroyed on the driven tank: they will not come on.
	var es: Array = w._entries()
	for e in p.slots:
		if e[0] == 14 or e[0] == 19:
			e[5] = true
			e[6] = true
	w._armed[1] = true
	w.cockpit.highlight = 2
	w._payload_select()
	print("destroyed night sight armed flag set: night sight on %s; cloaker after use: cloaked %s" % [w._night_sight(), p.cloaked])
	# The undriven tank's damage reaches its sim.
	var b1: Combat.Body = c.players[1]
	b1.throttle_max = 0x80
	b1.leak = 0x15E
	w._drive(0.1)
	print("undriven tank: its sim's throttle limit 0x%x, its fuel's leak 0x%x" % [s.slots[1].sim.throttle_max, s.slots[1].fuel.leak])
	# A screenshot mid-judder.
	c.judder = Combat.JUDDER_FRAMES
	w._judder(0.02 * 2)
	await _shot("judder")
	quit()
