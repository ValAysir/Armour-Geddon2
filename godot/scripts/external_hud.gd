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
## the 320 x 200 layout, in the game's small font and the HUD's colour (H).

const FONT := 0x27FCA  # the small font by character code, 6 bytes each (0x12B84)
const BACK := Color(0, 0, 0, 0.42)
const DIM := Color(1, 1, 1, 0.28)
const WHITE := Color(1, 1, 1)
const AMBER := Color(1, 0.72, 0.2)
const RED := Color(1, 0.25, 0.25)
const GREEN := Color(0.3, 1, 0.3)
const RADAR := Rect2(6, 130, 62, 54)
const BARS := Rect2(246, 138, 68, 46)
const EDGE := Rect2(14, 26, 292, 98)  # where the arrow toward a target runs

var exe: AmigaExe
var colour := RED
var dots: Array = []  # [place -1..1, colour]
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
var _font: ImageTexture


func _init() -> void:
	size = Vector2(320, 200)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _make_font() -> void:
	var img := Image.create(96 * 4, 6, false, Image.FORMAT_RGBA8)
	for ch in range(32, 128):
		for r in 6:
			var v := exe.u8(FONT + ch * 6 + r)
			for b in 4:
				if v & (0x80 >> b):
					img.set_pixel((ch - 32) * 4 + b, r, WHITE)
	_font = ImageTexture.create_from_image(img)


## The small printer: 4 pixels a character. Returns where it ended.
func _text(x: float, y: float, s: String, c: Color, shadow := true) -> float:
	if _font == null:
		return x
	for pass_no in ([0, 1] if shadow else [1]):
		var at := x
		for i in s.length():
			var ch := s.unicode_at(i)
			if ch > 32 and ch < 128:
				var src := Rect2((ch - 32) * 4, 0, 4, 6)
				if pass_no == 0:
					draw_texture_rect_region(_font, Rect2(at + 1, y + 1, 4, 6), src, Color(0, 0, 0, 0.7))
				else:
					draw_texture_rect_region(_font, Rect2(at, y, 4, 6), src, c)
			at += 4
	return x + s.length() * 4


func _text_mid(y: float, s: String, c: Color) -> void:
	_text(floorf(160 - s.length() * 2), y, s, c)


func _frame(r: Rect2, c: Color) -> void:
	draw_rect(r, BACK)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), c)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(r.size.x, 1)), c)
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), c)
	draw_rect(Rect2(r.position + Vector2(r.size.x - 1, 0), Vector2(1, r.size.y)), c)


func _outline(r: Rect2, c: Color) -> void:
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), c)
	draw_rect(Rect2(r.position.x, r.end.y - 1, r.size.x, 1), c)
	draw_rect(Rect2(r.position, Vector2(1, r.size.y)), c)
	draw_rect(Rect2(r.end.x - 1, r.position.y, 1, r.size.y), c)


func _draw() -> void:
	if exe == null:
		return
	if _font == null:
		_make_font()
	var line := Color(colour, 0.6)
	# Over the world first.
	for b in boxes:
		var h: float = b[1]
		_outline(Rect2(b[0] - Vector2(h, h), Vector2(h, h) * 2 + Vector2.ONE), b[2])
	if bomb != null:
		var p: Vector2 = bomb
		_outline(Rect2(p - Vector2(5, 3), Vector2(11, 7)), colour)
		draw_rect(Rect2(p, Vector2.ONE), colour)
	if not lead.is_empty():
		var c := GREEN if aim_kind == AIM_ON else AMBER
		var d: Vector2 = lead[0] - lead[1]
		if d.length() > 9.0:
			draw_dashed_line(lead[1] + d.normalized() * 4.0, lead[0] - d.normalized() * 5.0, Color(c, 0.7), 0.75, 2.0)
		draw_arc(lead[0], 5.0, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 2.0)
		draw_arc(lead[0], 5.0, 0.0, TAU, 24, c, 1.0)
	if not diamond.is_empty():
		var at: Vector2 = diamond[0]
		var line_at := PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6), at + Vector2(-6, 0), at + Vector2(0, -6)])
		draw_polyline(line_at, Color(0, 0, 0, 0.6), 2.0)
		draw_polyline(line_at, diamond[1], 1.0)
	var own_gun: bool = not gun.is_empty() and gun[2]
	if not gun.is_empty():
		var at: Vector2 = gun[0].round()
		var c := (GREEN if aim_kind == AIM_ON else colour) if own_gun else Color(1, 1, 1, 0.6)
		if not own_gun:  # only where it points: a short bar each side
			draw_rect(Rect2(at + Vector2(-6, 0), Vector2(4, 1)), c)
			draw_rect(Rect2(at + Vector2(3, 0), Vector2(4, 1)), c)
		if gun[1]:  # higher than the picture goes
			for i in 3:
				draw_rect(Rect2(at + Vector2(-i - 1, i - 12), Vector2.ONE), c)
				draw_rect(Rect2(at + Vector2(i + 1, i - 12), Vector2.ONE), c)
			draw_rect(Rect2(at + Vector2(0, -13), Vector2.ONE), c)
	if land_text != "" and aim != null:  # where the shells come down
		var p: Vector2 = aim.round()
		var c := GREEN if aim_kind == AIM_ON else colour
		_outline(Rect2(p - Vector2(5, 2), Vector2(11, 5)), c)
		_text(p.x + 9, p.y - 2, land_text, GREEN if aim_kind == AIM_ON else WHITE)
	if aim != null or own_gun:
		var at: Vector2 = (gun[0] if own_gun else aim).round()
		var c := Color(1, 1, 1, 0.45) if aim_kind == AIM_NOSE else (GREEN if aim_kind == AIM_ON else colour)
		for part in [Rect2(-7, 0, 5, 1), Rect2(3, 0, 5, 1), Rect2(0, -7, 1, 5), Rect2(0, 3, 1, 5), Rect2(0, 0, 1, 1)]:
			var r := Rect2(at + part.position, part.size)
			if aim_kind != AIM_NOSE:
				draw_rect(Rect2(r.position + Vector2.ONE, r.size), Color(0, 0, 0, 0.6))
			draw_rect(r, c)
	if arrow != null:
		var d: Vector2 = arrow
		var half := EDGE.size / 2
		var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
		var p := EDGE.get_center() + d * k
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([p + d * 6, p - d * 3 + n * 4, p - d * 3 - n * 4]), RED if locked else GREEN)
	# The radar.
	_frame(RADAR, line)
	var mid := RADAR.get_center()
	draw_rect(Rect2(mid.x, RADAR.position.y + 1, 1, RADAR.size.y - 2), Color(colour, 0.18))
	draw_rect(Rect2(RADAR.position.x + 1, mid.y, RADAR.size.x - 2, 1), Color(colour, 0.18))
	for d in dots:
		var p: Vector2 = mid + d[0] * (RADAR.size / 2 - Vector2(2, 2))
		if d.size() > 2 and d[2]:  # port, two players: the other player's blip (Cockpit.PARTNER_BLIP)
			draw_rect(Rect2(p.floor(), Vector2(1, 1)), d[1])
			for o in Cockpit.PARTNER_BLIP[Cockpit.blip_phase()]:
				var q := Rect2(p.floor() + Vector2(o), Vector2(1, 1))
				if RADAR.encloses(q):
					draw_rect(q, d[1])
			continue
		draw_rect(Rect2(p.floor(), Vector2(2, 2)), d[1])
	draw_rect(Rect2(mid.x, mid.y - 2, 1, 4), WHITE)
	draw_rect(Rect2(mid.x - 1, mid.y, 3, 1), WHITE)
	_text(RADAR.position.x + 2, RADAR.position.y + 2, radar_range, colour, false)
	# The dials as bars, the lights over them.
	_frame(BARS, line)
	var y := BARS.position.y + 4
	for b in bars:
		var low: bool = b[1] >= 0.0 and b[1] < b[2]
		var c: Color = AMBER if low else colour
		_text(BARS.position.x + 4, y, b[0], c, false)
		var r := Rect2(BARS.position.x + 24, y, 40, 5)
		draw_rect(r, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * clampf(absf(b[1]), 0, 1)), r.size.y)), AMBER if b[1] < 0.0 else c)
		y += 10
	var x := BARS.position.x + 2
	for l in lights:
		_text(x, BARS.position.y - 8, l[0], l[2] if l[1] else DIM, l[1])
		x += l[0].length() * 4 + 5
	# The weapon and the decoys, along the bottom between the two.
	_text_mid(178, weapon if weapon != "" else "NO WEAPON ARMED", (RED if locked else (AMBER if weapon_out else colour)) if weapon != "" else Color(colour, 0.5))
	_text_mid(170, "LOCKED" if locked else target_text, RED if locked else GREEN)
	if locked:
		_text_mid(162, target_text, GREEN)
	_text(BARS.position.x - 46, BARS.end.y - 6, "FLARES %d" % decoys, colour if decoys > 0 else DIM)
	if waypoint_text != "":
		_text(6, 12, waypoint_text, WHITE)
	if note != "":
		_text_mid(40, note, colour)
	# The payload or the teleports.
	var ly := 40.0
	if not list.is_empty():
		var wide := 0
		for e in list:
			wide = maxi(wide, e[0].length())
		draw_rect(Rect2(4, ly - 3, wide * 4 + 8, list.size() * 7 + 4), BACK)
	for e in list:
		if e[2]:
			draw_rect(Rect2(4, ly - 1, 2, 6), WHITE)
		_text(8, ly, e[0], e[1], false)
		ly += 7
