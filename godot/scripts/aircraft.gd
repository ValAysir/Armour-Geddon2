class_name Aircraft
extends RefCounted
## Port of the original's fixed-wing flight model. One call to tick() is one
## game frame. The fighter (state 8, 0x156C8, forces at 0x158CA) and the bomber
## (state 7, 0x15B4C, forces at 0x15D46) are the same code with different
## constants; those are collected in FLIGHT below.
##
## Taken from the original exactly: throttle, thrust (with its altitude limit),
## drag on each body axis, the lift tables and stall, gravity, mass with fuel
## and the near-ground mass reduction, control rates, ground roll and the
## landing/crash checks. Positions, velocities and forces are integers in game
## units (y is down, as in the game).
##
## The attitude is the game's: three angles, pitch +$68, heading +$6A and roll
## +$6C, and the matrix at +$54 built from them (0x1E604, `mat`, 0x4000 = 1.0).
## In the air 0x16006 turns two reference vectors through the old matrix and
## the frame's three small rotations and reads the new angles back with the
## game's square root (0x16230) and arctangent table (0x1626E). Turning into
## and out of the body axes (0x7840, 0x1F026, 0x74B0), the divide into the
## 16.16 velocity (0x1C664) and the angle of attack and sideslip (0x16202) are
## the game's integer arithmetic too, so the same inputs give the same frames.
## `right`, `down` and `fwd` are the matrix rows as floats, for drawing and
## for the code that only reads them.
## Mass: one word, (total fuel +$D2 >> 8) + +$CE (the airframe plus the load),
## less the ground effect for the jets, divided unsigned (0x1C664). The fuel
## and the load weight are set from outside every frame (Strategy.burn / load_weight).

const SIN_TABLE := 0x2508A
const COS_TABLE := 0x2528A
const ATAN_TABLE := 0x162FC  # 0x1626E: the angle (0x200 a quarter turn) for x / 0x4000, by x >> 5
const UNIT := TAU / 2048.0  # the game's angle unit
const MAX_THROTTLE := 0x400
const DEAD_ZONE := 0x20
const GRAVITY := 0xC0000  # 12 units per frame squared, 16.16
const NAMES := {5: "Knockout bomber", 6: "Single seat fighter", 7: "Firefly jetheli",
	8: "Recon/defence unit"}
## Per-design constants, keyed by design record. Everything not listed here is
## identical in the two routines.
##   accel: engine response per frame (throttle entry 0x14E68 / 0x14E6E)
##   lift_low, lift_high: lift coefficient tables (16 and 14 words)
##   drag_shift: forward drag = forward^2 >> drag_shift
##   ground_drag: extra forward drag while rolling on the ground
##   side_shift: side speed is shifted left this much (as a 16-bit word) before squaring
##   ceiling: thrust falls away once y + ceiling <= 0
##   ground_effect: mass is reduced by (ground_effect + y) this close to the ground
##     (a word: a fighter with less than about 400 of fuel weight on the
##     runway wraps to some 65000 and hardly moves, as in the game)
##   slip_speed: the nose follows sideslip only below this forward speed
##   slip_shift: strength of that pull (>> slip_shift)
##   bank_mul, bank_shift, bank_round: turn from bank = (b * mul [+1 if b < 0 and round]) >> shift
##   roll_limit: crash when rolling on the ground faster than this
##   arrive_range: how close the autopilot counts as arrived (see set_target)
##   flag_d0_drag: the brake's drag (+$D0); not used yet (+$92 is left clear):
##   flag_92_drag, roll_limit_92.
const FLIGHT := {
	6: {"accel": 5, "lift_low": 0x15B10, "lift_high": 0x15B30, "drag_shift": 6,
		"ground_drag": 2000, "side_shift": 0, "ceiling": 0x14B6E9, "ground_effect": 0x1400,
		"slip_speed": 1000, "slip_shift": 12, "bank_mul": 1, "bank_shift": 1, "bank_round": true,
		"roll_limit": 0x5B5, "roll_limit_92": 0x491, "flag_d0_drag": 10000, "flag_92_drag": 5000,
		"arrive_range": 0x1900},
	5: {"accel": 10, "lift_low": 0x15F96, "lift_high": 0x15FB6, "drag_shift": 5,
		"ground_drag": 1000, "side_shift": 2, "ceiling": 0x17AC78, "ground_effect": 0x1E00,
		"slip_speed": 0x7FFF, "slip_shift": 11, "bank_mul": 3, "bank_shift": 3, "bank_round": false,
		"roll_limit": 0x6D9, "roll_limit_92": 0x5B5, "flag_d0_drag": 30000, "flag_92_drag": 10000,
		"arrive_range": 0x3200},
}

var design := 6
var shape := 0
var x := 0
var y := 0  # negative is up
var z := 0
var throttle := 0  # +$C0
var throttle_max := MAX_THROTTLE  # +$B8: less after hits on the engine (0x19BB0)
var speed := 0  # +$C2  engine output
var speed_factor := 0  # +$E0
var base_mass := 0  # +$CE at launch: the design stage's word +$04 (0x1C39E)
var load_weight := 0  # the rest of +$CE: each entry's count x its stage word +$04 (0x1C440)
var fuel_weight := 0  # +$D2 >> 8: all the fuel on board, tanks too (full until weighed)
var half_height := 0  # +$40
var radius := 0
var on_ground := true  # +$CC
var forward_speed := 0  # +$28
var attack := 0  # +$CA  angle of attack, signed game angle units
var sideslip := 0
var heading := 0  # +$6A
var pitch := 0  # +$68: positive nose down; on the ground 0, or 0x401..0x7FF = nose up
var roll := 0  # +$6C: negative is the right wing down; 0 on the ground
var mat := [0x4000, 0, 0, 0, 0x4000, 0, 0, 0, 0x4000]  # +$54: rows right, down, forward
var right := Vector3.RIGHT  # body axes in game world axes
var down := Vector3.UP  # (0, 1, 0): y is down
var fwd := Vector3.BACK  # (0, 0, 1)
var crashed := ""
## +$91: on the ground in water (Strategy.surface_pass, 0x17B80). On the
## ground in water an aircraft sinks: "HAS SUNK" (0x157A2 / 0x15C26 -> 0x15FD2,
## then the crash landing's slide).
var in_water := false
## +$0E bit 7: the engine runs. Off, the throttle does not move (0x14E84); the
## autopilot starts it (0x16BBA / 0x16CD6). Fuel is not modelled.
var engine := true
## +$D0: the air brake (Backspace, 0x20C42); the fighter and bomber add
## forward^2 >> 3 + `flag_d0_drag` to their drag (0x15910 / 0x15D8C).
var brake := false
var k: Dictionary  # this design's entry in FLIGHT
## Steer-to-target mode (autopilot), see set_target().
var target := 0  # +$1F: 0 off, 1 heading for the waypoint, -1 arrived (keeps circling it)
var target_x := 0
var target_z := 0
var cruise_y := 0  # +$D4 of the vehicle's slot record (0x50EDA + $84): height to hold
var _v := [0, 0, 0]  # velocity, 16.16 fixed
var _exe: AmigaExe


func _init(exe: AmigaExe, map: WorldMap, shapes: Array[Shapes.Shape], design_index: int) -> void:
	_exe = exe
	design = design_index
	k = FLIGHT.get(design, {})  # empty for the rotorcraft subclass
	var rec := GroundVehicle.DESIGNS + design * GroundVehicle.DESIGN_SIZE
	var sub := rec + exe.s16(rec + 4)
	speed_factor = exe.s16(sub + 0x14)
	base_mass = exe.u16(sub + 4)
	fuel_weight = exe.s16(sub + 0xC)
	shape = map.shape_for_type(exe.s16(rec + 8))
	half_height = exe.s32(shapes[shape].addr + 0x22) >> 1
	radius = exe.s32(shapes[shape].addr + 0x16)
	y = -half_height
	_set_ground_axes()


func velocity() -> Vector3i:
	return Vector3i(_v[0] >> 16, _v[1] >> 16, _v[2] >> 16)


## stick_x: right positive. stick_y: pull back positive. rudder: right positive.
## throttle_in: up positive. All -127..127.
func tick(stick_x: int, stick_y: int, rudder: int, throttle_in: int) -> void:
	crashed = ""
	if target != 0:
		engine = true
	_throttle(throttle_in, k.accel)
	_forces()
	var v := mini(forward_speed, 1500)
	if on_ground:
		_ground_controls(stick_x, stick_y, v)
	else:
		if target != 0:
			var a := _autopilot(k.arrive_range)
			stick_x = a.x
			stick_y = a.y
		_air_controls(stick_x, stick_y, rudder, v)
	_ground_contact()


## Throttle (0x14E64..0x14E70): range 0..0x400, engine follows by `accel` per
## frame (twice that when slowing).
func _throttle(throttle_in: int, accel: int) -> void:
	throttle = mini(throttle, throttle_max)  # 0x19BC8 on a hit
	var want := clampi(throttle + throttle_in, 0, throttle_max) if engine else throttle
	throttle = want
	if want < DEAD_ZONE:
		want = 0
	if want < speed:
		speed = maxi(speed - accel * 2, want)
	elif want > speed:
		speed = mini(speed + accel, want)


## Steer-to-target mode. In the game +$1F picks the target: 1-5 are waypoints
## set on the map (0x32BA turns their map pixels into world positions), 6 and up
## another vehicle, followed as it moves (0x3260). Choosing one stores the
## current height as the height to hold (0x10220, 0x20AA8). While it is set the
## aircraft's routine calls 0x324E and, if a target is still there, 0x16CD0
## (0x16BB4 for the jetheli), which replaces the stick input and sets full
## throttle. Here a waypoint is a world position; to follow something, keep
## updating target_x / target_z.
func set_target(x_at: int, z_at: int, n := 1) -> void:
	target = n
	target_x = x_at
	target_z = z_at
	cruise_y = y


func clear_target() -> void:
	target = 0


## The target's offset in the aircraft's own axes (0x78E0: scaled down to fit
## 16 bits first, then turned with the matrix; only the ratios matter).
func _target_local() -> Vector3i:
	var d := Vector3i(target_x - x, -y, target_z - z)
	while maxi(absi(d.x), maxi(absi(d.y), absi(d.z))) >= 0x8000:
		d = Vector3i(d.x >> 1, d.y >> 1, d.z >> 1)
	var f := Vector3(d)
	return Vector3i(floori(f.dot(right) / 4.0), floori(f.dot(down) / 4.0), floori(f.dot(fwd) / 4.0))


## Arrival (0x16D04..0x16D24): within `arrive` on x and on z. The first time,
## +$1F turns negative and the game shows a message (0x31E4); the steering
## carries on, so it circles the point.
func _check_arrival(arrive: int) -> void:
	if target > 0 and maxi(absi(target_x - x), absi(target_z - z)) <= arrive:
		target = -target


## Stick x from the target's side offset (0x16D46 for the fixed-wing aircraft
## and the recon unit, 0x16C2E for the jetheli). Dead ahead (side within
## forward >> shift): roll back toward level, stick = roll clamped to +-level.
## Otherwise bank toward it with +-turn until the roll reaches +-limit.
static func _steer_x(side: int, ahead: int, roll_now: int, shift: int, level: int, turn: int,
		limit: int) -> int:
	var f := ahead >> shift
	var to_right: bool
	if f < 0:
		to_right = side >= 0
	elif side > f:
		to_right = true
	elif -side > f:
		to_right = false
	else:
		return clampi(roll_now, -level, level)
	if to_right:
		return turn if roll_now > -limit else 0
	return -turn if roll_now < limit else 0


## Signed roll and pitch angles in game units (+$6C, +$68, as 0x16D34 reads
## them: & 0x7FF, less 0x800 above 0x400): negative roll is the right wing
## down, positive pitch is the nose down.
func _roll_angle() -> int:
	var r := roll & 0x7FF
	return r - 0x800 if r > 0x400 else r


func _pitch_angle() -> int:
	var a := pitch & 0x7FF
	return a - 0x800 if a > 0x400 else a


## 0x16CD0: full throttle, bank toward the target, and pitch to hold cruise_y:
## stick y = ((y - cruise_y) >> 5) + pitch, unclamped.
func _autopilot(arrive: int) -> Vector2i:
	throttle = throttle_max  # 0x16CEC: move.w +$B8, +$C0
	_check_arrival(arrive)
	var l := _target_local()
	var r := _roll_angle()
	var sx := _steer_x(l.x, l.z, r, 5, 0x20, 0x14, 0x64)
	var sy := _word(_word((y - cruise_y) >> 5) + _pitch_angle())
	return Vector2i(sx, sy)


## 0x7840: a vector of words turned into the body axes with the matrix:
## each row times the vector, as a long, >> 14, kept as a word.
func _local(v: Vector3i) -> Vector3i:
	var a := _word(v.x)
	var b := _word(v.y)
	var c := _word(v.z)
	return Vector3i(_word(_s32(mat[0] * a + mat[1] * b + mat[2] * c) >> 14),
		_word(_s32(mat[3] * a + mat[4] * b + mat[5] * c) >> 14),
		_word(_s32(mat[6] * a + mat[7] * b + mat[8] * c) >> 14))


## 0x74B0: words from the body axes back to the world (the matrix's columns).
func _world_words(v: Vector3i) -> Vector3i:
	var a := _word(v.x)
	var b := _word(v.y)
	var c := _word(v.z)
	return Vector3i(_word(_s32(a * mat[0] + b * mat[3] + c * mat[6]) >> 14),
		_word(_s32(a * mat[1] + b * mat[4] + c * mat[7]) >> 14),
		_word(_s32(a * mat[2] + b * mat[5] + c * mat[8]) >> 14))


## 0x1F026: longs from the body axes to the world, each product by 0x1F0A6.
func _world_longs(f0: int, f1: int, f2: int) -> Array:
	return [_s32(_mul14(f0, mat[0]) + _mul14(f1, mat[3]) + _mul14(f2, mat[6])),
		_s32(_mul14(f0, mat[1]) + _mul14(f1, mat[4]) + _mul14(f2, mat[7])),
		_s32(_mul14(f0, mat[2]) + _mul14(f1, mat[5]) + _mul14(f2, mat[8]))]


## 0x1F0A6: a long times a word / 0x4000 on the magnitudes, the high and low
## words of the long multiplied apart; the sign put back after. If the high
## part overflows when shifted (asl.l #2 sets V) the routine returns that
## shifted part as it stands, without the low part or the sign.
static func _mul14(a: int, w: int) -> int:
	a = _s32(a)
	w = _word(w)
	var neg := (a < 0) != (w < 0)
	var m := absi(a) & 0xFFFFFFFF
	var n := absi(w)
	var hi := ((m >> 16) * n) & 0xFFFFFFFF
	var top := hi >> 29
	if top != 0 and top != 7:
		return _s32(hi << 2)
	var r := _s32((hi << 2) + ((((m & 0xFFFF) * n) >> 14) & 0x3FFFF))
	return _s32(-r) if neg else r


static func _s32(v: int) -> int:
	v &= 0xFFFFFFFF
	return v - 0x100000000 if v >= 0x80000000 else v


func _sin(angle: int) -> int:
	return _exe.s16(SIN_TABLE + (angle & 0x7FE))


func _cos(angle: int) -> int:
	return _exe.s16(COS_TABLE + (angle & 0x7FE))


## a x b / 16384 the way the game does it (muls, swap, rol #2), kept as a word.
static func _m(a: int, b: int) -> int:
	return _word((a * b) >> 14)


## 0x1E604: the nine words of the matrix from pitch, heading and roll.
static func matrix_words(exe: AmigaExe, p: int, h: int, r: int) -> Array:
	var sp := exe.s16(SIN_TABLE + (p & 0x7FE))
	var cp := exe.s16(COS_TABLE + (p & 0x7FE))
	var sh := exe.s16(SIN_TABLE + (h & 0x7FE))
	var ch := exe.s16(COS_TABLE + (h & 0x7FE))
	var sr := exe.s16(SIN_TABLE + (r & 0x7FE))
	var cr := exe.s16(COS_TABLE + (r & 0x7FE))
	var srsh := _m(sr, sh)
	var shcr := _m(sh, cr)
	var crch := _m(cr, ch)
	var chsr := _m(ch, sr)
	return [
		_word(crch - _m(sp, srsh)), _m(-sr, cp), _word(_m(sp, chsr) + shcr),
		_word(_m(sp, shcr) + chsr), _m(cr, cp), _word(srsh - _m(sp, crch)),
		_m(-cp, sh), sp, _m(cp, ch)]


## The matrix at +$54 from pitch, heading and roll (0x1E604). Rows are the
## body's right, down and forward axes in world coordinates, 0x4000 = 1.0.
func _build_matrix() -> void:
	mat = matrix_words(_exe, pitch, heading, roll)
	right = Vector3(mat[0], mat[1], mat[2]) / 16384.0
	down = Vector3(mat[3], mat[4], mat[5]) / 16384.0
	fwd = Vector3(mat[6], mat[7], mat[8]) / 16384.0


## 0x16230: the square root of a long, found bit by bit as a word.
static func _isqrt(d0: int) -> int:
	if d0 == 0:
		return 0
	var d1 := 0x8000
	var d2 := 0x20000000
	if d0 < d2:
		while true:
			d2 >>= 2
			d1 >>= 1
			if d0 >= d2:
				break
	d2 = d1 >> 1
	if d2 == 0:
		return d1
	while true:
		var d3 := (d1 * d1) & 0xFFFFFFFF
		if d3 == d0:
			return d1
		if d3 < d0:
			d1 = (d1 + d2) & 0xFFFF
		else:
			d1 = (d1 - d2) & 0xFFFF
		d2 >>= 1
		if d2 == 0:
			break
	return d1


## divs.w: a long by a word, the quotient a word; on overflow the register
## is left alone, so its low word is what comes out.
static func _divs(n: int, d: int) -> int:
	d = _word(d)
	if d == 0:
		return 0
	var q := absi(n) / absi(d)
	if (n < 0) != (d < 0):
		q = -q
	if q < -0x8000 or q > 0x7FFF:
		return _word(n)
	return q


## 0x16202: (a, b) scaled to length 0x4000 with 0x16230; both zero gives
## (0x4000, 0). Returns [a, b] (d5, d6).
static func _norm(a: int, b: int) -> Array:
	a = _word(a)
	b = _word(b)
	if a == 0 and b == 0:
		return [0x4000, 0]
	var l := _isqrt(_s32(a * a + b * b))
	return [_divs(_s32(a << 16) >> 2, l), _divs(_s32(b << 16) >> 2, l)]


## 0x1626E: the angle of (sine-like d0, cosine-like d1), 0x800 a turn, from
## the table of the smaller one (index its value >> 5).
func _atan(d0: int, d1: int) -> int:
	d0 = _word(d0)
	d1 = _word(d1)
	if d0 >= 0:
		if d1 >= 0:
			if d0 > d1:
				return _word(0x200 - _at(d1))
			return _at(d0)
		d1 = _word(-d1)
		if d0 > d1:
			return _word(0x200 + _at(d1))
		return _word(0x400 - _at(d0))
	d0 = _word(-d0)
	if d1 >= 0:
		if d0 > d1:
			return _word(-0x200 + _at(d1))
		return _word(-_at(d0))
	d1 = _word(-d1)
	if d0 > d1:
		return _word(-0x200 - _at(d1))
	return _word(_at(d0) - 0x400)


func _at(v: int) -> int:
	return _exe.s16(ATAN_TABLE + (((v & 0xFFFF) >> 5) << 1))


## The rotations of 0x16006 (a pair of words by sine s and cosine c, each
## result a long >> 14 kept as a word).
static func _rot(p: int, q: int, s: int, c: int, plus_first: bool) -> Array:
	if plus_first:  # 0x161AA / 0x161CA: p c + q s, q c - p s
		return [_word((p * c + q * s) >> 14), _word((q * c - p * s) >> 14)]
	# 0x161EA: p c - q s, q c + p s
	return [_word((p * c - q * s) >> 14), _word((q * c + p * s) >> 14)]


## 0x16006: the new attitude. d0, d1, d2 are the frame's turns about the
## body's x (nose), y (yaw) and z (roll) axes, negated; w0 turns the world
## about the vertical first (the turn from bank). A reference vector, down
## (0, 0x4000, 0) and then forward (0, 0, 0x4000), is turned by w0 in the
## world's x-z, into the body with the old matrix (0x7840), then by the three
## turns in y-z, x-z and x-y. From the new down: the roll (its x and y), then,
## with the roll taken out, the pitch; from the new forward, with roll and
## pitch taken out, the heading. The matrix is then built again (0x1E604).
func _attitude(d0: int, d1: int, d2: int, w0: int) -> void:
	var a := (-d0) & 0x7FE
	var b := (-d1) & 0x7FE
	var c := (-d2) & 0x7FE
	var w := w0 & 0x7FE
	var out := []
	for ref in [Vector3i(0, 0x4000, 0), Vector3i(0, 0, 0x4000)]:
		var xz := _rot(ref.x, ref.z, _sin(w), _cos(w), false)
		var v := _local(Vector3i(xz[0], ref.y, xz[1]))
		if a != 0:
			var r := _rot(v.y, v.z, _sin(a), _cos(a), true)
			v = Vector3i(v.x, r[0], r[1])
		if b != 0:
			var r := _rot(v.x, v.z, _sin(b), _cos(b), false)
			v = Vector3i(r[0], v.y, r[1])
		if c != 0:
			var r := _rot(v.x, v.y, _sin(c), _cos(c), true)
			v = Vector3i(r[0], r[1], v.z)
		out.append(v)
	var dv: Vector3i = out[0]
	var fv: Vector3i = out[1]
	var n := _norm(dv.x, dv.y)
	var sr := _word(-n[0])
	var cr: int = n[1]
	roll = _atan(sr, cr) & 0x7FF
	var dr := _rot(dv.x, dv.y, sr, cr, true)
	var sp := dv.z
	var cp: int = dr[1]
	pitch = _atan(sp, cp) & 0x7FF
	var fr := _rot(fv.x, fv.y, sr, cr, true)
	var fz := _rot(fr[1], fv.z, sp, cp, true)
	heading = _atan(fr[0], fz[1]) & 0x7FF
	_build_matrix()


## 0x158CA (fighter) / 0x15D46 (bomber).
func _forces() -> void:
	var lv := _local(velocity())
	forward_speed = lv.z
	var attack_was := attack  # 0x15F8E = +$CA, the last frame's
	var sq := 0
	# Drag along the nose, sideways and vertically (body axes), longs.
	var f_fwd := 0
	if lv.z != 0:
		sq = lv.z * lv.z
		var extra := 0
		if brake:
			extra = (sq >> 3) + k.flag_d0_drag
		if on_ground:
			extra += k.ground_drag
		f_fwd = _s32((sq >> k.drag_shift) + extra)
		if lv.z > 0:
			f_fwd = -f_fwd
	# The bomber shifts the side speed as a 16-bit word, so it can wrap.
	var side := _word(lv.x << k.side_shift)
	var f_side := side * side
	if lv.x >= 0:
		f_side = -f_side
	var f_vert := _s32((lv.y * lv.y) << 4)
	if lv.y >= 0:
		f_vert = -f_vert
	# Lift from the angle of attack of the previous frame; none past the stall.
	# mulu takes the low word of forward^2 >> 8.
	var lift := 0
	if lv.z > 0:
		var a := absi(attack_was)
		var coefficient := -1
		if a < 0x40:
			coefficient = _exe.u16(k.lift_low + ((a >> 1) & 0xFFFE))
		elif a <= 0x5A:
			coefficient = _exe.u16(k.lift_high + ((a - 0x40) & 0xFFFE))
		if coefficient >= 0:
			lift = (((sq >> 8) & 0xFFFF) * coefficient) >> 8
			if attack_was < 0:
				lift = -lift
	# Thrust falls away above about 10 km (fighter) or 11.8 km (bomber).
	var thrust := 0
	var power := speed_factor
	var high: int = _s32(y + k.ceiling)
	if high <= 0:
		power = _word(power + (high >> 7))
	if high > 0 or power > 0:
		thrust = _s32(((speed & 0xFFFF) * (power & 0xFFFF)) & 0xFFFFFFFF) >> 4
	var f := _world_longs(f_side, _s32(f_vert - lift), _s32(thrust + f_fwd))
	# Mass (0x15A10 / 0x15E8E): fuel + airframe + load, less the height under
	# the ground effect; a word, divided unsigned (0x1C664).
	var low: int = k.ground_effect + y
	var mass := mass_word(low if low >= 0 else 0)
	_v[1] = _s32(_v[1] + _s32(_divide(f[1], mass) + GRAVITY))
	_v[0] = _s32(_v[0] + _divide(f[0], mass))
	_v[2] = _s32(_v[2] + _divide(f[2], mass))
	if on_ground:
		# Wheels (0x15A6E): no sliding sideways and no rolling backwards; the
		# fractions are kept.
		var g := _local(velocity())
		var w := _world_words(Vector3i(0, g.y, maxi(g.z, 0)))
		_v = [(w.x << 16) | (_v[0] & 0xFFFF), (w.y << 16) | (_v[1] & 0xFFFF),
			(w.z << 16) | (_v[2] & 0xFFFF)]
	var vel := velocity()
	x += vel.x
	y += vel.y
	z += vel.z
	# Sideslip and angle of attack for the next frame (0x15AAE): the along
	# term is z zn - x xn, as the game has it.
	lv = _local(vel)
	var n := _norm(lv.z, lv.x)
	sideslip = _atan(n[1], n[0])
	var along := _word(_s32(n[0] * lv.z - n[1] * lv.x) >> 14)
	n = _norm(along, lv.y)
	attack = _atan(n[1], n[0])


static func _word(v: int) -> int:
	v &= 0xFFFF
	return v - 0x10000 if v >= 0x8000 else v


## The mass word: (fuel + airframe + load - less) & 0xFFFF (0 would be a
## divide by zero on the Amiga; 1 here).
func mass_word(less := 0) -> int:
	return maxi((fuel_weight + base_mass + load_weight - less) & 0xFFFF, 1)


## 0x1C664: a long force by the mass word into 16.16, unsigned on the
## magnitude, two divu's (an overflowing divu leaves its register alone).
static func _divide(force: int, mass: int) -> int:
	var neg := force < 0
	var d1 := absi(force) & 0xFFFFFFFF
	mass &= 0xFFFF
	if mass == 0:
		return 0
	d1 = _divu(d1, mass)
	var hi := d1 & 0xFFFF
	d1 = _divu(d1 & 0xFFFF0000, mass)
	var q := _s32((hi << 16) | (d1 & 0xFFFF))
	return _s32(-q) if neg else q


static func _divu(d1: int, d2: int) -> int:
	var q := d1 / d2
	if q > 0xFFFF:
		return d1
	return ((d1 % d2) << 16) | q


## (stick * v) as muls, asl.l #4, swap: >> 12 kept as a word.
static func _rate(stick: int, v: int) -> int:
	return _word(_s32(_word(stick) * _word(v) << 4) >> 16)


## 0x157CA (fighter) / 0x15C4E (bomber): the turns for 0x16006.
func _air_controls(stick_x: int, stick_y: int, rudder: int, v: int) -> void:
	var d2 := _word(-_rate(stick_x, v))  # roll
	var d0 := _word(-_rate(stick_y, v))  # nose
	# The nose is pulled toward the airflow once it is more than about 3.5 degrees off.
	var t := _word(_sin(attack) + 1000)
	if t < 0:
		d0 = _word(d0 + (t >> 10))
	else:
		t = _word(t - 2000)
		if t > 0:
			d0 = _word(d0 + (t >> 10))
	var d1 := _word(-_rate(rudder, v))  # yaw
	if forward_speed < k.slip_speed:
		t = _word(_sin(sideslip) + 1000)
		if t < 0:
			d1 = _word(d1 - (t >> k.slip_shift))
		else:
			t = _word(t - 2000)
			if t > 0:
				d1 = _word(d1 - (t >> k.slip_shift))
	# Banking turns the aircraft toward the low wing (fighter 0x15854, bomber
	# 0x15CD0): the high byte of matrix element +$56, halved (fighter, rounded
	# toward zero) or times 3/8 (bomber, rounded down).
	var bank: int = (_word(mat[1]) >> 8) * k.bank_mul
	if bank < 0 and k.bank_round:
		bank += 1
	_attitude(d0, d1, d2, bank >> k.bank_shift)


## 0x1570A: on the ground the roll is 0; the stick steers (a quarter as much
## with the nose up) and the nose can only be raised; the matrix is built
## from pitch and heading (0x15764).
func _ground_controls(stick_x: int, stick_y: int, v: int) -> void:
	roll = 0
	if v > 0:
		var t := _word(stick_x + 2) >> 2
		if pitch != 0:
			t >>= 2
		heading = _word(heading - t) & 0xFFFF
	var d := _rate(stick_y, v)
	var s := _word(_sin(attack) + 2000)
	if s < 0:
		d = _word(d - (s >> 6))
	else:
		s = _word(s - 4000)
		if s > 0:
			d = _word(d - (s >> 6))
	pitch = (pitch - d) & 0x7FF
	if pitch <= 0x400:
		pitch = 0
	_build_matrix()


func _set_ground_axes() -> void:
	roll = 0
	_build_matrix()


## 0x15788 on the ground, 0x1587C in the air: below the ground the aircraft
## is put on it and its vertical speed word cleared (on the ground the
## fraction too). Touching down (0x15886): sinking faster than 100, a pitch
## +$68 from 0x1C to 0x78D or a roll +$6C from 0x71 to 0x78D is a crash.
func _ground_contact() -> void:
	var below := y + half_height
	if below < 0:
		on_ground = false
		return
	y -= below
	var sink: int = _word(_v[1] >> 16)
	if on_ground:
		_v[1] = 0
		if in_water:
			crashed = "sunk"
		elif forward_speed > k.roll_limit:
			crashed = "too fast on the ground"
		return
	_v[1] &= 0xFFFF
	var p := pitch & 0xFFFF
	var r := roll & 0xFFFF
	if sink > 100:
		crashed = "hit the ground too hard"
	elif p >= 0x1C and p < 0x78E:
		crashed = "wrong pitch on touchdown"
	elif r >= 0x71 and r < 0x78E:
		crashed = "wings not level on touchdown"
	else:
		on_ground = true


## Placeholder for the original's destruction sequence: back on the ground,
## stopped and level, at the same place.
func reset_after_crash() -> void:
	_v = [0, 0, 0]
	y = -half_height
	throttle = 0
	speed = 0
	attack = 0
	sideslip = 0
	pitch = 0
	on_ground = true
	_set_ground_axes()


## Attitude for drawing: game axes (x, y down, z) to Godot (x, -y, -z).
func godot_basis() -> Basis:
	return Basis(Vector3(right.x, -right.y, -right.z), Vector3(-down.x, down.y, down.z),
		Vector3(-fwd.x, fwd.y, fwd.z))
