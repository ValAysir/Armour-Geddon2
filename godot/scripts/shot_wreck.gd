extends SceneTree
## Test: the crash and destruction sequences (Wreck): a tank destroyed by
## damage (thrown up, tumbling), the fighter shot down (spinning in), the
## bomber shot down (spiralling), a heavy landing and a too-fast landing
## (belly skid), a bad touchdown (crash landed), a helicopter crash, and
## self destruct; smoke, explosions, messages, the shake, and the end.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/wreck_%s.png" % name)


## Runs the wreck to its end (or `limit` frames) and reports it.
func _run(w: Node, name: String, limit := 600) -> void:
	var states := []
	var frames := 0
	var booms := 0
	var most_puffs := 0
	var shake := 0
	var low := 0
	var shot_at := 30 if name != "bomber_shot_down" else 20
	while w.wreck != null and frames < limit:
		var st: int = w.wreck.state
		if states.is_empty() or states[-1] != "%x" % st:
			states.append("%x" % st)
		booms += w.wreck.explosions
		low = maxi(low, w.wreck.y)
		if w.views.kind == Views.COCKPIT:
			shake = maxi(shake, w.wreck.shake())
		if frames == shot_at:
			w.set_process(false)
			if w.plane != null:
				w._draw_wreck(1.0)
			else:
				w._draw_wreck(1.0)
			await _shot(name)
		var left: bool = w._wreck_frame()
		most_puffs = maxi(most_puffs, w.puffs.filter(func(p): return p.table != 0).size())
		frames += 1
		if left:
			break
	print("%s: states %s, %d frames, %d explosions, up to %d smoke puffs, biggest shake %d, wreck ended %s" % [
		name, " ".join(states), frames, booms, most_puffs, shake, w.wreck == null])


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	s.launch(a, 0)
	s.ride_up_all()  # off the lift
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	# 1. The slot's tank, shot to pieces: tumble, then the OPS screen.
	var v: GroundVehicle = w.vehicle
	v.engine = true
	for i in 20:
		v.tick(0, 127)
	w._drive(0.1)
	var p: Combat.Body = w.combat.player
	p.shields = 0
	w.combat._hurt_player(w.combat.player, 0xFFFF)
	print("tank hit: destroyed %s" % p.destroyed)
	w._drive(0.1)
	print("message: '%s'; log: %s" % [w.cockpit.message_text(1), s.log_entries.size()])
	_key(w, KEY_5)
	await _run(w, "tank")
	for i in 4:
		await process_frame
	print("afterwards: scene %s, slot 1 design %d deployed %s" % [current_scene.name, a.design, a.deployed])
	var hub: Node = current_scene
	print("OPS open: mode %d" % hub.mode)

	# The aircraft, as test vehicles (no slot: they start again afterwards).
	change_scene_to_file("res://world_viewer.tscn")
	Game.launch_slot = -1
	for i in 4:
		await process_frame
	w = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	w._toggle_drive()
	for c in [[6, "fighter shot down", "destroyed"], [5, "bomber shot down", "destroyed"],
			[6, "fighter heavy landing", "hit the ground too hard"],
			[6, "fighter too fast on the ground", "too fast on the ground"],
			[6, "fighter bad touchdown", "wrong pitch on touchdown"],
			[7, "Firefly crash", "hit the ground too hard"]]:
		w.test_vehicle(c[0])
		var pl: Aircraft = w.plane
		pl.engine = true
		if c[2] == "destroyed":
			pl.y = -30000
			pl.on_ground = false
			pl._set_ground_axes()
			pl._v = [int(pl.fwd.x * 900) << 16, 0, int(pl.fwd.z * 900) << 16]
			w.combat.sync_air(pl)
			w.combat.player.shields = 0
			w.combat._hurt_player(w.combat.player, 0xFFFF)
			w._fly(0.1)
		else:
			pl._v = [int(pl.fwd.x * 700) << 16, 0, int(pl.fwd.z * 700) << 16]  # landing at speed
			pl.forward_speed = 700
			pl.crashed = c[2]
			w._wreck_start(w._crash_kind(c[2]))
		print("%s -> '%s'" % [c[1], w.cockpit.message_text(1)])
		_key(w, KEY_5 if c[0] == 5 else KEY_1)  # the bomber from outside, to see the smoke
		await _run(w, c[1].replace(" ", "_"))
		print("  starts again: %s at %d,%d" % [Aircraft.NAMES[w.plane.design], w.plane.x, w.plane.z])
	# Self destruct, in a tank, and the keys a wreck ignores.
	w.test_vehicle(0)
	_key(w, KEY_ESCAPE, "s")
	print("Shift+Esc: '%s', wreck %s" % [w.cockpit.message_text(1), w.wreck != null])
	var eng: bool = w.vehicle.engine
	_key(w, KEY_BACKSLASH)
	_key(w, KEY_F2)
	_key(w, KEY_6)
	print("in the wreck: engine key ignored %s, F2 ignored %s, view key 6 works %s" % [
		w.vehicle.engine == eng, w.wreck != null, w.views.kind == Views.EXTERNAL_2])
	await _run(w, "self_destruct")
	quit()
