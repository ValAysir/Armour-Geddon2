class_name Rotorcraft
extends Aircraft
## Ports of the two vertical take-off models. One call to tick() is one game
## frame.
##
## Firefly jetheli: state 9, routine 0x169D8, forces 0x16650.
## Recon/defence unit: state 10, routine 0x16762, forces 0x168D8.
##
## Unlike the fixed-wing aircraft, both keep their attitude as three angles
## (pitch +$68, heading +$6A, roll +$6C) and rebuild the rotation matrix from
## them every frame (0x1E604). That is ported exactly, with the game's sine
## tables and its fixed-point rounding, so attitudes match bit for bit.
##
## Steer-to-target mode (Aircraft.set_target) is ported for both: the jetheli
## has its own version (0x16BB4), the recon unit uses the fixed-wing one
## (0x16CD0) with its result times 4. Not ported: the rotor animation counter
## at +$4A, and fuel use. Fuel weight is assumed to be
## the design's fuel figure, as for the fighter.

const HELI := 7
const RECON := 8
const HELI_ACCEL := 15  # throttle entry 0x14E64
const RECON_ACCEL := 10  # throttle entry 0x14E6C
const HELI_GROUND_EFFECT := 0x2000  # extra lift below this height
const HELI_CEILING := 0x42F10  # lift falls away above this height
const RECON_CEILING := 0x38D17  # thrust falls away and a push down starts above this
const RECON_DRIFT := Vector3(300, 0, 100)  # constant world force (longs at 0x169D0/0x169D4)
const HELI_ARRIVE := 0xC80  # autopilot arrival distances
const RECON_ARRIVE := 0x7D00



func _init(exe: AmigaExe, map: WorldMap, shapes: Array[Shapes.Shape], design_index: int) -> void:
	super(exe, map, shapes, design_index)


func tick(stick_x: int, stick_y: int, rudder: int, throttle_in: int) -> void:
	crashed = ""
	if target != 0:
		engine = true
	if design == HELI:
		_throttle(throttle_in, HELI_ACCEL)
		_heli(stick_x, stick_y, rudder)
	else:
		_throttle(throttle_in, RECON_ACCEL)
		_recon(stick_x, stick_y)
	_set_ground_axes()


## The matrix from pitch, heading and roll (Aircraft._build_matrix, 0x1E604).
func _set_ground_axes() -> void:
	_build_matrix()


## Apply a force given in world axes: divide by the mass into the 16.16
## velocity, add `extra` (16.16) to the vertical, then move.
func _apply(force: Vector3, extra_y: int) -> void:
	var mass := mass_word()  # 0x166FC / 0x16962: no ground effect here
	_v[0] += _divide(int(force.x), mass)
	_v[1] += _divide(int(force.y), mass) + extra_y
	_v[2] += _divide(int(force.z), mass)
	var vel := velocity()
	x += vel.x
	y += vel.y
	z += vel.z


# --- Firefly jetheli -------------------------------------------------------

func _heli(stick_x: int, stick_y: int, rudder: int) -> void:
	_heli_forces()
	if y + half_height >= 0:
		_heli_ground()
		return
	on_ground = false
	if target != 0:
		var a := _heli_autopilot()
		stick_x = a.x
		stick_y = a.y
	# The stick moves the roll and pitch angles; they level themselves by one
	# unit per frame only within about 3.5 degrees, and stop at 60 degrees.
	roll = _heli_angle(_word(((-stick_x) >> 2) + roll))
	var f := absi(forward_speed)
	# Rudder: turns faster when slow.
	var r := maxi(0x4B0 - f, 0x78)
	heading = _word(heading - (((rudder * r) >> 8) >> 3))
	# Banking turns it toward the low wing, more with speed.
	var bank_speed := mini(f, 500) + 0x20
	heading = _word(heading + ((((roll * bank_speed) >> 8) + 8) >> 4))
	pitch = _heli_angle(_word(((-stick_y) >> 2) + pitch))


## 0x16BB4: full throttle, bank toward the target (wider limits than 0x16CD0),
## and pitch toward a wanted angle of ((cruise_y - y) >> 7) + 32, clamped to
## 0..256: about 6 degrees nose down when at the height, level when too low,
## up to 45 degrees down when too high. Stick y = -((wanted - pitch) >> 1).
func _heli_autopilot() -> Vector2i:
	throttle = throttle_max  # 0x16BD0: move.w +$B8, +$C0
	_check_arrival(HELI_ARRIVE)
	var l := _target_local()
	var sx := _steer_x(l.x, l.z, roll, 6, 0x40, 0x20, 0x40)
	var wanted := clampi(_word(_word((cruise_y - y) >> 7) + 0x20), 0, 0x100)
	var sy := _word(-(_word(wanted - pitch) >> 1))
	return Vector2i(sx, sy)


func _roll_angle() -> int:
	return roll


func _pitch_angle() -> int:
	return pitch


func _heli_angle(a: int) -> int:
	if a > 0:
		return a - 1 if a < 0x14 else mini(a, 0x155)
	if a < 0:
		return a + 1 if a > -0x14 else maxi(a, -0x155)
	return 0


func _heli_forces() -> void:
	var lv := _local(velocity())
	forward_speed = lv.z
	var f := lv.z
	var f_fwd := 0
	if f < 0:
		f_fwd = ((f * f) >> 8) + 1000
	elif f > 0:
		f_fwd = -((f * f) >> 8) - 1000
	var s := lv.x
	var f_side := 0
	if s < 0:
		f_side = ((s * s) >> 1) + 1000
	elif s > 0:
		f_side = -((s * s) >> 1) - 1000
	var d := lv.y
	var f_down := 0
	if d < 0:
		f_down = d * d + 10
	elif d > 0:
		f_down = -(d * d) - 30
	# Rotor lift along the body's up axis: more close to the ground, less high up.
	var power := speed_factor
	var low := y + HELI_GROUND_EFFECT
	if low > 0:
		var w := low & 0xFFFF
		power = _word(power + ((w * w) >> 16))
	else:
		var high := y + HELI_CEILING
		if high <= 0:
			power = _word(power + (high >> 6))
			if power <= 0:
				power = 0
	f_down -= ((speed & 0xFFFF) * (power & 0xFFFF)) >> 4
	_apply(right * float(f_side) + down * float(f_down) + fwd * float(f_fwd), GRAVITY)


func _heli_ground() -> void:
	y = -half_height
	on_ground = true
	if in_water:  # 0x15C26
		crashed = "sunk"
		return
	if absi(_v[2] >> 16) > 0x80:
		crashed = "too fast on the ground"
		return
	var sink: int = _v[1] >> 16
	if sink > 12:
		if sink > 150:
			crashed = "hit the ground too hard"
			return
		if absi(pitch) >= 0x71:
			crashed = "wrong pitch on touchdown"
			return
		if absi(roll) >= 0x71:
			crashed = "not level on touchdown"
			return
	# On the ground it settles level and stays put.
	pitch = _settle(pitch)
	roll = _settle(roll)
	_v = [0, 0, 0]


static func _settle(a: int) -> int:
	if a < 0:
		return mini(a + 10, 0)
	return maxi(a - 10, 0)


# --- Recon/defence unit ----------------------------------------------------

func _recon(stick_x: int, stick_y: int) -> void:
	_recon_forces()
	if target != 0:
		var a := _autopilot(RECON_ARRIVE)
		stick_x = _word(a.x << 2)
		stick_y = _word(a.y << 2)
	# The stick works in proportion to forward speed: none at a standstill.
	var v := _word(absi(forward_speed) << 3)
	var dx := (stick_x * v) >> 16
	var dy := (stick_y * v) >> 16
	heading = _word(heading + ((roll * v) >> 16))
	# Centring: 2 units per frame at rest, 1 when slow, none above a forward speed of 128.
	var c := _word(-_word(v - 0x800))
	c = (c & 0xFFFF) >> 10 if c >= 0 else 0
	var p := _word(pitch - dy)
	if p > 0:
		p = mini(p - c, 0xAA) if p - c >= 0 else 0
	elif p < 0:
		p = maxi(p + c, -0xAA) if p + c < 0 else 0
	pitch = p
	var r := _word(roll - dx)
	if r > 0:
		r = mini(r - c, 0xE3) if r - c >= 0 else 0
	elif r < 0:
		r = maxi(r + c, -0xE3) if r + c <= 0 else 0
	roll = r
	if y + half_height < 0:
		on_ground = false
		return
	y = -half_height
	on_ground = true
	if in_water:  # 0x157A2
		crashed = "sunk"
		return
	if absi(_v[2] >> 16) > 0x190:
		crashed = "too fast on the ground"
		return
	var sink: int = _v[1] >> 16
	_v[1] &= 0xFFFF  # the whole-unit word is cleared, the fraction kept
	if sink > 12:
		if sink > 100:
			crashed = "hit the ground too hard"
		elif absi(pitch) >= 0x71:
			crashed = "wrong pitch on touchdown"
		elif absi(roll) >= 0x55:
			crashed = "not level on touchdown"


func _recon_forces() -> void:
	var lv := _local(velocity())
	forward_speed = lv.z
	var g := 0xA00 if y + half_height >= 0 else 0  # extra drag on the ground
	var f := lv.z
	var f_fwd := 0
	if f < 0:
		f_fwd = ((f * f + g) >> 2) + 3
	elif f > 0:
		f_fwd = -((f * f + g) >> 3) - 8
	var s := lv.x
	var f_side := 0
	if s != 0:
		f_side = (s * s + g) * (4 if s < 0 else -4)
	var d := lv.y
	var f_down := 0
	if d != 0:
		f_down = d * d * (4 if d < 0 else -4)
	# Thrust along the nose, falling away above the ceiling.
	var power := speed_factor
	var high := y + RECON_CEILING
	if high <= 0:
		power = _word(power + (high >> 6))
		if power <= 0:
			power = 0
	f_fwd += ((power & 0xFFFF) * (speed & 0xFFFF)) >> 6
	var force := right * float(f_side) + down * float(f_down) + fwd * float(f_fwd) + RECON_DRIFT
	# No gravity. Above the ceiling it is pushed down by the height over it.
	_apply(force, -high if high < 0 else 0)


func reset_after_crash() -> void:
	_v = [0, 0, 0]
	y = -half_height
	throttle = 0
	speed = 0
	pitch = 0
	roll = 0
	on_ground = true
	_set_ground_axes()
