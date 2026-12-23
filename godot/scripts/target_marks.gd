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


## The rest of the glass in the modern look (World viewer._glass_frame), in
## place of the game's pixels (Cockpit.sharp): [place, text, colour, size,
## align] rows, the sight, the aircraft's height tape, the bomb line, names.
var texts: Array = []
var sight := {}  # at, kind (Combat.W, or -1), colour; empty: none
var tape := {}  # at (its pointer), height (feet), colour; empty: none
var bomb: Array = []  # [from, to, colour]
var labels: Array = []
var centre := Vector2(160, 54.5)  # where the weapon points: kept clear of names


func _draw() -> void:
	for b in boxes:
		var h: float = b[1]
		HudKit.corners(self, Rect2(b[0] - Vector2(h, h), Vector2(h, h) * 2.0), b[2])
	if not lead.is_empty():
		var at: Vector2 = lead[0]
		var c: Color = Cockpit.BOX_GREEN if lead[1] else Cockpit.LEAD
		if lead[2] != null and at.distance_to(lead[2]) > 10.0:
			var d: Vector2 = (at - lead[2]).normalized()
			draw_dashed_line(lead[2] + d * 5.0, at - d * 5.0, c, 0.6, 2.0)
		HudKit.ring(self, at, 4.5, c)
	if not diamond.is_empty():
		HudKit.diamond(self, diamond[0], 6.0, diamond[1])
	if not sight.is_empty():
		_sight(sight["at"], sight["kind"], sight["colour"])
	if not tape.is_empty():
		_tape(tape["at"], tape["height"], tape["colour"])
	if not bomb.is_empty():
		HudKit.line(self, bomb[0], bomb[1], bomb[2])
		HudKit.corners(self, Rect2(bomb[1] - Vector2(6, 5), Vector2(12, 10)), bomb[2])
	var clear: Array[Rect2] = []
	if not tape.is_empty():
		clear.append(Rect2(tape["at"] + Vector2(-6, -24), Vector2(26, 48)))
	HudKit.labels(self, labels, Rect2(24, 23, 272, 77), centre, clear)
	for t in texts:
		HudKit.text(self, t[0], t[1], t[2], t[3], t[4])


## The weapon's sight: a laser's ring, a shell's cross with drop marks,
## rockets' brackets, a missile's corners, else the plain cross.
func _sight(at: Vector2, kind: int, c: Color) -> void:
	draw_circle(at, 0.6, c, true, -1.0, true)
	match kind:
		Combat.W.LASER:
			HudKit.ring(self, at, 14.0, c)
			for v in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				HudKit.line(self, at + v * 14.0, at + v * 10.0, c)
		Combat.W.ROCKET, Combat.W.MINI_ROCKET:
			for s in [-1.0, 1.0]:
				HudKit.line(self, at + Vector2(9 * s, -6), at + Vector2(9 * s, 6), c)
				HudKit.line(self, at + Vector2(9 * s, -6), at + Vector2(6 * s, -6), c)
				HudKit.line(self, at + Vector2(9 * s, 6), at + Vector2(6 * s, 6), c)
		Combat.W.MISSILE:
			HudKit.corners(self, Rect2(at - Vector2(11, 11), Vector2(22, 22)), c)
		_:
			for v in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				HudKit.line(self, at + v * 4.0, at + v * 11.0, c)
			if kind == Combat.W.SHELLS:
				for k in [1, 2, 3]:
					HudKit.line(self, at + Vector2(-5.0 + k, 4.0 + k * 5.0), at + Vector2(5.0 - k, 4.0 + k * 5.0), c)


## The height ladder: a tape of marks every 100 feet going past the pointer.
func _tape(at: Vector2, height: float, c: Color) -> void:
	const HALF := 23.0
	const FEET := 20.0  # a unit of the layout
	var first := ceili((height - HALF * FEET) / 100.0)
	for n in range(first, floori((height + HALF * FEET) / 100.0) + 1):
		if n < 0:
			continue
		var y := at.y - (n * 100.0 - height) / FEET
		var big := n % 5 == 0
		HudKit.line(self, Vector2(at.x - (5.0 if big else 2.5), y), Vector2(at.x, y), c, 0.6)
		if big:
			HudKit.text(self, Vector2(at.x + 7, y - 3.5), "%.1f" % (n / 10.0), c, HudKit.SMALL)
	HudKit.line(self, at + Vector2(1.5, 0), at + Vector2(5, -2), c)
	HudKit.line(self, at + Vector2(1.5, 0), at + Vector2(5, 2), c)
