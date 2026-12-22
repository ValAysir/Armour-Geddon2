extends RefCounted
## Port (the modern look): the bomber (design 5, shape 6) in higher detail,
## in the original's envelope (x +-900, y -128..128, z -800..800) so it sits
## where the original does; the original's data still does the flying, the
## hits and the hardpoints. It keeps the original's make-up:
## - a flying wing: a long flat centre body from a needle nose to the tail,
##   deepest under the cockpit (its keel to y -128), the glass near the nose;
## - broad swept wings from the body to the tips (x 815), each tip turned up
##   in a fin (to x 900, y 19);
## - two tail fins leaning out from the back of the body (to x 340, y 128);
## - the dark panels beside the body (here engine intakes) and the yellow ones
##   under the tail (here two engines, booster-like as the fighter's).
## Sci-fi in the finish, as the others: gunmetal, orange markings, cyan strips.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLASS := Color(0.08, 0.22, 0.32, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

# The body's stations: z, chine half width (at the wing plane, y -54),
# shoulder half width and height, ridge height, keel height.
const BODY := [
	[-800, 3, 2, -52, -50, -56], [-680, 30, 18, -38, -30, -66], [-600, 54, 36, -30, -22, -74],
	[-537, 72, 48, -22, -12, -82], [-455, 110, 64, -10, 0, -96], [-380, 140, 86, -4, 6, -106],
	[-268, 176, 112, 2, 12, -118], [-171, 214, 140, -2, 8, -128],
	[195, 280, 170, -6, 4, -108], [496, 160, 104, -20, -8, -84], [676, 64, 42, -40, -30, -62],
	[800, 4, 3, -52, -52, -55]]
# The cockpit's glass (the original's, near the nose): low and long, over the
# top from z -600 to -380, wrapping down the sides from z -537.
const GLASS_FROM := 2
const GLASS_TO := 5
const WRAP_FROM := 3


static func _ring(st: Array) -> Array:
	var z: float = st[0]
	var wc: float = st[1]
	var ws: float = st[2]
	return [Vector3(-wc, -54, z), Vector3(-ws, st[3], z), Vector3(0, st[4], z), Vector3(ws, st[3], z),
		Vector3(wc, -54, z), Vector3(wc * 0.7, st[5] * 0.8 - 10, z), Vector3(0, st[5], z),
		Vector3(-wc * 0.7, st[5] * 0.8 - 10, z)]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for s in BODY:
		rings.append(_ring(s))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i <= 0 or i >= rings.size():
			return DARK
		var glass := i >= GLASS_FROM and i < GLASS_TO
		if q == 1 or q == 2:
			return GLASS if glass else HULL_TOP
		if q == 0 or q == 3:
			return GLASS if glass and i >= WRAP_FROM else HULL
		return BELLY)
	# A light strip down the spine and the needle's tip light.
	k.box(Vector3(-4, 10, -340), Vector3(4, 15, 160), GLOW)
	k.box(Vector3(-3, -53, -800), Vector3(3, -47, -782), GLOW)
	# The bomb bay's doors under the body.
	for s in [-1.0, 1.0]:
		k.box(ModelKit.mx(Vector3(12, -116, -120), s).min(ModelKit.mx(Vector3(120, -108, 120), s)),
			ModelKit.mx(Vector3(12, -116, -120), s).max(ModelKit.mx(Vector3(120, -108, 120), s)), DARK)
	for s in [-1.0, 1.0]:
		_side(k, s)
		_engine(k, s)
	return k.commit(ModelKit.material())


static func _side(k: ModelKit, s: float) -> void:
	var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
	var up := Vector3.UP
	# The wing: from the body's side to the tip (the original's: leading edge
	# from x 176 at z -413 to x 815 at z 160, the tip to z 345, back to the
	# body at z 195).
	k.slab([m.call(Vector3(150, -44, -430)), m.call(Vector3(356, -46, -233)), m.call(Vector3(815, -52, 160)),
		m.call(Vector3(815, -52, 345)), m.call(Vector3(356, -48, 210)), m.call(Vector3(150, -44, 220))],
		[34, 26, 8, 8, 22, 30], up, HULL_TOP, BELLY, HULL)
	# Its trailing flap and a panel line along the wing.
	k.slab([m.call(Vector3(420, -40, 230)), m.call(Vector3(760, -46, 330)), m.call(Vector3(760, -46, 352)),
		m.call(Vector3(420, -40, 254))], [3, 3, 3, 3], up, DARK, DARK, DARK)
	k.slab([m.call(Vector3(300, -30, -150)), m.call(Vector3(780, -47, 190)), m.call(Vector3(780, -47, 196)),
		m.call(Vector3(300, -30, -144))], [2, 2, 2, 2], up, DARK, DARK, DARK)
	# The leading edge's light strip and an orange marking out toward the tip.
	var a := Vector3(160, -40, -428)
	var b := Vector3(812, -50, 158)
	var across := (b - a).normalized().cross(Vector3.UP).normalized() * 7.0
	k.slab([m.call(a - across), m.call(b - across), m.call(b + across), m.call(a + across)], [4, 4, 4, 4], up,
		GLOW, GLOW, GLOW)
	k.slab([m.call(Vector3(620, -44, 60)), m.call(Vector3(760, -47, 190)), m.call(Vector3(760, -47, 250)),
		m.call(Vector3(620, -44, 140))], [3, 3, 3, 3], up, ACCENT, ACCENT, ACCENT)
	# The upturned tip fin (the original's, x 900, y 19, z 289..426), a light at its top.
	var tip := [m.call(Vector3(815, -52, 160)), m.call(Vector3(900, 19, 289)), m.call(Vector3(900, 19, 426)),
		m.call(Vector3(815, -52, 345))]
	k.slab(tip, [8, 6, 6, 8], Vector3(s * 0.65, -0.76, 0).normalized(), ACCENT, ACCENT, DARK)
	k.box(m.call(Vector3(896, 15, 400)).min(m.call(Vector3(906, 25, 430))),
		m.call(Vector3(896, 15, 400)).max(m.call(Vector3(906, 25, 430))), GLOW)
	# The intake beside the body (the original's dark panels): a dark mouth in a lip.
	k.slab([m.call(Vector3(190, -4, -200)), m.call(Vector3(320, -30, -200)), m.call(Vector3(320, -36, -150)),
		m.call(Vector3(190, -8, -150))], [6, 6, 6, 6], Vector3(0, 0.6, -0.8).normalized(), DARK, DARK, HULL)
	k.box(m.call(Vector3(196, -12, -206)).min(m.call(Vector3(316, -6, -200))),
		m.call(Vector3(196, -12, -206)).max(m.call(Vector3(316, -6, -200))), GLOW)
	# The tail fin, leaning out from the back of the body (the original's, to x 340, y 128), orange at the top.
	var r0: Vector3 = m.call(Vector3(70, -26, 500))
	var r1: Vector3 = m.call(Vector3(46, -40, 700))
	var t0: Vector3 = m.call(Vector3(340, 124, 715))
	var t1: Vector3 = m.call(Vector3(340, 128, 785))
	var fin_n: Vector3 = (t0 - r0).cross(Vector3.BACK).normalized()
	var mid0 := r0.lerp(t0, 0.72)
	var mid1 := r1.lerp(t1, 0.72)
	k.slab([r0, mid0, mid1, r1], [16, 12, 12, 16], fin_n, HULL, HULL, DARK)
	k.slab([mid0, t0, t1, mid1], [12, 8, 8, 12], fin_n, ACCENT, ACCENT, DARK)
	k.box(t1 - Vector3(5, 5, 26), t1 + Vector3(5, 5, -4), GLOW)


## An engine under the back of the body (the original's yellow panels): a long
## eight-sided pod, an intake glowing at its front, orange bands, and a dark
## nozzle can with its hot rim and glowing core at the back, as the fighter's.
static func _engine(k: ModelKit, s: float) -> void:
	var c := ModelKit.mx(Vector3(120, -74, 0), s)
	var st := [[230, 16, 10], [262, 44, 24], [320, 50, 28], [580, 50, 28], [640, 44, 25], [664, 40, 22]]
	var rings := []
	for t in st:
		rings.append(_pod(c, t[0], t[1], t[2]))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i <= 0 or i >= rings.size():
			return DARK
		if i == 3 and (q == 0 or q == 3 or q == 4 or q == 7):
			return ACCENT
		return BELLY if q < 4 else HULL)
	k.loft([_pod(c, 228, 14, 8), _pod(c, 238, 9, 5)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW)
	k.loft([_pod(c, 662, 38, 21), _pod(c, 684, 36, 20)], func(_i: int, _q: int, _m: Vector3) -> Color: return DARK, false)
	k.loft([_pod(c, 684, 36, 20), _pod(c, 684, 30, 16)], func(_i: int, _q: int, _m: Vector3) -> Color: return HOT, false)
	k.loft([_pod(c, 684, 30, 16), _pod(c, 678, 24, 13)], func(_i: int, _q: int, _m: Vector3) -> Color: return HOT, false)
	k.loft([_pod(c, 678, 24, 13), _pod(c, 674, 10, 5)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW)


static func _pod(c: Vector3, z: float, hw: float, hh: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(Vector3(c.x + cos(a) * hw, c.y + sin(a) * hh, z))
	return ring
