class_name Sq3
extends RefCounted
## Decoder for the game's .SQ3 full-screen pictures (320x200, 5 bitplanes).
##
## The file is a column-wise run-length stream of 16-bit words. The screen is
## treated as 20 columns of 16 pixels; each column is 1000 words tall
## (5 bitplanes x 200 lines stacked on top of each other).
##   word  N            length of the control stream
##   N bytes            control stream
##   ...                word stream
## Control byte c:  c > 0  repeat the next word c+1 times
##                  c < 0  copy the next -c words
##                  c == 0 read a 16-bit count from the word stream instead
## Runs carry over from the bottom of one column to the top of the next.

const WIDTH := 320
const HEIGHT := 200
const PLANES := 5
const COLS := 20
const ROWS := HEIGHT * PLANES


## Returns WIDTH*HEIGHT palette indices (0..31), or an empty array on error.
static func decode(data: PackedByteArray) -> PackedByteArray:
	if data.size() < 4:
		return PackedByteArray()
	var c := 2
	var w := 2 + ((data[0] << 8) | data[1])
	var words := PackedInt32Array()
	words.resize(ROWS * COLS)  # indexed [col * ROWS + row]
	var pos := 0
	var total := ROWS * COLS
	while pos < total:
		if c >= data.size():
			return PackedByteArray()
		var n: int = data[c]
		c += 1
		if n > 127:
			n -= 256
		if n == 0:
			n = (data[w] << 8) | data[w + 1]
			w += 2
			if n > 32767:
				n -= 65536
		if n >= 0:
			var v := (data[w] << 8) | data[w + 1]
			w += 2
			for i in mini(n + 1, total - pos):
				words[pos] = v
				pos += 1
		else:
			for i in mini(-n, total - pos):
				words[pos] = (data[w] << 8) | data[w + 1]
				w += 2
				pos += 1
	var out := PackedByteArray()
	out.resize(WIDTH * HEIGHT)
	for col in COLS:
		for y in HEIGHT:
			var o := y * WIDTH + col * 16
			for p in PLANES:
				var v := words[col * ROWS + p * HEIGHT + y]
				if v == 0:
					continue
				for b in 16:
					if v & (0x8000 >> b):
						out[o + b] |= 1 << p
	return out


static func to_image(indices: PackedByteArray, pal: PackedColorArray) -> Image:
	var rgb := PackedByteArray()
	rgb.resize(WIDTH * HEIGHT * 3)
	for i in WIDTH * HEIGHT:
		var col := pal[indices[i]]
		rgb[i * 3] = col.r8
		rgb[i * 3 + 1] = col.g8
		rgb[i * 3 + 2] = col.b8
	return Image.create_from_data(WIDTH, HEIGHT, false, Image.FORMAT_RGB8, rgb)
