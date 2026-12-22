extends RefCounted
## Port (the modern look): the helicopter (design 7, shape 14) in higher
## detail, in the original's body (x +-296, y -226..226, z -548..1000) so it
## sits where the original does; the original's data still does the flying,
## the hits and the hardpoints. It keeps the original's make-up:
## - a gunship's narrow body, its canopy over two seats one behind the other
##   down the nose, a gun under the chin (the original's to z -548);
## - the engine hump behind the canopy and the rotor's mast on it;
## - stub wings either side (to x 296), a weapon pod under each;
## - skids on struts (to y -226);
## - a long tail boom to a fin (to z 1000).
## The original's rotor is a single bar along the body: here a hub and four
## blades (the same length, 1000 from the mast to the tips at rest). The tail
## rotor is a ducted fan in the fin. Sci-fi in the finish, as the others.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLASS := Color(0.08, 0.22, 0.32, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

# The body's stations: z, half width, top, bottom.
const BODY := [
	[-548, 18, -66, -106], [-506, 62, -20, -132], [-440, 88, 30, -160], [-371, 108, 70, -166],
	[-242, 160, 122, -150], [-155, 166, 160, -140], [31, 150, 176, -118], [123, 118, 112, -60],
	[180, 62, 98, 20], [600, 32, 94, 52], [880, 20, 102, 62], [923, 8, 102, 64]]
# The canopy: the faces from z -506 to -242 (two seats), wrapping down the
# sides from z -440.
const GLASS_FROM := 1
const GLASS_TO := 4
const MAST := Vector3(0, 214, -70)


static func _ring(st: Array) -> Array:
	var z: float = st[0]
	var w: float = st[1]
	var top: float = st[2]
	var bot: float = st[3]
	var hi := top - (top - bot) * 0.25
	var lo := bot + (top - bot) * 0.3
	return [Vector3(-w * 0.6, top, z), Vector3(w * 0.6, top, z), Vector3(w, hi, z), Vector3(w, lo, z),
		Vector3(w * 0.6, bot, z), Vector3(-w * 0.6, bot, z), Vector3(-w, lo, z), Vector3(-w, hi, z)]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for s in BODY:
		rings.append(_ring(s))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return HULL
		var glass := i >= GLASS_FROM and i < GLASS_TO
		if q == 0 or q == 1 or q == 7:
			return GLASS if glass else HULL_TOP
		if q == 2 or q == 6:
			return GLASS if glass and i >= 2 else HULL
		if q == 4:
			return BELLY
		return HULL)
	# The frame between the two seats, and the canopy's sill.
	k.box(Vector3(-112, 64, -378), Vector3(112, 76, -366), HULL)
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		var b := func(a: Vector3, c: Vector3, col: Color) -> void:
			k.box(m.call(a).min(m.call(c)), m.call(a).max(m.call(c)), col)
		# A light strip down the body's side, an orange band round the boom.
		b.call(Vector3(160, -40, -230), Vector3(167, -34, 100), GLOW)
		b.call(Vector3(28, 50, 640), Vector3(34, 96, 680), ACCENT)
		_wing(k, s)
		_skid(k, s)
	k.box(Vector3(-34, 50, 640), Vector3(34, 54, 680), ACCENT)
	k.box(Vector3(-34, 92, 640), Vector3(34, 97, 680), ACCENT)
	_engine(k)
	_gun(k)
	_tail(k)
	_rotor(k)
	var mesh := k.commit(ModelKit.material())
	mesh.set_meta("rotor", true)  # World viewer turns it (rotor_angle)
	return mesh


## The engine hump behind the canopy (the original's, to y 183): intakes
## glowing at its front, hot exhausts at its back.
static func _engine(k: ModelKit) -> void:
	var rings := []
	for e in [[-190, 60, 150], [-150, 74, 192], [20, 70, 196], [80, 40, 150]]:
		var z: float = e[0]
		var w: float = e[1]
		var top: float = e[2]
		rings.append([Vector3(-w, 120, z), Vector3(-w * 0.8, top, z), Vector3(w * 0.8, top, z), Vector3(w, 120, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return DARK
		return HULL_TOP if q == 1 else HULL)
	for s in [-1.0, 1.0]:
		k.box(ModelKit.mx(Vector3(40, 150, -196), s).min(ModelKit.mx(Vector3(70, 182, -186), s)),
			ModelKit.mx(Vector3(40, 150, -196), s).max(ModelKit.mx(Vector3(70, 182, -186), s)), GLOW)
		k.box(ModelKit.mx(Vector3(50, 130, 60), s).min(ModelKit.mx(Vector3(78, 160, 96), s)),
			ModelKit.mx(Vector3(50, 130, 60), s).max(ModelKit.mx(Vector3(78, 160, 96), s)), HOT)


## A stub wing (the original's, to x 296), its weapon pod (x 186..250, y
## -55..9, z -174..-28) with glowing tips, a light at the wing's tip.
static func _wing(k: ModelKit, s: float) -> void:
	var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
	k.slab([m.call(Vector3(150, 16, -118)), m.call(Vector3(296, 24, -100)), m.call(Vector3(296, 24, -46)),
		m.call(Vector3(150, 16, -40))], [24, 12, 12, 24], Vector3.UP, HULL_TOP, BELLY, HULL)
	k.box(m.call(Vector3(288, 18, -96)).min(m.call(Vector3(300, 32, -84))),
		m.call(Vector3(288, 18, -96)).max(m.call(Vector3(300, 32, -84))), GLOW)
	var c: Vector3 = m.call(Vector3(218, -23, 0))
	var pod := [_tube(c, -180, 26), _tube(c, -168, 32), _tube(c, -40, 32), _tube(c, -24, 26)]
	k.loft(pod, func(i: int, _q: int, _m: Vector3) -> Color:
		if i < 0 or i >= pod.size():
			return DARK
		return ACCENT if i == 1 else PANEL)
	for dx in [-12.0, 12.0]:
		for dy in [-12.0, 12.0]:
			var p := c + Vector3(dx, dy, -182)
			k.box(p - Vector3(5, 5, 2), p + Vector3(5, 5, 2), HOT)
	k.box(m.call(Vector3(210, 9, -130)).min(m.call(Vector3(226, 16, -70))),
		m.call(Vector3(210, 9, -130)).max(m.call(Vector3(226, 16, -70))), HULL)  # its pylon


## A skid (the original's: x 189..244, y -226, z -310..-23, turned up at
## the front) on two struts to the body.
static func _skid(k: ModelKit, s: float) -> void:
	var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
	var b := func(a: Vector3, c: Vector3, col: Color) -> void:
		k.box(m.call(a).min(m.call(c)), m.call(a).max(m.call(c)), col)
	b.call(Vector3(206, -228, -330), Vector3(226, -214, -10), HULL)
	k.slab([m.call(Vector3(216, -221, -330)), m.call(Vector3(216, -190, -405)), m.call(Vector3(216, -180, -400)),
		m.call(Vector3(216, -214, -320))], [20, 20, 20, 20], Vector3(s, 0, 0), HULL, HULL, HULL)
	b.call(Vector3(206, -230, -300), Vector3(226, -226, -40), GLOW)  # a light strip along its foot
	for z in [-260.0, -60.0]:
		var top: Vector3 = m.call(Vector3(140, -60, z))
		var foot: Vector3 = m.call(Vector3(214, -216, z))
		var n := (foot - top).cross(Vector3.BACK).normalized()
		k.slab([top + Vector3(0, 0, -10), foot + Vector3(0, 0, -10), foot + Vector3(0, 0, 10), top + Vector3(0, 0, 10)],
			[12, 12, 12, 12], n, HULL, HULL, DARK)


## The chin gun (the original's: x +-16, y -93..-121, to z -548): a turret
## under the nose, twin barrels, a glowing sight.
static func _gun(k: ModelKit) -> void:
	var c := Vector3(0, -150, -470)
	k.loft([_disc(c + Vector3(0, 16, 0), 34), _disc(c, 38), _disc(c - Vector3(0, 18, 0), 28)],
		func(_i: int, _q: int, _m: Vector3) -> Color: return HULL)
	for x in [-10.0, 10.0]:
		k.box(Vector3(x - 5, -158, -560), Vector3(x + 5, -148, -480), DARK)
	k.box(Vector3(-14, -138, -508), Vector3(14, -128, -500), GLOW)


## The fin at the boom's end (the original's, y -35..193, z 883..1000), a
## ducted fan in it, stabilisers either side, a light at the top.
static func _tail(k: ModelKit) -> void:
	k.slab([Vector3(0, 60, 830), Vector3(0, 190, 952), Vector3(0, 193, 1000), Vector3(0, -35, 1000),
		Vector3(0, -35, 960), Vector3(0, 60, 900)], [16, 10, 10, 12, 12, 16], Vector3.RIGHT, HULL, HULL, DARK)
	k.slab([Vector3(0, 150, 940), Vector3(0, 190, 952), Vector3(0, 193, 1000), Vector3(0, 158, 1000)],
		[12, 10, 10, 12], Vector3.RIGHT, ACCENT, ACCENT, DARK)
	k.box(Vector3(-6, 190, 986), Vector3(6, 200, 1000), GLOW)
	# The fan: a ring set into the fin's lower part, its glowing core.
	var c := Vector3(0, 30, 960)
	var outer := []
	var inner := []
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		outer.append(c + Vector3(0, sin(a) * 44, cos(a) * 44))
		inner.append(c + Vector3(0, sin(a) * 34, cos(a) * 34))
	for side in [-1.0, 1.0]:
		var o := []
		var n := []
		for i in 12:
			o.append(outer[i] + Vector3(side * 9, 0, 0))
			n.append(inner[i] + Vector3(side * 9, 0, 0))
		for i in 12:
			var j := (i + 1) % 12
			k.quad(o[i], o[j], n[j], n[i], DARK, c + Vector3(side * 20, 0, 0))
		k.slab(n.slice(0, 12), [2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2], Vector3(side, 0, 0), GLOW, GLOW, GLOW)
	for s in [-1.0, 1.0]:
		k.slab([ModelKit.mx(Vector3(18, 70, 780), s), ModelKit.mx(Vector3(130, 74, 820), s),
			ModelKit.mx(Vector3(130, 74, 860), s), ModelKit.mx(Vector3(18, 70, 860), s)], [10, 6, 6, 10],
			Vector3.UP, HULL_TOP, BELLY, HULL)


## The rotor: the mast, its hub, four blades to 1000 out (the original's bar
## from z -1000 to 861 with the mast between), glowing tips.
static func _rotor(k: ModelKit) -> void:
	k.box(Vector3(-20, 180, -92), Vector3(20, MAST.y, -48), HULL)
	k.spin = Vector3(MAST.x, 1.0, MAST.z)  # the hub and blades turn (World viewer)
	k.loft([_disc(MAST, 46), _disc(MAST + Vector3(0, 14, 0), 40), _disc(MAST + Vector3(0, 22, 0), 18)],
		func(i: int, _q: int, _m: Vector3) -> Color: return ACCENT if i == 0 else PANEL)
	for n in 4:
		var a := TAU * (n + 0.5) / 4.0
		var along := Vector3(sin(a), 0, -cos(a))
		var across := along.cross(Vector3.UP).normalized()
		var root := MAST + Vector3(0, 10, 0) + along * 40
		var tip := MAST + Vector3(0, 12, 0) + along * 960
		k.slab([root - across * 22, tip - across * 26, tip + across * 22, root + across * 26], [8, 3, 3, 8], Vector3.UP,
			HULL, BELLY, DARK)
		var t0 := tip - along * 40
		k.slab([t0 - across * 26, tip - across * 26, tip + across * 22, t0 + across * 22], [4, 4, 4, 4], Vector3.UP,
			ACCENT, ACCENT, ACCENT)
	k.spin = Vector3.ZERO


static func _tube(c: Vector3, z: float, r: float) -> Array:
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
