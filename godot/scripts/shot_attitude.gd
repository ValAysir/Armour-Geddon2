extends SceneTree
## Test: the fixed-wing attitude in the game's integer arithmetic (FORMATS
## "Fixed-wing flight model", "The attitude: 0x16006"): the arctangent table,
## the square root, angles read back from a matrix built from them, single
## turns about each axis, the turn from bank, and the touchdown limits read
## from +$68 / +$6C.

func _init() -> void:
	Game.ensure()
	var p := Aircraft.new(Game.exe, Game.map, Game.shapes, 6)

	# 0x1626E against atan2 round the circle.
	var worst := 0
	for i in 64:
		var a := i * 32
		var t := a * TAU / 2048.0
		var got := p._atan(roundi(sin(t) * 16384), roundi(cos(t) * 16384)) & 0x7FF
		var d := absi(((got - a + 0x400) & 0x7FF) - 0x400)
		worst = maxi(worst, d)
	print("atan: worst error round the circle %d units of 2048" % worst)

	# 0x16230.
	var bad := 0
	for v in [1, 2, 100, 0x4000, 0x10000000, 0x20000000, 0x7FFE0002, 123456789]:
		var r := Aircraft._isqrt(v)
		if absi(r - floori(sqrt(float(v)))) > 1:
			bad += 1
	print("isqrt: %d of 8 off by more than 1 (sqrt(0x10000000) = %d)" % [bad, Aircraft._isqrt(0x10000000)])

	# Angles in, matrix built, no turn: what 0x16006 reads back.
	var drift := 0
	var cases := 0
	for pt in [0, 0x20, 0x100, 0x7E0, 0x700]:
		for hd in [0, 0x123, 0x400, 0x6F0]:
			for rl in [0, 0x40, 0x7C0, 0x200]:
				p.pitch = pt
				p.heading = hd
				p.roll = rl
				p._build_matrix()
				p._attitude(0, 0, 0, 0)
				var d := maxi(absi(((p.pitch - pt + 0x400) & 0x7FF) - 0x400),
					maxi(absi(((p.heading - hd + 0x400) & 0x7FF) - 0x400), absi(((p.roll - rl + 0x400) & 0x7FF) - 0x400)))
				drift = maxi(drift, d)
				cases += 1
	print("no turn: the angles read back within %d units in %d cases" % [drift, cases])

	# One turn at a time from level, heading 0.
	for c in [["nose (d0 = -16)", -16, 0, 0, 0], ["yaw (d1 = -16)", 0, -16, 0, 0], ["roll (d2 = -16)", 0, 0, -16, 0],
			["bank turn (w0 = 16)", 0, 0, 0, 16]]:
		p.pitch = 0
		p.heading = 0
		p.roll = 0
		p._build_matrix()
		for i in 4:
			p._attitude(c[1], c[2], c[3], c[4])
		print("%s x4: pitch %d heading %d roll %d" % [c[0], p._pitch_angle(), (p.heading + 0x400 & 0x7FF) - 0x400, p._roll_angle()])

	# A held right stick at speed 1500 for 8 frames: the roll builds up.
	p.pitch = 0
	p.heading = 0x100
	p.roll = 0
	p._build_matrix()
	var rolls := []
	for i in 8:
		p._air_controls(127, 0, 0, 1500)
		rolls.append(p._roll_angle())
	print("right stick, speed 1500: roll %s, heading now %d" % [rolls, p.heading])

	# Touchdown limits on the raw words (0x1589A..0x158BA).
	var out := []
	for pr in [[0, 0], [0x1B, 0], [0x1C, 0], [0x78D, 0], [0x78E, 0], [0, 0x70], [0, 0x71], [0, 0x790]]:
		var q := Aircraft.new(Game.exe, Game.map, Game.shapes, 6)
		q.on_ground = false
		q.pitch = pr[0]
		q.roll = pr[1]
		q._build_matrix()
		q.y = 0
		q._v = [0, 50 << 16, 0]
		q._ground_contact()
		out.append("%x/%x %s" % [pr[0], pr[1], q.crashed if q.crashed != "" else "down"])
	print("touchdown: ", ", ".join(out))
	quit()
