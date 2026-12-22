class_name WorldMap
extends RefCounted
## The world map (themap.68k) and the tables in AG2.EXE that turn its object
## codes into shapes. See docs/FORMATS.md.
##
## The map is a grid of 64 x 64 cells, each 0x80000 units square. Three
## sections each hold one object list per cell:
##   scenery     hills and plain buildings (cells are heavily re-used)
##   structures  bases, factories, mines, defences (with an owner)
##   surface     roads, rivers, runways
## A list is a run of [word code, long x, long z] entries ended by a negative
## word. A cell that starts with a negative word v has no list of its own and
## uses the list of cell (-v - 2); pointing at itself means "empty".
## Cell index = cell_x * height + cell_z. In the scenery and surface sections x
## and z are offsets inside the cell; structures store absolute positions.

const SHAPE_IDS := 0x50B70  # list that builds the shape pointer table (high detail)
const SHAPE_IDS_LOW := 0x50806  # F10's low detail list (0x4286 -> 0x2320A)
## 0x42BC: the entries 62-67 of the table (0x11330C..0x113320, types -0x338
## .. -0x324, three big shapes in two forms each), set by the clock (the
## text "HH:MM" from 06:30 to 21:19 is day) and the detail: [day high, day
## low / the second form, night], as shape addresses.
const SKY_SHAPES := [[0x3AD3E, 0x3C302, 0x3C47E], [0x3B014, 0x3C37C, 0x3C80C], [0x3B432, 0x3C404, 0x3CB18]]
const TYPE_BASE := 268  # pointer-table index addressed by type offset 0
const STRUCT_KINDS := 0x2274A  # 32-byte records
const STRUCT_TYPES := 0x180DE
const SURFACE_KINDS := 0x22696  # 4-byte records
const GODOT_SCALE := 1.0 / 128.0  # one game unit is about 0.76 cm


## The fields of a runtime structure record that the combat code uses.
class Structure:
	var kind := 0
	var cls := 0  # +$00 class (kind record +2); 16-31 are enemy-owned, capture subtracts 16
	var x := 0  # +$02 absolute position
	var z := 0  # +$0A
	var y := 0  # +$06 (kind record +$0A)
	var cell := 0  # list cell, cell_x * height + cell_z
	var box := PackedInt32Array([0, 0, 0, 0])  # +$22..+$2E: x min, x max, z min, z max
	var spawns := 0  # +$0F (kind record byte +9)
	var trigger := true  # +$11 bit 7: clear when the kind record's reload word is negative
	var reload := 0  # +$1A |kind record +4|
	var timer := 0  # +$1C
	var health := 0  # +$16 (kind record +6); negative = destroyed
	var health_max := 0  # +$18
	var dead := false  # class word made negative (0x17FBA)
	var unit = null  # the turret this structure has put up (+$20), if any
	var mission := 0  # +$10: mission whose target this is (map code (c + 100) >> 9), 0 = none
	var known := false  # +$11 bit 6: shown on the tactical map
	var index := 0  # position in WorldMap.structures
	var shape := -1  # its shape now (+$12): by health, from its row (reshape)
	var row := 0  # +$1E (kind word +0): its row in the shape table 0x180E0


class Item:
	var section := 0  # 0 scenery, 1 structure, 2 surface
	var code := 0
	var shape := -1
	var owner := 0
	var kind_class := 0  # structures: class word of the kind record
	var pos := Vector3.ZERO  # game units, Godot axes (y up)
	var structure := -1  # section 1: its index in WorldMap.structures


const DAMAGE_SHAPES := 0x180E0  # type offset words by row and health (0x180B2)
var captures := 0  # goes up when structures change hands (port: their colours, World viewer)
var reshaped: Array[Structure] = []  # shapes changed since the 3D view last looked
var width := 0
var height := 0
var cell_size := 0
## The surface areas of each cell (0x22546 into 0x10AEA0 / 0x10CEA0): per
## surface object [area type, x1, z1, x2, z2] in cell coordinates, from two
## corners of its shape. Types 6-9 are roads and runways (no shaking, 0x17B80),
## 0-4 rivers (the throttle halves each frame), 5 nothing.
var surface_areas := {}
const AREA_CORNERS := [[0x00, 0x0C], [0x00, 0x0C], [0x06, 0x12], [0x00, 0x0C], [0x06, 0x12],
	[0x00, 0x00], [0x00, 0x0C], [0x00, 0x0C], [0x06, 0x12], [0x00, 0x0C]]  # 0x225FE
var items: Array[Item] = []
## Collision lookups, per cell index: arrays of [shape, x, z, class]. Scenery
## x/z are offsets inside the cell, structure x/z are absolute (as in the game).
var scenery_cells := {}
var structure_cells := {}
## Runtime structure records (the game builds them at 0x2205C into 0x32-byte
## records at 0x104AA0), one per structure, in map order.
var structures: Array[Structure] = []
## The launch site: of the kind-63 objects the game keeps one (picked at random
## at 0x21FC8) and turns the others into kind 60 (0x220A0). Set `launch_pick`
## (0-3) before load_map; `launch_site` is the one kept (0x17A02).
var launch_pick := 0
var launch_site: Structure = null
var _kind63 := 0  # 0x2225C
var _last_complex: Structure = null  # 0x22456: the last class 29 record built
var error := ""
var _exe: AmigaExe
var _d: PackedByteArray
var _ids := PackedInt32Array()
var _shapes: Array[Shapes.Shape]


func _w(o: int) -> int:
	var v := (_d[o] << 8) | _d[o + 1]
	return v - 0x10000 if v >= 0x8000 else v


func _l(o: int) -> int:
	var v := (_d[o] << 24) | (_d[o + 1] << 16) | (_d[o + 2] << 8) | _d[o + 3]
	return v - 0x100000000 if v >= 0x80000000 else v


func load_map(exe: AmigaExe, shapes: Array[Shapes.Shape], data: PackedByteArray) -> bool:
	_exe = exe
	_shapes = shapes
	_d = data
	if data.size() < 0x40:
		error = "map file missing"
		return false
	width = _w(2)
	height = _w(4)
	cell_size = _l(6)
	# Shape pointer table, built by the game at 0x2320A.
	var a := SHAPE_IDS
	while true:
		var v := exe.s16(a)
		a += 2
		if v == -32768:
			break
		if v >= 0:
			_ids.append(v - 1)
		else:
			_ids.append(-v - 1)
			_ids.append(-v - 1)
	_section(0, _w(0x12), true)
	_section(1, _w(0x14), false)
	_section(2, _w(0x16), true)
	return true


var _draw_map := {}  # high-detail shape id -> the one drawn now (F10, the clock)


## The shapes drawn in place of the game's own (which collisions and sizes
## keep: 0x23274 copies the high-detail shapes' +$1A / +$22 into the low ones).
func draw_shape(id: int) -> int:
	return _draw_map.get(id, id)


## 0x2320A with the list for the detail, then 0x42BC for the clock.
func set_detail(low: bool, day: bool) -> void:
	var ids := PackedInt32Array()
	var a := SHAPE_IDS_LOW if low else SHAPE_IDS
	while true:
		var v := _exe.s16(a)
		a += 2
		if v == -32768:
			break
		if v >= 0:
			ids.append(v - 1)
		else:
			ids.append(-v - 1)
			ids.append(-v - 1)
	var by_addr := {}
	for i in _shapes.size():
		by_addr[_shapes[i].addr] = i
	for k in 3:
		var first: int = SKY_SHAPES[k][2] if not day else (SKY_SHAPES[k][1] if low else SKY_SHAPES[k][0])
		var second: int = SKY_SHAPES[k][1] if day else SKY_SHAPES[k][2]
		if 62 + k * 2 + 1 < ids.size():
			ids[62 + k * 2] = by_addr.get(first, ids[62 + k * 2])
			ids[62 + k * 2 + 1] = by_addr.get(second, ids[62 + k * 2 + 1])
	_draw_map.clear()
	for i in mini(ids.size(), _ids.size()):
		if ids[i] != _ids[i] and _ids[i] >= 0 and ids[i] >= 0 and ids[i] < _shapes.size():
			_draw_map[_ids[i]] = ids[i]


## 0x42BC's test on the clock text: from "06:3" up to (not including) "21:2".
static func is_day(hour: int, minute: int) -> bool:
	var t := hour * 6 + minute / 10
	return t >= 6 * 6 + 3 and t < 21 * 6 + 2


func shape_for_type(type_offset: int) -> int:
	var i := TYPE_BASE + (type_offset >> 2)
	return _ids[i] if i >= 0 and i < _ids.size() else -1


func _section(section: int, p: int, aliases: bool) -> void:
	var count := width * height
	var lists: Array = []
	var alias := PackedInt32Array()
	alias.resize(count)
	for c in count:
		var list: Array = []
		alias[c] = -1
		if _w(p) < 0:
			if aliases:
				alias[c] = -_w(p) - 2
			p += 2
		else:
			while _w(p) >= 0:
				list.append([_w(p), _l(p + 2), _l(p + 6)])
				p += 10
			p += 2
		lists.append(list)
	for c in count:
		var src := c
		var guard := 0
		while alias[src] >= 0 and alias[src] != src and alias[src] < count and guard < 8:
			src = alias[src]
			guard += 1
		var ox := (c / height) * cell_size if section != 1 else 0
		var oz := (c % height) * cell_size if section != 1 else 0
		if section == 2:
			var areas: Array = []
			for e in lists[src]:
				var area := _surface_area(e[0], e[1], e[2])
				if not area.is_empty():
					areas.append(area)
			if not areas.is_empty():
				surface_areas[c] = areas
		for e in lists[src]:
			var it := Item.new()
			it.section = section
			it.code = e[0]
			match section:
				0:
					it.shape = shape_for_type(it.code * 8)
				1:
					if (it.code & 0x1FF) == 63:
						if _kind63 != launch_pick:
							it.code = (it.code & ~0x1FF) | 60
						_kind63 += 1
					var kind: int = it.code & 0x1FF
					it.owner = ((it.code + 0x64) & 0xFFFF) >> 9
					var rec := STRUCT_KINDS + kind * 32
					var t := _exe.s16(rec) + (_exe.s16(rec + 6) >> 2) * 2
					it.shape = shape_for_type(_exe.s16(STRUCT_TYPES + 2 + t))
					it.kind_class = _exe.s16(rec + 2)
				2:
					it.shape = shape_for_type(_exe.s16(SURFACE_KINDS + it.code * 4 + 2))
			if it.shape < 0 or it.shape >= _shapes.size():
				continue
			# Objects sit with their origin half their height above the ground
			# (long at +0x22 of the shape record).
			var half := _exe.s32(_shapes[it.shape].addr + 0x22) / 2.0
			it.pos = Vector3(ox + e[1], half, -(oz + e[2]))
			items.append(it)
			if section == 1:
				var st := _structure(it.code & 0x1FF, c, e[1], e[2])
				st.index = structures.size()
				it.structure = st.index
				st.shape = it.shape
				st.mission = it.owner
				if st.kind == 63:
					# 0x220B4: the kept site's complex becomes the target of
					# mission 21 (capture the launch site); the site itself and
					# the rejected ones carry no mission.
					launch_site = st
					st.mission = 0
					if _last_complex != null:
						_last_complex.mission = 21
				elif st.kind == 60 and (e[0] & 0x1FF) == 63:
					st.mission = 0
				if st.cls == 29:
					_last_complex = st
				structures.append(st)
			# 0x223A4: the class -1 objects (the lifts) get a lift record and no
			# structure record, so nothing hits them and nothing tests them.
			if section < 2 and not (section == 1 and it.kind_class == -1):
				var cells: Dictionary = scenery_cells if section == 0 else structure_cells
				if not cells.has(c):
					cells[c] = []
				cells[c].append([it.shape, e[1], e[2], it.kind_class, structures.size() - 1])


func _structure(kind: int, cell: int, x: int, z: int) -> Structure:
	var rec := STRUCT_KINDS + kind * 32
	var st := Structure.new()
	st.kind = kind
	st.cls = _exe.s16(rec + 2)
	st.x = x
	st.z = z
	st.y = _exe.s32(rec + 0x0A)
	st.cell = cell
	st.box = PackedInt32Array([x + _exe.s32(rec + 0x0E), x + _exe.s32(rec + 0x12),
		z + _exe.s32(rec + 0x16), z + _exe.s32(rec + 0x1A)])
	st.spawns = _exe.u8(rec + 9)
	var r := _exe.s16(rec + 4)
	st.trigger = r >= 0
	st.reload = absi(r)
	st.health = _exe.s16(rec + 6)
	st.health_max = st.health
	st.row = _exe.s16(rec)
	return st


## 0x180B2: a structure's shape by its health, every time that changes (a
## hit, a repair, a capture): the word at 0x180E0 + +$1E + (health >> 2) x 2 is
## the type offset (+$12), so a row holds the shape for health -1 (destroyed:
## the rubble, 0xFBE0, for all of them) and then one per 4 points of health;
## and +$06 = -(the shape's height / 2). The structures whose shape changed
## are queued in `reshaped` for the 3D view; the collision tests use the shape
## as it is now (0x1758C reads +$12).
func reshape(st: Structure) -> void:
	var t := _exe.s16(DAMAGE_SHAPES + st.row + (st.health >> 2) * 2)
	var id := shape_for_type(t)
	if id < 0 or id >= _shapes.size():
		return
	st.y = -(_exe.s32(_shapes[id].addr + 0x22) >> 1)
	if id == st.shape:
		return
	st.shape = id
	for o in structure_cells.get(st.cell, []):
		if o[4] == st.index:
			o[0] = id
	if not reshaped.has(st):
		reshaped.append(st)


## Port of the scenery collision test at 0x1758C. x, z and altitude are in game
## units (altitude = height of the vehicle origin above the ground); radius is
## One surface object's area (0x22578..0x2264C): the kind's area type and
## shape (0x22696), and two of the shape's corners by the type (0x225FE),
## from long coordinates (+$14 >= 0: 12-byte vertices) or, as the game reads
## them, word x and long z.
func _surface_area(code: int, x: int, z: int) -> Array:
	var type := _exe.s16(SURFACE_KINDS + code * 4)
	var id := shape_for_type(_exe.s16(SURFACE_KINDS + code * 4 + 2))
	if id < 0 or id >= _shapes.size() or type < 0 or type > 9:
		return []
	var a: int = _shapes[id].addr
	var vt := a + _exe.s16(a + 0x10)
	var out := [type]
	for b: int in AREA_CORNERS[type]:
		if _exe.s16(a + 0x14) >= 0:
			out.append(_exe.s32(vt + b * 2) + x)
			out.append(_exe.s32(vt + b * 2 + 8) + z)
		else:
			out.append(_exe.s16(vt + b) + x)
			out.append(_exe.s32(vt + b + 8) + z)
	return out


## The area type under (x, z) (0x17BC8..0x17DCC), the first that holds it,
## or -1. Coordinates are taken within the cell (& 0x7FFFF), as the game does.
func surface_at(x: int, z: int) -> int:
	var cx := x >> 19
	var cz := z >> 19
	if cx < 0 or cz < 0 or cx >= width or cz >= height:
		return -1
	var px := x & 0x7FFFF
	var pz := z & 0x7FFFF
	for ar in surface_areas.get(cx * height + cz, []):
		if _in_area(ar, px, pz):
			return ar[0]
	return -1


static func _in_area(ar: Array, x: int, z: int) -> bool:
	var c: int = ar[1]
	var c10: int = ar[2]
	var c14: int = ar[3]
	var c18: int = ar[4]
	match ar[0]:
		0, 6:
			return x <= c and z <= c10 and x >= c14 and z >= c18
		5:
			return false
	var d2 := c - x
	var d3 := x - c14
	if d2 < 0 or d3 < 0:
		return false
	match ar[0]:
		1, 7:
			return d2 >= c10 - z and d3 >= z - c18
		2, 8:
			return d2 >= z - c10 and d3 >= c18 - z
		3:
			return c10 - z >= d2 and z - c18 >= d3
		4:
			return z - c10 >= d2 and c18 - z >= d3
		9:
			return d2 >= absi(c10 - z) and d3 >= absi(z - c18)
	return false


## the long at +0x16 of the vehicle's shape. Like the original it only looks at
## objects in the vehicle's own map cell. Returns true on a hit.
func collides(x: int, z: int, altitude: int, radius: int) -> bool:
	var cx := x >> 19
	var cz := z >> 19
	if cx < 0 or cz < 0 or cx >= width or cz >= height:
		return false
	var c := cx * height + cz
	for o in scenery_cells.get(c, []):
		if _box_hit(o[0], (x & 0x7FFFF) - o[1], (z & 0x7FFFF) - o[2], altitude, radius, false):
			return true
	for o in structure_cells.get(c, []):
		# Fuel dumps (classes 0x0A and 0x1A) are driven into, not hit (0x176C2):
		# see `entered`. A dump that has been used has no shape.
		if o[0] < 0 or o[3] == 0x0A or o[3] == 0x1A:
			continue
		if _box_hit(o[0], x - o[1], z - o[2], altitude, radius, true):
			return true
	return false


## A fuel dump (class 0x0A ours, 0x1A theirs; 50 on the map) the vehicle is
## inside, by the same box test as `collides` (0x176C2), or null. The game
## tests the structures in turn and, at a dump, takes it (0x18820) and stops
## testing that vehicle for the frame.
func entered(x: int, z: int, altitude: int, radius: int) -> Structure:
	var cx := x >> 19
	var cz := z >> 19
	if cx < 0 or cz < 0 or cx >= width or cz >= height:
		return null
	for o in structure_cells.get(cx * height + cz, []):
		if o[0] < 0:
			continue
		if _box_hit(o[0], x - o[1], z - o[2], altitude, radius, true):
			if o[3] == 0x0A or o[3] == 0x1A:
				var st: Structure = structures[o[4]]
				return null if st.dead else st
			return null
	return null


## 0x18820, the dump's side: health +$16 = -1, +$06 = 0, the class word made
## negative (st.b on its high byte) and the type offset +$12 cleared, so it is
## no longer drawn or tested. The class counts (0x113B68) are left alone.
func take(st: Structure) -> void:
	st.health = -1
	st.dead = true
	st.y = 0
	st.shape = -1
	for o in structure_cells.get(st.cell, []):
		if o[4] == st.index:
			o[0] = -1
	if not reshaped.has(st):
		reshaped.append(st)


## Projectiles against scenery (0x1773E): the point must lie inside a height
## slice of an object in its cell, edges included. Structures are separate.
func shot_hits_scenery(x: int, z: int, altitude: int) -> bool:
	var c := _cell(x, z)
	if c < 0:
		return false
	for o in scenery_cells.get(c, []):
		var a := _shapes[o[0]].addr
		if altitude > _exe.s32(a + 0x22):
			continue
		var box := a + 0x30 + ((altitude >> (_exe.s16(a + 0x2E) & 63)) & 0xFFF0)
		var dx: int = (x & 0x7FFFF) - o[1]
		var dz: int = (z & 0x7FFFF) - o[2]
		if dx >= _exe.s32(box) and dx <= _exe.s32(box + 4) and dz >= _exe.s32(box + 8) \
				and dz <= _exe.s32(box + 12):
			return true
	return false


## Projectiles against structures (0x17A92), skipping `skip` (the structure
## that fired) and destroyed ones. Edges excluded; the altitude is taken 128
## units lower. Very large structures (size +0x1A over 0x500) are a cube of that
## size. Returns the structure hit, or null.
func shot_hits_structure(x: int, z: int, altitude: int, skip: Structure) -> Structure:
	var c := _cell(x, z)
	if c < 0:
		return null
	var alt := altitude - 0x80
	for o in structure_cells.get(c, []):
		var st: Structure = structures[o[4]]
		if st == skip or st.dead:
			continue
		var a := _shapes[o[0]].addr
		var size := _exe.s32(a + 0x1A)
		var dx: int = x - o[1]
		var dz: int = z - o[2]
		if size > 0x500:
			if absi(dx) <= size and absi(dz) <= size and alt >= 0 and alt <= size * 2:
				return st
			continue
		if alt < 0 or alt >= _exe.s32(a + 0x22):
			continue
		var shift := _exe.s16(a + 0x2E)
		if shift == 0:
			continue
		var box := a + 0x30 + ((alt >> (shift & 63)) & 0xFFF0)
		if dx > _exe.s32(box) and dx < _exe.s32(box + 4) and dz > _exe.s32(box + 8) \
				and dz < _exe.s32(box + 12):
			return st
	return null


## The structures in one map cell, in map order (built on first use; they do
## not move).
func structures_in(cell: int) -> Array:
	if _by_cell.is_empty():
		for st in structures:
			if not _by_cell.has(st.cell):
				_by_cell[st.cell] = []
			_by_cell[st.cell].append(st)
	return _by_cell.get(cell, [])


var _by_cell := {}


## The cell list 0x113052 (built with the structures, 0x22372): the first
## structure of each run of structures in one cell, and the cell.
## The list at 0x113052 (0x2235E, built with the structures): one 6-byte
## entry [structure, cell] for each structure of classes 0 (control towers),
## 4 and 0x14 (factories), 5 and 0x15 (mines) and 0x1D (complexes), in map
## order, except one in the same cell as the entry before it. It ends at the
## shape table 0x113214, so it holds 75: the map has 96 such structures and
## the ones past the 75th are not listed (the game flashes the background
## colour, 0x22388, and goes on). 0x178D6 works through it (Combat.repair_pass).
const REPAIR_CLASSES := [0, 4, 5, 0x14, 0x15, 0x1D]
const REPAIR_MAX := (0x113214 - 0x113052) / 6


func repair_list() -> Array:
	if _repair_list.is_empty():
		for st in structures:
			if not st.cls in REPAIR_CLASSES:
				continue
			if _repair_list.size() >= REPAIR_MAX:
				repair_dropped += 1
				continue
			if _repair_list.is_empty() or _repair_list[-1][1] != st.cell:
				_repair_list.append([st, st.cell])
	return _repair_list


var repair_dropped := 0  # structures past the list's end


var _repair_list := []


func _cell(x: int, z: int) -> int:
	var cx := x >> 19
	var cz := z >> 19
	if cx < 0 or cz < 0 or cx >= width or cz >= height:
		return -1
	return cx * height + cz


## Shape record: +0x22 long height, +0x2E word shift, +0x30 one box of four
## longs (x min, x max, z min, z max) per height slice.
func _box_hit(shape: int, dx: int, dz: int, altitude: int, radius: int, skip_shiftless: bool) -> bool:
	var a := _shapes[shape].addr
	if altitude > _exe.s32(a + 0x22):
		return false
	var shift := _exe.s16(a + 0x2E)
	if skip_shiftless and shift == 0:
		return false
	var box := a + 0x30 + ((altitude >> (shift & 63)) & 0xFFF0)
	return dx + radius > _exe.s32(box) and dx - radius < _exe.s32(box + 4) \
		and dz + radius > _exe.s32(box + 8) and dz - radius < _exe.s32(box + 12)
