extends Control
## Port only: the cockpit's information over the external view 1 (key 5): the
## radar, the dials as bars, the lights, the armed weapon and its rounds, the
## decoys, the payload or teleport list while it is up (V), the target's name
## and range, the waypoint and the HUD messages; and over the world a box on
## each enemy the radar has, an arrow at the edge toward a target out of the
## picture, and where the bombs would land, a ring where to put the cross to
## hit the moving target (the lead mark), and a cross where the
## armed weapon's shots go (the camera does not look down the nose, so it moves). The view's own texts (its name, the VELOCITY line) and
## the compass strip stay as they are.
##
## World viewer fills the fields (_external_hud_frame) and it draws itself in
## the 320 x 200 layout, as fine as the screen (HudKit), in the HUD's colour (H).
## The radar is its own (RadarScope); the names are near the sight (labels).

const BACK := Color(0, 0, 0, 0.42)
const DIM := Color(1, 1, 1, 0.28)
const WHITE := Color(1, 1, 1)
const AMBER := Color(1, 0.72, 0.2)
const RED := Color(1, 0.25, 0.25)
const GREEN := Color(0.3, 1, 0.3)
const RADAR_AT := Vector2(40, 158)
const RADAR_R := 34.0
const BARS := Rect2(242, 154, 72, 38)
const EDGE := Rect2(14, 26, 292, 98)  # where the arrow toward a target runs

var exe: AmigaExe
var colour := RED
var radar_range := ""
var bars: Array = []  # [name, 0..1 (below 0: backwards), warn below]
var lights: Array = []  # [letter, on, colour when on]
var weapon := ""  # "" none armed
var weapon_out := false  # armed, but no rounds
var locked := false  # a missile is locked on and ready
var decoys := 0
var target_text := ""
var waypoint_text := ""
var note := ""
var list: Array = []  # [text, colour, highlighted]
var boxes: Array = []  # [place, half size, colour]
var arrow = null  # the unit direction from the middle toward the target, or null
var bomb = null  # where the bombs would land, or null
enum { AIM_NOSE, AIM_SHOT, AIM_ON }  # only where the nose points (faint); a weapon's; it is on the target
var aim = null  # where the armed weapon's shots go, or null
var aim_kind := AIM_NOSE
var gun: Array = []  # a ground vehicle's gun: [where it points, held at the top (it points higher), the armed weapon is fired by it]
var land_text := ""  # shells: how far off they come down (`aim` is where)
var lead: Array = []  # [place, the target's place]: with the cross here the shots hit the moving target
var diamond: Array = []  # [place, colour]: the missile's lock, sliding onto the target; red once it is set
var sight := Vector2(160, 100)  # where the armed weapon points
var labels: Array = []  # the names of what is near the sight (HudKit.labels)
var scope := {}  # the radar (RadarScope.draw)
var health := -1.0  # the chosen target's, 0..1, or -1
var view_name := ""
var place_text := ""  # where we are, and the current mission, as the briefings give places
var mission_text := ""
var speed_text := ""
var messages: Array = ["", ""]  # the game's two message channels, as words


func _init() -> void:
	size = Vector2(320, 200)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	var line := Color(colour, 0.6)
	# Over the world first.
	for b in boxes:
		var h: float = b[1]
		HudKit.corners(self, Rect2(b[0] - Vector2(h, h), Vector2(h, h) * 2.0), b[2])
	if bomb != null:
		HudKit.corners(self, Rect2(bomb - Vector2(5.5, 3.5), Vector2(11, 7)), colour)
		draw_circle(bomb, 0.7, colour, true, -1.0, true)
	if not lead.is_empty():
		var c := HudKit.GREEN if aim_kind == AIM_ON else AMBER
		var d: Vector2 = lead[0] - lead[1]
		if d.length() > 9.0:
			draw_dashed_line(lead[1] + d.normalized() * 4.0, lead[0] - d.normalized() * 5.0, Color(c, 0.7), 0.6, 2.0)
		HudKit.ring(self, lead[0], 5.0, c)
	if not diamond.is_empty():
		HudKit.diamond(self, diamond[0], 6.0, diamond[1])
	_aim()
	HudKit.labels(self, labels, Rect2(6, 26, 308, 112), sight)
	if arrow != null:
		var d: Vector2 = arrow
		var half := EDGE.size / 2
		var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
		var p := EDGE.get_center() + d * k
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([p + d * 6, p - d * 3 + n * 4, p - d * 3 - n * 4]), HudKit.RED if locked else HudKit.GREEN)
	# The radar, its reach and how many of theirs are in it.
	if not scope.is_empty():
		RadarScope.draw(self, RADAR_AT, RADAR_R, scope, colour)
		if not scope["blank"]:
			HudKit.text(self, RADAR_AT + Vector2(-RADAR_R, RADAR_R - 3), radar_range, colour, HudKit.SMALL)
			var n: int = scope["count"]
			HudKit.text(self, RADAR_AT + Vector2(RADAR_R + 1, RADAR_R - 3), "%d ENEMY" % n if n > 0 else "", RadarScope.ENEMY, HudKit.SMALL)
	# The dials as bars, the lights over them.
	draw_rect(BARS, BACK)
	var y := BARS.position.y + 2.0
	for b in bars:
		var low: bool = b[1] >= 0.0 and b[1] < b[2]
		var c: Color = AMBER if low else colour
		HudKit.text(self, Vector2(BARS.position.x + 3, y), b[0], c, HudKit.SMALL)
		var r := Rect2(BARS.position.x + 27, y + 1.5, 42, 4)
		draw_rect(r, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(absf(b[1]), 0, 1), r.size.y)), AMBER if b[1] < 0.0 else c)
		draw_rect(r, Color(c, 0.6), false, 0.4)
		y += 9.0
	var x := BARS.end.x
	for i in range(lights.size() - 1, -1, -1):
		var l: Array = lights[i]
		HudKit.text(self, Vector2(x, BARS.position.y - 8), l[0], l[2] if l[1] else DIM, HudKit.SMALL, 1.0)
		x -= HudKit.width(l[0], HudKit.SMALL) + 4.0
	# The weapon, the target and the decoys, along the bottom between the two.
	HudKit.text(self, Vector2(160, 176), weapon if weapon != "" else "NO WEAPON ARMED", (HudKit.RED if locked else (AMBER if weapon_out else colour)) if weapon != "" else Color(colour, 0.6), HudKit.BIG, 0.5)
	HudKit.text(self, Vector2(160, 167), ("LOCKED  " if locked else "") + target_text, HudKit.RED if locked else HudKit.GREEN, HudKit.NORMAL, 0.5)
	HudKit.text(self, Vector2(BARS.position.x - 5, 177), "FLARES %d" % decoys, colour if decoys > 0 else DIM, HudKit.SMALL, 1.0)
	HudKit.text(self, Vector2(160, 188), speed_text, WHITE, HudKit.NORMAL, 0.5)
	HudKit.text(self, Vector2(4, 2), view_name, Color(1, 1, 1, 0.7), HudKit.SMALL)
	if waypoint_text != "":
		HudKit.text(self, Vector2(4, 24), waypoint_text, WHITE, HudKit.NORMAL)
	HudKit.text(self, Vector2(4, 9), place_text, WHITE, HudKit.SMALL)
	HudKit.text(self, Vector2(4, 16), mission_text, AMBER, HudKit.SMALL)
	HudKit.text(self, Vector2(160, 1), messages[0], WHITE, HudKit.NORMAL, 0.5)
	HudKit.text(self, Vector2(160, 26), messages[1], WHITE, HudKit.BIG, 0.5)
	HudKit.text(self, Vector2(160, 46), note, colour, HudKit.BIG, 0.5)
	# The payload or the teleports.
	if not list.is_empty():
		var wide := 0.0
		for e in list:
			wide = maxf(wide, HudKit.width(e[0]))
		var ly := 36.0
		draw_rect(Rect2(4, ly - 2, wide + 10, list.size() * 8 + 4), BACK)
		for e in list:
			if e[2]:
				draw_rect(Rect2(5, ly, 1.5, 7), WHITE)
			HudKit.text(self, Vector2(9, ly), e[0], e[1])
			ly += 8.0


## The cross where the shots go, a gun's own mark, where shells come down.
func _aim() -> void:
	var own_gun: bool = not gun.is_empty() and gun[2]
	if not gun.is_empty():
		var at: Vector2 = gun[0]
		var c := (HudKit.GREEN if aim_kind == AIM_ON else colour) if own_gun else Color(1, 1, 1, 0.75)
		if not own_gun:  # only where it points: a short bar each side
			HudKit.line(self, at + Vector2(-6.5, 0), at + Vector2(-2.5, 0), c)
			HudKit.line(self, at + Vector2(2.5, 0), at + Vector2(6.5, 0), c)
		if gun[1]:  # higher than the picture goes
			HudKit.line(self, at + Vector2(-3.5, -9), at + Vector2(0, -12.5), c)
			HudKit.line(self, at + Vector2(3.5, -9), at + Vector2(0, -12.5), c)
	if land_text != "" and aim != null:  # where the shells come down
		var c := HudKit.GREEN if aim_kind == AIM_ON else colour
		HudKit.corners(self, Rect2(aim - Vector2(5.5, 2.5), Vector2(11, 5)), c)
		HudKit.text(self, aim + Vector2(8, -3.5), land_text, HudKit.GREEN if aim_kind == AIM_ON else WHITE, HudKit.SMALL)
	if aim != null or own_gun:
		var at: Vector2 = gun[0] if own_gun else aim
		var c := Color(1, 1, 1, 0.5) if aim_kind == AIM_NOSE else (HudKit.GREEN if aim_kind == AIM_ON else colour)
		for v in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			HudKit.line(self, at + v * 2.5, at + v * 7.5, c)
		draw_circle(at, 0.6, c, true, -1.0, true)
