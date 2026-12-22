extends SceneTree
## Test helper: flies the Firefly jetheli and the recon unit by script.

func _init() -> void:
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene._toggle_drive()
	# Attitude matrix check: rows must stay orthonormal for any angles.
	scene._new_plane(Rotorcraft.HELI, 3000000, 1000000, 0)
	var r: Rotorcraft = scene.plane
	var worst := 0.0
	for a in [[0, 0, 0], [100, 300, -200], [-0x155, 0x7FE, 0x155], [0xAA, 1024, -0xE3]]:
		r.pitch = a[0]; r.heading = a[1]; r.roll = a[2]
		r._set_ground_axes()
		worst = maxf(worst, absf(r.right.dot(r.fwd)) + absf(r.right.dot(r.down)) + absf(r.down.dot(r.fwd)))
		worst = maxf(worst, absf(r.fwd.length() - 1.0))
	print("matrix 0x1E604: worst orthonormal error ", snappedf(worst, 0.0001))
	r.pitch = 0; r.heading = 0; r.roll = 0
	r._set_ground_axes()
	_heli(scene)
	_recon(scene)
	DirAccess.make_dir_recursive_absolute("user://selftest")
	for d in [Rotorcraft.HELI, Rotorcraft.RECON]:
		scene._new_plane(d, 3000000, 1000000, 0)
		var p: Rotorcraft = scene.plane
		for i in 60:
			p.tick(0, 0, 0, 127)
		for i in 2:
			p.tick(40, -40, 0, 0)
		scene._remember_plane()
		scene.clock.reset()
		for i in 4:
			await process_frame
		root.get_texture().get_image().save_png("user://selftest/fly_%d.png" % d)
	quit()


func _status(p: Rotorcraft) -> String:
	return "speed %d height %d climb %d pitch %d roll %d heading %d %s" % [p.forward_speed,
		-p.y - p.half_height, -p.velocity().y, p.pitch, p.roll, p.heading & 0x7FF,
		"on ground" if p.on_ground else "flying"]


func _heli(scene: Node) -> void:
	scene._new_plane(Rotorcraft.HELI, 3000000, 1000000, 0)
	var p: Rotorcraft = scene.plane
	print(Aircraft.NAMES[p.design], ": shape ", p.shape, " factor ", p.speed_factor, " mass ",
		p.base_mass, "+", p.fuel_weight, " half height ", p.half_height)
	var lift := -1
	for i in 150:
		p.tick(0, 0, 0, 127)
		if lift < 0 and not p.on_ground:
			lift = i
			print("  lift-off at frame ", i, " power ", p.speed)
	print("  full power, frame 150: ", _status(p), " ", p.crashed)
	# Throttle back to a hover.
	for i in 200:
		p.tick(0, 0, 0, -8 if -p.velocity().y > 0 else 8)
	print("  hovering: ", _status(p), " power ", p.speed)
	# Nose down about 11 degrees and hold: it moves forward.
	for i in 2:
		p.tick(0, -127, 0, 0)
	for i in 100:
		p.tick(0, 0, 0, _hold(p))
	print("  nose down then held: ", _status(p))
	var h0 := p.heading
	for i in 2:
		p.tick(127, 0, 0, 0)
	for i in 50:
		p.tick(0, 0, 0, _hold(p))
	print("  banked right and held 50 frames: heading change ", _word(p.heading - h0),
		" (negative = right) ", _status(p))
	for i in 2:
		p.tick(-127, 0, 0, 0)
	h0 = p.heading
	for i in 50:
		p.tick(0, 0, 127, _hold(p))
	print("  rudder right 50 frames: heading change ", _word(p.heading - h0), " ", _status(p))
	# Level and let down gently.
	var n := 0
	while not p.on_ground and p.crashed == "" and n < 3000:
		var sx := 0 if absi(p.roll) < 20 else (40 if p.roll > 0 else -40)
		var sy := 0 if absi(p.pitch) < 20 else (40 if p.pitch > 0 else -40)
		p.tick(sx, sy, 0, -8 if -p.velocity().y > -40 else 8)
		n += 1
	print("  descent: ", n, " frames, ", p.crashed if p.crashed != "" else ("landed" if p.on_ground else "still flying"), " ", _status(p))
	for i in 20:
		p.tick(0, 0, 0, -127)
	print("  settled: ", _status(p))


func _recon(scene: Node) -> void:
	scene._new_plane(Rotorcraft.RECON, 3000000, 1000000, 0)
	var p: Rotorcraft = scene.plane
	print(Aircraft.NAMES[p.design], ": shape ", p.shape, " factor ", p.speed_factor, " mass ",
		p.base_mass, "+", p.fuel_weight, " half height ", p.half_height)
	for i in 20:
		p.tick(0, 127, 0, 0)
	print("  stick back at a standstill: ", _status(p))
	for i in 200:
		p.tick(0, 0, 0, 127)
	print("  full power 200 frames: ", _status(p), " moved z ", p.z - 1000000, " x ", p.x - 3000000)
	for i in 30:
		p.tick(0, 127, 0, 127)
	for i in 100:
		p.tick(0, 0, 0, 127)
	print("  pulled up then held: ", _status(p), " ", p.crashed)
	var h0 := p.heading
	for i in 10:
		p.tick(127, 0, 0, 127)
	for i in 50:
		p.tick(0, 0, 0, 127)
	print("  banked right, 50 frames: heading change ", _word(p.heading - h0), " ", _status(p))
	for i in 2000:
		p.tick(0, 0, 0, 127)
	print("  climbing past the ceiling (", Rotorcraft.RECON_CEILING, "): ", _status(p))
	var drift := Rotorcraft.new(scene.exe, scene.map, scene.shapes, Rotorcraft.RECON)
	drift.y = -100000
	for i in 300:
		drift.tick(0, 0, 0, 0)
	print("  power off in the air for 300 frames: velocity ", drift.velocity(), " height change ",
		-100000 - drift.y)


## Throttle nudges that hold the height roughly level.
static func _hold(p: Rotorcraft) -> int:
	return -8 if -p.velocity().y > 0 else 8


static func _word(v: int) -> int:
	v &= 0xFFFF
	return v - 0x10000 if v >= 0x8000 else v
