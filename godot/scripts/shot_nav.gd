extends SceneTree
## Test: the TACT / NAV route of a vehicle slot on the hub (adding, snapping,
## nudging and removing waypoints), then the light tank driving the route on
## its own in the 3D view (autopilot with obstacle avoidance, 0x2C88).

func _shot(scene: Node, name: String) -> void:
	scene._redraw()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/nav_%s.png" % name)


func _press(scene: Node, p: Vector2i) -> void:
	scene.mouse = p
	scene._click()


func _release(scene: Node) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = false
	e.position = Vector2(scene.mouse)
	scene._unhandled_input(e)


func _move(scene: Node, p: Vector2i) -> void:
	scene.mouse = p
	var e := InputEventMouseMotion.new()
	e.position = Vector2(p)
	scene._unhandled_input(e)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var v: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(v, 1)
	s.launch(v, 0)
	s.ride_up_all()  # off the lift
	var scene: Node = load("res://strategy.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	scene.mode = -1
	print("route after launch: %s" % str(v.route))
	_press(scene, Vector2i(272, 74))  # slot 1 button
	print("nav slot %d" % scene.nav_slot)
	# A click on point 0 adds waypoint 1, which follows the mouse to the first
	# revealed enemy mine and is dropped on it with the next click.
	var p0: Array = v.route[0]
	_press(scene, Vector2i(p0[0], p0[1]))
	_release(scene)
	var mine: WorldMap.Structure = null
	for m in s.mines:
		if m.site.known and m.site.cls == 21:
			mine = m.site
			break
	var mp := Strategy.site_pixel(mine)
	_move(scene, mp + Vector2i(3, 2))
	_press(scene, mp + Vector2i(3, 2))
	_release(scene)
	var w1 := Strategy.route_world(v.route[1])
	print("waypoint 1: %s; mine at %d,%d; snapped world %d,%d" % [str(v.route[1]), mine.x, mine.z, w1.x, w1.y])
	# Waypoint 2: click waypoint 1 and leave the new one 30 pixels east.
	_press(scene, Vector2i(v.route[1][0], v.route[1][1]))
	_release(scene)
	_move(scene, mp + Vector2i(7, -7))
	_press(scene, mp + Vector2i(7, -7))
	_release(scene)
	print("route %s, selected %d" % [str(v.route), scene.nav_point])
	# Nudge waypoint 2 right for 40 frames.
	_press(scene, Vector2i(262, 45))
	for i in 40:
		scene._nav_tick()
	_release(scene)
	print("after the right arrow: %s, world %s" % [str(v.route[2]), str(Strategy.route_world(v.route[2]))])
	await _shot(scene, "route")
	# Waypoint 3 then dropped onto waypoint 2: removed.
	_press(scene, Vector2i(v.route[2][0], v.route[2][1]))
	_release(scene)
	_move(scene, Vector2i(150, 60))
	_press(scene, Vector2i(150, 60))
	_release(scene)
	var n_before: int = v.route.size()
	_press(scene, Vector2i(v.route[3][0], v.route[3][1]))
	for i in 12:
		scene._nav_tick()
	_move(scene, Vector2i(v.route[2][0] + 1, v.route[2][1]))
	_release(scene)
	print("points %d -> %d after dropping 3 on 2" % [n_before, v.route.size()])
	# Drive it: T three times = waypoint 3 (point 2), then let the autopilot go.
	Game.launch_slot = 0
	scene.get_tree().change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.vehicle.engine = true  # launched with the engine off (\ starts it)
	w._next_target(false)
	w._next_target(false)
	w._next_target(false)  # 3 = route point 2, open ground east of the mine
	var gv: GroundVehicle = w.vehicle
	var d0 := maxi(absi(gv.target_x - gv.x), absi(gv.target_z - gv.z))
	var frames := 0
	var bumps := 0
	var avoided := 0
	while frames < 12000 and gv.target > 0:
		var ap := gv.autopilot(w._target_reached)
		if gv.avoid_direct == 0:
			avoided += 1
		gv.tick(ap.x, ap.y)
		if Game.map.collides(gv.x, gv.z, gv.altitude, gv.radius):
			gv.crash()
			bumps += 1
		frames += 1
		if frames % 1000 == 0:
			print("  f %d at %d,%d dist %d heading %d turn %d direct %d oct %d speed %d bumps %d" % [frames, gv.x, gv.z,
				maxi(absi(gv.target_x - gv.x), absi(gv.target_z - gv.z)), gv.heading & 0x7FF, ap.x, gv.avoid_direct, gv.avoid_octant, gv.speed, bumps])
	print("autopilot to waypoint 3: %d m away, reached after %d frames (%.0f s), %d frames avoiding, %d bumps; log %s" % [
		int(GameClock.metres(d0)), frames, frames / 10.0, avoided, bumps,
		str(s.log_entries[-1][1].get_string_from_ascii()) if s.log_entries.size() > 0 else ""])
	for i in 200:
		var ap := gv.autopilot(w._target_reached)
		gv.tick(ap.x, ap.y)
	print("circling: target %d, %d m off" % [gv.target, int(GameClock.metres(maxi(absi(gv.target_x - gv.x), absi(gv.target_z - gv.z))))])
	quit()
