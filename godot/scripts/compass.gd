class_name Compass
extends Control
## Port only: a compass strip across the top of the screen in every 3D view
## (N switches it on and off; Display.compass, kept in user://display.cfg).
##
## It shows the bearing of the view's camera (0 = north, the game's own
## HEADING: +z on the map, east +x), 180 degrees across 150 pixels of the
## 320 x 200 layout, as fine as the screen (HudKit): a tick every 5 degrees,
## N E S W (N in the HUD colour), a pointer at the centre. Markers for what is near and
## in front, as the world viewer gathers them each frame (World viewer
## ._compass_frame): enemy units, enemy-held structures, our bases' control
## towers, fuel pods and teleport pods. A marker is bigger and brighter the
## nearer it is, and the one nearest the centre (within FACING degrees) gets
## brackets.

enum Kind { ENEMY, ENEMY_SITE, BASE, FUEL, TELEPORT, PARTNER }

const WIDTH := 150  # clear of the cockpit's speed figure at x 240
const HEIGHT := 9
const TOP := 10  # below the cockpit's clock bar
const SPAN := 180.0  # degrees across the strip
const FACING := 6.0  # degrees either side of the centre for the brackets
const COLOURS := {
	Kind.ENEMY: Color8(255, 60, 60),
	Kind.ENEMY_SITE: Color8(255, 150, 40),
	Kind.BASE: Color8(80, 255, 80),
	Kind.FUEL: Color8(80, 210, 255),
	Kind.TELEPORT: Color8(200, 120, 255),
	Kind.PARTNER: Color8(255, 255, 255),  # two players: the other one's vehicle
}

var bearing := 0.0  # degrees, the camera's
var markers: Array = []  # [bearing degrees, nearness 0..1 (1 = close), Kind]
var hud_colour := Color(1, 0.3, 0.3)
var notch_inside := false  # no room below: the centre mark inside the strip


## Where the strip goes: its top row, and whether there is room for the
## notch below it.
func place(top: int, notch_room: bool) -> void:
	position = Vector2((320 - WIDTH) / 2, top)
	notch_inside = not notch_room


func _init() -> void:
	position = Vector2((320 - WIDTH) / 2, TOP)
	size = Vector2(WIDTH, HEIGHT + 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Where a bearing falls on the strip: x from its left, or -1 when outside.
func strip_x(b: float) -> float:
	var rel := fposmod(b - bearing + 180.0, 360.0) - 180.0
	if absf(rel) > SPAN * 0.5:
		return -1.0
	return WIDTH * 0.5 + rel * WIDTH / SPAN


func _draw() -> void:
	var line := Color(0.85, 0.85, 0.85, 0.75)
	var mid := HEIGHT / 2.0
	draw_rect(Rect2(0, 0, WIDTH, HEIGHT), Color(0, 0, 0, 0.5))
	draw_line(Vector2(0, 0.25), Vector2(WIDTH, 0.25), line, 0.5, true)
	draw_line(Vector2(0, HEIGHT - 0.25), Vector2(WIDTH, HEIGHT - 0.25), line, 0.5, true)
	# Ticks every 5 degrees, longer at 15 and 45; the four points get their letters.
	for d in range(0, 360, 5):
		var x := strip_x(d)
		if x < 0.0:
			continue
		if d % 90 == 0:
			HudKit.text(self, Vector2(x, 0.4), "NESW"[d / 90], hud_colour if d == 0 else Color.WHITE, HudKit.NORMAL, 0.5)
			continue
		var tall := 3.4 if d % 45 == 0 else (2.4 if d % 15 == 0 else 1.2)
		draw_line(Vector2(x, HEIGHT - 0.5 - tall), Vector2(x, HEIGHT - 0.5), line if d % 15 == 0 else Color(line, 0.45), 0.4, true)
	# The markers, nearest last so it is on top; the one faced gets brackets.
	var sorted := markers.duplicate()
	sorted.sort_custom(func(a, b): return a[1] < b[1])
	var faced = null
	var faced_rel := FACING
	for m in sorted:
		var x := strip_x(m[0])
		if x < 0.0:
			continue
		var rel := absf(x - WIDTH * 0.5) * SPAN / WIDTH
		if rel <= faced_rel:
			faced_rel = rel
			faced = m
	for m in sorted:
		var x := strip_x(m[0])
		if x < 0.0:
			continue
		var c: Color = COLOURS[m[2]]
		c.a = lerpf(0.5, 1.0, m[1])
		var at := Vector2(x, mid)
		var r := lerpf(1.1, 2.0, m[1])
		match m[2]:
			Kind.PARTNER:  # the same beating blip as on the radars
				HudKit.diamond(self, at, 2.2 if Cockpit.blip_phase() == 0 else 3.4, c)
				draw_circle(at, 0.7, c, true, -1.0, true)
			Kind.ENEMY:  # a unit: a tall diamond
				_solid(at, r * 0.85, r * 1.5, c)
			Kind.FUEL, Kind.TELEPORT:
				_solid(at, r, r, c)
			_:
				draw_rect(Rect2(at - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), c)
		if m == faced:
			for s in [-1.0, 1.0]:
				var e: float = x + 4.2 * s
				draw_polyline(PackedVector2Array([Vector2(e - 1.6 * s, 1.1), Vector2(e, 1.1), Vector2(e, HEIGHT - 1.1),
					Vector2(e - 1.6 * s, HEIGHT - 1.1)]), Color(c, 1.0), 0.6, true)
	# The centre: a pointer under the strip, or inside its bottom edge where
	# there is no room below.
	var tip := HEIGHT - 2.6 if notch_inside else HEIGHT + 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(WIDTH / 2.0, tip), Vector2(WIDTH / 2.0 + 1.7, tip + 2.6),
		Vector2(WIDTH / 2.0 - 1.7, tip + 2.6)]), hud_colour)


func _solid(at: Vector2, w: float, h: float, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -h), at + Vector2(w, 0), at + Vector2(0, h), at + Vector2(-w, 0)]), c)
