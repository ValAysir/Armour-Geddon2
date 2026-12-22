extends RefCounted
## Port (the modern look): the computer's cruise missile (shape 43) in higher
## detail, in the original's envelope (x +-95, y -38..38, z -289..289): a flat
## three-sided body to a sharp nose, small foreplanes, wings and one fin at
## the back, a long flame behind (the original's, z 95..289).

const P := preload("enemy_parts.gd")


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var c := Vector3(0, -22, 0)
	var rings := []
	for t in [[-289, 1.5, 1.5], [-262, 9, 7], [-229, 16, 11], [-60, 20, 13], [70, 22, 14], [95, 18, 12]]:
		rings.append(P.ring(c, t[0], t[1], t[2]))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return P.DARK
		if i <= 1:
			return P.TRIM
		if i == 4:
			return P.PANEL
		return P.HULL_TOP if q < 4 else P.HULL)
	P.tube(k, [P.ring(c, -196, 21, 14), P.ring(c, -188, 21, 14)], P.GLOW, P.GLOW)
	k.box(Vector3(-9, -44, 0), Vector3(9, -32, 74), P.TRIM)
	for s in [-1.0, 1.0]:
		k.slab(P.mir([Vector3(17, -26, 14), Vector3(95, -5, 54), Vector3(95, -5, 80), Vector3(19, -26, 92)], s), [6, 3, 3, 6],
			Vector3(-0.26 * s, 0.96, 0), P.HULL_TOP, P.BELLY, P.TRIM)
		k.slab(P.mir([Vector3(14, -27, -228), Vector3(45, -37, -204), Vector3(45, -37, -194), Vector3(16, -27, -192)], s),
			[4, 2, 2, 4], Vector3.UP, P.TRIM, P.TRIM, P.TRIM)
	k.slab([Vector3(0, -10, 12), Vector3(0, 38, 60), Vector3(0, 38, 84), Vector3(0, -10, 92)], [6, 3, 3, 6], Vector3.RIGHT,
		P.HULL_TOP, P.HULL_TOP, P.TRIM)
	# The flame.
	P.tube(k, [P.ring(c, 95, 14, 9, 6), P.ring(c, 130, 17, 11, 6), P.ring(c, 289, 1, 1, 6)], P.HOT, P.HOT)
	return k.commit(ModelKit.material())
