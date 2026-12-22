class_name Fuel
extends RefCounted
## A vehicle's fuel (player record +$7A..+$E2), set at launch (0x1C3A4) and
## burnt once a frame by every state routine (0xBF40).
##
## - capacity +$E2 = fuel +$7A at launch = the design stage's word +$0C << 8;
## - dial scale +$BC = 0x1000000 / that word, so the dial (0x1FCDA,
##   (fuel >> 6) x +$BC >> 16) reads 0x400 when full;
## - burn rate +$BE = stage word +$0E x 0x726A >> 4, where 0x726A is
##   (difficulty word 0xE750 >> 4) + 4;
## - total +$D2 = fuel + what the fuel tanks hold (0x11E48).
##
## Fuel tanks (type 7 entries) are burnt first: +$D6 is the entry in use,
## found by 0x11DFA (the first tank with fuel left), -1 when none is left.
## A tank holds (capacity high word x its stage word +$0C) << 8 plus
## (capacity low word x the same) >> 8, about capacity x n / 256 (0x11B38).

const DESIGNS := 0x25C78
const DESIGN_SIZE := 0x22
const POD_FUEL_OFFSET := 0x0C  # a fuel pod's stage long +$0C: what it carries
const REFUEL_STEP := 0x7D0  # 0x215C8: 2000 a transfer
const REFUEL_REACH := 0x39D0  # 0x21574: the pod within this on x, y and z
const LOW := 0x100  # dial below this: the low fuel warning (0x6ECE)
const VERY_LOW := 0x80  # below this: every 0x100 blanks instead of 0x200

var fuel := 0  # +$7A
var capacity := 0  # +$E2
var total := 0  # +$D2
var scale := 0  # +$BC
var rate := 0  # +$BE
var leak := 0  # +$B6: 0x15E more for each hit on the fuel system (0x19B9C)
var tanks := {}  # load index -> what that tank still holds (+$0E)
var tank := -1  # +$D6: the load index of the tank in use
var out := false  # +$B4: ran dry
var warn_clock := 0  # 0xBF3E: vertical blanks since the last warning


func _init(exe: AmigaExe, design: int, stage: int, charge_rate: int) -> void:
	if exe == null:
		return
	var rec := DESIGNS + design * DESIGN_SIZE
	var sub := rec + exe.s16(rec + 4)
	for j in maxi(stage, 0):
		sub += exe.s16(sub + 0x0A)
	var d0: int = maxi(exe.s16(sub + 0x0C), 1)
	capacity = d0 << 8
	fuel = capacity
	scale = 0x1000000 / d0
	rate = (exe.u16(sub + 0x0E) * ((charge_rate >> 4) + 4)) >> 4
	total = fuel


## The fuel tanks in a hangar load ([item, count, stage] per hardpoint):
## each holds its share of the capacity.
func add_tanks(exe: AmigaExe, load: Array) -> void:
	tanks.clear()
	for k in load.size():
		var e: Array = load[k]
		if e[0] < 0 or e[1] <= 0:
			continue
		var rec: int = DESIGNS + e[0] * DESIGN_SIZE
		if exe.s16(rec + 0x0A) != 7:
			continue
		var sub: int = rec + exe.s16(rec + 4)
		for j in e[2]:
			sub += exe.s16(sub + 0x0A)
		var n := exe.u16(sub + 0x0C)
		tanks[k] = (((capacity >> 16) * n) << 8) + (((capacity & 0xFFFF) * n) >> 8)
	_next_tank()
	_sum()


func _sum() -> void:
	total = fuel
	for k in tanks:
		total += maxi(tanks[k], 0)


## 0x11DFA: the first tank (in load order) with fuel left, or none.
func _next_tank() -> void:
	tank = -1
	var keys := tanks.keys()
	keys.sort()
	for k in keys:
		if tanks[k] > 0:
			tank = k
			return


## The dial value (0..0x400, 0x1FCDA).
func dial() -> int:
	return mini(((fuel >> 6) * scale) >> 16, 0x400)


## 0xBF40, one frame: speed +$C2, shield power +$C6, the leak, 2 with the
## engine on, 16 per cloak level when cloaked; masked by 0x7266 (0xFFFF; the
## cheat clears it), times the rate >> 8. Returns "" or the warning to give:
## "low" (0x6ECE), "out" (0x6ED2, ran dry: also uncloaks, 0x21496).
func burn(speed: int, power: int, engine: bool, cloak: int, blanks := 5) -> String:
	warn_clock = mini(warn_clock + blanks, 0xFFFF)
	if fuel <= 0 and tank < 0:
		return _dry()
	var d2 := (absi(speed) & 0xFFFF) + power + leak + (2 if engine else 0) + cloak * 16
	d2 = ((d2 & 0xFFFF) * rate) >> 8
	total -= d2
	if tank >= 0:
		tanks[tank] -= d2
		if tanks[tank] <= 0:
			total -= tanks[tank]
			tanks[tank] = 0
			_next_tank()
		return ""
	var said := ""
	var d := dial()
	if d < LOW and warn_clock >= (0x100 if d <= VERY_LOW else 0x200):
		said = "low"
		warn_clock = 0
	fuel -= d2
	if fuel <= 0:
		out = true
		fuel = 0
		total = 0
		return _dry()
	return said


func _dry() -> String:
	if warn_clock >= 0x100:
		warn_clock = 0
		return "out"
	return "dry"


## Shift+F (0x21556): up to 2000 from a pod holding `pod_fuel`; returns how
## much it took (the pod is used up when that is all it had).
## 0x1B384: a fuel tank let go. What it holds (+$0E) comes off the total
## +$D2, it is emptied and the next tank chosen (0x11DFA).
func jettison(k: int) -> void:
	if not tanks.has(k):
		return
	total -= maxi(tanks[k], 0)
	tanks[k] = 0
	_next_tank()


## 0x18820 (driving into a fuel dump): the main tank is filled, d0 = +$E2 -
## +$7A added to +$7A and to the total +$D2. The tanks are left as they are.
func fill() -> void:
	var d := capacity - fuel
	fuel += d
	total += d


func refuel(pod_fuel: int) -> int:
	var d1 := mini(REFUEL_STEP, capacity - fuel)
	if d1 <= 0:
		return 0
	d1 = mini(d1, pod_fuel)
	fuel += d1
	total += d1
	out = false
	return d1


func save() -> Array:
	return [fuel, capacity, total, scale, rate, leak, tanks.duplicate(), tank, out]


static func load_from(a: Array) -> Fuel:
	var f := Fuel.new(null, 0, 0, 0)
	f.fuel = a[0]
	f.capacity = a[1]
	f.total = a[2]
	f.scale = a[3]
	f.rate = a[4]
	f.leak = a[5]
	for k in a[6]:
		f.tanks[int(k)] = a[6][k]
	f.tank = a[7]
	f.out = a[8]
	return f
