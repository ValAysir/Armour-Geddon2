class_name SculptedHills
extends RefCounted
## Port (Display.lit, the modern look): the hills (scenery shapes 132-143)
## sculpted. Each original hill is a few flat faces; here every face is cut
## into small triangles and the surface pushed in and out from the hill's
## middle as weathered rock: gullies down the slopes, sandstone ledges in
## bands and a rough skin, on the original's
## footprint and height. Each new face keeps the colour word of the original
## face it was cut from, and the result is a Shapes.Shape like any other, so it is
## drawn by the same shader (the rock texture, view distances, haze, the sun
## and the clouds' shadows). The original shape still does the collisions.

const IDS := [132, 133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143]
const TARGET_TRIS := 1400.0  # about how many triangles a sculpted hill has
const BANDS := 7.0  # sandstone ledges up a hill
const LEDGE_OUT := 0.07  # how far a ledge stands out, of the distance to the middle line
const GULLY_IN := 0.16  # how deep a gully cuts in
const SKIN_OUT := 0.09  # the rock's roughness
static var _by_addr := {}  # original addr -> sculpted Shape (or null: not a hill)
static var _hill_addrs := {}


static func is_hill(s: Shapes.Shape) -> bool:
	if _hill_addrs.is_empty() and Game.shapes.size() > 143:
		for id in IDS:
			_hill_addrs[Game.shapes[id].addr] = true
	return _hill_addrs.has(s.addr)


## The sculpted form of a hill, or null when `s` is not one.
static func shape_for(s: Shapes.Shape) -> Shapes.Shape:
	if s.addr == 0 or not is_hill(s):
		return null
	if not _by_addr.has(s.addr):
		_by_addr[s.addr] = _sculpt(s)
	return _by_addr[s.addr]


# --- Noise (value noise, deterministic per hill) ------------------------------

static func _hash3(ix: int, iy: int, iz: int, seed: int) -> float:
	var h := (ix * 374761393 + iy * 1103515245 + iz * 668265263 + seed * 1274126177) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return float(h & 0xFFFF) / 65535.0


static func _noise3(x: float, y: float, z: float, seed: int) -> float:
	var ix := int(floor(x))
	var iy := int(floor(y))
	var iz := int(floor(z))
	var fx := x - ix
	var fy := y - iy
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var c := []
	for k in 8:
		c.append(_hash3(ix + (k & 1), iy + ((k >> 1) & 1), iz + ((k >> 2) & 1), seed))
	var x00 := lerpf(c[0], c[1], fx)
	var x10 := lerpf(c[2], c[3], fx)
	var x01 := lerpf(c[4], c[5], fx)
	var x11 := lerpf(c[6], c[7], fx)
	return lerpf(lerpf(x00, x10, fy), lerpf(x01, x11, fy), fz)


static func _fbm3(x: float, y: float, z: float, seed: int, octaves := 4) -> float:
	var s := 0.0
	var amp := 0.5
	var f := 1.0
	for i in octaves:
		s += amp * _noise3(x * f, y * f, z * f, seed + i * 17)
		f *= 2.03
		amp *= 0.5
	return s


## How far a point of the original surface moves out (+) or in (-) from the
## hill's middle, as a share of its distance from the middle line: gullies
## running down the slopes (noise by the angle round the hill, stretched
## up and down), sandstone ledges standing out in bands (by height, the bands
## wandering), and a rough skin. Nothing at the foot (the footprint stays) or
## at the peak.
static func _push(p: Vector3, centre: Vector2, base: float, h: float, span: float, seed: int) -> float:
	var t := clampf((p.y - base) / h, 0.0, 1.0)
	var rel := Vector2(p.x, p.z) - centre
	var ang := atan2(rel.y, rel.x)
	# Gullies: deep narrow runnels.
	var g := 1.0 - absf(2.0 * _fbm3(cos(ang) * 3.0 + 7.0, t * 1.6, sin(ang) * 3.0, seed) - 1.0)
	var gully := pow(g, 3.0) * GULLY_IN
	# Ledges: a band juts out, the rock between sits back.
	var band := t * BANDS + (_fbm3(p.x / span * 3.0, 0.0, p.z / span * 3.0, seed + 3) - 0.5) * 1.2
	var f := band - floorf(band)
	var ledge := (smoothstep(0.0, 0.12, f) * (1.0 - smoothstep(0.55, 0.95, f)) - 0.45) * LEDGE_OUT
	var skin := (_fbm3(p.x / span * 9.0, p.y / span * 9.0, p.z / span * 9.0, seed + 11) - 0.5) * SKIN_OUT
	return (ledge + skin - gully) * smoothstep(0.0, 0.06, t)


static func _sculpt(s: Shapes.Shape) -> Shapes.Shape:
	var tris := []
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for f in s.faces:
		if f.idx.size() < 3 or (f.front == 0 and f.back == 0):
			continue
		var pts := []
		for k in f.idx:
			pts.append(s.verts[k])
		for i in range(1, pts.size() - 1):
			tris.append([pts[0], pts[i], pts[i + 1], f.front, f.back])
	for k in s.verts:
		lo = lo.min(s.verts[k])
		hi = hi.max(s.verts[k])
	var h := hi.y - lo.y
	var span := maxf(hi.x - lo.x, hi.z - lo.z)
	# The middle line: the top's centre (a peak or a mesa's top), else the base's.
	var top_c := Vector2.ZERO
	var nt := 0
	for k in s.verts:
		var v: Vector3 = s.verts[k]
		if v.y > hi.y - h * 0.05:
			top_c += Vector2(v.x, v.z)
			nt += 1
	var centre := top_c / maxi(nt, 1)
	var seed := s.addr & 0xFFFF
	# Every original triangle cut into n x n: every edge in n equal parts, so
	# neighbouring faces still meet exactly.
	var n := clampi(int(round(sqrt(TARGET_TRIS / float(tris.size())))), 6, 18)
	var out := Shapes.Shape.new()
	out.addr = 0
	out.radius = s.radius
	var keys := {}  # position (rounded) -> vertex key, shared along the edges
	var next := [0]
	var vert := func(p: Vector3) -> int:
		var q := Vector3i(roundi(p.x * 4.0), roundi(p.y * 4.0), roundi(p.z * 4.0))
		if keys.has(q):
			return keys[q]
		var rel := Vector2(p.x, p.z) - centre
		var d := rel.length()
		var moved := p
		if d > 1.0:
			var k := _push(p, centre, lo.y, h, span, seed)
			var dir := rel / d
			var by := clampf(k, -0.6, 0.25) * minf(d, span * 0.5)
			moved = Vector3(p.x + dir.x * by, p.y, p.z + dir.y * by)
		var key: int = next[0]
		next[0] += 6
		out.verts[key] = moved
		keys[q] = key
		return key
	for t in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var grid := {}
		for i in n + 1:
			for j in n + 1 - i:
				grid[Vector2i(i, j)] = vert.call(a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n))
		for i in n:
			for j in n - i:
				_face(out, [grid[Vector2i(i, j)], grid[Vector2i(i + 1, j)], grid[Vector2i(i, j + 1)]], t[3], t[4])
				if i + j < n - 1:
					_face(out, [grid[Vector2i(i + 1, j)], grid[Vector2i(i + 1, j + 1)], grid[Vector2i(i, j + 1)]], t[3], t[4])
	return out


## A sub-face, in its original face's winding and colours.
static func _face(out: Shapes.Shape, idx: Array, front: int, back: int) -> void:
	var f := Shapes.Face.new()
	f.idx = PackedInt32Array(idx)
	f.front = front
	f.back = back
	out.faces.append(f)
