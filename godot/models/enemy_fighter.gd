extends RefCounted
## Port (the modern look): the computer's fork-nosed aircraft (shape 20; bolts
## and missiles, some with bombs) in higher detail, in the original's envelope
## (x +-750, y -166..167, z -1000..1000). It keeps the original's make-up: two
## long hulls side by side, each a diamond in section running to a needle
## point ahead, a flat bridge between them at the back, and wings swept back
## and up from the hulls' outer sides. The bridge carries the pilot's pod.

const P := preload("enemy_parts.gd")
# A hull's stations: z, its size (of 125 each way from its middle line).
const HULL_ST := [[-1000, 0.03], [-860, 0.2], [-520, 0.46], [-111, 0.72], [333, 1.0], [700, 0.8], [900, 0.56]]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	for s in [-1.0, 1.0]:
		_hull(k, s)
		_wing(k, s)
	# The bridge between the hulls, its leading edge lit.
	k.slab([Vector3(-190, -41, -150), Vector3(190, -41, -150), Vector3(160, -41, 420), Vector3(-160, -41, 420)],
		[30, 30, 44, 44], Vector3.UP, P.HULL_TOP, P.BELLY, P.TRIM)
	k.box(Vector3(-150, -46, -156), Vector3(150, -36, -149), P.GLOW)
	for x in [-90.0, 90.0]:
		k.box(Vector3(x - 26, -22, 180), Vector3(x + 26, -14, 390), P.TRIM)
		k.box(Vector3(x - 18, -15, 200), Vector3(x + 18, -11, 370), P.HOT)
	# The pilot's pod on it.
	var pod := []
	for t in [[-330, 6, 6, -36], [-260, 34, 24, -30], [-120, 52, 46, -14], [60, 50, 48, -8], [260, 26, 20, -20]]:
		pod.append(P.ring(Vector3(0, t[3], 0), t[0], t[1], t[2]))
	k.loft(pod, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= pod.size():
			return P.TRIM
		if q >= 0 and q <= 2 and (i == 1 or i == 2):
			return P.GLASS
		return P.HULL if q < 4 else P.BELLY)
	return k.commit(ModelKit.material())


static func _hull(k: ModelKit, s: float) -> void:
	var c := Vector3(250, -41, 0)
	var rings := []
	for t in HULL_ST:
		var f: float = t[1] * 125.0
		var z: float = t[0]
		# A diamond with its corners cut.
		rings.append(P.mir([c + Vector3(f, -f * 0.12, z), c + Vector3(f, f * 0.12, z), c + Vector3(f * 0.16, f, z),
			c + Vector3(-f * 0.16, f, z), c + Vector3(-f, f * 0.12, z), c + Vector3(-f, -f * 0.12, z),
			c + Vector3(-f * 0.16, -f, z), c + Vector3(f * 0.16, -f, z)], s))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return P.DARK
		if i == 0 or i == 5:
			return P.TRIM  # the needle and the tail in black
		if q == 0 or q == 4:
			return P.GLOW if i >= 2 and i <= 3 else P.TRIM  # a light down each side's edge
		if q >= 1 and q <= 3:
			return P.HULL_TOP
		return P.HULL if q == 5 or q == 7 else P.BELLY)
	P.nozzle(k, ModelKit.mx(c, s), 985, 62, 62, 110)
	# A gun under each hull, an intake over it.
	P.tube(k, [P.ring(ModelKit.mx(Vector3(250, -128, 0), s), -420, 9, 9, 6), P.ring(ModelKit.mx(Vector3(250, -128, 0), s), 40, 14, 14, 6)],
		P.DARK, P.GLOW)
	P.box(k, s, Vector3(214, 30, 60), Vector3(286, 82, 150), P.HULL)
	P.box(k, s, Vector3(222, 44, 56), Vector3(278, 76, 62), P.DARK)


static func _wing(k: ModelKit, s: float) -> void:
	var up := Vector3(-0.42 * s, 0.9, 0).normalized()
	var r0 := Vector3(340, -30, 300)
	var r1 := Vector3(300, -30, 860)
	var t0 := Vector3(750, 155, 750)
	var t1 := Vector3(750, 162, 930)
	var m0 := r0.lerp(t0, 0.7)
	var m1 := r1.lerp(t1, 0.7)
	k.slab(P.mir([r0, m0, m1, r1], s), [40, 18, 18, 30], up, P.HULL_TOP, P.BELLY, P.HULL)
	k.slab(P.mir([m0, t0, t1, m1], s), [18, 8, 8, 18], up, P.TRIM, P.TRIM, P.TRIM)
	P.bar(k, ModelKit.mx(r0 + Vector3(0, 2, -8), s), ModelKit.mx(t0 + Vector3(0, 0, -8), s), 10, 8, P.GLOW)
	# The tip's missile rail.
	var c := ModelKit.mx(Vector3(738, 150, 0), s)
	P.tube(k, [P.ring(c, 640, 3, 3, 6), P.ring(c, 700, 13, 13, 6), P.ring(c, 960, 13, 13, 6)], P.PANEL, P.HOT)
