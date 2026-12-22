extends RefCounted
## Port (the modern look): what the computer's models (models/enemy_*.gd)
## share: their colours, dark crimson plating with black trim and red and
## amber lights, against the gunmetal and cyan of our own vehicles, and a few
## parts. Change a colour here and every enemy model follows.
## (Darker than they look on the page: the desert sun and the grading brighten
## and saturate them; twice this comes out as a fire engine.)

const HULL := Color(0.2, 0.02, 0.018)
const HULL_TOP := Color(0.29, 0.03, 0.024)
const PANEL := Color(0.18, 0.155, 0.16)
const BELLY := Color(0.09, 0.015, 0.015)
const DARK := Color(0.03, 0.027, 0.028)
const TREAD := Color(0.06, 0.056, 0.056)
const TRIM := Color(0.05, 0.045, 0.047)  # the black markings
const GLASS := Color(0.16, 0.05, 0.015, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.95, 0.03, 0.004, ModelKit.ALPHA_LIGHT)  # brighter, the tone mapping turns it pink
const HOT := Color(1.0, 0.3, 0.04, ModelKit.ALPHA_LIGHT)


## A box between two corners given for the right side, on side s (1 or -1).
static func box(k: ModelKit, s: float, a: Vector3, c: Vector3, col: Color) -> void:
	var p := ModelKit.mx(a, s)
	var q := ModelKit.mx(c, s)
	k.box(p.min(q), p.max(q), col)


## The points mirrored to side s.
static func mir(pts: Array, s: float) -> Array:
	var out := []
	for p in pts:
		out.append(ModelKit.mx(p, s))
	return out


## `n` points round the z axis through c, at z, radii rx and ry.
static func ring(c: Vector3, z: float, rx: float, ry: float, n := 8) -> Array:
	var out := []
	for i in n:
		var a := TAU * (i + 0.5) / n
		out.append(Vector3(c.x + cos(a) * rx, c.y + sin(a) * ry, z))
	return out


## `n` points round the up axis through c, radius r.
static func disc(c: Vector3, r: float, n := 8) -> Array:
	var out := []
	for i in n:
		var a := TAU * (i + 0.5) / n
		out.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
	return out


## Rings joined, all one colour, the ends another.
static func tube(k: ModelKit, rings: Array, col: Color, ends: Color) -> void:
	var last := rings.size()
	k.loft(rings, func(i: int, _q: int, _m: Vector3) -> Color: return ends if i < 0 or i >= last else col)


## A straight bar from p to q, w across and h high.
static func bar(k: ModelKit, p: Vector3, q: Vector3, w: float, h: float, col: Color) -> void:
	var d := (q - p).normalized()
	var side := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.BACK).normalized() * w * 0.5
	var up := side.cross(d).normalized() * h * 0.5
	var rings := []
	for e in [p, q]:
		rings.append([e - side - up, e + side - up, e + side + up, e - side + up])
	tube(k, rings, col, col)


## A flat band between two rings, facing `out`.
static func band(k: ModelKit, a: Array, b: Array, col: Color, out: Vector3) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		k.quad(a[i], a[j], b[j], b[i], col, a[i] - out * 50.0)


static func face(k: ModelKit, r: Array, col: Color, out: Vector3) -> void:
	for i in range(1, r.size() - 1):
		k.tri(r[0], r[i], r[i + 1], col, r[0] - out * 50.0)


## An engine's exhaust facing back at z: a dark can, its hot rim, a red core.
static func nozzle(k: ModelKit, c: Vector3, z: float, rx: float, ry: float, length := 40.0) -> void:
	k.loft([ring(c, z - length, rx * 1.06, ry * 1.06), ring(c, z, rx, ry)],
		func(_i: int, _q: int, _m: Vector3) -> Color: return DARK, false)
	band(k, ring(c, z, rx, ry), ring(c, z, rx * 0.84, ry * 0.84), DARK, Vector3.BACK)
	band(k, ring(c, z, rx * 0.84, ry * 0.84), ring(c, z, rx * 0.58, ry * 0.58), HOT, Vector3.BACK)
	face(k, ring(c, z, rx * 0.58, ry * 0.58), GLOW, Vector3.BACK)
