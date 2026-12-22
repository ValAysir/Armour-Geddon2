extends SceneTree
## Test: the remaining ways to lose a vehicle (FORMATS "Crashes and
## destruction"): destroyed on its lift (state 0x3F, taken down and recycled),
## a tank stopping in a river ("DESTROYED IN WATER"), a fighter on the ground
## in water ("HAS SUNK", then the crash landing's slide), a booby trap (class
## 55: thrown up, "THAT GUYS OUT OF HERE", then an explosion), and a tank
## nobody drives stopping in a river.

func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/crashes_%s.png" % name)


## The middle of a river rectangle (surface type 0) far from the bases.
func _water(map: WorldMap) -> Vector2i:
	for c in map.surface_areas:
		for ar in map.surface_areas[c]:
			if ar[0] == 0 and ar[1] - ar[3] > 0x1000 and ar[2] - ar[4] > 0x1000:
				var cx: int = c / map.height
				var cz: int = c % map.height
				var x: int = (cx << 19) + (ar[1] + ar[3]) / 2
				var z: int = (cz << 19) + (ar[2] + ar[4]) / 2
				if map.surface_at(x, z) == 0:
					return Vector2i(x, z)
	return Vector2i(-1, -1)


func _log_has(s: Strategy, template: int) -> bool:
	for e in s.log_entries:
		var a: int = e[0]
		if a > template and a < template + 8:
			return true
	return false


func _launch(s: Strategy, k: int, design: int) -> Strategy.VehicleSlot:
	var v: Strategy.VehicleSlot = s.slots[k]
	s.items[design].stock = maxi(s.items[design].stock, 1)
	s.items[design].stock -= 1
	s.place_vehicle(v, design)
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
	var water := _water(Game.map)
	print("a river at %s (surface %d)" % [water, Game.map.surface_at(water.x, water.y)])

	# 1. Destroyed on the lift while it brings the tank up.
	var a := _launch(s, 0, 1)
	a.load[0] = [15, 4, 0]
	var w: Node = await _view(0)
	for i in 25:
		w._drive(0.1)
	var k := s.lift_for(0)
	var mine_before: int = Array(s.recycle_mine.stock).reduce(func(t, x): return t + x, 0) if s.recycle_mine != null else -1
	print("riding up: lift state %d y %d, slot lift %d" % [s.lift_states[k].state, s.lift_states[k].y, a.lift])
	w.combat.player.destroyed = true
	w._drive(0.1)
	print("destroyed on the lift: dead_in_lift %s, wreck %s, log 'DESTROYED IN LIFT' %s, lift state %d" % [
		a.dead_in_lift, w.wreck != null, _log_has(s, Wreck.MESSAGES["lift"]), s.lift_states[k].state])
	var n := 0
	while current_scene == w and n < 80:
		w._drive(0.1)
		n += 1
		await process_frame
	var mine_after: int = Array(s.recycle_mine.stock).reduce(func(t, x): return t + x, 0) if s.recycle_mine != null else -1
	print("after %d frames: back on the screens %s; slot 1 design %d; log 'RETRIEVED AND RECYCLED' %s; the recycling mine +%d" % [
		n, current_scene != w, a.design, _log_has(s, Strategy.LOG_RECYCLED), mine_after - mine_before])

	# 2. A tank stopping in the river.
	a = _launch(s, 0, 1)
	s.ride_up_all()
	w = await _view(0)
	var v: GroundVehicle = w.vehicle
	v.x = water.x
	v.z = water.y
	v.engine = true
	v.throttle = 0x60
	v.speed = 0x60
	var speeds := []
	n = 0
	while w.wreck == null and n < 400:
		w._drive(0.1)
		if n % 4 == 0:
			speeds.append(v.speed)
		n += 1
	print("in the river: speed %s, lost after %d frames, wreck state %x, explosions to come %d, log 'DESTROYED IN WATER' %s" % [
		speeds, n, w.wreck.state if w.wreck != null else -1, w.wreck._pending if w.wreck != null else -1,
		_log_has(s, Wreck.MESSAGES["water"])])
	n = 0
	while current_scene == w and n < 60:
		w._drive(0.1)
		n += 1
		await process_frame
	print("then: back on the screens %s, slot 1 design %d" % [current_scene != w, a.design])

	# 3. A fighter rolling on the ground into water: it sinks.
	a = _launch(s, 0, 6)
	s.ride_up_all()
	w = await _view(0)
	var pl: Aircraft = w.plane
	pl.x = water.x
	pl.z = water.y
	pl.on_ground = true
	pl.y = -pl.half_height
	for i in 3:
		w._fly(0.1)
	print("fighter in water: in_water %s, crashed '%s', wreck state %x (slide 23), log 'HAS SUNK' %s" % [
		pl.in_water, w.last_crash, w.wreck.state if w.wreck != null else -1, _log_has(s, Wreck.MESSAGES["sunk"])])
	n = 0
	while current_scene == w and n < 400:
		w._fly(0.1)
		n += 1
		if n == 5:
			await _shot("sunk")
		await process_frame
	print("then: back on the screens %s after %d frames" % [current_scene != w, n])

	# 4. A booby trap.
	var trap: WorldMap.Structure = null
	for st in Game.map.structures:
		if st.cls == 55:
			trap = st
			break
	a = _launch(s, 0, 1)
	s.ride_up_all()
	w = await _view(0)
	v = w.vehicle
	v.x = (trap.box[0] + trap.box[1]) / 2
	v.z = (trap.box[2] + trap.box[3]) / 2
	var states := []
	var top := 0
	n = 0
	while current_scene == w and n < 1200:
		if w.wreck == null:
			trap.timer = -1
		w._drive(0.1)
		if w.wreck != null:
			if states.is_empty() or states[-1] != "%x" % w.wreck.state:
				states.append("%x" % w.wreck.state)
			top = mini(top, w.wreck.y)
		if n == 12:
			w.views.select(Views.EXTERNAL_2)
		if n == 20:
			await _shot("booby_trap")
		n += 1
		if n % 50 == 0:
			await process_frame
	print("booby trap: message '%s', log 'DESTROYED BY BOOBY TRAP' %s, wreck states %s, highest %d, frames %d, back on the screens %s" % [
		w.cockpit.message_text(1) if is_instance_valid(w) and w.cockpit != null else "?", _log_has(s, Wreck.MESSAGES["booby trap"]),
		states, top, n, current_scene != w])

	# 5. A tank nobody drives, stopping in the river.
	var b := _launch(s, 1, 1)
	s.ride_up_all()
	b.x = water.x
	b.z = water.y
	b.sim = null
	var sim = s.slot_sim(b, Game.shapes)
	sim.engine = true
	sim.speed = 0x40
	sim.throttle = 0x40
	n = 0
	while b.design >= 0 and n < 400:
		Game.world_pass(-1, false, false)
		n += 1
	print("undriven tank in the river: lost after %d passes, slot design %d, log 'DESTROYED IN WATER' entries %d" % [
		n, b.design, s.log_entries.filter(func(e): return e[0] > Wreck.MESSAGES["water"] and e[0] < Wreck.MESSAGES["water"] + 8).size()])
	quit()
