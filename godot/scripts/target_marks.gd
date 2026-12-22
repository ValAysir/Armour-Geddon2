extends Control
## Port only: the targeting display's marks in the cockpit's window: a box on
## each enemy, the lead mark and the lock diamond. World viewer._marks_frame
## fills them in and they are drawn again every display frame, so they stay on
## what they mark as it moves; over the world and under the canopy, in the
## 320 x 200 layout.

var boxes: Array = []  # [place, half size, colour]
var lead: Array = []  # [place, the sight is on it, the target's place or null]
var diamond: Array = []  # [place, colour]


func _init() -> void:
	size = Vector2(320, Cockpit.WINDOW_H)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	for b in boxes:
		var h: float = b[1]
		draw_rect(Rect2(b[0] - Vector2(h, h), Vector2(h, h) * 2.0), b[2], false, 1.0)
	if not lead.is_empty():
		var at: Vector2 = lead[0]
		var c: Color = Cockpit.BOX_GREEN if lead[1] else Cockpit.LEAD
		if lead[2] != null and at.distance_to(lead[2]) > 10.0:
			var d: Vector2 = (at - lead[2]).normalized()
			draw_dashed_line(lead[2] + d * 5.0, at - d * 5.0, c, 0.75, 2.0)
		draw_arc(at, 4.5, 0.0, TAU, 24, c, 1.0)
	if not diamond.is_empty():
		var at: Vector2 = diamond[0]
		draw_polyline(PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6), at + Vector2(-6, 0),
			at + Vector2(0, -6)]), diamond[1], 1.0)
