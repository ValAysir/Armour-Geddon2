extends RefCounted
## Port (the modern look): the MDP (design 2, shape 12) in higher detail, in
## the original's envelope (x +-300, y -280..281, z -460..460) so it sits
## where the original does; the original's data still does the driving, the
## hits and the hardpoints. It keeps the original's make-up:
## - a big armoured box of a body, its front a long slope of glass up to the
##   roof, windows in its sides behind the cab, vents further back;
## - two broad track units under it;
## - the large array housing high on two struts over the roof, its black face
##   forward, falling away to the back;
## - a grille across the nose, an aerial at the back corner.
## Sci-fi in the finish, as the others: gunmetal, orange markings, cyan
## strips; the array's face a grid of glowing cells.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const TREAD := Color(0.09, 0.09, 0.1)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLASS := Color(0.08, 0.22, 0.32, ModelKit.ALPHA_GLASS)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)
const CELL := Color(0.05, 0.3, 0.42, ModelKit.ALPHA_LIGHT)  # the array's cells, a dim glow

# The body's stations: z, roof height, the roof's chamfer down to the sides,
# the sides' lower edge (the bottom at y -172, x +-286).
const BODY := [[-460, -95, -108, -150], [-436, -84, -97, -156], [-230, 11, -6, -150], [377, 47, 30, -150],
	[460, -138, -146, -160]]
# The windscreen: the roof faces from the nose to z -230.
const SCREEN_TO := 2
# The track units' stations: z, top, bottom (x 91..264 each side).
const TRACK_ST := [[-432, -186, -232], [-395, -174, -280], [308, -174, -280], [397, -186, -232]]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for b in BODY:
		var z: float = b[0]
		var w_roof := 270.0 if absf(z) < 440.0 else 250.0
		rings.append([Vector3(-w_roof, b[1], z), Vector3(w_roof, b[1], z), Vector3(300, b[2], z), Vector3(300, b[3], z),
			Vector3(286, -172, z), Vector3(-286, -172, z), Vector3(-300, b[3], z), Vector3(-300, b[2], z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return HULL
		if i < SCREEN_TO and (q == 0 or q == 1 or q == 7) and i > 0:
			return GLASS  # the windscreen, wrapping round its corners
		if i == 0 and q == 0:
			return HULL_TOP  # the brow under the glass
		if q == 0:
			return HULL_TOP
		if q == 4 or q == 5:
			return BELLY
		return HULL)
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		var side := Vector3(s, 0, 0)
		# The side windows behind the cab (the original's), a light strip over them.
		k.slab([m.call(Vector3(302, -13, -281)), m.call(Vector3(302, -12, -174)), m.call(Vector3(302, -67, -202)),
			m.call(Vector3(302, -67, -402))], [3, 3, 3, 3], side, GLASS, GLASS, DARK)
		k.box(m.call(Vector3(300, -2, -300)).min(m.call(Vector3(304, 3, -170))),
			m.call(Vector3(300, -2, -300)).max(m.call(Vector3(304, 3, -170))), GLOW)
		# The vents (the original's two slots), their insides glowing.
		for z in [184.0, 232.0]:
			k.box(m.call(Vector3(300, -119, z)).min(m.call(Vector3(304, -23, z + 20))),
				m.call(Vector3(300, -119, z)).max(m.call(Vector3(304, -23, z + 20))), DARK)
			k.box(m.call(Vector3(302, -110, z + 4)).min(m.call(Vector3(305, -32, z + 16))),
				m.call(Vector3(302, -110, z + 4)).max(m.call(Vector3(305, -32, z + 16))), HOT)
		# An orange stripe low along the side, a cyan strip along the roof's edge.
		k.box(m.call(Vector3(300, -146, -400)).min(m.call(Vector3(304, -136, 400))),
			m.call(Vector3(300, -146, -400)).max(m.call(Vector3(304, -136, 400))), ACCENT)
		k.box(m.call(Vector3(282, 22, -150)).min(m.call(Vector3(290, 28, 360))),
			m.call(Vector3(282, 22, -150)).max(m.call(Vector3(290, 28, 360))), GLOW)
		# Panel lines down the side.
		for z in [-120.0, 80.0, 300.0]:
			k.box(m.call(Vector3(300, -150, z)).min(m.call(Vector3(303, 20, z + 3))),
				m.call(Vector3(300, -150, z)).max(m.call(Vector3(303, 20, z + 3))), DARK)
		_track(k, s)
		# The array's strut (the original's, from the roof up to its underside).
		k.slab([m.call(Vector3(207, 26, 29)), m.call(Vector3(207, 34, 145)), m.call(Vector3(207, 112, 129)),
			m.call(Vector3(207, 122, 55))], [18, 18, 14, 14], side, HULL, HULL, DARK)
	# The windscreen's frame: a pillar down its middle and a strip along its top.
	var slope := Vector3(0, 106, 206).normalized()  # up the glass, from z -436 to -230
	var g_n := Vector3(0, 206, -106).normalized()  # the glass's outward normal
	var lo := Vector3(0, -84, -436) + g_n * 2.0
	var hi := Vector3(0, 11, -230) + g_n * 2.0
	k.slab([lo + Vector3(-9, 0, 0), lo + Vector3(9, 0, 0), hi + Vector3(9, 0, 0), hi + Vector3(-9, 0, 0)],
		[4, 4, 4, 4], g_n, HULL, HULL, HULL)
	k.slab([hi - slope * 18 + Vector3(-270, 0, 0), hi - slope * 18 + Vector3(270, 0, 0), hi + Vector3(270, 0, 0),
		hi + Vector3(-270, 0, 0)], [4, 4, 4, 4], g_n, HULL, HULL, HULL)
	# The grille across the nose (the original's), its lights.
	k.box(Vector3(-223, -158, -458), Vector3(223, -110, -440), HULL_TOP)
	for i in 4:
		var y := -152.0 + i * 11.0
		k.box(Vector3(-150, y, -461), Vector3(150, y + 5, -457), DARK)
	for s in [-1.0, 1.0]:
		k.box(ModelKit.mx(Vector3(165, -150, -462), s).min(ModelKit.mx(Vector3(215, -118, -458), s)),
			ModelKit.mx(Vector3(165, -150, -462), s).max(ModelKit.mx(Vector3(215, -118, -458), s)), GLOW)
	# Roof hatch and the aerial at the back corner (the original's, to y 281).
	k.box(Vector3(-90, 38, 300), Vector3(90, 50, 360), PANEL)
	k.box(Vector3(268, -60, 410), Vector3(292, -20, 436), HULL)
	k.box(Vector3(276, -20, 418), Vector3(284, 276, 426), DARK)
	k.box(Vector3(274, 274, 416), Vector3(286, 286, 428), GLOW)
	_array(k)
	return k.commit(ModelKit.material())


## A track unit: the tread round its run, bars along the outer side, glowing hubs.
static func _track(k: ModelKit, s: float) -> void:
	var rings := []
	for t in TRACK_ST:
		var z: float = t[0]
		var top: float = t[1]
		var bot: float = t[2]
		var mid := lerpf(top, bot, 0.5)
		rings.append([ModelKit.mx(Vector3(91, top, z), s), ModelKit.mx(Vector3(264, top, z), s),
			ModelKit.mx(Vector3(268, mid, z), s), ModelKit.mx(Vector3(260, bot, z), s),
			ModelKit.mx(Vector3(95, bot, z), s), ModelKit.mx(Vector3(87, mid, z), s)])
	k.loft(rings, func(_i: int, _q: int, _m: Vector3) -> Color: return TREAD)
	var z := -384.0
	while z < 300.0:
		k.box(ModelKit.mx(Vector3(264, -279, z), s).min(ModelKit.mx(Vector3(271, -196, z + 14), s)),
			ModelKit.mx(Vector3(264, -279, z), s).max(ModelKit.mx(Vector3(271, -196, z + 14), s)), DARK)
		z += 36.0
	for hz in [-380.0, 350.0]:
		k.box(ModelKit.mx(Vector3(268, -238, hz), s).min(ModelKit.mx(Vector3(273, -214, hz + 24), s)),
			ModelKit.mx(Vector3(268, -238, hz), s).max(ModelKit.mx(Vector3(273, -214, hz + 24), s)), GLOW)
	# A skirt over the tread's top, under the body.
	k.box(ModelKit.mx(Vector3(86, -184, -420), s).min(ModelKit.mx(Vector3(272, -172, 390), s)),
		ModelKit.mx(Vector3(86, -184, -420), s).max(ModelKit.mx(Vector3(272, -172, 390), s)), HULL)


## The array housing (the original's: its face y 127..230 at z -62..-83, its
## back y 77..181 at z 264..286): a deep box falling to the back, its face a
## grid of glowing cells in a dark frame, an orange band round it.
static func _array(k: ModelKit) -> void:
	var front := [Vector3(-260, 230, -64), Vector3(260, 230, -64), Vector3(260, 127, -82), Vector3(-260, 127, -82)]
	var back := [Vector3(-260, 181, 284), Vector3(260, 181, 284), Vector3(260, 77, 266), Vector3(-260, 77, 266)]
	k.loft([front, back], func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0:
			return DARK  # the face
		if i >= 1:
			return HULL
		match q:
			0:
				return HULL_TOP
			2:
				return BELLY
		return HULL)
	# The band round it, near the face.
	for e in [[Vector3(-262, 232, -40), Vector3(262, 222, 10)], [Vector3(-262, 129, -58), Vector3(262, 120, -8)]]:
		k.box(e[0].min(e[1]), e[0].max(e[1]), ACCENT)
	# The cells: six by three on the face, just proud of it.
	var n := Vector3(0, 0.19, -0.98).normalized()  # the face's outward normal
	for row in 3:
		for col in 6:
			var u := -225.0 + col * 90.0
			var t := 0.18 + row * 0.3
			var p: Vector3 = Vector3(u, lerpf(140.0, 218.0, t), lerpf(-79.0, -66.5, t)) + n * 2.0
			var up := Vector3(0, 0.98, 0.19) * 13.0
			var across := Vector3(34, 0, 0)
			k.slab([p - across - up, p + across - up, p + across + up, p - across + up], [2, 2, 2, 2], n, CELL, CELL, CELL)
	# A light on the top edge.
	k.box(Vector3(-8, 228, -66), Vector3(8, 238, -50), GLOW)
