extends RefCounted
## Port (the modern look): the heavy tank (design 0, shape 0) in higher
## detail, in the original's envelope (x +-305, y -103..103, z -450..450) so
## it sits where the original does; the original's data still does the
## driving, the hits and the hardpoints. It keeps the original's make-up:
## - a low hull, a long wedge of a glacis from the nose up to a flat deck;
## - a track pod down each side (the original's grey bands), its tread
##   showing under an armoured skirt;
## - a low faceted turret on the back half of the deck, its long gun running
##   forward over the glacis past the nose's line (the original's to z -411).
## Sci-fi in the finish, as the fighter: gunmetal, orange markings, cyan light
## strips; the gun a rail gun with glowing coils, glowing headlights and
## exhausts.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const TREAD := Color(0.09, 0.09, 0.1)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

# The hull's stations: z, deck half width, deck height, side half width,
# side height, bottom half width, bottom height.
const HULL_ST := [
	[-450, 150, -12, 196, -22, 186, -34], [-405, 166, 4, 224, -28, 200, -80],
	[-47, 200, 46, 228, 22, 200, -95], [301, 200, 46, 228, 22, 200, -95],
	[413, 168, 40, 206, 4, 168, -90], [450, 146, 22, 184, -8, 136, -62]]
# The glacis: the deck faces from the nose to z -47.
const GLACIS_TO := 2

# A track pod's stations: z, top height, bottom height (its sides x 228..305).
const POD_ST := [[-418, -6, -46], [-372, 10, -96], [-330, 12, -103], [360, 12, -103], [398, 10, -96], [430, 0, -60]]
const POD_IN := 226.0
const POD_OUT := 300.0

# The turret's stations: z, base half width (on the deck, y 46), shoulder
# half width and height, roof half width and height.
const TURRET_ST := [
	[-62, 112, 96, 70, 52, 82], [58, 162, 150, 86, 96, 105], [300, 162, 150, 88, 96, 105],
	[372, 112, 104, 80, 70, 98]]


static func _hull_ring(s: Array) -> Array:
	var z: float = s[0]
	return [Vector3(-s[1], s[2], z), Vector3(s[1], s[2], z), Vector3(s[3], s[4], z), Vector3(s[5], s[6], z),
		Vector3(-s[5], s[6], z), Vector3(-s[3], s[4], z)]


static func _turret_ring(s: Array) -> Array:
	var z: float = s[0]
	return [Vector3(-s[1], 46, z), Vector3(-s[2], s[3], z), Vector3(-s[4], s[5], z), Vector3(s[4], s[5], z),
		Vector3(s[2], s[3], z), Vector3(s[1], 46, z)]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	# The hull: the glacis and deck on top, its sides hidden by the pods.
	var rings := []
	for s in HULL_ST:
		rings.append(_hull_ring(s))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return DARK
		if q == 0:
			return HULL_TOP if i < GLACIS_TO else HULL
		if q == 3:
			return BELLY
		return HULL)
	# An orange chevron across the glacis and the headlights in it.
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		k.slab([m.call(Vector3(18, 9, -390)), m.call(Vector3(150, 9, -390)), m.call(Vector3(150, 15, -372)),
			m.call(Vector3(18, 32, -318))], [3, 3, 3, 3], Vector3(0, 0.9, -0.45).normalized(), ACCENT, ACCENT, ACCENT)
		k.box(m.call(Vector3(120, -18, -446)).min(m.call(Vector3(160, -6, -436))),
			m.call(Vector3(120, -18, -446)).max(m.call(Vector3(160, -6, -436))), GLOW)
	# The engine deck behind the turret: dark grille slats, and the exhausts in the back.
	for i in 5:
		var z := 384.0 + i * 12.0
		k.box(Vector3(-120, 40 - i * 3, z), Vector3(120, 44 - i * 3, z + 6), DARK)
	for s in [-1.0, 1.0]:
		k.box(ModelKit.mx(Vector3(60, -30, 448), s).min(ModelKit.mx(Vector3(120, -6, 454), s)),
			ModelKit.mx(Vector3(60, -30, 448), s).max(ModelKit.mx(Vector3(120, -6, 454), s)), HOT)
	for s in [-1.0, 1.0]:
		_pod(k, s)
	_turret(k)
	k.spin = Vector3(60.5, 3, -60)  # the gun goes up and down about its mantlet
	_gun(k)
	k.spin = Vector3.ZERO
	var mesh := k.commit(ModelKit.material())
	mesh.set_meta("gun", true)  # World viewer raises it (gun_angle)
	mesh.custom_aabb = mesh.get_aabb().merge(AABB(Vector3(-60, 0, -420), Vector3(120, 420, 420)))  # with it up
	return mesh


## A track pod: the armoured skirt and fender over the tread, the tread's bars
## along its lower side, light strips and an orange marking.
static func _pod(k: ModelKit, s: float) -> void:
	var rings := []
	for p in POD_ST:
		var z: float = p[0]
		var top: float = p[1]
		var bot: float = p[2]
		var mid := lerpf(top, bot, 0.55)
		rings.append([ModelKit.mx(Vector3(POD_IN, top, z), s), ModelKit.mx(Vector3(POD_OUT, top, z), s),
			ModelKit.mx(Vector3(POD_OUT + 5, mid, z), s), ModelKit.mx(Vector3(POD_OUT - 6, bot, z), s),
			ModelKit.mx(Vector3(POD_IN + 6, bot, z), s), ModelKit.mx(Vector3(POD_IN, mid, z), s)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return TREAD
		match q:
			0:
				return HULL_TOP  # the fender
			1:
				return PANEL if i > 0 and i < rings.size() - 2 else HULL  # the skirt
			2, 3, 4:
				return TREAD  # the tread, under the skirt
		return HULL)
	# The tread's bars on its lower outer side and its underside.
	var z := -326.0
	while z < 356.0:
		k.box(ModelKit.mx(Vector3(POD_OUT - 4, -104, z), s).min(ModelKit.mx(Vector3(POD_OUT + 4, -56, z + 14), s)),
			ModelKit.mx(Vector3(POD_OUT - 4, -104, z), s).max(ModelKit.mx(Vector3(POD_OUT + 4, -56, z + 14), s)), DARK)
		z += 34.0
	# A light strip along the fender's outer edge, an orange marking at its front.
	k.box(ModelKit.mx(Vector3(POD_OUT - 6, 12, -320), s).min(ModelKit.mx(Vector3(POD_OUT + 1, 16, 350), s)),
		ModelKit.mx(Vector3(POD_OUT - 6, 12, -320), s).max(ModelKit.mx(Vector3(POD_OUT + 1, 16, 350), s)), GLOW)
	k.slab([ModelKit.mx(Vector3(POD_OUT + 6, -10, -300), s), ModelKit.mx(Vector3(POD_OUT + 6, -10, -180), s),
		ModelKit.mx(Vector3(POD_OUT + 6, -34, -200), s), ModelKit.mx(Vector3(POD_OUT + 6, -34, -300), s)],
		[3, 3, 3, 3], Vector3(s, 0, 0), ACCENT, ACCENT, ACCENT)
	# The skirt's panel line and its vents.
	k.box(ModelKit.mx(Vector3(POD_OUT + 2, -22, -330), s).min(ModelKit.mx(Vector3(POD_OUT + 6, -19, 360), s)),
		ModelKit.mx(Vector3(POD_OUT + 2, -22, -330), s).max(ModelKit.mx(Vector3(POD_OUT + 6, -19, 360), s)), DARK)
	for i in 4:
		var vz := 120.0 + i * 40.0
		k.box(ModelKit.mx(Vector3(POD_OUT + 2, -14, vz), s).min(ModelKit.mx(Vector3(POD_OUT + 7, 4, vz + 22), s)),
			ModelKit.mx(Vector3(POD_OUT + 2, -14, vz), s).max(ModelKit.mx(Vector3(POD_OUT + 7, 4, vz + 22), s)), DARK)


## The low faceted turret, its hatch, sensor, vision strips and smoke dischargers.
static func _turret(k: ModelKit) -> void:
	var rings := []
	for s in TURRET_ST:
		rings.append(_turret_ring(s))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return HULL
		if q == 2:
			return HULL_TOP  # the roof
		return HULL)
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		# Vision strips along the shoulders, an orange marking on each side.
		k.box(m.call(Vector3(146, 86, 70)).min(m.call(Vector3(153, 91, 220))),
			m.call(Vector3(146, 86, 70)).max(m.call(Vector3(153, 91, 220))), GLOW)
		k.slab([m.call(Vector3(160, 54, 236)), m.call(Vector3(160, 54, 290)), m.call(Vector3(150, 80, 290)),
			m.call(Vector3(150, 80, 250))], [3, 3, 3, 3], Vector3(s, 0.35, 0).normalized(), ACCENT, ACCENT, ACCENT)
		# Smoke dischargers on the front corners.
		for j in 3:
			var z := 10.0 + j * 16.0
			k.box(m.call(Vector3(118, 60 + j * 4, z)).min(m.call(Vector3(150, 72 + j * 4, z + 10))),
				m.call(Vector3(118, 60 + j * 4, z)).max(m.call(Vector3(150, 72 + j * 4, z + 10))), DARK)
	# The commander's hatch and the sensor mast beside it.
	k.loft([_disc(Vector3(-44, 105, 210), 30), _disc(Vector3(-44, 112, 210), 26)],
		func(_i: int, _q: int, _m: Vector3) -> Color: return PANEL)
	k.box(Vector3(42, 105, 236), Vector3(58, 140, 252), HULL)
	k.box(Vector3(34, 138, 230), Vector3(66, 152, 258), DARK)
	k.box(Vector3(38, 141, 228), Vector3(62, 149, 231), GLOW)  # its lens, facing forward
	# Panel lines across the roof.
	for z in [130.0, 250.0]:
		k.box(Vector3(-90, 104, z), Vector3(90, 107, z + 3), DARK)


## An eight-sided disc around `c` (in the x-z plane) of radius r.
static func _disc(c: Vector3, r: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(c + Vector3(cos(a) * r, 0, sin(a) * r))
	return ring


## The rail gun: its mantlet, two rails with a glowing core between, coils
## along it and a muzzle block (the original's barrel: x +-15, y 50..71, to z -411).
static func _gun(k: ModelKit) -> void:
	k.box(Vector3(-46, 46, -86), Vector3(46, 82, -50), HULL_TOP)  # the mantlet
	k.box(Vector3(-30, 52, -92), Vector3(30, 74, -84), DARK)
	for s in [-1.0, 1.0]:
		k.box(ModelKit.mx(Vector3(5, 50, -400), s).min(ModelKit.mx(Vector3(15, 71, -86), s)),
			ModelKit.mx(Vector3(5, 50, -400), s).max(ModelKit.mx(Vector3(15, 71, -86), s)), HULL)
	k.box(Vector3(-4, 57, -396), Vector3(4, 64, -90), GLOW)  # the core between the rails
	for z in [-150.0, -220.0, -290.0, -350.0]:  # the coils
		k.loft([_coil(z, 21, 14), _coil(z - 12, 21, 14)], func(_i: int, _q: int, _m: Vector3) -> Color: return PANEL, false)
		k.loft([_coil(z - 2, 22, 15), _coil(z - 10, 22, 15)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW, false)
	k.box(Vector3(-22, 46, -416), Vector3(22, 75, -396), HULL_TOP)  # the muzzle block
	k.box(Vector3(-6, 56, -418), Vector3(6, 65, -415), GLOW)


## A ring round the gun at z (centre y 60.5), half width hw, half height hh.
static func _coil(z: float, hw: float, hh: float) -> Array:
	var ring := []
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		ring.append(Vector3(cos(a) * hw, 60.5 + sin(a) * hh, z))
	return ring
