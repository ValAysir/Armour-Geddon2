extends SceneTree
## Test (port only): the autopilot starts with the first waypoint placed and
## ends with the base; only the tanks' guns go up and down.

var bad := 0


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _init() -> void:
	await process_frame
	Display.set_lit(false)
	Game.ensure()
	Game.started = true
	var s := Game.strategy
	var v: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock = 1
	s.place_vehicle(v, 1)
	s.launch(v, 0)
	s.ride_up_all()
	Game.launch_slot = 0
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w.set_process(false)
	w.combat.enemy.enabled = false
	if w.slot != 0:
		w._switch_slot(0)
	var sim = w.vehicle
	_say("driving vehicle 1 (slot %d)" % w.slot, w.slot == 0 and sim != null)
	sim.target = 0
	w._next_target(false)
	_say("nothing placed: home (%s)" % Strategy.waypoint_name(sim.target), sim.target == 1)
	v.route.append([60, 100, 0, 0])
	v.route.append([90, 120, 0, 0])
	w._next_target(true)
	var seen := []
	for i in 4:
		w._next_target(false)
		seen.append(Strategy.waypoint_name(sim.target))
	_say("off, then the first placed, the second, home, round again %s" % [seen], seen == ["WP1", "WP2", "HOME", "WP1"])
	var to := Strategy.route_world(v.route[1])
	_say("WP1 is where it was put", sim.target_x == to.x and sim.target_z == to.y)
	sim.target = -2
	w._next_target(false)
	_say("the first reached: on to the second", sim.target == 3)
	sim.target = 7
	w._next_target(false)
	_say("from a beacon: the first placed", sim.target == 2)
	for n in [1, 2, 5, 7]:
		s.target_reached(0, n)
		print("  reached %d: '%s'" % [n, HudKit.plain(w.cockpit.message[0])])
	s.target_reached(0, 2)
	_say("the message counts the same", HudKit.plain(w.cockpit.message[0]) == "V1 WP-1 REACHED")
	s.target_reached(0, 1)
	_say("and names the base", HudKit.plain(w.cockpit.message[0]) == "V1 HOME REACHED")
	for d in 5:
		w.plane = null
		w._new_vehicle(d, 1756823, 2400325 + 6000, 0x100)
		var p: Combat.Body = w.combat.player
		p.gun = -40  # as an old save may have it
		w._move_gun(-8)
		_say("%s: gun %d" % [s.items[d].name, p.gun], p.gun == (-48 if d < 2 else 0))
	print("route and guns: %d failed" % bad)
	quit()
