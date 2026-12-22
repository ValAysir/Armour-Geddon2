class_name GroundVehicle
extends RefCounted
## Port of the original's five ground movement models: tracked (routines at
## 0x13884, 0x13900, 0x1387E), wheeled (0x13976) and hover (0x139F8), with the
## throttle at 0x14E6C/0x14EBA/0x14EBE, heading matrix at 0x13B54, forward step
## at 0x1F162 and crash response at 0x17550.
## All state is integer, in the game's own units, and one call to tick() is one
## game frame. Vehicle record fields in the original are noted as +$xx.
## The frame rate is GameClock's (see game_clock.gd).

const DESIGNS := 0x25C78  # 0x22-byte records; 0-8 are the nine vehicles
const DESIGN_SIZE := 0x22
const SIN_TABLE := 0x2508A  # 1024 words, 0x4000 = 1.0
const COS_TABLE := 0x2528A
const ANGLE_UNITS := 2048  # one full turn
const MAX_THROTTLE := 0x400  # +$B8
const DEAD_ZONE := 0x20
enum Model { TRACKED, WHEELED, HOVER }
## Design index -> [movement model, acceleration per frame].
const MODELS := {
	0: [Model.TRACKED, 3], 1: [Model.TRACKED, 5], 2: [Model.TRACKED, 3],
	3: [Model.WHEELED, 5], 4: [Model.HOVER, 10],
}
const NAMES := {0: "Vindicator heavy tank", 1: "Seeker light tank", 2: "Groundhog",
	3: "Resource transport", 4: "Hovajet"}
const HOVER_HEIGHT := 0x96  # +$C8 climbs to this, 8 units per frame
const DRAG_BASE := 1000

var design := 1
var shape := 0
var x := 0  # +$02
var z := 0  # +$0A
var heading := 0  # +$6A
var throttle := 0  # +$C0  wanted speed
var throttle_max := MAX_THROTTLE  # +$B8: less after hits on the engine (0x19BB0)
var speed := 0  # +$C2  current speed
var speed_factor := 0  # +$E0
var accel := 5
var model := Model.TRACKED
var mass := 1  # +$CE at launch: the design stage's word +$04 (0x1C39E)
var load_weight := 0  # the rest of +$CE: the load (0x1C440)
var fuel_weight := 0  # +$D2 >> 8 (Strategy.burn; full until then)
var hover := 0  # +$C8  height above the resting position
## +$91: on the ground in water (Strategy.surface_pass). Then the stick does not
## move the throttle (0x14E76 / 0x14EC8 -> 0x14EA4) while the surface pass
## halves it each frame, and once the speed is 0 the vehicle is lost:
## "DESTROYED IN WATER" (0x14EAA), an explosion, gone (`drowned`).
var in_water := false
var drowned := false
## +$0E bit 7: the engine runs (\ toggles it, 0x20C08; a launch leaves it off,
## 0x1C4B2). Off, the throttle does not move (0x14ED6), a tracked vehicle only
## turns while it still rolls (0x138B6 / 0x1392C) and a hovercraft settles and
## grips the ground (0x13A5C). Out of fuel it does not drive (0x14E7C).
var engine := true
var _vx_fixed := 0  # hover velocity, 16.16 fixed point (+$2C/+$32)
var _vz_fixed := 0  # (+$30/+$36)
var _base_altitude := 0
var step := 0  # +$28  distance moved in the last frame
var vel_x := 0  # +$2C
var vel_z := 0  # +$30
var altitude := 0  # +$40  half the shape height
var radius := 0  # shape +$16
var _exe: AmigaExe
var _map: WorldMap
var _shapes: Array[Shapes.Shape]
## Autopilot (0x324E / 0x2C88): +$1F, the target number (negative once
## reached; it keeps steering round it), its position, and the avoidance
## state kept in the slot record (+$D2 direct-steering flag, +$D3 octant).
var target := 0
var target_x := 0
var target_z := 0
var avoid_direct := 0
var avoid_octant := 0


func _init(exe: AmigaExe, map: WorldMap, shapes: Array[Shapes.Shape], design_index: int) -> void:
	_exe = exe
	_map = map
	_shapes = shapes
	design = design_index
	var rec := DESIGNS + design * DESIGN_SIZE
	speed_factor = exe.s16(rec + exe.s16(rec + 4) + 0x14)
	shape = map.shape_for_type(exe.s16(rec + 8))
	model = MODELS[design][0]
	accel = MODELS[design][1]
	mass = exe.u16(rec + exe.s16(rec + 4) + 4)
	fuel_weight = exe.s16(rec + exe.s16(rec + 4) + 0x0C)  # the capacity << 8 >> 8
	_base_altitude = exe.s32(shapes[shape].addr + 0x22) >> 1
	altitude = _base_altitude
	radius = exe.s32(shapes[shape].addr + 0x16)


## stick_x, stick_y: -127..127 as the original's joystick reader gives them
## (right and forward positive here).
func tick(stick_x: int, stick_y: int) -> void:
	if model == Model.HOVER:
		_tick_hover(stick_x, stick_y)
		return
	_throttle(stick_y, -(MAX_THROTTLE >> 1))
	step = (speed * speed_factor) >> 8
	if model == Model.TRACKED:
		# A quarter of the stick per frame, even when stopped, if the engine runs.
		if engine or speed != 0:
			heading = (heading - (stick_x >> 2)) & 0xFFFF
	elif step != 0 and stick_x != 0:
		# Wheeled: the turn grows with speed and reverses when backing up.
		var product := stick_x * step
		var turn := _s16(product >> 8) >> 3
		turn += 8 if product > 0 else -8
		heading = (heading - turn) & 0xFFFF
	# Forward step along the heading (third row of the matrix: -sin, 0, cos).
	var a := heading & 0x7FE
	vel_x = (step * -_exe.s16(SIN_TABLE + a)) >> 14
	vel_z = (step * _exe.s16(COS_TABLE + a)) >> 14
	x += vel_x
	z += vel_z


## Throttle (0x14EC0 / 0x14E72): the stick moves the wanted speed, and the
## current speed follows it; changes that reduce |speed| are doubled.
func _throttle(stick_y: int, lowest: int) -> void:
	throttle = clampi(throttle, -throttle_max, throttle_max)  # 0x19BC8 on a hit
	lowest = maxi(lowest, -throttle_max)
	if in_water and speed == 0:
		drowned = true
		return
	var want := clampi(throttle + stick_y, lowest, throttle_max) if engine and not in_water else throttle
	throttle = want
	if want > -DEAD_ZONE and want < DEAD_ZONE:
		want = 0
	if want < speed:
		speed = maxi(speed - (accel * 2 if speed >= 0 else accel), want)
	elif want > speed:
		speed = mini(speed + (accel * 2 if speed < 0 else accel), want)


## Hover model (0x139F8): engine thrust along the heading, drag against the
## forward and the sideways speed separately, divided by the vehicle's mass.
func _tick_hover(stick_x: int, stick_y: int) -> void:
	_throttle(stick_y, 0)  # no reverse
	var grip := 0
	if engine:
		if hover < HOVER_HEIGHT:
			hover += 8
	elif hover > 0:
		hover -= 8
	else:
		grip = 0x10000  # 0x13A56: resting with the engine off
	altitude = _base_altitude + hover
	if hover != 0:
		heading = (heading + ((-stick_x) >> 1)) & 0xFFFF  # half the stick per frame
	var a := heading & 0x7FE
	var sn := _exe.s16(SIN_TABLE + a)
	var cs := _exe.s16(COS_TABLE + a)
	# Velocity in the vehicle's own frame (0x7840).
	var side := (vel_x * cs + vel_z * sn) >> 14
	var forward := (-vel_x * sn + vel_z * cs) >> 14
	step = forward
	var force_forward := _drag(forward, grip) + speed_factor * speed
	var force_side := _drag(side, grip)
	# Back to world axes (0x1F026) and into the 16.16 velocity (0x1C666).
	_vx_fixed += _divide(_mul14(force_side, cs) + _mul14(force_forward, -sn))
	_vz_fixed += _divide(_mul14(force_side, sn) + _mul14(force_forward, cs))
	vel_x = _vx_fixed >> 16
	vel_z = _vz_fixed >> 16
	x += vel_x
	z += vel_z


func _drag(v: int, grip := 0) -> int:
	if v == 0:
		return 0
	var d := ((v * v + grip) >> 2) + DRAG_BASE
	return -d if v > 0 else d


static func _mul14(value: int, factor: int) -> int:
	var p := (absi(value) * absi(factor)) >> 14
	return p if (value < 0) == (factor < 0) else -p


## Only the Hovajet's routine divides by the mass (0x13B06): (+$D2 >> 8) +
## +$CE as one word, unsigned.
func mass_word() -> int:
	return maxi((fuel_weight + mass + load_weight) & 0xFFFF, 1)


func _divide(force: int) -> int:
	var q := (absi(force) << 16) / mass_word()
	return -q if force < 0 else q


static func _s16(v: int) -> int:
	v &= 0xFFFF
	return v - 0x10000 if v >= 0x8000 else v


## Crash response for ground vehicles (0x17550): undo the last move and stop.
func crash() -> void:
	x -= vel_x
	z -= vel_z
	vel_x = 0
	vel_z = 0
	_vx_fixed = 0
	_vz_fixed = 0
	throttle = 0
	speed = 0


func heading_radians() -> float:
	return (heading & 0x7FF) * TAU / ANGLE_UNITS


# --- Autopilot (0x2C88) ---------------------------------------------------------

const AVOID_A := 0x2FE4  # 16x16 headings round an obstacle, octants 0, 2, 4, 6
const AVOID_B := 0x30E4  # and 1, 3, 5, 7
const OCTANT := 0x2D8E  # 12 bytes: octant from the target's direction
const TURN_TABLE := 0x2FB2  # turn by how far off the nose the target is
const ARRIVE := 0x1900


func set_target(n: int, tx: int, tz: int) -> void:
	target = n
	target_x = tx
	target_z = tz


## The stick the autopilot gives (full throttle and a turn), as the stick
## values tick() takes for this model; `reached` is called the first time the
## target comes within ARRIVE.
func autopilot(reached: Callable) -> Vector2i:
	var d3 := _autopilot_turn(reached)
	match model:
		Model.TRACKED:
			return Vector2i(d3 * 4, MAX_THROTTLE)  # tick turns by stick >> 2 (0x138B2)
		Model.HOVER:
			return Vector2i(d3 * 8, MAX_THROTTLE)  # $76 = -d3 x 4 (0x13A12)
		_:
			return Vector2i(d3, MAX_THROTTLE)  # wheeled: d3 itself (0x1399C)


## 0x2C88: the nearest thing in the vehicle's map cell (edge distance:
## the larger of |dx| and |dz| less its radius), structures first, then
## scenery. Near one, a 16x16 table round it (indexed by where we are, in
## quarters of its radius, at least 0xC80, and by the octant the target lies
## in, which sticks while avoiding) gives the heading to take; otherwise, or
## off the table, steer straight at the target (0x2F60).
func _autopilot_turn(reached: Callable) -> int:
	var cell := _map._cell(x, z)
	var best := 0x7FFFFFFF
	var ox := 0
	var oz := 0
	var orad := 0
	var found := 0
	if cell >= 0:
		for o in _map.structure_cells.get(cell, []):
			if o[0] < 0:
				continue  # a used fuel dump (WorldMap.take)
			var d: int = maxi(absi(o[1] - x), absi(o[2] - z)) - _exe.s32(_shapes[o[0]].addr + 0x16)
			if d < best:
				best = d
				ox = o[1]
				oz = o[2]
				orad = _exe.s32(_shapes[o[0]].addr + 0x16)
				found = 1
		for o in _map.scenery_cells.get(cell, []):
			var d: int = maxi(absi(o[1] - (x & 0x7FFFF)), absi(o[2] - (z & 0x7FFFF))) \
				- _exe.s32(_shapes[o[0]].addr + 0x16)
			if d < best:
				best = d
				ox = o[1]
				oz = o[2]
				orad = _exe.s32(_shapes[o[0]].addr + 0x16)
				found = -1
	if found != 0:
		var d6 := 0
		var dx := target_x - x
		var dz := target_z - z
		if dx < 0:
			dx = -dx
			d6 += 1
		if dz < 0:
			dz = -dz
			d6 += 2
		if (dz >> 1) > dx:
			d6 += 4
		elif (dx >> 1) > dz:
			d6 += 8
		d6 = _exe.u8(OCTANT + d6)
		if avoid_direct < 0 or avoid_octant < 0 or ((d6 - avoid_octant) & 0xFF) == 7:
			avoid_octant = d6
		var q := maxi(orad, 0x3200) >> 2
		var sx := x if found > 0 else (x & 0x7FFFF)
		var sz := z if found > 0 else (z & 0x7FFFF)
		var a := (sx - ox) / q  # divs: overflow beyond a word goes straight
		var b := (sz - oz) / q
		if absi(a) < 0x8000 and absi(b) < 0x8000:
			var h := _avoid(a, b)
			if h >= 0:
				avoid_direct = 0
				var diff := h - (heading & 0x7FF)
				if diff == 0:
					return 0
				if diff > 0:
					if diff > 0x400:
						diff -= 0x800
					diff >>= 6
					if diff == 0:
						diff = 1
				else:
					if diff < -0x400:
						diff += 0x800
					diff >>= 6
				return -diff
	# 0x2F60: straight at it.
	avoid_direct = -1
	if maxi(absi(target_x - x), absi(target_z - z)) <= ARRIVE and target > 0:
		target = -target
		reached.call()
	var a2 := heading & 0x7FE
	var sn := _exe.s16(SIN_TABLE + a2) / 16384.0
	var cs := _exe.s16(COS_TABLE + a2) / 16384.0
	var v := Vector2(target_x - x, target_z - z)
	while maxf(absf(v.x), absf(v.y)) >= 0x8000:
		v /= 2.0
	var side := floori((v.x * cs + v.y * sn) / 4.0)  # right row (cos, 0, sin)
	var ahead := floori((-v.x * sn + v.y * cs) / 4.0)  # forward row (-sin, 0, cos)
	var k := 0
	var d5 := absi(side)
	for i in 10:
		if d5 >= ahead:
			break
		k += 1
		d5 = _s16((d5 * 2) & 0xFFFF)
	var turn := _exe.s16(TURN_TABLE + k * 2)
	return turn if side > 0 else -turn


## The avoidance table for the sticky octant (0x2E5E): mirror and swap the
## position into the table's frame; 0xFF or off the table = none.
func _avoid(a: int, b: int) -> int:
	var o := avoid_octant & 7
	var tbl := AVOID_A if o % 2 == 0 else AVOID_B
	var base := (o >> 1) * 0x200
	var u := a
	var v := b
	match o >> 1:
		0:
			u = a + 8
			v = b + 8
		1:
			u = -b + 8
			v = a + 8
		2:
			u = -a + 8
			v = -b + 8
		3:
			u = b + 8
			v = -a + 8
	if u < 0 or u > 15 or v < 0 or v > 15:
		return -1
	var e := _exe.u8(tbl + v * 16 + u)
	if e == 0xFF:
		return -1
	return (-(e * 8 + base)) & 0x7FF
