class_name RadarScope
extends RefCounted
## Port: the external view's radar (external_hud.gd): round, our heading up.
## Each kind of thing has its own shape, size and colour. World viewer
## (_radar_contacts) says what is there; the cockpit's own radar stays the game's.

enum Kind { BUILDING, STORAGE, DRUM, PAD, FACTORY, MINE, POWER, COM, BASE, OTHER,
	TURRET, GUN, LAUNCHER, ECM,
	FUEL_POD, TELEPORT, WAYPOINT,
	OUR_GROUND, OUR_AIR, PARTNER,
	LIVE_TURRET, TANK, HOVER, AIRCRAFT,
	OUR_SHOT, SHOT, OUR_MISSILE, MISSILE, CRUISE }

const ENEMY := Color(1, 0.3, 0.25)  # what moves and shoots
const DEFENCE := Color(1, 0.86, 0.2)  # what stands and shoots
const SITE := Color(1, 0.58, 0.2)  # their buildings
const OURS := Color(0.33, 1, 0.4)
const NOBODY := Color(0.7, 0.7, 0.7)
const INCOMING := Color(1, 0.4, 0.95)
const OUTGOING := Color(0.65, 0.92, 1)
const BLUE := Color(0.31, 0.82, 1)
const VIOLET := Color(0.8, 0.5, 1)
const WHITE := Color(1, 1, 1)

## How the distance goes out from the middle: as its power of this, so that what
## is near, where the fighting is, has room. The rings are the quarters of the reach.
const CLOSE := 0.65

## The structures' kinds by class (see Names for what they are).
const BY_CLASS := {0: Kind.BASE, 13: Kind.BASE, 29: Kind.BASE, 1: Kind.BUILDING, 17: Kind.BUILDING, 2: Kind.STORAGE, 18: Kind.STORAGE,
	3: Kind.PAD, 19: Kind.PAD, 4: Kind.FACTORY, 20: Kind.FACTORY, 5: Kind.MINE, 21: Kind.MINE, 10: Kind.DRUM, 26: Kind.DRUM,
	11: Kind.COM, 27: Kind.COM, 12: Kind.POWER, 28: Kind.POWER, 54: Kind.POWER,
	14: Kind.TURRET, 15: Kind.TURRET, 30: Kind.TURRET, 31: Kind.TURRET, 44: Kind.TURRET, 47: Kind.TURRET, 51: Kind.TURRET, 52: Kind.TURRET,
	49: Kind.GUN, 50: Kind.GUN, 32: Kind.LAUNCHER, 33: Kind.LAUNCHER, 34: Kind.LAUNCHER, 35: Kind.LAUNCHER, 37: Kind.LAUNCHER,
	38: Kind.LAUNCHER, 39: Kind.LAUNCHER, 41: Kind.LAUNCHER, 42: Kind.LAUNCHER, 43: Kind.LAUNCHER, 48: Kind.LAUNCHER, 36: Kind.ECM}


static func colour_of(kind: int, cls: int) -> Color:
	if cls >= 0 and cls <= 15:
		return OURS
	if kind in [Kind.TURRET, Kind.GUN, Kind.LAUNCHER, Kind.ECM]:
		return DEFENCE
	return SITE if cls <= 39 or kind == Kind.POWER else NOBODY


## `d`: reach (game units at the rim), contacts [[kind, place (right, ahead) in
## game units, heading (radians clockwise from ours, or null), colour, the
## target], ...], north (radians), fov (the view's edges, radians), count,
## blank (the scanner is out).
static func draw(ci: CanvasItem, at: Vector2, r: float, d: Dictionary, frame: Color) -> void:
	ci.draw_circle(at, r, Color(0.02, 0.05, 0.03, 0.66), true, -1.0, true)
	var faint := Color(frame, 0.28)
	if d.get("blank", false):
		ci.draw_arc(at, r, 0, TAU, 72, Color(frame, 0.8), 0.75, true)
		HudKit.text(ci, at - Vector2(0, 4), "NO SIGNAL", Color(frame, 0.7), HudKit.SMALL, 0.5)
		return
	var fov: Array = d["fov"]
	var wedge := PackedVector2Array([at])
	for i in 13:
		wedge.append(at + _dir(lerpf(fov[0], fov[1], i / 12.0)) * r)
	ci.draw_colored_polygon(wedge, Color(1, 1, 1, 0.07))
	for k in [0.25, 0.5, 0.75]:
		ci.draw_arc(at, r * pow(k, CLOSE), 0, TAU, 56, faint, 0.4, true)
	for k in 4:
		var v := _dir(k * TAU / 4.0)
		ci.draw_line(at + v * r * pow(0.25, CLOSE), at + v * r, Color(frame, 0.16), 0.4, true)
	ci.draw_arc(at, r, 0, TAU, 72, Color(frame, 0.8), 0.75, true)
	var rim := []
	var list: Array = d["contacts"].duplicate()
	list.sort_custom(func(a, b): return a[0] < b[0])  # what matters most on top
	for c in list:
		var p := Vector2(c[1].x, -c[1].y) / float(d["reach"])
		p *= r * pow(maxf(p.length(), 0.0001), CLOSE - 1.0)
		if p.length() > r - 1.5:
			if c[4] or c[0] >= Kind.LIVE_TURRET and c[0] <= Kind.AIRCRAFT or c[0] in [Kind.CRUISE, Kind.PARTNER, Kind.WAYPOINT]:
				rim.append([p.normalized(), c])
			continue
		_mark(ci, at + p, c[0], c[2], c[3])
		if c[4]:
			ci.draw_arc(at + p, 4.6, 0, TAU, 28, HudKit.GREEN, 0.7, true)
	for e in rim:  # beyond the rim: an arrow on it
		var v: Vector2 = e[0]
		var side := Vector2(-v.y, v.x)
		var p: Vector2 = at + v * (r + 0.4)
		ci.draw_colored_polygon(PackedVector2Array([p + v * 3.2, p + side * 1.9, p - side * 1.9]), HudKit.GREEN if e[1][4] else e[1][3])
	var n := _dir(d["north"])
	HudKit.text(ci, at + n * (r - 4.0) - Vector2(0, 3.4), "N", WHITE, HudKit.SMALL, 0.5)
	# Us, and the way we face.
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -3), at + Vector2(2, 2.2), at + Vector2(0, 1.2), at + Vector2(-2, 2.2)]), WHITE)


static func _dir(a: float) -> Vector2:
	return Vector2(sin(a), -cos(a))


static func _shape(ci: CanvasItem, at: Vector2, a: float, points: Array, c: Color) -> void:
	var out := PackedVector2Array()
	for p in points:
		out.append(at + p.rotated(a))
	ci.draw_colored_polygon(out, c)


static func _open(ci: CanvasItem, at: Vector2, points: Array, c: Color, w := 0.6) -> void:
	var out := PackedVector2Array()
	for p in points:
		out.append(at + p)
	out.append(at + points[0])
	ci.draw_polyline(out, c, w, true)


## One contact's mark, its heading `h` (null: it has none).
static func _mark(ci: CanvasItem, at: Vector2, kind: int, h, c: Color) -> void:
	var a: float = h if h != null else 0.0
	var beat := (Time.get_ticks_msec() / 160) & 1
	match kind:
		Kind.BUILDING, Kind.OTHER:  # a small square
			ci.draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 2)), c)
		Kind.STORAGE:  # a round tank
			ci.draw_circle(at, 1.4, c, false, 0.6, true)
		Kind.DRUM:
			ci.draw_circle(at, 0.7, c, true, -1.0, true)
		Kind.PAD:  # a launch pad: a cross in a ring
			ci.draw_circle(at, 2.6, c, false, 0.6, true)
			ci.draw_line(at - Vector2(1.6, 0), at + Vector2(1.6, 0), c, 0.5, true)
			ci.draw_line(at - Vector2(0, 1.6), at + Vector2(0, 1.6), c, 0.5, true)
		Kind.FACTORY:  # a saw-tooth roof
			_shape(ci, at, 0, [Vector2(-3, 2.2), Vector2(-3, -2), Vector2(-1, -0.4), Vector2(-1, -2), Vector2(1, -0.4),
				Vector2(1, -2), Vector2(3, -0.4), Vector2(3, 2.2)], c)
		Kind.MINE:  # a shaft going down
			_shape(ci, at, 0, [Vector2(-2.8, -2), Vector2(2.8, -2), Vector2(0, 2.8)], c)
		Kind.POWER:  # a bolt
			_shape(ci, at, 0, [Vector2(0.9, -3), Vector2(-1.7, 0.5), Vector2(-0.2, 0.5), Vector2(-0.9, 3), Vector2(1.7, -0.6), Vector2(0.2, -0.6)], c)
		Kind.COM:  # a mast
			ci.draw_line(at + Vector2(0, 2.6), at + Vector2(0, -2.6), c, 0.7, true)
			ci.draw_arc(at + Vector2(0, -1.6), 1.7, -PI * 0.95, -PI * 0.05, 12, c, 0.6, true)
			ci.draw_line(at + Vector2(-1.3, 2.6), at + Vector2(1.3, 2.6), c, 0.7, true)
		Kind.BASE:  # a base or an HQ: the biggest, a square in a square
			ci.draw_rect(Rect2(at - Vector2(3.4, 3.4), Vector2(6.8, 6.8)), c, false, 0.8, true)
			ci.draw_rect(Rect2(at - Vector2(1.5, 1.5), Vector2(3, 3)), c)
		Kind.TURRET:  # a pyramid
			_shape(ci, at, 0, [Vector2(0, -2.2), Vector2(2.2, 1.7), Vector2(-2.2, 1.7)], c)
		Kind.GUN:  # a gun pit: an open pyramid
			_open(ci, at, [Vector2(0, -2.2), Vector2(2.2, 1.7), Vector2(-2.2, 1.7)], c, 0.7)
		Kind.LAUNCHER:  # where units and missiles come from
			_open(ci, at, [Vector2(0, -2.5), Vector2(2.5, 0), Vector2(0, 2.5), Vector2(-2.5, 0)], c, 0.7)
			ci.draw_circle(at, 0.8, c, true, -1.0, true)
		Kind.ECM:
			ci.draw_circle(at, 0.8, c, true, -1.0, true)
			for r in [1.8, 3.0]:
				ci.draw_arc(at, r, -PI * 0.8, -PI * 0.2, 10, c, 0.6, true)
		Kind.FUEL_POD, Kind.TELEPORT:
			_shape(ci, at, 0, [Vector2(0, -1.9), Vector2(1.9, 0), Vector2(0, 1.9), Vector2(-1.9, 0)], c)
		Kind.WAYPOINT:
			ci.draw_line(at - Vector2(2.4, 2.4), at + Vector2(2.4, 2.4), c, 0.6, true)
			ci.draw_line(at - Vector2(2.4, -2.4), at + Vector2(2.4, -2.4), c, 0.6, true)
		Kind.TANK, Kind.OUR_GROUND:  # a hull with its gun
			_shape(ci, at, a, [Vector2(-1.7, -2), Vector2(1.7, -2), Vector2(1.7, 2.4), Vector2(-1.7, 2.4)], c)
			ci.draw_line(at, at + _dir(a) * 4.4, c, 0.8, true)
		Kind.HOVER:  # a round hull with a nose
			ci.draw_circle(at, 2.1, c, true, -1.0, true)
			_shape(ci, at, a, [Vector2(0, -4.4), Vector2(1.6, -1.2), Vector2(-1.6, -1.2)], c)
		Kind.AIRCRAFT, Kind.OUR_AIR:  # swept wings: the biggest that moves
			_shape(ci, at, a, [Vector2(0, -4.6), Vector2(1, -0.8), Vector2(3.9, 2.2), Vector2(0.9, 1.6), Vector2(0, 3.2)], c)
			_shape(ci, at, a, [Vector2(0, -4.6), Vector2(0, 3.2), Vector2(-0.9, 1.6), Vector2(-3.9, 2.2), Vector2(-1, -0.8)], c)
		Kind.LIVE_TURRET:  # up and aiming
			_shape(ci, at, 0, [Vector2(0, -2.8), Vector2(2.8, 2.1), Vector2(-2.8, 2.1)], c)
			ci.draw_line(at, at + _dir(a) * 5.0, c, 0.8, true)
		Kind.PARTNER:  # as in the cockpit and on the compass strip (Cockpit.PARTNER_BLIP)
			var r := 2.4 if Cockpit.blip_phase() == 0 else 3.8
			_open(ci, at, [Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)], c, 0.8)
			ci.draw_circle(at, 0.7, c, true, -1.0, true)
		Kind.OUR_SHOT, Kind.SHOT:
			ci.draw_circle(at, 0.55, c, true, -1.0, true)
		Kind.OUR_MISSILE, Kind.MISSILE, Kind.CRUISE:  # a dart; coming in it flashes
			var k := 1.5 if kind == Kind.CRUISE else 1.0
			var col := WHITE if beat == 1 and kind != Kind.OUR_MISSILE else c
			_shape(ci, at, a, [Vector2(0, -3.2) * k, Vector2(1.1, 0.6) * k, Vector2(1.5, 2.4) * k, Vector2(-1.5, 2.4) * k, Vector2(-1.1, 0.6) * k], col)
			if kind != Kind.OUR_MISSILE:
				ci.draw_arc(at, 4.4 * k, 0, TAU, 20, Color(c, 0.7 if beat == 0 else 0.25), 0.5, true)
