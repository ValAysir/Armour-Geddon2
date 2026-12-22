extends RefCounted
## Port (the modern look): the weapons, stores and pods in higher detail, by
## name (ModernModels.WEAPONS). Each keeps its original's size, origin and
## facing (nose toward -z). Pale casings with orange bands, for both sides'
## alike, since both fire the same shapes; the bolts are cyan for ours and red
## for theirs (World viewer picks them by who fired). A second surface holds
## the glows (shaders/halo.gdshader): flames, the bolts' beams, lamps.

const P := preload("enemy_parts.gd")
const CASE := Color(0.5, 0.52, 0.55)
const PALE := Color(0.72, 0.74, 0.77)
const STEEL := Color(0.24, 0.25, 0.29)
const HULL := Color(0.17, 0.18, 0.21)
const DARK := Color(0.05, 0.055, 0.065)
const BAND := Color(0.9, 0.42, 0.08)
const BRASS := Color(0.62, 0.42, 0.14)
const SAND := Color(0.5, 0.4, 0.24)
const CYAN := Color(0.22, 0.8, 1.0, ModelKit.ALPHA_LIGHT)
const RED := Color(1.0, 0.1, 0.05, ModelKit.ALPHA_LIGHT)
const FLAME := Color(1.0, 0.62, 0.22, ModelKit.ALPHA_LIGHT)
const HALO := "res://shaders/halo.gdshader"


## A round body along z: [[z, radius], ...], `colours` one a stretch.
static func _body(k: ModelKit, stations: Array, colours: Array, c := Vector3.ZERO, sy := 1.0, n := 10) -> void:
	var rings := []
	for s in stations:
		rings.append(P.ring(c, s[0], s[1], s[1] * sy, n))
	k.loft(rings, func(i: int, _q: int, _m: Vector3) -> Color:
		return colours[0] if i < 0 else (DARK if i >= rings.size() else colours[mini(i, colours.size() - 1)]))


## `n` fins round the body: root from z0 to z1 at radius r, out to `reach`,
## the tip swept back by `sweep`; the first at angle a0.
static func _fins(k: ModelKit, n: int, a0: float, r: float, reach: float, z0: float, z1: float, sweep: float, thick: float, col: Color) -> void:
	for i in n:
		var a := a0 + TAU * i / n
		var out := Vector3(cos(a), sin(a), 0)
		var up := Vector3(-sin(a), cos(a), 0)
		k.slab([out * r * 0.8 + Vector3(0, 0, z0), out * reach + Vector3(0, 0, z0 + sweep), out * reach + Vector3(0, 0, z1),
			out * r * 0.8 + Vector3(0, 0, z1)], [thick, thick * 0.5, thick * 0.5, thick], up, col, col, col)


## Glows: [centre, radius, half length along z, colour], in a surface of their own.
static func _glows(mesh: ArrayMesh, list: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in list:
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_color(g[3])
			st.set_uv(q)
			st.set_uv2(Vector2(g[1], g[2]))
			st.add_vertex(g[0])
	st.commit(mesh)
	var m := ShaderMaterial.new()
	m.shader = load(HALO)
	m.render_priority = 126
	m.set_meta("modern", true)
	mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	mesh.custom_aabb = mesh.get_aabb().grow(600.0)
	return mesh


## A motor's flame from z back to `end`: a pale core inside an orange one, its glow.
static func _flame(k: ModelKit, z: float, end: float, r: float, c := Vector3.ZERO) -> Array:
	P.tube(k, [P.ring(c, z, r * 0.8, r * 0.8, 6), P.ring(c, z + (end - z) * 0.2, r, r, 6), P.ring(c, end, 0.5, 0.5, 6)], FLAME, FLAME)
	return [[c + Vector3(0, 0, z + (end - z) * 0.3), r * 5.0, (end - z) * 0.35, Color(1.0, 0.5, 0.16, 0.9)],
		[c + Vector3(0, 0, z), r * 2.2, 0.0, Color(1.0, 0.86, 0.6, 1.0)]]


static func build(what: String) -> ArrayMesh:
	var k := ModelKit.new()
	var glows := []
	match what:
		"bolt_ours", "bolt_theirs":
			var ours := what == "bolt_ours"
			var core := Color(0.75, 0.95, 1.0, 0.0) if ours else Color(1.0, 0.62, 0.5, 0.0)
			P.tube(k, [P.ring(Vector3.ZERO, -420, 1, 1, 6), P.ring(Vector3.ZERO, -330, 9, 9, 6), P.ring(Vector3.ZERO, 260, 9, 9, 6),
				P.ring(Vector3.ZERO, 420, 1, 1, 6)], core, core)
			glows = [[Vector3.ZERO, 62.0, 380.0, Color(0.1, 0.62, 1.0, 1.0) if ours else Color(1.0, 0.1, 0.04, 1.0)],
				[Vector3(0, 0, -300), 90.0, 0.0, Color(0.2, 0.6, 1.0, 0.7) if ours else Color(1.0, 0.2, 0.08, 0.7)]]
		"shell":
			_body(k, [[-53, 1.5], [-38, 6], [-20, 9.6], [0, 11], [34, 11], [36, 11.6], [42, 11.6], [44, 10], [52, 10]],
				[STEEL, STEEL, PALE, BRASS, BAND, BAND, BRASS, DARK])
			k.box(Vector3(-4, -4, 52), Vector3(4, 4, 55), FLAME)
			glows = [[Vector3(0, 0, 60), 34.0, 60.0, Color(1.0, 0.62, 0.2, 0.75)]]  # tracer
		"rocket":  # the mini missiles' too
			_body(k, [[-150, 0.8], [-128, 5], [-104, 8.5], [-98, 9], [-90, 9], [-30, 9], [-22, 9], [2, 9], [6, 7]],
				[STEEL, STEEL, PALE, BAND, PALE, PALE, BAND, STEEL])
			_fins(k, 4, PI / 4, 9, 17, -30, 4, 18, 2.2, HULL)
			_fins(k, 4, PI / 4, 8, 13, -96, -80, 8, 1.6, HULL)
			glows = _flame(k, 6, 150, 7)
		"mini_rocket":
			_body(k, [[-75, 0.8], [-58, 7], [-46, 10], [-40, 10], [16, 10], [22, 10], [36, 8]], [BAND, STEEL, BAND, PALE, STEEL, DARK])
			_fins(k, 3, PI / 2, 10, 27, -2, 38, 22, 2.6, HULL)
			glows = _flame(k, 36, 75, 7)
		"missile":
			_body(k, [[-137, 1], [-126, 8], [-112, 13], [-104, 14.5], [-60, 15], [-52, 15], [40, 15], [52, 15], [84, 15], [100, 12]],
				[DARK, DARK, STEEL, PALE, BAND, PALE, BAND, STEEL, HULL])
			for s in [-1.0, 1.0]:  # the original's wide flat wings, a fin above and below, small foreplanes
				k.slab(P.mir([Vector3(12, 0, 0), Vector3(74, 0, 62), Vector3(74, 0, 84), Vector3(12, 0, 88)], s), [4, 1.6, 1.6, 4],
					Vector3.UP, HULL, STEEL, BAND)
				k.slab(P.mir([Vector3(11, 0, -86), Vector3(34, 0, -66), Vector3(34, 0, -58), Vector3(11, 0, -58)], s), [3, 1.4, 1.4, 3],
					Vector3.UP, HULL, STEEL, STEEL)
				k.slab([Vector3(0, 12 * s, 40), Vector3(0, 23 * s, 66), Vector3(0, 23 * s, 88), Vector3(0, 12 * s, 90)], [4, 2, 2, 4],
					Vector3.RIGHT, HULL, HULL, STEEL)
			glows = _flame(k, 100, 215, 11)
		"bomb":
			_body(k, [[-75, 2], [-66, 9], [-48, 15], [-28, 17.5], [-20, 17.5], [-12, 17.5], [14, 16], [44, 9], [66, 6]],
				[DARK, HULL, HULL, STEEL, BAND, STEEL, STEEL, HULL], Vector3.ZERO, 0.92)
			_fins(k, 4, PI / 4, 6, 20, 34, 72, 14, 2.4, HULL)
			for q in 4:  # the box tail
				var a := PI / 4 + TAU * q / 4
				var b := a + TAU / 4
				P.bar(k, Vector3(cos(a) * 20, sin(a) * 15.5, 64), Vector3(cos(b) * 20, sin(b) * 15.5, 64), 2.0, 16.0, STEEL)
		"slow_bomb":  # its four petals open to hold it back
			_body(k, [[-78, 2], [-68, 11], [-48, 19], [-26, 22], [-16, 22], [-6, 22], [20, 20], [52, 10], [70, 8]],
				[DARK, HULL, HULL, SAND, BAND, SAND, SAND, HULL])
			for q in 4:
				var a := TAU * q / 4 + PI / 2
				var out := Vector3(cos(a), sin(a), 0)
				var side := Vector3(-sin(a), cos(a), 0)
				var far := 56.0 if absf(out.y) > 0.5 else 44.0
				k.slab([out * 9 - side * 7 + Vector3(0, 0, 44), out * far - side * 15 + Vector3(0, 0, 70), out * far + side * 15 + Vector3(0, 0, 70),
					out * 9 + side * 7 + Vector3(0, 0, 44)], [3, 2, 2, 3], (out * -0.45 + Vector3(0, 0, 1)).normalized(), BAND, SAND, STEEL)
		"fuel_tank":
			_body(k, [[-250, 2], [-225, 12], [-180, 19], [-110, 20], [-100, 20], [-6, 20], [6, 20], [100, 20], [110, 20], [180, 17], [240, 5], [250, 2]],
				[HULL, HULL, PALE, STEEL, PALE, BAND, PALE, STEEL, PALE, PALE, HULL])
			_fins(k, 3, -PI / 2 + PI / 3, 9, 40, 170, 230, 34, 3.0, HULL)
			k.box(Vector3(-4, 14, -60), Vector3(4, 21, 60), DARK)
		"decoy":
			_body(k, [[-26, 5], [-22, 9], [22, 9], [26, 5]], [STEEL, PALE, FLAME])
			glows = [[Vector3.ZERO, 120.0, 0.0, Color(1.0, 0.72, 0.36, 1.0)], [Vector3.ZERO, 42.0, 0.0, Color(1.0, 0.97, 0.86, 1.0)]]
		"teleport", "teleport_lit":
			_teleport(k, what == "teleport_lit", glows)
		"fuel_pod":
			_body(k, [[-112, 48], [-104, 62], [-70, 66], [-60, 66], [-6, 66], [6, 66], [60, 66], [70, 66], [104, 62], [112, 48]],
				[STEEL, PALE, STEEL, PALE, BAND, PALE, STEEL, PALE, STEEL], Vector3(0, 6, 0), 1.0, 12)
			for z in [-84.0, 84.0]:  # the cradle
				k.box(Vector3(-96, -98, z - 12), Vector3(96, -84, z + 12), HULL)
				for s in [-1.0, 1.0]:
					P.bar(k, Vector3(88 * s, -88, z), Vector3(56 * s, -16, z), 14, 14, HULL)
			for s in [-1.0, 1.0]:
				P.box(k, s, Vector3(84, -98, -139), Vector3(104, -84, 139), DARK)
				P.box(k, s, Vector3(60, -30, -20), Vector3(76, 30, 20), STEEL)
				P.box(k, s, Vector3(76, -14, -10), Vector3(80, 14, 10), CYAN)
			k.box(Vector3(-14, 66, -30), Vector3(14, 90, 30), STEEL)
			k.box(Vector3(-9, 90, -9), Vector3(9, 98, 9), BAND)
			glows = [[Vector3(82, 0, 0), 46.0, 0.0, Color(0.1, 0.55, 0.8, 0.55)], [Vector3(-82, 0, 0), 46.0, 0.0, Color(0.1, 0.55, 0.8, 0.55)]]
		"laser":  # the gun, in the stores
			k.box(Vector3(-800, -300, 1500), Vector3(800, 240, 3700), HULL)
			k.slab([Vector3(-1000, -60, 1700), Vector3(1000, -60, 1700), Vector3(1000, -60, 3500), Vector3(-1000, -60, 3500)], [420, 420, 420, 420],
				Vector3.UP, STEEL, DARK, STEEL)
			k.box(Vector3(-500, 240, 1900), Vector3(500, 400, 3300), PALE)
			for z in [2100.0, 2500.0, 2900.0]:
				k.box(Vector3(-520, 396, z), Vector3(520, 420, z + 160), CYAN)
			_body(k, [[-4074, 130], [-3950, 210], [-3500, 210], [-3480, 150], [-900, 170], [-880, 300], [600, 330], [620, 460], [1500, 520]],
				[DARK, STEEL, DARK, PALE, DARK, STEEL, BAND, HULL])
			for z in [-3000.0, -2300.0, -1600.0]:
				P.tube(k, [P.ring(Vector3.ZERO, z, 230, 230), P.ring(Vector3.ZERO, z + 200, 230, 230)], STEEL, DARK)
				P.tube(k, [P.ring(Vector3.ZERO, z + 200, 190, 190), P.ring(Vector3.ZERO, z + 280, 190, 190)], CYAN, CYAN)
			P.face(k, P.ring(Vector3.ZERO, -4080, 100, 100), CYAN, Vector3.FORWARD)
		"night_sight":
			k.slab([Vector3(-620, 0, -1500), Vector3(620, 0, -1500), Vector3(1000, 0, 200), Vector3(760, 0, 1600), Vector3(-760, 0, 1600),
				Vector3(-1000, 0, 200)], [500, 500, 720, 520, 520, 720], Vector3.UP, STEEL, DARK, HULL)
			for s in [-1.0, 1.0]:
				P.tube(k, [P.ring(Vector3(330 * s, 0, 0), -1600, 300, 300), P.ring(Vector3(330 * s, 0, 0), -1300, 330, 330)], DARK, DARK)
				P.face(k, P.ring(Vector3(330 * s, 0, 0), -1604, 230, 230), Color(0.1, 0.9, 0.3, 0.0), Vector3.FORWARD)
			k.box(Vector3(-300, 300, -200), Vector3(300, 400, 900), PALE)
			k.box(Vector3(-240, 396, 0), Vector3(240, 410, 120), CYAN)
		"cloaker":
			P.tube(k, [P.disc(Vector3(0, -268, 0), 233), P.disc(Vector3(0, -200, 0), 233), P.disc(Vector3(0, -130, 0), 130)], HULL, DARK)
			P.tube(k, [P.disc(Vector3(0, 130, 0), 130), P.disc(Vector3(0, 200, 0), 233), P.disc(Vector3(0, 268, 0), 233)], HULL, STEEL)
			P.tube(k, [P.disc(Vector3(0, -130, 0), 40), P.disc(Vector3(0, 0, 0), 78), P.disc(Vector3(0, 130, 0), 40)], CYAN, CYAN)
			for q in 4:
				var a := TAU * (q + 0.5) / 4
				P.bar(k, Vector3(cos(a) * 200, -200, sin(a) * 200), Vector3(cos(a) * 200, 200, sin(a) * 200), 30, 30, BAND)
			glows = [[Vector3.ZERO, 210.0, 0.0, Color(0.1, 0.6, 0.9, 0.7)]]
		"recycle_pod":
			P.tube(k, [P.disc(Vector3(0, -60, 0), 470), P.disc(Vector3(0, 60, 0), 500), P.disc(Vector3(0, 170, 0), 300), P.disc(Vector3(0, 231, 0), 170)],
				STEEL, DARK)
			P.tube(k, [P.disc(Vector3(0, -20, 0), 492), P.disc(Vector3(0, 10, 0), 500)], CYAN, CYAN)
			P.tube(k, [P.disc(Vector3(0, 231, 0), 110), P.disc(Vector3(0, 240, 0), 90)], BAND, BAND)
			for q in 4:
				var a := TAU * (q + 0.5) / 4
				var o := Vector3(cos(a), 0, sin(a))
				P.bar(k, o * 440, o * 690 + Vector3(0, -60, 0), 60, 50, HULL)
				P.bar(k, o * 690 + Vector3(0, -40, 0), o * 760 + Vector3(0, -231, 0), 50, 44, BAND)
		"materials":  # girders and crates on a pallet
			k.box(Vector3(-900, -200, -1080), Vector3(900, -120, 1100), DARK)
			for x in [-640.0, -300.0, 40.0]:
				for y in [-120.0, 110.0]:
					k.box(Vector3(x - 110, y, -1060), Vector3(x + 110, y + 40, 1240), STEEL)
					k.box(Vector3(x - 24, y + 40, -1060), Vector3(x + 24, y + 170, 1240), HULL)
					k.box(Vector3(x - 110, y + 170, -1060), Vector3(x + 110, y + 210, 1240), STEEL)
			k.box(Vector3(330, -120, -900), Vector3(900, 330, -200), SAND)
			k.box(Vector3(360, 330, -860), Vector3(860, 547, -300), PALE)
			k.box(Vector3(330, -120, 0), Vector3(900, 260, 800), PALE)
			for z in [-760.0, -380.0, 160.0, 600.0]:
				k.box(Vector3(322, -120, z), Vector3(908, 340 if z < 0 else 268, z + 60), BAND)
	var mesh := k.commit(ModelKit.material())
	return mesh if glows.is_empty() else _glows(mesh, glows)


## The teleport pod: two broad pads, one over the other, the field between
## them; working (the seconds before and after a jump), it blazes.
static func _teleport(k: ModelKit, lit: bool, glows: Array) -> void:
	for s in [-1.0, 1.0]:
		var pad := func(y: float, w: float) -> Array:
			var d := w * 0.853
			var c := w * 0.3
			return [Vector3(-w, y * s, -d + c), Vector3(-w + c, y * s, -d), Vector3(w - c, y * s, -d), Vector3(w, y * s, -d + c),
				Vector3(w, y * s, d - c), Vector3(w - c, y * s, d), Vector3(-w + c, y * s, d), Vector3(-w, y * s, d - c)]
		k.loft([pad.call(649, 470), pad.call(600, 509), pad.call(520, 509), pad.call(250, 250), pad.call(215, 230)],
			func(i: int, _q: int, _m: Vector3) -> Color: return [PALE, STEEL, HULL, DARK][i] if i >= 0 and i < 4 else (STEEL if i < 0 else DARK))
		k.loft([pad.call(560, 512), pad.call(545, 512)], func(_i: int, _q: int, _m: Vector3) -> Color: return CYAN)
		P.tube(k, [P.disc(Vector3(0, 214 * s, 0), 150), P.disc(Vector3(0, 150 * s, 0), 60)], STEEL, CYAN)
		for q in 4:
			var a := TAU * (q + 0.5) / 4
			P.bar(k, Vector3(cos(a) * 330, 470 * s, sin(a) * 280), Vector3(cos(a) * 210, 250 * s, sin(a) * 180), 40, 26, BAND)
	var r := 60.0 if lit else 26.0
	P.tube(k, [P.disc(Vector3(0, -150, 0), 14), P.disc(Vector3.ZERO, r), P.disc(Vector3(0, 150, 0), 14)], CYAN, CYAN)
	glows.append([Vector3.ZERO, 700.0 if lit else 190.0, 0.0, Color(0.12, 0.62, 1.0, 1.0 if lit else 0.6)])
	if lit:
		glows.append([Vector3.ZERO, 260.0, 0.0, Color(0.8, 0.95, 1.0, 1.0)])
