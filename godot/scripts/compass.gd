class_name Compass
extends Control
## Port only: a compass strip across the top of the screen in every 3D view
## (N switches it on and off; Display.compass, kept in user://display.cfg).
##
## It shows the bearing of the view's camera (0 = north, the game's own
## HEADING: +z on the map, east +x), 180 degrees across 150 pixels of the
## 320 x 200 layout: a tick every 15 degrees, N E S W in the game's small font
## (N in the HUD colour), a notch at the centre. Markers for what is near and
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
const SMALL_FONT := 0x27FCA  # the small font by character code, 6 bytes each (0x12B84)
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
var exe: AmigaExe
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
	draw_rect(Rect2(0, 0, WIDTH, HEIGHT), Color(0, 0, 0, 0.5))
	var line := Color(0.8, 0.8, 0.8, 0.6)
	draw_rect(Rect2(0, 0, WIDTH, 1), line)
	draw_rect(Rect2(0, HEIGHT - 1, WIDTH, 1), line)
	# Ticks every 15 degrees; the four points get their letters.
	for d in range(0, 360, 15):
		var x := strip_x(d)
		if x < 0.0:
			continue
		var xi := floori(x)
		if d % 90 == 0:
			var ch: int = "NESW".unicode_at(d / 90)
			_glyph(xi - 2, 2, ch, hud_colour if d == 0 else Color(1, 1, 1))
		elif d % 45 == 0:
			draw_rect(Rect2(xi, HEIGHT - 4, 1, 3), line)
		else:
			draw_rect(Rect2(xi, HEIGHT - 3, 1, 2), line)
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
		c.a = lerpf(0.45, 1.0, m[1])
		var s := 3 if m[1] > 0.5 else 2
		var xi := floori(x)
		var r := Rect2(xi - s / 2, (HEIGHT - s) / 2, s, s)
		if m[2] == Kind.PARTNER:  # the same beating blip as on the radars
			draw_rect(Rect2(xi, HEIGHT / 2, 1, 1), c)
			for o in Cockpit.PARTNER_BLIP[Cockpit.blip_phase()]:
				draw_rect(Rect2(Vector2(xi, HEIGHT / 2) + Vector2(o), Vector2(1, 1)), c)
		elif m[2] == Kind.ENEMY:
			# A small diamond for a unit.
			draw_rect(Rect2(xi, 2, 1, 5), c)
			draw_rect(Rect2(xi - 1, 3, 3, 3), c)
		else:
			draw_rect(r, c)
		if m == faced:
			var b := Color(c, 1.0)
			draw_rect(Rect2(xi - 4, 1, 1, HEIGHT - 2), b)
			draw_rect(Rect2(xi + 4, 1, 1, HEIGHT - 2), b)
			draw_rect(Rect2(xi - 4, 1, 2, 1), b)
			draw_rect(Rect2(xi + 3, 1, 2, 1), b)
			draw_rect(Rect2(xi - 4, HEIGHT - 2, 2, 1), b)
			draw_rect(Rect2(xi + 3, HEIGHT - 2, 2, 1), b)
	# The centre notch, under the strip, or a small pointer inside its bottom
	# edge where there is no room below.
	if notch_inside:
		draw_rect(Rect2(WIDTH / 2 - 1, HEIGHT - 2, 3, 1), hud_colour)
		draw_rect(Rect2(WIDTH / 2, HEIGHT - 3, 1, 1), hud_colour)
	else:
		draw_rect(Rect2(WIDTH / 2, HEIGHT, 1, 2), hud_colour)
		draw_rect(Rect2(WIDTH / 2 - 1, HEIGHT + 2, 3, 1), hud_colour)


## A character of the game's small font (5 rows, 4 pixels wide in the byte's
## high half).
func _glyph(x: int, y: int, ch: int, c: Color) -> void:
	if exe == null:
		return
	var g := SMALL_FONT + ch * 6
	for r in 5:
		var v := exe.u8(g + r) & 0xF0
		for b in 4:
			if v & (0x80 >> b):
				draw_rect(Rect2(x + b, y + r, 1, 1), c)
