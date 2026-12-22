class_name LiftModel
extends RefCounted
## Port (the modern look): a lift in higher detail. Model units as the
## original shapes (Godot axes), round the lift's centre, the ground at y 0.
## - build(): the platform (standing in for shape 72, ModernModels: the
##   original's flat square +-1500 with a grey pad on it): a deck +-1490, its
##   top at the ground's level (World viewer sinks the platform a little,
##   LIFT_SINK), with landing markings;
## - shaft(): the shaft under it (standing in for shapes 71 and 70, the
##   original's walls +-1538, 2000 deep): ribbed, panelled walls, a guide
##   rail with warning lights down each, light strips in the corners, a hazard
##   band at the top and a floor at the bottom (the platform's lowest, 2000);
## - frame(): a hazard-striped frame round the mouth on the ground, a light
##   post at each corner (always there, as the mouth is).
## Sci-fi in the finish, as the vehicles.

const HULL := Color(0.17, 0.18, 0.21)
const HULL_TOP := Color(0.24, 0.25, 0.29)
const PANEL := Color(0.42, 0.44, 0.48)
const DARK := Color(0.05, 0.055, 0.065)
const ACCENT := Color(0.9, 0.46, 0.12)
const GLOW := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const HOT := Color(1.0, 0.62, 0.25, ModelKit.ALPHA_LIGHT)

const MOUTH := 1500.0  # the mouth's half size (the shaders' lift_mouth)
const DECK := 1490.0  # the platform's half size
const DEPTH := 2000.0  # the lift's travel (Strategy.LIFT_DEPTH)
const THICK := 70.0  # the platform's thickness


## The platform.
static func build() -> ArrayMesh:
	var k := ModelKit.new()
	k.box(Vector3(-DECK, -THICK, -DECK), Vector3(DECK, 0, DECK), HULL)
	# Its top: dark plating, a lighter pad in the middle (the original's grey).
	k.box(Vector3(-DECK + 4, -1, -DECK + 4), Vector3(DECK - 4, 1, DECK - 4), HULL_TOP)
	k.box(Vector3(-700, 1, -700), Vector3(700, 2, 700), PANEL)
	# A light strip round its edge, inset.
	for s in [-1.0, 1.0]:
		k.box(Vector3(-1400, 1, 1380 * s - 15), Vector3(1400, 3, 1380 * s + 15), GLOW)
		k.box(Vector3(1380 * s - 15, 1, -1400), Vector3(1380 * s + 15, 3, 1400), GLOW)
	# Orange chevrons in the corners.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(1240 * sx, 2, 1240 * sz)
			k.box((c + Vector3(-110 * sx, 0, -30 * sz)).min(c + Vector3(30 * sx, 2, 30 * sz)),
				(c + Vector3(-110 * sx, 0, -30 * sz)).max(c + Vector3(30 * sx, 2, 30 * sz)), ACCENT)
			k.box((c + Vector3(-30 * sx, 0, -110 * sz)).min(c + Vector3(30 * sx, 2, 30 * sz)),
				(c + Vector3(-30 * sx, 0, -110 * sz)).max(c + Vector3(30 * sx, 2, 30 * sz)), ACCENT)
	# A ring of light round the pad.
	var outer := []
	var inner := []
	for i in 24:
		var a := TAU * i / 24.0
		outer.append(Vector3(cos(a) * 640, 3, sin(a) * 640))
		inner.append(Vector3(cos(a) * 600, 3, sin(a) * 600))
	for i in 24:
		var j := (i + 1) % 24
		k.quad(outer[i], outer[j], inner[j], inner[i], GLOW, Vector3(0, -50, 0))
	# Its edge: an orange band round the sides.
	for s in [-1.0, 1.0]:
		k.box(Vector3(-DECK - 2, -30, DECK * s - 2), Vector3(DECK + 2, -18, DECK * s + 2), ACCENT)
		k.box(Vector3(DECK * s - 2, -30, -DECK - 2), Vector3(DECK * s + 2, -18, DECK + 2), ACCENT)
	return k.commit(ModelKit.material())


## The shaft under the mouth: four walls facing in, down to the floor.
static func shaft() -> ArrayMesh:
	var k := ModelKit.new()
	for w in 4:
		_wall(k, w)
	# The floor, under the platform at its lowest; a light strip round it.
	var y := -DEPTH - THICK - 10.0
	k.quad(Vector3(-MOUTH, y, -MOUTH), Vector3(MOUTH, y, -MOUTH), Vector3(MOUTH, y, MOUTH), Vector3(-MOUTH, y, MOUTH), DARK,
		Vector3(0, y - 100, 0))
	# The corner pillars, a light strip up each.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(MOUTH * sx, 0, MOUTH * sz)
			k.box((c + Vector3(-90 * sx, -DEPTH - 80, -90 * sz)).min(c + Vector3(10 * sx, 0, 10 * sz)),
				(c + Vector3(-90 * sx, -DEPTH - 80, -90 * sz)).max(c + Vector3(10 * sx, 0, 10 * sz)), HULL_TOP)
			k.box((c + Vector3(-96 * sx, -DEPTH - 60, -96 * sz)).min(c + Vector3(-84 * sx, -20, -84 * sz)),
				(c + Vector3(-96 * sx, -DEPTH - 60, -96 * sz)).max(c + Vector3(-84 * sx, -20, -84 * sz)), GLOW)
	return k.commit(ModelKit.material())


## Wall w (0 +x, 1 -x, 2 +z, 3 -z): its plating, ribs across it, a hazard
## band at the top, a guide rail down its middle with warning lights.
static func _wall(k: ModelKit, w: int) -> void:
	var out: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD][w]
	var along := Vector3(0, 0, 1) if absf(out.x) > 0.5 else Vector3(1, 0, 0)
	var at := func(u: float, y: float, d: float) -> Vector3:  # u along, y up, d into the wall from the mouth's line
		return along * u + Vector3(0, y, 0) + out * (MOUTH + d)
	var behind: Vector3 = out * (MOUTH + 500)
	var bottom := -DEPTH - THICK - 10.0
	# The plating, in bands.
	var y := 0.0
	var band := 0
	while y > bottom:
		var y2 := maxf(y - 250.0, bottom)
		k.quad(at.call(-MOUTH, y, 0), at.call(MOUTH, y, 0), at.call(MOUTH, y2, 0), at.call(-MOUTH, y2, 0),
			PANEL if band % 2 == 0 else HULL, behind + Vector3(0, (y + y2) / 2, 0))
		y = y2
		band += 1
	# Ribs across it.
	for ry in range(-250, int(bottom), -250):
		_box(k, at.call(-MOUTH, ry - 10, -26), at.call(MOUTH, ry + 10, 0), DARK)
	# The hazard band at the top: orange and dark stripes.
	var u := -MOUTH
	var stripe := 0
	while u < MOUTH:
		var u2 := minf(u + 125.0, MOUTH)
		_box(k, at.call(u, -170, -6), at.call(u2, -60, 0), ACCENT if stripe % 2 == 0 else DARK)
		u = u2
		stripe += 1
	# The guide rail and its warning lights.
	_box(k, at.call(-50, bottom, -44), at.call(50, -20, 0), DARK)
	for ly in range(-300, int(bottom) + 100, -400):
		_box(k, at.call(-70, ly - 20, -50), at.call(-54, ly + 20, -30), HOT)
		_box(k, at.call(54, ly - 20, -50), at.call(70, ly + 20, -30), HOT)


## The mouth's frame on the ground: a band round it, striped, light posts at the corners.
static func frame() -> ArrayMesh:
	var k := ModelKit.new()
	var outer := MOUTH + 150.0
	for s in [-1.0, 1.0]:
		k.box(Vector3(-outer, 0, MOUTH * s).min(Vector3(outer, 8, outer * s)),
			Vector3(-outer, 0, MOUTH * s).max(Vector3(outer, 8, outer * s)), HULL)
		k.box(Vector3(MOUTH * s, 0, -MOUTH).min(Vector3(outer * s, 8, MOUTH)),
			Vector3(MOUTH * s, 0, -MOUTH).max(Vector3(outer * s, 8, MOUTH)), HULL)
	# Stripes along each side, set into its top.
	var u := -outer + 30.0
	var n := 0
	while u < outer - 30.0:
		if n % 2 == 0:
			for s in [-1.0, 1.0]:
				k.box(Vector3(u, 8, MOUTH * s + 30 * s).min(Vector3(u + 80, 10, outer * s - 30 * s)),
					Vector3(u, 8, MOUTH * s + 30 * s).max(Vector3(u + 80, 10, outer * s - 30 * s)), ACCENT)
				k.box(Vector3(MOUTH * s + 30 * s, 8, u).min(Vector3(outer * s - 30 * s, 10, u + 80)),
					Vector3(MOUTH * s + 30 * s, 8, u).max(Vector3(outer * s - 30 * s, 10, u + 80)), ACCENT)
		u += 120.0
		n += 1
	# The inner lip: a light strip round the mouth's edge.
	for s in [-1.0, 1.0]:
		k.box(Vector3(-MOUTH, 8, MOUTH * s).min(Vector3(MOUTH, 11, MOUTH * s + 14 * s)),
			Vector3(-MOUTH, 8, MOUTH * s).max(Vector3(MOUTH, 11, MOUTH * s + 14 * s)), GLOW)
		k.box(Vector3(MOUTH * s, 8, -MOUTH).min(Vector3(MOUTH * s + 14 * s, 11, MOUTH)),
			Vector3(MOUTH * s, 8, -MOUTH).max(Vector3(MOUTH * s + 14 * s, 11, MOUTH)), GLOW)
	# Light posts at the corners.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3((MOUTH + 75) * sx, 0, (MOUTH + 75) * sz)
			k.box(c + Vector3(-28, 0, -28), c + Vector3(28, 70, 28), HULL_TOP)
			k.box(c + Vector3(-22, 70, -22), c + Vector3(22, 90, 22), HOT)
	return k.commit(ModelKit.material())


static func _box(k: ModelKit, a: Vector3, b: Vector3, col: Color) -> void:
	k.box(a.min(b), a.max(b), col)
