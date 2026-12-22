extends SceneTree
## Test helper: flies an aircraft by script (take-off, climb, turn, glide).
## Design 6 (fighter) by default; pass "-- 5" after the script for the bomber.

func _init() -> void:
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene._toggle_drive()
	var args := OS.get_cmdline_user_args()
	var design := int(args[0]) if args.size() > 0 else 6
	var rotate := 700 if design == 6 else 1000  # speed at which the nose comes up
	scene._new_plane(design, 3000000, 1000000, 0)
	var p: Aircraft = scene.plane
	print(Aircraft.NAMES[design], ": shape ", p.shape, " factor ", p.speed_factor, " mass ", p.base_mass, "+", p.fuel_weight, " half height ", p.half_height)
	var lift_off := -1
	for i in 600:
		# Full power; ease the stick back once fast enough.
		p.tick(0, 40 if p.forward_speed > rotate and p.on_ground else 0, 0, 127)
		if p.crashed != "":
			print("  crashed at frame ", i, ": ", p.crashed, " speed ", p.forward_speed)
			break
		if lift_off < 0 and not p.on_ground:
			lift_off = i
			print("  lift-off at frame ", i, " speed ", p.forward_speed, " run ", p.z - 1000000)
		if i % 100 == 99:
			print("  frame ", i, ": speed ", p.forward_speed, " height ", -p.y, " climb ", -p.velocity().y, " attack ", p.attack, " fwd.y ", snappedf(p.fwd.y, 0.01))
	var h0 := atan2(-p.fwd.x, p.fwd.z)
	for i in 4:
		p.tick(127, 0, 0, 127)
	print("  after 4 frames of right stick: bank ", snappedf(rad_to_deg(asin(p.right.y)), 1.0), " deg (positive = right wing down)")
	for i in 100:
		p.tick(0, 12, 0, 127)
		if p.crashed != "":
			break
	print("  after holding the turn 100 frames: bank ", snappedf(rad_to_deg(asin(p.right.y)), 1.0), " deg, heading change ",
		snappedf(rad_to_deg(wrapf(atan2(-p.fwd.x, p.fwd.z) - h0, -PI, PI)), 1.0), " deg (negative = right), height ", -p.y, " speed ", p.forward_speed, " ", p.crashed)
	# Power off and glide down to a landing attempt.
	for i in 6:
		p.tick(-127 if p.right.y > 0.05 else (127 if p.right.y < -0.05 else 0), 0, 0, -127)
	var n := 0
	while not p.on_ground and p.crashed == "" and n < 3000:
		var level := -127 if p.right.y > 0.03 else (127 if p.right.y < -0.03 else 0)
		# The fighter glides in power-off; the bomber needs a powered approach.
		var power := -127 if design == 6 or p.forward_speed > 1100 else 127
		p.tick(level / 4, 10 if -p.velocity().y < -60 else 0, 0, power)
		n += 1
	print("  glide: ", n, " frames, ended ", "landed" if p.crashed == "" else p.crashed, " speed ", p.forward_speed)
	scene._new_plane(design, 3000000, 1000000, 0)
	p = scene.plane
	for i in 150:
		p.tick(0, 40 if p.forward_speed > rotate and p.on_ground else 0, 0, 127)
	for i in 3:
		p.tick(127, 0, 0, 127)
	scene._remember_plane()
	scene.clock.reset()
	DirAccess.make_dir_recursive_absolute("user://selftest")
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/fly_%d.png" % design)
	quit()
