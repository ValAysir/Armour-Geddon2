extends RefCounted
## Port (the modern look): the gun turret (shape 202) in higher detail, in the
## original's envelope (x +-200, y -111..111, z -350..349): a wedge of a housing
## widening to the back, a raked back, two pairs of barrels, one above the
## other. The original's emplacements have a gun drawn on them all the time, and
## the live turret appears over that one when it wakes; the modern ones
## (models/buildings.gd, _emplacement and _pad) have a closed cupola there,
## small enough to be inside the live turret whichever way it turns.

const P := preload("enemy_parts.gd")


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for t in [[-155, 148, 55], [-60, 162, 82], [233, 200, 111]]:
		var z: float = t[0]
		var w: float = t[1]
		var h: float = t[2]
		rings.append([Vector3(-w, -100, z), Vector3(-w, h * 0.35, z), Vector3(-w * 0.72, h, z), Vector3(w * 0.72, h, z),
			Vector3(w, h * 0.35, z), Vector3(w, -100, z)])
	rings.append([Vector3(-110, -60, 340), Vector3(-110, -30, 345), Vector3(-90, -10, 340), Vector3(90, -10, 340),
		Vector3(110, -30, 345), Vector3(110, -60, 340)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return P.TRIM
		if q == 5:
			return P.BELLY
		if q == 2:
			return P.HULL_TOP
		return P.TRIM if i == 2 else P.HULL)
	k.box(Vector3(-150, -112, -150), Vector3(150, -98, 220), P.TRIM)
	# The sight in the front, a black band across the roof, vents at the back.
	k.box(Vector3(-34, 14, -166), Vector3(34, 44, -150), P.TRIM)
	k.box(Vector3(-24, 20, -169), Vector3(24, 38, -164), P.GLOW)
	k.slab([Vector3(-122, 90, 40), Vector3(122, 90, 40), Vector3(128, 97, 100), Vector3(-128, 97, 100)], [8, 8, 8, 8],
		Vector3(0, 0.99, -0.1).normalized(), P.TRIM, P.TRIM, P.TRIM)
	for s in [-1.0, 1.0]:
		for g in [Vector3(87, 4, 0), Vector3(55, -41, 0)]:
			var c := ModelKit.mx(g, s)
			P.tube(k, [P.ring(c, -196, 20, 20), P.ring(c, -140, 23, 23)], P.TRIM, P.TRIM)
			P.tube(k, [P.ring(c, -336, 9, 9, 6), P.ring(c, -190, 12, 12, 6)], P.PANEL, P.DARK)
			P.tube(k, [P.ring(c, -350, 14, 14, 6), P.ring(c, -318, 14, 14, 6)], P.DARK, P.GLOW)
		# An ammunition drum each side, a light along the housing.
		P.box(k, s, Vector3(170, -86, 20), Vector3(198, 0, 190), P.PANEL)
		P.box(k, s, Vector3(196, -50, 40), Vector3(201, -36, 170), P.GLOW)
	return k.commit(ModelKit.material())
