extends SceneTree
## Test: the cockpit keys (the game's key map 0x20502, with the port's
## substitutes): Alt+A / Shift+A autopilot, B beacon, F1-F6 switching vehicle,
## Ctrl+A homing on a beacon, Q/E payload, Insert/Delete shields, Right Alt
## flare, P pause, Ctrl+K, Shift+M, Esc to OPS, F1 from the screens, M to the
## tactical map, and the port's Ctrl+1-9 test vehicles.

func _key(target: Object, k: int, mods := "", right := false) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	e.ctrl_pressed = mods.contains("c")
	e.alt_pressed = mods.contains("a")
	e.location = KEY_LOCATION_RIGHT if right else KEY_LOCATION_LEFT
	target._unhandled_input(e)


func _init() -> void:
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	var b: Strategy.VehicleSlot = s.slots[1]
	for v in [a, b]:
		s.items[1].stock -= 1
		s.place_vehicle(v, 1)
	a.load[0] = [15, 20, 0]  # shells and mini rockets, as in shot_hangar
	a.load[2] = [21, 40, 0]
	print("launch: %s %s" % [s.launch(a, 0), s.launch(b, 1)])
	s.ride_up_all()  # off the lift
	var p0: Array = a.route[0]
	a.route.append([p0[0] + 4, p0[1] - 3, 0, 0])
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	var t := []
	_key(w, KEY_A, "a")
	t.append(w.vehicle.target)
	_key(w, KEY_A, "a")
	t.append(w.vehicle.target)
	_key(w, KEY_A, "a")
	t.append(w.vehicle.target)
	_key(w, KEY_A, "s")
	t.append(w.vehicle.target)
	_key(w, KEY_A)  # A alone: just steering here
	t.append(w.vehicle.target)
	print("Alt+A x3, Shift+A, A: targets %s" % str(t))
	_key(w, KEY_B)
	print("B: beacon %s, message '%s'" % [a.beacon, w.cockpit.message_text(0)])
	_key(w, KEY_F2)
	print("F2: driving slot %d (%s), slot 1's vehicle kept: %s" % [w.slot,
		GroundVehicle.NAMES[w.vehicle.design], a.sim != null and a.sim != w.vehicle])
	_key(w, KEY_A, "c")
	print("Ctrl+A on slot 2: target %d (follows slot %d), aiming at %d,%d, slot 1 at %d,%d" % [
		w.vehicle.target, w.vehicle.target - 5, w.vehicle.target_x, w.vehicle.target_z, a.x, a.z])
	_key(w, KEY_B)  # slot 2's beacon on too; from slot 1, Ctrl+A again
	_key(w, KEY_F1)
	_key(w, KEY_A, "c")
	print("slot 1, Ctrl+A: target %d (slot 2 has its beacon on)" % w.vehicle.target)
	var p: Combat.Body = w.combat.player
	var sel0: int = p.sel
	_key(w, KEY_Q)  # from the target display: shows the payload
	_key(w, KEY_Q)
	_key(w, KEY_Q)
	var hl: int = w.cockpit.highlight
	_key(w, KEY_E)
	print("payload: %d entries, sel %d -> highlighted %d -> selected %d" % [p.slots.size(), sel0, hl, p.sel])
	var pw: int = p.power
	_key(w, KEY_INSERT)
	_key(w, KEY_INSERT)
	_key(w, KEY_DELETE)
	print("shield charge %d -> %d" % [pw, p.power])
	_key(w, KEY_ALT, "", true)
	print("Right Alt: flare %s" % w.decoy_pressed)
	_key(w, KEY_P)
	var paused: bool = w.paused
	var at := Vector2i(w.vehicle.x, w.vehicle.z)
	for i in 10:
		w._process(0.1)
	var still := Vector2i(w.vehicle.x, w.vehicle.z) == at
	_key(w, KEY_P)
	print("P: paused %s, stood still %s, unpaused %s" % [paused, still, not w.paused])
	w._msg(1, "MISSION COMPLETED")
	w.cockpit.message_frames[1] = -1
	_key(w, KEY_M, "s")
	print("Shift+M: '%s' shown again for %d frames" % [w.cockpit.message_text(1), w.cockpit.message_frames[1]])
	_key(w, KEY_3, "c")
	print("Ctrl+3 (no longer a key): still slot %d" % w.slot)
	_key(w, KEY_ESCAPE)
	for i in 4:
		await process_frame
	var hub: Node = current_scene
	print("Esc: %s, mode %d page %d" % [hub.name, hub.mode, hub.ops_page])
	_key(hub, KEY_F2)
	for i in 4:
		await process_frame
	w = current_scene
	print("F2 on OPS: %s, slot %d" % [w.name, w.slot])
	_key(w, KEY_M)
	for i in 4:
		await process_frame
	hub = current_scene
	print("M: %s, mode %d" % [hub.name, hub.mode])
	_key(hub, KEY_ESCAPE)
	print("Esc on the map: mode %d" % hub.mode)
	_key(hub, KEY_TAB)
	for i in 4:
		await process_frame
	w = current_scene
	print("Tab on OPS: %s, driving %s, slot %d" % [w.name, w.driving, w.slot])
	_key(w, KEY_TAB)
	print("Tab while driving (gun): still %s" % current_scene.name)
	_key(w, KEY_V, "c")
	print("Ctrl+V (no longer a key): driving %s" % w.driving)
	w._toggle_drive()
	_key(w, KEY_TAB)
	for i in 4:
		await process_frame
	hub = current_scene
	print("Tab in the free camera: %s, mode %d" % [hub.name, hub.mode])
	_key(hub, KEY_TAB)
	for i in 4:
		await process_frame
	print("Tab on the map with no vehicle left: %s" % current_scene.name)
	quit()
