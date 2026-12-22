extends RefCounted
## Port (the modern look): the light tank (design 1, shape 1) in higher
## detail, in the original's envelope (x +-222, y -139..138, z -400..400) so
## it sits where the original does; the original's data still does the
## driving, the hits and the hardpoints. It keeps the original's make-up:
## - a long low hull, its sides sloping out from a flat deck to the widest
##   line just above the tracks, the nose and tail raked;
## - the tracks under it (the original's grey band), the tread showing;
## - a small sloped turret toward the back, a launcher pod on each side of
##   it, a hatch on the roof and a whip aerial behind;
## - a long thin gun far forward over the nose (the original's to z -384).
## Sci-fi in the finish, as the fighter and the heavy tank.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const BELLY := Color(0.12, 0.13, 0.15)
const DARK := Color(0.05, 0.055, 0.065)
const TREAD := Color(0.09, 0.09, 0.1)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

# The hull's stations: z, deck half width, deck height (the widest line x
# +-222 at y -86 below, the bottom x +-196 at y -92).
const HULL_ST := [[-400, 110, -68], [-352, 168, -42], [-254, 181, -25], [338, 181, -25], [400, 140, -52]]
# The tracks' stations: z, top, bottom (x 146..200 each side).
const TRACK_ST := [[-384, -92, -108], [-354, -92, -139], [306, -92, -139], [374, -92, -108]]
# The turret's stations: z, base half width (y -25), shoulder half width and
# height, roof half width and height.
const TURRET_ST := [[-88, 86, 66, 4, 38, 18], [27, 126, 104, 20, 75, 47], [209, 126, 104, 20, 75, 47],
	[279, 120, 92, 14, 58, 38]]


static func build() -> ArrayMesh:
	var k := ModelKit.new()
	var rings := []
	for s in HULL_ST:
		var z: float = s[0]
		var wide := 222.0 if absf(z) < 390.0 else 212.0
		rings.append([Vector3(-s[1], s[2], z), Vector3(s[1], s[2], z), Vector3(wide, -86, z), Vector3(196, -92, z),
			Vector3(-196, -92, z), Vector3(-wide, -86, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return HULL
		if q == 0:
			return HULL_TOP if i < 2 else HULL
		if q == 3:
			return BELLY
		return HULL)
	for s in [-1.0, 1.0]:
		var m := func(v: Vector3) -> Vector3: return ModelKit.mx(v, s)
		# A light strip down the deck's edge, an orange stripe along the side.
		k.box(m.call(Vector3(176, -26, -250)).min(m.call(Vector3(183, -21, 330))),
			m.call(Vector3(176, -26, -250)).max(m.call(Vector3(183, -21, 330))), GLOW)
		k.slab([m.call(Vector3(204, -58, -300)), m.call(Vector3(204, -58, 40)), m.call(Vector3(211, -68, 40)),
			m.call(Vector3(211, -68, -330))], [3, 3, 3, 3], Vector3(s * 0.83, 0.56, 0).normalized(), ACCENT, ACCENT, ACCENT)
		# Headlights in the nose, exhausts in the tail.
		k.box(m.call(Vector3(120, -70, -396)).min(m.call(Vector3(160, -60, -388))),
			m.call(Vector3(120, -70, -396)).max(m.call(Vector3(160, -60, -388))), GLOW)
		k.box(m.call(Vector3(70, -64, 392)).min(m.call(Vector3(130, -50, 398))),
			m.call(Vector3(70, -64, 392)).max(m.call(Vector3(130, -50, 398))), HOT)
		_track(k, s)
		_launcher(k, s)
	# The glacis plate and the driver's sight on it (the original's).
	k.slab([Vector3(-89, -24, -88), Vector3(89, -24, -88), Vector3(126, -24, -4), Vector3(-126, -24, -4)],
		[3, 3, 3, 3], Vector3.UP, PANEL, PANEL, PANEL)
	k.box(Vector3(-59, -25, -52), Vector3(-21, 8, -34), HULL_TOP)
	k.box(Vector3(-55, -2, -54), Vector3(-25, 5, -52), GLOW)
	# Panel lines across the deck.
	for z in [-180.0, 300.0]:
		k.box(Vector3(-176, -26, z), Vector3(176, -23, z + 3), DARK)
	_turret(k)
	k.spin = Vector3(25, 3, -78)  # the gun goes up and down about its mantlet
	_gun(k)
	k.spin = Vector3.ZERO
	var mesh := k.commit(ModelKit.material())
	mesh.set_meta("gun", true)  # World viewer raises it (gun_angle)
	mesh.custom_aabb = mesh.get_aabb().merge(AABB(Vector3(-60, 0, -420), Vector3(120, 420, 420)))  # with it up
	return mesh


## A track: the run of the tread under the hull, its bars on the outer side.
static func _track(k: ModelKit, s: float) -> void:
	var rings := []
	for t in TRACK_ST:
		var z: float = t[0]
		var top: float = t[1]
		var bot: float = t[2]
		var mid := lerpf(top, bot, 0.5)
		rings.append([ModelKit.mx(Vector3(146, top, z), s), ModelKit.mx(Vector3(200, top, z), s),
			ModelKit.mx(Vector3(204, mid, z), s), ModelKit.mx(Vector3(198, bot, z), s),
			ModelKit.mx(Vector3(150, bot, z), s), ModelKit.mx(Vector3(143, mid, z), s)])
	k.loft(rings, func(_i: int, _q: int, _m: Vector3) -> Color: return TREAD)
	var z := -340.0
	while z < 296.0:
		k.box(ModelKit.mx(Vector3(199, -138, z), s).min(ModelKit.mx(Vector3(206, -100, z + 12), s)),
			ModelKit.mx(Vector3(199, -138, z), s).max(ModelKit.mx(Vector3(206, -100, z + 12), s)), DARK)
		z += 30.0
	# Its drive wheel's hub, glowing, at the back end.
	k.box(ModelKit.mx(Vector3(204, -126, 336), s).min(ModelKit.mx(Vector3(208, -106, 356), s)),
		ModelKit.mx(Vector3(204, -126, 336), s).max(ModelKit.mx(Vector3(208, -106, 356), s)), GLOW)


static func _turret(k: ModelKit) -> void:
	var rings := []
	for t in TURRET_ST:
		var z: float = t[0]
		rings.append([Vector3(-t[1], -25, z), Vector3(-t[2], t[3], z), Vector3(-t[4], t[5], z), Vector3(t[4], t[5], z),
			Vector3(t[2], t[3], z), Vector3(t[1], -25, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return HULL
		return HULL_TOP if q == 2 else HULL)
	# The hatch (the original's on the roof), the aerial and its light.
	k.loft([_disc(Vector3(-23, 47, 150), 26), _disc(Vector3(-23, 53, 150), 22)],
		func(_i: int, _q: int, _m: Vector3) -> Color: return PANEL)
	k.box(Vector3(74, 40, 264), Vector3(80, 138, 270), DARK)
	k.box(Vector3(72, 134, 262), Vector3(82, 142, 272), GLOW)
	# Vision strips round the turret's front.
	for s in [-1.0, 1.0]:
		k.box(ModelKit.mx(Vector3(70, 30, -60), s).min(ModelKit.mx(Vector3(104, 35, -56), s)),
			ModelKit.mx(Vector3(70, 30, -60), s).max(ModelKit.mx(Vector3(104, 35, -56), s)), GLOW)


## A launcher pod on the turret's side (the original's, x 83..138, y 3..57,
## z 67..206): an eight-sided tube, four missile tips glowing in its front,
## an orange band round it.
static func _launcher(k: ModelKit, s: float) -> void:
	var c := ModelKit.mx(Vector3(111, 30, 0), s)
	var rings := [_tube(c, 67, 22), _tube(c, 76, 27), _tube(c, 196, 27), _tube(c, 206, 22)]
	k.loft(rings, func(i: int, _q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return DARK
		return ACCENT if i == 2 else PANEL)
	for dx in [-9.0, 9.0]:
		for dy in [-9.0, 9.0]:
			var p := c + Vector3(dx, dy, 64)
			k.box(p - Vector3(5, 5, 2), p + Vector3(5, 5, 3), HOT)
	# Its mount to the turret.
	k.box(ModelKit.mx(Vector3(78, 20, 110), s).min(ModelKit.mx(Vector3(92, 40, 170), s)),
		ModelKit.mx(Vector3(78, 20, 110), s).max(ModelKit.mx(Vector3(92, 40, 170), s)), HULL)


## An eight-sided ring round the z axis through c, at z, radius r.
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


## The long gun (the original's: x +-12, y 13..37, to z -384): a mantlet, a
## tapering barrel, a glowing band and a muzzle brake.
static func _gun(k: ModelKit) -> void:
	var c := Vector3(0, 25, 0)
	k.box(Vector3(-32, 2, -100), Vector3(32, 42, -70), HULL_TOP)
	k.loft([_tube(c, -100, 14), _tube(c, -240, 12), _tube(c, -362, 10)],
		func(_i: int, _q: int, _m: Vector3) -> Color: return HULL)
	k.loft([_tube(c, -200, 15), _tube(c, -214, 15)], func(_i: int, _q: int, _m: Vector3) -> Color: return GLOW, false)
	k.box(Vector3(-16, 12, -386), Vector3(16, 38, -360), HULL_TOP)
	for z in [-382.0, -372.0]:
		k.box(Vector3(-17, 22, z), Vector3(17, 28, z + 4), DARK)
	k.box(Vector3(-5, 20, -388), Vector3(5, 30, -385), GLOW)
