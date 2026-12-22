extends SceneTree
## Test: the failed landings of an aircraft nobody is driving (slot 1, while
## slot 0's tank is driven). The landing checks run in every record's state
## routine, so it is wrecked as the driven one would be: a hard touchdown is a
## heavy landing, a bad pitch a crash landing, too fast on the ground the
## undercarriage; each logged and played out (Combat.slot_wrecks).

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
	# Flights staged for the landing checks (0x15886) to judge: a dive into the
	# ground, a low touchdown with the wings banked, a run along the ground
	# at full power. Whatever they find must become that wreck.
	var cases := [["dive", -3000, 0x120, false], ["banked", -150, 0, false], ["fast on the ground", 0, 0, true]]
	var seen := {}
	for c in cases:
		b.design = 6
		b.deployed = true
		b.wreck = null
		b.lost_by = ""
		b.sim = null
		w.combat.players[1] = Combat.empty_body()
		w.combat.players[1].design = 6
		var a: Aircraft = s.slot_sim(b, Game.shapes)
		a.engine = true
		a.target = 0
		a.x += 40000
		a.throttle = Aircraft.MAX_THROTTLE
		a.speed = Aircraft.MAX_THROTTLE
		if c[3]:
			a.on_ground = true
			a.y = -a.half_height
		else:
			a.on_ground = false
			a.y = c[1] - a.half_height
			a.pitch = c[2]
			if c[0] == "banked":
				a.roll = 0x180  # wings well over: 0x15886 checks the roll at touchdown
				a._build_matrix()
		var crashed := ""
		for f in 600:
			s.slot_pass(Game.shapes, 0)
			if a.crashed != "" or b.lost_by != "":
				crashed = a.crashed
				break
		var kind := b.lost_by
		w.combat.sync_slots(0)
		w.combat.slot_wrecks(0)
		var started: bool = b.wreck != null and b.wreck.state != Wreck.GONE
		var ok: bool = crashed != "" and kind == Wreck.kind_for(crashed, false) and started
		seen[kind] = true
		print("%s: the checks found '%s', lost by '%s', wreck under way %s %s" % [c[0], crashed, kind, started,
			"ok" if ok else "FAIL"])
		for i in 900:
			if b.wreck == null:
				break
			w.combat.slot_wrecks(0)
		print("  played out, slot emptied: %s %s" % [b.design < 0, "ok" if b.design < 0 else "FAIL"])
	print("wreck kinds seen: %s" % [seen.keys()])
	quit()
