extends SceneTree
## Test: the smoke of a wreck nobody is driving (FORMATS "Smoke"): a fighter
## of slot 1, shot down in the air while slot 0's tank is driven, smokes in
## the same 80 puff records (0x1F1AC) as the driven vehicle's, and the puffs
## move every world pass (0x1D212), the first colour word read in the pass
## after the puff starts. Screenshot: smoke.png, from the tank, looking at it.

func _launch(s: Strategy, k: int, design: int) -> Strategy.VehicleSlot:
	var v: Strategy.VehicleSlot = s.slots[k]
	s.items[design].stock = maxi(s.items[design].stock, 1)
	s.items[design].stock -= 1
	s.place_vehicle(v, design)
	s.launch(v, k % 3)
	return v


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	_launch(s, 0, 1)
	var b := _launch(s, 1, 6)
	s.ride_up_all()
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	var v: GroundVehicle = w.vehicle
	b.sim = null
	var other = s.slot_sim(b, Game.shapes)
	other.on_ground = false
	var ahead := Vector2(-sin(v.heading * TAU / 2048.0), cos(v.heading * TAU / 2048.0))
	other.x = v.x + int(ahead.x * 30000)
	other.z = v.z + int(ahead.y * 30000)
	other.y = -5000
	w.combat.sync_slots(0)
	w.combat.players[1].destroyed = true
	# One pass: the wreck starts and smokes; the puff's first word is read.
	w._drive(0.1)
	var live: Array = w.combat.puffs.filter(func(p): return p.table != 0)
	var first: Combat.Puff = live[0] if live.size() > 0 else null
	print("after one pass: wreck %s state %x, live puffs %d, the first at %s size %d word %04x (list start %04x)" % [
		b.wreck != null, b.wreck.state if b.wreck != null else -1, live.size(),
		first.at if first != null else Vector3i.ZERO, first.size if first != null else 0,
		first.word if first != null else 0, Game.exe.u16(Wreck.SMOKE_A)])
	var most := 0
	var n := 0
	while b.wreck != null and n < 600:
		w._drive(0.1)
		n += 1
		most = maxi(most, w.combat.puffs.filter(func(p): return p.table != 0).size())
		if n == 30:
			for i in 3:
				await process_frame
			root.get_texture().get_image().save_png("user://selftest/smoke.png")
	print("the fighter's wreck: %d passes, up to %d puffs at once, slot empty %s" % [n, most, b.design < 0])
	quit()
