extends RefCounted
## Port (the modern look): the airship (design 8, shape 10) in higher
## detail, in the original's envelope (x +-413, y -426..426, z -1550..1550)
## so it sits where the original does; the original's data still does the
## flying, the hits and the hardpoints. It keeps the original's make-up:
## - a long envelope, six-sided in the original (x +-302, y -273..226), its
##   nose tapering to a small face at z -1550 and its tail to a point;
## - a dorsal fin and two lower fins canted out at the tail;
## - a gondola hanging under the front half, two weapon pods under it;
## - an engine standing out on a pylon each side (x +-393), its propeller
##   upright in front (the original's plate at z -85).
## Here the envelope is rounded out to twelve facets with ribs round it, the
## gondola is glazed, and the propellers are in ducts and turn with the
## engine (modern_model.gdshader, rotor_angle). Sci-fi in the finish, as the
## others: gunmetal, orange markings, cyan strips.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLASS := Color(0.08, 0.22, 0.32, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

const CY := -22.0  # the envelope's axis height
const RX := 296.0  # its half width at full size
const RY := 246.0  # its half height at full size
# The envelope's stations: z, size (1 = full).
const ENVELOPE := [[-1550, 0.34], [-1500, 0.6], [-1400, 0.82], [-1260, 0.96], [-1138, 1.0], [592, 1.0],
	[900, 0.86], [1200, 0.6], [1450, 0.26], [1550, 0.03]]
const RIBS := [-900.0, -560.0, -220.0, 120.0, 460.0]
const ENGINE := Vector3(393, -329, -85)  # the propeller's hub (the original's plate's middle)


## Twelve points round the envelope's axis at z, scaled by f (and grown by g).
static func _env(z: float, f: float, g := 0.0) -> Array:
	var ring := []
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		ring.append(Vector3(cos(a) * (RX * f + g), CY + sin(a) * (RY * f + g), z))
	return ring


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for e in ENVELOPE:
		rings.append(_env(e[0], e[1]))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0:
			return GLOW  # the nose's face: a sensor
		if i >= rings.size():
			return DARK
		if q >= 3 and q <= 8:
			return HULL_TOP if q >= 4 and q <= 7 else HULL  # the upper half (sin > 0: y up)
		return BELLY if q == 9 or q == 10 else HULL)
	# Ribs round it, an orange band behind the nose and before the tail.
	for z in RIBS:
		k.loft([_env(z, 1.0, 4.0), _env(z + 14.0, 1.0, 4.0)], func(_i: int, _q: int, _m: Vector3) -> Color: return DARK, false)
	k.loft([_env(-1238, 0.975, 4.0), _env(-1190, 0.99, 4.0)], func(_i: int, _q: int, _m: Vector3) -> Color: return ACCENT, false)
	k.loft([_env(740, 0.93, 4.0), _env(790, 0.9, 4.0)], func(_i: int, _q: int, _m: Vector3) -> Color: return ACCENT, false)
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		var b := func(a: Vector3, c: Vector3, col: Color) -> void:
			k.box(m.call(a).min(m.call(c)), m.call(a).max(m.call(c)), col)
		# A light strip along the envelope's widest line, markings near the tail
		# (the original's light panels on its sides).
		b.call(Vector3(294, CY - 3, -1100), Vector3(301, CY + 3, 580), GLOW)
		for z in [160.0, 300.0]:
			b.call(Vector3(262, 40, z), Vector3(274, 140, z + 60), ACCENT)
		_fin(k, m.call(Vector3(220, -140, 600)), m.call(Vector3(413, -237, 1192)), m.call(Vector3(370, -216, 1413)),
			m.call(Vector3(110, -100, 1380)))
		_engine(k, s)
		_pod(k, s)
	_fin(k, Vector3(0, 222, 590), Vector3(0, 426, 1209), Vector3(0, 379, 1413), Vector3(0, 130, 1380))
	_gondola(k)
	var mesh := k.commit(ModelKit.material())
	mesh.set_meta("rotor", true)  # World viewer turns the propellers (rotor_angle)
	return mesh


## A fin from its root on the envelope (r0 at the front, r1 at the back) out
## to its tip edge (t0, t1): hull, an orange tip, a light at the back corner.
static func _fin(k: ModelKit, r0: Vector3, t0: Vector3, t1: Vector3, r1: Vector3) -> void:
	var n := (t0 - r0).cross(r1 - r0).normalized()
	var m0 := r0.lerp(t0, 0.75)
	var m1 := r1.lerp(t1, 0.75)
	k.slab([r0, m0, m1, r1], [24, 16, 16, 24], n, HULL, HULL, DARK)
	k.slab([m0, t0, t1, m1], [16, 10, 10, 16], n, ACCENT, ACCENT, DARK)
	k.box(t1 - Vector3(8, 8, 30), t1 + Vector3(8, 8, 0), GLOW)


## The gondola under the front half (the original's: x +-125 at the envelope,
## +-84 at its floor, y -426, z -660..56): a sloping glazed front, a window
## band down its sides, light strips along its floor.
static func _gondola(k: ModelKit) -> void:
	var st := [[-660, -273, -300, 0.6], [-574, -273, -426, 1.0], [41, -273, -426, 1.0], [56, -273, -400, 0.9]]
	var rings := []
	for g in st:
		var z: float = g[0]
		var top: float = g[1]
		var bot: float = g[2]
		var f: float = g[3]
		var mid := lerpf(top, bot, 0.4)
		rings.append([Vector3(-125 * f, top, z), Vector3(125 * f, top, z), Vector3(112 * f, mid, z), Vector3(84 * f, bot, z),
			Vector3(-84 * f, bot, z), Vector3(-112 * f, mid, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0:
			return GLASS
		if i >= rings.size():
			return HULL
		if i == 0 and q != 0:
			return GLASS  # the sloping front
		if q == 3:
			return BELLY
		return HULL)
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		k.slab([m.call(Vector3(124, -296, -560)), m.call(Vector3(124, -296, -160)), m.call(Vector3(116, -326, -160)),
			m.call(Vector3(116, -326, -560))], [4, 4, 4, 4], Vector3(s, -0.25, 0).normalized(), GLASS, GLASS, DARK)
		k.box(m.call(Vector3(80, -430, -560)).min(m.call(Vector3(88, -424, 30))),
			m.call(Vector3(80, -430, -560)).max(m.call(Vector3(88, -424, 30))), GLOW)
	k.box(Vector3(-60, -430, -40), Vector3(60, -420, 30), ACCENT)


## An engine on side s: the pylon out from the gondola (the original's, to
## x 393), a nacelle behind the propeller, its hot exhaust; the propeller in a
## duct (the original's upright plate, here three blades that turn).
static func _engine(k: ModelKit, s: float) -> void:
	var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
	var c: Vector3 = m.call(ENGINE)
	k.slab([m.call(Vector3(112, -312, -150)), m.call(Vector3(350, -320, -110)), m.call(Vector3(350, -330, 10)),
		m.call(Vector3(112, -320, -40))], [20, 14, 14, 20], Vector3.UP, HULL_TOP, BELLY, HULL)
	var nac := [_tube(c, -70, 30), _tube(c, -50, 46), _tube(c, 80, 46), _tube(c, 130, 34)]
	k.loft(nac, func(i: int, _q: int, _m: Vector3) -> Color:
		if i < 0 or i >= nac.size():
			return HOT if i >= nac.size() else DARK
		return ACCENT if i == 1 else HULL)
	# The duct round the propeller.
	var outer := [_tube(c, -116, 92), _tube(c, -60, 92)]
	var inner := [_tube(c, -116, 82), _tube(c, -60, 82)]
	k.loft(outer, func(_i: int, _q: int, _m: Vector3) -> Color: return HULL, false)
	k.loft(inner, func(_i: int, _q: int, _m: Vector3) -> Color: return DARK, false)
	for z in [-116.0, -60.0]:
		var o: Array = _tube(c, z, 92)
		var n: Array = _tube(c, z, 82)
		for i in 8:
			var j := (i + 1) % 8
			k.quad(o[i], o[j], n[j], n[i], GLOW if z < -100.0 else HULL, c + Vector3(0, 0, -88 if z > -100.0 else -60))
	# The propeller: a spinner and three blades, turning about the hub's axis.
	k.spin = Vector3(c.x, 2.0, c.y)
	k.loft([_tube(c, -104, 4), _tube(c, -96, 16), _tube(c, -76, 18)],
		func(_i: int, _q: int, _m: Vector3) -> Color: return PANEL)
	for n in 3:
		var a := TAU * n / 3.0 + 0.3
		var out := Vector3(cos(a), sin(a), 0)
		var across := Vector3(-sin(a), cos(a), 0)
		var r0 := c + out * 16 + Vector3(0, 0, -88)
		var r1 := c + out * 78 + Vector3(0, 0, -88)
		k.slab([r0 - across * 14, r1 - across * 9, r1 + across * 9, r0 + across * 14], [6, 3, 3, 6],
			Vector3(0, 0, -1).rotated(out, 0.35), HULL_TOP, HULL_TOP, DARK)
	k.spin = Vector3.ZERO


## A weapon pod under the gondola (the original's: x 92..114, y -312..-393,
## z -597..-393): a tube, glowing tips at its front.
static func _pod(k: ModelKit, s: float) -> void:
	var c := ModelKit.mx(Vector3(104, -400, 0), s)
	var rings := [_tube(c, -600, 18), _tube(c, -588, 24), _tube(c, -400, 24), _tube(c, -390, 18)]
	k.loft(rings, func(i: int, _q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return DARK
		return ACCENT if i == 1 else PANEL)
	for dy in [-8.0, 8.0]:
		var p := c + Vector3(0, dy, -602)
		k.box(p - Vector3(5, 4, 2), p + Vector3(5, 4, 2), HOT)
	k.box(ModelKit.mx(Vector3(98, -388, -560), s).min(ModelKit.mx(Vector3(110, -370, -430), s)),
		ModelKit.mx(Vector3(98, -388, -560), s).max(ModelKit.mx(Vector3(110, -370, -430), s)), HULL)


## Eight points round the z axis through c, at z, radius r.
static func _tube(c: Vector3, z: float, r: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(Vector3(c.x + cos(a) * r, c.y + sin(a) * r, z))
	return ring
