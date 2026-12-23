class_name MissionPage
extends Control
## Port: a page of the MISSIONS screen (0x4B28) in the HUD's font, as fine as
## the screen, in place of the game's big printer, whose lines ran past the
## box. The words are the game's own; its line breaks are dropped and the text
## wrapped to the box. The strategy screen shows it over the box it clears.

const BOX := Rect2(16, 4, 192, 192)  # as MAP_RECT
const MARGIN := 6.0
const SIZES := [9, 8, 7]  # the largest that fits
const BACK := Color(0.035, 0.05, 0.035)
const HEAD := Color(1, 0.72, 0.2)
const BODY := Color(0.93, 0.93, 0.88)
const DONE := Color(0.4, 1, 0.45)

var rows: Array = []  # [text, colour, space above, right-hand text]
var top := 0.0  # rows of the box under the line at the top of the screen
var used := 9  # the size it came out at
var bottom := 0.0  # where the text ends


func _init() -> void:
	position = BOX.position
	size = BOX.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func open(s: Strategy, i: int, under: float) -> void:
	rows = words(s, i)
	top = maxf(under - BOX.position.y, 0.0)
	for z in SIZES:
		used = z
		bottom = _lay(z, false)
		if bottom <= size.y - MARGIN * 0.5:
			break
	visible = true
	queue_redraw()


static func words(s: Strategy, i: int) -> Array:
	if i < 0 or i >= s.available.size():
		return []
	var m := s.missions[s.available[i]]
	var places := "%05d,%05d" % [m.x, m.z]
	for p in m.points:
		places += "   %05d,%05d" % [p[0], p[1]]
	var done := s.is_completed(m.number)
	return [["MISSION %d OF %d" % [i + 1, s.available.size()], HEAD, 0.0, "COMPLETED" if done else "INCOMPLETE", DONE if done else BODY],
		[HudKit.plain(m.briefing), BODY, 4.0],
		["COORDINATES", HEAD, 5.0], [places, BODY, 0.0],
		["OBJECTIVE", HEAD, 5.0], [HudKit.plain(m.objective), BODY, 0.0],
		["NOTES", HEAD, 5.0], [HudKit.plain(m.notes), BODY, 0.0]]


## Lays the rows out at a size, drawing them or not; where they end.
func _lay(z: int, draw: bool) -> float:
	var f := HudKit.font()
	var wide := size.x - MARGIN * 2.0
	var y := top + MARGIN * 0.5
	for r in rows:
		y += r[2]
		if draw:
			draw_multiline_string(f, Vector2(MARGIN, y + f.get_ascent(z)), r[0], HORIZONTAL_ALIGNMENT_LEFT, wide, z, -1, r[1])
			if r.size() > 3:
				draw_string(f, Vector2(MARGIN, y + f.get_ascent(z)), r[3], HORIZONTAL_ALIGNMENT_RIGHT, wide, z, r[4])
		y += f.get_multiline_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, wide, z).y
	return y


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	_lay(used, true)
