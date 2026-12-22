class_name GameText
extends RefCounted
## The game's two text printers, drawing into a 320x200 buffer of colour
## indices (a decoded SQ3 screen, see Sq3.decode).
##
## - small (0x4E76): fixed 4x6 cells, font at 0x2808A (6 bytes per character
##   from the space, the glyph in the high nibble), lines 6 pixels apart;
## - big (0x53F0): proportional, widths at 0x5706, 9-row glyphs at 0x5766,
##   advance = width + 1, lines 11 pixels apart;
## - eight (0x5188, the save screen): fixed 8x8 cells, font at 0x27E8A (8 bytes
##   per character), lines 8 apart, tabs code * 8.
##
## Control codes (both printers, small / big where they differ):
##   0x00 end, 0x01-0x0B move right code*4 / code*8 pixels, 0x0C new line,
##   0x0D n  name n of the table at 0x27953, 0x0E centre the line (big), 0x0F / 0x10 string from the caller,
##   0x11 line up, 0x12 f b  colours with a shadow, 0x13 x y  position x+200,
##   0x14 n  column n*4, 0x15-0x1A names or characters from the caller's
##   stream, 0x1B d p w  unsigned number, 0x1C x y  position, 0x1D d p w  signed
##   number, 0x1E c  colour, 0x1F nothing.
## Colours: a byte with high nibble F draws the glyphs only, in colour = low
## nibble; any other high nibble also fills the background of the run with it.
## Text only writes bitplanes 0-3 (0x5D10 = 3), so plane 4 of the picture
## stays: the result is (old & 16) | colour.

const W := 320
const H := 200
const SMALL_FONT := 0x2808A
const BIG_WIDTHS := 0x5706
const BIG_FONT := 0x5766
const EIGHT_FONT := 0x27E8A
const NAMES := 0x27953  # word offsets, read one byte early (-1(a6,d0.w))
const NAMES_B := 0x279A9  # code 0x15 (the big printer uses 0x279A8)

var big := false
var eight := false  # the 8x8 printer (overrides big)
var x0 := 0  # 0x5AE0: start of the line
var x := 0
var y := 0
var fg := 0x0F  # 0x5AE6
var bg := 0xFF  # 0x5AE7: negative = no shadow
var strings: Array[PackedByteArray] = []  # for 0x0F / 0x10
var stream := PackedByteArray()  # the caller's a2 stream (0x15-0x1A)
var _stream_i := 0
var _exe: AmigaExe
var _buf: PackedByteArray
var _run: Array = []  # pending glyph pixels [x, y] of the current run
var _run_x := 0
var _run_w := 0


func _init(exe: AmigaExe) -> void:
	_exe = exe


func line_height() -> int:
	return 8 if eight else (11 if big else 6)


func at(px: int, py: int) -> void:
	x0 = px
	x = px
	y = py


## Prints `text` (control codes as above) into `buf`.
func draw(buf: PackedByteArray, text: PackedByteArray) -> void:
	_buf = buf
	var i := 0
	while i < text.size():
		var c := text[i]
		i += 1
		if c == 0:
			break
		if c >= 0x20:
			_glyph(c)
			continue
		if c < 0x0C:
			_flush()
			x += c * (8 if big or eight else 4)
			continue
		match c:
			0x0C:
				_flush()
				y += line_height()
				x = x0
			0x0E:
				# 0x5482: centre the line on its start, then a new line.
				var shift := _run_w >> 1
				for p in _run:
					p[0] -= shift
				_run_x -= shift
				_flush()
				y += line_height()
				x = x0
			0x0D:
				_flush()
				_print_name(NAMES, text[i])
				i += 1
			0x0F, 0x10:
				_flush()
				var k := c - 0x0F
				if k < strings.size():
					for ch in strings[k]:
						if ch == 0:
							break
						_glyph(ch)
			0x11:
				_flush()
				y -= line_height()
				x = x0
			0x12:
				_flush()
				fg = text[i]
				bg = text[i + 1]
				i += 2
			0x13, 0x1C:
				_flush()
				x0 = text[i] + (200 if c == 0x13 else 0)
				x = x0
				y = text[i + 1]
				i += 2
			0x14:
				_flush()
				x = x0 + text[i] * 4
				i += 1
			0x15:
				_flush()
				_print_name(NAMES_B - (1 if big else 0), _next())
			0x16, 0x17:
				_flush()
				_print_name(NAMES, _next())
			0x18, 0x19, 0x1A:
				for k in [5, 2, 1][c - 0x18]:
					_glyph(_next())
			0x1B, 0x1D:
				var digits := text[i]
				var pad := text[i + 1]
				var n := (text[i + 2] << 8) | text[i + 3]
				i += 4
				if c == 0x1D:
					if n >= 0x8000:
						_glyph(0x2D)
						n = 0x10000 - n
					else:
						_glyph(0x20)
				_number(n, digits, pad)
			0x1E:
				_flush()
				fg = text[i]
				bg = 0xFF
				i += 1
			_:
				pass
	_flush()


func _next() -> int:
	var v := stream[_stream_i] if _stream_i < stream.size() else 0x20
	_stream_i += 1
	return v


func _print_name(table: int, n: int) -> void:
	var a := table + _exe.s16(table - 1 + n * 2)
	while _exe.u8(a) != 0:
		_glyph(_exe.u8(a))
		a += 1


## 0x5044: the digits below `digits` places are always shown; above, leading
## zeros become `pad` (or nothing when pad is 0) until the first other digit.
func _number(n: int, digits: int, pad: int) -> void:
	var started := false
	var divs := [[5, 10000], [4, 1000], [3, 100], [2, 10]]
	for d in divs:
		if digits < d[0]:
			continue
		var q: int = n / d[1]
		n = n % d[1]
		if q != 0:
			started = true
			_glyph(0x30 + q)
		elif started:
			_glyph(0x30)
		elif pad != 0:
			_glyph(pad)
	_glyph(0x30 + n)


func _glyph(c: int) -> void:
	if _run.is_empty() and _run_w == 0:
		_run_x = x
	var g := c - 0x20
	if g < 0 or g > 0x5F:
		g = 0
	if eight:
		for row in 8:
			var bits := _exe.u8(EIGHT_FONT + g * 8 + row)
			for b in 8:
				if bits & (0x80 >> b):
					_run.append([x + b, y + row])
		x += 8
		_run_w += 8
	elif big:
		var w := _exe.u8(BIG_WIDTHS + g)
		var a := BIG_FONT + g * 9
		for row in 9:
			var bits := _exe.u8(a + row)
			for b in 8:
				if bits & (0x80 >> b):
					_run.append([x + b, y + row])
		x += w + 1
		_run_w += w + 1
	else:
		var a := SMALL_FONT + g * 6
		for row in 6:
			var bits := _exe.u8(a + row)
			for b in 4:
				if bits & (0x80 >> b):
					_run.append([x + b, y + row])
		x += 4
		_run_w += 4


## 0x5B5C: draws the pending run. With a shadow colour (0x12) the run is drawn
## first one pixel up and left in the shadow colour, then in place.
func _flush() -> void:
	if _run_w == 0:
		return
	if bg < 0x80:
		_paint(-1, -1, (fg & 0xF0) | bg)
		_paint(0, 0, fg | 0xF0)
	else:
		_paint(0, 0, fg)
	_run.clear()
	_run_w = 0


func _paint(dx: int, dy: int, colour: int) -> void:
	var c := colour & 0x0F
	if (colour & 0xF0) != 0xF0:
		var back := (colour >> 4) & 0x0F
		var rows := 8 if eight else (9 if big else 6)
		for py in range(y + dy, y + dy + rows):
			for px in range(_run_x + dx, _run_x + dx + _run_w):
				_put(px, py, back)
	for p in _run:
		_put(p[0] + dx, p[1] + dy, c)


func _put(px: int, py: int, c: int) -> void:
	if px < 0 or px >= W or py < 0 or py >= H:
		return
	var o := py * W + px
	_buf[o] = (_buf[o] & 0x10) | c
