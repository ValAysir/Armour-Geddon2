extends RefCounted
## Port (the modern look): the map's structures in higher detail, by shape
## number, each in the original's envelope (its collisions stay the
## original's) and in the colours of whoever holds it (building_kit.gd): ours
## navy with cyan lights, the computer's crimson with red ones, sandstone for
## what belongs to nobody. A damaged stage is the same building slumped and
## scorched. World viewer (_split_buildings) draws the full form near the
## camera and the plain one (`far`) beyond.

const Kit := preload("building_kit.gd")
const P := preload("enemy_parts.gd")

# shape -> [what to call, the shape's height (+$22), panel size, then for a
# damaged stage the reach and the slump, or "lean"]
const SHAPES := {
	69: ["rubble", 0, 400], 144: ["gun_pit", 1354, 300], 146: ["pad", 214, 120], 147: ["vent", 1278, 300],
	148: ["silo", 1280, 400], 149: ["garage", 944, 300], 150: ["sign", 400, 400], 151: ["radar", 1556, 300],
	152: ["fork", 4140, 500], 153: ["fork_broken", 4140, 500], 154: ["idol", 7000, 600], 155: ["idol_broken", 3836, 600],
	156: ["hq", 718, 300], 157: ["hq_dome", 1008, 300], 158: ["hq_flag", 1524, 300], 159: ["hq_dome_flag", 1524, 300],
	182: ["hq", 718, 300, 1500, 0.35], 183: ["hq_dome", 854, 300, 1500, 0.35],
	160: ["power", 8000, 600], 194: ["power", 8000, 600, 4000, 0.38],
	161: ["mast_square", 10540, 600], 184: ["mast_square", 7788, 600, "lean"],
	162: ["mast_oblong", 10540, 600], 185: ["mast_oblong", 9680, 600, "lean"],
	163: ["works_a", 9066, 500], 186: ["works_a", 6532, 500, 4000, 0.4],
	164: ["works_b", 7374, 500], 187: ["works_b", 6070, 500, 3500, 0.4],
	165: ["works_c", 7374, 500], 188: ["works_c", 5790, 500, 2200, 0.4],
	166: ["works_d", 5222, 500], 189: ["works_d", 5222, 500, 3000, 0.35],
	167: ["hut", 1038, 300], 196: ["hut", 910, 300, 1600, 0.35],
	168: ["barn", 1602, 400], 197: ["barn", 1568, 400, 2600, 0.35],
	169: ["hangar", 3232, 700], 198: ["hangar", 2882, 700, 7000, 0.35],
	170: ["sheds", 2000, 700], 199: ["sheds", 2000, 700, 7000, 0.35],
	171: ["tank_flat", 1052, 600], 192: ["tank_flat", 1052, 600, 4800, 0.45],
	172: ["tank_mid", 2050, 500], 191: ["tank_mid", 2050, 500, 3000, 0.45],
	173: ["tank_tall", 3050, 400], 190: ["tank_tall", 2282, 400, 1300, 0.45],
	174: ["launch_0", 5318, 300], 175: ["launch_1", 5318, 300], 176: ["launch_2", 5318, 300], 177: ["launch_3", 5318, 300],
	178: ["tower", 3932, 500], 200: ["tower", 4140, 500, "lean"],
	179: ["drums", 348, 400], 180: ["trap", 0, 400],
	181: ["mine", 4014, 300], 193: ["mine", 3160, 300, "lean"],
	201: ["emplacement", 564, 200],
}


static var _made := {}  # they do not depend on the palette: made once


static func has(id: int) -> bool:
	return SHAPES.has(id)


## Whose colours a structure of class `cls` wears. 0-15 are ours, 16-31 the
## computer's (a capture takes 16 off), 32-39 put its units up. The rest have
## no owner; the emplacements among them (44, 47, 52: they never wake) look
## like the live ones in the game, so here too.
static func side_of(cls: int) -> int:
	if cls >= 0 and cls <= 15:
		return Kit.OURS
	if cls <= 39 or cls in [44, 47, 52]:
		return Kit.THEIRS
	return Kit.NOBODY


static func mesh_for(id: int, side: int, far: bool) -> ArrayMesh:
	var key := (id * 4 + side) * 2 + int(far)
	if not _made.has(key):
		_made[key] = build(id, side, far)
	return _made[key]


static func build(id: int, side: int, far := false) -> ArrayMesh:
	var d: Array = SHAPES[id]
	var k := Kit.new(side)
	k.far = far
	k.drop = d[1] / 2.0
	if d.size() > 3:
		k.dam = true
		if d[3] is String:
			k.slump = 0.0
			k.lean = Vector2(0.2, -0.13)
			k.lean_from = 950.0 if d[0] != "mine" else 300.0
		else:
			k.reach = d[3]
			k.slump = d[4]
	match d[0]:
		"rubble": _rubble(k)
		"gun_pit": _gun_pit(k)
		"pad": _pad(k)
		"vent": _vent(k)
		"silo": _silo(k)
		"garage": _garage(k)
		"sign": _sign(k)
		"radar": _radar(k)
		"fork": _fork(k, false)
		"fork_broken": _fork(k, true)
		"idol": _idol(k, false)
		"idol_broken": _idol(k, true)
		"hq": _hq(k, false, false)
		"hq_dome": _hq(k, true, false)
		"hq_flag": _hq(k, false, true)
		"hq_dome_flag": _hq(k, true, true)
		"power": _power(k)
		"mast_square": _mast(k, 3536, 3663, Vector3(-263, 0, 1154))
		"mast_oblong": _mast(k, 2892, 1594, Vector3(-1155, 0, 110))
		"works_a": _works_a(k)
		"works_b": _works_b(k)
		"works_c": _works_c(k)
		"works_d": _works_d(k)
		"hut": _hut(k)
		"barn": _barn(k)
		"hangar": _hangar(k)
		"sheds": _sheds(k)
		"tank_flat": _tank(k, 5000, 1052)
		"tank_mid": _tank(k, 3130, 2050)
		"tank_tall": _tank(k, 1310, 3050)
		"launch_0": _launch(k, 0)
		"launch_1": _launch(k, 1)
		"launch_2": _launch(k, 2)
		"launch_3": _launch(k, 3)
		"tower": _tower(k)
		"drums": _drums(k)
		"trap": _trap(k)
		"mine": _mine(k)
		"emplacement": _emplacement(k)
	return k.done(d[2])


# --- Headquarters, power, masts --------------------------------------------------

## A complex's bunker: battered walls, a lit slit round them, a door to the
## south; a raised command deck (`dome`), and once captured a flag.
static func _hq(k: Kit, dome: bool, flag: bool) -> void:
	k.stack([Kit.sq(1500, 0), Kit.sq(1476, 70), Kit.sq(1440, 70), Kit.sq(1300, 420), Kit.sq(1312, 420), Kit.sq(1296, 460), Kit.sq(1284, 460),
		Kit.sq(1190, 650), Kit.sq(1215, 650), Kit.sq(1180, 718)],
		[k.trim, k.trim, k.wall, k.trim, k.glow, k.trim, k.wall, k.trim, k.trim], k.roof)
	k.box(Vector3(-400, 0, 1180), Vector3(400, 420, 1490), k.panel)
	k.box(Vector3(-270, 0, 1480), Vector3(270, 330, 1502), k.dark)
	k.box(Vector3(-300, 345, 1480), Vector3(300, 375, 1504), k.window)
	if dome:
		k.stack([Kit.sq(820, 718), Kit.sq(740, 800), Kit.sq(740, 860), Kit.sq(560, 960), Kit.sq(300, 1008)],
			[k.wall, k.window, k.wall, k.roof], k.trim)
	else:
		k.stack([Kit.disc(Vector3(-350, 700, -350), 430), Kit.disc(Vector3(-350, 770, -350), 400), Kit.disc(Vector3(-350, 800, -350), 300)],
			[k.trim, k.panel], k.trim)
	if not k.far:
		for n in 4:
			var b := Basis(Vector3.UP, TAU * n / 4.0)
			for x in [-1050.0, -550.0, 550.0, 1050.0]:
				k.bar(b * Vector3(x, 40, -1440), b * Vector3(x * 0.84, 690, -1190), 90, k.trim)
		k.box(Vector3(350, 716, -900), Vector3(900, 800, -500), k.panel)
		k.row(Vector3(360, 780, -498), Vector3(890, 780, -498), 6, Vector3(30, 14, 6), k.window)
		k.box(Vector3(-1000, 716, 500), Vector3(-700, 790, 900), k.trim)
	if flag:
		k.bar(Vector3(1100, 650, 1100), Vector3(1100, 1520, 1100), 26, k.panel)
		var a := Vector3(1100, 1500, 1100)
		var out := Vector3(-300, 0, -362)
		k.slab([a, a + out, a + out - Vector3(0, 290, 0), a - Vector3(0, 290, 0)], [14, 14, 14, 14], out.cross(Vector3.UP).normalized(),
			k.glow, k.glow, k.trim)
		k.slab([a - Vector3(0, 110, 0), a + out - Vector3(0, 110, 0), a + out - Vector3(0, 180, 0), a - Vector3(0, 180, 0)], [20, 20, 20, 20],
			out.cross(Vector3.UP).normalized(), k.accent, k.accent, k.accent)


## A power station: a long hall, three chimneys in a line behind it, the
## original's three light strips across the roof.
static func _power(k: Kit) -> void:
	k.block(-3024, -4912, 3024, 4206, 2308)
	for x in [-1280.0, 0.0, 1280.0]:
		k.chimney(x, 4553, 0, 8000, 340, 170)
	for z in [-3125.0, -1997.0, -869.0]:
		k.box(Vector3(-2150, 2290, z - 260), Vector3(2150, 2400, z + 260), k.trim)
		k.box(Vector3(-2000, 2395, z - 170), Vector3(2000, 2412, z + 170), k.window)
	if k.far:
		return
	for x in [-1800.0, 0.0, 1800.0]:  # turbine houses on the roof's south end
		k.stack([Kit.disc(Vector3(x, 2300, 1900), 640), Kit.disc(Vector3(x, 2520, 1900), 600), Kit.disc(Vector3(x, 2600, 1900), 380)],
			[k.wall, k.roof], k.trim)
		k.bar(Vector3(x, 2420, 2400), Vector3(x * 0.72, 2420, 4400), 170, k.panel)
	for s in [-1.0, 1.0]:
		k.row(Vector3(3030 * s, 1500, -4500), Vector3(3030 * s, 1500, 3900), 14, Vector3(14, 210, 90), k.window)
		for z in range(-4600, 4200, 1250):
			k.box(Vector3(3000 * s - 70, 0, z - 90), Vector3(3000 * s + 70, 2200, z + 90), k.trim)
	k.box(Vector3(-900, 0, -4960), Vector3(900, 1000, -4900), k.panel)
	k.box(Vector3(-760, 0, -4972), Vector3(760, 860, -4950), k.dark)
	k.row(Vector3(-2700, 1650, -4920), Vector3(2700, 1650, -4920), 10, Vector3(120, 160, 14), k.window)


## A transmitter: a low block, a tall lattice mast on it, dishes part way up.
static func _mast(k: Kit, hx: float, hz: float, at: Vector3) -> void:
	k.block(-hx, -hz, hx, hz, 928)
	k.lattice(at.x, at.z, 920, 9300, 300, 60, 8, 60, k.steel)
	k.bar(at + Vector3(0, 9200, 0), at + Vector3(0, 10540, 0), 34, k.panel)
	k.box(at + Vector3(-60, 10480, -60), at + Vector3(60, 10540, 60), k.glow)
	k.box(at + Vector3(-190, 5550, -190), at + Vector3(190, 5650, 190), k.trim)
	k.dish(at + Vector3(-330, 6080, 0), Vector3(-1, 0.05, -0.2), 520)
	k.dish(at + Vector3(150, 5080, 270), Vector3(0.3, 0.05, 1), 430)
	if k.far:
		return
	for y in [3300.0, 7600.0]:
		k.box(at + Vector3(-250, y, -250), at + Vector3(250, y + 60, 250), k.trim)
		for c in [Vector3(-250, y + 80, -250), Vector3(250, y + 80, 250), Vector3(-250, y + 80, 250), Vector3(250, y + 80, -250)]:
			k.box(at + c - Vector3.ONE * 36, at + c + Vector3.ONE * 36, k.glow)
	# The hall under it: a door, windows, plant on the roof.
	k.row(Vector3(-hx * 0.9, 560, -hz - 4), Vector3(hx * 0.9, 560, -hz - 4), 12, Vector3(110, 90, 12), k.window)
	k.row(Vector3(-hx * 0.9, 560, hz + 4), Vector3(hx * 0.9, 560, hz + 4), 12, Vector3(110, 90, 12), k.window)
	k.box(Vector3(hx * 0.3, 900, -hz * 0.6), Vector3(hx * 0.75, 1200, hz * 0.1), k.panel)
	k.row(Vector3(hx * 0.33, 1205, -hz * 0.25), Vector3(hx * 0.72, 1205, -hz * 0.25), 4, Vector3(110, 14, hz * 0.2), k.trim)
	k.dish(Vector3(-hx * 0.62, 1250, -hz * 0.45), Vector3(-0.5, 0.7, -0.6), hz * 0.2)


# --- Factories -------------------------------------------------------------------

## A pitched roof over x0..x1, z0..z1: walls to `eave`, the ridge along x or z.
static func _gable(k: Kit, x0: float, z0: float, x1: float, z1: float, eave: float, ridge: float, along_x: bool) -> void:
	var a := z0 if along_x else x0
	var b := z1 if along_x else x1
	var m := (a + b) / 2.0
	var prof := [[a, 0.0], [a, 150.0], [a, eave], [m, ridge], [b, eave], [b, 150.0], [b, 0.0]]
	k.run(prof, along_x, x0 if along_x else z0, x1 if along_x else z1, func(q: int) -> Color:
		return [k.trim, k.wall, k.roof, k.roof, k.wall, k.trim, k.trim][q], k.wall)
	if k.far:
		return
	# Ribs over the roof, a lit ridge.
	var l0 := x0 if along_x else z0
	var l1 := x1 if along_x else z1
	var n := maxi(3, int((l1 - l0) / 700.0))
	for i in n + 1:
		var l := lerpf(l0 + 40, l1 - 40, float(i) / n)
		for e in [[a, m], [m, b]]:
			var p := [Vector3(l, eave if e[0] == a else ridge, e[0]), Vector3(l, ridge if e[1] == m else eave, e[1])]
			if not along_x:
				p = p.map(func(v: Vector3) -> Vector3: return Vector3(v.z, v.y, v.x))
			k.bar(p[0] + Vector3(0, 15, 0), p[1] + Vector3(0, 15, 0), 60, k.trim)
	var r0 := Vector3(l0 + 100, ridge + 22, m)
	var r1 := Vector3(l1 - 100, ridge + 22, m)
	if not along_x:
		r0 = Vector3(m, ridge + 22, l0 + 100)
		r1 = Vector3(m, ridge + 22, l1 - 100)
	k.bar(r0, r1, 50, k.glow)


static func _pipe(k: Kit, pts: Array, w: float, col: Color) -> void:
	for i in pts.size() - 1:
		k.bar(pts[i], pts[i + 1], w, col)


static func _works_a(k: Kit) -> void:
	k.block(-4000, -2988, -635, -1, 1976)
	k.chimney(-3237, -2240, 1950, 9066, 260, 130)
	k.box(Vector3(-4000, 0, -2988), Vector3(4000, 30, 2988), k.wall2)
	k.gantry([-4000.0, 0.0, 4000.0], [-2988.0, 0.0, 2988.0], [1976.0, 3953.0], 150)
	k.vessel(1300, -1450, 820, 3500)
	k.vessel(3000, -1450, 640, 2700)
	k.vessel(-2300, 1500, 1050, 1900)
	if k.far:
		return
	k.vessel(1100, 1600, 560, 2500)
	k.vessel(2500, 1700, 560, 2500)
	_pipe(k, [Vector3(-700, 1300, -700), Vector3(500, 1300, -700), Vector3(500, 1300, 1600)], 130, k.panel)
	_pipe(k, [Vector3(-2300, 1750, 1500), Vector3(-700, 1750, 1500), Vector3(1100, 1750, 1600)], 110, k.panel)
	_pipe(k, [Vector3(1300, 3300, -1450), Vector3(3000, 2500, -1450)], 110, k.panel)
	_pipe(k, [Vector3(2500, 2300, 1700), Vector3(3000, 2300, -1450)], 110, k.panel)
	k.row(Vector3(-3900, 1250, -2996), Vector3(-740, 1250, -2996), 8, Vector3(110, 170, 14), k.window)
	k.row(Vector3(-4004, 1250, -2850), Vector3(-4004, 1250, -150), 7, Vector3(14, 170, 110), k.window)
	k.box(Vector3(-1900, 0, -30), Vector3(-900, 900, 14), k.dark)
	k.box(Vector3(-1950, 910, -30), Vector3(-850, 960, 22), k.window)
	k.box(Vector3(-2600, 1960, -2600), Vector3(-1200, 2300, -1500), k.panel)
	for x in [-4000.0, 0.0, 4000.0]:
		for z in [-2988.0, 2988.0]:
			k.box(Vector3(x - 60, 3950, z - 60), Vector3(x + 60, 4030, z + 60), k.glow)


static func _works_b(k: Kit) -> void:
	_gable(k, -767, -4768, 2220, -1403, 1976, 2822, true)
	k.chimney(691, -4005, 2200, 7374, 230, 120)
	k.box(Vector3(-2220, 0, -4768), Vector3(2220, 30, 4768), k.wall2)
	k.gantry([-2220.0, 2220.0], [-768.0, 2000.0, 4768.0], [1976.0, 3107.0], 140)
	k.vessel(-900, 600, 800, 2700)
	k.vessel(1000, 3300, 850, 2300)
	if k.far:
		return
	k.vessel(1100, 600, 560, 2000)
	k.vessel(-1000, 3300, 640, 2800)
	_pipe(k, [Vector3(700, 1500, -1500), Vector3(700, 1500, -300), Vector3(1100, 1500, 600), Vector3(1000, 1500, 3300)], 120, k.panel)
	_pipe(k, [Vector3(-900, 2400, 600), Vector3(-1000, 2400, 3300)], 120, k.panel)
	k.row(Vector3(2224, 1250, -4600), Vector3(2224, 1250, -1600), 7, Vector3(14, 170, 110), k.window)
	k.row(Vector3(-600, 1250, -4774), Vector3(2050, 1250, -4774), 6, Vector3(110, 170, 14), k.window)
	k.box(Vector3(-776, 0, -3500), Vector3(-760, 900, -2600), k.dark)
	k.box(Vector3(-780, 910, -3550), Vector3(-760, 960, -2550), k.window)
	k.box(Vector3(-2100, 0, -4600), Vector3(-1100, 600, -3600), k.panel)
	for z in [-768.0, 4768.0]:
		for x in [-2220.0, 2220.0]:
			k.box(Vector3(x - 55, 3105, z - 55), Vector3(x + 55, 3180, z + 55), k.glow)


static func _works_c(k: Kit) -> void:
	_gable(k, -2256, -1683, 2255, 1682, 1976, 2822, true)
	k.chimney(726, -920, 2300, 7374, 230, 120)
	k.box(Vector3(-2262, 0, -698), Vector3(-2240, 824, 698), k.dark)
	k.box(Vector3(-2268, 834, -760), Vector3(-2240, 884, 760), k.window)
	if k.far:
		return
	for s in [-1.0, 1.0]:
		k.row(Vector3(-2050, 1300, 1688 * s), Vector3(2050, 1300, 1688 * s), 10, Vector3(110, 190, 14), k.window)
	k.vessel(1500, 1180, 340, 2900)
	_pipe(k, [Vector3(1500, 2700, 1180), Vector3(1500, 2700, 0)], 100, k.panel)
	k.box(Vector3(2240, 0, -900), Vector3(2262, 1000, 300), k.panel)


static func _works_d(k: Kit) -> void:
	_gable(k, -3365, -2255, 0, 2256, 1976, 2822, false)
	_gable(k, 0, -2255, 3365, 2256, 1976, 2822, false)
	k.chimney(2602, 727, 2200, 5222, 210, 110)
	k.box(Vector3(984, 0, -2266), Vector3(2380, 824, -2240), k.dark)
	k.box(Vector3(930, 834, -2272), Vector3(2434, 884, -2240), k.window)
	if k.far:
		return
	for s in [-1.0, 1.0]:
		k.row(Vector3(3370 * s, 1300, -2100), Vector3(3370 * s, 1300, 2100), 10, Vector3(14, 190, 110), k.window)
	k.row(Vector3(-3100, 1300, -2262), Vector3(-300, 1300, -2262), 6, Vector3(130, 190, 14), k.window)
	k.row(Vector3(-3100, 1300, 2262), Vector3(3100, 1300, 2262), 14, Vector3(120, 190, 14), k.window)
	k.vessel(-2750, 1500, 330, 2900)


# --- Depots and stores -----------------------------------------------------------

static func _hut(k: Kit) -> void:
	var prof := [[-1310.0, 0.0], [-1122.0, 520.0], [-637.0, 898.0], [0.0, 1010.0], [650.0, 898.0], [1122.0, 520.0], [1310.0, 0.0]]
	var col := func(q: int) -> Color: return [k.wall, k.wall, k.roof, k.roof, k.wall, k.wall, k.trim][q]
	k.run(prof, false, -1960, 1960, col, k.wall2)
	for z in ([-1960.0, 1920.0] if k.far else [-1960.0, -1330.0, -680.0, -20.0, 640.0, 1290.0, 1920.0]):
		k.run(prof, false, z, z + 40, func(_q: int) -> Color: return k.trim, k.trim, 1.025)
	k.box(Vector3(-441, 0, 1985), Vector3(441, 303, 2004), k.dark)
	k.box(Vector3(-480, 310, 1985), Vector3(480, 345, 2006), k.window)
	if k.far:
		return
	k.row(Vector3(-600, 640, 2002), Vector3(600, 640, 2002), 4, Vector3(70, 60, 8), k.window)
	k.row(Vector3(-900, 420, -2002), Vector3(900, 420, -2002), 5, Vector3(80, 60, 8), k.window)
	k.bar(Vector3(0, 1022, -1850), Vector3(0, 1022, 1850), 30, k.glow)


static func _barn(k: Kit) -> void:
	var prof := [[-1617.0, 0.0], [-1617.0, 120.0], [-1617.0, 843.0], [-864.0, 1580.0], [864.0, 1580.0], [1617.0, 843.0], [1617.0, 120.0], [1617.0, 0.0]]
	var col := func(q: int) -> Color: return [k.trim, k.wall, k.wall, k.roof, k.wall, k.wall, k.trim, k.trim][q]
	k.run(prof, true, -2990, 2990, col, k.wall2)
	k.box(Vector3(-3004, 0, -1221), Vector3(-2980, 291, -60), k.dark)
	k.box(Vector3(-3008, 300, -1260), Vector3(-2980, 340, -20), k.window)
	k.box(Vector3(2980, 0, -700), Vector3(3004, 500, 700), k.dark)
	k.box(Vector3(2980, 510, -750), Vector3(3008, 550, 750), k.window)
	for x in ([-2990.0, 2930.0] if k.far else [-2990.0, -2000.0, -1000.0, -30.0, 960.0, 1950.0, 2930.0]):
		k.run(prof, true, x, x + 60, func(_q: int) -> Color: return k.trim, k.trim, 1.013)
	if k.far:
		return
	for s in [-1.0, 1.0]:
		k.row(Vector3(-2850, 560, 1622 * s), Vector3(2850, 560, 1622 * s), 12, Vector3(110, 80, 10), k.window)
	k.row(Vector3(-2500, 1600, 0), Vector3(2500, 1600, 0), 5, Vector3(260, 40, 300), k.panel)
	k.bar(Vector3(-2850, 1595, -820), Vector3(2850, 1595, -820), 34, k.glow)


static func _hangar(k: Kit) -> void:
	var prof := [[-6999.0, 0.0], [-6999.0, 260.0], [-6999.0, 2060.0], [-900.0, 3130.0], [900.0, 3130.0], [6999.0, 2060.0], [6999.0, 260.0], [6999.0, 0.0]]
	var col := func(q: int) -> Color: return [k.trim, k.wall, k.roof, k.trim, k.roof, k.wall, k.trim, k.trim][q]
	k.run(prof, false, -6960, 6960, col, k.wall)
	k.box(Vector3(-2300, 0, 6950), Vector3(2300, 1500, 6992), k.panel)
	k.box(Vector3(-715, 0, 6970), Vector3(715, 570, 7000), k.dark)
	k.box(Vector3(-2300, 1500, 6950), Vector3(2300, 1580, 7002), k.window)
	for z in ([-6960.0, 6860.0] if k.far else [-6960.0, -4650.0, -2350.0, -50.0, 2250.0, 4550.0, 6860.0]):
		k.run(prof, false, z, z + 100, func(_q: int) -> Color: return k.trim, k.trim, 1.008)
	k.box(Vector3(-700, 3100, -5600), Vector3(700, 3232, 5600), k.panel)
	k.box(Vector3(-520, 3225, -5400), Vector3(520, 3240, 5400), k.window)
	if k.far:
		return
	for s in [-1.0, 1.0]:
		k.row(Vector3(7004 * s, 1400, -6500), Vector3(7004 * s, 1400, 6500), 18, Vector3(12, 200, 200), k.window)
		k.row(Vector3(3900 * s, 2650, -5800), Vector3(3900 * s, 2650, 5800), 6, Vector3(420, 70, 420), k.panel)
		k.row(Vector3(3900 * s, 2725, -5800), Vector3(3900 * s, 2725, 5800), 6, Vector3(300, 10, 300), k.dark)
	k.row(Vector3(-6400, 1400, -7000), Vector3(6400, 1400, -7000), 16, Vector3(220, 200, 12), k.window)
	for x in [-1700.0, -1100.0, 1100.0, 1700.0]:
		k.box(Vector3(x - 40, 0, 6990), Vector3(x + 40, 1500, 7003), k.trim)


static func _sheds(k: Kit) -> void:
	var prof := [[-8659.0, 0.0], [-8659.0, 1275.0], [-4330.0, 1980.0], [0.0, 1275.0], [4330.0, 1980.0], [8659.0, 1275.0], [8659.0, 0.0]]
	var col := func(q: int) -> Color: return [k.wall, k.roof, k.wall2, k.roof, k.wall2, k.wall, k.trim][q]
	k.run(prof, true, -4310, 4310, col, k.wall)
	for x in ([-4310.0, 4230.0] if k.far else [-4310.0, -2200.0, -40.0, 2120.0, 4230.0]):
		k.run(prof, true, x, x + 80, func(_q: int) -> Color: return k.trim, k.trim, 1.008)
	for z in [-4330.0, 4268.0]:
		k.box(Vector3(-4336, 0, z - 440), Vector3(-4300, 560, z + 440), k.dark)
		k.box(Vector3(-4340, 570, z - 500), Vector3(-4300, 620, z + 500), k.window)
	if k.far:
		return
	for z in [-2160.0, 6500.0]:  # skylights in the shaded slopes
		k.slab([Vector3(-3900, 1645, z - 600), Vector3(3900, 1645, z - 600), Vector3(3900, 1450, z + 600), Vector3(-3900, 1450, z + 600)],
			[30, 30, 30, 30], Vector3(0, 0.987, 0.161), k.window, k.window, k.trim)
	for s in [-1.0, 1.0]:
		k.row(Vector3(4000 * -1, 800, 8664 * s), Vector3(4000, 800, 8664 * s), 12, Vector3(150, 140, 12), k.window)
	k.row(Vector3(4316, 800, -8200), Vector3(4316, 800, 8200), 22, Vector3(12, 140, 150), k.window)


## A storage tank (the original's an octagon): round, a lit band under its
## rim, a shallow roof with a hatch, steps up its side, pipes at its foot.
static func _tank(k: Kit, r: float, h: float) -> void:
	var n := 12 if k.far else 24
	var at := func(y: float, f: float) -> Array: return Kit.disc(Vector3(0, y, 0), r * f, n)
	k.stack([at.call(0, 1.0), at.call(h * 0.08, 1.0), at.call(h * 0.08, 0.98), at.call(h * 0.7, 0.98), at.call(h * 0.7, 0.99), at.call(h * 0.75, 0.99),
		at.call(h * 0.75, 0.98), at.call(h * 0.88, 0.98), at.call(h * 0.88, 1.0), at.call(h * 0.93, 1.0), at.call(h * 0.93, 0.95), at.call(h, 0.2)],
		[k.trim, k.trim, k.wall, k.trim, k.glow, k.trim, k.wall, k.trim, k.trim, k.trim, k.roof], k.trim)
	if k.far:
		return
	for i in 14:  # the steps
		var a := -0.5 + i * 0.075 * minf(1.0, 3000.0 / r) * 1.6
		var c := Vector3(cos(a) * r * 1.0, h * 0.9 * (i + 1) / 14.0, sin(a) * r * 1.0)
		k.box(c - Vector3(r * 0.035 + 30, 14, r * 0.035 + 30), c + Vector3(r * 0.035 + 30, 14, r * 0.035 + 30), k.panel)
	for a in [2.2, 2.6]:
		var p := Vector3(cos(a), 0, sin(a))
		k.bar(p * r * 0.95 + Vector3(0, h * 0.14, 0), p * r * 1.03 + Vector3(0, h * 0.14, 0), h * 0.1, k.panel)
		k.bar(p * r * 1.01, p * r * 1.01 + Vector3(0, h * 0.9, 0), h * 0.035 + 20, k.panel)
	for i in 8:
		var a := TAU * i / 8.0
		var p := Vector3(cos(a), 0, sin(a))
		k.bar(p * r * 0.92 + Vector3(0, h * 0.945, 0), p * r * 0.24 + Vector3(0, h * 1.0, 0), r * 0.02 + 14, k.trim)


## The enemy's fuel dump: three drums, two and one.
static func _drums(k: Kit) -> void:
	for c in [Vector3(-107, 0, 0), Vector3(107, 0, 0), Vector3(0, 174, 0)]:
		var at := func(y: float, r: float) -> Array: return Kit.disc(c + Vector3(0, y, 0), r, 8 if k.far else 12)
		k.stack([at.call(0, 76), at.call(12, 76), at.call(12, 72), at.call(76, 72), at.call(76, 76), at.call(96, 76), at.call(96, 72),
			at.call(160, 72), at.call(160, 76), at.call(173, 76)],
			[k.trim, k.trim, k.wall, k.trim, k.glow, k.trim, k.roof, k.trim, k.trim], k.panel)
		if not k.far:
			k.box(c + Vector3(20, 172, 20), c + Vector3(44, 180, 44), k.dark)


# --- Bases, mines, the launch site --------------------------------------------------

## A control tower: a wide block, a shaft on it, the cab glazed all round.
static func _tower(k: Kit) -> void:
	k.block(-3536, -3853, 3536, 3853, 928)
	k.box(Vector3(-555, 900, 400), Vector3(550, 1180, 3550), k.panel)
	var ob := func(rx: float, y: float, rz: float) -> Array: return Kit.sq(rx, y, rz, 0.3)
	k.stack([ob.call(760, 920, 700), ob.call(640, 1100, 560), ob.call(470, 2850, 400), ob.call(560, 3025, 470), ob.call(700, 3330, 660),
		ob.call(760, 3345, 760), ob.call(940, 3740, 950), ob.call(1000, 3750, 1005), ob.call(1000, 3850, 1005), ob.call(500, 3932, 500)],
		[k.trim, k.wall, k.trim, k.wall, k.trim, k.window, k.trim, k.trim, k.roof], k.trim)
	k.box(Vector3(-1205, 0, 3845), Vector3(-1355, 250, 3860), k.dark)
	if k.far:
		return
	# The glazing bars: on the outside only, so that the tower watch, from
	# inside the cab, looks out between nothing.
	var foot := ob.call(766, 3345, 766) as Array
	var head := ob.call(946, 3740, 956) as Array
	for a in 8:
		var b := (a + 1) % 8
		for f in ([0.0, 0.5] if a % 2 == 1 else [0.0]):
			var p: Vector3 = foot[a].lerp(foot[b], f)
			var q: Vector3 = head[a].lerp(head[b], f)
			var side: Vector3 = (foot[b] - foot[a]).normalized() * 18.0
			k.quad(p - side, p + side, q + side, q - side, k.trim, Vector3(0, 3500, 0))
	k.bar(Vector3(0, 3900, 0), Vector3(0, 4500, 0), 26, k.panel)
	k.box(Vector3(-30, 4480, -30), Vector3(30, 4540, 30), k.glow)
	k.dish(Vector3(330, 4080, 200), Vector3(0.6, 0.5, 0.6), 190)
	for s in [-1.0, 1.0]:
		k.box(Vector3(480 * s - 14, 1300, -120), Vector3(480 * s + 14 + 40 * s, 2700, 120), k.glow)
		k.row(Vector3(3540 * s, 560, -3600), Vector3(3540 * s, 560, 3600), 16, Vector3(12, 90, 110), k.window)
		k.box(Vector3(minf(1500 * s, 2900 * s), 920, -3100), Vector3(maxf(1500 * s, 2900 * s), 1160, -1500), k.panel)
		k.row(Vector3(1700 * s, 1168, -2300), Vector3(2700 * s, 1168, -2300), 3, Vector3(130, 12, 600), k.trim)
	k.row(Vector3(-3300, 560, -3858), Vector3(3300, 560, -3858), 15, Vector3(110, 90, 12), k.window)
	k.row(Vector3(-450, 1186, 700), Vector3(-450, 1186, 3400), 8, Vector3(30, 10, 120), k.glow)
	k.row(Vector3(450, 1186, 700), Vector3(450, 1186, 3400), 8, Vector3(30, 10, 120), k.glow)
	for c in [Vector3(3300, 940, 3600), Vector3(-3300, 940, 3600), Vector3(3300, 940, -3600), Vector3(-3300, 940, -3600)]:
		k.box(c - Vector3(60, 20, 60), c + Vector3(60, 70, 60), k.accent)


## A mine's headframe: raking legs, the winding wheel on top, its rope to the winch house.
static func _mine(k: Kit) -> void:
	k.lattice(-1015, 0, 0, 3300, 960, 250, 4, 90, k.steel, 1.1)
	k.box(Vector3(-1330, 3200, -340), Vector3(-700, 3290, 340), k.trim)
	var c := Vector3(-1015, 3412, 0)
	var n := 10 if k.far else 18
	var rim := func(r: float, z: float) -> Array: return P.ring(c, z, r, r, n)
	k.loft([rim.call(594, -70), rim.call(594, 70)], func(_i: int, _q: int, _m: Vector3) -> Color: return k.glow, false)
	for z in [-70.0, 70.0]:
		P.band(k, rim.call(594, z), rim.call(470, z), k.roof, Vector3(0, 0, signf(z)))
	for a in (4 if k.far else 8):
		var d := Vector3(cos(TAU * a / 8.0), sin(TAU * a / 8.0), 0)
		k.bar(c - d * 480, c + d * 480, 50, k.panel)
	k.box(c - Vector3(90, 90, 130), c + Vector3(90, 90, 130), k.trim)
	# The winch house (the original's pad), the shaft's collar under the frame.
	k.block(905, -560, 2005, 560, 620)
	k.stack([Kit.disc(Vector3(-1015, 0, 0), 560), Kit.disc(Vector3(-1015, 260, 0), 520), Kit.disc(Vector3(-1015, 300, 0), 400)],
		[k.wall, k.trim], k.window)
	for z in [-30.0, 30.0]:
		k.bar(c + Vector3(420, 420, z), Vector3(1300, 600, z), 22, k.trim)
	k.bar(Vector3(-1015, 300, 0), c, 26, k.trim)
	if k.far:
		return
	k.row(Vector3(1000, 380, -566), Vector3(1900, 380, -566), 4, Vector3(80, 80, 10), k.window)
	k.row(Vector3(1000, 380, 566), Vector3(1900, 380, 566), 4, Vector3(80, 80, 10), k.window)
	k.box(Vector3(1996, 0, -200), Vector3(2012, 380, 200), k.dark)
	k.bar(Vector3(-500, 700, 0), Vector3(900, 330, 0), 170, k.wall2)  # the ore belt
	k.bar(Vector3(-500, 770, 0), Vector3(900, 400, 0), 60, k.accent)
	for x in [-1330.0, -700.0]:
		for z in [-340.0, 340.0]:
			k.box(Vector3(x - 30, 3280, z - 30), Vector3(x + 30, 3350, z + 30), k.glow)


## The launch site: the pad and its tower, and the rocket on it as far as it
## has been built (0-3: none, the first stage, both, the whole of it).
static func _launch(k: Kit, stage: int) -> void:
	k.stack([Kit.sq(976, 0), Kit.sq(950, 90), Kit.sq(900, 100)], [k.trim, k.panel], k.wall2)
	k.lattice(0, 416, 90, 4600, 235, 200, 9, 46, k.steel, 0.85)
	k.stack([[Vector3(-220, 4590, 240), Vector3(220, 4590, 240), Vector3(220, 4590, 595), Vector3(-220, 4590, 595)],
		[Vector3(-20, 5300, 400), Vector3(20, 5300, 400), Vector3(20, 5300, 432), Vector3(-20, 5300, 432)]], [k.roof], k.glow)
	k.box(Vector3(-420, 95, -560), Vector3(420, 110, 200), k.dark)
	if not k.far:
		k.row(Vector3(-850, 105, -900), Vector3(850, 105, -900), 7, Vector3(40, 16, 40), k.glow)
		k.row(Vector3(-850, 105, 900), Vector3(850, 105, 900), 7, Vector3(40, 16, 40), k.glow)
		for y in [1200.0, 2400.0, 3400.0]:
			k.box(Vector3(-60, y, 60), Vector3(60, y + 60, 260), k.accent)
	if stage == 0:
		return
	var n := 8 if k.far else 14
	var at := func(y: float, r: float) -> Array: return Kit.disc(Vector3(0, y, -142), r, n)
	var white := Color(0.5, 0.52, 0.55)
	k.stack([at.call(112, 140), at.call(256, 200)], [k.dark], k.dark)
	var top: float = [0.0, 1847.0, 2727.0, 2727.0][stage]
	k.stack([at.call(256, 232), at.call(420, 232), at.call(420, 226), at.call(1500, 226), at.call(1500, 232), at.call(1600, 232), at.call(1600, 226),
		at.call(top, 222)], [k.trim, k.trim, white, k.glow, k.accent, k.trim, k.wall], k.dark)
	if stage == 3:
		k.stack([at.call(2727, 222), at.call(2800, 222), at.call(3200, 140), at.call(3500, 46), at.call(3599, 8)], [k.trim, white, k.wall, k.accent], k.glow)
	# The fins: one with the first stage, all four after.
	for i in (1 if stage == 1 else 4):
		var d := Vector3(0, 0, -1).rotated(Vector3.UP, TAU * i / 4.0)
		var o := Vector3(0, 0, -142)
		if i == 2:
			continue  # (the tower's side)
		k.slab([o + d * 215 + Vector3(0, 260, 0), o + d * 860 + Vector3(0, 150, 0), o + d * 860 + Vector3(0, 440, 0), o + d * 215 + Vector3(0, 1050, 0)],
			[50, 24, 24, 50], d.cross(Vector3.UP), k.wall, k.wall, k.trim)
	# The side boosters, from the second stage on.
	if stage >= 2:
		for s in [-1.0, 1.0]:
			var b := func(y: float, r: float) -> Array: return Kit.disc(Vector3(s * 420, y, 0), r, n)
			k.stack([b.call(130, 90), b.call(240, 120), b.call(1500, 120), b.call(1800, 20)], [k.dark, white, k.accent], k.trim)


# --- Defences and the enemy's launch points --------------------------------------------

## The closed cupola the live turret (enemy_turret.gd) comes up over; it is
## inside the turret then, whichever way that turns.
static func _cupola(k: Kit, foot: float) -> void:
	var n := 8 if k.far else 12
	var at := func(y: float, r: float) -> Array: return Kit.disc(Vector3(0, y, 0), r, n)
	k.stack([at.call(foot, 150), at.call(342, 118)], [k.panel], k.trim)
	k.stack([at.call(342, 128), at.call(384, 134), at.call(398, 132), at.call(462, 100), at.call(494, 40)],
		[k.wall, k.glow, k.wall, k.roof], k.trim)


static func _emplacement(k: Kit) -> void:
	var rings := []
	for t in [[0, 400], [31, 392], [171, 290], [200, 257], [221, 236]]:
		rings.append(Kit.sq(t[1], t[0], t[1], 0.2))
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		if i < 0 or i >= rings.size():
			return k.panel
		if i == 0 or i == 2:
			return k.trim
		return k.roof if i == 3 else (k.wall if q % 2 == 1 else k.trim))
	_cupola(k, 219)
	if k.far:
		return
	for n in 4:
		var b := Basis(Vector3.UP, TAU * n / 4.0)
		var up := b * Vector3(0, 0.59, -0.81)
		k.slab([b * Vector3(-90, 49, -379), b * Vector3(90, 49, -379), b * Vector3(70, 141, -312), b * Vector3(-70, 141, -312)],
			[10, 10, 10, 10], up, k.panel, k.panel, k.dark)
		k.slab([b * Vector3(-60, 149, -306), b * Vector3(60, 149, -306), b * Vector3(60, 159, -299), b * Vector3(-60, 159, -299)],
			[14, 14, 14, 14], up, k.glow, k.glow, k.glow)


## The flak guns' emplacement: a square plinth on a pad.
static func _pad(k: Kit) -> void:
	k.stack([Kit.sq(523, 0), Kit.sq(510, 14)], [k.trim], k.wall2)
	k.stack([Kit.sq(325, 12), Kit.sq(318, 50), Kit.sq(310, 50), Kit.sq(285, 170), Kit.sq(292, 170), Kit.sq(272, 213)],
		[k.trim, k.trim, k.wall, k.trim, k.roof], k.panel)
	_cupola(k, 211)
	if k.far:
		return
	for n in 4:
		var b := Basis(Vector3.UP, TAU * n / 4.0)
		k.slab([b * Vector3(-120, 90, -308), b * Vector3(120, 90, -308), b * Vector3(120, 110, -304), b * Vector3(-120, 110, -304)],
			[12, 12, 12, 12], b * Vector3(0, 0.2, -0.98), k.glow, k.glow, k.glow)
		k.slab([b * Vector3(-60, 16, -500), b * Vector3(60, 16, -500), b * Vector3(60, 16, -360), b * Vector3(-60, 16, -360)],
			[8, 8, 8, 8], Vector3.UP, k.accent, k.accent, k.accent)


## Where aircraft come up (classes 32 and 33): the original's square funnel,
## its walls leaning out, lit from below.
static func _silo(k: Kit) -> void:
	k.stack([Kit.sq(2011, 0, 2091), Kit.sq(1960, 50, 2040)], [k.trim], k.wall2)
	k.stack([Kit.sq(880, 48, 960), Kit.sq(900, 160, 980), Kit.sq(1500, 1090, 1580), Kit.sq(1600, 1100, 1690), Kit.sq(1590, 1280, 1680)],
		[k.trim, k.wall, k.trim, k.trim], k.trim)
	# The mouth: a rim, the walls going down inside, the glow at the bottom.
	var lip := Kit.sq(1590, 1282, 1680)
	var in_top := Kit.sq(1440, 1282, 1530)
	P.band(k, lip, in_top, k.roof, Vector3.UP)
	P.face(k, Kit.sq(1440, 1286, 1530), k.dark, Vector3.UP)
	k.stack([Kit.sq(1180, 1284, 1270), Kit.sq(1180, 1292, 1270)], [k.trim], k.glow)
	k.stack([Kit.sq(1000, 1290, 1080), Kit.sq(1000, 1298, 1080)], [k.trim], k.dark)
	for s in [-1.0, 1.0]:  # the doors' halves
		k.box(Vector3(minf(40 * s, 930 * s), 1296, -1000), Vector3(maxf(40 * s, 930 * s), 1310, 1000), k.panel)
	if k.far:
		return
	for n in 4:
		var b := Basis(Vector3.UP, TAU * n / 4.0)
		for x in [-700.0, 0.0, 700.0]:
			k.bar(b * Vector3(x * 0.8, 60, -1500), b * Vector3(x * 1.2, 1100, -1560), 110, k.trim)
		k.row(b * Vector3(-1500, 1190, -1640), b * Vector3(1500, 1190, -1640), 7, Vector3(60, 40, 60), k.glow)


## Where tanks come out (class 39): a roof on four raking legs over a floor.
static func _garage(k: Kit) -> void:
	k.stack([Kit.sq(1280, 0, 1546), Kit.sq(1240, 36, 1506)], [k.trim], k.wall2)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var foot := Vector3(sx * 1010, 30, sz * 1260)
			var head := Vector3(sx * 600, 870, sz * 700)
			k.loft([Kit.moved(Kit.sq(230, 0), foot), Kit.moved(Kit.sq(170, 0), head)],
				func(_i: int, q: int, _m: Vector3) -> Color: return k.wall if q % 2 == 1 else k.trim)
	k.stack([Kit.sq(700, 830, 850), Kit.sq(780, 860, 930), Kit.sq(780, 910, 930), Kit.sq(700, 944, 850)], [k.trim, k.glow, k.wall], k.roof)
	k.box(Vector3(-520, 30, -700), Vector3(520, 44, 700), k.panel)
	if k.far:
		return
	k.row(Vector3(-560, 46, -1300), Vector3(-560, 46, 1300), 8, Vector3(40, 10, 90), k.glow)
	k.row(Vector3(560, 46, -1300), Vector3(560, 46, 1300), 8, Vector3(40, 10, 90), k.glow)
	k.box(Vector3(-420, 940, -500), Vector3(420, 975, 500), k.trim)


## A radar (class 36): a leaning house with a wide curved aerial across it.
static func _radar(k: Kit) -> void:
	k.stack([Kit.sq(690, 0, 1097), Kit.sq(660, 70, 1050)], [k.trim], k.wall2)
	var h := [[0, -900, 250], [600, -900, 260], [980, -900, 280], [1550, -670, -280]]
	k.loft(h.map(func(t: Array) -> Array: return [Vector3(-340, t[0], t[1]), Vector3(350, t[0], t[1]), Vector3(350, t[0], t[2]), Vector3(-340, t[0], t[2])]),
		func(i: int, q: int, _m: Vector3) -> Color:
			return k.roof if i >= 3 or (i == 2 and q == 0) else k.wall)
	k.box(Vector3(-250, 700, -912), Vector3(250, 860, -896), k.window)
	# The aerial: three panels a side, curving forward to the tips.
	var cols := [[0.0, 389.0, 1556.0, 310.0, -270.0], [829.0, 395.0, 1552.0, 450.0, -140.0], [1420.0, 590.0, 1450.0, 540.0, 90.0], [2009.0, 790.0, 1349.0, 600.0, 310.0]]
	for s in [-1.0, 1.0]:
		for i in 3:
			var a: Array = cols[i]
			var b: Array = cols[i + 1]
			var q := P.mir([Vector3(a[0], a[1], a[3]), Vector3(b[0], b[1], b[3]), Vector3(b[0], b[2], b[4]), Vector3(a[0], a[2], a[4])], s)
			var n: Vector3 = (q[1] - q[0]).cross(q[2] - q[0]).normalized()
			k.slab(q, [40, 40, 40, 40], n, k.panel, k.panel, k.glow if i == 2 else k.trim)
			if not k.far:
				for f in [0.25, 0.5, 0.75]:
					k.bar(q[0].lerp(q[3], f) + Vector3(0, 0, 30), q[1].lerp(q[2], f) + Vector3(0, 0, 30), 36, k.trim)
	k.bar(Vector3(0, 1000, 100), Vector3(0, 1150, 900), 60, k.trim)
	k.box(Vector3(-80, 1090, 860), Vector3(80, 1230, 960), k.glow)


# --- Nobody's ----------------------------------------------------------------------

## The great fork: two arms bending up from one foot, lights at the tips.
static func _fork(k: Kit, broken: bool) -> void:
	for s in [-1.0, 1.0]:
		var at := func(x: float, y: float, hx: float, hz: float) -> Array: return Kit.moved(Kit.sq(hx, 0, hz, 0.25), Vector3(x * s, y, 0))
		var rings := [at.call(330, 0, 370, 250), at.call(1505, 1005, 252, 250), at.call(1505, 1100, 246, 244)]
		var cols := [k.wall2, k.trim, k.wall]
		if broken and s < 0:
			rings.append(at.call(1470, 1710, 200, 190))
			k.stack(rings, cols, k.dark)
			continue
		rings += [at.call(1505, 3700, 160, 145), at.call(1505, 3760, 168, 152), at.call(1505, 4014, 146, 124), at.call(1505, 4140, 90, 40)]
		cols += [k.trim, k.glow, k.roof]
		k.stack(rings, cols, k.roof)
	if broken:
		k.box(Vector3(-2300, 0, 500), Vector3(-900, 330, 830), k.wall)
	k.stack([Kit.sq(860, 0, 420), Kit.sq(760, 120, 340)], [k.trim], k.wall2)


## The taller one on its pedestal.
static func _idol(k: Kit, broken: bool) -> void:
	k.stack([Kit.sq(1500, 0, 800, 0.5), Kit.sq(1400, 200, 740, 0.5), Kit.sq(850, 1200, 440, 0.5), Kit.sq(900, 1303, 470, 0.5)],
		[k.trim, k.wall2, k.trim], k.roof)
	for s in [-1.0, 1.0]:
		var at := func(x: float, y: float, hx: float, hz: float) -> Array: return Kit.moved(Kit.sq(hx, 0, hz, 0.4), Vector3(x * s, y, 0))
		if broken:
			k.stack([at.call(300, 1250, 420, 360), at.call(1900, 2700 + 200 * s, 320, 310), at.call(2150, 3100 + 500 * s, 230, 200)], [k.wall, k.wall], k.dark)
			continue
		k.stack([at.call(300, 1250, 420, 360), at.call(2060, 2932, 325, 325), at.call(2070, 3050, 320, 318), at.call(2070, 6400, 205, 180),
			at.call(2070, 6460, 212, 188), at.call(2070, 6837, 190, 162), at.call(2070, 7000, 90, 60)],
			[k.wall, k.trim, k.wall, k.trim, k.glow, k.roof], k.roof)
	if broken:
		k.box(Vector3(2300, 0, 1500), Vector3(2750, 380, 3600), k.wall)
	k.box(Vector3(-160, 1290, -160), Vector3(160, 1420, 160), k.glow)


## An air shaft: a square tower open at the top, a walkway round its rim.
static func _vent(k: Kit) -> void:
	k.stack([Kit.sq(660, 0, 640), Kit.sq(610, 120, 590), Kit.sq(600, 1160, 580), Kit.sq(900, 1200, 870), Kit.sq(900, 1240, 870)],
		[k.trim, k.wall, k.trim, k.trim], k.panel)
	k.stack([Kit.sq(600, 1238, 580), Kit.sq(590, 1278, 570)], [k.trim], k.roof)
	k.stack([Kit.disc(Vector3(0, 1276, 0), 480), Kit.disc(Vector3(0, 1284, 0), 480)], [k.trim], k.dark)
	if k.far:
		return
	for a in 6:
		var d := Vector3(cos(TAU * a / 6.0), 0, sin(TAU * a / 6.0))
		k.bar(Vector3(0, 1290, 0), d * 460 + Vector3(0, 1290, 0), 70, k.panel)
	for s in [-1.0, 1.0]:
		k.box(Vector3(604 * s - 10, 300, -300), Vector3(604 * s + 10, 700, 300), k.dark)
		k.box(Vector3(-300, 300, 584 * s - 10), Vector3(300, 700, 584 * s + 10), k.dark)


## An old gun pit: a wedge of a casemate on a round apron, two long barrels up.
static func _gun_pit(k: Kit) -> void:
	k.stack([Kit.disc(Vector3.ZERO, 1920, 16), Kit.disc(Vector3(0, 40, 0), 1800, 16)], [k.trim], k.wall2)
	var rings := []
	for z in [-705.0, 814.0]:
		rings.append([Vector3(790, 30, z), Vector3(30, 1104, z), Vector3(-303, 1104, z), Vector3(-640, 30, z)])
	k.loft(rings, func(i: int, q: int, _m: Vector3) -> Color:
		return k.wall2 if i < 0 or i >= 2 else (k.roof if q == 1 else k.wall))
	for z in [-150.0, 427.0]:
		k.bar(Vector3(120, 650, z), Vector3(520, 865, z), 190, k.trim)
		k.bar(Vector3(300, 745, z), Vector3(1400, 1345, z), 80, k.panel)
		k.bar(Vector3(1260, 1268, z), Vector3(1405, 1348, z), 130, k.trim)
	k.box(Vector3(-660, 30, -150), Vector3(-560, 420, 260), k.dark)
	if not k.far:
		k.bar(Vector3(-440, 700, -500), Vector3(-440, 700, 600), 40, k.glow)


## A warning sign: a board on a post, a skull's worth of white on it.
static func _sign(k: Kit) -> void:
	k.stack([Kit.sq(110, 0), Kit.sq(90, 16)], [k.trim], k.panel)
	k.box(Vector3(-8, 10, -8), Vector3(8, 205, 8), k.panel)
	k.box(Vector3(-104, 200, -8), Vector3(90, 400, 8), Color(0.55, 0.4, 0.03))
	k.box(Vector3(-94, 210, -11), Vector3(80, 390, 11), k.dark)
	var white := Color(0.75, 0.73, 0.68)
	k.box(Vector3(-46, 296, -14), Vector3(32, 366, 14), white)
	k.box(Vector3(-28, 272, -14), Vector3(14, 298, 14), white)
	for x in [-32.0, 6.0]:
		k.box(Vector3(x, 312, -16), Vector3(x + 14, 334, 16), k.dark)
	k.bar(Vector3(-60, 228, 0), Vector3(46, 262, 0), 15, white)
	k.bar(Vector3(-60, 262, 0), Vector3(46, 228, 0), 15, white)
	for s in [-1.0, 1.0]:  # (the crossed bones stand out of both faces)
		k.box(Vector3(-62, 224, 13 * s - 2), Vector3(-46, 266, 13 * s + 2), white)
		k.box(Vector3(32, 224, 13 * s - 2), Vector3(48, 266, 13 * s + 2), white)


## The booby trap: a plate in the ground with something bright drawn on it.
static func _trap(k: Kit) -> void:
	k.stack([Kit.sq(999, 0), Kit.sq(985, 10)], [k.trim], k.dark)
	k.stack([Kit.moved(Kit.sq(410, 9, 480, 0.2), Vector3(60, 0, 54)), Kit.moved(Kit.sq(400, 16, 470, 0.2), Vector3(60, 0, 54))], [k.trim],
		Color(0.62, 0.6, 0.66))
	k.box(Vector3(-114, 14, 167), Vector3(235, 22, 320), k.dark)
	k.box(Vector3(-117, 14, -267), Vector3(204, 22, -30), k.dark)
	if not k.far:
		for c in [Vector3(850, 10, 850), Vector3(-850, 10, 850), Vector3(850, 10, -850), Vector3(-850, 10, -850)]:
			k.box(c - Vector3(40, 6, 40), c + Vector3(40, 12, 40), k.glow)


## What is left of anything destroyed (every structure's rubble): a scorched
## patch, broken slabs, bent girders and a few embers.
static func _rubble(k: Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var soot := Color(0.045, 0.04, 0.036)
	k.stack([Kit.disc(Vector3.ZERO, 1750, 11).map(func(p: Vector3) -> Vector3: return Vector3(p.x * 1.35, 0, p.z)),
		Kit.disc(Vector3(0, 14, 0), 1500, 11).map(func(p: Vector3) -> Vector3: return Vector3(p.x * 1.35, 14, p.z))], [soot], soot)
	for i in (10 if k.far else 34):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 1350.0
		var c := Vector3(cos(a) * r * 1.3, 0, sin(a) * r)
		var s := Vector3(rng.randf_range(60, 330), rng.randf_range(30, 170), rng.randf_range(60, 260)) * lerpf(1.2, 0.6, r / 1350.0)
		var b := Basis(Vector3(rng.randf() - 0.5, 1, rng.randf() - 0.5).normalized(), rng.randf() * TAU).scaled_local(s)
		var ring := func(y: float) -> Array: return [b * Vector3(-1, y, -1), b * Vector3(1, y, -1), b * Vector3(1, y, 1), b * Vector3(-1, y, 1)].map(
			func(p: Vector3) -> Vector3: return Vector3(p.x, maxf(p.y, 0.0), p.z) + c)
		k.stack([ring.call(-0.5), ring.call(1.0)], [[k.wall, k.wall2, k.panel][i % 3].lerp(soot, 0.55)], k.wall2.lerp(soot, 0.4))
	for i in (0 if k.far else 9):
		var a := rng.randf() * TAU
		var c := Vector3(cos(a) * 900, 20, sin(a) * 700)
		k.bar(c, c + Vector3(rng.randf_range(-500, 500), rng.randf_range(120, 420), rng.randf_range(-500, 500)), 34, k.trim)
		k.box(c + Vector3(120, -4, 60), c + Vector3(190, 22, 130), k.hot)
