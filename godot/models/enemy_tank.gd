extends RefCounted
## Port (the modern look): the computer's tank (shape 18) in higher detail, in
## the original's envelope (x +-416, y -177..176, z -731..732). It keeps the
## original's make-up: a broad slab of a hull, its nose a long ramp, widest
## along a line low on its sides and cut in under it; a big wedge of a turret
## that covers most of the deck; one long gun from the turret's top out to the
## nose.

const P := preload("enemy_parts.gd")
# The hull: z, deck half width, deck height, half width at the widest line, its height.
const HULL_ST := [[-731, 372, -62, 416, -80], [-607, 354, 8, 412, -70], [-387, 339, 38, 416, -60],
	[617, 339, 38, 416, -60], [732, 372, -40, 416, -80]]
# The turret: z, foot half width (y 38), roof half width, roof height.
const TURRET_ST := [[-330, 250, 90, 70], [-120, 306, 146, 160], [304, 306, 142, 160], [372, 280, 110, 110]]
const GUN := Vector3(0, 135, 0)


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for h in HULL_ST:
		var z: float = h[0]
		rings.append([Vector3(-h[1], h[2], z), Vector3(h[1], h[2], z), Vector3(h[3], h[4], z), Vector3(h[3] - 12, h[4] - 32, z),
			Vector3(-h[3] + 12, h[4] - 32, z), Vector3(-h[3], h[4], z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return P.HULL
		if q == 0:
			return P.HULL_TOP
		if q == 2 or q == 4:
			return P.TRIM
		return P.BELLY if q == 3 else P.HULL)
	k.box(Vector3(-230, -150, -600), Vector3(230, -90, 640), P.BELLY)
	for s in [-1.0, 1.0]:
		_track(k, s)
		# Lights in the nose, a light down the side, exhausts at the tail, black chevrons on the ramp.
		P.box(k, s, Vector3(250, -84, -738), Vector3(350, -70, -728), P.GLOW)
		P.bar(k, ModelKit.mx(Vector3(381, -8, -380), s), ModelKit.mx(Vector3(381, -8, 600), s), 10, 10, P.GLOW)
		P.box(k, s, Vector3(170, -40, 690), Vector3(300, 0, 722), P.DARK)
		P.box(k, s, Vector3(180, -34, 720), Vector3(290, -8, 727), P.HOT)
		k.slab(P.mir([Vector3(60, 21, -520), Vector3(300, 12, -590), Vector3(300, 20, -530), Vector3(60, 29, -460)], s),
			[4, 4, 4, 4], Vector3(0, 0.99, -0.135).normalized(), P.TRIM, P.TRIM, P.TRIM)
		# Skirt plates over the tracks.
		for i in 5:
			var z := -560.0 + i * 235.0
			P.box(k, s, Vector3(404, -128, z), Vector3(415, -66, z + 215), P.HULL if i % 2 == 0 else P.BELLY)
	# The engine deck behind the turret.
	k.box(Vector3(-240, 36, 420), Vector3(240, 46, 610), P.TRIM)
	for i in 5:
		k.box(Vector3(-220, 45, 436 + i * 34), Vector3(220, 50, 450 + i * 34), P.PANEL)
	_turret(k)
	_gun(k)
	return k.commit(ModelKit.material())


static func _track(k: ModelKit, s: float) -> void:
	var rings := []
	for t in [[-690, -96, -112], [-600, -92, -177], [580, -92, -177], [690, -96, -120]]:
		var z: float = t[0]
		rings.append(P.mir([Vector3(236, t[1], z), Vector3(402, t[1], z), Vector3(402, t[2], z), Vector3(236, t[2], z)], s))
	P.tube(k, rings, P.TREAD, P.TREAD)
	var z := -580.0
	while z < 570.0:
		P.box(k, s, Vector3(232, -180, z), Vector3(407, -168, z + 18), P.DARK)
		z += 52.0
	for i in 5:  # the road wheels' hubs
		var c := ModelKit.mx(Vector3(402, -146, -480 + i * 240), s)
		P.box(k, s, Vector3(400, -160, c.z - 16), Vector3(408, -132, c.z + 16), P.PANEL)


static func _turret(k: ModelKit) -> void:
	var rings := []
	for t in TURRET_ST:
		var z: float = t[0]
		var mw := lerpf(t[1], t[2], 0.35)
		rings.append([Vector3(-t[1], 36, z), Vector3(-mw - 24, lerpf(38, t[3], 0.55), z), Vector3(-t[2], t[3], z),
			Vector3(t[2], t[3], z), Vector3(mw + 24, lerpf(38, t[3], 0.55), z), Vector3(t[1], 36, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return P.TRIM
		return P.HULL_TOP if q == 2 or (i == 0 and q < 5) else P.HULL)
	# The commander's cupola, sensors, a black band across the roof.
	P.tube(k, [P.disc(Vector3(-70, 158, 170), 48), P.disc(Vector3(-70, 172, 170), 40)], P.PANEL, P.TRIM)
	k.box(Vector3(-92, 160, 116), Vector3(-48, 174, 124), P.GLOW)
	k.box(Vector3(-144, 158, 40), Vector3(144, 163, 78), P.TRIM)
	k.box(Vector3(60, 158, 180), Vector3(110, 176, 230), P.TRIM)
	k.box(Vector3(64, 163, 176), Vector3(106, 173, 181), P.HOT)
	for s in [-1.0, 1.0]:
		# A rack of missile tubes on each shoulder.
		for i in 3:
			var c := ModelKit.mx(Vector3(196 + i * 34, 112 - i * 24, 0), s)
			P.tube(k, [P.ring(c, -40, 15, 15, 6), P.ring(c, 180, 15, 15, 6)], P.PANEL, P.HOT)


static func _gun(k: ModelKit) -> void:
	k.box(Vector3(-62, 88, -300), Vector3(62, 158, -150), P.HULL)
	k.box(Vector3(-46, 100, -320), Vector3(46, 156, -298), P.TRIM)
	P.tube(k, [P.ring(GUN, -300, 24, 24), P.ring(GUN, -480, 20, 20), P.ring(GUN, -660, 17, 17)], P.PANEL, P.DARK)
	P.tube(k, [P.ring(GUN, -430, 28, 28), P.ring(GUN, -390, 28, 28)], P.TRIM, P.TRIM)
	P.tube(k, [P.ring(GUN, -704, 25, 25), P.ring(GUN, -640, 25, 25)], P.TRIM, P.GLOW)
