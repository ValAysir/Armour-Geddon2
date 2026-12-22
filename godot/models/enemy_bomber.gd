extends RefCounted
## Port (the modern look): the computer's dart-nosed aircraft (shape 22;
## missiles, bolts, bombs on raids) in higher detail, in the original's
## envelope (x +-750, y -167..166, z -1000..1000). It keeps the original's
## make-up: a flat arrow of a body widening from a needle nose, the cockpit a
## peak on it well forward, a deep box of a belly at the back, short wings and
## two upright fins at the body's sides.

const P := preload("enemy_parts.gd")
# The body: z, half width at the chine (y -83), deck half width, deck height, belly half width, belly.
const BODY := [[-1000, 4, 2, -80, 2, -86], [-683, 62, 30, -56, 34, -98], [-420, 108, 56, -30, 62, -112],
	[-50, 266, 130, -24, 170, -134], [157, 266, 170, -22, 212, -167], [820, 266, 190, -34, 212, -167],
	[950, 252, 180, -46, 196, -150]]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for b in BODY:
		var z: float = b[0]
		rings.append([Vector3(-b[2], b[3], z), Vector3(b[2], b[3], z), Vector3(b[1], -78, z), Vector3(b[1], -90, z),
			Vector3(b[4], b[5], z), Vector3(-b[4], b[5], z), Vector3(-b[1], -90, z), Vector3(-b[1], -78, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return P.DARK
		if i == 0:
			return P.TRIM
		if q == 0:
			return P.HULL_TOP
		if q == 2 or q == 6:
			return P.GLOW if i >= 1 and i <= 2 else P.TRIM
		return P.BELLY if q >= 3 and q <= 5 else P.HULL)
	# The cockpit's peak, its glass, the spine behind it.
	var spine := []
	for t in [[-640, 6, -58, -52], [-420, 44, -34, 4], [-300, 50, -30, 12], [-60, 46, -26, 6], [640, 24, -36, -8]]:
		var z: float = t[0]
		spine.append([Vector3(-t[1], t[2], z), Vector3(-t[1] * 0.45, t[3], z), Vector3(t[1] * 0.45, t[3], z), Vector3(t[1], t[2], z)])
	k.loft(spine, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= spine.size() or q == 3:
			return P.TRIM
		return P.GLASS if i <= 1 else P.HULL)
	for s in [-1.0, 1.0]:
		_side(k, s)
	# The bomb bay's doors under the belly, lit at the edges.
	k.box(Vector3(-110, -170, 260), Vector3(110, -165, 680), P.DARK)
	for x in [-114.0, 0.0, 114.0]:
		k.box(Vector3(x - 4, -172, 260), Vector3(x + 4, -164, 680), P.GLOW)
	return k.commit(ModelKit.material())


static func _side(k: ModelKit, s: float) -> void:
	var w0 := Vector3(255, -83, 230)
	var w1 := Vector3(255, -83, 900)
	k.slab(P.mir([w0, Vector3(600, -83, 385), Vector3(600, -83, 780), w1], s), [34, 18, 18, 30], Vector3.UP,
		P.HULL_TOP, P.BELLY, P.HULL)
	k.slab(P.mir([Vector3(600, -83, 385), Vector3(750, -83, 452), Vector3(750, -83, 737), Vector3(600, -83, 780)], s),
		[18, 8, 8, 18], Vector3.UP, P.TRIM, P.TRIM, P.TRIM)
	P.bar(k, ModelKit.mx(w0 + Vector3(0, 0, -5), s), ModelKit.mx(Vector3(750, -83, 445), s), 10, 7, P.GLOW)
	# The fin, black at the top, a light behind.
	var f := [Vector3(266, -70, 474), Vector3(266, 95, 750), Vector3(266, 95, 985), Vector3(266, -70, 960)]
	k.slab(P.mir(f, s), [22, 14, 14, 22], Vector3.RIGHT, P.HULL, P.HULL, P.TRIM)
	k.slab(P.mir([f[1], Vector3(266, 166, 880), Vector3(266, 166, 1000), f[2]], s), [14, 8, 8, 14], Vector3.RIGHT,
		P.TRIM, P.TRIM, P.TRIM)
	P.box(k, s, Vector3(260, 140, 994), Vector3(272, 164, 1002), P.GLOW)
	# An intake beside the spine, the engine behind it.
	P.box(k, s, Vector3(88, -34, 20), Vector3(176, 14, 320), P.HULL)
	P.box(k, s, Vector3(96, -20, 14), Vector3(168, 8, 22), P.DARK)
	P.box(k, s, Vector3(100, 13, 60), Vector3(164, 17, 300), P.PANEL)
	P.nozzle(k, ModelKit.mx(Vector3(108, -98, 0), s), 992, 70, 42, 70)
	# A missile under each wing.
	var c := ModelKit.mx(Vector3(430, -122, 0), s)
	P.tube(k, [P.ring(c, 270, 2, 2, 6), P.ring(c, 330, 17, 17, 6), P.ring(c, 680, 17, 17, 6)], P.PANEL, P.HOT)
	P.box(k, s, Vector3(424, -110, 440), Vector3(436, -90, 600), P.TRIM)
