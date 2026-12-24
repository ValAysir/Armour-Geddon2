class_name Strategy
extends RefCounted
## The strategy layer: resources, mines and factories, manufacturing, research,
## the game-time clock, the rocket race and the missions. A port of the game's
## own code; addresses refer to docs/FORMATS.md ("Strategy layer").
##
## The map's sites come from WorldMap.structures:
## - factories (class 4, enemy 20), 32 records at 0x113BA8 (0x20 bytes);
## - mines (class 5, enemy 21), 24 records at 0x113FA8 (0x1C bytes), with their
##   starting stocks from 0x513EA.
## A factory has one chain of mines per resource: it pulls each resource from
## the head of its chain, mine after mine. Mines are put on a factory's chains
## on the RESOURCE screen (link_mine).
##
## Everything here advances in world passes (world_pass(), the strategy part of the
## update pass 0x1539E / 0x1542C). The original runs one pass per vertical blank
## on the management screens and one per drawn frame in the 3D view; the game
## clock is real time (vblank()).

const ITEMS := 0x25C78  # 24 records of 0x22 bytes ("designs" in combat.gd)
const ITEM_SIZE := 0x22
const ITEM_COUNT := 24
const RESEARCHED := 23  # the research round robin stops before item 23 (materials)
const MINE_STOCKS := 0x513EA  # 4 longs (kg) per mine, in map order
const MISSION_OFFSETS := 0x52072  # 32 words, offsets from MISSION_BASE
const MISSION_BASE := 0x520B2
const MISSION_COUNT := 32
const MISSION_HEADER := 0x4BE0  # "Mission n (of m)"
const MISSION_OPEN := 0x4BFE  # "Mission status: Incomplete"
const MISSION_DONE := 0x4C1E  # "Mission status: Completed"
const MISSION_COORDS := 0x534D0  # "Coordinates: x,z"
const MISSION_OBJECTIVE := 0x534EA
const MISSION_NOTES := 0x534FE
## Mission unlock lists (0x18B1A): mission numbers up to a 0, then factory
## indices and mine indices to reveal, each up to a negative byte. The start of
## a new game reads UNLOCK_START; completing mission m reads UNLOCKS[m]
## (jump table 0x189E0; missions 0 and 12-15 have none).
const UNLOCK_START := 0x18BA8
const UNLOCKS := {
	1: 0x18BAE, 2: 0x18BB3, 3: 0x18BB8, 4: 0x18BBC, 5: 0x18BC0, 6: 0x18BC5, 7: 0x18BCA,
	8: 0x18BCD, 9: 0x18BD0, 10: 0x18BD3, 11: 0x18BD7, 16: 0x18BDA, 17: 0x18BE2,
	18: 0x18BEB, 19: 0x18BF5, 20: 0x18BFC, 21: 0x18C04, 22: 0x18C0D, 23: 0x18C17,
}
## Extra effects of the unlock handlers 0x18AAA..0x18AF2: [our rate, enemy rate].
const RATE_EFFECTS := {18: [10, -10], 19: [80, 0], 20: [40, -40]}
const SCIENTIST_BONUS := {22: 15}  # 0x18AF2: rescued scientists join the pool
const MISSION_LAUNCH := 21  # capture the launch site (bit tested by the rocket race)
const MISSION_FINAL := 18  # needed before our rocket can win
const RESOURCES := ["EXPLODIUM", "PETROXONIUM", "ELECTINIUM", "STRUCTONIUM"]
const VBLANKS_PER_MINUTE := 75  # 0x21E8E: one game minute per 1.5 s (PAL)
const STOCK_CAP := 0x1312D000  # 0x10FB8: recycling stops adding here
const START_SCIENTISTS := 10  # 0x1FB22
## Hangar (equipment screen 0x114B0).
const HANGAR_VEHICLES := 0x12160  # what the stores box offers to an empty slot
const HANGAR_LISTS := 0x1213A  # per vehicle design: pointer to its weapon list
const HARDPOINTS := 0x1AC56  # per design: hardpoints (x, y, z, mask) up to x >= 1000
const HARDPOINT_SCALE := 0x1B7C8  # per design: screen scale of the hardpoint plan
const LIFT_KIND := 0x1E836  # per player state: which of a base's three lifts
const LIFT_HEADING := 0x11DBE  # per lift: the heading a vehicle leaves it with
const SLOTS := 6
const VEHICLE_ITEMS := 9  # items 0-8 are vehicles
const ROUTE_POINTS := 5  # point 0 and four waypoints (0x4500: no insert at count 4)
const BASE_PIXELS := 0x107CE  # per base: the map pixel of its route point 0
const LOG_TARGET := 0xD068  # "(n) TARGET REACHED"
const LOG_DISENGAGED := 0xD084  # "(n) AUTO PILOT DISENGAGED" (no reference to it found yet)
const LOG_LOST := 0xD0A7  # "(n) AUTO PILOT LOST"
## The message log (0xD32E: ring of 0x0C-byte entries at 0xD0C4..0xD31C).
## A message is a template (the arguments to record, up to a 0: 0xFE day,
## 0xFF time, 0x17 vehicle state, 0xFD slot digit, 0x16 unit class, other a
## structure class) followed by the text to print, up to its new line.
const LOG_SIZE := 50
const LOG_DAY := 0xCD52
const LOG_PILOTED := 0xCD5A
const LOG_DESTROYED := 0xCF52  # one of our vehicles
const LOG_STRUCTURE := 0xCF7B
const LOG_LIBERATED := 0xCFE4
const LOG_MISSION := 0xD003
const LOG_MINE := 0xD03F
const LOG_FACTORY := 0xD052


## A player vehicle record (0x10FFCE + 0xE6 x slot) as the hangar sees it,
## with its load (eight 0x1A-byte entries at 0x50EDA + +$84).
class VehicleSlot:
	var design := -1  # +$10, the item; -1 = empty (+$66 negative)
	var deployed := false  # +$00 not negative: it has gone up a lift
	var load: Array = []  # per hardpoint [item, count, stage]; item -1 = empty
	var weight := 0  # +$CE: the vehicle stage's weight plus its load
	var x := 0
	var z := 0
	var heading := 0
	## Its route (0x10FDEE + 0x16 x slot): a count word, then up to five points
	## as map pixels, point 0 the base it went up from; each point also has a
	## correction word pair 0x84 bytes on (+$84 / +$86) that refines the pixel
	## to an exact position. Entries here: [px, py, fx, fy].
	var route: Array = [[0x1A, 0xB7, 0, 0]]  # 0x1FA88: (26, 183) at a new game
	## +$1F, the autopilot target: 0 none, 1-5 route point n-1, 6-11 another
	## slot's vehicle (slot n-6); negative once reached (it keeps steering round
	## it). Kept here for saving; while the vehicle runs, `sim` holds it.
	var target := 0
	## The running vehicle (GroundVehicle, Aircraft or Rotorcraft) once deployed:
	## every world pass moves it (slot_pass), driven or not. Not saved; rebuilt
	## from x, z, heading, target, throttle and speed.
	var sim = null
	var throttle := 0  # the ground vehicle's throttle and speed, for saving
	var beacon := false  # +$0F not negative: beacon on (B, 0x20E14)
	## +$8D: 0 free, 1 riding a lift, 2 waiting at the bottom for one (launch);
	## depth: how far below the ground it is (the lift's y).
	var lift := 0
	var depth := 0
	var fuel: Fuel = null
	var wreck: Wreck = null  # destroyed while nobody drove it (Combat.slot_wrecks)
	var dead_in_lift := false  # state 0x3F: destroyed on a lift (0x19D4E), recycled at the bottom
	var lost_by := ""  # "water" / "sunk": its sim was lost that way; Combat.slot_wrecks makes the wreck
	var engine := false  # +$0E bit 7 (a launch leaves it off, 0x1C4B2)
	var brake := false  # +$D0
	var speed := 0


## One development stage of an item (0x0C-byte head, recipe before it).
class Stage:
	var addr := 0
	var cost := 0  # +0: research points; negative = developed at the start, stock -cost-1
	var mult := 0  # recipe word 0: visits of a factory to build one
	var recipe: Array = []  # [resource, kg per factory visit]
	var weight := 0  # +4 (unsigned)
	var pack := 0  # +6: rounds per item, or 1
	var info := 0  # +8: offset of the stage's description


## Vehicles, weapons and devices (records at 0x25C78, set up at 0x25BEA).
class ItemType:
	var index := 0
	var name := ""
	var flags := 0  # +$06
	var kind := 0  # +$0A: vehicle design or weapon type
	var stages: Array[Stage] = []
	var stock := 0  # +$12: in the stores
	var developed := -1  # +$20: stage in use (-1 = not developed)
	var researching := -1  # +$1E: stage being developed (-1 = none left)
	var remaining := 0  # +$14: research points still needed
	var scientists := 0  # +$0E: assigned on the R&D screen


class Factory:
	var index := 0
	var site: WorldMap.Structure
	var chains := PackedInt32Array([-1, -1, -1, -1])  # +$02..+$08: first mine per resource
	var needs := PackedInt32Array([0, 0, 0, 0])  # +$0A..+$10: kg still to pull for the item
	var queue: Array = [[-1, 0], [-1, 0], [-1, 0]]  # +$12..+$1C: [item, count]
	var starved := false  # +$1E: a chain ran dry last visit


class Mine:
	var index := 0
	var site: WorldMap.Structure
	var stock := PackedInt64Array([0, 0, 0, 0])  # +$0A..+$16, kg
	var next := PackedInt32Array([-1, -1, -1, -1])  # +$02..+$08: next mine in each chain
	var factory := -1  # +$1A: the factory it supplies (-1 = none)


class Mission:
	var number := 0
	var addr := 0
	var x := 0  # map position >> 10 (about 7.8 m)
	var z := 0
	var points: Array = []  # extra [x, z] pairs
	var briefing := PackedByteArray()  # the four texts, with the printer's control codes
	var coords_note := PackedByteArray()
	var objective := PackedByteArray()
	var notes := PackedByteArray()


var items: Array[ItemType] = []
var factories: Array[Factory] = []
var mines: Array[Mine] = []
var missions: Array[Mission] = []
var targets := PackedInt32Array()  # 0x113B08: structures still to go per mission
var available := PackedInt32Array()  # 0x18B88, in the order they came
var available_mask := 0  # 0x18B12
var completed_mask := 0  # 0x18B16
var class_start := PackedInt32Array()  # 0x113B28: structures per class at the start
var class_count := PackedInt32Array()  # 0x113B68: now
var scientists := START_SCIENTISTS  # 0x11B8E: free scientists
var rate_ours := 0  # 0x4460: our manufacture rate
var rate_enemy := 0  # 0x4462
var rocket_ours := 0  # 0x4454: percent << 16
var rocket_enemy := 0  # 0x4458
var materials := 0  # 0x445C: delivered building materials, << 16
var outcome := 0  # 0x4450: 1 = our rocket launched, 2 = theirs
var recycle_mine: Mine = null  # 0x10FF6
var day := 1
var hour := 12
var minute := 0
var daylight := 0  # palette step 0 (day) .. 11 (night), 0x3600
var messages: Array[String] = []  # newest last
var slots: Array[VehicleSlot] = []
var log_entries: Array = []  # [text address, argument bytes], oldest first
var lifts: Array[WorldMap.Structure] = []  # 0x10FEF6: three per base, in map order
## The lifts' movement (0x1D24C): +$01 state (0 standing, 1 going down,
## -1 coming up), +$06 y (0 at the top .. LIFT_DEPTH at the hangar), +$10 the
## slot riding it.
class LiftState:
	var state := 0
	var y := 0
	var rider := -1
var lift_states: Array[LiftState] = []
## The bases (class 0, the pointers 0x10FDA0 / 0x10FDBE / 0x10FDDC; map
## order) and, per base, the lifts broken by its health (0x22468, 4 bytes a
## base: health 24 up, 16 up, 8 up, below 8; bit n = its lift n).
var bases: Array = []
## The base list 0x10FD90 (built at 0x22316: three 0x1E-byte records, one per
## base in map order, at the control tower's x, 0xE00 up, z; +$10 the tower
## structure) and the current base 0x10FDEA (the first at a new game,
## 0x1FBB4): the tower view's and the tower watch's base. Shift+B makes the
## first record the second target +$98 (0x20E44).
var base_marks: Array[Pod] = []
var base := 0  # 0x10FDEA, as an index
var lift_breaks := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
const LIFT_DEPTH := 0x7D0  # 2000
const LIFT_STEP := 0x64  # 100 a frame
const LOG_RETRIEVED := 0xCDAC  # "(n) RETRIEVED INTO BASE"
const LOG_RECYCLED := 0xCF2E  # "(n) RETRIEVED AND RECYCLED"
var retrieved: Array[int] = []  # slots retrieved since the 3D view last looked
var on_message := Callable()  # also called with each message
var minute_due := false  # 0x1CF4E
var _blank := VBLANKS_PER_MINUTE  # 0x24516
var _rocket_wait := 7  # 0x4452
var _rd := 0  # 0x173C8
var _mf := 0  # 0x2B50
## The five teleport pods (records 46-50, 0x112922). A new game drops one by
## base Alpha's control tower (0x1FB2A); bombers drop more.
class Pod:
	var state := -1  # -1 none, POD_FALLING (0x36), POD_RESTING (0x38)
	var x := 0
	var y := 0
	var z := 0
	var vy := 0  # +$2E
	var heading := 0  # +$6A: turns 0x20 a frame
	var count := -1  # +$BE: counts down during a teleport; lit from 0x14 to 0
	var fuel := -1  # a fuel pod (records 51-53, 0x112DA0): what it holds (+$7A)
const POD_FALLING := 0x36
const POD_RESTING := 0x38
const POD_TYPE := -200  # +$12 = 0xFF38
const POD_SHAPE := 0xE980  # +$4C
const POD_SHAPE_LIT := 0xE950
var pods: Array[Pod] = []
## Fuel pods (0x1B510): dropped like a bomb, they fall (state 0x37, 20 faster
## a frame up to 400) and rest 0x280 above the ground (0x39).
var fuel_pods: Array[Pod] = []
const FUEL_FALLING := 0x37
const FUEL_RESTING := 0x39
const FUEL_REST := 0x280
var pod_rest := 0  # half the pod shape's size (+$40 >> 1): the height it comes to rest at
var _exe: AmigaExe
var _map: WorldMap


func _init(exe: AmigaExe, map: WorldMap) -> void:
	_exe = exe
	_map = map
	_load_items()
	_load_sites()
	_load_missions()
	for k in SLOTS:
		slots.append(VehicleSlot.new())
	for st in map.structures:
		if st.cls == -1:  # 0x223A4: the class -1 objects are the lifts
			lifts.append(st)
			lift_states.append(LiftState.new())
	for k in 5:
		pods.append(Pod.new())
	for k in 3:
		fuel_pods.append(Pod.new())
	# 0x1FB2A: the first pod, 0x1388 east of the first control tower (the
	# class 0 structures in map order), falling from 20000 up.
	var towers := map.structures.filter(func(st): return st.cls == 0)
	bases = towers
	for st in towers.slice(0, 3):
		var m := Pod.new()
		m.state = 0  # +$00 cleared: never dropped as a target
		m.x = st.x
		m.y = -0xE00
		m.z = st.z
		base_marks.append(m)
	_lift_order()
	if towers.size() > 0:
		pods[0].state = POD_FALLING
		pods[0].x = towers[0].x + 0x1388
		pods[0].y = -20000
		pods[0].z = towers[0].z
	# New game, 0x1FA60..0x1FB1C.
	_unlock(UNLOCK_START)
	if map.launch_site != null:
		rocket_ours = map.launch_site.health << 16
		var m := missions[MISSION_LAUNCH]
		m.x = map.launch_site.x >> 10  # 0x220BA: the briefing points at the kept site
		m.z = map.launch_site.z >> 10
	_set_daylight()


# --- Setting up ---------------------------------------------------------------

func _load_items() -> void:
	for i in ITEM_COUNT:
		var a := ITEMS + i * ITEM_SIZE
		var it := ItemType.new()
		it.index = i
		it.name = _pascal(a + _exe.s16(a))
		it.flags = _exe.u16(a + 6)
		it.kind = _exe.s16(a + 0x0A)
		var s := a + _exe.s16(a + 4)
		while true:
			var st := Stage.new()
			st.addr = s
			st.cost = _exe.s16(s)
			var r := s + _exe.s16(s + 2)
			st.mult = _exe.s16(r)
			r += 2
			while _exe.s16(r) >= 0:
				st.recipe.append([_exe.s16(r) >> 1, _exe.s16(r + 2)])
				r += 4
			st.weight = _exe.u16(s + 4)
			st.pack = _exe.s16(s + 6)
			st.info = _exe.s16(s + 8)
			it.stages.append(st)
			if _exe.s16(s + 0x0A) == 0:
				break
			s += _exe.s16(s + 0x0A)
		# 0x25BF0: the first stage, or the one after it when the first is
		# already developed (negative cost = starting stock + 1).
		it.researching = 0
		var c := it.stages[0].cost
		if c < 0:
			it.stock = -c - 1
			it.developed = 0
			it.researching = 1 if it.stages.size() > 1 else -1
			c = it.stages[1].cost if it.researching > 0 else 0
		it.remaining = c
		items.append(it)


static func _pascal_bytes(exe: AmigaExe, a: int) -> String:
	var s := ""
	for k in exe.u8(a):
		s += char(exe.u8(a + 1 + k))
	return s


func _pascal(a: int) -> String:
	return _pascal_bytes(_exe, a)


## 0x2205C: factories and mines in map order, starting stocks, counts per class
## and the enemy's manufacture rate (+8 per enemy factory, 0x2226A).
func _load_sites() -> void:
	class_start.resize(32)
	targets.resize(MISSION_COUNT)
	for st in _map.structures:
		if st.cls >= 0 and st.cls <= 31:
			class_start[st.cls] += 1
		if st.mission >= 0 and st.mission < MISSION_COUNT:
			targets[st.mission] += 1
		if st.cls == 4 or st.cls == 20:
			var f := Factory.new()
			f.index = factories.size()
			f.site = st
			factories.append(f)
			if st.cls == 4:
				st.known = true  # 0x2225E: $11 = $40, which also clears the trigger
				st.trigger = false
			else:
				rate_enemy += 8
		elif st.cls == 5 or st.cls == 21:
			var m := Mine.new()
			m.index = mines.size()
			m.site = st
			for r in 4:
				m.stock[r] = _exe.s32(MINE_STOCKS + m.index * 16 + r * 4)
			mines.append(m)
			if st.cls == 5:
				st.known = true
				st.trigger = false
				recycle_mine = m  # 0x222D0: the last of our own mines
	class_count = class_start.duplicate()


func _load_missions() -> void:
	for n in MISSION_COUNT:
		var m := Mission.new()
		m.number = n
		var a := MISSION_BASE + _exe.s16(MISSION_OFFSETS + n * 2)
		m.addr = a
		m.x = _exe.s16(a)
		m.z = _exe.s16(a + 2)
		a += 4
		while _exe.s16(a) >= 0:
			m.points.append(_exe.s16(a))
			a += 2
		a += 2
		var texts: Array[PackedByteArray] = []
		for k in 4:
			var t := text_at(a)
			texts.append(t)
			a += t.size() + 1
		m.briefing = texts[0]
		m.coords_note = texts[1]
		m.objective = texts[2]
		m.notes = texts[3]
		var pairs: Array = []
		for k in range(0, m.points.size() - 1, 2):
			pairs.append([m.points[k], m.points[k + 1]])
		m.points = pairs
		missions.append(m)


## A text of the game's printer, up to (not including) its 0 byte. Number codes
## (0x1B / 0x1D) carry four argument bytes that may be 0, so they are skipped.
func text_at(a: int) -> PackedByteArray:
	var out := PackedByteArray()
	while true:
		var c := _exe.u8(a)
		if c == 0:
			break
		var n := 1
		if c == 0x1B or c == 0x1D:
			n = 5
		elif c == 0x1C or c == 0x13 or c == 0x12:
			n = 3
		elif c == 0x1E or c == 0x14 or c == 0x0D:
			n = 2
		for k in n:
			out.append(_exe.u8(a + k))
		a += n
	return out


# --- Missions -----------------------------------------------------------------

## 0x18B1A: add the missions of an unlock list and reveal its sites (0x18B42).
## Mission 16's list has no end byte after its mines, so it runs on into
## mission 17's list (mines 0, 0, 18, 22, 0, 3, 4): kept as in the game.
func _unlock(a: int) -> void:
	while true:
		var n := _exe.u8(a)
		a += 1
		if n == 0:
			break
		if available_mask & (1 << n):
			continue
		available_mask |= 1 << n
		available.append(n)
	while _exe.u8(a) < 0x80:
		var i := _exe.u8(a)
		a += 1
		if i < factories.size():
			factories[i].site.known = true
	a += 1
	while _exe.u8(a) < 0x80:
		var i := _exe.u8(a)
		a += 1
		if i < mines.size():
			mines[i].site.known = true


func is_completed(n: int) -> bool:
	return (completed_mask >> n) & 1 == 1


## 0x18976: a mission's target is gone (destroyed, captured, or picked up).
func _mission_target(st: WorldMap.Structure) -> void:
	var n := st.mission
	if n == 0:
		return
	st.mission = 0
	targets[n] -= 1
	if targets[n] > 0:
		say("TARGETS REMAINING %d" % targets[n])
		Game.message(1, 0x4E30, 0x14, {0x18: targets[n] & 0xFF})  # 0x189C4
		return
	say("MISSION COMPLETED")
	Game.message(1, 0x4E1D, 0x14)  # 0x18990
	log_event(LOG_MISSION)
	completed_mask |= 1 << n
	if UNLOCKS.has(n):
		var fx: Array = RATE_EFFECTS.get(n, [0, 0])
		rate_ours += fx[0]
		rate_enemy += fx[1]
		scientists += SCIENTIST_BONUS.get(n, 0)
		_unlock(UNLOCKS[n])


## Port: the entry of the available list the maps and the HUD point out: the
## one last looked at on the MISSIONS screen, or once that is done the first
## still open; -1 when none is.
func current_mission(page: int) -> int:
	if page >= 0 and page < available.size() and not is_completed(available[page]):
		return page
	for i in available.size():
		if not is_completed(available[i]):
			return i
	return -1


## Port: where entry `i` still has something to do, x and z >> 10 as in its
## briefing. One with several places loses each as its last target goes.
func mission_places(i: int) -> Array[Vector2i]:
	var m := missions[available[i]]
	var all: Array[Vector2i] = [Vector2i(m.x, m.z)]
	for p in m.points:
		all.append(Vector2i(p[0], p[1]))
	if all.size() == 1:
		return all
	var left := {}
	for st in _map.structures:
		if st.mission != m.number:
			continue
		var at := Vector2i(st.x >> 10, st.z >> 10)
		var best := all[0]
		for p in all:
			if (p - at).length_squared() < (best - at).length_squared():
				best = p
		left[best] = true
	return all.filter(func(p): return left.has(p)) if not left.is_empty() else all


## The texts of the MISSIONS screen for entry `i` of the available list
## (0x4B28): header, briefing, coordinates, objective, notes and status.
func mission_page(i: int) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	if i < 0 or i >= available.size():
		return out
	var m := missions[available[i]]
	var head := text_at(MISSION_HEADER)
	_patch_word(head, 16, i + 1)  # 0x4BF0
	_patch_word(head, 26, available.size())  # 0x4BFA
	out.append(head)
	out.append(m.briefing)
	var co := text_at(MISSION_COORDS)
	_patch_word(co, 16, m.x)  # 0x534E0
	_patch_word(co, 22, m.z)  # 0x534E6
	out.append(co)
	out.append(m.coords_note)
	out.append(text_at(MISSION_OBJECTIVE))
	out.append(m.objective)
	out.append(text_at(MISSION_NOTES))
	out.append(m.notes)
	out.append(text_at(MISSION_DONE if is_completed(m.number) else MISSION_OPEN))
	return out


## Writes a number into the word of a 0x1B code (code, digits, pad, word).
static func _patch_word(t: PackedByteArray, at: int, v: int) -> void:
	if at + 1 < t.size():
		t[at] = (v >> 8) & 0xFF
		t[at + 1] = v & 0xFF


# --- Sites --------------------------------------------------------------------

func factory_of(st: WorldMap.Structure) -> Factory:
	for f in factories:
		if f.site == st:
			return f
	return null


func mine_of(st: WorldMap.Structure) -> Mine:
	for m in mines:
		if m.site == st:
			return m
	return null


## 0x1DC4 / 0x1DDC: take a mine off every chain and off its factory.
func unlink_mine(m: Mine) -> void:
	m.factory = -1
	for f in factories:
		for r in 4:
			if f.chains[r] == m.index:
				f.chains[r] = m.next[r]
				m.next[r] = -1
	for o in mines:
		for r in 4:
			if o.next[r] == m.index:
				o.next[r] = m.next[r]
				m.next[r] = -1


## 0x1BA6..0x1C1E (drag a mine onto a factory on the RESOURCE screen): our mine
## goes to the head of the factory's chain for each resource it still holds.
func link_mine(m: Mine, f: Factory) -> bool:
	if m.site.cls != 5 or f.site.cls != 4:  # 0x1AA0, 0x1BBC
		return false
	unlink_mine(m)
	m.factory = f.index
	for r in 4:
		if m.stock[r] != 0:
			m.next[r] = f.chains[r]
			f.chains[r] = m.index
	return true


## Total kg of a resource on a factory's chain (0x229C).
func chain_stock(f: Factory, r: int) -> int:
	var t := 0
	var i := f.chains[r]
	var guard := 0
	while i >= 0 and guard < mines.size():
		t += mines[i].stock[r]
		i = mines[i].next[r]
		guard += 1
	return t


## Sets a factory's production queue entry (the MANU screen: 0x2184 picks the
## item and slot, 0x2000 / 0x207A change the count, 0..99). Changing the item
## in the first slot drops what was pulled for the old one (0x21C6).
func set_order(f: Factory, slot: int, item: int, count: int) -> void:
	if slot == 0 and f.queue[0][0] != item:
		f.needs = PackedInt32Array([0, 0, 0, 0])
	f.queue[slot] = [item, clampi(count, 0, 99)]


## Percentage of the current item already pulled in (0x21FC).
func progress(f: Factory) -> int:
	var item: int = f.queue[0][0]
	if item < 0 or items[item].developed < 0:
		return 0
	var st: Stage = items[item].stages[items[item].developed]
	var total := 0
	var left := 0
	for e in st.recipe:
		total += e[1]
		left += f.needs[e[0]]
	total *= st.mult
	if total == 0:
		return 0
	if left == 0:
		return 0
	return (total - left) * 100 / total


# --- The pass -----------------------------------------------------------------

## Vertical blanks of real time (the interrupt at 0x21B24): one game minute per
## 75, `factor` per blank (0x21B66: the passes per frame in the 3D view, 1 on
## the management screens).
func vblank(count := 1, factor := 1) -> void:
	if Net.guest():
		return  # port: the host's clock
	for k in count:
		_blank -= factor
		if _blank < 0:
			_blank = VBLANKS_PER_MINUTE
			minute_due = true


## The strategy part of one world pass.
func world_pass() -> void:
	pod_pass()
	lift_pass()
	if minute_due:  # 0x1CF50
		minute_due = false
		_minute()
	_rocket()  # 0x4376
	_research()  # 0x17350, which ends in the manufacture step 0x2B54


## The pods' state routines: falling (0x1B2C2: 20 faster a frame up to 400,
## until half their size above the ground) and resting (0x1B30C), turning
## all the while.
func pod_pass() -> void:
	if pod_rest == 0:
		var id := _map.shape_for_type(POD_TYPE)
		pod_rest = maxi(absi(_exe.s32(Game.shapes[id].addr + 0x22)) >> 1, 1) if id >= 0 and Game.shapes.size() > id else 1
	for p in pods:
		if p.state < 0:
			continue
		p.heading = (p.heading + 0x20) & 0x7FF
		if p.state == POD_FALLING:
			if p.vy < 400:
				p.vy += 20
			p.y += p.vy
			if p.y > -pod_rest:
				p.y = -pod_rest
				p.state = POD_RESTING
		elif p.count >= 0:
			p.count -= 1
	for p in fuel_pods:
		if p.state < 0:
			continue
		p.heading = (p.heading + 0x20) & 0x7FF
		if p.state == FUEL_FALLING:
			if p.vy < 400:
				p.vy += 20
			p.y += p.vy
			if p.y > -FUEL_REST:
				p.y = -FUEL_REST
				p.state = FUEL_RESTING


## A fuel pod carrying `fuel` let go at (x, y, z), or null when all three
## are out. The game drops it as a bomb and makes the pod (0x1B510) once it
## is below 0x280; the port makes the falling pod at once, as for teleports.
func drop_fuel_pod(x: int, y: int, z: int, fuel: int):
	for p in fuel_pods:
		if p.state < 0:
			p.state = FUEL_FALLING
			p.x = x
			p.y = mini(y, -FUEL_REST)
			p.z = z
			p.vy = 0
			p.fuel = fuel
			return p
	return null


## Shift+F (0x21556): a pod within 0x39D0 on x, y and z gives up to 2000 to
## `f`; a pod that gives its last is gone. Returns what was taken (-1: no pod
## near).
func refuel(f: Fuel, x: int, y: int, z: int) -> int:
	for p in fuel_pods:
		if p.state < 0 or absi(p.x - x) > Fuel.REFUEL_REACH or absi(p.z - z) > Fuel.REFUEL_REACH \
				or absi(p.y - y) >= Fuel.REFUEL_REACH:
			continue
		var took := f.refuel(p.fuel)
		p.fuel -= took
		if p.fuel <= 0:
			p.state = -1
		return took
	return -1


## F (0x214FC): the next live fuel pod after `now` (+$98), or null.
func next_fuel_pod(now):
	var from := fuel_pods.find(now)
	for i in 3:
		var p: Pod = fuel_pods[(from + 1 + i) % 3 if from >= 0 else i]
		if p.state >= 0:
			return p
	return null


## 0x204D4: the current base steps to the next one (wrapping after the
## third) whose tower stands (+$16 not negative), trying `tries` of them; with
## `here` the current one is tried first (0x204E6, the tower watch). False,
## and no change, when none stands.
func next_base(tries: int, here := false) -> bool:
	var n := base_marks.size()
	if n == 0:
		return false
	var b := base if here else (base + 1) % n
	for i in tries:
		if bases[b].health >= 0:
			base = b
			return true
		b = (b + 1) % n
	return false


## A vehicle's fuel at launch (0x1C388).
func new_fuel(v: VehicleSlot) -> Fuel:
	var f := Fuel.new(_exe, v.design, maxi(items[v.design].developed, 0), Game.difficulty[2])
	f.add_tanks(_exe, v.load)
	return f


## The pod a vehicle at (x, z) stands under (0x16F80: within 0x280 either
## way of it), or null.
func pod_over(x: int, z: int):
	for p in pods:
		if p.state >= 0 and absi(p.x - x) <= 0x280 and absi(p.z - z) <= 0x280:
			return p
	return null


## A free pod record for a new pod falling from (x, y, z) (0x1B254), or null.
func drop_pod(x: int, y: int, z: int):
	for p in pods:
		if p.state < 0:
			p.state = POD_FALLING
			p.x = x
			p.y = y + 0x300
			p.z = z
			p.vy = 0
			p.count = -1
			return p
	return null


## 0x172E6: the clock in the "DD:HH:MM" text; the daylight palette is
## recomputed every ten minutes (0x3600).
func _minute() -> void:
	minute += 1
	if minute % 10 != 0:
		return
	if minute == 60:
		minute = 0
		hour += 1
		if hour == 24:
			hour = 0
			day += 1
			log_event(LOG_DAY)  # 0x17344
	_set_daylight()


func clock_text() -> String:
	return "%02d %02d:%02d" % [day, hour, minute]  # "Time DD HH:MM" at 0xCC83


## 0x3600: 06:00 is step 11 (night) and each ten minutes brightens by one;
## 20:00 starts the dusk the same way; steps index the palettes at 0x3886.
func _set_daylight() -> void:
	var tens := minute / 10
	if hour < 20:
		if hour < 6:
			daylight = 11
		else:
			daylight = maxi(0, 11 - ((hour - 6) * 6 + tens))
	else:
		daylight = mini(11, (hour - 20) * 6 + tens)


## 0x4376, every eighth pass. Our rocket needs the launch site (mission 21)
## once it passes 25 % and mission 18 to launch at 100 %; it grows by twice our
## manufacture rate, paid from the delivered materials. The enemy's grows by
## twice theirs and wins at 100 %.
func _rocket() -> void:
	_rocket_wait -= 1
	if _rocket_wait >= 0:
		return
	_rocket_wait = 7
	var ours := rocket_ours >> 16
	var grow := ours < 25
	if not grow:
		if ours >= 100 and is_completed(MISSION_FINAL):
			rocket_ours = 100 << 16
			if not Game.testers:  # 0x441E: testers play on
				outcome = 1  # 0x4426: the game ends (Game.ended)
			return
		grow = is_completed(MISSION_LAUNCH)
	if grow:
		var d := rate_ours * 2
		var p := rocket_ours + d
		var left := materials - d
		if left < 0:
			p += left
			left = 0
		rocket_ours = p
		materials = left
		if _map.launch_site != null:
			_map.launch_site.health = p >> 16
			_map.reshape(_map.launch_site)  # 0x43EC: the rocket on the site grows
	if (rocket_enemy >> 16) >= 100:
		rocket_enemy = 100 << 16
		if not Game.testers:  # 0x443C
			outcome = 2  # 0x4444: the game ends (Game.ended)
		return
	rocket_enemy += rate_enemy * 2


## 0x17350: one item's research per pass (items 0-22 in turn), using the
## scientists assigned to it.
func _research() -> void:
	var it := items[_rd]
	if it.researching >= 0:
		it.remaining -= it.scientists
		if it.remaining <= 0:
			it.developed = it.researching
			if it.researching + 1 < it.stages.size():
				it.researching += 1
				it.remaining = it.stages[it.researching].cost
			else:
				it.researching = -1
				scientists += it.scientists
				it.scientists = 0
	_rd = (_rd + 1) % RESEARCHED
	_manufacture()


## 0x2B54: one factory per pass (all 32 in turn) pulls resources for the item
## at the head of its queue; when nothing is still needed the item goes into
## the stores.
func _manufacture() -> void:
	_mf = (_mf + 1) % factories.size()
	var f := factories[_mf]
	if f.site.dead:
		return
	f.starved = false
	var item: int = f.queue[0][0]
	if item < 0 or f.queue[0][1] == 0:
		_shift(f)
		return
	var it := items[item]
	if it.developed < 0:
		return
	var st: Stage = it.stages[it.developed]
	if f.needs == PackedInt32Array([0, 0, 0, 0]):  # 0x2C68
		for e in st.recipe:
			f.needs[e[0]] = (e[1] * st.mult) & 0xFFFF
	for e in st.recipe:
		var r: int = e[0]
		var want: int = f.needs[r]
		if want == 0:
			continue
		var take: int = mini(e[1], want)
		# The chain is walked from the factory; a mine that runs dry is taken
		# off the front, but the next link is written into that mine (a5 =
		# a4 at 0x2BFE), so only the first dry mine leaves the chain per visit.
		var prev := -1  # -1 = the factory itself
		var i := f.chains[r]
		while true:
			if i < 0:
				if take != 0:
					f.starved = true
				break
			var m := mines[i]
			if m.stock[r] >= take:  # cmp.l / ble at 0x2BDC
				m.stock[r] -= take
				f.needs[r] = (f.needs[r] - take) & 0xFFFF
				break
			var got := m.stock[r]
			m.stock[r] = 0
			take -= got
			f.needs[r] = (f.needs[r] - got) & 0xFFFF
			var nxt := m.next[r]
			if prev < 0:
				f.chains[r] = nxt
			else:
				mines[prev].next[r] = nxt
			if nxt < 0:
				if take != 0:
					f.starved = true
				break
			m.next[r] = -1
			prev = i
			if take != 0:
				f.starved = true
			i = nxt
	if f.needs != PackedInt32Array([0, 0, 0, 0]):
		return
	it.stock += 1
	f.queue[0][1] -= 1
	if f.queue[0][1] == 0:
		_shift(f)


## 0x2C4A: the next order moves up.
func _shift(f: Factory) -> void:
	f.queue[0] = f.queue[1]
	f.queue[1] = f.queue[2]
	f.queue[2] = [-1, 0]
	f.needs = PackedInt32Array([0, 0, 0, 0])


## 0x10F68 (RECYCLE on the R&D screen): one item from the stores back as 90 %
## of its resources, into our last mine (0x10F92).
func recycle(item: int) -> bool:
	var it := items[item]
	if it.stock <= 0 or it.developed < 0 or recycle_mine == null:
		return false
	it.stock -= 1
	_recycle_into_mine(item)  # (0x10FB8 caps each at 0x1312D000; the port used to skip it instead)
	return true


## The R&D screen's scientist buttons (0x1104E..): move scientists between the
## pool and an item still in development.
func assign_scientists(item: int, delta: int) -> void:
	var it := items[item]
	if it.researching < 0:
		return
	delta = clampi(delta, -it.scientists, scientists)
	it.scientists += delta
	scientists -= delta


# --- Events from the world ----------------------------------------------------

## 0x17FB4..0x17FE2: a structure was destroyed.
func structure_destroyed(st: WorldMap.Structure) -> void:
	var cls := st.cls
	if cls == 5:  # 0x17F04: our mine leaves its chains
		var m := mine_of(st)
		if m != null:
			unlink_mine(m)
	elif cls == 4:  # 0x17F38: our factory loses its mines
		var f := factory_of(st)
		if f != null:
			for r in 4:
				var i := f.chains[r]
				f.chains[r] = -1
				while i >= 0:
					var m := mines[i]
					m.factory = -1
					i = m.next[r]
					m.next[r] = -1
	if cls == 0:
		say("BASE DESTROYED")
		Game.message(1, 0x4D5F, 0x14)  # 0x17FA2
	elif cls == 13:
		say("COMPLEX DESTROYED")
		Game.message(1, 0x4D99, 0x14)  # 0x17F8E
	if cls >= 0 and cls <= 31:
		class_count[cls] -= 1
	log_event(LOG_STRUCTURE, -1, cls)  # 0x17FD2
	_mission_target(st)


## 0x18820, from the collision pass 0x1758C for each of our six records: a
## vehicle inside a fuel dump (class 0x0A or 0x1A) fills its main tank, the
## dump is gone (WorldMap.take), and the mission check 0x18976 runs. There is
## no message and no log entry.
func take_dump(st: WorldMap.Structure, fuel: Fuel) -> void:
	if fuel != null:
		fuel.fill()
	_map.take(st)
	_mission_target(st)


## 0x18794 / 0x187A2 (class handlers 21 and 20): a vehicle low enough inside an
## enemy mine's or factory's area takes it over. The mission count is not
## touched, and a site that was never revealed stays off the tactical map.
func capture_site(st: WorldMap.Structure) -> void:
	if st.cls != 20 and st.cls != 21:
		return
	class_count[st.cls] -= 1
	st.cls -= 16
	class_count[st.cls] += 1
	_map.captures += 1
	say("MINE CAPTURED" if st.cls == 5 else "FACTORY CAPTURED")
	Game.message(1, 0x4DFC if st.cls == 5 else 0x4E0B, 0x32)  # 0x187CE
	log_event(LOG_MINE if st.cls == 5 else LOG_FACTORY)


## 0x188B4 (class handler 29): a complex is taken over with every enemy
## structure in its map cell. Launch pads and factories keep their trigger;
## a factory also sets bit 28 of the completed missions (subi #$FFF8, a quirk).
## Our manufacture rate goes up by 8 and theirs down by 8.
func capture_complex(st: WorldMap.Structure) -> void:
	# 0x188C0: the complex takes its captured shapes, the next row of the
	# table: +$1E += ((+$18 >> 2) + 2) x 2.
	st.row += ((st.health_max >> 2) + 2) * 2
	_map.reshape(st)
	for o in _map.structures:
		if o.cell != st.cell or o.cls < 16 or o.cls > 31:
			continue
		class_count[o.cls] -= 1
		class_count[o.cls - 16] += 1
		o.trigger = false
		if o.cls == 19 or o.cls == 20:
			o.trigger = true
			if o.cls == 20:
				completed_mask |= 1 << 28
		o.cls -= 16
	rate_ours += 8
	rate_enemy -= 8
	_map.captures += 1
	say("COMPLEX CAPTURED")
	Game.message(1, 0x4DC2, 0x14)  # 0x18958
	log_event(LOG_LIBERATED)  # 0x1896A
	_mission_target(st)


## 0x18842 (class handler 3, our launch pad): a transport (state 3) whose
## selected payload entry (+$84) is building materials (item 23, 0x17) with
## some left unloads one: +0x4000 to the materials for the rocket, and the pad
## is ready again at once (+$1C = 0); "UNLOADING" (0x4DD4) if it is the driven
## vehicle. Otherwise "EMPTY" (0x4DDF) for the driven one. True if unloaded.
func unload_materials(entry: Array, driven: bool) -> bool:
	if entry.size() > 2 and entry[0] == 23 and entry[2] > 0:
		entry[2] -= 1
		materials += 0x4000
		say("UNLOADING")
		if driven:
			Game.message(1, 0x4DD4, 0x14)
		return true
	if driven:
		Game.message(1, 0x4DDF, 0x14)
	return false


func say(text: String) -> void:
	if not Net.event("say", [text]):
		return  # port, two players: it was for the partner
	messages.append(text)
	if on_message.is_valid():
		on_message.call(text.to_lower())
	if messages.size() > 16:
		messages.pop_front()


# --- Saving -------------------------------------------------------------------

## The game saves by writing its memory out and fixing pointers on load
## (0x232D8, 0x23954: AG2SAVE.0-7, names in AG2.DIR). The port saves the same
## state as values: everything the strategy layer owns plus the structures'
## state. Load it into a Strategy built on a map loaded with the same
## launch_pick (stored in the save).
const SAVE_VERSION := 1


func save_state() -> Dictionary:
	var st := []
	for s in _map.structures:
		st.append([s.cls, s.dead, s.health, s.known, s.mission, s.trigger, s.timer, s.row])
	var it := []
	for i in items:
		it.append([i.stock, i.developed, i.researching, i.remaining, i.scientists])
	var fa := []
	for f in factories:
		fa.append([Array(f.chains), Array(f.needs), f.queue.duplicate(true), f.starved])
	var mi := []
	for m in mines:
		mi.append([Array(m.stock), Array(m.next), m.factory])
	return {
		"version": SAVE_VERSION, "launch_pick": _map.launch_pick, "structures": st,
		"lift_breaks": Array(lift_breaks),
		"base": base,
		"items": it, "factories": fa, "mines": mi, "targets": Array(targets),
		"available": Array(available), "available_mask": available_mask,
		"completed_mask": completed_mask, "class_count": Array(class_count),
		"scientists": scientists, "rate_ours": rate_ours, "rate_enemy": rate_enemy,
		"rocket_ours": rocket_ours, "rocket_enemy": rocket_enemy, "materials": materials,
		"outcome": outcome, "clock": [day, hour, minute], "minute_due": minute_due,
		"counters": [_blank, _rocket_wait, _rd, _mf],
		"mission_21": [missions[MISSION_LAUNCH].x, missions[MISSION_LAUNCH].z],
		"log": log_entries.duplicate(true),
		"slots": slots.map(func(v): return _slot_save(v)),
		"pods": pods.map(func(p): return [p.state, p.x, p.y, p.z, p.vy, p.heading]),
		"lifts": lift_states.map(func(l): return [l.state, l.y, l.rider]),
		"fuel_pods": fuel_pods.map(func(p): return [p.state, p.x, p.y, p.z, p.vy, p.heading, p.fuel]),
		# The 3D world: the records, the directors, the running vehicles, the wrecks.
		"world": WorldSave.save(Game.combat, self) if Game.strategy == self and Game.combat != null else null,
	}


func load_state(d: Dictionary) -> bool:
	if d.get("version", 0) != SAVE_VERSION or d.get("launch_pick", -1) != _map.launch_pick:
		return false
	var st: Array = d["structures"]
	if st.size() != _map.structures.size():
		return false
	if d.has("lift_breaks"):
		lift_breaks = PackedByteArray(d["lift_breaks"])
	base = d.get("base", 0)
	for k in st.size():
		var s := _map.structures[k]
		var v: Array = st[k]
		s.cls = v[0]
		s.dead = v[1]
		s.health = v[2]
		s.known = v[3]
		s.mission = v[4]
		s.trigger = v[5]
		s.timer = v[6]
		if v.size() > 7:
			s.row = v[7]
		if s.dead and (s.cls == 0x0A or s.cls == 0x1A):
			_map.take(s)  # a used fuel dump: no shape
		else:
			_map.reshape(s)  # the shape for the health (and row) as saved
	_map.captures += 1
	for k in items.size():
		var v: Array = d["items"][k]
		items[k].stock = v[0]
		items[k].developed = v[1]
		items[k].researching = v[2]
		items[k].remaining = v[3]
		items[k].scientists = v[4]
	for k in factories.size():
		var v: Array = d["factories"][k]
		factories[k].chains = PackedInt32Array(v[0])
		factories[k].needs = PackedInt32Array(v[1])
		factories[k].queue = []
		for q in v[2]:
			factories[k].queue.append([int(q[0]), int(q[1])])
		factories[k].starved = v[3]
	for k in mines.size():
		var v: Array = d["mines"][k]
		mines[k].stock = PackedInt64Array(v[0])
		mines[k].next = PackedInt32Array(v[1])
		mines[k].factory = v[2]
	targets = PackedInt32Array(d["targets"])
	available = PackedInt32Array(d["available"])
	available_mask = d["available_mask"]
	completed_mask = d["completed_mask"]
	class_count = PackedInt32Array(d["class_count"])
	scientists = d["scientists"]
	rate_ours = d["rate_ours"]
	rate_enemy = d["rate_enemy"]
	rocket_ours = d["rocket_ours"]
	rocket_enemy = d["rocket_enemy"]
	materials = d["materials"]
	outcome = d["outcome"]
	day = d["clock"][0]
	hour = d["clock"][1]
	minute = d["clock"][2]
	minute_due = d["minute_due"]
	var c: Array = d["counters"]
	_blank = c[0]
	_rocket_wait = c[1]
	_rd = c[2]
	_mf = c[3]
	missions[MISSION_LAUNCH].x = d["mission_21"][0]
	missions[MISSION_LAUNCH].z = d["mission_21"][1]
	var ld: Array = d.get("lifts", [])
	for k in mini(ld.size(), lift_states.size()):
		lift_states[k].state = ld[k][0]
		lift_states[k].y = ld[k][1]
		lift_states[k].rider = ld[k][2]
	var fd: Array = d.get("fuel_pods", [])
	for k in mini(fd.size(), fuel_pods.size()):
		var p := fuel_pods[k]
		p.state = fd[k][0]
		p.x = fd[k][1]
		p.y = fd[k][2]
		p.z = fd[k][3]
		p.vy = fd[k][4]
		p.heading = fd[k][5]
		p.fuel = fd[k][6]
	var pd: Array = d.get("pods", [])
	for k in mini(pd.size(), pods.size()):
		pods[k].state = pd[k][0]
		pods[k].x = pd[k][1]
		pods[k].y = pd[k][2]
		pods[k].z = pd[k][3]
		pods[k].vy = pd[k][4]
		pods[k].heading = pd[k][5]
		pods[k].count = -1
	for k in SLOTS:
		var v: Array = d.get("slots", [])[k] if k < d.get("slots", []).size() else [-1, false, [], 0, 0, 0, 0]
		slots[k].design = v[0]
		slots[k].deployed = v[1]
		slots[k].load = v[2].duplicate(true)
		slots[k].weight = v[3]
		slots[k].x = v[4]
		slots[k].z = v[5]
		slots[k].heading = v[6]
		slots[k].route = v[7].duplicate(true) if v.size() > 7 else [[0x1A, 0xB7, 0, 0]]
		slots[k].target = v[8] if v.size() > 8 else 0
		slots[k].throttle = v[9] if v.size() > 9 else 0
		slots[k].speed = v[10] if v.size() > 10 else 0
		slots[k].beacon = v[11] if v.size() > 11 else false
		slots[k].engine = v[12] if v.size() > 12 else false
		slots[k].brake = v[13] if v.size() > 13 else false
		slots[k].lift = v[14] if v.size() > 14 else 0
		slots[k].depth = v[15] if v.size() > 15 else 0
		slots[k].fuel = Fuel.load_from(v[16]) if v.size() > 16 and not v[16].is_empty() else null
		slots[k].dead_in_lift = v[17] if v.size() > 17 else false
		slots[k].sim = null
	log_entries = d.get("log", []).duplicate(true)
	_set_daylight()
	messages.clear()
	return true


## Save slots 0-7 (AG2SAVE.n) with 12-character names (the list at 0x116B98,
## file AG2.DIR), kept in user://saves.
const SAVE_DIR := "user://saves"


static func slot_names() -> PackedStringArray:
	var names := PackedStringArray()
	names.resize(8)
	var f := FileAccess.open(SAVE_DIR + "/AG2.DIR", FileAccess.READ)
	if f != null:
		var v = f.get_var()
		if v is Array:
			for k in mini(v.size(), 8):
				names[k] = str(v[k])
	return names


func save_to(slot: int, name: String) -> bool:
	if Net.partner_slot >= 0:
		Game.combat.sync_load(Net.partner_slot)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(SAVE_DIR + "/AG2SAVE.%d" % slot, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(save_state())
	f.close()
	var names := slot_names()
	names[slot] = name.substr(0, 12)
	var d := FileAccess.open(SAVE_DIR + "/AG2.DIR", FileAccess.WRITE)
	d.store_var(Array(names))
	return true


## Reads a save; null when the slot is empty or unreadable.
static func read_slot(slot: int) -> Variant:
	var f := FileAccess.open(SAVE_DIR + "/AG2SAVE.%d" % slot, FileAccess.READ)
	if f == null:
		return null
	var v = f.get_var()
	return v if v is Dictionary else null


# --- Screen helpers -----------------------------------------------------------

## R&D screen (0x110B6): percent of the stage in development done (100 when
## nothing is left to develop).
func research_percent(it: ItemType) -> int:
	if it.researching < 0:
		return 100
	var c := it.stages[it.researching].cost
	if c == 0:
		return 100
	return (c - it.remaining) * 100 / c


## Recipe resources of the item's developed stage, as a bit mask (0x2236).
func recipe_mask(item: int) -> int:
	if item < 0 or items[item].developed < 0:
		return 0
	var m := 0
	for e in items[item].stages[items[item].developed].recipe:
		m |= 1 << e[0]
	return m


# --- Hangar -------------------------------------------------------------------

func _word_list(a: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	while _exe.s16(a) >= 0:
		out.append(_exe.s16(a))
		a += 2
	return out


## The items the stores box steps through (0x12132): vehicles for an empty
## slot, else the weapons and devices that design can carry (0x1213A).
func hangar_list(slot: VehicleSlot) -> PackedInt32Array:
	if slot.design < 0:
		return _word_list(HANGAR_VEHICLES)
	return _word_list(_exe.u32(HANGAR_LISTS + slot.design * 4))


## Hardpoints of a design (the muzzle table 0x1AC56): [x, y, z, mask].
func hardpoints(design: int) -> Array:
	var out := []
	var a := _exe.u32(HARDPOINTS + design * 4)
	while _exe.s16(a) < 1000:
		out.append([_exe.s16(a), _exe.s16(a + 2), _exe.s16(a + 4), _exe.u16(a + 6)])
		a += 8
	return out


## Whether a vehicle has a gun on a turret: a hardpoint with bit 0 (the tanks).
func has_turret(design: int) -> bool:
	if not _turrets.has(design):
		_turrets[design] = design >= 0 and hardpoints(design).any(func(h): return (h[3] & 1) != 0)
	return _turrets[design]


var _turrets := {}


## 0x1B7DA: where a hardpoint's 16x16 box is drawn in the vehicle box, a plan
## seen from above with the nose to the right.
func hardpoint_rect(design: int, k: int) -> Rect2i:
	var h: Array = hardpoints(design)[k]
	var sc := _exe.s16(HARDPOINT_SCALE + design * 2)
	return Rect2i(((h[2] * sc) >> 16) + 0x100, ((h[0] * sc) >> 16) + 0x96, 16, 16)


## 0x119C0: dragging from the stores takes one pack (the developed stage's +6,
## or what is left) out of them. 0 when there is nothing to take.
func take_pack(item: int) -> int:
	var it := items[item]
	if it.developed < 0:
		return 0
	var n := mini(it.stages[it.developed].pack, it.stock)
	it.stock -= n
	return n


## 0x11BB0: a vehicle dropped into an empty slot (its stage's weight, no load).
func place_vehicle(slot: VehicleSlot, item: int) -> void:
	slot.design = item
	slot.deployed = false
	var it := items[item]
	slot.weight = it.stages[maxi(it.developed, 0)].weight
	slot.load = []
	for h in hardpoints(item):
		slot.load.append([-1, 0, 0])


## 0x11A50: a pack dropped on the vehicle box goes to the nearest empty
## hardpoint (centre within the box distance) whose mask takes the item's
## flags. Returns the hardpoint, or -1 when none takes it.
func place_weapon(slot: VehicleSlot, item: int, count: int, at: Vector2i) -> int:
	if slot.design < 0:
		return -1
	var it := items[item]
	var best := -1
	var best_d := 0x10000
	for k in slot.load.size():
		var h: Array = hardpoints(slot.design)[k]
		if (h[3] & it.flags) == 0 or slot.load[k][1] > 0:
			continue
		var r := hardpoint_rect(slot.design, k)
		var d := int(Vector2(r.position + Vector2i(8, 8) - (at + Vector2i(8, 8))).length())
		if d < best_d:
			best_d = d
			best = k
	if best < 0:
		return -1
	slot.load[best] = [item, count, it.developed]
	slot.weight += count * it.stages[it.developed].weight
	return best


## 0x118D0: a hardpoint's load dragged off goes back to the stores.
func remove_weapon(slot: VehicleSlot, k: int) -> void:
	var e: Array = slot.load[k]
	if e[1] <= 0:
		return
	items[e[0]].stock += e[1]
	slot.weight -= e[1] * items[e[0]].stages[e[2]].weight
	slot.load[k] = [-1, 0, 0]


## 0x1181E: the vehicle dragged off returns to the stores with its load.
func remove_vehicle(slot: VehicleSlot) -> void:
	if slot.design < 0 or slot.deployed:
		return
	for e in slot.load:
		if e[1] > 0:
			items[e[0]].stock += e[1]
	items[slot.design].stock += 1
	slot.design = -1
	slot.load = []
	slot.weight = 0


## Player state of a design (aircraft are 7-10).
static func state_of(design: int) -> int:
	return design if design < 5 else design + 2


## The lift a vehicle uses at a base (0x11CEE): the base's three lifts are for
## different kinds of vehicle (LIFT_KIND by state).
func lift_of(slot: VehicleSlot, base: int) -> int:
	return _exe.u8(LIFT_KIND + state_of(slot.design)) + 3 * base


## 0x11CB4..0x11D76: the lift must stand and be free, with no vehicle of ours
## on it (within 3000 units).
func can_launch(slot: VehicleSlot, base: int) -> bool:
	if slot.design < 0 or slot.deployed:
		return false
	var k := lift_of(slot, base)
	if k >= lifts.size() or lifts[k].dead or lift_states[k].state != 0:
		return false
	for o in slots:
		if o.deployed and absi(o.x - lifts[k].x) <= 3000 and absi(o.z - lifts[k].z) <= 3000:
			return false
	return true


## 0x107FE: the vehicle goes onto the lift, facing the lift's heading.
func launch(slot: VehicleSlot, base: int) -> bool:
	if not can_launch(slot, base):
		return false
	var k := lift_of(slot, base)
	slot.deployed = true
	slot.x = lifts[k].x
	slot.z = lifts[k].z
	slot.heading = _exe.s16(LIFT_HEADING + k * 2) & 0x7FF
	slot.target = 0  # 0x10854
	slot.engine = false  # 0x1C4B2
	slot.brake = false
	slot.throttle = 0
	slot.speed = 0
	slot.sim = null
	# 0x10862: the lift goes down for it (empty); the vehicle waits below.
	lift_states[k].state = 1
	lift_states[k].y = 0
	lift_states[k].rider = slots.find(slot)
	slot.lift = 2
	slot.depth = LIFT_DEPTH
	slot.fuel = new_fuel(slot)
	var b := _exe.u32(BASE_PIXELS + base * 4)  # 0x1080E: point 0 is now the base
	slot.route[0] = [b >> 16, b & 0xFFFF, 0, 0]
	say("%s ON LIFT" % items[slot.design].name)
	log_event(LOG_PILOTED, slots.find(slot))  # 0x108B6
	return true


# --- Message log --------------------------------------------------------------

## 0xD32E: records the template's arguments now and keeps the text address.
## slot: the vehicle slot (0x17 / 0xFD), cls: the structure or unit class.
func log_event(template: int, slot := -1, cls := 0) -> void:
	if not Net.log_here(template, slot):
		return  # port, two players: the host keeps the log
	var args := PackedByteArray()
	var a := template
	while _exe.u8(a) != 0:
		var c := _exe.u8(a)
		a += 1
		match c:
			0xFE:
				args.append_array(("%02d" % day).to_ascii_buffer())
			0xFF:
				args.append_array(("%02d:%02d" % [hour, minute]).to_ascii_buffer())
			0x17:
				args.append(state_of(slots[slot].design) if slot >= 0 and slots[slot].design >= 0 else 0)
			0xFD:
				args.append(0x31 + maxi(slot, 0))
			_:
				args.append(cls & 0xFF)
	log_entries.append([a + 1, args])
	if log_entries.size() > LOG_SIZE - 1:
		log_entries.pop_front()


# --- Vehicles on their own -----------------------------------------------------

## The player-record loop (0x1CF88..0x1D046), part of every world pass on the
## management screens (0x1539E) and in the 3D view (0x1542C): each of the six
## records runs its state routine, driven or not. Only the record being driven
## (0x11B84) gets the joystick (0x1CFBA); the others get zero stick and zero
## throttle change (0x1D01A), so they keep their throttle and heading. A record
## with a target (+$1F, 0x324E) steers itself instead (0x2C88 on the ground,
## 0x16CD0 / 0x16BB4 in the air) at full throttle. `skip` is the slot the 3D
## view is driving itself (-1: none). `shapes`: Game.shapes.
func slot_pass(shapes: Array[Shapes.Shape], skip := -1) -> void:
	for k in SLOTS:
		var v: VehicleSlot = slots[k]
		if k == skip or k == Net.partner_slot or v.design < 0 or not v.deployed or v.lift != 0 or v.wreck != null or v.dead_in_lift or v.lost_by != "":
			continue
		var sim = slot_sim(v, shapes)
		var had: int = sim.target
		if had != 0 and not slot_target(k):
			had = 0
		surface_pass(sim)
		if sim is GroundVehicle:
			var stick := Vector2i.ZERO
			if sim.target != 0:
				stick = sim.autopilot(func(): pass)
			sim.tick(stick.x, stick.y)
			if sim.drowned:
				v.lost_by = "water"
			elif _dump_or_hit(v, sim.x, sim.z, sim.altitude, sim.radius):
				sim.crash()
		else:
			sim.tick(0, 0, 0, 0)
			if sim.crashed == "" and _dump_or_hit(v, sim.x, sim.z, -sim.y, sim.radius):
				sim.crashed = "after collision"  # 0x17806
			if sim.crashed == "sunk" or sim.crashed == "after collision":
				v.lost_by = sim.crashed
			elif sim.crashed != "":
				# A failed landing wrecks it as it would the driven one (the
				# landing checks are in the state routines every record runs):
				# Combat.slot_wrecks starts the wreck and logs it.
				v.lost_by = Wreck.kind_for(sim.crashed, sim is Rotorcraft)
		if had > 0 and sim.target < 0:
			target_reached(k, had)
		burn(v, sim)
		sim.load_weight = load_weight(v.load)
		slot_keep(k)


## The collision pass for one vehicle (0x1758C): a fuel dump is taken and
## ends the test (0x176D4..0x176E0); otherwise true on a hit.
func _dump_or_hit(v: VehicleSlot, x: int, z: int, altitude: int, radius: int) -> bool:
	var st := _map.entered(x, z, altitude, radius)
	if st != null:
		if v.fuel == null:
			v.fuel = new_fuel(v)
		take_dump(st, v.fuel)
		return false
	return _map.collides(x, z, altitude, radius)


## 0xBF40 for a slot's vehicle; a vehicle without fuel cannot drive its
## engine (0x14E7C, 0x20C1E), so the port turns it off. Returns the warning.
func burn(v: VehicleSlot, sim, power := 0, cloak := 0) -> String:
	if v.fuel == null:
		v.fuel = new_fuel(v)
	var said := v.fuel.burn(sim.speed, power, sim.engine, cloak)
	if v.fuel.fuel <= 0 and v.fuel.tank < 0:
		sim.engine = false
		sim.throttle = 0
	sim.fuel_weight = v.fuel.total >> 8
	return said


## +$CE beyond the airframe: every load entry's count x its stage word +$04
## (0x1C440 at launch; firing takes the shots' weight off, 0x19CC2). `load`
## is a hangar load ([item, count, stage] per hardpoint).
func load_weight(load: Array) -> int:
	var w := 0
	for e in load:
		if e[0] < 0 or e[1] <= 0:
			continue
		var rec: int = Fuel.DESIGNS + e[0] * Fuel.DESIGN_SIZE
		var sub: int = rec + _exe.s16(rec + 4)
		for j in e[2]:
			sub += _exe.s16(sub + 0x0A)
		w += e[1] * _exe.u16(sub + 4)
	return w


## 0x1D24C, every world pass: a lift going down carries its rider if it is on
## it (+$8D = 1); at the bottom it picks up a vehicle waiting there (+$8D = 2)
## and comes up with it, or leaves one it brought down in the hangar
## (retrieved: back in its slot, not deployed) and comes up empty. Coming up,
## it lifts its rider; at the top the rider is free.
func lift_pass() -> void:
	for k in lift_states.size():
		var l := lift_states[k]
		if l.state > 0:
			l.y += LIFT_STEP
			var r: VehicleSlot = slots[l.rider] if l.rider >= 0 else null
			if r != null and r.lift == 1:
				_ride(r, LIFT_STEP)
			if l.y < LIFT_DEPTH:
				continue
			l.y = LIFT_DEPTH
			if r != null and r.lift == 2:
				r.lift = 1
				l.state = -1
			else:
				l.state = -1
				if r != null and r.dead_in_lift:
					_recycle_rider(l.rider)  # 0x1D2A2
				elif r != null:
					_retrieve(l.rider)
				l.rider = -1
		elif l.state < 0:
			var r: VehicleSlot = slots[l.rider] if l.rider >= 0 else null
			if r != null and r.dead_in_lift:  # 0x1D320: it turns round and takes the wreck down
				l.state = 1
				l.y += LIFT_STEP
				if r.lift == 1:
					_ride(r, LIFT_STEP)
				continue
			if r != null:
				_ride(r, -LIFT_STEP)
			l.y -= LIFT_STEP
			if l.y > 0:
				continue
			l.y = 0
			l.state = 0
			if r != null:
				r.lift = 0
				_ride(r, -r.depth)
			l.rider = -1


## 0x223EE, at map set-up: for each base a random first lift (rand x 3 >> 16)
## and step (1 or 2), so as the base is worn down its lifts go one by one in
## that order: [none, one, two, all three].
func _lift_order() -> void:
	var rng := RandomNumberGenerator.new()
	for b in 3:
		var d0 := (rng.randi() & 0xFFFF) * 3 >> 16
		var d1 := (rng.randi() & 1) + 1
		var d4 := 0
		lift_breaks[b * 4] = 0
		for n in 3:
			d4 |= 1 << d0
			lift_breaks[b * 4 + 1 + n] = d4
			d0 = (d0 + d1) % 3


## 0x1803E: a base's lifts by its health (every hit and every repair, not
## its destruction): broken (+$00 set) or whole again.
func base_lifts(st: WorldMap.Structure) -> void:
	var b := bases.find(st)
	if b < 0:
		return
	var stage := 0
	if st.health < 24:
		stage = 1
	if st.health < 16:
		stage = 2
	if st.health < 8:
		stage = 3
	var bits := lift_breaks[b * 4 + stage]
	for n in 3:
		var k := b * 3 + n
		if k < lifts.size():
			lifts[k].dead = (bits & (1 << n)) != 0


## For the tests: runs the lifts until none is moving (the launched vehicles
## are up and free).
func ride_up_all() -> void:
	for i in 100:
		if lift_states.all(func(l): return l.state == 0):
			return
		lift_pass()


## The lift slot k is on (or waiting for), or -1.
func lift_for(k: int) -> int:
	for i in lift_states.size():
		if lift_states[i].rider == k and lift_states[i].state != 0:
			return i
	return -1


func _ride(v: VehicleSlot, dy: int) -> void:
	v.depth = clampi(v.depth + dy, 0, LIFT_DEPTH)
	var sim = v.sim
	if sim is GroundVehicle:
		sim.altitude = sim._base_altitude - v.depth
	elif sim != null:
		sim.y = -sim.half_height + v.depth


## 0x1D2A2: a vehicle destroyed on its lift (state 0x3F) reaches the bottom:
## "(n) RETRIEVED AND RECYCLED" (0xCF2E), then 0x10FFA: each of its payload
## entries with a count left gives each piece back as 90 % of its resources,
## then the vehicle itself, into the recycling mine (0x10F92); the slot is
## empty. The 3D view leaves if it was the driven one (0x128DE = 2).
func _recycle_rider(k: int) -> void:
	var v: VehicleSlot = slots[k]
	log_event(LOG_RECYCLED, k)
	for e in v.load:
		if e[0] >= 0:
			for i in maxi(e[1], 0):
				_recycle_into_mine(e[0])
	_recycle_into_mine(v.design)
	v.design = -1
	v.deployed = false
	v.load = []
	v.sim = null
	v.target = 0
	v.lift = 0
	v.depth = 0
	v.dead_in_lift = false
	if Game.combat != null:
		Game.combat.players[k] = Combat.empty_body()  # its record is gone (-1)
	retrieved.append(k)


## The recycle pod's work on slot k (0x17200 -> 0x10FFA): what it carries and
## the vehicle itself go back to the stores' recycling, and the slot is free.
func recycle_slot(k: int) -> bool:
	var v: VehicleSlot = slots[k]
	if v.design < 0:
		return false
	for e in v.load:
		for n in maxi(e[1], 0) if e[0] >= 0 else 0:
			items[e[0]].stock += 1
			recycle(e[0])
	items[v.design].stock += 1
	recycle(v.design)
	v.design = -1
	v.deployed = false
	v.load = []
	v.sim = null
	v.target = 0
	return true


## 0x10F92: an item's resources (its current stage's recipe) x 720 / 100 / 8,
## added to the recycling mine 0x10FF6, each kept at or below 0x1312D000.
func _recycle_into_mine(item: int) -> void:
	if recycle_mine == null or item < 0 or item >= items.size():
		return
	var it := items[item]
	if it.developed < 0:
		return
	var st: Stage = it.stages[it.developed]
	var share := st.mult * 720 / 100
	for e in st.recipe:
		recycle_mine.stock[e[0]] = mini(recycle_mine.stock[e[0]] + ((e[1] * share) >> 3), STOCK_CAP)


## 0x1D2CA: back in the hangar with what it still carries.
func _retrieve(k: int) -> void:
	var v: VehicleSlot = slots[k]
	log_event(LOG_RETRIEVED, k)
	say("%s RETRIEVED INTO BASE" % items[v.design].name)
	v.deployed = false
	v.sim = null
	v.target = 0
	v.lift = 0
	v.depth = 0
	v.throttle = 0
	v.speed = 0
	retrieved.append(k)


## L (0x20CC2): the vehicle must be at a base, standing (+$C2 = 0) on the
## ground, and fit on a lift that is standing at the top (its footprint,
## min(3/4 of its size, 1000), inside 1500 of the lift's middle), with no
## other vehicle of ours within 3000 of the lift. Then it rides down: the
## engine stops and it is no longer driven. Returns the lift or -1.
func retrieve_on_lift(k: int, x: int, z: int, size: int) -> int:
	var v: VehicleSlot = slots[k]
	var cell := (x >> 19) * _map.height + (z >> 19)
	if not lifts.any(func(lf): return lf.cell == cell):
		return -1  # 0x20CC2: not in one of the three base cells
	var d2 := mini((size >> 1) + (size >> 2), 1000)
	for i in lifts.size():
		var lf := lifts[i]
		if lf.dead or lift_states[i].state != 0:
			continue
		if not (x + d2 < lf.x + 0x5DC and x - d2 > lf.x - 0x5DC and z + d2 < lf.z + 0x5DC and z - d2 > lf.z - 0x5DC):
			continue
		var others := -1
		for o in slots:
			if o.design >= 0 and o.deployed:
				var ox: int = o.sim.x if o.sim != null else o.x
				var oz: int = o.sim.z if o.sim != null else o.z
				if absi(ox - lf.x) <= 0xBB8 and absi(oz - lf.z) <= 0xBB8:
					others += 1
		if others != 0:
			return -1
		var l := lift_states[i]
		l.state = 1
		l.y = 0
		l.rider = k
		v.lift = 1
		v.depth = 0
		return i
	return -1


## 0x17B80, once a frame for each player vehicle: on the ground it shakes
## (+$92 = 0x1FFF, the cockpit camera's mask) unless it is on a road or runway
## (surface areas 6-9); on a river (areas 0-4) its throttle is halved. In the
## air (a Hovajet hovering included) neither. Returns the shake mask.
func surface_pass(sim) -> int:
	sim.in_water = false  # 0x17B9E: +$91 cleared for every live record
	var grounded: bool = sim.hover <= 0 if sim is GroundVehicle else sim.on_ground
	if not grounded:
		return 0
	var t := _map.surface_at(sim.x, sim.z)
	if t >= 6:
		return 0
	if t >= 0 and t <= 4:
		sim.in_water = true
		sim.throttle >>= 1  # asr: +$91 set, the throttle halved
	return 0x1FFF


## The slot's running vehicle, made from what the slot holds the first time.
func slot_sim(v: VehicleSlot, shapes: Array[Shapes.Shape]):
	if v.sim != null and v.sim.design == v.design:
		return v.sim
	var sim
	if v.design < 5:
		sim = GroundVehicle.new(_exe, _map, shapes, v.design)
		sim.throttle = v.throttle
		sim.speed = v.speed
	elif v.design == Rotorcraft.HELI or v.design == Rotorcraft.RECON:
		sim = Rotorcraft.new(_exe, _map, shapes, v.design)
	else:
		sim = Aircraft.new(_exe, _map, shapes, v.design)
	sim.x = v.x
	sim.z = v.z
	sim.heading = v.heading
	if sim is Aircraft:
		sim._set_ground_axes()
	v.sim = sim
	sim.engine = v.engine
	if sim is Aircraft:
		sim.brake = v.brake
	sim.target = v.target
	if v.target != 0:
		slot_target(slots.find(v))
	if v.depth != 0:
		_ride(v, 0)
	if v.fuel != null:
		sim.fuel_weight = v.fuel.total >> 8
	sim.load_weight = load_weight(v.load)
	return sim


## 0x324E: where slot k's target is this pass. Route points are read afresh
## each time (so moving one on the NAV panel turns the vehicle); a target of
## 6-11 follows that slot's vehicle. A point past the route's end, or a
## vehicle that is gone, loses the target: "(n) AUTO PILOT LOST" (0x3296).
func slot_target(k: int) -> bool:
	var v: VehicleSlot = slots[k]
	var sim = v.sim
	var n := absi(sim.target)
	if n == 0:
		return false
	var at := Vector2i.ZERO
	if n <= 5:
		if n > v.route.size():
			return _target_lost(k)
		at = route_world(v.route[n - 1])
	else:
		var o: VehicleSlot = slots[n - 6] if n - 6 < SLOTS else null
		if o == null or o.design < 0 or not o.deployed or not o.beacon:
			return _target_lost(k)
		at = Vector2i(o.x, o.z)
	sim.target_x = at.x
	sim.target_z = at.y
	return true


## Ctrl+A (0x20A0E): the next vehicle with its beacon on, as a target number
## (6-11), or 0 if there is none. From the slot after the current target (or
## from slot 1), the driven one skipped, wrapping after slot 6. Quirk kept: the
## number given is 6 + how many slots were stepped, not the slot found, so it
## is right only when the search starts at slot 1 (0x20A64: d1 = 11 - d0).
func next_beacon(k: int) -> int:
	var t: int = absi(slots[k].sim.target) if slots[k].sim != null else absi(slots[k].target)
	var d1 := t + 1
	if d1 > 11 or d1 < 6:
		d1 = 6
	var r := d1 - 6
	for d0 in range(5, -1, -1):
		if r != k:
			var o: VehicleSlot = slots[r]
			if o.beacon and o.design >= 0 and o.deployed:
				return 11 - d0
		r = (r + 1) % SLOTS
	return 0


func _target_lost(k: int) -> bool:
	slots[k].sim.target = 0
	slots[k].target = 0
	Game.message(0, 0x4CE5, 0x14)  # 0x3296: "AUTOPILOT LOST"
	log_event(LOG_LOST, k)
	return false


## 0x31E4: any vehicle reaching its target, on channel 0 for 40 frames: a
## beacon (n 6-11) "Vk TARGET REACHED" (0x4CC1), a waypoint "Vk WP-n REACHED"
## (0x4CD4; k and n patched in); and the log's "(k) TARGET REACHED" (0xD068).
## Port: the route's points are numbered from the first one placed; point 0,
## the base (target 1), is HOME.
func target_reached(k: int, n: int) -> void:
	if n > 5:
		Game.message(0, 0x4CC1, 0x28, {2: 0x31 + k})
	elif n == 1:  # "Vk HOME REACHED"
		Game.message(0, 0x4CD4, 0x28, {2: 0x31 + k, 4: 0x48, 5: 0x4F, 6: 0x4D, 7: 0x45})
	else:
		Game.message(0, 0x4CD4, 0x28, {2: 0x31 + k, 7: 0x30 + n - 1})
	log_event(LOG_TARGET, k)


## What the HUD calls an autopilot target (+$1F, either sign).
static func waypoint_name(n: int) -> String:
	n = absi(n)
	return "HOME" if n == 1 else ("WP%d" % (n - 1) if n < 6 else "VWP%d" % (n - 5))


## Copies the running vehicle back into the slot (position, heading, target,
## throttle): what the map and the save see.
func slot_keep(k: int) -> void:
	var v: VehicleSlot = slots[k]
	var sim = v.sim
	if sim == null:
		return
	v.x = sim.x
	v.z = sim.z
	v.target = sim.target
	v.engine = sim.engine
	if sim is Aircraft:
		v.brake = sim.brake
	if sim is GroundVehicle:
		v.heading = sim.heading & 0x7FF
		v.throttle = sim.throttle
		v.speed = sim.speed
	else:
		v.heading = roundi(atan2(-sim.fwd.x, sim.fwd.z) / Aircraft.UNIT) & 0x7FF


func _slot_save(v: VehicleSlot) -> Array:
	return [v.design, v.deployed, v.load.duplicate(true), v.weight, v.x, v.z, v.heading,
		v.route.duplicate(true), v.target, v.throttle, v.speed, v.beacon, v.engine, v.brake, v.lift, v.depth,
		v.fuel.save() if v.fuel != null else [], v.dead_in_lift]


# --- Routes -------------------------------------------------------------------

## 0x32BA: where route point n (0 = the base) is in the world: the map pixel
## scaled back up (x8 x 0x5555, the inverse of x3/8 per 64K units) less the
## correction word x 64.
static func route_world(p: Array) -> Vector2i:
	var x: int = ((p[0] - 0x10) << 3) * 0x5555 - (p[2] << 6)
	var z: int = ((0xC4 - p[1]) << 3) * 0x5555 - (p[3] << 6)
	return Vector2i(x, z)


## 0x4616: a point dropped within 8 pixels of a revealed site snaps to its
## marker, with the correction words set so the point is exactly on the site.
func snap_point(p: Array, at: Vector2i) -> void:
	for list in [factories, mines]:
		for o in list:
			var st: WorldMap.Structure = o.site
			if not st.known:
				continue
			var m := site_pixel(st)
			var dx := m.x - (at.x - 4)
			var dy := m.y - (at.y - 4)
			if dx >= 0 and dx < 8 and dy >= 0 and dy < 8:
				p[0] = m.x
				p[1] = m.y
				p[2] = ((((m.x - 0x10) << 3) * 0x5555) - st.x) >> 6
				p[3] = ((((0xC4 - m.y) << 3) * 0x5555) - st.z) >> 6
				return


## Map pixel of a site's marker (0x275E).
static func site_pixel(st: WorldMap.Structure) -> Vector2i:
	var xh := st.x >> 16
	var zh := 0x1FF - (st.z >> 16)
	return Vector2i(((xh * 3) >> 3) + 16, ((zh * 3) >> 3) + 3)
