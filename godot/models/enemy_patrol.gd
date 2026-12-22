extends RefCounted
## Port (the modern look): the computer's patrol craft (shape 19) in higher
## detail, in the original's envelope (x and z +-1000, y -250..250). It keeps
## the original's make-up, the same on all four sides: a pyramid on top, its
## eaves standing out over a narrow waist, a foot flaring out below, and four
## flat arms sloping down from it to the ends of a cross. Here a lifter
## burns under each arm's end and a red eye looks out of each side.

const P := preload("enemy_parts.gd")


## The corners of a square of half size r at height y, its corners cut by c.
static func _sq(r: float, y: float, c := 0.2) -> Array:
	var a := r * (1.0 - c)
	return [Vector3(a, y, -r), Vector3(r, y, -a), Vector3(r, y, a), Vector3(a, y, r),
		Vector3(-a, y, r), Vector3(-r, y, a), Vector3(-r, y, -a), Vector3(-a, y, -r)]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := [_sq(262, -178), _sq(285, -150), _sq(214, -35), _sq(357, 24), _sq(357, 44), _sq(180, 142), _sq(70, 206), _sq(26, 226)]
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0:
			return P.BELLY
		if i >= rings.size() or i == 6:
			return P.TRIM
		var flat := q % 2 == 1  # a side; the cut corners between are black
		match i:
			0:
				return P.TRIM
			1:
				return P.HULL
			2:
				return P.BELLY
			3:
				return P.GLOW
			4:
				return P.HULL_TOP if flat else P.TRIM
		return P.HULL if flat else P.TRIM)
	k.box(Vector3(-9, 220, -9), Vector3(9, 242, 9), P.DARK)
	k.box(Vector3(-14, 238, -14), Vector3(14, 250, 14), P.GLOW)
	k.box(Vector3(-150, -196, -150), Vector3(150, -176, 150), P.TRIM)  # its bomb bay
	k.box(Vector3(-110, -200, -110), Vector3(110, -194, 110), P.HOT)
	for n in 4:
		_arm(k, Basis(Vector3.UP, TAU * n / 4.0))
	return k.commit(ModelKit.material())


## The arm toward -z, turned by b.
static func _arm(k: ModelKit, b: Basis) -> void:
	var t := func(pts: Array) -> Array: return pts.map(func(p: Vector3) -> Vector3: return b * p)
	var up: Vector3 = b * Vector3(0, 0.995, -0.1).normalized()
	k.slab(t.call([Vector3(-250, -160, -270), Vector3(-118, -214, -820), Vector3(118, -214, -820), Vector3(250, -160, -270)]),
		[34, 24, 24, 34], up, P.HULL_TOP, P.BELLY, P.TRIM)
	k.slab(t.call([Vector3(-40, -138, -290), Vector3(-26, -198, -800), Vector3(26, -198, -800), Vector3(40, -138, -290)]),
		[10, 8, 8, 10], up, P.TRIM, P.TRIM, P.TRIM)
	# The lifter at its end.
	var c := Vector3(0, -216, -866)
	var body := [P.disc(c + Vector3(0, -30, 0), 112, 10), P.disc(c + Vector3(0, -6, 0), 132, 10),
		P.disc(c + Vector3(0, 22, 0), 118, 10), P.disc(c + Vector3(0, 38, 0), 60, 10)]
	k.loft(body.map(func(r: Array) -> Array: return t.call(r)), func(i: int, _q: int, _m: Vector3) -> Color:
		if i < 0:
			return P.DARK
		if i >= 4:
			return P.PANEL
		return [P.TRIM, P.HULL, P.HULL_TOP][i])
	var foot := c + Vector3(0, -33, 0)
	P.band(k, t.call(P.disc(foot, 100, 10)), t.call(P.disc(foot, 66, 10)), P.HOT, Vector3.DOWN)
	P.face(k, t.call(P.disc(foot, 66, 10)), P.GLOW, Vector3.DOWN)
	# The eye in the pyramid's side.
	var n := Vector3(0, 0.87, -0.49)
	k.slab(t.call([Vector3(-110, 66, -322), Vector3(110, 66, -322), Vector3(66, 116, -232), Vector3(-66, 116, -232)]),
		[8, 8, 8, 8], b * n, P.TRIM, P.TRIM, P.TRIM)
	k.slab(t.call([Vector3(-72, 78, -307), Vector3(72, 78, -307), Vector3(48, 104, -260), Vector3(-48, 104, -260)]),
		[18, 18, 18, 18], b * n, P.GLOW, P.GLOW, P.GLOW)
	# The guns under the eaves.
	for x in [-90.0, 90.0]:
		P.bar(k, b * Vector3(x, -62, -200), b * Vector3(x, -62, -400), 22, 22, P.PANEL)
		P.bar(k, b * Vector3(x, -62, -400), b * Vector3(x, -62, -408), 14, 14, P.GLOW)
