class_name AmigaExe
extends RefCounted
## Loads an AmigaDOS "hunk" executable into a flat, relocated memory image.
##
## Hunk N is placed at BASES[N], so addresses match docs/FORMATS.md and the
## Python tools: code/data = 0x000000, bss = 0x100000, chip data = 0x200000,
## chip bss = 0x300000. All multi-byte values are big-endian.

const BASES: Array[int] = [0x000000, 0x100000, 0x200000, 0x300000]
const HUNK_HEADER := 0x3F3
const HUNK_CODE := 0x3E9
const HUNK_DATA := 0x3EA
const HUNK_BSS := 0x3EB
const HUNK_RELOC32 := 0x3EC
const HUNK_END := 0x3F2

var mem := PackedByteArray()
var hunk_sizes: Array[int] = []
var error := ""


static func be32(b: PackedByteArray, o: int) -> int:
	return (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]


func load_file(path: String) -> bool:
	var d := FileAccess.get_file_as_bytes(path)
	if d.is_empty():
		error = "cannot read %s" % path
		return false
	if be32(d, 0) != HUNK_HEADER:
		error = "not an Amiga executable"
		return false
	var p := 4
	while be32(d, p) != 0:  # resident library names (normally none)
		p += 4 + be32(d, p) * 4
	p += 4
	var count := be32(d, p)
	p += 12
	if count > BASES.size():
		error = "unexpected hunk count %d" % count
		return false
	for i in count:
		hunk_sizes.append((be32(d, p) & 0x3FFFFFFF) * 4)
		p += 4
	mem.resize(0x400000)
	var relocs: Array = []  # [hunk index, target hunk, offsets]
	var cur := -1
	while p < d.size():
		var t := be32(d, p) & 0x3FFFFFFF
		p += 4
		match t:
			HUNK_CODE, HUNK_DATA:
				cur += 1
				var n := be32(d, p) * 4
				p += 4
				if p + n > d.size():
					error = "truncated hunk %d" % cur
					return false
				for i in n:
					mem[BASES[cur] + i] = d[p + i]
				p += n
			HUNK_BSS:
				cur += 1
				p += 4
			HUNK_RELOC32:
				while true:
					var n := be32(d, p)
					p += 4
					if n == 0:
						break
					var target := be32(d, p)
					p += 4
					for i in n:
						var a := BASES[cur] + be32(d, p + i * 4)
						var v := be32(mem, a) + BASES[target]
						mem[a] = (v >> 24) & 255
						mem[a + 1] = (v >> 16) & 255
						mem[a + 2] = (v >> 8) & 255
						mem[a + 3] = v & 255
					p += n * 4
			HUNK_END:
				pass
			_:
				error = "bad hunk type 0x%x at 0x%x (damaged file?)" % [t, p - 4]
				return false
	return true


func u8(a: int) -> int:
	return mem[a]


func s8(a: int) -> int:
	var v: int = mem[a]
	return v - 0x100 if v >= 0x80 else v


func u16(a: int) -> int:
	return (mem[a] << 8) | mem[a + 1]


func s16(a: int) -> int:
	var v := u16(a)
	return v - 0x10000 if v >= 0x8000 else v


func u32(a: int) -> int:
	return be32(mem, a)


func s32(a: int) -> int:
	var v := be32(mem, a)
	return v - 0x100000000 if v >= 0x80000000 else v


## Reads `count` Amiga 12-bit colours (0x0RGB words) starting at `addr`.
func palette(addr: int, count := 32) -> PackedColorArray:
	var out := PackedColorArray()
	for i in count:
		var w := u16(addr + i * 2)
		out.append(Color8(((w >> 8) & 15) * 17, ((w >> 4) & 15) * 17, (w & 15) * 17))
	return out
