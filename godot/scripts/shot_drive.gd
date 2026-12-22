extends SceneTree
## Test helper: drives the ground vehicles by script, checks collisions and
## saves a screenshot.

func _init() -> void:
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene._toggle_drive()
	var map: WorldMap = scene.map
	for d in [0, 1, 2, 3, 4]:
		scene._new_vehicle(d, 1000000, 1000000, 0)
		var v: GroundVehicle = scene.vehicle
		var n := 0
		while v.speed < GroundVehicle.MAX_THROTTLE and n < 2000:
			v.tick(0, 127)
			n += 1
		for i in 400:
			v.tick(0, 127)
		var z1 := v.z
		var h0 := v.heading
		v.tick(127, 0)
		var turn := GroundVehicle._s16(v.heading - h0)
		for i in 30:
			v.tick(127, 0)
		print('   settled step ', v.step, ' moved z ', z1 - 1000000, ' turn/frame at speed ', turn, ' mass ', v.mass, ' after 31 frames right: vel ', v.vel_x, ',', v.vel_z, ' alt ', v.altitude)
		print(GroundVehicle.NAMES[d], ": shape ", v.shape, " factor ", v.speed_factor, " accel ", v.accel,
			" frames to top speed ", n, " top step ", v.step, " radius ", v.radius, " altitude ", v.altitude)
	# Drive a Seeker straight at the first scenery object of some cell.
	var cell: int = map.scenery_cells.keys()[0]
	var o: Array = map.scenery_cells[cell][0]
	var ox: int = (cell / map.height) * map.cell_size + o[1]
	var oz: int = (cell % map.height) * map.cell_size + o[2]
	# Approach along +z from a point south of the object, staying inside its cell.
	var start_z: int = maxi(oz - 200000, (cell % map.height) * map.cell_size + 2000)
	scene._new_vehicle(1, ox, start_z, 0)
	var v: GroundVehicle = scene.vehicle
	var hit := -1
	for i in 2000:
		v.tick(0, 127)
		if map.collides(v.x, v.z, v.altitude, v.radius):
			v.crash()
			hit = i
			break
	print("target shape ", o[0], " at z ", oz, ": stopped at frame ", hit, " z ", v.z, " (", oz - v.z, " short), speed ", v.speed)
	scene.prev_pos = Vector2(v.x, v.z)
	DirAccess.make_dir_recursive_absolute("user://selftest")
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/drive.png")
	quit()
