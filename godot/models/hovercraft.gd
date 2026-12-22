extends RefCounted
## Port (the modern look): the hovercraft (design 4, shape 2) in higher
## detail, in the original's envelope (x +-440, y -139..140, z -612..612) so
## it sits where the original does; the original's data still does the
## driving, the hits and the hardpoints. It keeps the original's make-up:
## - a wide flat hull on a deep skirt that stands out round it (x +-440);
## - a broad deck, its front sloping down to the nose, and a big glass canopy
##   set into it from the nose's slope back to mid-deck;
## - two vanes at the back leaning outward (the original's, to x +-262, y 140).
## Sci-fi in the finish, as the others: gunmetal, orange markings, cyan
## strips; lift vents glowing round the skirt's foot, twin thrusters glowing
## in the two long thrusters at the stern.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const SKIRT := Color(0.09, 0.09, 0.1)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLASS := Color(0.08, 0.22, 0.32, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

# The lower hull and skirt: z, hull half width and height at its top edge,
# skirt half width and the height of its top, the skirt's foot.
const LOWER := [[-612, 300, -84, 330, -92, -139], [-556, 370, -40, 400, -58, -139], [-443, 385, -30, 440, -45, -139],
	[477, 385, -30, 440, -45, -139], [557, 385, -30, 440, -45, -100], [572, 368, -32, 404, -50, -80]]
# The deck: z, its height, its half width (down to y -30 at x +-385).
const DECK := [[-556, -40, 296], [-527, -27, 300], [-431, 20, 330], [-116, 25, 330], [572, 25, 330]]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for l in LOWER:
		var z: float = l[0]
		rings.append([Vector3(-l[1], l[2], z), Vector3(l[1], l[2], z), Vector3(l[3], l[4], z), Vector3(l[3], l[5], z),
			Vector3(-l[3], l[5], z), Vector3(-l[3], l[4], z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return SKIRT
		match q:
			0:
				return HULL
			1, 5:
				return HULL  # the skirt's top, sloping out from the hull
			2, 4:
				return SKIRT  # the skirt's wall
		return BELLY)
	var deck := []
	for d in DECK:
		var z: float = d[0]
		deck.append([Vector3(-d[2], d[1], z), Vector3(d[2], d[1], z), Vector3(385, -30, z), Vector3(-385, -30, z)])
	k.loft(deck, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= deck.size():
			return HULL
		if q == 0:
			return HULL_TOP
		if q == 2:
			return BELLY
		return HULL)
	_canopy(k)
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		var b := func(a: Vector3, c: Vector3, col: Color) -> void:
			k.box(m.call(a).min(m.call(c)), m.call(a).max(m.call(c)), col)
		# Lift vents glowing along the skirt's foot, a cyan strip along the deck's edge.
		var z := -420.0
		while z < 460.0:
			b.call(Vector3(436, -139, z), Vector3(444, -128, z + 50), GLOW)
			z += 70.0
		b.call(Vector3(326, 22, -420), Vector3(334, 28, 560), GLOW)
		# An orange stripe along the skirt's top, and one round the bow's corner.
		b.call(Vector3(408, -40, -400), Vector3(414, -34, 460), ACCENT)
		b.call(Vector3(290, -40, -560), Vector3(372, -34, -552), ACCENT)
		# Side intakes on the hull, headlights in the nose.
		b.call(Vector3(384, -28, -60), Vector3(390, 10, 140), DARK)
		for i in 4:
			b.call(Vector3(386, -24 + i * 9, -56), Vector3(392, -20 + i * 9, 136), HULL_TOP)
		b.call(Vector3(220, -80, -616), Vector3(300, -66, -608), GLOW)
		_vane(k, s)
		_thruster(k, m.call(Vector3(300, 6, 0)))
	# Panel lines across the deck, a hatch and a sensor dome behind the canopy.
	for z in [40.0, 260.0, 480.0]:
		k.box(Vector3(-326, 24, z), Vector3(326, 28, z + 4), DARK)
	k.box(Vector3(-70, 24, -100), Vector3(70, 34, -20), PANEL)
	k.loft([_disc(Vector3(-200, 25, 120), 34), _disc(Vector3(-200, 50, 120), 22), _disc(Vector3(-200, 58, 120), 8)],
		func(i: int, _q: int, _m: Vector3) -> Color: return GLOW if i >= 1 else HULL_TOP)
	return k.commit(ModelKit.material())


## The canopy (the original's: x +-257, from the nose's slope at z -527 up to
## the deck at z -431 and on to z -145): one sheet of glass.
static func _canopy(k: ModelKit) -> void:
	var n1 := Vector3(0, 96, -47).normalized()  # the sloping pane's outward normal
	var lift := Vector3(0, 3, 0)
	k.slab([Vector3(-257, -27, -527) + n1 * 3, Vector3(257, -27, -527) + n1 * 3, Vector3(257, 20, -431) + n1 * 3,
		Vector3(-257, 20, -431) + n1 * 3], [3, 3, 3, 3], n1, GLASS, GLASS, DARK)
	k.slab([Vector3(-257, 20, -431) + lift, Vector3(257, 20, -431) + lift, Vector3(257, 25, -145) + lift,
		Vector3(-257, 25, -145) + lift], [3, 3, 3, 3], Vector3.UP, GLASS, GLASS, DARK)


## A vane on side s (the original's: its root on the deck at x 163, z 307..556,
## leaning out to x 262, y 140, z 501..580), orange at the top, a light at its tip.
static func _vane(k: ModelKit, s: float) -> void:
	var r0 := ModelKit.mx(Vector3(163, 26, 300), s)
	var r1 := ModelKit.mx(Vector3(163, 26, 560), s)
	var t0 := ModelKit.mx(Vector3(262, 140, 500), s)
	var t1 := ModelKit.mx(Vector3(262, 140, 600), s)
	var n := (t0 - r0).cross(Vector3.BACK).normalized()
	var m0 := r0.lerp(t0, 0.72)
	var m1 := r1.lerp(t1, 0.72)
	k.slab([r0, m0, m1, r1], [18, 12, 12, 18], n, HULL, HULL, DARK)
	k.slab([m0, t0, t1, m1], [12, 8, 8, 12], n, ACCENT, ACCENT, DARK)
	k.box(t1 - Vector3(6, 6, 30), t1 + Vector3(6, 6, 0), GLOW)
	k.box(r0 - Vector3(14, 2, 0), r1 + Vector3(14, 10, 0), HULL_TOP)  # its foot on the deck


## A thruster (as the fighter's booster, two of them): a long eight-sided pod
## low along the deck's back edge, an intake glowing at its front, orange
## bands, and at the back a dark nozzle can, its hot rim and glowing core.
static func _thruster(k: ModelKit, c: Vector3) -> void:
	var st := [[250, 16, 10], [280, 40, 26], [330, 46, 30], [540, 46, 30], [590, 42, 28], [606, 38, 25]]
	var rings := []
	for t in st:
		rings.append(_pod(c, t[0], t[1], t[2]))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i <= 0 or i >= rings.size():
			return DARK  # the ends, closed
		if i == 3 and (q == 0 or q == 3 or q == 4 or q == 7):
			return ACCENT  # bands on its sides toward the back
		return HULL_TOP if q >= 4 else HULL)
	k.loft([_pod(c, 248, 14, 8), _pod(c, 258, 9, 5)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW)
	k.loft([_pod(c, 604, 36, 24), _pod(c, 622, 34, 22)], func(_i: int, _q: int, _m: Vector3) -> Color: return DARK, false)
	k.loft([_pod(c, 622, 34, 22), _pod(c, 622, 28, 18)], func(_i: int, _q: int, _m: Vector3) -> Color: return HOT, false)
	k.loft([_pod(c, 622, 28, 18), _pod(c, 616, 22, 14)], func(_i: int, _q: int, _m: Vector3) -> Color: return HOT, false)
	k.loft([_pod(c, 616, 22, 14), _pod(c, 612, 10, 6)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW)


## Eight points round the z axis through c at z, half width hw, half height hh.
static func _pod(c: Vector3, z: float, hw: float, hh: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(Vector3(c.x + cos(a) * hw, c.y + sin(a) * hh, z))
	return ring


## Eight points round the z axis through c, at z, radius r.
static func _ring(c: Vector3, z: float, r: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(Vector3(c.x + cos(a) * r, c.y + sin(a) * r, z))
	return ring


static func _disc(c: Vector3, r: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
	return ring
