class_name Wreck
extends RefCounted
## What becomes of a player vehicle that is destroyed or crashes: the state
## routines 0x1F-0x25 of the player records (0x15228..0x15178), up to state
## 0x3E, gone. See FORMATS "Crashes and destruction".

## The player state routines are at 0x1545E + 4 x state.
const SPIRAL := 0x1F  # bomber, Firefly shot down (0x17A14 -> 0x15228)
const SPIN := 0x20  # fighter, recon unit shot down (0x17A54 -> 0x152FE)
const TUMBLE := 0x22  # ground vehicles: thrown up, tumbling, bouncing (0x17A76 -> 0x150EE)
const MESSAGES := {  # the log texts (0xCD52..), and what each crash starts
	"destroyed": 0xCF52, "crash landed": 0xCE64, "undercarriage": 0xCE7E,
	"heavy landing": 0xCEA3, "self destruct": 0xCECE, "lift": 0xCEEF, "water": 0xCF0E,
	"sunk": 0xCE4E, "booby trap": 0xD01A, "collision": 0xCDCD, "ground collision": 0xCDCD,
	"mid-air": 0xCDFB, "after collision": 0xCE27}
const THROWN := 0x21  # thrown up by a booby trap (0x187E4 -> 0x1507A)
const BLAST := 0x3D  # the record as an explosion (0x18534 -> 0x13832)
const BLAST_SHAPE := -0x1B8  # +$12, 8 more a frame up to -0x168 (0x13832)
const SLIDE := 0x23  # a wreck sliding and rolling over (0x15FF8 -> 0x14F74)
const SETTLE := 0x24  # coming level (0x15174 -> 0x15178)
const SKID := 0x25  # undercarriage gone: sliding on its belly (0x14F68 -> 0x14FFA)
const GONE := 0x3E  # 0x151E0
const SMOKE_A := 0x1F232  # the puffs' colour words, one a frame, to a zero word
const SMOKE_B := 0x1F2C8

## Which crash an aircraft's landing checks found (0x157A6.., 0x15886..,
## 0x16874..), as the wreck kind: on the ground too fast collapses the
## undercarriage, a hard touchdown is a heavy landing (both skid on the belly);
## a bad attitude is a crash landing, and the helicopters' checks all
## crash-land. The same for every record, driven or not (the state routines
## run for all six).
static func kind_for(why: String, rotorcraft: bool) -> String:
	if why == "destroyed" or why == "sunk":
		return why
	if rotorcraft:
		return "crash landed"
	if why == "too fast on the ground":
		return "undercarriage"
	if why == "hit the ground too hard":
		return "heavy landing"
	return "crash landed"


var state := GONE
var x := 0
var y := 0  # down positive, as in the game
var z := 0
var vel := Vector3i.ZERO  # +$2C..+$30
var pitch := 0  # +$68
var heading := 0  # +$6A
var roll := 0  # +$6C
var speed := 0  # +$28
var radius := 0  # the shape's +$16, for the scenery test
var size := 0  # +$40: the height it rests at
var timer := 0  # +$92: also the cockpit view's shake mask
var spin := 0  # +$C2 counter of the spiral
## Set by tick() for the caller: explosions to make at our position, and a
## smoke puff ([size, table address]) to start there.
var explosions := 0
var puff := []
var blast := BLAST_SHAPE  # +$12 while the record is an explosion
var _pending := 0
var _combat: Combat


func _init(combat: Combat) -> void:
	_combat = combat


## 0x19D2E -> the table at 0x1556C by the vehicle's state (+$66): 7 bomber
## and 9 Firefly spiral down (0x17A14), 8 fighter and 10 recon unit spin in
## (0x17A54), the rest are thrown up and tumble (0x17A76).
func destroy(vehicle_state: int) -> void:
	if vehicle_state == 7 or vehicle_state == 9:
		state = SPIRAL
		timer = -50
	elif vehicle_state == 8 or vehicle_state == 10:
		state = SPIN
		timer = -50
	else:
		state = TUMBLE
		timer = -8
		vel.y = -100
		pitch = 0
		roll = 0


## Starts the wreck for a crash or loss of the given kind (the keys of
## MESSAGES; vehicle_state is the vehicle's +$66).
func start(kind: String, vehicle_state: int) -> void:
	match kind:
		"destroyed", "self destruct":
			destroy(vehicle_state)
		"crash landed", "sunk":  # 0x15FD2: "HAS SUNK", then as a crash landing
			crash_land()
		"water", "ground collision":
			drown()  # 0x151F4 then 0x151E0: an explosion, gone
		"booby trap":
			throw()
		"collision":  # 0x17A76
			destroy(0)
		"mid-air":  # 0x151F4, then 0x17A14 (Firefly) or 0x17A54 (the others)
			destroy(9 if vehicle_state == 9 else 8)
			_pending = 1
		"after collision":
			burst()
		_:
			skid()


## 0x18534: the record becomes an explosion where it is (the explosion shape
## -0x1B8 growing by 8 a frame, gone at -0x168, 0x13832). An aircraft that
## hits scenery (0x17806), and any wreck that does (0x177CC, states 0x1F up).
func burst() -> void:
	state = BLAST
	blast = BLAST_SHAPE


## A wreck still moving (states 0x1F-0x25) is tested against the scenery.
func moving() -> bool:
	return state >= 0x1F and state <= 0x25


## 0x15FE6: a crash landing: half the speed, then the sliding wreck.
func crash_land() -> void:
	vel = Vector3i(vel.x >> 1, vel.y >> 1, vel.z >> 1)
	state = SLIDE
	timer = 0


## 0x14F68: the undercarriage collapsed, or a heavy landing.
func skid() -> void:
	state = SKID
	timer = 0


## 0x14EAA: a ground vehicle stopped in water: an explosion where it is
## (0x151F4), then gone at once (0x151E0).
func drown() -> void:
	state = GONE
	_pending = 1


## 0x187E4 (class 55, a booby trap): close to the ground (y >= -0x280) the
## vehicle is thrown up (+$2E = -9000), level, and tumbles (0x1507A: dark
## smoke, pitch +0x3C, heading +0x64, roll +0x32, falling 20 faster a frame);
## back on the ground it becomes an explosion (0x18534: the explosion shape
## -0x1B8 growing by 8 a frame, gone at -0x168, 0x13832).
func throw() -> void:
	state = THROWN
	vel = Vector3i(vel.x, -9000, vel.z)
	pitch = 0
	roll = 0
	timer = 0


## The shake of the cockpit camera (0x1E8A2): (a random word & +$92) x the
## speed >> 16, upward.
func shake() -> int:
	return ((randi() & 0xFFFF) & (timer & 0xFFFF)) * speed >> 16


func axes() -> Array:
	return _combat._axes(pitch & 0x7FF, heading & 0x7FF, roll & 0x7FF)


static func _decay(v: int, by: int) -> int:
	if v < 0:
		return mini(v + by, 0)
	return maxi(v - by, 0)


## 0x15264 / 0x15314: the nose is brought round to point down.
func _nose_spiral() -> void:
	var p := pitch & 0x7FF
	if p < 0x200:
		if p <= 0x100:
			p = (p + 10) & 0x7FF
	elif p > 0x600:
		p = (p + 10) & 0x7FF
	elif p < 0x300:
		p = (p - 10) & 0x7FF
	pitch = p


func _on_ground() -> bool:
	if y + size < 0:
		return false
	y = -size
	vel.y = 0
	return true


## One frame.
func tick() -> void:
	explosions = _pending
	_pending = 0
	puff = []
	match state:
		THROWN:  # 0x1507A
			puff = [0x12C, SMOKE_B]
			pitch += 0x3C
			heading += 0x64
			roll += 0x32
			var vy := vel.y + 0x14
			y += vy
			if y + size >= 0:
				y = 0  # clr.l +$06
				state = BLAST  # 0x18534
				blast = BLAST_SHAPE
				return
			vel.y = vy
			x += vel.x
			z += vel.z
		BLAST:  # 0x13832
			blast += 8
			if blast >= -0x168:
				state = GONE
		SPIRAL:
			puff = [0xFA, SMOKE_A]
			roll = maxi(roll - 10, -0xE3)
			heading += roll >> 3
			_nose_spiral()
			speed += 6
			var f: Vector3 = axes()[2]
			vel = Vector3i(int(f.x * speed), vel.y + 0x2C, int(f.z * speed))
			spin += 1
			x += vel.x
			y += vel.y
			z += vel.z
			if _on_ground():
				state = SLIDE
				timer = 0
		SPIN:
			puff = [0xFA, SMOKE_A]
			roll += 0xA0
			var p := ((pitch & 0x7FF) + 0x200) & 0x7FF
			if p <= 0x380:
				pitch += 4
			elif p >= 0x580:
				pitch -= 4
			speed += 6
			var f: Vector3 = axes()[2]
			vel = Vector3i(int(f.x * speed), int(f.y * speed), int(f.z * speed))
			x += vel.x
			y += vel.y
			z += vel.z
			if _on_ground():
				state = SLIDE
				timer = 0
		TUMBLE:
			pitch += 0x3C
			heading += 0x64
			roll += 0x32
			var vy := vel.y + 0x14
			y += vy
			if y + size >= 0:
				explosions = 1
				vel.x >>= 2
				vel.z >>= 2
				vy = -vy + 0x14
				if vy >= 0:
					state = SETTLE
					y = -size
					vel.y = 0
					return
				y += vy
			vel.y = vy
			x += vel.x
			z += vel.z
		SLIDE:
			puff = [0x12C, SMOKE_A]
			pitch += 0xFA
			roll += 0x1E
			timer -= 1
			if timer < 0:
				timer = 5
				explosions = 1
			_slide(0x50)
		SKID:
			puff = [0x12C, SMOKE_A]
			pitch = 0
			roll = 0
			heading += 5
			timer -= 1
			if timer < 0:
				timer = 5
			_slide(0x23)
		SETTLE:
			var level := 0
			var p := pitch & 0x7FF
			if p < 0x400:
				p -= 0x50
				if p < 0:
					p = 0
			else:
				p += 0x50
				if p >= 0x800:
					p = 0
			level += 1 if p == 0 else 0
			pitch = p
			var r := roll & 0x7FF
			if r < 0x400:
				r -= 0x50
				if r < 0:
					r = 0
			else:
				r += 0x50
				if r >= 0x800:
					r = 0
			level += 1 if r == 0 else 0
			roll = r
			if level == 2:
				state = GONE


func _slide(by: int) -> void:
	vel.x = _decay(vel.x, by)
	vel.z = _decay(vel.z, by)
	x += vel.x
	z += vel.z
	if vel.x == 0 and vel.z == 0:
		state = SETTLE
