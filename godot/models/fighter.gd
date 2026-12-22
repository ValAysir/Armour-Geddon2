extends RefCounted
## Port (the modern look): the single seat fighter (design 6, shape 17) in
## higher detail. It follows the original's own make-up (FORMATS shape
## 0x32404, 31 faces) and keeps its envelope, so it sits where the original
## does; the original's data still does the flying, the hits and the
## hardpoints:
## - a long wedge of a body, rising from the needle nose to its peak just
##   behind the cockpit and sloping in one deck back to the tail;
## - the cockpit window set into that wedge, its glass following the slope
##   back into the spine (no bubble);
## - one long booster slung under the body, from below the cockpit to a single
##   large exhaust at the tail;
## - swept wings from mid-body with flap panels and upturned tips, outward-
##   canted twin fins, a small blade behind the cockpit;
## - the undercarriage as the original's three fins: a swept blade under the
##   nose and two canted outward from the booster (no wheels).
## Sci-fi in the finish: faceted gunmetal, orange markings, cyan light strips,
## glowing skids and a glowing booster core.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLASS := Color(0.08, 0.22, 0.32, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

# The wedge's stations: z, chine half width, shoulder half width, shoulder
# height, ridge height (the deck at y 0, the original's wing plane).
const BODY := [
	[-800, 3, 2, 1, 2], [-669, 16, 9, 7, 11], [-462, 50, 26, 27, 43], [-255, 104, 40, 36, 46],
	[-123, 142, 46, 60, 88], [0, 170, 48, 56, 80], [140, 196, 50, 50, 70], [400, 172, 44, 34, 48],
	[760, 134, 28, 12, 18]]
# The window: the top facets that climb from the nose's low ridge (z -255,
# the original's y 43) to the peak (z -123, y 87); behind the peak the deck.
const GLASS_FROM := 3
const GLASS_TO := 4


static func _ring(st: Array) -> Array:
	var z: float = st[0]
	var wc: float = st[1]
	var ws: float = st[2]
	var hs: float = st[3]
	var hr: float = st[4]
	return [Vector3(-wc, -2, z), Vector3(-ws, hs, z), Vector3(0, hr, z), Vector3(ws, hs, z), Vector3(wc, -2, z),
		Vector3(wc * 0.82, -8, z), Vector3(-wc * 0.82, -8, z)]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	# The wedge, its window set into the top facets.
	var rings := []
	for s in BODY:
		rings.append(_ring(s))
	k.loft(rings, func(i: int, q: int, _mid: Vector3) -> Color:
		if i <= 0 or i >= rings.size():
			return DARK
		if q == 1 or q == 2:
			return GLASS if i >= GLASS_FROM and i < GLASS_TO else HULL_TOP
		if q == 0 or q == 3:
			return HULL
		return BELLY)
	# The window's outline (the original draws it in lines): flush light strips
	# round its edges.
	var r3: Array = rings[GLASS_FROM]
	var r4: Array = rings[GLASS_TO]
	for e in [[r3[1], r3[2]], [r3[2], r3[3]], [r3[1], r4[1]], [r3[3], r4[3]], [r4[1], r4[2]], [r4[2], r4[3]]]:
		_strip(k, e[0], e[1], 3.0, GLOW)
	# The blade behind the cockpit (the original's, to y 136), a light at its top.
	k.slab([Vector3(0, 80, -102), Vector3(0, 136, -51), Vector3(0, 136, -40), Vector3(0, 74, -10)], [10, 6, 6, 10],
		Vector3.RIGHT, HULL, HULL, DARK)
	k.box(Vector3(-4, 132, -54), Vector3(4, 140, -38), GLOW)
	# The spine's light strip, down the deck, and lighter panels either side.
	k.box(Vector3(-4, 69, 30), Vector3(4, 73, 300), GLOW)
	for s in [-1.0, 1.0]:
		k.slab([ModelKit.mx(Vector3(30, 63, 20), s), ModelKit.mx(Vector3(120, 48, 140), s),
			ModelKit.mx(Vector3(110, 36, 380), s), ModelKit.mx(Vector3(24, 46, 380), s)], [2, 2, 2, 2],
			Vector3(0.0, 1.0, 0.12).normalized(), PANEL, PANEL, PANEL)
	_booster(k)
	for s in [-1.0, 1.0]:
		_side(k, s)
	# The nose fin (the original's undercarriage under the nose), a glowing skid at its foot.
	k.slab([Vector3(0, -6, -469), Vector3(0, -214, -306), Vector3(0, -214, -275), Vector3(0, -6, -372)],
		[12, 8, 8, 12], Vector3.RIGHT, HULL, HULL, DARK)
	k.box(Vector3(-6, -221, -312), Vector3(6, -212, -268), GLOW)
	k.box(Vector3(-3, -2, -800), Vector3(3, 4, -780), GLOW)  # the needle's tip light
	return k.commit(ModelKit.material())


## A thin light strip along an edge of the body, standing just proud of it.
static func _strip(k: ModelKit, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var out := Vector3(a.x + b.x, a.y + b.y, 0.0) * 0.5
	out = (out - Vector3(0, 20, 0)).normalized()  # away from the body's middle
	var d := (b - a).normalized()
	var across := d.cross(out).normalized() * w
	var lift := out * 1.5
	k.slab([a - across + lift, b - across + lift, b + across + lift, a + across + lift], [2, 2, 2, 2], out, col, col, col)


## One long booster slung under the body: an eight-sided pod from below the
## cockpit to the tail (the original's box y -69..-1, x +-93..137), a dark
## intake at its front, orange bands, and one large exhaust.
static func _booster(k: ModelKit) -> void:
	var stations := [[-110, 30, 12], [-72, 96, 30], [80, 112, 36], [600, 114, 36], [740, 104, 34], [784, 98, 31]]
	var rings := []
	for st in stations:
		rings.append(_oct(st[0], st[1], st[2]))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i <= 0 or i >= rings.size():
			return DARK  # the ends, closed
		if i == 3 and (q == 0 or q == 3 or q == 4 or q == 7):
			return ACCENT  # bands on the sides toward the tail
		return BELLY if q < 4 else HULL)
	# The intake's mouth at the front.
	k.loft([_oct(-112, 28, 10), _oct(-100, 20, 6)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW)
	# The nozzle: a dark can from the pod's closed end to the tail, its hot rim,
	# and the glowing core set into it.
	k.loft([_oct(780, 90, 28), _oct(800, 84, 26)], func(_i: int, _q: int, _m: Vector3) -> Color: return DARK, false)
	k.loft([_oct(800, 84, 26), _oct(800, 72, 21)], func(_i: int, _q: int, _m: Vector3) -> Color: return HOT, false)
	k.loft([_oct(800, 72, 21), _oct(792, 60, 17)], func(_i: int, _q: int, _m: Vector3) -> Color: return HOT, false)
	k.loft([_oct(792, 60, 17), _oct(788, 30, 8)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW)


## An eight-sided ring of the booster at z, half width hw and half height hh.
static func _oct(z: float, hw: float, hh: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(Vector3(cos(a) * hw, -36 + sin(a) * hh, z))
	return ring


static func _side(k: ModelKit, s: float) -> void:
	var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
	var up := Vector3.UP
	# The swept wing from mid-body (the original's: root z 151..760, tips at x 534).
	var wing := [m.call(Vector3(150, 0, 120)), m.call(Vector3(534, 3, 635)), m.call(Vector3(540, 3, 722)),
		m.call(Vector3(131, 0, 760))]
	k.slab(wing, [28, 8, 8, 26], up, HULL_TOP, BELLY, HULL)
	# Its flap panel (the original's control surfaces), darker.
	k.slab([m.call(Vector3(249, 9, 682)), m.call(Vector3(477, 8, 672)), m.call(Vector3(483, 8, 731)),
		m.call(Vector3(259, 9, 752))], [3, 3, 3, 3], up, DARK, DARK, DARK)
	# Leading edge light strip and an orange marking toward the tip.
	var a := Vector3(150, 15, 120)
	var b := Vector3(534, 8, 635)
	var side_dir := (b - a).normalized().cross(Vector3.UP).normalized() * 6.0
	k.slab([m.call(a - side_dir), m.call(b - side_dir), m.call(b + side_dir), m.call(a + side_dir)], [4, 4, 4, 4],
		up, GLOW, GLOW, GLOW)
	k.slab([m.call(Vector3(420, 8, 520)), m.call(Vector3(500, 7, 600)), m.call(Vector3(505, 7, 660)),
		m.call(Vector3(425, 8, 640))], [3, 3, 3, 3], up, ACCENT, ACCENT, ACCENT)
	# Upturned tip fins (the original's, y 102 at x 589), a light at the top.
	var tip := [m.call(Vector3(534, 3, 635)), m.call(Vector3(589, 102, 690)), m.call(Vector3(589, 102, 742)),
		m.call(Vector3(540, 3, 722))]
	k.slab(tip, [8, 6, 6, 8], Vector3(s, -0.3, 0).normalized(), ACCENT, ACCENT, DARK)
	k.box(m.call(Vector3(584, 98, 700)) - Vector3(4, 4, 4), m.call(Vector3(584, 98, 736)) + Vector3(4, 4, 4), GLOW)
	# Canted twin fins (the original's: from x 131 on the deck to x 211, y 221), orange at the top.
	var fr: Vector3 = m.call(Vector3(131, 8, 383))
	var fr2: Vector3 = m.call(Vector3(131, 8, 760))
	var ft: Vector3 = m.call(Vector3(211, 221, 685))
	var ft2: Vector3 = m.call(Vector3(211, 221, 799))
	var mid1: Vector3 = fr.lerp(ft, 0.74)
	var mid2: Vector3 = fr2.lerp(ft2, 0.74)
	var fin_n: Vector3 = (ft - fr).cross(Vector3.BACK).normalized()
	k.slab([fr, mid1, mid2, fr2], [16, 12, 12, 16], fin_n, HULL, HULL, DARK)
	k.slab([mid1, ft, ft2, mid2], [12, 8, 8, 12], fin_n, ACCENT, ACCENT, DARK)
	k.box(ft2 - Vector3(5, 5, 26), ft2 + Vector3(5, 5, -4), GLOW)
	# The main undercarriage fin, canted outward and down from the booster's
	# lower corner (the original's, to x 208, y -220), a glowing skid at its foot.
	var r0: Vector3 = m.call(Vector3(98, -60, 139))
	var r1: Vector3 = m.call(Vector3(98, -60, 365))
	var t0: Vector3 = m.call(Vector3(206, -214, 310))
	var t1: Vector3 = m.call(Vector3(206, -214, 404))
	var gear_n: Vector3 = (t0 - r0).cross(Vector3.BACK).normalized()
	k.slab([r0, t0, t1, r1], [12, 8, 8, 12], gear_n, HULL, HULL, DARK)
	k.box(m.call(Vector3(200, -221, 304)).min(m.call(Vector3(214, -212, 410))),
		m.call(Vector3(200, -221, 304)).max(m.call(Vector3(214, -212, 410))), GLOW)
