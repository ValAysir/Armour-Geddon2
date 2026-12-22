extends RefCounted
## Port (the modern look): the RTV (design 3, shape 8) in higher detail, in
## the original's envelope (x +-165, y -148..149, z -401..400) so it sits
## where the original does; the original's data still does the driving, the
## hits and the hardpoints. It keeps the original's make-up:
## - a cab at the front, its face sloping back to a high roof, a band of
##   windscreen across the slope;
## - a long box of a cargo body behind it, its roof a little lower;
## - two big wheels down each side (the original's hexagons at z -225 and 226)
##   under a dark chassis.
## Sci-fi in the finish, as the others: gunmetal, orange markings, cyan
## strips; the cargo pod ribbed and armoured, the wheels' hubs glowing.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const TYRE := Color(0.08, 0.08, 0.09)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLASS := Color(0.08, 0.22, 0.32, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

# The cab's stations: z, top, bottom (x +-165, the top edges chamfered).
const CAB := [[-401, 39, -47], [-381, 60, -62], [-340, 100, -74], [-301, 141, -74], [-182, 149, -74], [-150, 138, -74]]
const SCREEN := 1  # the faces from z -381 to -340: the windscreen band
# The wheels: centre z, radius (their centres at y -74, the body's floor).
const WHEELS := [[-225, 74], [226, 78]]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	# The cab.
	var rings := []
	for c in CAB:
		var z: float = c[0]
		var top: float = c[1]
		var bot: float = c[2]
		var ch := minf(22.0, (top - bot) * 0.2)
		rings.append([Vector3(-140, top, z), Vector3(140, top, z), Vector3(165, top - ch, z), Vector3(165, bot, z),
			Vector3(-165, bot, z), Vector3(-165, top - ch, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return HULL if i < 0 else DARK
		if i == SCREEN and (q == 0 or q == 1 or q == 5):
			return GLASS
		if q == 0:
			return HULL_TOP
		if q == 4:
			return BELLY
		return HULL)
	# The cargo pod behind it.
	var pod := []
	for z in [-150.0, 384.0, 400.0]:
		var top := 129.0 if z < 390.0 else 112.0
		pod.append([Vector3(-150, top, z), Vector3(150, top, z), Vector3(165, top - 15, z), Vector3(165, -74, z),
			Vector3(-165, -74, z), Vector3(-165, top - 15, z)])
	k.loft(pod, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= pod.size():
			return HULL
		if q == 0:
			return HULL_TOP
		if q == 4:
			return BELLY
		return PANEL if i == 0 else HULL)
	# The chassis under it all.
	k.box(Vector3(-128, -112, -380), Vector3(128, -74, 380), DARK)
	k.box(Vector3(-150, -100, -401), Vector3(150, -60, -388), HULL_TOP)  # the front bumper
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		var b := func(a: Vector3, c: Vector3, col: Color) -> void:
			k.box(m.call(a).min(m.call(c)), m.call(a).max(m.call(c)), col)
		# Headlights in the cab's face, a light strip along the cab's roof edge.
		b.call(Vector3(100, -40, -403), Vector3(150, -24, -399), GLOW)
		b.call(Vector3(150, 128, -300), Vector3(158, 133, -160), GLOW)
		# The cab's side window and door line.
		k.slab([m.call(Vector3(167, 60, -330)), m.call(Vector3(167, 118, -290)), m.call(Vector3(167, 118, -200)),
			m.call(Vector3(167, 60, -200))], [3, 3, 3, 3], Vector3(s, 0, 0), GLASS, GLASS, DARK)
		b.call(Vector3(165, -70, -196), Vector3(169, 118, -192), DARK)
		# The cargo pod's ribs, its orange band and the light strip along its top.
		var z := -120.0
		while z < 380.0:
			b.call(Vector3(165, -70, z), Vector3(171, 120, z + 10), HULL_TOP)
			z += 62.0
		b.call(Vector3(165, -40, -146), Vector3(170, -22, 382), ACCENT)
		b.call(Vector3(160, 118, -146), Vector3(168, 123, 382), GLOW)
		# Marker lights at the pod's back corners, the tail lights below.
		b.call(Vector3(140, 96, 398), Vector3(160, 110, 403), HOT)
		b.call(Vector3(110, -62, 401), Vector3(160, -46, 405), HOT)
		for w in WHEELS:
			_wheel(k, s, w[0], w[1])
	# The pod's back doors, its roof vents and a beacon on the cab.
	k.box(Vector3(-2, -70, 400), Vector3(2, 108, 404), DARK)
	for x in [-120.0, 4.0]:
		k.box(Vector3(x, -66, 401), Vector3(x + 116, 104, 403), PANEL)
	for z in [-60.0, 120.0, 300.0]:
		k.box(Vector3(-70, 129, z), Vector3(70, 137, z + 40), DARK)
	k.box(Vector3(-14, 149, -250), Vector3(14, 160, -222), ACCENT)
	k.box(Vector3(-8, 160, -244), Vector3(8, 166, -228), HOT)
	return k.commit(ModelKit.material())


## A wheel on side s at z: a twelve-sided tyre (its axle along x, centre y -74),
## a rim, a glowing hub; an arch over it in the body's side.
static func _wheel(k: ModelKit, s: float, z: float, r: float) -> void:
	var c := Vector3(0, -74, z)
	var outer := 170.0
	var inner := 120.0
	k.loft([_ring12(c, inner, r * 0.9), _ring12(c, inner + 6, r), _ring12(c, outer - 6, r), _ring12(c, outer, r * 0.9)].map(
		func(ring: Array) -> Array: return ring.map(func(v: Vector3) -> Vector3: return ModelKit.mx(v, s))),
		func(_i: int, _q: int, _m: Vector3) -> Color: return TYRE)
	k.loft([_ring12(c, outer + 1, r * 0.6), _ring12(c, outer + 4, r * 0.5)].map(
		func(ring: Array) -> Array: return ring.map(func(v: Vector3) -> Vector3: return ModelKit.mx(v, s))),
		func(_i: int, _q: int, _m: Vector3) -> Color: return PANEL)
	k.loft([_ring12(c, outer + 4, r * 0.24), _ring12(c, outer + 6, r * 0.2)].map(
		func(ring: Array) -> Array: return ring.map(func(v: Vector3) -> Vector3: return ModelKit.mx(v, s))),
		func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW)
	# The arch: a dark band round the top of the wheel, standing off the side.
	var arch := []
	for i in 7:
		var a := PI * i / 6.0
		arch.append(Vector3(0, -74 + sin(a) * (r + 10), z + cos(a) * (r + 10)))
	for i in 6:
		var p0: Vector3 = arch[i]
		var p1: Vector3 = arch[i + 1]
		k.quad(ModelKit.mx(Vector3(166, p0.y, p0.z), s), ModelKit.mx(Vector3(166, p1.y, p1.z), s),
			ModelKit.mx(Vector3(172, p1.y, p1.z), s), ModelKit.mx(Vector3(172, p0.y, p0.z), s), DARK,
			ModelKit.mx(Vector3(169, -74, z), s))


## Twelve points round the x axis through c, at x, radius r.
static func _ring12(c: Vector3, x: float, r: float) -> Array:
	var ring := []
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		ring.append(Vector3(x, c.y + sin(a) * r, c.z + cos(a) * r))
	return ring
