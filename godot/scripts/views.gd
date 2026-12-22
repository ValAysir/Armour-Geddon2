class_name Views
extends RefCounted
## The 3D view's cameras (view kind +$18 of the driven vehicle, jump table
## 0x1E78A; keys 0x21196..0x2144E). Works in Godot space: a game offset
## (x right, y down, z forward) is Vector3(x, -y, -z); an angle of 0x800 a turn
## that grows to the left is a turn about the up axis. See FORMATS "Views".

enum {
	COCKPIT = 0,  # key 1 (0x1E868)
	EXTERNAL_1 = 1,  # key 5 (0x1EBCC): behind the vehicle, turning with its heading
	EXTERNAL_2 = 2,  # key 6 (0x1EB66): from a fixed compass direction
	EXTERNAL_3 = 3,  # key 7 (0x1EAE4): fixed to the vehicle, banking with it
	TARGET2 = 8,  # key 0 (0x211FE): the second target (+$98, a fuel pod)
	TARGET2_BACK = 9,  # Shift+0
	LIFT = 4,  # the lift (0x1E7D0): from 3000 west, 3000 south and 1000 up
	TOWER = 5,  # key ` (0x1EC36): from a base's control tower, tracking the vehicle
	TARGET = 6,  # key 9 (0x1EC96): from the vehicle toward its target
	TARGET_BACK = 7,  # Shift+9 (0x1EC7A): from the target toward the vehicle
	FLYBY = 10,  # key 8 (0x1EC6A): from a point ahead, tracking the vehicle
	NOSE = 11,  # key 2 (0x1E942): from the vehicle's own position, no cockpit
	SATELLITE = 12,  # key 3 (0x1E9C2): straight down from +$A6 above
	WEAPON = 13,  # key 4 (0x1EA16): behind our newest shot
}
const UNIT := TAU / 2048.0
const LIFT_PITCH := 0xAA  # the lift records' +$14 (0x223A4)
const LIFT_HEADING := 0xFD00  # +$16
const TOWER_HEIGHT := 0xE00  # 0x22326: the tower records' y is -0xE00

var kind := COCKPIT
var previous := COCKPIT  # +$8F: where a view that loses its subject goes back to
var look_to := 0  # +$1A: where the cockpit view is turning to
var look := 0  # +$1C: where it looks now
var dir_to := 0  # +$9E: the external views' direction
var dir := 0  # +$A0
## Port: the angles a game frame ago and how far the drawing is between the
## two (GameClock.blend), so the views turn smoothly between game frames as
## the vehicle does (the game turned them once a frame, at its frame rate).
var prev_look := 0
var prev_dir := 0
var blend := 1.0
var back := -0x800  # +$A2 (0x1C504): I / O move it 0x200 between -0x400 and -0x4000
var up := -0x100  # +$A4 (0x1C4FE): J / U move it 100
var height := 0x4E20  # +$A6 (0x1C50A): the satellite view's height
var flyby := Vector3.ZERO  # the fly-by view's point (0x24A66.., fixed at the key press)
var tower := 0  # which control tower (0x10FDEA)
var shot = null  # the shot the weapon view follows (0x213E6)
var target2 = null  # the second target's position (Godot space), or null
var lift_at = null  # the lift the lift view watches (0x1E832), Godot space, or null


## 0x1EE48: `now` goes an eighth of the way to `to` (the short way round,
## at least one unit).
static func approach(to: int, now: int) -> int:
	now &= 0x7FF
	var d := (to & 0x7FF) - now
	if d == 0:
		return now
	if d >= 0x400:
		d -= 0x800
	elif d <= -0x400:
		d += 0x800
	if d > 0:
		return (now - ((-d) >> 3)) & 0x7FF
	return (now + (d >> 3)) & 0x7FF


## Port: the angle `blend` of the way from `was` to `now` (0x800 a turn),
## the short way round.
func _between(was: int, now: int) -> float:
	var d := ((now - was + 0x400) & 0x7FF) - 0x400
	return was + d * blend


## One frame of the turning (the look and direction angles).
func tick(heading: int) -> void:
	prev_look = look
	prev_dir = dir
	match kind:
		COCKPIT:
			look = approach(look_to, look)
		EXTERNAL_1:
			dir = approach(dir_to + heading, dir)
		EXTERNAL_2, EXTERNAL_3:
			dir = approach(dir_to, dir)


## [ and ] (0x21102 / 0x21108): 0x20 left or right.
func rotate(d: int) -> void:
	if kind == COCKPIT:
		look_to = (look_to + d) & 0x7FF
	else:
		dir_to = (dir_to + d) & 0x7FF


## ; and ' (0x20AC6 / 0x20B12): on to the next eighth of a turn; with Shift at once.
func step45(left: bool, snap: bool) -> void:
	if kind == COCKPIT:
		look_to = ((look_to + 0x100) if left else (look_to - 1)) & 0x700
		if snap:
			look = look_to
			prev_look = look
	else:
		dir_to = ((dir_to + 0x100) if left else (dir_to - 1)) & 0x700
		if snap:
			dir = dir_to
			prev_dir = dir


## The keypad (0x2111E..0x21194): `angle` is 0 ahead (8), 0x100 (7), 0x200
## left (4), 0x300 (1), 0x400 behind (2), 0x500 (3), 0x600 right (6), 0x700 (9).
## The external views look from the other side (+0x400).
func direction(angle: int, snap: bool, heading: int) -> void:
	if kind == COCKPIT:
		look_to = angle
		if snap:
			look = angle
			prev_look = look
		return
	var a := (angle + 0x400) & 0x7FF
	dir_to = a
	if snap:
		dir = (a + heading) & 0x7FF if kind == EXTERNAL_1 else a
		prev_dir = dir


## I / O / K outside the cockpit (0x20F64 / 0x20F92 / 0x20FC0) and J / U
## (0x20FE2 / 0x2100A; the satellite view changes its height by an eighth).
func zoom(key: int) -> void:
	match key:
		KEY_I:
			if back != -0x400:
				back += 0x200
		KEY_O:
			if back != -0x4000:
				back -= 0x200
		KEY_K:
			back = -0x800
		KEY_J:
			if kind == SATELLITE:
				if height > 1000:
					height -= (height >> 3) + 1
			else:
				up += 100
		KEY_U:
			if kind == SATELLITE:
				if height < 0x1B0000:
					height += (height >> 3) + 1
			else:
				up -= 100


## Changes the view (the keys' common part: +$8E / +$8F remember the last).
func select(k: int) -> void:
	if k == kind:
		return
	if kind in [COCKPIT, EXTERNAL_1, EXTERNAL_2, EXTERNAL_3, NOSE, SATELLITE]:
		previous = kind
	kind = k


func _offset(b: Basis, floor_y: float, s: float) -> Vector3:
	return b * (Vector3(0, -up, -back) * s)


## The camera for this frame. `pos` and `basis`: the vehicle in Godot space;
## `eye`: the cockpit eye offset (game axes); `target`: the target's position
## or null; `towers`: the control towers' positions; `shot_at` / `shot_basis`:
## the followed shot; `s`: the scale. Returns null when the view has lost its
## subject (the caller goes back to `previous`).
func camera(pos: Vector3, basis: Basis, eye: Vector3i, shake: float, target, towers: Array, shot_heading: int,
		shot_at, shot_basis: Basis, shot_guided: bool, s: float):
	basis = basis.orthonormalized()
	match kind:
		COCKPIT:
			var b := basis * Basis(Vector3.UP, _between(prev_look, look) * UNIT)
			return Transform3D(b, pos + basis * (Vector3(eye.x, -eye.y, -eye.z) * s) + Vector3(0, shake * s, 0))
		NOSE:
			return Transform3D(basis, pos)
		SATELLITE:
			return Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), pos + Vector3(0, height * s, 0))
		EXTERNAL_1, EXTERNAL_2:
			var b := Basis(Vector3.UP, _between(prev_dir, dir) * UNIT)
			var at := pos + _offset(b, 20, s)
			at.y = maxf(at.y, 20 * s)
			return Transform3D(b, at)
		EXTERNAL_3:
			var b := basis * Basis(Vector3.UP, _between(prev_dir, dir) * UNIT)
			var at := pos + _offset(b, 100, s)
			at.y = maxf(at.y, 100 * s)
			return Transform3D(b, at)
		FLYBY:
			return _look(flyby, pos)
		LIFT:
			if lift_at == null:
				return null
			# 0x1E7D0: from 3000 west and 3000 north of the lift, 1000 up, turned
			# by the lift record's +$14: pitch 0xAA (about 30 degrees down) and
			# heading 0xFD00 (0x500), set at 0x223A4; it does not follow the vehicle.
			var m := Aircraft.matrix_words(Game.exe, LIFT_PITCH, LIFT_HEADING, 0)
			var r := Vector3(m[0], m[1], m[2]) / 16384.0
			var d := Vector3(m[3], m[4], m[5]) / 16384.0
			var f := Vector3(m[6], m[7], m[8]) / 16384.0
			var b := Basis(Vector3(r.x, -r.y, -r.z), Vector3(-d.x, d.y, d.z), Vector3(-f.x, f.y, f.z))
			return Transform3D(b, lift_at + Vector3(-0xBB8, 1000, -0xBB8) * s)
		TOWER:
			if towers.is_empty():
				return null
			return _look(towers[tower % towers.size()], pos)
		TARGET, TARGET_BACK, TARGET2, TARGET2_BACK:
			if kind == TARGET2 or kind == TARGET2_BACK:
				target = target2
			if target == null:
				return null
			var ahead := kind == TARGET or kind == TARGET2
			var from: Vector3 = pos if ahead else target
			var to: Vector3 = target if ahead else pos
			var t := _look(from, to)
			var at := from + t.basis * (Vector3(0, -up, -back) * s)
			at.y = maxf(at.y, 128 * s)
			return Transform3D(t.basis, at)
		WEAPON:
			if shot_at == null:
				return null
			var b := shot_basis.orthonormalized() if shot_guided else Basis(Vector3.UP, shot_heading * UNIT)
			var at: Vector3 = shot_at + b * (Vector3(0, 200, 500) * s)
			at.y = maxf(at.y, 20 * s)
			return Transform3D(b, at)
	return Transform3D(basis, pos)


## 0x1ED00: level, looking from `from` at `to`.
static func _look(from: Vector3, to: Vector3) -> Transform3D:
	var d := to - from
	if d.length() < 0.001 or (absf(d.x) < 0.001 and absf(d.z) < 0.001):
		return Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), from)
	return Transform3D(Basis.looking_at(d, Vector3.UP), from)


## 0x21196: the fly-by point: 50 to the right and one frame's travel ahead,
## 32 times over, then 500 above (above the ground if that is below it).
func set_flyby(pos: Vector3, basis: Basis, speed: int, s: float) -> void:
	var p := pos + basis.orthonormalized() * (Vector3(50, 0, -speed) * 32.0 * s)
	if p.y <= 0:
		p.y = 1 * s
	p.y += 500 * s
	flyby = p
