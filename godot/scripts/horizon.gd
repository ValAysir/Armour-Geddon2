class_name Horizon
extends RefCounted
## The sky and the ground behind the 3D world (0x6BE, every frame before the
## world is drawn). See FORMATS "The horizon".
##
## Two points 5000 ahead of the camera and 9000 to either side, turned by
## the camera's heading only (the matrix at 0x6AA, rebuilt with each camera,
## 0x1EE7E), are put at -(camera y >> 9) - 0x39 below the eye: on the ground
## the line is 57 units above the eye, and it sinks by 1 for every 512 the
## camera climbs. They are turned into the view (0x7840) and projected
## (0x958: z at least 100). The order of the two on the screen picks one of
## four fill tables (0x8A0..0x8B8: bottom rows, right of the line, left of the
## line, top rows; 0xFFFF sky, 0 ground); the line is clipped to the window
## (0x8C0..0x932) and the window filled from its last row up: the bottom
## rows, a band of rows where the line crosses (a 16.16 step per row, 0xB12),
## then the top rows (0xA20). The fill writes plane 0 only; plane 1 and 2 are
## cleared and plane 3 set, so the sky is colour 9 and the ground colour 8.
## When the two points project to the same place nothing is written and the
## window keeps what it had.

const SIN_TABLE := 0x2508A
const COS_TABLE := 0x2528A
const SKY := 9
const GROUND := 8
const TABLES := {  # 0x8A0..0x8B8: [bottom, right of the line, left of it, top]; true = sky
	0x8A0: [true, true, false, false],
	0x8A8: [false, false, true, true],
	0x8B0: [true, false, true, false],
	0x8B8: [false, true, false, true],
}

var image: Image
var texture: ImageTexture
var cx := 159
var cy := 99
var width := 320
var height := 200
## The last frame's result, for the tests: the fill table, the projected
## points, and the rows [bottom, band, top].
var table := 0
var points := [0, 0, 0, 0]
var rows := [0, 0, 0]
var _exe: AmigaExe


func _init(exe: AmigaExe, w: int, h: int, centre_x: int, centre_y: int) -> void:
	_exe = exe
	width = w
	height = h
	cx = centre_x
	cy = centre_y
	image = Image.create(w, h, false, Image.FORMAT_RGB8)
	texture = ImageTexture.create_from_image(image)


static func _word(v: int) -> int:
	v &= 0xFFFF
	return v - 0x10000 if v >= 0x8000 else v


static func _s32(v: int) -> int:
	v &= 0xFFFFFFFF
	return v - 0x100000000 if v >= 0x80000000 else v


## divs.w: on overflow the register keeps its value (the low word is used).
static func _divs(n: int, d: int) -> Array:
	d = _word(d)
	if d == 0:
		return [_word(n), true]
	var q := absi(n) / absi(d)
	if (n < 0) != (d < 0):
		q = -q
	if q < -0x8000 or q > 0x7FFF:
		return [_word(n), true]
	return [q, false]


## One frame. basis: the camera's basis in Godot axes; cam_y: the camera's
## game y (negative is up); focal: the view's focal length in pixels.
func update(basis: Basis, cam_y: int, focal: float, sky: Color, ground: Color) -> void:
	# The view matrix rows (game axes: x right, y down, z ahead), 0x4000 = 1.
	var gr := Vector3(basis.x.x, -basis.x.y, -basis.x.z)
	var gd := Vector3(-basis.y.x, basis.y.y, basis.y.z)
	var gf := Vector3(-basis.z.x, basis.z.y, basis.z.z)
	var m := []
	for row in [gr, gd, gf]:
		for i in 3:
			m.append(clampi(roundi(row[i] * 16384.0), -0x8000, 0x7FFF))
	# 0x6BC: the camera's heading (forward is (-sin, 0, cos)).
	var h := roundi(atan2(-gf.x, gf.z) / (TAU / 2048.0)) & 0x7FE
	var c := _exe.s16(COS_TABLE + h)
	var s := _exe.s16(SIN_TABLE + h)
	var fi := roundi(focal)
	var yb := -(cam_y >> 9) - 0x39
	var pts := []
	for side in [-9000, 9000]:
		# 0x74B0 with 0x6AA = [c 0 s; 0 0x4000 0; -s 0 c]: the columns.
		var wx := _word(_s32(side * c + 5000 * -s) >> 14)
		var wz := _word(_s32(side * s + 5000 * c) >> 14)
		var wy := _word(yb)
		# 0x7840 with the view matrix.
		var vx := _word(_s32(m[0] * wx + m[1] * wy + m[2] * wz) >> 14)
		var vy := _word(_s32(m[3] * wx + m[4] * wy + m[5] * wz) >> 14)
		var vz := _word(_s32(m[6] * wx + m[7] * wy + m[8] * wz) >> 14)
		if vz <= 100:  # 0x958
			vz = 100
		var qx := _divs(_s32(vx * fi), vz)
		var px: int = (width - 1 if vy >= 0 else 0) if qx[1] else _word(qx[0] + cx)
		var qy := _divs(_s32(vy * fi), vz)
		var py := _word(qy[0] + cy)
		pts.append(Vector2i(px, py))
	_fill(pts[0], pts[1], sky, ground)


## 0x736..0xB10. a: the left point (-9000), b: the right one.
func _fill(a: Vector2i, b: Vector2i, sky: Color, ground: Color) -> void:
	var xmin := 0
	var xmax := width - 1
	var ymin := 0
	var ymax := height - 1
	var d2 := a.x
	var d3 := a.y
	var d0 := b.x
	var d1 := b.y
	var k := 0
	var dx := _word(d0 - d2)
	if dx >= 0:
		k += 3 if dx == 0 else 6
	var dy := _word(d1 - d3)
	if dy >= 0:
		k += 1 if dy == 0 else 2
	points = [d2, d3, d0, d1]
	# Order by x (d0 the larger), clip the ends to the sides; then by y (d1 the
	# lower), clip to the top and the bottom.
	if d0 < d2:
		var t := d0
		d0 = d2
		d2 = t
		t = d1
		d1 = d3
		d3 = t
	if d2 < xmin and d0 >= xmin:  # 0x8C0
		d3 = _word(d3 - _divs(_s32((d2 - xmin) * (d3 - d1)), _word(d2 - d0))[0])
		d2 = xmin
	if d2 <= xmax and d0 > xmax:  # 0x932
		d1 = _word(d1 + _divs(_s32((xmax - d0) * (d3 - d1)), _word(d2 - d0))[0])
		d0 = xmax
	if d1 < d3:
		var t := d0
		d0 = d2
		d2 = t
		t = d1
		d1 = d3
		d3 = t
	if d3 < ymin and d1 >= ymin:  # 0x8E6
		d2 = _word(d2 + _divs(_s32((d2 - d0) * (ymin - d3)), _word(d3 - d1))[0])
		d3 = ymin
	if d3 <= ymax and d1 > ymax:  # 0x90C
		d0 = _word(d0 + _divs(_s32((d2 - d0) * (ymax - d1)), _word(d3 - d1))[0])
		d1 = ymax
	var top := 0
	var band := 0
	var bottom := 0
	var tbl := 0
	var general := false
	match k:
		0:
			tbl = 0x8B0
			general = true
		1, 2:  # 0x810 / 0x82C
			tbl = 0x8A0
			general = k == 2
		3:  # 0x834
			tbl = 0x8A8
			if d2 <= xmin:
				bottom = height
			elif d2 > xmax:
				top = height
			else:
				band = height
		4:  # 0x85C: nothing is written
			table = 0
			rows = [0, 0, 0]
			return
		5:  # 0x860
			tbl = 0x8A0
			if d2 < xmin:
				bottom = height
			elif d2 >= xmax:
				top = height
			else:
				band = height
		6, 8:
			tbl = 0x8A8 if k == 6 else 0x8B8
			general = true
		7:
			tbl = 0x8A8
	if k == 1 or k == 7:  # 0x814: level
		if d1 >= ymin:
			top = d1 - ymin + 1
		bottom = ymax - d1
	elif general:  # 0x7AA
		if d3 > ymax:
			top = height
		elif d1 <= ymin:
			bottom = height
		elif d2 > xmax:
			if d2 >= d0:
				top = height
			else:
				bottom = height
		elif d2 < xmin:
			if d2 > d0:
				bottom = height
			else:
				top = height
		else:
			top = d3 - ymin
			band = d1 - d3 + 1
			bottom = ymax - d1
	table = tbl
	rows = [bottom, band, top]
	var t: Array = TABLES[tbl]
	var col := func(is_sky: bool) -> Color: return sky if is_sky else ground
	top = mini(top, height)
	bottom = mini(bottom, height)
	var y := ymax + 1
	if bottom > 0:  # 0xBFE from the window's end
		y -= bottom
		image.fill_rect(Rect2i(0, maxi(y, 0), width, bottom + mini(y, 0)), col.call(t[0]))
	if band > 1:  # 0xB12: a 16.16 step per row from the lower point
		var step := _word(d2 - d0)
		var neg := step < 0
		var mag := absi(step)
		var q := ((mag / band) << 16) | (((mag % band) << 16) / band)
		if neg:
			q = -q
		var xf := d0 << 16
		var right: Color = col.call(t[1])
		var left: Color = col.call(t[2])
		for i in band:
			y -= 1
			if y >= 0:
				var x := clampi(xf >> 16, 0, width)
				if x > 0:
					image.fill_rect(Rect2i(0, y, x, 1), left)
				if x < width:
					image.fill_rect(Rect2i(x, y, width - x, 1), right)
			xf += q
	if top > 0:
		y -= top
		if y + top > 0:
			image.fill_rect(Rect2i(0, maxi(y, 0), width, top + mini(y, 0)), col.call(t[3]))
	texture.update(image)
