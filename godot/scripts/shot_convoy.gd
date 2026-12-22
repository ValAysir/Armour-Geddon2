extends SceneTree
## Test: deployed vehicles nobody is driving go on by themselves (the player
## record loop 0x1CF88). Slot 1 is put on autopilot in the 3D view and left
## for a test vehicle; it drives to its waypoint alone, is drawn, logs
## "TARGET REACHED" and circles. Slot 2, left rolling without a target, keeps
## its throttle. Then the hub runs them (50 passes a second), a save keeps
## the target, and taking slot 1 back gives the same running vehicle.

func _dist(sim) -> int:
	return maxi(absi(sim.target_x - sim.x), absi(sim.target_z - sim.z))


## Whether the log text at `at` (the address the log keeps) ends with `tail`.
func _ends(exe: AmigaExe, at: int, tail: String) -> bool:
	var t := ""
	while exe.u8(at) != 0x0C:
		t += char(exe.u8(at))
		at += 1
	return (t + "\u000c").ends_with(tail)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	var b: Strategy.VehicleSlot = s.slots[1]
	for v in [a, b]:
		s.items[1].stock -= 1
		s.place_vehicle(v, 1)
	print("launch: %s" % s.launch(a, 0))
	s.ride_up_all()  # off the lift
	# One waypoint, about 2.5 km north-east of the base (map pixels).
	var p0: Array = a.route[0]
	a.route.append([p0[0] + 4, p0[1] - 3, 0, 0])
	var goal := Strategy.route_world(a.route[1])
	print("slot 1 at %d,%d; waypoint %s = %d,%d" % [a.x, a.z, str(a.route[1]), goal.x, goal.y])

	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.vehicle.engine = true  # \: launched vehicles start with the engine off
	w._next_target(false)
	w._next_target(false)  # 2 = route point 1
	var sim = a.sim
	print("slot 1 driven: sim is the viewer's vehicle %s, target %d" % [sim == w.vehicle, sim.target])
	# Drive it a little ourselves, then hand over to a test vehicle (key 2).
	for i in 20:
		w._drive(0.1)
	w.test_vehicle(1)  # a test Seeker
	print("now driving slot %d (%s); slot 1 left at %d,%d, %d m to go" % [w.slot,
		GroundVehicle.NAMES[w.vehicle.design], a.x, a.z, int(GameClock.metres(_dist(sim)))])
	# Slot 2 goes up the lift once slot 1 is clear of it; take it, open the
	# throttle, and leave it rolling with no target.
	var lift := Vector2i(a.x, a.z)
	while not s.can_launch(b, 0):
		w._drive(0.1)
	print("slot 1 clear of the lift: %d m on" % int(GameClock.metres(maxi(absi(a.x - lift.x), absi(a.z - lift.y)))))
	s.launch(b, 0)
	s.ride_up_all()  # off the lift
	w._take_slot(1)
	w.vehicle.engine = true
	for i in 30:
		w.vehicle.tick(0, 127)
	w.test_vehicle(1)
	var b_from := Vector2i(b.x, b.z)
	print("slot 2 left with throttle %d speed %d" % [b.throttle, b.speed])
	var frames := 0
	var seen := false
	while frames < 6000 and sim.target > 0:
		w._drive(0.1)
		frames += 1
		if frames == 50:
			seen = w.slot_nodes[0].visible and w.slot_nodes[1].visible and not w.slot_nodes[2].visible
			w.camera.position = w.slot_nodes[0].position + Vector3(0, 20, 40)
			w.camera.look_at(w.slot_nodes[0].position)
			w.set_process(false)
			for i in 3:
				await process_frame
			root.get_texture().get_image().save_png("user://selftest/convoy_3d.png")
			w.set_process(true)
	var last: Array = s.log_entries[-1]
	print("slot 1 alone: reached after %d frames (%.0f s), target %d; drawn %s; last log entry is TARGET REACHED for slot %s: %s" % [
		frames, frames / 10.0, sim.target, seen, char(last[1][-1]),
		_ends(Game.exe, last[0], " TARGET REACHED\u000c")])
	print("slot 2 rolled %d m on its own (throttle %d)" % [
		int(GameClock.metres(maxi(absi(b.x - b_from.x), absi(b.z - b_from.y)))), b.throttle])
	for i in 100:
		w._drive(0.1)
	print("circling: %d m off waypoint" % int(GameClock.metres(_dist(sim))))

	# The hub runs them too: a new target (back to the base, point 0).
	w._leave_slot()
	sim.set_target(1, 0, 0)
	s.slot_target(0)
	change_scene_to_file("res://strategy.tscn")
	for i in 3:
		await process_frame
	var hub: Node = current_scene
	hub.mode = -1
	var from := Vector2i(a.x, a.z)
	var d0 := _dist(sim)
	for i in 100:
		hub._process(0.02)
	print("hub, 100 frames (2 s): slot 1 moved %d m, %d -> %d m from the base" % [
		int(GameClock.metres(maxi(absi(a.x - from.x), absi(a.z - from.y)))),
		int(GameClock.metres(d0)), int(GameClock.metres(_dist(sim)))])
	hub._redraw()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/convoy_hub.png")

	# Save and load: target, throttle and speed come back; a new sim is made.
	var d := s.save_state()
	Game.load_game(d)
	var s2: Strategy = Game.strategy
	var a2: Strategy.VehicleSlot = s2.slots[0]
	var sim2 = s2.slot_sim(a2, Game.shapes)
	print("loaded: target %d (was %d), at %d,%d; slot 2 throttle %d" % [
		sim2.target, sim.target, sim2.x, sim2.z, s2.slots[1].throttle])
	quit()
