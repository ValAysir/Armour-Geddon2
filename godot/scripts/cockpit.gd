class_name Cockpit
extends RefCounted
## The cockpit of the 3D view (set up at 0x3382 from a record per vehicle
## state, table 0x3334): a 320x109 window on the world on top
## (view descriptor 0x249DA) and the instrument panel below, taken from one of
## the three cockpit pictures. See FORMATS "Cockpit".

const RECORDS := 0x3334  # long per player state (0-4 ground, 7-10 aircraft)
const PICTURES := {0x21F520: "CPBOT1.SQ3", 0x21F524: "NCP2R6.SQ3", 0x21F528: "CPBOT3.SQ3"}
const WINDOW_H := 109  # 0x249DA: rows 0-108, centre (159, 54)
const CENTRE_Y := 54
## The 3D views' focal length, both ways. The descriptors hold fx = 159 and
## fy (99 full screen, 54 in the cockpit window), and an x-scale word (10220,
## 5546) that 0x1EECE multiplies into the view matrix's x and z rows: x
## keeps 159, y comes out fy x 16384 / scale = 159. So every in-world view
## has square pixels and a focal length of 159: 90 degrees across, 64 high
## full screen, 38 high in the cockpit window. (Checked against the Amiga's
## lift view: the lift's corners land within a pixel.) Until milestone 50
## the port used 99 and 54, drawn 1.75 times closer in.
const FOCAL := 159.0
const ZOOM := 1.0
const VIEW_FOCAL := FOCAL * ZOOM
const PANEL_Y := WINDOW_H
const EYES := 0x1E920  # 3 signed bytes x 4 per state: the eye in the vehicle's axes (0x1E8B8)
const SIN := 0x2508A  # 1024 words per turn, 0x4000 = 1
const COS := 0x2528A
const NEEDLE_COLOUR := 3  # 0xFC03 for the line drawer 0x8018: planes 0 and 1
const NEEDLE_LENGTH := 10

var state := 0
var record := 0
var picture := ""
var pixels := PackedByteArray()  # the arranged 320x200 picture (indices), before any needle
var gauges: Array[Vector2i] = []  # dial centres (+$14, copied to 0x1142F0)
var eye := Vector3i.ZERO  # game axes (x right, y down, z forward)
var values := PackedInt32Array([0, 0, 0, 0])  # the four needles, game angle units (0x800 a turn)
## Radar (0x1D896 / 0x1D8E4, the routine at +$10): its box is the second
## saved rectangle (0x114250), dots inside the box's mask (+$0C, one bit a
## pixel) only.
var radar_at := Vector2i.ZERO
var radar_size := Vector2i.ZERO  # 0x1D8DC / 0x1D8E0: x < w, y < h
var radar_centre := Vector2i.ZERO  # 0x1D8DA / 0x1D8DE
var radar_mask := 0
var radar_stride := 0  # bytes a mask row: 2 x 2^n + 4 (0x1D8E2 = n)
var range_step := RANGE_MIN  # +$AA: I narrows, O widens, K resets (0x20F64..0x20FDA)
var range_at := Vector2i.ZERO  # the range text (+$30, into 0x128A8)
var dots: Array = []  # [x, y, colour] in the box, from radar()
var _exe: AmigaExe
const RANGE_MIN := 11
const RANGE_MAX := 16
const RANGE_TEXT := [".5", " 1", " 2", " 4", " 8", "16"]  # 0x124F6
const RADAR_REACH := 0x400000  # 0x1DA74..0x1DAA6
## Dot colours by record group (0x1DC80: plot routines setting planes 0-3).
const DOT_OURS := 15  # player vehicles 0x10FFCE
const DOT_ENEMY := 9  # computer vehicles 0x110532
const DOT_OUR_SHOT := 2  # 0x110E2E
const DOT_46 := 5  # records 46-50 (0x112922)
const DOT_51 := 6  # records 51-53 (0x112DA0)
const DOT_ENEMY_SHOT := 14  # 0x112026
const DOT_STRUCTURE := 10  # the structures of the 3 x 3 map cells round us (0x1D9C6)
## The lights (0x12600..0x126F2), each a lit and an unlit picture (the third
## list, kept at 0x114280 + 16 x i): E engine (+$0E bit 7), C cloak (bit 6),
## B brake (+$D0), R targeted (bit 1, blinking 4 frames in 8), M missile
## warning (bit 2, 3 in 6), then the beacon (+$0F) and the autopilot (+$1F).
enum { LIGHT_E, LIGHT_C, LIGHT_B, LIGHT_R, LIGHT_M, LIGHT_BEACON, LIGHT_AUTO }
var lights: Array = []  # per light: [lit, unlit], each [src x, src y, w, h, dst x, dst y]
var light_on := [false, false, false, false, false, false, false]
var _blink_r := -1  # 0x12702
var _blink_m := -1  # 0x12704
## Targets (T / Shift+T): what the radar put in its list this frame (0x1138E8..,
## end 0x1CD36): vehicles of the groups with the check flag and structures,
## inside the box, alive, not us. `target` is +$94 (null = none); `cursor`
## the place in the list (0x1D1D4, 0 = the empty first entry 0x1138E4).
var targets: Array = []
var target = null
var cursor := 0
var _blink := 0x1000  # 0x1DB5E: +0x1000 a plot; while negative the target is not drawn
## The sight in the world window (0x1CD3C, drawn at 0x13114): the target box
## where the target is, if inside box_rect (0x1CE94), and the icon (0x13170),
## which moves 4 pixels a frame on each axis toward it, kept inside icon_rect
## (0x1CE9C); when it is on the target the missiles have their lock (0x1CE90).
## Positions are the sprites' top left (the projected point less 7).
const SPRITES := 0x2032CC  # 16x16 one-bit pictures, 32 bytes each
const SPRITE_BOX := 0
const SPRITE_LOCKED := 0x40
const SPRITE_DRIFT := 0x60
const ICON_RESET := Vector2i(0x98, 0x37)  # 0x17162: on selecting a weapon
var box_rect := Rect2i()
var icon_rect := Rect2i()  # x0, y0 .. x1, y1 inclusive, as Rect2i(x0, y0, x1 - x0, y1 - y0)
var icon := Vector2i.ZERO
var icon_sprite := -1  # 0x13176: -1 hidden, SPRITE_DRIFT or SPRITE_LOCKED
var box_at := Vector2i.ZERO  # 0x1316C
var box_shown := false  # 0x13174
var locked := false  # 0x1CE90
## The small screen (the first kept rectangle, redrawn at 0x61BE): +$8C picks
## what it shows: 0 the target (its range and a picture of it), 1 the payload,
## 2 the teleports; under any of them our position. V cycles it.
const SHOW_TARGET := 0
const SHOW_PAYLOAD := 1
const SHOW_TELEPORTS := 2
var display := SHOW_TARGET
var highlight := -1  # 0x16EA8: the payload entry W (Q here) points at
var pod := -1  # 0x16F56: the teleport pod W points at
var screen_rect := Rect2i()
var screen_view := Rect2i()  # the 3D window of the view descriptor at +$24
var screen_focal := 28.0
var list_at := Vector2i.ZERO  # +$36: "PAYLOAD INFO" / "TELEPORTS"
var range_text_at := Vector2i.ZERO  # +$38: "RANGE"
var coords_at := Vector2i.ZERO  # +$3A: our position
var screen_texts: Array[PackedByteArray] = []  # what the small screen prints this frame
## The direction arrows (0x1270A): a 16x16 four-plane picture at +$28 lit on
## the side the target is (0x208C42 + 0x80 n by the table 0x127BE; all lit
## when it is ahead or there is none).
const ARROWS := 0x208C42
const ARROW_PICTURE := {0: 0, 2: 0x80, 4: 0x100, 8: 0x180, 10: 0x200, 12: 0x280, 16: 0x300, 18: 0x380, 20: 0x400}
var arrow_at := Vector2i.ZERO
var arrow := 0  # picture offset
## The compass tape (0x1E098): 32 pixels of the strip at 0x21F52C (96x7, one
## plane), from pixel (-heading & 0x7FE) >> 5, cleared into the third kept
## rectangle; and the heading in degrees (0x12802) and the decoys left
## (0x12852, +$83) printed where the record says (+$3C, +$3F: a position code
## and its two bytes).
const COMPASS := 0x21F52C
var compass_rect := Rect2i()
var compass := 0
var heading_code := PackedByteArray()
var decoy_code := PackedByteArray()
var waypoint_code := PackedByteArray()  # +$42: "WPn" and its distance, over the world (0x13078)
var degrees := 0
var decoys := 0
## Over the world: the waypoint text (with the autopilot on) and the bomb sight.
var waypoint := 0  # +$1F, 0 = none
var waypoint_range := 0
var bomb_point = null  # where the bombs would land, in the window (0x17DCE), or null
## The message channels: counters 0x4C42 / 0x4D26, texts 0x4C44 / 0x4D28,
## positions from the record's +$2C / +$2E (0x4C4A / 0x4D2E).
var message: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
var message_frames := [-1, -1]
var message_at := [Vector2i(0x84, 0x0A), Vector2i(0x70, 0x1D)]
## The pieces of the cockpit over the world window (the list at +$46, blitted
## every frame by 0x1BE5C): canopy and window frames. Indices for the
## window's 320x109 pixels, 0xFF where the world shows through.
var overlay := PackedByteArray()
## The HUD's places from the record's +$5A (0x12C02, 0x12C04, 0x12C66, 0x12DEE):
## the aircraft's height ladder and height figure (screen offsets in a 40-byte
## plane row, -1 = none), the speed figure, and the weapon name's x, y.
var ladder_at := -1
var height_at := -1
var speed_at := -1
var name_at := Vector2i.ZERO
## Set by the world viewer every frame for the HUD (0x13072): the record's
## +$28 speed, its y, the gun elevation +$48, the selected weapon's item (-1
## none or out of rounds) and whether its hardpoint's mask has bit 0 (a
## turret: the sight follows the gun).
var hud_speed := 0
var hud_y := 0
var hud_gun := 0
var hud_item := -1
var hud_turret := false
## The selected weapon's item whatever its rounds (-1 none), for the nose
## camera's sight, which does not test them (0x12C68); and whether that view
## is on show.
var hud_sel_item := -1
var nose_sight := false
## 0xEAA4's ground marks this frame: [x, y, wide, tall] in the overlay's
## pixels (set by the world viewer; see World viewer._ground_dots).
var ground_dots: Array = []
## 0xEA20's stars this frame (World viewer._stars), one pixel of colour 14 each.
var stars: Array = []
## Port: the targeting display (World viewer._auto_target): boxes [centre,
## half size, colour] and the lock diamond [centre, colour]; while it is on
## the game's own box and icon sprites are not drawn.
const BOX_WHITE := Color(1, 1, 1)
const BOX_GREEN := Color(0.3, 1, 0.3)
const BOX_RED := Color(1, 0.25, 0.25)
var modern_targeting := false
var target_boxes: Array = []
var lock_diamond: Array = []
var lead_mark: Array = []  # [place, the sight is on it, the target's place or null]: put the sight here to hit
const LEAD := Color(1, 0.72, 0.2)
var _design := 0
var _overlay_img: Image
var _overlay_pal := PackedColorArray()


func _init(exe: AmigaExe, design: int) -> void:
	_exe = exe
	_design = design
	state = Strategy.state_of(design)
	record = exe.u32(RECORDS + state * 4)
	picture = PICTURES[exe.u32(record + 8)]
	pixels = Sq3.decode(GameFiles.bytes(picture))
	for i in 4:
		gauges.append(Vector2i(exe.s16(record + 0x14 + i * 4), exe.s16(record + 0x16 + i * 4)))
	var e := EYES + state * 3
	eye = Vector3i(_s8(exe.u8(e)) * 4, _s8(exe.u8(e + 1)) * 4, _s8(exe.u8(e + 2)) * 4)
	# After the fixed fields (0x3382..0x346A): block copies within the picture
	# (0x35A0, count-1 then 4 words each: source and destination offsets in a
	# 40-byte plane row, blit size, modulo).
	var a := record + 0x62
	var n := exe.s16(a)
	a += 2
	for i in n + 1 if n >= 0 else 0:
		_copy(exe.u16(a), exe.u16(a + 2), exe.u16(a + 4))
		a += 8
	# Then the rectangles kept for redrawing (0x34E4 into 0x114248): 0 the
	# small screen, 1 the radar, 2 ?, 3-6 the dials.
	a += 2
	var s0 := exe.u16(a)
	var z0 := exe.u16(a + 4)
	screen_rect = Rect2i((s0 % 40) * 8, s0 / 40, (z0 & 63) * 16, z0 >> 6)
	var s2 := exe.u16(a + 16)
	var z2 := exe.u16(a + 20)
	compass_rect = Rect2i((s2 % 40) * 8, s2 / 40, (z2 & 63) * 16, z2 >> 6)
	var radar_off := exe.u16(a + 8)
	radar_at = Vector2i((radar_off % 40) * 8, radar_off / 40)
	radar_mask = exe.u32(record + 0x0C)
	var n2 := exe.s16(a - 2)
	a += (n2 + 1) * 8
	var n3 := exe.s16(a)  # the lights' pictures (0x34D8: source, chip, size, modulo, target)
	a += 2
	for i in (n3 + 1) / 2:
		var pair := []
		for j in 2:
			var b := a + (i * 2 + j) * 10
			var src := exe.u16(b)
			var size := exe.u16(b + 4)
			var dst := exe.u16(b + 8)
			pair.append([(src % 40) * 8, src / 40, (size & 63) * 16, size >> 6, (dst % 40) * 8, dst / 40])
		lights.append(pair)
	list_at = Vector2i(exe.u8(record + 0x36), exe.u8(record + 0x37))
	range_text_at = Vector2i(exe.u8(record + 0x38), exe.u8(record + 0x39))
	coords_at = Vector2i(exe.u8(record + 0x3A), exe.u8(record + 0x3B))
	heading_code = PackedByteArray([exe.u8(record + 0x3C), exe.u8(record + 0x3D), exe.u8(record + 0x3E)])
	decoy_code = PackedByteArray([exe.u8(record + 0x3F), exe.u8(record + 0x40), exe.u8(record + 0x41)])
	waypoint_code = PackedByteArray([exe.u8(record + 0x42), exe.u8(record + 0x43), exe.u8(record + 0x44)])
	arrow_at = Vector2i(exe.s16(record + 0x28), exe.s16(record + 0x2A))
	var r := record + 0x4A
	box_rect = Rect2i(exe.s16(r), exe.s16(r + 2), exe.s16(r + 4) - exe.s16(r), exe.s16(r + 6) - exe.s16(r + 2))
	icon_rect = Rect2i(exe.s16(r + 8), exe.s16(r + 10), exe.s16(r + 12) - exe.s16(r + 8),
		exe.s16(r + 14) - exe.s16(r + 10))
	icon = icon_rect.position + icon_rect.size / 2  # 0x346A
	var d := exe.u32(record + 0x24)  # x min, x max, y min, y max at +8.. of the descriptor
	screen_view = Rect2i(exe.s16(d + 8), exe.s16(d + 4), exe.s16(d + 10) - exe.s16(d + 8) + 1,
		exe.s16(d + 6) - exe.s16(d + 4) + 1)
	screen_focal = exe.s16(d + 18)
	ladder_at = exe.s16(record + 0x5A)
	height_at = exe.s16(record + 0x5C)
	speed_at = exe.s16(record + 0x5E)
	name_at = Vector2i(exe.u8(record + 0x60), exe.u8(record + 0x61))
	message_at = [Vector2i(exe.u8(record + 0x2C), exe.u8(record + 0x2D)),
		Vector2i(exe.u8(record + 0x2E), exe.u8(record + 0x2F))]
	overlay = _overlay(exe.u32(record + 0x46))
	var w3 := exe.u16(record + 0x30)
	range_at = Vector2i(w3 >> 8, w3 & 0xFF)
	if exe.u32(record + 0x10) == 0x1D896:
		radar_centre = Vector2i(0x30, 0x25)
		radar_size = Vector2i(0x54, 0x4A)
		radar_stride = 2 * 4 + 4
	else:
		radar_centre = Vector2i(0x20, 0x1E)
		radar_size = Vector2i(0x3F, 0x3C)
		radar_stride = 2 * 2 + 4


## 0x1BE5C: a count, then per piece a flag word (0: a plain rectangle,
## else masked), a long of plane bits (bit 16 + p: plane p comes from data,
## else bit p fills it with ones or zeros), the width in bytes, the screen
## offset (40-byte rows), the size of one plane's data, the blit size, then
## the mask (masked pieces) and the planes with data. Planes 0-3 are written
## where the mask is set; plane 4 is left as it was, and the sky and ground
## (colours 9 and 8) have it clear, so the pieces show in colours 0-15.
func _overlay(a: int) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(320 * WINDOW_H)
	buf.fill(0xFF)
	var n := _exe.s16(a)
	a += 2
	for i in maxi(n, 0):
		var masked := _exe.u16(a) != 0
		var planes := _exe.u32(a + 2)
		var w := _exe.u16(a + 6)
		var off := _exe.u16(a + 8)
		var size := _exe.u16(a + 10)
		var h := _exe.u16(a + 12) >> 6
		a += 14
		var mask := -1
		if masked:
			mask = a
			a += size
		var data := [-1, -1, -1, -1]
		for p in 4:
			if planes & (1 << (16 + p)):
				data[p] = a
				a += size
		var x0 := (off % 40) * 8
		var y0 := off / 40
		for r in h:
			for c in w * 8:
				var byte := r * w + (c >> 3)
				var bit := 0x80 >> (c & 7)
				if mask >= 0 and (_exe.u8(mask + byte) & bit) == 0:
					continue
				var v := 0
				for p in 4:
					var on: bool = (_exe.u8(data[p] + byte) & bit) != 0 if data[p] >= 0 else (planes & (1 << p)) != 0
					if on:
						v |= 1 << p
				var x := x0 + c
				var y := y0 + r
				if x < 320 and y < WINDOW_H:
					buf[y * 320 + x] = v
	return buf


static func _s8(v: int) -> int:
	return v - 256 if v > 127 else v


## One blit from offset src to offset dst (bytes in a 40-byte plane row), size
## (h << 6) | words.
func _copy(src: int, dst: int, size: int) -> void:
	var w := (size & 63) * 16
	var h := size >> 6
	var sx := (src % 40) * 8
	var sy := src / 40
	var dx := (dst % 40) * 8
	var dy := dst / 40
	for r in h:
		for c in w:
			pixels[(dy + r) * 320 + dx + c] = pixels[(sy + r) * 320 + sx + c]


## The needle angles from the vehicle (the cockpit update 0x12508 redraws a
## dial when its value changed, 0x1FCA2..0x1FD5C; 0x1BD56..0x1BE12 draw):
## 1 throttle (+$C0 / 2; states 4 and up x2 less 0x200), 2 fuel (0..0x400, less
## 0x200), 3 shield charge rate (+$C6 x 21 / 2, less 0x200), 4 shields
## (+$C4 / 16, less 0x200).
func set_values(throttle: int, fuel: int, power: int, shields: int) -> void:
	var t := throttle >> 1
	values[0] = t if state < 4 else t * 2 - 0x200
	values[1] = mini(fuel, 0x400) - 0x200
	values[2] = (power * 21 >> 1) - 0x200
	values[3] = (shields >> 4) - 0x200


## Starts a radar frame (0x1D91C): the dots and the target list are made anew.
func radar_begin() -> void:
	dots.clear()
	targets = [null]


## 0x1DA6A for one thing at (x, z): relative to us, shifted down by the range
## (+$AA + 1), turned into our axes (right and forward rows of +$54). Inside
## the box it goes on the target list if `listed` (0x1DB04), then blinks if it
## is the target, and is drawn if inside the box's mask. Returns whether it
## was inside the box (structures become known then, 0x1DAE2).
func plot(dx: int, dz: int, right: Vector3, fwd: Vector3, colour: int, thing = null, listed := false) -> bool:
	if absi(dx) >= RADAR_REACH or absi(dz) >= RADAR_REACH:
		return false
	dx >>= range_step + 1
	dz >>= range_step + 1
	var px := floori(dx * right.x + dz * right.z) + radar_centre.x
	var py := -floori(dx * fwd.x + dz * fwd.z) + radar_centre.y
	if px < 0 or px > radar_size.x or py < 0 or py >= radar_size.y:
		return false
	if listed:
		targets.append(thing)
	_blink = ((_blink + 0x1000) & 0xFFFF)
	if _blink >= 0x8000 and thing != null and thing == target:
		return true
	var bit := _exe.u8(radar_mask + py * radar_stride + (px >> 3)) & (0x80 >> (px & 7))
	if bit != 0:
		dots.append([radar_at.x + px, radar_at.y + py, colour])
	return true


## T (0x20E68 -> 0x20E82, in the cockpit view): the next entry of the radar's
## list that is a vehicle (or, with Shift, a structure). Past the end the
## cursor goes back to the empty first entry: no target. Coming round to
## where it started changes nothing. `is_vehicle` tells the two apart.
func next_target(ground: bool, is_vehicle: Callable) -> void:
	var start := cursor
	var c := cursor
	while true:
		c += 1
		if c >= targets.size():
			cursor = 0
			target = null
			return
		if c == start:
			return
		if is_vehicle.call(targets[c]) != ground:
			cursor = c
			target = targets[c]
			return


## One frame of the sight (0x1CD48..0x1CE88). `at` is where the target
## projects in the window (sprite top left), or null without a target.
func sight(at) -> void:
	box_shown = false
	icon_sprite = -1
	locked = false
	if at == null:
		return
	var t: Vector2i = at
	if t.x >= box_rect.position.x and t.x <= box_rect.end.x and t.y >= box_rect.position.y \
			and t.y <= box_rect.end.y:
		box_shown = true
		box_at = t
	icon.x = _towards(icon.x, t.x, icon_rect.position.x, icon_rect.end.x)
	icon.y = _towards(icon.y, t.y, icon_rect.position.y, icon_rect.end.y)
	icon_sprite = SPRITE_DRIFT
	if icon == t:
		icon_sprite = SPRITE_LOCKED
		locked = true


static func _towards(v: int, to: int, lo: int, hi: int) -> int:
	if v >= to:
		v = maxi(v - 4, lo)
		return to if v < to else v
	v = mini(v + 4, hi)
	return to if v > to else v


## The sight's sprites over the world window, colour 15 in planes 0-3
## (0x1E1C8); over the sky and ground (colours 9 and 8, plane 4 clear) that is
## colour 15. The cockpit pieces go under them.
## The waypoint text (0x13078: "WPn", "VWPn" for a vehicle followed, and the
## range >> 7, dashes from 0xFDE8) and the bomb sight are drawn in the same way.
func sight_image(pal: PackedColorArray, text: GameText, in_cockpit := true) -> Image:
	if pal != _overlay_pal:
		_overlay_pal = pal
		_overlay_img = Image.create(320, WINDOW_H, false, Image.FORMAT_RGBA8)
		for y in WINDOW_H:
			for x in 320:
				var v := overlay[y * 320 + x]
				if v != 0xFF:
					_overlay_img.set_pixel(x, y, pal[v])
	var img: Image
	var c: Color = hud_colour if hud_colour != null else pal[15]
	if in_cockpit:
		# The HUD goes on first and the cockpit pieces over it (0x13072, then
		# 0x1BE5C at 0x130FA): the canopy frame hides what lies under it.
		img = Image.create(320, WINDOW_H, false, Image.FORMAT_RGBA8)
		_dots(img, pal)
		_hud(img, c, text)
		_targeting(img)
		img.blend_rect(_overlay_img, Rect2i(0, 0, 320, WINDOW_H), Vector2i.ZERO)
		if bomb_point != null:
			_bomb_sight(img, bomb_point, c, pal[31])
		else:
			if box_shown and not modern_targeting:
				_sprite(img, SPRITE_BOX, box_at, c)
			if icon_sprite >= 0 and not modern_targeting:
				_sprite(img, icon_sprite, icon, c)
	else:
		# The outside views are full screen: their texts reach row 194.
		img = Image.create(320, 200, false, Image.FORMAT_RGBA8)
		_dots(img, pal)
		if nose_sight:
			_nose_sight(img)
	var texts: Array[PackedByteArray] = []
	if in_cockpit and waypoint != 0:
		var t := PackedByteArray(waypoint_code)
		var n := absi(waypoint)
		t.append_array([0x1E, 0xFF, 0x01 if n < 6 else 0x56, 0x57, 0x50, (0x30 if n < 6 else 0x2B) + n, 0x0C])
		if waypoint_range > 0xFDE8:
			t.append_array(" - - ".to_ascii_buffer())
		else:
			t.append_array([0x1F, 0x1B, 0x05, 0x30, (waypoint_range >> 8) & 0xFF, waypoint_range & 0xFF])
		texts.append(t)
	# The two message channels (0x4E5C / 0x4E4A, printed while their counters
	# run): the vehicle's own messages and the game's.
	for k in 2:
		if message_frames[k] >= 0 and not message[k].is_empty():
			# The channel's header (0x4C49 / 0x4D2D: 0x1C x y, 0x1E 0xFF), set per
			# cockpit (0x33C8) or for the full screen (0x131B8), then the text with
			# its own indent codes.
			var at: Vector2i = message_at[k] if in_cockpit else [Vector2i(0x84, 1), Vector2i(0x70, 0x1D)][k]
			var t := PackedByteArray([0x1C, at.x, at.y, 0x1E, 0xFF])
			t.append_array(message[k])
			texts.append(t)
	if not texts.is_empty() or not extra_texts.is_empty() or not small_texts.is_empty():
		var buf := PackedByteArray()
		buf.resize(320 * 200)
		buf.fill(0xEF)  # untouched: see-through; text: (0xEF & 16) | 15 = 15
		text.eight = false
		text.big = true  # the big printer (0x53E6)
		for t in extra_texts:
			text.draw(buf, t)
		text.big = false
		for t in small_texts:
			text.draw(buf, t)
		for t in texts:
			text.draw(buf, t)
		for y in img.get_height():
			for x in 320:
				var v := buf[y * 320 + x]
				if v != 0xEF:
					# The outside views set colour 15 to white (0x13274: 0xFFF
					# into the copper's 0x2030CA); the cockpit keeps the HUD's.
					img.set_pixel(x, y, Color(1, 1, 1) if not in_cockpit and v & 15 == 15 else pal[v & 15])
	return img


## Game texts for the big printer (0x53E6) over the world (the tower watch's
## name, the outside views' names).
var extra_texts: Array[PackedByteArray] = []
## Game texts for the small printer (0x4E6C) over the world (the outside
## views' VELOCITY line).
var small_texts: Array[PackedByteArray] = []


const SIGHTS := 0x12CD4  # 15 longs: the sight pictures by item +$1C
const DIGITS := 0x280EA  # the small font from "0", 6 bytes a character


## 0x13072, the cockpit view's HUD, every frame: the speed (0x12C06), the
## aircraft's height ladder and height (0x12A24, when the record's +$5A is not
## -1), then the weapon's name and its sight (0x12C96). All in colour 15
## (OR into planes 0-3) like the sight's sprites.
func _hud(img: Image, c: Color, text: GameText) -> void:
	var buf := PackedByteArray()
	buf.resize(320 * WINDOW_H)
	if speed_at >= 0:
		_speed_figure(buf)
	if ladder_at >= 0:
		_ladder(buf)
		_height_figure(buf)
	# 0x12C96: with a weapon selected that has rounds, its name (the small
	# printer at the record's +$60) and the sight picture its item's +$1C
	# picks (none if negative); otherwise the vehicle's own picture
	# (0x12D10, by the design: the cross). Turret weapons (mask bit 0) move
	# the picture down by half the gun elevation.
	var pic := -1
	var dy := 0
	if hud_item >= 0:
		var item_addr := Fuel.DESIGNS + hud_item * Fuel.DESIGN_SIZE
		pic = _exe.s16(item_addr + 0x1C)
		if hud_turret:
			dy = hud_gun >> 1
	else:
		pic = _design
	if pic >= 0 and pic < 15:
		_sight_picture(buf, _exe.u32(SIGHTS + pic * 4), 0x26 + dy)
	for i in buf.size():
		if buf[i] != 0:
			img.set_pixel(i % 320, i / 320, c)
	if hud_item >= 0:
		var t := PackedByteArray([0x1C, name_at.x, name_at.y, 0x1E, 0xFF])
		var a := Fuel.DESIGNS + hud_item * Fuel.DESIGN_SIZE
		var n := a + _exe.s16(a) + 1
		while _exe.u8(n) != 0:
			t.append(_exe.u8(n))
			n += 1
		var tb := PackedByteArray()
		tb.resize(320 * 200)
		tb.fill(0xEF)
		text.eight = false
		text.big = false
		text.draw(tb, t)
		for y in WINDOW_H:
			for x in 320:
				if tb[y * 320 + x] != 0xEF:
					img.set_pixel(x, y, c)
	if hud_note_frames >= 0 and hud_note != "":
		_hud_note(img, c, text)


## Port: the HUD message in the small printer, centred, one text row (10
## pixels) above the weapon's name; it blinks off for its last few frames.
func _hud_note(img: Image, c: Color, text: GameText) -> void:
	if hud_note_frames < 8 and (hud_note_frames & 2) != 0:
		return
	var row := clampi(name_at.y - 10, 0, WINDOW_H - 8)
	var t := PackedByteArray([0x1C, 0, row, 0x1E, 0xFF])
	t.append_array(hud_note.to_ascii_buffer())
	var tb := PackedByteArray()
	tb.resize(320 * 200)
	tb.fill(0xEF)
	text.eight = false
	text.big = false
	text.draw(tb, t)
	var lo := 320
	var hi := -1
	for y in range(row, mini(row + 10, WINDOW_H)):
		for x in 320:
			if tb[y * 320 + x] != 0xEF:
				lo = mini(lo, x)
				hi = maxi(hi, x)
	if hi < 0:
		return
	var dx := (320 - (hi - lo + 1)) / 2 - lo
	for y in range(row, mini(row + 10, WINDOW_H)):
		for x in range(lo, hi + 1):
			if tb[y * 320 + x] != 0xEF and x + dx >= 0 and x + dx < 320:
				img.set_pixel(x + dx, y, c)


## Port: the targeting display's boxes and diamond, over the world and under
## the cockpit pieces.
func _targeting(img: Image) -> void:
	for b in target_boxes:
		var c: Vector2i = b[0]
		var h: int = b[1]
		_rect_outline(img, Rect2i(c.x - h, c.y - h, h * 2, h * 2), b[2])
	if not lead_mark.is_empty():
		var at: Vector2i = lead_mark[0]
		var col: Color = BOX_GREEN if lead_mark[1] else LEAD
		if lead_mark[2] != null:  # dots from the target to it
			var d := Vector2(at - lead_mark[2])
			for i in range(6, int(d.length()) - 4, 3):
				_dot(img, lead_mark[2] + Vector2i((d.normalized() * i).round()), col)
		for p in LEAD_RING:
			_dot(img, at + p, col)
			_dot(img, at + Vector2i(-p.y, p.x), col)
			_dot(img, at - p, col)
			_dot(img, at + Vector2i(p.y, -p.x), col)
	if not lock_diamond.is_empty():
		var c: Vector2i = lock_diamond[0]
		var col: Color = lock_diamond[1]
		var r := 6
		for i in r + 1:
			for p in [Vector2i(c.x - r + i, c.y - i), Vector2i(c.x + r - i, c.y - i),
					Vector2i(c.x - r + i, c.y + i), Vector2i(c.x + r - i, c.y + i)]:
				if p.x >= 0 and p.x < 320 and p.y >= 0 and p.y < img.get_height():
					img.set_pixel(p.x, p.y, col)


const LEAD_RING := [Vector2i(4, -1), Vector2i(4, 0), Vector2i(4, 1), Vector2i(3, 2), Vector2i(3, 3), Vector2i(2, 3)]


func _dot(img: Image, p: Vector2i, col: Color) -> void:
	if p.x >= 0 and p.x < 320 and p.y >= 0 and p.y < img.get_height():
		img.set_pixel(p.x, p.y, col)


func _rect_outline(img: Image, r: Rect2i, col: Color) -> void:
	for x in range(r.position.x, r.end.x + 1):
		for y in [r.position.y, r.end.y]:
			if x >= 0 and x < 320 and y >= 0 and y < img.get_height():
				img.set_pixel(x, y, col)
	for y in range(r.position.y, r.end.y + 1):
		for x in [r.position.x, r.end.x]:
			if x >= 0 and x < 320 and y >= 0 and y < img.get_height():
				img.set_pixel(x, y, col)


## 0xEAA4's marks: each EORs plane 2 of the ground (colour 8) to colour 12.
## The port cannot EOR the world it does not draw itself, so it puts colour
## 12 there (a mark over the sky or an object would differ).
func _dots(img: Image, pal: PackedColorArray) -> void:
	for st in stars:
		if st.y < img.get_height():
			img.set_pixel(st.x, st.y, pal[14])
	for d in ground_dots:
		for yy in d[3]:
			for xx in d[2]:
				var x: int = d[0] + xx
				var y: int = d[1] + yy
				if x >= 0 and x < 320 and y >= 0 and y < img.get_height():
					img.set_pixel(x, y, pal[12])


## 0x12D10: a 32x32 one-bit picture (4 bytes a row) ORed in at byte column
## 0x12 (x 144) from row `top`, rows above the window cut off.
func _sight_picture(buf: PackedByteArray, a: int, top: int, h: int = WINDOW_H) -> void:
	for r in 32:
		var y := top + r
		if y < 0 or y >= h:
			continue
		var bits := _exe.u32(a + r * 4)
		for b in 32:
			if bits & (1 << (31 - b)):
				buf[y * 320 + 144 + b] = 1


## 0x12B70 / 0x12B7A: a digit from the small font in one half of a byte
## (high = left, low = right), 5 rows, at the screen offset `off`.
func _nibble_digit(buf: PackedByteArray, off: int, high: bool, d: int) -> void:
	var g := DIGITS + d * 6  # "0" + d; the ladder passes "." as -2
	var x0 := (off % 40) * 8
	var y0 := off / 40
	for r in 5:
		var v := _exe.u8(g + r) & (0xF0 if high else 0x0F)
		for b in 8:
			if v & (0x80 >> b):
				var y := y0 + r
				var x := x0 + b
				if y >= 0 and y < WINDOW_H and x < 320:
					buf[y * 320 + x] = 1


## 0x12C06: the speed (0x128D0 = record +$28 x 0x2BF2 >> 16, 0x1FD5E) as four
## digits; going backwards adds a dash (0x0E two rows down in the byte to the
## left) and shows the size.
func _speed_figure(buf: PackedByteArray) -> void:
	var v := (hud_speed * 0x2BF2) >> 16
	if v < 0:
		var o := speed_at + 0x4F
		for b in 8:
			if 0x0E & (0x80 >> b):
				buf[(o / 40) * 320 + (o % 40) * 8 + b] = 1
		v = -v
	_nibble_digit(buf, speed_at, true, v / 1000)
	v %= 1000
	_nibble_digit(buf, speed_at, false, v / 100)
	v %= 100
	_nibble_digit(buf, speed_at + 1, true, v / 10)
	_nibble_digit(buf, speed_at + 1, false, v % 10)


## 0x12C68, the nose camera's (view 0xB) sight, every frame before its
## texts (0x13310): the same pictures as the cockpit's, at row 0x53 of the
## full screen (centred on row 99). A selected weapon's item +$1C picks it
## (none if negative) whatever its rounds, a turret's moving with the gun;
## with none selected, the vehicle's own (the cross). Colour 15, white in the
## outside views.
func _nose_sight(img: Image) -> void:
	var buf := PackedByteArray()
	buf.resize(320 * 200)
	var pic := _design
	var dy := 0
	if hud_sel_item >= 0:
		pic = _exe.s16(Fuel.DESIGNS + hud_sel_item * Fuel.DESIGN_SIZE + 0x1C)
		if hud_turret:
			dy = hud_gun >> 1
	if pic < 0 or pic >= 15:
		return
	_sight_picture(buf, _exe.u32(SIGHTS + pic * 4), 0x53 + dy, 200)
	for i in buf.size():
		if buf[i] != 0:
			img.set_pixel(i % 320, i / 320, Color(1, 1, 1))


## 0x12A24, the aircraft's height ladder at the record's +$5A (a screen
## offset): a pointer (0xE0E0) on its 24th row two bytes in, and a tape of 13
## marks four rows apart from the pattern 0x12A00 (short 0x3800, middle 0x3C00,
## long 0x3E00, read backwards), scrolled by v = ((-y + 0x1350) << 4) / 0xCE4:
## v & 3 rows down, (v & 0xC) / 4 marks along. Each long mark is labelled two
## rows up and a byte right with a "dd.d" figure in 4-pixel halves of bytes
## (0x12B84 / 0x12B88: the small font by character), starting at the hundreds,
## tens and units of v / 16 and counting down by one at each long mark; no
## label once the figure has gone below 0.
func _ladder(buf: PackedByteArray) -> void:
	_or_word(buf, ladder_at + 0x3C2, 0xE0E0)
	var v := (((-hud_y + 0x1350) << 4) / 0xCE4) & 0xFFFF
	if v >= 0x8000:
		v -= 0x10000
	var whole := (v >> 4) & 0xFFFF
	var fig := PackedByteArray([0x30 + (whole / 100) % 256, 0x30 + (whole % 100) / 10, 0x30 + whole % 10])
	var a1 := 0x12A16 + ((v & 0xC) >> 1)
	var off := ladder_at + (v & 3) * 40
	for i in 13:
		a1 -= 2
		var d2 := _exe.u16(a1)
		_or_word(buf, off, d2)
		if d2 == 0x3E00 and fig[0] >= 0x30:
			var o := off - 0x4F
			_char_nibble(buf, o, true, fig[0])
			_char_nibble(buf, o, false, fig[1])
			_char_nibble(buf, o + 1, true, 0x2E)
			_char_nibble(buf, o + 1, false, fig[2])
			# 0x12AEE: one down, borrowing through the tens and hundreds.
			fig[2] -= 1
			if fig[2] < 0x30:
				fig[2] = 0x39
				fig[1] -= 1
				if fig[1] < 0x30:
					fig[1] = 0x39
					fig[0] -= 1
		off += 0xA0


## A word ORed into the screen at byte offset `off` (colour 15 in the port's
## one-layer buffer).
func _or_word(buf: PackedByteArray, off: int, w: int) -> void:
	var x0 := (off % 40) * 8
	var y := off / 40
	if y < 0 or y >= WINDOW_H:
		return
	for b in 16:
		if w & (0x8000 >> b) and x0 + b < 320:
			buf[y * 320 + x0 + b] = 1


## 0x12B84 / 0x12B88: a character of the small font by its code (0x27FCA +
## code x 6) in one half of a byte.
func _char_nibble(buf: PackedByteArray, off: int, high: bool, ch: int) -> void:
	_nibble_digit(buf, off, high, ch - 0x30)


## 0x12B14: the height, -y / 33 (0 below the ground), as five digits.
## The ladder before it (0x12A24, a tape of marks and figures at +$5A) is
## not drawn by the port yet.
func _height_figure(buf: PackedByteArray) -> void:
	var v := maxi(-hud_y, 0) / 33
	v &= 0xFFFF
	_nibble_digit(buf, height_at, true, v / 10000)
	v %= 10000
	_nibble_digit(buf, height_at, false, v / 1000)
	v %= 1000
	_nibble_digit(buf, height_at + 1, true, v / 100)
	v %= 100
	_nibble_digit(buf, height_at + 1, false, v / 10)
	_nibble_digit(buf, height_at + 2, true, v % 10)


## Shows `text` in channel k (0 the vehicle's, 40 frames; 1 the game's, 20).
var hud_colour = null  # H (0x208A6): the HUD's colour, 0x219BC as a 12-bit colour


## Port: a HUD message (kills, missiles' outcomes), centred in the window
## above the weapon's name in the HUD colour, for `frames` game frames.
var hud_note := ""
var hud_note_frames := -1


func note(text: String, frames: int) -> void:
	hud_note = text
	hud_note_frames = frames


func say(k: int, text: PackedByteArray, frames: int) -> void:
	message[k] = text
	message_frames[k] = frames


## The text of channel k as plain characters (for the tests and the port's
## status line): codes dropped.
func message_text(k: int) -> String:
	var s := ""
	var i := 0
	var m := message[k]
	while i < m.size():
		var c := m[i]
		if c == 0x0D or c == 0x1E:
			i += 2
			continue
		if c == 0x1B or c == 0x1D:
			s += str((m[i + 3] << 8) | m[i + 4]) if i + 4 < m.size() else ""
			i += 5
			continue
		if c >= 0x20:
			s += char(c)
		i += 1
	return s.strip_edges()


## Once a game frame: the channels' counters (0x13046).
func tick_messages() -> void:
	for k in 2:
		if message_frames[k] >= 0:
			message_frames[k] -= 1
	if hud_note_frames >= 0:
		hud_note_frames -= 1


## 0x17DCE: a line (colour 31, clipped to the box rectangle) from (159, 55) to
## where the bombs would land, and there the box (below the middle row) or the
## diamond (above it), drawn only if it fits inside the box rectangle.
func _bomb_sight(img: Image, at: Vector2i, c: Color, line: Color) -> void:
	var from := Vector2(0x9F, 0x37)
	var to := Vector2(at)
	var steps := int(maxf(absf(to.x - from.x), absf(to.y - from.y)))
	var r := box_rect
	for i in mini(steps, 4000) + 1:
		var p := from.lerp(to, float(i) / maxf(steps, 1))
		var x := roundi(p.x)
		var y := roundi(p.y)
		if x >= r.position.x and x <= r.end.x and y >= r.position.y and y <= r.end.y and y < WINDOW_H:
			img.set_pixel(x, y, line)  # 0x8018 with 0xFFFF: all five planes
	if at.x + 8 <= r.end.x and at.y + 8 <= r.end.y and at.x - 8 >= r.position.x and at.y - 7 >= r.position.y:
		_sprite(img, SPRITE_LOCKED if at.y < 0x37 else SPRITE_BOX, Vector2i(at.x - 8, at.y - 7), c)


func _sprite(img: Image, which: int, at: Vector2i, c: Color) -> void:
	for r in 16:
		var bits := _exe.u16(SPRITES + which + r * 2)
		for b in 16:
			if bits & (0x8000 >> b):
				var x := at.x + b
				var y := at.y + r
				if x >= 0 and x < 320 and y >= 0 and y < WINDOW_H:
					img.set_pixel(x, y, c)


## One cockpit frame of the lights: the steady ones from the flags, the two
## warnings blinking while their bit is set.
func tick_lights(engine: bool, cloaked: bool, brake: bool, targeted: bool, warned: bool,
		beacon: bool, autopilot: bool) -> void:
	light_on[LIGHT_E] = engine
	light_on[LIGHT_C] = cloaked
	light_on[LIGHT_B] = brake
	light_on[LIGHT_BEACON] = beacon
	light_on[LIGHT_AUTO] = autopilot
	var d := _blink_r
	if d < 0 and targeted:
		d = 7
	if d >= 0:
		light_on[LIGHT_R] = d >= 4
		_blink_r = d - 1
	d = _blink_m
	if d < 0 and warned:
		d = 5
	if d >= 0:
		light_on[LIGHT_M] = d >= 3
		_blink_m = d - 1


## The panel (rows 109-199) with the needles, radar and range, as an image in `pal`.
## `night` / `night_rows`: the night sight's panel colours (table 0x3916) for
## the screen lines above `night_rows` (0x219B6), the rest in `pal`.
func panel_image(pal: PackedColorArray, text: GameText, night := PackedColorArray(), night_rows := 0) -> Image:
	var full := pixels.duplicate()
	for i in lights.size():  # 0x354C: four planes from the lit or unlit picture
		var l: Array = lights[i][0 if light_on[i] else 1]
		for r in l[3]:
			for c in l[2]:
				var t: int = (l[5] + r) * 320 + l[4] + c
				full[t] = (full[t] & 16) | (pixels[(l[1] + r) * 320 + l[0] + c] & 15)
	for d in dots:  # planes 0-3 only
		var i: int = d[1] * 320 + d[0]
		full[i] = (full[i] & 16) | d[2]
	# Compass tape: the background back, then the strip's set bits cleared.
	for y in compass_rect.size.y:
		for x in compass_rect.size.x:
			var sx := compass + x
			var byte := _exe.u8(COMPASS + y * 12 + (sx >> 3))
			if byte & (0x80 >> (sx & 7)):
				var i := (compass_rect.position.y + y) * 320 + compass_rect.position.x + x
				full[i] = full[i] & 16
	# Arrows: four planes where the picture is not 0.
	for y in 16:
		for x in 16:
			var c := 0
			for pl in 4:
				if _exe.u16(ARROWS + arrow + pl * 0x20 + y * 2) & (0x8000 >> x):
					c |= 1 << pl
			if c != 0:
				var i := (arrow_at.y + y) * 320 + arrow_at.x + x
				full[i] = (full[i] & 16) | c
	text.big = false
	text.eight = false
	var hd := PackedByteArray(heading_code)
	hd.append_array([0x1E, 0x0F, 0x1B, 0x03, 0x30, degrees >> 8, degrees & 0xFF])
	text.draw(full, hd)
	var dc := PackedByteArray(decoy_code)
	dc.append_array([0x1E, 0x0F, 0x1B, 0x02, 0x30, 0, decoys & 0xFF])
	text.draw(full, dc)
	for t in screen_texts:
		text.draw(full, t)
	text.at(range_at.x, range_at.y)
	var t := PackedByteArray([0x1E, 0xFF])
	t.append_array((RANGE_TEXT[range_step - RANGE_MIN] + "KM").to_ascii_buffer())
	text.draw(full, t)
	var buf := full.slice(PANEL_Y * 320)
	for i in 4:
		_needle(buf, gauges[i], values[i])
	var img := Image.create(320, 200 - PANEL_Y, false, Image.FORMAT_RGB8)
	var data := PackedByteArray()
	data.resize(buf.size() * 3)
	var split := 0 if night.is_empty() else clampi(night_rows - PANEL_Y, 0, 200 - PANEL_Y) * 320
	for i in buf.size():
		var c: Color = night[buf[i] & 31] if i < split else pal[buf[i] & 31]
		data[i * 3] = c.r8
		data[i * 3 + 1] = c.g8
		data[i * 3 + 2] = c.b8
	img.set_data(320, 200 - PANEL_Y, false, Image.FORMAT_RGB8, data)
	return img


## 0x1BDD2: a line of NEEDLE_LENGTH from the dial's centre, angle 0 up and
## growing clockwise (x + sin x 10, y - cos x 10).
func _needle(buf: PackedByteArray, at: Vector2i, angle: int) -> void:
	var a := angle & 0x7FE  # a byte offset into the tables: 0x800 a turn
	var dx := (_exe.s16(SIN + a) * NEEDLE_LENGTH * 4) >> 16
	var dy := (_exe.s16(COS + a) * -NEEDLE_LENGTH * 4) >> 16
	var steps := maxi(absi(dx), absi(dy))
	for s in steps + 1:
		var x := at.x + (dx * s / steps if steps > 0 else 0)
		var y := at.y + (dy * s / steps if steps > 0 else 0) - PANEL_Y
		if x >= 0 and x < 320 and y >= 0 and y < 200 - PANEL_Y:
			buf[y * 320 + x] = NEEDLE_COLOUR
