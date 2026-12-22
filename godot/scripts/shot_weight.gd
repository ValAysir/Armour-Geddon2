extends SceneTree
## Test: fuel and load weight in the mass word. The fighter's take-off run and
## climb with full fuel, empty tanks and a heavy load; the Hovajet's
## acceleration likewise; then in the 3D view, the driven bomber's weights
## follow its fuel and its load as it fires.

func _takeoff(scene: Node, fuel_w: int, load_w: int) -> String:
	scene._new_plane(6, 3000000, 1000000, 0)
	var p: Aircraft = scene.plane
	p.fuel_weight = fuel_w
	p.load_weight = load_w
	var off := -1
	for i in 400:
		p.tick(0, 40 if p.forward_speed > 700 and p.on_ground else 0, 0, 127)
		if off < 0 and not p.on_ground:
			off = i
	return "mass word %d: lift-off at frame %d, after 400 frames height %d speed %d" % [
		p.mass_word(), off, -p.y, p.forward_speed]


func _hover(scene: Node, fuel_w: int, load_w: int) -> String:
	scene._new_vehicle(4, 3000000, 1000000, 0)
	var v: GroundVehicle = scene.vehicle
	v.fuel_weight = fuel_w
	v.load_weight = load_w
	v.engine = true
	v.throttle = GroundVehicle.MAX_THROTTLE
	var z0 := v.z
	for i in 30:
		v.tick(0, 0)
	return "mass word %d: moved %d in 30 frames" % [v.mass_word(), v.z - z0]


func _init() -> void:
	Game.ensure()
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	print("fighter, full fuel (3200), no load: ", _takeoff(scene, 3200, 0))
	print("fighter, 800 of fuel:              ", _takeoff(scene, 800, 0))
	# On the ground the jets take (0x1400 + y) off the word: below about 400
	# of fuel weight it wraps to some 65000 and the fighter hardly moves.
	print("fighter, empty (the word wraps):   ", _takeoff(scene, 0, 0))
	print("fighter, full fuel + 6000 of load: ", _takeoff(scene, 3200, 6000))
	print("Hovajet, full fuel (500):          ", _hover(scene, 500, 0))
	print("Hovajet, empty:                    ", _hover(scene, 0, 0))
	print("Hovajet, full + 3000 of load:      ", _hover(scene, 500, 3000))
	# A word wraps: 4500 + 3200 + 60000 = 67700 -> 2164.
	scene._new_plane(6, 3000000, 1000000, 0)
	scene.plane.load_weight = 60000
	print("fighter with 60000 of load: mass word %d (wraps, as in the game)" % scene.plane.mass_word())
	scene.queue_free()
	# The 3D view: a bomber slot with a load.
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[5].stock = maxi(s.items[5].stock, 1)
	s.items[5].stock -= 1
	s.place_vehicle(a, 5)
	a.load[0] = [19, 6, 0]
	print("bomber slot load %s: load weight %d (6 x item 19's stage word +$04)" % [str(a.load[0]), s.load_weight(a.load)])
	if not s.launch(a, 0):
		print("bomber launch refused")
		quit()
		return
	s.ride_up_all()  # off the lift
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	var bm: Aircraft = w.plane
	w._fly(0.1)
	print("driven bomber: base %d + load %d + fuel %d (total %d >> 8) = mass word %d" % [bm.base_mass, bm.load_weight,
		bm.fuel_weight, w.fuel.total, bm.mass_word()])
	w.fuel.fuel -= 100000
	w.fuel.total -= 100000
	w._fly(0.1)
	print("after burning 100000: fuel weight %d, mass word %d" % [bm.fuel_weight, bm.mass_word()])
	var e: Array = w.combat.player.slots.filter(func(q): return q[0] == 19)[0]
	e[2] -= 2
	w._fly(0.1)
	print("two of item 19 gone: load weight %d" % bm.load_weight)
	w._leave_slot()
	print("left the slot: off-screen sim load weight %d, fuel weight %d" % [a.sim.load_weight if a.sim != null else -1,
		a.sim.fuel_weight if a.sim != null else -1])
	quit()
