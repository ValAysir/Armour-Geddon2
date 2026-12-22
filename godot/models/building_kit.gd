extends ModelKit
## Port (the modern look): the kit the buildings (models/buildings.gd) are
## made with. On top of ModelKit: heights are given from the ground (the
## finished mesh has the original's origin, half its height up); the colours
## of a side; damage (the whole thing slumps or leans, its plating is scorched,
## most of its lights are out); and `far`, the plain form for the distance.

const P := preload("enemy_parts.gd")
const OURS := 0
const THEIRS := 1
const NOBODY := 2

var far := false
var dam := false
var drop := 0.0  # half the shape's height: taken off every height
var reach := 1500.0  # damage: about half the building's width
var slump := 0.3  # damage: how much of its height the low side has lost
var lean := Vector2.ZERO  # damage: sideways for each unit of height above `lean_from`
var lean_from := 0.0

var wall: Color
var wall2: Color  # the lower or shaded parts
var roof: Color
var panel: Color
var trim: Color
var dark := Color(0.03, 0.028, 0.03)
var steel: Color
var accent: Color
var glow: Color
var window: Color
var hot := Color(1.0, 0.36, 0.06, ALPHA_LIGHT)


func _init(side: int) -> void:
	super._init()
	match side:
		OURS:  # navy and slate, cyan lights, the orange markings of our vehicles
			wall = Color(0.078, 0.108, 0.17)
			wall2 = Color(0.048, 0.063, 0.098)
			roof = Color(0.118, 0.16, 0.245)
			panel = Color(0.27, 0.31, 0.38)
			trim = Color(0.045, 0.055, 0.08)
			steel = Color(0.2, 0.25, 0.34)
			accent = Color(0.8, 0.36, 0.08)
			glow = Color(0.12, 0.62, 0.95, ALPHA_LIGHT)
			window = Color(0.35, 0.75, 1.0, ALPHA_LIGHT)
		THEIRS:  # crimson and black, red and amber lights
			wall = Color(0.17, 0.018, 0.016)
			wall2 = Color(0.075, 0.02, 0.02)
			roof = Color(0.25, 0.028, 0.022)
			panel = Color(0.17, 0.145, 0.15)
			trim = Color(0.05, 0.045, 0.047)
			steel = Color(0.2, 0.05, 0.045)
			accent = Color(0.03, 0.028, 0.03)
			glow = P.GLOW
			window = Color(1.0, 0.3, 0.05, ALPHA_LIGHT)
		_:  # nobody's: weathered stone and bronze, dim amber
			wall = Color(0.3, 0.26, 0.2)
			wall2 = Color(0.2, 0.17, 0.13)
			roof = Color(0.38, 0.34, 0.27)
			panel = Color(0.25, 0.23, 0.2)
			trim = Color(0.1, 0.09, 0.08)
			steel = Color(0.2, 0.18, 0.15)
			accent = Color(0.55, 0.4, 0.1)
			glow = Color(0.9, 0.5, 0.1, ALPHA_LIGHT)
			window = glow


static func _hash(p: Vector3) -> float:
	var q := (p / 40.0).round()
	return fposmod(sin(q.x * 12.9898 + q.y * 78.233 + q.z * 37.719) * 43758.5453, 1.0)


func _warp(p: Vector3) -> Vector3:
	if dam:
		var t := clampf((p.x * 0.8 - p.z * 0.6) / reach, -1.0, 1.0) * 0.5 + 0.5
		var y := p.y
		var over := maxf(y - lean_from, 0.0)
		p.y = y * (1.0 - slump * t) - over * lean.length() * 0.25
		if y > 200.0 and slump > 0.0:
			p.y *= 1.0 - 0.05 * _hash(p)
		p.x += over * lean.x
		p.z += over * lean.y
	p.y -= drop
	return p


func _worn(col: Color, at: Vector3) -> Color:
	var h := _hash(at * 1.7)
	if col.a < 0.25:  # a light: most are out, a few places burn
		return hot if h > 0.88 else dark
	var c := col.lerp(Color(0.05, 0.043, 0.04, col.a), 0.1 + 0.6 * h * h)
	c.a = col.a
	return c


## Every part comes down to this one (ModelKit): placed, and damaged, here.
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, inside: Vector3) -> void:
	super.tri(_warp(a), _warp(b), _warp(c), _worn(col, (a + b + c) / 3.0) if dam else col, _warp(inside))


# --- Parts ---------------------------------------------------------------------

## A square (or oblong) ring at height y, half sizes rx and rz, its corners cut.
static func sq(rx: float, y: float, rz := -1.0, cut := 0.12) -> Array:
	if rz < 0.0:
		rz = rx
	var c := minf(rx, rz) * cut
	return [Vector3(rx - c, y, -rz), Vector3(rx, y, -rz + c), Vector3(rx, y, rz - c), Vector3(rx - c, y, rz),
		Vector3(-rx + c, y, rz), Vector3(-rx, y, rz - c), Vector3(-rx, y, -rz + c), Vector3(-rx + c, y, -rz)]


static func moved(r: Array, by: Vector3) -> Array:
	return r.map(func(p: Vector3) -> Vector3: return p + by)


static func disc(c: Vector3, r: float, n := 12) -> Array:
	return P.disc(c, r, n)


## Rings going up, a colour for each step between them, one for the ends. Two
## rings at one height make a ledge (facing up where the wall steps in, down
## where it steps out).
func stack(rings: Array, cols: Array, top: Color) -> void:
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		if absf(a[0].y - b[0].y) < 0.5:
			var m := _mid(a)
			P.band(self, a, b, cols[i], Vector3.UP if (b[0] - m).length() < (a[0] - m).length() else Vector3.DOWN)
		else:
			loft([a, b], func(_i: int, _q: int, _m: Vector3) -> Color: return cols[i], false)
	P.face(self, rings[-1], top, Vector3.UP)
	if rings[0][0].y > 1.0:
		P.face(self, rings[0], top, Vector3.DOWN)


func bar(p: Vector3, q: Vector3, w: float, col: Color) -> void:
	P.bar(self, p, q, w, w, col)


## A box standing on the ground of x0..x1, z0..z1: a dark foot, walls, a roof with a rim.
func block(x0: float, z0: float, x1: float, z1: float, h: float, y0 := 0.0) -> void:
	var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
	var rx := (x1 - x0) / 2
	var rz := (z1 - z0) / 2
	var foot := minf(h * 0.12, 160.0)
	stack([moved(sq(rx, y0, rz, 0.05), c), moved(sq(rx, y0 + foot, rz, 0.05), c), moved(sq(rx * 0.985, y0 + foot, rz * 0.985, 0.05), c),
		moved(sq(rx * 0.985, y0 + h * 0.93, rz * 0.985, 0.05), c), moved(sq(rx, y0 + h * 0.94, rz, 0.05), c),
		moved(sq(rx, y0 + h, rz, 0.05), c)], [trim, trim, wall, trim, trim], roof)


## n lights (or anything small) evenly from p to q, each a box of half size s.
func row(p: Vector3, q: Vector3, n: int, s: Vector3, col: Color) -> void:
	if far:
		return
	for i in n:
		var c := p.lerp(q, (i + 0.5) / n)
		box(c - s, c + s, col)


## A chimney: banded, a hot throat, lamps near the top.
func chimney(x: float, z: float, y0: float, y1: float, r0: float, r1: float) -> void:
	var n := 6 if far else 12
	var at := func(f: float, k := 1.0) -> Array: return disc(Vector3(x, lerpf(y0, y1, f), z), lerpf(r0, r1, f) * k, n)
	stack([at.call(0.0, 1.25), at.call(0.06, 1.2), at.call(0.08), at.call(0.78), at.call(0.78, 1.04), at.call(0.86, 1.04),
		at.call(0.86), at.call(0.96), at.call(0.97, 1.15), at.call(1.0, 1.15)],
		[trim, trim, wall, trim, roof, trim, wall, trim, trim], hot)
	if not far:
		var ring_lo := disc(Vector3(x, y1 + 2, z), r1 * 1.15, n)
		var ring_in := disc(Vector3(x, y1 + 2, z), r1 * 0.75, n)
		P.band(self, ring_lo, ring_in, trim, Vector3.UP)
		for f in [0.5, 0.93]:
			var r := lerpf(r0, r1, f) + 8.0
			for a in 4:
				var c := Vector3(x + cos(TAU * a / 4.0) * r, lerpf(y0, y1, f), z + sin(TAU * a / 4.0) * r)
				box(c - Vector3.ONE * 16, c + Vector3.ONE * 16, glow)


## A round tank standing up: r, height h.
func vessel(x: float, z: float, r: float, h: float, y0 := 0.0) -> void:
	var n := 8 if far else 14
	var at := func(f: float, k: float) -> Array: return disc(Vector3(x, y0 + h * f, z), r * k, n)
	stack([at.call(0.0, 1.0), at.call(0.05, 1.0), at.call(0.05, 0.96), at.call(0.72, 0.96), at.call(0.72, 0.985), at.call(0.76, 0.985),
		at.call(0.76, 0.96), at.call(0.88, 0.96), at.call(0.97, 0.6), at.call(1.0, 0.25)],
		[trim, trim, steel, trim, glow, trim, steel, roof, roof], trim)


## A lattice mast on four legs: from y0 (half width w0) to y1 (w1), n bays.
func lattice(x: float, z: float, y0: float, y1: float, w0: float, w1: float, n: int, t: float, col: Color, wz := 1.0) -> void:
	var at := func(f: float, i: int) -> Vector3:
		var w := lerpf(w0, w1, f)
		return Vector3(x + w * (1 if i == 0 or i == 3 else -1), lerpf(y0, y1, f), z + w * wz * (1 if i < 2 else -1))
	for i in 4:
		bar(at.call(0.0, i), at.call(1.0, i), t, col)
	if far:
		n = mini(n, 2)
	for b in n:
		# Bays shorter toward the top, as the mast narrows.
		var f0 := 1.0 - pow(1.0 - float(b) / n, 1.25)
		var f1 := 1.0 - pow(1.0 - float(b + 1) / n, 1.25)
		for i in 4:
			var j := (i + 1) % 4
			bar(at.call(f0, i), at.call(f1, j), t * 0.55, col)
			if not far:
				bar(at.call(f0, j), at.call(f1, i), t * 0.55, col)
				bar(at.call(f1, i), at.call(f1, j), t * 0.55, col)


## A gantry of columns and beams over x0..x1, z0..z1: columns at each step, beams at the heights ys.
func gantry(xs: Array, zs: Array, ys: Array, t: float) -> void:
	for x in xs:
		for z in zs:
			box(Vector3(x - t if x > 0 else x, 0, z - t if z > 0 else z), Vector3(x if x > 0 else x + t, ys[-1], z if z > 0 else z + t), steel)
	for y in ys:
		if far and y != ys[-1]:
			continue
		for z in zs:
			var z0: float = z - t if z > 0 else z
			box(Vector3(xs[0], y - t, z0), Vector3(xs[-1], y, z0 + t), steel if y != ys[-1] else roof)
		for x in xs:
			var x0: float = x - t if x > 0 else x
			box(Vector3(x0, y - t, zs[0]), Vector3(x0 + t, y, zs[-1]), steel if y != ys[-1] else roof)


## A dish facing `n`: a shallow bowl of radius r at c, a horn before it.
func dish(c: Vector3, n: Vector3, r: float) -> void:
	n = n.normalized()
	var u := n.cross(Vector3.UP).normalized()
	var v := u.cross(n)
	var ring_at := func(k: float, d: float) -> Array:
		var out := []
		for i in (8 if far else 14):
			var a := TAU * i / (8.0 if far else 14.0)
			out.append(c + (u * cos(a) + v * sin(a)) * r * k + n * d * r)
		return out
	stack([ring_at.call(0.2, -0.3), ring_at.call(0.65, -0.16), ring_at.call(1.0, 0.1), ring_at.call(0.94, 0.12)],
		[wall, roof, trim], panel)
	if not far:
		bar(c + n * r * 0.1, c + n * r * 0.75, r * 0.05, trim)
		var h := c + n * r * 0.75
		box(h - Vector3.ONE * r * 0.09, h + Vector3.ONE * r * 0.09, glow)


## A profile (points across, height) run along x or z between a and b: arched
## and pitched buildings. col.call(i) gives the colour of the i-th strip.
func run(profile: Array, along_x: bool, a: float, b: float, col: Callable, ends: Color, scale := 1.0) -> void:
	var rings := []
	for e in [a, b]:
		rings.append(profile.map(func(p: Array) -> Vector3:
			return Vector3(e, p[1] * scale, p[0] * scale) if along_x else Vector3(p[0] * scale, p[1] * scale, e)))
	loft(rings, func(i: int, q: int, _m: Vector3) -> Color: return ends if i < 0 or i >= 2 else col.call(q))


func done(panel_to: float) -> ArrayMesh:
	var m := ModelKit.material()
	m.set_shader_parameter("panel_size", panel_to)
	m.set_shader_parameter("panel_width", panel_to / 55.0)
	m.set_shader_parameter("panel_dark", 0.62)
	m.set_shader_parameter("spec_strength", 0.16)
	return commit(m)
