extends RefCounted
## Port (the modern look): the computer's hover craft (shape 24) in higher
## detail, in the original's envelope (x +-866, y -199..200, z -675..675). It
## keeps the original's make-up: a hunched cabin low at the front, a tail boom
## climbing behind it to two fins in a V, and one long thin bar right across
## it above the cabin. Here the bar is the wing that carries it: a ducted fan
## at each end, turning (the mesh's meta "rotor", as our helicopter's).

const P := preload("enemy_parts.gd")
const FAN := Vector3(716, 7, -327)
# Cabin and boom: z, half width at the foot, the foot, half width at the top, the top.
const BODY := [[-675, 50, -142, 34, -122], [-540, 150, -199, 70, -92], [-429, 162, -199, 92, -62],
	[-207, 162, -199, 92, -54], [12, 70, -167, 60, -34], [320, 34, -76, 32, 8], [590, 18, -8, 18, 44]]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for b in BODY:
		var z: float = b[0]
		var h := lerpf(b[2], b[4], 0.45)
		var w := maxf(b[1], b[3]) * 1.04
		rings.append([Vector3(-b[3], b[4], z), Vector3(b[3], b[4], z), Vector3(w, h, z), Vector3(b[1], b[2], z),
			Vector3(-b[1], b[2], z), Vector3(-w, h, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return P.TRIM
		if q == 0:
			return P.GLASS if i <= 1 else P.HULL_TOP
		if q == 1 or q == 5:
			return P.GLASS if i == 1 else P.HULL_TOP
		if q == 3:
			return P.BELLY
		return P.HULL)
	# The wing's saddle over the cabin, the wing, its lights.
	k.box(Vector3(-78, -66, -390), Vector3(78, 0, -250), P.HULL)
	k.box(Vector3(-60, 0, -376), Vector3(60, 14, -262), P.TRIM)
	k.box(Vector3(-40, -40, -396), Vector3(40, -18, -388), P.GLOW)
	for s in [-1.0, 1.0]:
		k.slab(P.mir([Vector3(70, -8, -384), Vector3(590, 4, -358), Vector3(590, 4, -296), Vector3(70, -8, -262)], s),
			[34, 20, 20, 34], Vector3.UP, P.HULL_TOP, P.BELLY, P.HULL)
		P.box(k, s, Vector3(330, 2, -374), Vector3(420, 16, -278), P.TRIM)
		_fan(k, s)
		_pod(k, s)
		# The V of the tail.
		var n := Vector3(-0.64 * s, 0.77, 0)
		k.slab(P.mir([Vector3(6, 34, 500), Vector3(150, 158, 596), Vector3(150, 158, 662), Vector3(6, 34, 655)], s),
			[18, 10, 10, 18], n, P.HULL_TOP, P.HULL, P.TRIM)
		k.slab(P.mir([Vector3(150, 158, 596), Vector3(198, 200, 628), Vector3(198, 200, 675), Vector3(150, 158, 662)], s),
			[10, 6, 6, 10], n, P.TRIM, P.TRIM, P.TRIM)
		# Lights along the cabin's foot, an exhaust at the boom's root.
		P.box(k, s, Vector3(158, -192, -500), Vector3(168, -184, -220), P.GLOW)
		P.box(k, s, Vector3(62, -96, 6), Vector3(84, -52, 96), P.TRIM)
		P.box(k, s, Vector3(66, -90, 94), Vector3(80, -58, 99), P.HOT)
	# The chin gun.
	P.tube(k, [P.ring(Vector3(0, -168, 0), -668, 9, 9, 6), P.ring(Vector3(0, -168, 0), -560, 13, 13, 6)], P.DARK, P.GLOW)
	var mesh := k.commit(ModelKit.material())
	mesh.set_meta("rotor", true)  # World viewer turns the fans (rotor_angle)
	return mesh


## A ducted fan at the wing's end: the duct's ring, a hub on two struts, six blades.
static func _fan(k: ModelKit, s: float) -> void:
	var c := ModelKit.mx(FAN, s)
	var n := 14
	var out_lo := P.disc(c + Vector3(0, -34, 0), 138, n)
	var out_hi := P.disc(c + Vector3(0, 30, 0), 150, n)
	var in_lo := P.disc(c + Vector3(0, -34, 0), 122, n)
	var in_hi := P.disc(c + Vector3(0, 30, 0), 126, n)
	for i in n:
		var j := (i + 1) % n
		k.quad(out_lo[i], out_lo[j], out_hi[j], out_hi[i], P.HULL if i % 7 > 1 else P.TRIM, c)
		var mid: Vector3 = (in_lo[i] + in_hi[j]) / 2.0
		k.quad(in_lo[i], in_lo[j], in_hi[j], in_hi[i], P.DARK, mid + (mid - c))
	P.band(k, out_hi, in_hi, P.HULL_TOP, Vector3.UP)
	P.band(k, out_lo, in_lo, P.GLOW, Vector3.DOWN)
	P.bar(k, c + Vector3(-124, -20, 0), c + Vector3(124, -20, 0), 14, 10, P.TRIM)
	k.spin = Vector3(c.x, 1.0, c.z)
	P.tube(k, [P.disc(c + Vector3(0, -14, 0), 26), P.disc(c + Vector3(0, 16, 0), 22)], P.PANEL, P.GLOW)
	for b in 6:
		var a := TAU * b / 6.0
		var along := Vector3(cos(a), 0, sin(a))
		var side := along.cross(Vector3.UP) * 15.0
		var tilt := Vector3(0, 7, 0)
		k.slab([c + along * 20 - side - tilt, c + along * 116 - side - tilt, c + along * 116 + side + tilt, c + along * 20 + side + tilt],
			[4, 3, 3, 4], Vector3.UP, P.PANEL, P.PANEL, P.PANEL)
	k.spin = Vector3.ZERO


## A rocket pod under the wing.
static func _pod(k: ModelKit, s: float) -> void:
	var c := ModelKit.mx(Vector3(300, -52, 0), s)
	P.tube(k, [P.ring(c, -470, 30, 30), P.ring(c, -450, 38, 38), P.ring(c, -220, 38, 38), P.ring(c, -190, 26, 26)], P.PANEL, P.DARK)
	for a in 5:
		var p := c + Vector3(cos(TAU * a / 5.0) * 17, sin(TAU * a / 5.0) * 17, -472)
		k.box(p - Vector3(5, 5, 2), p + Vector3(5, 5, 2), P.HOT)
	P.box(k, s, Vector3(292, -18, -380), Vector3(308, 0, -270), P.TRIM)
