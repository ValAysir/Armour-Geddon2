class_name HudKit
extends RefCounted
## Port: the sharp HUD's text and lines (external_hud.gd, target_marks.gd,
## radar_scope.gd). Everything is laid out in the 320 x 200 of the screens, but
## drawn as shapes and an outline font, so the window's scaling (Display) makes
## it as fine as the screen. The font is Share Tech (fonts/OFL.txt).

const SMALL := 6
const NORMAL := 7
const BIG := 8
const SHADE := Color(0, 0, 0, 0.75)
const WHITE := Color(1, 1, 1)
const RED := Color(1, 0.3, 0.27)
const GREEN := Color(0.33, 1, 0.4)
const AMBER := Color(1, 0.72, 0.2)

static var _font: Font


static func font() -> Font:
	if _font == null:
		_font = load("res://fonts/ShareTech-Regular.ttf")
	return _font


static func width(s: String, size := NORMAL) -> float:
	return font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## `s` with its top left at `at` (align 0.5: its middle, 1: its right end).
static func text(ci: CanvasItem, at: Vector2, s: String, c: Color, size := NORMAL, align := 0.0) -> void:
	if s == "":
		return
	var p := at + Vector2(-width(s, size) * align, font().get_ascent(size))
	ci.draw_string_outline(font(), p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 2, Color(SHADE, SHADE.a * c.a))
	ci.draw_string(font(), p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


## A line with a dark edge, to show over sky and sand alike.
static func line(ci: CanvasItem, a: Vector2, b: Vector2, c: Color, w := 0.75) -> void:
	ci.draw_line(a, b, Color(0, 0, 0, 0.55 * c.a), w + 0.8, true)
	ci.draw_line(a, b, c, w, true)


static func ring(ci: CanvasItem, at: Vector2, r: float, c: Color, w := 0.75) -> void:
	ci.draw_arc(at, r, 0, TAU, 40, Color(0, 0, 0, 0.55 * c.a), w + 0.8, true)
	ci.draw_arc(at, r, 0, TAU, 40, c, w, true)


## The four corners of a box round something.
static func corners(ci: CanvasItem, r: Rect2, c: Color, w := 0.75) -> void:
	var l := clampf(r.size.x * 0.28, 2.0, 7.0)
	for sx in [0.0, 1.0]:
		for sy in [0.0, 1.0]:
			var p := r.position + r.size * Vector2(sx, sy)
			line(ci, p, p + Vector2(l * (1.0 - 2.0 * sx), 0), c, w)
			line(ci, p, p + Vector2(0, l * (1.0 - 2.0 * sy)), c, w)


static func diamond(ci: CanvasItem, at: Vector2, r: float, c: Color) -> void:
	var p := [at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]
	for i in 4:
		line(ci, p[i], p[(i + 1) % 4], c)


## The names of what is in view: [place, name, distance, colour, the chosen
## target, its health 0..1 (-1: none)]. The place is the thing's top.
## No name lies over the `sight` or the `clear` places.
static func labels(ci: CanvasItem, list: Array, inside: Rect2, sight: Vector2, clear: Array[Rect2] = []) -> void:
	var taken: Array[Rect2] = [Rect2(sight - Vector2(15, 14), Vector2(30, 28))]
	taken.append_array(clear)
	for l in list:
		var main: bool = l[4]
		var size := NORMAL if main else SMALL
		var wide := maxf(width(l[1], size), width(l[2], SMALL))
		var tall := 14.0 + (3.0 if l[5] >= 0.0 else 0.0) if main else 7.0
		if not main:
			wide = width(l[1] + "  " + l[2], size)
		var r := Rect2(l[0] + Vector2(-wide / 2.0, -tall - 3.0), Vector2(wide, tall))
		r.position = r.position.clamp(inside.position, inside.end - r.size)
		for turn in 4:  # clear of the ones above it on the list
			for t in taken:
				if t.intersects(r):
					r.position.y = t.position.y - r.size.y - 1.0
		if r.position.y < inside.position.y:
			continue
		taken.append(r)
		var c: Color = l[3] if main else Color(l[3], 0.75)
		if main:
			text(ci, r.position + Vector2(wide / 2.0, 0), l[1], c, size, 0.5)
			text(ci, r.position + Vector2(wide / 2.0, 7), l[2], WHITE, SMALL, 0.5)
			if l[5] >= 0.0:
				var bar := Rect2(r.position.x + wide / 2.0 - 14, r.position.y + 14.5, 28, 2)
				ci.draw_rect(bar.grow(0.5), Color(0, 0, 0, 0.65))
				ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(l[5], 0.0, 1.0), 2)), c)
		else:
			text(ci, r.position, l[1] + "  " + l[2], c, size)


## A game text (Game.message, GameText's codes) as plain words: its numbers
## written out, its indents dropped.
static func plain(m: PackedByteArray) -> String:
	var s := ""
	var i := 0
	while i < m.size():
		var c := m[i]
		if c == 0:
			break
		if c == 0x0D or c == 0x1E:
			i += 2
		elif c == 0x1C:
			i += 3
		elif c == 0x1B or c == 0x1D:
			if i + 4 < m.size():
				s += str((m[i + 3] << 8) | m[i + 4])
			i += 5
		else:
			s += char(c) if c >= 0x20 and c < 0x7F else " "
			i += 1
	while "  " in s:
		s = s.replace("  ", " ")
	return s.strip_edges()


## Game units as the HUD's metres (>> 7, as the target's range has always been).
static func distance(units: float) -> String:
	var m := int(units / 128.0)
	return "%d M" % m if m < 1000 else "%.1f KM" % (m / 1000.0)
