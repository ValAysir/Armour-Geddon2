extends SceneTree
## Test: the gameplay pieces of milestone 44 (FORMATS "Fuel dumps", "Weapons
## and the loadout", "Our vehicles running into each other", "Crashes and
## destruction"): driving into a fuel dump, letting a fuel tank go, two of our
## tanks bumping and colliding, a mid-air collision, an aircraft flying into
## scenery, and a bomb press too low still taking the round's mass.

func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/gameplay_%s.png" % name)


func _log_has(s: Strategy, template: int) -> bool:
	for e in s.log_entries:
		var a: int = e[0]
		if a > template and a < template + 8:
			return true
	return false


func _launch(s: Strategy, k: int, design: int, load := []) -> Strategy.VehicleSlot:
	var v: Strategy.VehicleSlot = s.slots[k]
	s.items[design].stock = maxi(s.items[design].stock, 1)
	s.items[design].stock -= 1
	s.place_vehicle(v, design)
	for e in load:
		var i: int = e[0]
		s.items[i].stock = maxi(s.items[i].stock, e[1])
	for j in load.size():
		v.load[j] = load[j]
	s.launch(v, k % 3)
	return v


func _view(slot: int) -> Node:
	Game.launch_slot = slot
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	return w


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy

	# 1. A fuel dump (class 0x1A): the main tank filled, the dump gone.
	var dump: WorldMap.Structure = null
	for st in Game.map.structures:
		if st.cls == 0x1A and not st.dead:
			dump = st
			break
	var a := _launch(s, 0, 1)
	s.ride_up_all()
	var w: Node = await _view(0)
	var v: GroundVehicle = w.vehicle
	w.fuel.fuel = 1000
	w.fuel._sum()
	var before: int = w.fuel.fuel
	v.x = dump.x
	v.z = dump.z
	w._drive(0.1)
	print("fuel dump: fuel %d -> %d of %d, total %d, dump dead %s, shape %d, taken %d, crashes %d" % [
		before, w.fuel.fuel, w.fuel.capacity, w.fuel.total, dump.dead, dump.shape, w.dumps_taken, w.crashes])
	var again := Game.map.entered(dump.x, dump.z, v.altitude, v.radius)
	print("the same place again: entered %s, collides %s" % [again, Game.map.collides(dump.x, dump.z, v.altitude, v.radius)])

	# 2. A fighter lets a fuel tank go (Fatman, design 16).
	a = _launch(s, 0, 6, [[16, 1, 0]])
	s.ride_up_all()
	w = await _view(0)
	var pl: Aircraft = w.plane
	pl.on_ground = false
	pl.y = -40000
	var p: Combat.Body = w.combat.player
	var k := -1
	for i in p.slots.size():
		if p.slots[i][1] == Combat.W.FUEL_TANK:
			k = i
	p.sel = k
	w.combat.sync_air(pl)
	var t0: int = w.fuel.total
	var tank_held: int = w.fuel.tanks.get(p.slots[k][4], -1)
	p.reload = -1
	w.combat._player_fire()
	var shot: Combat.Shot = null
	for sh in w.combat.shots:
		if sh.state == Combat.S_TANK:
			shot = sh
	print("fuel tank let go: entry count %d, total %d -> %d (it held %d), tank in use %d, shot state %d dmg %d" % [
		p.slots[k][2], t0, w.fuel.total, tank_held, w.fuel.tank, shot.state if shot != null else -1, shot.dmg if shot != null else -1])
	var n := 0
	var ys := []
	while shot != null and shot.state == Combat.S_TANK and n < 400:
		w._fly(0.1)
		if n % 20 == 0:
			ys.append(shot.y)
		if n == 6:
			w.views.select(Views.EXTERNAL_2)
			await _shot("fuel_tank")
		n += 1
	print("it fell for %d frames (y %s), then state %d (61 the bomb explosion)" % [n, ys, shot.state if shot != null else -1])

	# 3. Two of our tanks: slowly into the other (a bump), then fast (a collision).
	a = _launch(s, 0, 1)
	var b := _launch(s, 1, 1)
	s.ride_up_all()
	w = await _view(0)
	v = w.vehicle
	var x0 := v.x + 0x6000
	var z0 := v.z
	b.x = x0
	b.z = z0 + 120
	b.sim = null
	var other = s.slot_sim(b, Game.shapes)
	other.x = x0
	other.z = z0 + 120
	v.x = x0
	v.z = z0
	v.heading = 0
	v.engine = true
	v.speed = 0x40
	v.throttle = 0x40
	w._drive(0.1)
	print("slow: bumps %d, wreck %s, our speed %d, size %d" % [w.bumps, w.wreck != null, v.speed, w.combat.player.size])
	v.x = x0
	v.z = z0
	v.speed = 0x400
	v.throttle = 0x400
	w._drive(0.1)
	print("fast (velocity %d,%d): wreck %s state %x, log 'VEHICULAR COLLISION' %s; the other: wreck %s" % [
		v.vel_x, v.vel_z, w.wreck != null, w.wreck.state if w.wreck != null else -1,
		_log_has(s, Wreck.MESSAGES["collision"]), b.wreck != null])
	n = 0
	while current_scene == w and n < 300:
		w._drive(0.1)
		n += 1
		if n % 30 == 0:
			await process_frame
	print("then: back on the screens %s after %d frames" % [current_scene != w, n])

	# 4. A mid-air collision: a fighter into the bomber nobody drives.
	for j in 6:
		if s.slots[j].wreck == null and s.slots[j].design >= 0:
			s.slots[j].design = -1
			s.slots[j].deployed = false
			Game.combat.players[j] = Combat.empty_body()
	a = _launch(s, 0, 6)
	b = _launch(s, 1, 5)
	s.ride_up_all()
	w = await _view(0)
	pl = w.plane
	pl.on_ground = false
	pl.y = -30000
	b.sim = null
	other = s.slot_sim(b, Game.shapes)
	other.on_ground = false
	other.x = pl.x
	other.y = pl.y
	other.z = pl.z + 50
	w._fly(0.1)
	print("mid-air: crashed '%s', wreck state %x (20 spin), log 'MID-AIR COLLISION' %s; the bomber's wreck %s state %x" % [
		w.last_crash, w.wreck.state if w.wreck != null else -1, _log_has(s, Wreck.MESSAGES["mid-air"]),
		b.wreck != null, b.wreck.state if b.wreck != null else -1])
	await _shot("mid_air")

	# 5. A fighter into scenery: "DESTROYED AFTER COLLISION", an explosion.
	var obj := []
	for c in Game.map.scenery_cells:
		for o in Game.map.scenery_cells[c]:
			if Game.exe.s32(Game.shapes[o[0]].addr + 0x22) > 2000 and Game.exe.s16(Game.shapes[o[0]].addr + 0x2E) != 0:
				obj = [c, o]
				break
		if not obj.is_empty():
			break
	a = _launch(s, 2, 6)
	s.ride_up_all()
	w = await _view(2)
	pl = w.plane
	var cell: int = obj[0]
	pl.x = (cell / Game.map.height << 19) + obj[1][1]
	pl.z = (cell % Game.map.height << 19) + obj[1][2]
	pl.on_ground = false
	pl.y = -600
	w._fly(0.1)
	print("into scenery: crashed '%s', wreck state %x (3d explosion), log 'DESTROYED AFTER COLLISION' %s" % [
		w.last_crash, w.wreck.state if w.wreck != null else -1, _log_has(s, Wreck.MESSAGES["after collision"])])
	n = 0
	while current_scene == w and n < 100:
		w._fly(0.1)
		n += 1
		await process_frame
	print("then: back on the screens %s after %d frames" % [current_scene != w, n])

	# 6. A bomb pressed for on the ground: nothing drops, the mass goes down.
	a = _launch(s, 2, 6, [[10, 5, 0]])
	s.ride_up_all()
	w = await _view(2)
	p = w.combat.player
	for i in p.slots.size():
		if p.slots[i][1] == Combat.W.BOMB:
			p.sel = i
	var count: int = p.slots[p.sel][2]
	for i in 3:
		p.reload = -1
		w.combat._player_fire()
	w._fly(0.1)
	print("bomb on the ground x3: count %d -> %d, mass off %d, load weight %d" % [
		count, p.slots[p.sel][2], p.mass_off, w.plane.load_weight])
	quit()
