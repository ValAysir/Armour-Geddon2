class_name CdPlayer
extends Node
## The intro (AG2INTRO) and the end sequence (AG2EXTRO), played as the
## originals do it (FORMATS "The intro" and "The end of a game"): the two
## programs share their engine, at different addresses. Everything runs on 50 Hz vertical blanks: the interrupt
## (0x1E8C) swaps the screens, copies the palettes into the copper list, counts
## the blanks (0x289C), steps the sound sequencer (0x1FB6) and types the text
## (0x1036); the main code waits on the counter (0x237E).
##
## Memory as the program has it: the picture's four planes (0x2894 / 0x2890,
## 8000 bytes each), the palette table 0x209E98 (200 rows of 16 colour words;
## the copper takes words 1-15 of a row, colour 0 stays black), the text plane
## 0x207D00 (plane 5, shown with BPLCON0 0x5200, colours 16-31 all the text
## colour 0x1DD4).

signal vblank
signal done
signal drawn  # a new picture in `image`

const HZ := 50.0
var font := 0xDBA  # 16 x 16 glyphs, 32 bytes each, by character code (intro 0xCF2)
var widths := 0x113A  # by character code (intro 0x1072)
## The two branches (0x6F8 win, 0xA7A lose): the scenes' files, the offset of
## the data stream (the control stream's length), the frame count less two,
## and the sound sequences started (channel, address) for each.
const WIN_FILES := [["SHU3Z.CD", 0x1CF0, 0x44, [[0, 0x27CC], [1, 0x27C9], [2, 0x26AE]]],
	["SHR4Z.CD", 0x168E, 0x5A, [[0, 0x27F2], [1, 0x27EF]]],
	["PBO2Z.CD", 0x1F40, 0x6A, [[0, 0x2818], [1, 0x2815], [2, 0x26AE]]],
	["ESC2Z.CD", 0x4052, 0x43, [[0, 0x285E], [1, 0x285B], [2, 0x287B], [3, 0x2878]]]]
const LOSE_FILES := [["SASZ.CD", 0x5C52, 0x8C, [[0, 0x26BF], [1, 0x26BC]]],
	["SATC.CD", 0x2EDA, 0x6C, [[0, 0x26F5], [1, 0x2737], [2, 0x26F2]]],
	["SATW.CD", 0x28E6, 0x3A, [[0, 0x2767], [1, 0x2764]]],
	["SATOZ.CD", 0x7368, 0x77, [[0, 0x277B], [1, 0x27A5], [2, 0x2778], [3, 0x27A2]]]]

var exe: AmigaExe
var outcome := 1  # AG2EXTRO's d1: 2 the lose branch; 0 = the intro
var planes := PackedByteArray()  # the picture being drawn (0x2894)
var shown := PackedByteArray()  # the one on screen (0x2890)
var pal := PackedByteArray()  # 0x209E98
var fade_tab := PackedByteArray()  # 0x20B798, the fades' working copy
var use_fade := false  # 0x288A points at the fades' table
var copper := PackedInt32Array()  # 200 entries x 16 colours as shown
var text_plane := PackedByteArray()  # 0x207D00
var text_colour := 0  # 0x1DD4 -> colours 16-31
var five := true  # BPLCON0 0x5200 (with the text plane) or 0x4200
var letterbox := false  # 0xF64: rows 50-149, each shown twice; 0xFB0: 200 rows
var vblanks := 0  # 0x289C
var swap_pending := false  # 0x2898
var pal_pending := false  # 0x28A2
var typing := -1  # 0x1062: where the text being typed is, -1 none
var _tx := 0  # 0x1150
var _tx0 := 0  # 0x1152
var _trow := 0  # 0x1154 / 40
var music: ExtroMusic
var image := Image.create(320, 200, false, Image.FORMAT_RGB8)
var aborted := false
var running := false
var _t := 0.0
var _ctrl := PackedByteArray()  # the scene's file
var _ci := 0  # 0xEF6
var _di := 0  # 0xEFA
var _dirty := true


## `result` 1 or 2: AG2EXTRO's branches; 0: AG2INTRO.
func _init(e: AmigaExe, result: int) -> void:
	exe = e
	outcome = result
	planes.resize(32000)
	shown.resize(32000)
	pal.resize(6400)
	fade_tab.resize(6400)
	copper.resize(200 * 16)
	text_plane.resize(8000)
	if result == 0:
		font = 0xCF2
		widths = 0x1072
		music = ExtroMusic.new(e, 0x23F2, 0x292A)
	else:
		music = ExtroMusic.new(e, 0x20EA, 0x260A)


func _ready() -> void:
	add_child(music.player)
	music.player.play()


## One vertical blank (0x1E8C).
func blank() -> void:
	if swap_pending:  # 0x1EBE: the new picture goes on screen
		swap_pending = false
		shown = planes.duplicate()
		_dirty = true
	if pal_pending:  # 0x1EF2
		pal_pending = false
		_copper_update()
	vblanks += 1
	music.tick()
	if typing >= 0:  # 0x1F06: a character a blank (0x106A = 1)
		_type()
	vblank.emit()


func _process(delta: float) -> void:
	if not running:
		return
	_t += delta
	var n := 0
	while _t >= 1.0 / HZ and n < 8:
		_t -= 1.0 / HZ
		n += 1
		blank()
	music.fill()
	if n > 0:
		_draw()


## Runs the branch; `done` when it ends or is cut short.
func play() -> void:
	running = true
	if outcome == 0:
		await _intro()
	elif outcome == 2:
		await _lose()
	else:
		await _win()
	running = false
	music.stop_all()
	done.emit()


func abort() -> void:
	aborted = true


# --- The branches ------------------------------------------------------------

func _win() -> void:
	await _title(0x28AC, 0x31)
	if aborted:
		return
	_movie_mode()
	for k in WIN_FILES.size():
		await _scene(WIN_FILES[k], k > 0, false)
		if aborted:
			return
	await _fade_out(2)
	_title_mode()
	await _title(0x2910, 0x31)


func _lose() -> void:
	await _title(0x29C0, 0x95)
	if aborted:
		return
	_movie_mode()
	for k in LOSE_FILES.size():
		await _scene(LOSE_FILES[k], k > 0, k == 0)
		if aborted:
			return
	await _fade_out(2)
	_title_mode()
	await _title(0x2A7C, 0x95)
	if aborted:
		return
	await _type_screen(0x2B4A, 0x63, false)


## AG2INTRO (0x6DC): 0xEE8 (200 rows) with four planes: the cap picture
## (Psygnosis) shown, its sequences, a fade in, 0x4F, a fade out; cap3 (the
## title) shown, faded in, 0x77, out, 0x27; then texts and the 320 x 100
## animations in turn (see FORMATS "The intro"). Sequences and holds as the
## code has them.
func _intro() -> void:
	five = false
	letterbox = false
	if await _open("CAP.CD", 0x58C):
		await _show_first()
		_music([[0, 0x2A56], [1, 0x2A53], [2, 0x2A50], [3, 0x2A4D]])
		await _fade_in(2)
		await _wait(0x4F)
		await _fade_out(2)
	if aborted:
		return
	if await _open("CAP3.CD", 0x3F4):
		await _show_first()
		await _fade_in(2)
		await _wait(0x77)
		await _fade_out(2)
		await _wait(0x27)
	if aborted:
		return
	await _text(0x1D8E, 0x77, [[0, 0x2A03], [1, 0x29C6]])
	if aborted:
		return
	_movie_mode()
	if await _open("SATEZ.CD", 0xE012):
		await _show_first()
		await _fade_in(2)
		_music([[0, 0x2AD6], [1, 0x2AE5], [2, 0x2AF7], [2, 0x2B09]])
		await _frames(0xDE)
	await _fade_out(2)
	await _wait(0x13)
	if aborted:
		return
	_title_mode()
	await _text(0x1E8A, 0x3B, [[0, 0x2A11], [1, 0x2A1F]])
	if aborted:
		return
	_movie_mode()
	if await _open("SCAN.CD", 0x6B06):
		await _show_first()
		_music([[0, 0x2A6E], [1, 0x2AAB], [2, 0x2ABB], [3, 0x2AC4]])
		await _fade_in(2)
		await _frames(0x31F)
	await _wait(0x13)
	await _fade_out(2)
	await _wait(0x1D)
	if aborted:
		return
	_title_mode()
	await _text(0x1F4A, 0x45, [[0, 0x2A03], [1, 0x29C6]])
	if aborted:
		return
	_movie_mode()
	if await _open("COR.CD", 0x5C88):
		await _show_first()
		_music([[0, 0x2B1B], [1, 0x2B2A], [2, 0x2B39]])
		await _fade_in(2)
		await _frames(0x31F)
	await _wait(0x13)
	await _fade_out(2)
	if aborted:
		return
	if await _open("ROBW.CD", 0x601A):
		await _show_first()
		_music([[0, 0x2B44], [1, 0x2B7E], [2, 0x2C0A], [3, 0x2C13]])
		await _fade_in(2)
		await _frames(0x31F)
	await _wait(0x13)
	await _fade_out(2)
	await _wait(0x31)
	if aborted:
		return
	_title_mode()
	await _text(0x2044, 0x4F, [[0, 0x2A03], [1, 0x29C6]])
	if aborted:
		return
	_movie_mode()
	if await _open("TEST27.CD", 0x2C44):
		await _show_first()
		_music([[0, 0x2C1C], [1, 0x2C25], [2, 0x2C34], [3, 0x2C6E]])
		await _fade_in(2)
		await _frames(0x31F)
	await _wait(0x13)
	await _fade_out(4)
	await _wait(0x13)


## A text screen with five planes: the sequences, the text typed while its
## colour fades up, held, faded out, then 0x13.
func _text(text: int, hold: int, seqs: Array) -> void:
	five = true
	_music(seqs)
	await _type_screen(text, hold, true)
	five = false


func _music(seqs: Array) -> void:
	for m in seqs:
		music.start(m[0], m[1])


## The scene's file (the loader task's buffer; 0x588 / 0x589 negative when it
## did not load: the scene is passed over): both buffers cleared.
func _open(name: String, data: int) -> bool:
	_ctrl = GameFiles.bytes(name)
	if _ctrl.size() <= data:
		return false
	_ci = 0
	_di = data
	pal.fill(0)
	planes.fill(0)
	return true


## Frame 0 drawn at once (0x2CDA / 0x28A0) and put on screen with its full
## palette (0x270A / 0x23EA).
func _show_first() -> void:
	_frame()
	await _show()


## 0xD6A / 0xE32: n + 1 frames, each drawn, 4 blanks, then shown; a control
## word with bit 15 set ends them early.
func _frames(n: int) -> void:
	for i in n + 1:
		if aborted or _ci + 1 >= _ctrl.size() or (_ctrl[_ci] & 0x80) != 0:
			return
		_frame()
		await _wait_blanks(4)
		pal_pending = true
		await _show()


## A text screen: the sequences 0x26AE / 0x2680 / 0x26AE on channels 0-2
## (0x265E for the first), the text typed while its colour fades up, held
## `hold` + 1 times 4 blanks, faded out, then 20 x 4 blanks.
func _title(text: int, hold: int) -> void:
	five = true
	music.start(0, 0x26AE)
	music.start(1, 0x265E if text == 0x28AC else 0x2680)
	music.start(2, 0x26AE)
	await _type_screen(text, hold, true)


func _type_screen(text: int, hold: int, _music: bool) -> void:
	typing = text
	await _text_fade_in(2)
	while typing >= 0 and not aborted:
		await vblank
	await _wait(hold)
	await _text_fade_out(2)
	await _wait(0x13)


## 0xF64 and BPLCON0 0x4200: four planes, rows 50-149 shown doubled, the
## palette from row 50 (0xFF8 = 0x7D0, 0xFFA = 0x640, 0xFFC = 0x63).
func _movie_mode() -> void:
	five = false
	letterbox = true


## 0xFB0 and 0x5200: 200 rows.
func _title_mode() -> void:
	letterbox = false
	five = true


## One file: a fade out first (but the first), both buffers cleared (0xFFE,
## 0x1012), frame 0 drawn at once (0x28A0) and put on screen with its palette
## (0x23EA), the sequences started and the palette faded in (in the lose
## branch's first scene the fade comes first), then frames 1.. each after 4
## blanks.
func _scene(f: Array, fade_first: bool, fade_before_music: bool) -> void:
	if fade_first:
		await _fade_out(2)
	_ctrl = GameFiles.bytes(f[0])
	if _ctrl.size() <= f[1]:  # 0x58E negative: the file did not load
		return
	_ci = 0
	_di = f[1]
	pal.fill(0)
	planes.fill(0)
	_frame()
	await _show()
	if fade_before_music:
		await _fade_in(2)
		for m in f[3]:
			music.start(m[0], m[1])
	else:
		for m in f[3]:
			music.start(m[0], m[1])
		await _fade_in(2)
	for i in f[2] + 1:  # 0xE32
		if aborted or _ci + 1 >= _ctrl.size() or (_ctrl[_ci] & 0x80) != 0:
			return
		_frame()
		await _wait_blanks(4)  # 0x23D8
		pal_pending = true
		await _show()


# --- Frames (0xE74) ----------------------------------------------------------

func _w() -> int:
	var v := (_ctrl[_ci] << 8) | _ctrl[_ci + 1]
	_ci += 2
	return v


## One frame: the picture's stream (rows 40 bytes apart) then the palette's
## (rows 32 bytes apart).
func _frame() -> void:
	_stream(planes, 40)
	_stream(pal, 32)


func _stream(buf: PackedByteArray, stride: int) -> void:
	var a := 0
	var step := 1 if _w() != 0 else stride  # the start word: across or down
	while true:
		var o := _w()
		if o == 0xFFFF:
			return
		a += o - 0x10000 if o >= 0x8000 else o
		while true:
			var b := _ctrl[_di]
			_di += 1
			if b >= 0x80:  # ~b + 1 bytes as they are
				for k in (~b & 0xFF) + 1:
					_put(buf, a, _ctrl[_di])
					_di += 1
					a += step
			elif b == 0:
				break
			elif b == 0x7F:  # the runs again from `back` bytes before
				var r := _di - 2 - _w()
				while true:
					var c := _ctrl[r]
					r += 1
					if c >= 0x80:
						for k in (~c & 0xFF) + 1:
							_put(buf, a, _ctrl[r])
							r += 1
							a += step
					elif c == 0 or c == 0x7F:
						break
					else:
						var v := _ctrl[r]
						r += 1
						for k in c + 1:
							_put(buf, a, v)
							a += step
				break
			else:  # one byte b + 1 times
				var v := _ctrl[_di]
				_di += 1
				for k in b + 1:
					_put(buf, a, v)
					a += step


static func _put(buf: PackedByteArray, a: int, v: int) -> void:
	if a >= 0 and a < buf.size():
		buf[a] = v


# --- Waiting, showing, fades -------------------------------------------------

## 0x237E: until the counter has reached n, then it starts again.
func _wait_blanks(n: int) -> void:
	while vblanks < n and not aborted:
		await vblank
	vblanks = 0


## 0xE26: n + 1 times 4 blanks.
func _wait(n: int) -> void:
	for i in n + 1:
		await _wait_blanks(4)
		if aborted:
			return


## 0x236E + 0x23EA: the picture and its palette go on screen at the next blank.
func _show() -> void:
	pal_pending = true
	swap_pending = true
	while (swap_pending or pal_pending) and not aborted:
		await vblank


## 0xEFE: words 1-15 of each palette row into the copper list's entries.
func _copper_update() -> void:
	_dirty = true
	var src := fade_tab if use_fade else pal
	var first := 50 if letterbox else 0
	var count := 100 if letterbox else 200
	for k in count:
		var r := first + k
		for c in range(1, 16):
			copper[k * 16 + c] = (src[r * 32 + c * 2] << 8) | src[r * 32 + c * 2 + 1]


## 0x2284: from black, each nibble a step a time toward the palette, 16 steps
## of d7 blanks (each step is copied at once, 0x2318, and again at the blank).
func _fade_in(d7: int) -> void:
	fade_tab.fill(0)
	use_fade = true
	for s in 16:
		for i in 3200:
			var t0 := pal[i * 2]
			var t1 := pal[i * 2 + 1]
			if fade_tab[i * 2] != t0:
				fade_tab[i * 2] = (fade_tab[i * 2] + 1) & 0xFF
			var c := fade_tab[i * 2 + 1]
			if (c & 0xF0) != (t1 & 0xF0):
				c = (c + 0x10) & 0xFF
			if (c & 0x0F) != (t1 & 0x0F):
				c = (c + 1) & 0xFF
			fade_tab[i * 2 + 1] = c
		_copper_update()
		await _wait_blanks(d7)
		await _show_palette()
		if aborted:
			break
	use_fade = false


## 0x21FA: each nibble a step a time down to black, 16 steps.
func _fade_out(d7: int) -> void:
	fade_tab = pal.duplicate()
	use_fade = true
	for s in 16:
		for i in 3200:
			if fade_tab[i * 2] != 0:
				fade_tab[i * 2] -= 1
			var c := fade_tab[i * 2 + 1]
			if c & 0xF0:
				c -= 0x10
			if c & 0x0F:
				c -= 1
			fade_tab[i * 2 + 1] = c
		_copper_update()
		await _wait_blanks(d7)
		await _show_palette()
		if aborted:
			break
	use_fade = false


func _show_palette() -> void:
	pal_pending = true
	while pal_pending and not aborted:
		await vblank


## 0x1E1E: the text colour (colours 16-31) up from 0 by 0x100 (red), 15 steps.
func _text_fade_in(d7: int) -> void:
	text_colour = 0
	var c := 0
	for s in 15:
		c += 0x100
		await _wait_blanks(d7)
		text_colour = c
		_dirty = true


## 0x1DD6: down from 0xF00 to 0 in 15 steps, then the text plane cleared.
func _text_fade_out(d7: int) -> void:
	var c := 0xF00
	for s in 15:
		c -= 0x100
		await _wait_blanks(d7)
		text_colour = c
		_dirty = true
	text_plane.fill(0)
	_dirty = true


# --- Text (0x1036 / 0x106E / 0x1114) -----------------------------------------

## Codes up to the next character drawn: 0x1E x y the position, 0x1F a new
## line 16 rows down, 0x1D centre the line on 160, below 0x20 x += 2 x code,
## 0 the end.
func _type() -> void:
	while true:
		var c := exe.u8(typing)
		if c == 0:
			typing = -1
			return
		typing += 1
		if c == 0x1E:
			_tx = exe.u8(typing)
			_tx0 = _tx
			_trow = exe.u8(typing + 1)
			typing += 2
		elif c == 0x1F:
			_tx = _tx0
			_trow += 16
		elif c == 0x1D:
			var w := 0
			var p := typing
			while exe.u8(p) >= 0x20:
				w += exe.u8(widths + exe.u8(p)) + 1
				p += 1
			_tx = 0xA0 - (w >> 1)
		elif c < 0x20:
			_tx += c * 2
		else:
			_glyph(c)
			_dirty = true
			return


## 0x1114: 16 rows of 16 bits, XORed in at _tx, then on by the width + 1.
func _glyph(c: int) -> void:
	var g := font + c * 32
	for r in 16:
		var y := _trow + r
		if y < 0 or y >= 200:
			continue
		var bits := exe.u16(g + r * 2)
		for b in 16:
			if bits & (0x8000 >> b):
				var x := _tx + b
				if x >= 0 and x < 320:
					text_plane[y * 40 + (x >> 3)] ^= 0x80 >> (x & 7)
	_tx += exe.u8(widths + c) + 1


# --- The picture -------------------------------------------------------------

static func amiga(v: int) -> Color:
	return Color8(((v >> 8) & 15) * 17, ((v >> 4) & 15) * 17, (v & 15) * 17)


func _draw() -> void:
	if not _dirty:
		return
	_dirty = false
	var tc := amiga(text_colour)
	var rgb := PackedByteArray()
	rgb.resize(320 * 200 * 3)
	var lut := PackedByteArray()
	lut.resize(200 * 16 * 3)
	for i in copper.size():
		var v := copper[i] if i % 16 != 0 else 0
		lut[i * 3] = ((v >> 8) & 15) * 17
		lut[i * 3 + 1] = ((v >> 4) & 15) * 17
		lut[i * 3 + 2] = (v & 15) * 17
	var tr := ((text_colour >> 8) & 15) * 17
	var tg := ((text_colour >> 4) & 15) * 17
	var tb := (text_colour & 15) * 17
	var o := 0
	for y in 200:
		var entry := y >> 1 if letterbox else y
		var row := 50 + (y >> 1) if letterbox else y
		var base := entry * 48
		for xb in 40:
			var p0 := shown[row * 40 + xb]
			var p1 := shown[8000 + row * 40 + xb]
			var p2 := shown[16000 + row * 40 + xb]
			var p3 := shown[24000 + row * 40 + xb]
			var t := text_plane[y * 40 + xb] if five else 0
			for b in range(7, -1, -1):
				if (t >> b) & 1:
					rgb[o] = tr
					rgb[o + 1] = tg
					rgb[o + 2] = tb
				else:
					var i := ((p0 >> b) & 1) | (((p1 >> b) & 1) << 1) | (((p2 >> b) & 1) << 2) | (((p3 >> b) & 1) << 3)
					var l := base + i * 3
					rgb[o] = lut[l]
					rgb[o + 1] = lut[l + 1]
					rgb[o + 2] = lut[l + 2]
				o += 3
	image = Image.create_from_data(320, 200, false, Image.FORMAT_RGB8, rgb)
	drawn.emit()
