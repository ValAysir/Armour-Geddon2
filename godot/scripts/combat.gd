class_name Combat
extends RefCounted
## Weapons, projectiles, hits, damage and the ground-defence turrets. One call
## to tick() is one game frame. See docs/FORMATS.md, "Weapons and damage" and
## "Ground defences", for the addresses and the full rules.
##
## The game keeps everything in one array of 0xE6-byte records: 0-5 player
## vehicles, 6-15 computer vehicles, 16-35 player projectiles, 36-53 computer
## projectiles. Here records 0-5 are `players` (one per vehicle slot, whether
## driven or not), the one being driven is also `player`, records 6-15 are
## `units` and records 16-53 are `shots` (index = record - 16), processed in
## the same order as the game. The combat runs on every world pass, on the
## management screens as well as in the 3D view (Game.world_pass).
##
## The computer's own units and the directors that send them are in enemy.gd.
## Not ported yet: the damaged and destroyed structure shapes (0x180B2); the
## automatic Smart-ass defence.

const SIN_TABLE := 0x2508A
const COS_TABLE := 0x2528A
const DESIGNS := 0x25C78
const DESIGN_SIZE := 0x22
const MUZZLES := 0x1AC56  # per vehicle type: pointer to hardpoint offsets (words x, y, z, ...)

# Record states used here (the state word at +$00; -1 = free).
const S_DECOY := 42
const S_ROCKET := 43
const S_MINI_ROCKET := 44
const S_BOMB := 45
const S_SLOW_BOMB := 46
const S_SHELL := 47
const S_MISSILE := 48
const S_TANK := 49  # a dropped fuel tank (0x1B3DC)
const S_SPENT := 51  # missile out of time, falling
const S_BOLT := 52  # laser and flak
const S_WRECK := 34
const S_TURRET := 39
const S_BOOM_ROCKET := 59  # explosions: shape animations
const S_BOOM_LASER := 60
const S_BOOM_BOMB := 61
const LIVE_LIMIT := 0x38  # states below this can hit (0x17818)
## Explosion: first shape type offset, last, blast radius on ground impact.
const BOOMS := {
	S_BOOM_ROCKET: [-0x210, -0x1D8, 0x1000],
	S_BOOM_LASER: [-0x250, -0x228, 0x400],
	S_BOOM_BOMB: [-0x1B8, -0x168, 0x2800],
}
const PLAYER_POOL := 20  # shots 0-19 (0x110E2E), computer shots 20-29 (0x112026)
const ENEMY_POOL := 10
const ALL_SHOTS := 38  # records 16-53
const DECOY_SCAN := 30  # the decoy looks at records 16-45 (wraps at 0x112922)
const UNITS := 10

# Weapon types (design record +$0A) and the launch routines (table 0x15640).
const W_FUEL_POD_ITEM := 18  # the fuel pod's item record
enum W { LASER, BOMB, ROCKET, MISSILE, UNUSED, SLOW_BOMB, SHELLS, FUEL_TANK, TELEPORT,
	FUEL_POD, MINI_ROCKET, SMART }

## Port choice: the original lets the player fit weapons on the equipment
## screen (0x11A44); until that exists each vehicle gets a plausible loadout of
## weapon designs (records 9-22), one pod each.
const LOADOUTS := {
	0: [9, 15, 11], 1: [9, 15, 21], 2: [9, 11], 3: [], 4: [9, 21],
	5: [10, 13, 9], 6: [9, 12, 11], 7: [9, 21, 12], 8: [9],
}

const SHIELD_MAX := 0x33FC
const SHIELD_DRAIN := 0x20
const POWER_MAX := 0x5C  # +$BA, set at 0x1C494
const HULL_LIMIT := 0xCFF
const TURRET_SHAPE := -0x318  # type offset 0xFCE8 (0x1A2F4)
const TURRET_RANGE := 0x60000
const MISSILE_TURN := [0, 0, 1, 1, 1, 2, 10, 20, 40, 79, 79]  # 0x1A830, index -1..9
const TURRET_TURN := [0, 0, 1, 2, 5, 10, 20, 40, 79, 151, 256, 512]  # 0x14C58, index -1..10
## Lead shifts by enemy weapon (0x14304); -1 = aim at the target itself.
const LEAD_SHIFT := [-1, -1, 8, 10, 12, -1, 9, -1, 12]


## A vehicle record: the player's, or a computer unit.
class Body:
	var active := false
	var player := false
	var state := 0
	var x := 0
	var y := 0
	var z := 0
	var vel := Vector3i.ZERO  # +$2C..+$30, units per frame
	var right := Vector3(1, 0, 0)
	var down := Vector3(0, 1, 0)
	var fwd := Vector3(0, 0, 1)
	var pitch := 0  # +$68
	var heading := 0  # +$6A
	var roll := 0  # +$6C
	var speed := 0  # +$28
	var size := 0  # +$44, half the hit box
	var aircraft := false
	var targeted := false  # +$0E bit 1
	var missile_warning := false  # +$0E bit 2
	var cloaked := false  # +$0E bit 6
	# Player.
	var design := 0
	var vtype := 0  # +$10, design record +$0A
	var shields := 0  # +$C4
	var power := 0  # +$C6
	var hull := 0  # +$78: damage taken, destroyed at 0xCFF
	var armour := 0  # +$AC
	var gun := 0  # +$48 gun elevation, -280..0
	var reload := 0  # +$6E
	var burst := -1  # 0x1D202, auto-fire frames left
	var slots: Array = []  # [item, type, count, stage record address, hardpoint]
	var sel := 0
	var decoys := 0  # +$83
	var lock = null  # +$94: a Body or a WorldMap.Structure
	var muzzle := Vector3i.ZERO
	var destroyed := false
	var systems_hit := 0  # hits that got through the shields (0x19AC6)
	var message := ""
	# System damage (0x19B1A), all cleared at launch (0x1C47E..0x1C4A2).
	var throttle_max := 0x400  # +$B8: the engine's limit, 0x80 less a hit
	var engine_hit := false  # +$AF
	var engine_dead := false  # +$AE: the limit is down to 0
	var power_max := 0x5C  # +$BA: Help's limit, 0x14 less a hit
	var power_hit := false  # +$B3
	var power_dead := false  # +$B2
	var fuel_hit := false  # +$B5
	var leak := 0  # +$B6: more fuel burnt every frame, 0x15E a hit
	var scanner := 0  # +$B0: hits on the scanner (it blanks at random)
	var range_step := 11  # +$AA: the cockpit radar's range, 0xB at launch (0x1C524)
	var mass_off := 0  # mass taken off +$CE by presses that let nothing go (0x1ABCE)
	var bumped := false  # 0x173CE this pass: ran into another of ours slowly (0x17550)
	var collided := ""  # 0x173CE this pass: the wreck kind it starts (Wreck.start)
	var height := 0  # +$40: an aircraft is in the air while y + this < 0
	var trapped := false  # +$00 = 0x21: thrown up by a booby trap (0x187E4)
	var bias := [0, 0]  # +$DA / +$DB: the steering's pull, x and y (signed bytes)
	var drift_to := [0, 0]  # +$DC / +$DD: where a badly hit steering wanders to
	var drift := [0, 0]  # +$DE / +$DF: the pull as it is
	# Computer unit.
	var hp := 0  # +$78
	var home: WorldMap.Structure = null  # +$AC (a structure, or a rendezvous point)
	var target = null  # +$7E: Body or WorldMap.Structure
	var weapon := 0  # +$84
	var period := 0  # +$70
	var ammo := -1  # +$88
	var shot_shape := 0  # +$74
	var weapon2 := -1  # +$86
	var ammo2 := 0  # +$8A
	var period2 := 0  # +$8C
	var shape2 := 0  # +$8E
	var shape_off := 0  # +$12
	var life := 0  # +$92
	var boost := 0  # +$94 (cruise missile)
	var top := 0  # +$20 (cruise missile)
	var dmg := 0  # +$82 (cruise missile)
	var speed_max := 0  # +$9C
	var speed_min := 0  # +$9E
	var sx := 0  # +$20: x speed of patrols
	var want := 0  # +$9A
	var c90 := 0  # +$90
	var c94 := 0  # +$94 (climb frames)
	var c0 := 0  # +$C0 (overshoot frames)
	var behind := false  # +$0E bit 7 clear
	var aim_h := 0xFFFF  # 0x1A500 / 0x1A502 / 0x1A504 (globals in the game)
	var aim_p := 0xFFFF
	var dist := 0
	var plan: Array = []  # +$A4 behaviour script
	var plan_i := 0
	var wps: Array = []  # +$A8
	var wp_i := 0
	var bob_i := 0  # +$A0


class Shot:
	var state := -1
	var x := 0
	var y := 0
	var z := 0
	var vel := Vector3i.ZERO  # +$2C..+$30
	var right := Vector3(1, 0, 0)
	var down := Vector3(0, 1, 0)
	var fwd := Vector3(0, 0, 1)
	var pitch := 0
	var heading := 0
	var speed := 0  # +$28
	var top := 0  # +$20
	var life := 0  # +$92
	var boost := 0  # +$94 (signed byte)
	var dmg := 0  # +$82
	var shape_off := 0  # +$12
	var owner = null  # +$96: Body, Structure or null
	var target = null  # +$7E: Body or Shot
	var scan := 0  # decoy: next record to look at


var players: Array[Body] = []  # records 0-5, by vehicle slot
var idle := Body.new()  # `player` when nobody is driving
var judder := 0  # 0x219B0: vertical blanks of the screen's sideways shake left
const JUDDER_FRAMES := 0x11
const JUDDER := 0x219D0  # BPLCON1 bytes by blanks left (0x21A26)
const LOG_DAMAGED := 0xCD6F  # "(n) HIT AND DAMAGED"
var player := idle  # the record being driven (0x11B84), or a test vehicle's
var units: Array[Body] = []
var _recs: Array[Body] = []  # records 0-5 for this pass (see records())
var _trigger_next := 0  # 0x1854E: the next player record the triggers look at
## The smoke (0x10F750: 80 records of 0x14 bytes): a position, a size and
## a pointer into a list of colour words. 0x1F1AC fills the next record in
## turn (the oldest is reused) for any wreck that smokes, driven or not;
## 0x1D212, after the computer records in every world pass, moves them all.
const PUFFS := 80
class Puff:
	var at := Vector3i.ZERO
	var size := 0
	var table := 0  # +$10: the next colour word's address (0: no puff)
	var word := 0  # +$00: the colour word it is drawn with
var puffs: Array[Puff] = []
var _puff_next := 0  # 0x1F1A8
var new_smoke: Array = []  # port: [place, size] of the wrecks' and damaged units' new puffs, for Effects
var _repair_odd := false  # 0x179FE bit 0
var _repair_next := 0  # 0x179F8 / 0x179FC: the next entry of the cell list
var shots: Array[Shot] = []
var difficulty := PackedInt32Array([20, 20, 40, 30])  # 0xE74C..0xE752 (second preset)
var rate_turret := 1  # 0x13EA8
var rate_other := 7  # 0x13EA6
var trigger_step := 3  # 0x186AC
var armour_factor := 11500  # 0x726C
var director_step := 19  # 0x186AE
var enemy: Enemy
var strategy: Strategy = null  # sites, missions and the economy, when a game is on
var events: Array[String] = []  # messages for the display, newest last
## The port's own pick of the missile target (headless tests); the 3D view
## clears it and sets player.lock from the cockpit's T / Shift+T instead.
var auto_lock := true
## 0x1CE90, the sight's lock: missiles fire only with it (0xFE5A). The 3D view
## sets it from the cockpit's sight each frame; headless tests leave it set.
var lock_flag := true
var on_say := Callable()  # the 3D view shows the messages in the game's second channel
var on_speech := Callable()  # speech codes for the sound (Sound.say)
var on_jettison := Callable()  # (load index): a fuel tank let go, for the vehicle's Fuel
var mini_reload := 0  # +$72: frames to the next mini missile
var last_lose := ""  # why the last turret gave up (for tests)
var _exe: AmigaExe
var _map: WorldMap
var _shapes: Array[Shapes.Shape]
var _rng := RandomNumberGenerator.new()
var _hit_toggle := false  # 0x18518
var _decoy_flip := false


func _init(exe: AmigaExe, map: WorldMap, shapes: Array[Shapes.Shape]) -> void:
	_exe = exe
	_map = map
	_shapes = shapes
	_rng.seed = 0x4147  # the game reads a table at 0x20F29C; any fixed sequence will do
	for i in PUFFS:
		puffs.append(Puff.new())
	for i in 6:
		players.append(empty_body())
	for i in UNITS:
		units.append(Body.new())
	enemy = Enemy.new(self, exe, map, shapes)
	for i in ALL_SHOTS:
		shots.append(Shot.new())
	set_difficulty(difficulty)


## The four settings words (0xE74C..0xE752) and what 0xE540 derives from them.
func set_difficulty(d: PackedInt32Array) -> void:
	difficulty = d
	armour_factor = d[3] * 350 + 1000
	rate_turret = d[1] >> 4
	rate_other = ((100 - d[1]) >> 4) + 2
	trigger_step = ((d[0] * 3200) >> 16) + 3
	director_step = ((d[0] * 15000) >> 16) + 15


# --- Setup --------------------------------------------------------------------

## Put the player in a new vehicle (vehicle set-up 0x1C3A4..0x1C4C2). `load`
## is the hangar's per-hardpoint [item, count, stage]; without one (the test
## keys of the world viewer) a sample load is fitted.
## This is the port's test vehicle path: it also clears the shots and the
## computer's units. A vehicle slot's record is set up by drive_record or the
## world pass instead, and the world goes on.
func new_player(design: int, load = null) -> void:
	player = new_body(design, load)
	for s in shots:
		s.state = -1
	for u in units:
		u.active = false
	for st in _map.structures:
		st.unit = null


## A player record for a vehicle of `design` with `load` (0x1C3A4..0x1C4C2).
func new_body(design: int, load = null) -> Body:
	var b := Body.new()
	b.active = true
	b.player = true
	b.design = design
	var rec := DESIGNS + design * DESIGN_SIZE
	b.vtype = _exe.s16(rec + 0x0A)
	var sub := rec + _exe.s16(rec + 4)
	b.decoys = _exe.u8(sub + 0x11)
	b.armour = (armour_factor * _exe.u16(sub + 0x12)) >> 16
	b.aircraft = design >= 5
	b.state = design if design < 5 else design + 2  # aircraft are states 7-10
	var shape := _map.shape_for_type(_exe.s16(rec + 8))
	if shape >= 0:
		b.size = _exe.s32(_shapes[shape].addr + 0x1A)
	var m := _exe.s32(MUZZLES + b.vtype * 4)
	b.muzzle = Vector3i(_exe.s16(m), _exe.s16(m + 2), _exe.s16(m + 4))
	if load != null:
		for k in load.size():
			var e: Array = load[k]
			if e[1] <= 0:
				continue
			var wrec: int = DESIGNS + e[0] * DESIGN_SIZE
			var wsub: int = wrec + _exe.s16(wrec + 4)
			for j in e[2]:  # the developed stage
				wsub += _exe.s16(wsub + 0x0A)
			b.slots.append([e[0], _exe.s16(wrec + 0x0A), e[1], wsub, k, false, false])
	else:
		for d in LOADOUTS.get(design, []):
			var wrec: int = DESIGNS + d * DESIGN_SIZE
			var wsub: int = wrec + _exe.s16(wrec + 4)
			b.slots.append([d, _exe.s16(wrec + 0x0A), _exe.s16(wsub + 6), wsub, -1, false, false])
	return b


## Take over slot k's record (0x11B84 = k): it keeps its damage, shields and
## rounds; a slot without a live record of that design gets a new one.
func drive_record(k: int, design: int, load) -> void:
	var b := players[k]
	if b.design != design:
		b = new_body(design, load)
		players[k] = b
	b.active = true
	player = b


## The record of an empty slot (+$66 negative): design -1.
static func empty_body() -> Body:
	var b := Body.new()
	b.design = -1
	return b


## The vehicles nobody is driving that have been destroyed: the same state
## routines as the driven one (0x19D2E -> 0x1556C, then 0x1F..0x3E, Wreck),
## each explosion a computer shot record (0x151F4); "(n) DESTROYED" (0xCF52)
## is logged as it starts, and when it is gone the slot is empty. Its smoke
## goes in the same 80 puff records as the driven vehicle's (add_puff).
func slot_wrecks(driven: int) -> void:
	if strategy == null:
		return
	for k in 6:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		if k == driven or v.design < 0 or not v.deployed:
			continue
		if k == Net.partner_slot and v.wreck == null and players[k].bumped and not players[k].destroyed \
				and players[k].collided == "" and not players[k].trapped and v.lost_by == "":
			continue  # port, two players: its driver's machine stops it
		if v.wreck == null:
			if v.sim == null or v.dead_in_lift:
				continue
			if v.lost_by != "":  # stopped in water (0x14EAA) or an aircraft in water (0x15FD2)
				v.wreck = _slot_wreck(v)
				strategy.log_event(Wreck.MESSAGES[v.lost_by], k)
				v.wreck.start(v.lost_by, Strategy.state_of(v.design))
				players[k].destroyed = true
			elif players[k].trapped:
				v.wreck = _slot_wreck(v)
				v.wreck.throw()
				players[k].destroyed = true
			elif players[k].collided != "":  # 0x173CE
				var kind := players[k].collided
				v.wreck = _slot_wreck(v)
				strategy.log_event(Wreck.MESSAGES[kind], k)
				v.wreck.start(kind, Strategy.state_of(v.design))
				players[k].destroyed = true
			elif players[k].bumped and v.sim is GroundVehicle:
				v.sim.crash()  # 0x17550
				continue
			elif not players[k].destroyed:
				continue
			elif v.lift != 0:  # 0x19D48: destroyed on its lift
				v.dead_in_lift = true
				strategy.log_event(Wreck.MESSAGES["lift"], k)
				continue
			else:
				v.wreck = _slot_wreck(v)
				strategy.log_event(Wreck.MESSAGES["destroyed"], k)
				strategy.say("%s (%d) DESTROYED" % [strategy.items[v.design].name, k + 1])
		var w := v.wreck
		w.tick()
		if w.moving() and _map.collides(w.x, w.z, -w.y, w.radius):
			w.burst()  # 0x177CC: a wreck that hits scenery explodes
		if w.puff.size() > 0:  # 0x1F1AC: its smoke, in the same 80 records
			add_puff(w.x, w.y, w.z, w.puff[0], w.puff[1])
		for i in w.explosions:
			var s := _free(PLAYER_POOL, ENEMY_POOL, false)
			if s != null:
				s.x = w.x
				s.y = w.y
				s.z = w.z
				s.right = Vector3.RIGHT
				s.down = Vector3.DOWN
				s.fwd = Vector3.BACK
				_hit_toggle = not _hit_toggle
				_explode(s, S_BOOM_ROCKET if _hit_toggle else S_BOOM_LASER)
		var b := players[k]
		b.x = w.x
		b.y = w.y
		b.z = w.z
		v.x = w.x
		v.z = w.z
		if w.state == Wreck.GONE:
			v.design = -1
			v.deployed = false
			v.load = []
			v.sim = null
			v.target = 0
			v.fuel = null
			v.wreck = null
			v.lost_by = ""
			players[k] = empty_body()


func _slot_wreck(v: Strategy.VehicleSlot) -> Wreck:
	var w := Wreck.new(self)
	var sim = v.sim
	var b := players[strategy.slots.find(v)]
	if sim is GroundVehicle:
		w.x = sim.x
		w.y = -sim.altitude
		w.z = sim.z
		w.vel = Vector3i(sim.vel_x, 0, sim.vel_z)
		w.size = sim.altitude
		w.speed = sim.step
	else:
		w.x = sim.x
		w.y = sim.y
		w.z = sim.z
		w.vel = sim.velocity()
		w.size = sim.half_height
		w.speed = sim.forward_speed
	w.heading = b.heading
	w.pitch = b.pitch
	w.roll = b.roll
	w.radius = sim.radius
	w.destroy(Strategy.state_of(v.design))
	sim.target = 0
	return w


## Nobody is driven (the management screens, the free camera).
func release() -> void:
	player = idle


## Records 0-5 as this pass sees them: the slots' records, with a test
## vehicle (not a slot) standing in for record 0.
func records() -> Array[Body]:
	var r: Array[Body] = players.duplicate()
	if player.active and not players.has(player):
		r[0] = player
	return r


## The slots' records follow their vehicles (the slot's running sim); a slot
## that is empty, on a lift or wrecked has no live record. `driven` is synced
## by the 3D view itself.
func sync_slots(driven: int) -> void:
	if strategy == null:
		return
	for k in 6:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		var b := players[k]
		if v.design < 0 or not v.deployed:
			if b.design >= 0:
				players[k] = empty_body()
			continue
		if b.design != v.design:
			b = new_body(v.design, v.load)  # a new launch (or a game loaded from a save)
			players[k] = b
		if k == driven or b.destroyed:
			continue
		b.active = v.sim != null and v.lift == 0  # in the shaft nothing can reach it
		if not b.active:
			continue
		v.sim.throttle_max = b.throttle_max
		if v.fuel != null:
			v.fuel.leak = b.leak
		if v.sim is GroundVehicle:
			sync_ground(v.sim, b)
		else:
			sync_air(v.sim, b)


func weapon_name(i: int) -> String:
	if i < 0 or i >= player.slots.size():
		return "none"
	var rec: int = DESIGNS + player.slots[i][0] * DESIGN_SIZE
	var a: int = rec + _exe.s16(rec)
	var n := _exe.u8(a)
	var s := ""
	for k in n:
		s += char(_exe.u8(a + 1 + k))
	return s.strip_edges()


func next_weapon() -> void:
	if player.slots.size() > 0:
		player.sel = (player.sel + 1) % player.slots.size()


## Copy the player's vehicle into its record before the frame's combat.
func sync_ground(v: GroundVehicle, b: Body = null) -> void:
	var t := b if b != null else player
	t.x = v.x
	t.z = v.z
	t.y = -v.altitude
	t.vel = Vector3i(v.vel_x, 0, v.vel_z)
	t.heading = v.heading
	t.pitch = 0
	t.roll = 0
	t.speed = v.step
	var a := _axes(0, v.heading, 0)
	t.right = a[0]
	t.down = a[1]
	t.fwd = a[2]


func sync_air(p: Aircraft, b: Body = null) -> void:
	var t := b if b != null else player
	t.x = p.x
	t.y = p.y
	t.z = p.z
	t.vel = p.velocity()
	t.right = p.right
	t.down = p.down
	t.fwd = p.fwd
	t.heading = roundi(atan2(-p.fwd.x, p.fwd.z) / Aircraft.UNIT) & 0x7FF
	t.pitch = p._pitch_angle()
	t.roll = p._roll_angle()
	t.speed = p.forward_speed
	t.height = p.half_height


# --- The frame ----------------------------------------------------------------

## fire_held: the fire button; decoy: the decoy key was pressed this frame;
## press: the button went down since the last frame (it may have been let go
## and pressed between two, which fire_held alone does not show).
func tick(fire_held: bool, decoy: bool, press := false) -> void:
	if press:
		_spent.erase(player)
	_recs = records()
	for b in _recs:
		b.targeted = false
		b.missile_warning = false
	_shields()
	var fire := _fire_input(fire_held) if player.active else false
	enemy.directors()  # 0x1CF84 -> 0x18D5C
	# Records 6-53 in order (0x1D04A).
	for u in units:
		if u.active:
			_unit(u)
	for i in shots.size():
		if shots[i].state >= 0:
			_shot(shots[i], i)
	# Fire buttons (0x1D07A..0x1D124).
	player.burst -= 1
	if player.active and not player.destroyed and (player.burst >= 0 or fire):
		_player_fire()
	else:
		player.burst = -1
	if decoy and player.active and not player.destroyed:
		_launch_decoy()
	Net.guest_fire()  # port, two players: the partner's buttons (0x1D0D4)
	# The rest of the update pass (0x1542C).
	_triggers()
	_bumps()
	_direct_hits()
	_shots_vs_scenery()
	if auto_lock and player.active:
		_auto_lock()
	_missile_outcomes()


## Port, two players: the partner's fire and flare on the host, as our own
## (0x1D0D4..0x1D120 does the same with the second player's words).
func fire_for(k: int, fire_held: bool, decoy: bool, locked: bool, press := false) -> void:
	if press:
		_spent.erase(players[k])
	var was := player
	var was_lock := lock_flag
	var was_fired = fired_at
	player = players[k]
	lock_flag = locked
	fired_at = null
	if player.active and not player.destroyed:
		var fire := _fire_input(fire_held)
		player.burst -= 1
		if player.burst >= 0 or fire:
			_player_fire()
		else:
			player.burst = -1
		if decoy:
			_launch_decoy()
	else:
		player.burst = -1
	if fired_at != null:
		Net.to_guest("fired")
	player = was
	lock_flag = was_lock
	fired_at = was_fired


## The same for its mini missiles, which leave by themselves.
func mini_for(k: int, hardpoint: int, target: Body) -> void:
	var b := players[k]
	if hardpoint >= b.slots.size() or not b.active or b.destroyed or not target.active:
		return
	var was := player
	var was_wait := mini_reload
	player = b
	mini_reload = Net._guest_mini
	launch_mini(b.slots[hardpoint], target)
	Net._guest_mini = mini_reload
	player = was
	mini_reload = was_wait


## Slot k's payload rounds from its record's weapons.
func sync_load(k: int) -> void:
	var v: Strategy.VehicleSlot = strategy.slots[k]
	if players[k].design != v.design:
		return
	for e in v.load:
		e[1] = 0
	for w in players[k].slots:
		if w[4] >= 0 and w[4] < v.load.size():
			v.load[w[4]][1] = w[2]


## The shots of the vehicle that fires: 0-19, or with two players ten each
## (0x1AA42, 0x1AB76: the host's 0-9, the guest's 10-19).
func _our_shot(zero_free: bool) -> Shot:
	if not Net.hosting():
		return _free(0, PLAYER_POOL, zero_free)
	var k := players.find(player)
	return _free(10 if k >= 0 and k == Net.partner_slot else 0, 10, zero_free)


## Port: a message when one of our missiles is spent. One that hit its target
## without destroying it says so (a kill has its own message); one that went
## out of time, hit the ground or something else says it missed, unless its
## target died meanwhile to something else.
func _missile_outcomes() -> void:
	for s in _missiles.keys():
		if s.state == S_MISSILE:
			continue
		var m: Array = _missiles[s]
		_missiles.erase(s)
		var tell := _port_message if m.size() < 3 or not m[2] else func(text): Net.to_guest("note", [text])
		var t = m[0]
		var standing: bool = t != null and _alive(t) and not (t is Body and t.state == S_WRECK)
		if m[1]:
			if standing:
				tell.call("TARGET HIT")
		elif t == null or standing:
			tell.call("MISSILE MISSED")


var on_note := Callable()  # port: (text) for the cockpit's HUD message


func _port_message(text: String) -> void:
	if KILL_MESSAGES and on_note.is_valid():
		on_note.call(text)


## Port, two players: the record the partner drives, on the host (or null).
func _partner() -> Body:
	return players[Net.partner_slot] if Net.hosting() and Net.partner_slot >= 0 else null


## Lets the strategy layer's messages reach the display.
func use_strategy(s: Strategy) -> void:
	strategy = s
	s.on_message = _say


## Shields (0xC02A, part of every movement routine, so every player record):
## power in, a fixed drain out.
func _shields() -> void:
	for b in _recs:
		if b.active and not b.destroyed:
			b.shields = maxi(mini(b.shields + b.power, SHIELD_MAX) - SHIELD_DRAIN, 0)


## 0xFE1C: the reload counts down; once it is out the button sets the fire flag.
## Missiles also need a lock (0xFE52..0xFE6A). Port: only the laser, which has
## no rounds, goes on firing while the button is held; anything else fires once
## a press (the game: as fast as it reloads), when it can if not at once.
func _fire_input(held: bool) -> bool:
	if not held:
		_spent.erase(player)
	player.reload -= 1
	if player.reload >= 0:
		return false
	player.reload = 0
	if not held:
		return false
	if _sel_type() == W.MISSILE and (player.lock == null or not lock_flag):
		return false
	if _spent.has(player) and _sel_type() != W.LASER:
		return false
	_spent[player] = true
	return true


var _spent := {}  # port: whose fire button, still held, has fired already (not in the record: nothing to save or send)


func _sel_type() -> int:
	return player.slots[player.sel][1] if player.sel >= 0 and player.sel < player.slots.size() else -1


# --- Player weapons (0x1AAD4, launch table 0x15640) ---------------------------

func _player_fire() -> void:
	if player.sel < 0 or player.sel >= player.slots.size():
		return
	var slot: Array = player.slots[player.sel]
	if slot[2] <= 0:
		if Net.event("speech", [-8]) and on_speech.is_valid():
			on_speech.call(-8)  # 0x1AAEA: nothing left to fire
		return
	# Teleport pods and fuel pods are not in the split (0x1AB7E, 0x1AB86).
	var s := _free(0, PLAYER_POOL, true) if slot[1] == W.TELEPORT or slot[1] == W.FUEL_POD else _our_shot(true)
	if s == null:
		return
	var sub: int = slot[3]
	var speed_w := _exe.s16(sub + 0x0C)  # slot +$0E
	var life_w := _exe.s16(sub + 0x0E)  # slot +$10
	var dmg_w := _exe.s16(sub + 0x10)  # slot +$12
	var reload_w := _exe.s16(sub + 0x12)  # slot +$14
	s.shape_off = armed_shape(slot[0])  # owner +$74
	s.owner = player
	s.target = null
	var had: int = slot[2]
	_launch(s, slot, speed_w, life_w, dmg_w, reload_w)
	# 0x1ABCE: before any launch routine runs, the armed entry's round mass
	# (+$D8, its stage word +$04, set when it is armed at 0x17120) comes off
	# the mass +$CE; the laser puts it back (0x1B004). A press that lets
	# nothing go (a bomb too low, a fuel pod too low, equipment with no launch
	# routine, firing every frame as there is no reload) still takes it.
	if slot[1] != W.LASER and slot[2] == had:
		player.mass_off += _exe.u16(sub + 4)


## Port (the targeting display): the target the last missile left for, for
## the world viewer to keep picked; it clears it once read.
var fired_at = null
## Port addition: cockpit messages for our kills and our missiles' outcomes
## (the game has none). `_hit_by` is the shot whose damage is being dealt.
const KILL_MESSAGES := true
var _hit_by: Shot = null
var _missiles := {}  # our missile in flight -> [its target, hit it]


## Port (the targeting display): how far the armed weapon reaches, in game
## units, from its stage record's speed (+$0C) and lifetime (+$0E) words as the
## fire routine reads them: a bolt its speed and ours for its life, a rocket or
## missile its top speed for its life, a shell its speed for 40 frames (it
## falls); 0 for bombs and kit, and with nothing armed.
func weapon_reach() -> int:
	if player.sel < 0 or player.sel >= player.slots.size():
		return 0
	var slot: Array = player.slots[player.sel]
	var sub: int = slot[3]
	var speed_w := _exe.s16(sub + 0x0C)
	var life_w := _exe.s16(sub + 0x0E)
	match slot[1]:
		W.LASER:
			return (speed_w + maxi(player.speed, 0)) * life_w
		W.ROCKET, W.MINI_ROCKET:
			# 0x13CF2: life frames; 20 of +100, then +100 or, at the top, -100.
			var d := maxi(player.speed, 0)
			var total := 0
			for f in life_w:
				if f >= 20 and d >= speed_w:
					d -= 200
				d += 100
				total += d
			return total
		W.MISSILE:
			# 0x1A7DA: 12 frames of +100 from our speed, then life frames of
			# 50 toward the cruise speed (top + 0x6A4; a moving target's speed
			# is left out: this is the least it reaches).
			var d := maxi(player.speed, 0)
			var total := 0
			for f in 12 + life_w:
				if f < 12:
					d += 100
				else:
					d += -50 if d > speed_w + 0x6A4 else 50
				total += d
			return total
		W.SHELLS:
			return speed_w * 40
	return 0


## Port (the lead mark): the armed unguided weapon's shots, frame by frame:
## [how far along the muzzle's line after n frames, ...] (0 at n = 0), for as
## long as they live; empty for the rest (missiles steer, bombs have their own
## mark). The same steps as _launch, _bolt, _rocket, _mini_rocket and S_SHELL.
const SHELL_SPEED := 1500
const SHELL_FRAMES := 280  # about what the highest gun gives

func shot_travel() -> PackedInt32Array:
	var out := PackedInt32Array()
	if player.sel < 0 or player.sel >= player.slots.size() or player.slots[player.sel][2] <= 0:
		return out
	var slot: Array = player.slots[player.sel]
	var speed_w := _exe.s16(slot[3] + 0x0C)
	var life_w := _exe.s16(slot[3] + 0x0E)
	match slot[1]:
		W.LASER:
			for n in life_w + 1:
				out.append((speed_w + player.speed) * n)
		W.ROCKET, W.MINI_ROCKET:
			var mini: bool = slot[1] == W.MINI_ROCKET
			var d := player.speed
			var total := 0
			out.append(0)
			for f in life_w:
				if f < 20:
					d += 150 if mini else 100
				elif mini:
					d = maxi(d - 75, speed_w) if d > speed_w else mini(d + 75, speed_w)
				else:
					d += -100 if d >= speed_w else 100
				total += d
				out.append(total)
		W.SHELLS:
			for n in SHELL_FRAMES + 1:  # it starts at the barrel's end
				out.append(speed_w + SHELL_SPEED * n)
	return out


## How far one of our shots has fallen after n frames: a shell 8 faster each.
func shot_drop(n: float) -> float:
	return 4.0 * n * (n + 1.0) if player.slots[player.sel][1] == W.SHELLS else 0.0


## Port (the lead mark): where to aim the armed weapon to hit `t` if it keeps
## its speed and direction (+$2C..+$30): [the place it will be at, the
## direction from the muzzle to fire in, the frames until then] in the game's
## axes (y down), or [] when no shot reaches it. The first frame on which a
## shot can have come as far as the target is; between frames by proportion.
func lead(t: Body) -> Array:
	var way := shot_travel()
	if way.size() < 2:
		return []
	var m := player.muzzle
	var from := Vector3(player.x, player.y, player.z) + player.right * m.x + player.down * m.y + player.fwd * m.z
	var off := Vector3(t.x, t.y, t.z) - from
	var vel := Vector3(t.vel)
	var short := 0.0  # how far the shot was from reaching it, the frame before
	for n in way.size():
		var gap := (off + vel * n + Vector3(0, -shot_drop(n), 0)).length() - way[n]
		if gap <= 0.0:
			var k := float(n) if n == 0 else n - 1 + short / (short - gap)
			var aim := off + vel * k + Vector3(0, -shot_drop(k), 0)
			return [from + off + vel * k, aim.normalized(), k]
		short = gap
	return []


## 0x17126: arming an entry sets the vehicle's +$74, the shape its shots
## take, from the design's +$08 type offset, except that the laser's
## (0xFD90, the gun in the stores) becomes 0xFF98, the beam.
func armed_shape(design: int) -> int:
	var t := _exe.s16(DESIGNS + design * DESIGN_SIZE + 8)
	return -0x68 if t == -0x270 else t


func _launch(s: Shot, slot: Array, speed_w: int, life_w: int, dmg_w: int, reload_w: int) -> void:
	match slot[1]:
		W.LASER:  # 0x1AFF6; the count is not used up
			s.life = life_w
			s.dmg = dmg_w
			player.reload = reload_w
			_muzzle(s)
			var d := speed_w + player.speed
			s.state = S_BOLT
			if not player.aircraft:
				# Port choice: ground vehicles use the turret path (slot +$0A bit 0),
				# aimed by the gun elevation +$48.
				_set_axes(s, player.gun, player.heading)
			else:
				_copy_axes(s)
			s.vel = _along(s.fwd, d)
		W.BOMB, W.SLOW_BOMB:  # 0x1B092 / 0x1B106
			var lowest := -1000 if slot[1] == W.BOMB else -500
			if player.y > lowest or ((player.roll + 0x100) & 0x7FF) > 0x200 or player.vel.y > 500:
				_say("too low or not level to drop")
				s.state = -1
				return
			slot[2] -= 1
			s.dmg = dmg_w
			player.reload = reload_w
			_muzzle(s)
			s.state = S_BOMB if slot[1] == W.BOMB else S_SLOW_BOMB
			if slot[1] == W.BOMB:
				_copy_axes(s)
			else:
				_set_axes(s, 0, player.heading)
			s.heading = player.heading
			s.vel = player.vel
		W.ROCKET, W.MINI_ROCKET:  # 0x1B5D2 / 0x1B5A8
			if slot[1] == W.MINI_ROCKET and player.burst < 0:
				player.burst = 5
			slot[2] -= 1
			s.state = S_ROCKET if slot[1] == W.ROCKET else S_MINI_ROCKET
			s.speed = player.speed
			s.top = speed_w
			s.life = life_w
			s.dmg = dmg_w
			player.reload = reload_w
			s.boost = 20
			_muzzle(s)
			_copy_axes(s)
		W.MISSILE:  # 0x1AEA4
			s.target = player.lock
			fired_at = player.lock  # port: the targeting display keeps it picked
			_missiles[s] = [s.target, false, player == _partner()]  # port: its outcome is reported
			slot[2] -= 1
			s.top = speed_w
			s.life = life_w
			s.dmg = dmg_w
			player.reload = reload_w
			s.boost = 12
			s.state = S_MISSILE
			_muzzle(s)
			s.speed = player.speed
			_copy_axes(s)
		W.SHELLS:  # 0x1AF06
			slot[2] -= 1
			s.dmg = dmg_w
			player.reload = reload_w
			_muzzle(s)
			s.state = S_SHELL
			s.life = 1000
			_set_axes(s, player.gun, player.heading)
			var barrel := _along(s.fwd, speed_w)
			s.x += barrel.x
			s.y += barrel.y
			s.z += barrel.z
			var jx := (_rand() & 15) - 8
			var jy := (_rand() & 15) - 8
			s.vel = _to_world(s, Vector3i(jx, jy, SHELL_SPEED))
		W.FUEL_TANK:
			# 0x1B384: no height or attitude check. The entry's count is cleared,
			# its fuel taken off the total and the next tank chosen (0x11DFA);
			# the tank falls from the muzzle with our velocity and attitude,
			# damage 2 to whatever it falls into, tumbling (state 49).
			slot[2] = 0
			player.reload = reload_w
			if Net.event("jettison", [slot[4]]) and on_jettison.is_valid():
				on_jettison.call(slot[4])
			s.dmg = 2
			_muzzle(s)
			_copy_axes(s)
			s.vel = player.vel
			s.state = S_TANK
		W.TELEPORT:
			# 0x1B254: the game lets it fall as a bomb and turns it into a pod
			# 2000 above the ground; the port makes the falling pod at once.
			s.state = -1
			if strategy != null and strategy.drop_pod(player.x, player.y, player.z) != null:
				slot[2] -= 1
				player.reload = reload_w
		W.FUEL_POD:
			# 0x1B510: let go as a bomb, it becomes a fuel pod (with the
			# stage's long +$0C of fuel) if it is higher than 0x280; lower, it
			# is lost (0x17582) and the count kept (the count drops in 0x1B524).
			s.state = -1
			if strategy != null and player.y <= -Strategy.FUEL_REST \
					and strategy.drop_fuel_pod(player.x, player.y, player.z, _exe.s32(slot[3] + Fuel.POD_FUEL_OFFSET)) != null:
				slot[2] -= 1
				player.reload = reload_w
		_:
			s.state = -1  # equipment, and the Smart-ass (no launch routine)


## 0x60FE..0x6178: a mini missile leaves by itself for `target` every 50
## frames while the entry is armed (+$1E): 40 units nose up on our heading,
## at our speed, 250 frames to live, damage 6. Its +$20 is cleared; the port
## gives it the entry's own top speed. Returns true when one left.
func launch_mini(slot: Array, target) -> bool:
	mini_reload -= 1
	if mini_reload >= 0 or slot[2] <= 0:
		return false
	mini_reload = 0
	var s := _our_shot(true)
	if s == null:
		return false
	mini_reload = 50
	s.owner = player
	s.target = target
	s.shape_off = -0x88
	s.life = 0xFA
	s.dmg = 6
	s.boost = 12
	s.top = _exe.s16(slot[3] + 0x0C)
	s.speed = player.speed
	s.state = S_MISSILE
	_muzzle(s)
	_set_axes(s, -0x28, player.heading)
	slot[2] -= 1
	return true


## 0x1AA3A: decoys come from +$83 and go up from ground vehicles.
func _launch_decoy() -> void:
	if player.decoys <= 0:
		return
	var s := _our_shot(false)
	if s == null:
		return
	player.decoys -= 1
	s.state = S_DECOY
	s.owner = player
	s.target = null
	s.life = 0x7F
	s.dmg = 0
	s.speed = 0
	s.scan = 0
	s.shape_off = -0xD0
	s.vel = player.vel
	s.vel.y += 50 if player.aircraft else -200
	_muzzle(s)


## 0x1AC16: hardpoint offset turned by the vehicle's matrix. Port: always the
## first hardpoint of the vehicle type.
func _muzzle(s: Shot) -> void:
	var m := player.muzzle
	var w := player.right * m.x + player.down * m.y + player.fwd * m.z
	s.x = player.x + int(w.x)
	s.y = player.y + int(w.y)
	s.z = player.z + int(w.z)


func _copy_axes(s: Shot) -> void:
	s.right = player.right
	s.down = player.down
	s.fwd = player.fwd
	s.pitch = player.pitch
	s.heading = player.heading


func _set_axes(s, pitch_a: int, heading_a: int) -> void:
	var a := _axes(pitch_a, heading_a, 0)
	s.right = a[0]
	s.down = a[1]
	s.fwd = a[2]
	s.pitch = pitch_a
	s.heading = heading_a


## Pick the target the player's missiles go for. Port choice: the nearest live
## computer unit ahead within turret range (the game's targeting is not read yet).
func _auto_lock() -> void:
	if player.lock != null and (not player.lock.active or player.lock.state == S_WRECK):
		player.lock = null
	var best: Body = null
	var best_d := TURRET_RANGE
	for u in units:
		if not u.active or u.state == S_WRECK:
			continue
		var d := Vector3(u.x - player.x, u.y - player.y, u.z - player.z)
		var dist := maxi(absi(int(d.x)), maxi(absi(int(d.y)), absi(int(d.z))))
		if dist < best_d and d.dot(player.fwd) > 0.0:
			best = u
			best_d = dist
	player.lock = best


# --- Projectiles ----------------------------------------------------------------

func _shot(s: Shot, i: int) -> void:
	match s.state:
		S_BOLT:
			_bolt(s, i)
		S_ROCKET:
			_rocket(s, i)
		S_MINI_ROCKET:
			_mini_rocket(s, i)
		S_SHELL:
			s.life -= 1
			s.vel.y += 8
			if _move(s):
				_impact(s, i, S_BOOM_BOMB)
		S_BOMB:
			_bomb(s, i)
		S_SLOW_BOMB:
			_slow_bomb(s, i)
		S_MISSILE:
			_missile(s, i)
		S_SPENT:  # 0x14DE0
			s.life -= 1
			if s.life < 0:
				_impact(s, i, S_BOOM_ROCKET)
				return
			s.vel.y += 12
			if _move(s):
				_impact(s, i, S_BOOM_ROCKET)
		S_DECOY:
			_decoy(s, i)
		S_TANK:
			_tank(s, i)
		S_BOOM_ROCKET, S_BOOM_LASER, S_BOOM_BOMB:  # 0x137FE..0x13848
			s.shape_off += 8
			if s.shape_off >= BOOMS[s.state][1]:
				s.state = -1
		_:
			s.state = -1


## 0x1B3DC: a dropped fuel tank falls 5 faster a frame up to 1000, loses a
## sixteenth of its sideways speed (asr), and turns over (+$68 pitch += 14).
## On the ground (y >= 0, 0x1833E) it blows up like a bomb: state 0x3D, blast
## 0x2800, which reaches the vehicle that dropped it too.
func _tank(s: Shot, i: int) -> void:
	s.vel.y = mini(s.vel.y + 5, 1000)
	s.vel.x -= s.vel.x >> 4
	s.vel.z -= s.vel.z >> 4
	if _move(s):
		_impact(s, i, S_BOOM_BOMB)
		return
	_set_axes(s, (s.pitch + 14) & 0x7FF, s.heading)


## Move by the velocity; true when it has reached the ground (y >= 0).
func _move(s: Shot) -> bool:
	s.x += s.vel.x
	s.y += s.vel.y
	s.z += s.vel.z
	return s.y >= 0


## 0x13CAC: laser bolts and flak. Shallow hits on even x positions bounce.
func _bolt(s: Shot, i: int) -> void:
	s.life -= 1
	if s.life < 0:
		s.state = -1
		return
	if not _move(s):
		return
	if s.vel.y >= 0x2BC or (s.x & 3) != 0:
		_impact(s, i, S_BOOM_LASER)
		return
	s.y -= s.vel.y
	s.vel.y = -s.vel.y
	s.life = 5


## 0x13CF2: accelerates for 20 frames, then holds its top speed. A puff of
## smoke where it is every frame (0x13D02: size 0x46, list 0x1F282).
func _rocket(s: Shot, i: int) -> void:
	s.life -= 1
	if s.life < 0:
		s.state = -1
		return
	add_puff(s.x, s.y, s.z, 0x46, TRAIL_ROCKET)
	var d := s.speed
	s.boost -= 1
	if s.boost < 0:
		s.boost = -1
		if d >= s.top:
			d -= 200
	d += 100
	s.speed = d
	s.vel = _along(s.fwd, d)
	if _move(s):
		_impact(s, i, S_BOOM_ROCKET)


## 0x13D4C: 20 frames of +150 per frame, then eases toward the top speed by 75.
## While boosting, a puff every fourth frame (0x13D6C: +$94 & 3 = 0, size 0x28,
## list 0x1F282).
func _mini_rocket(s: Shot, i: int) -> void:
	s.life -= 1
	if s.life < 0:
		s.state = -1
		return
	s.boost -= 1
	var d := s.speed
	if s.boost >= 0:
		if s.boost & 3 == 0:
			add_puff(s.x, s.y, s.z, 0x28, TRAIL_ROCKET)
		d += 150
	else:
		s.boost = -1
		if d > s.top:
			d = maxi(d - 75, s.top)
		elif d < s.top:
			d = mini(d + 75, s.top)
	s.speed = d
	s.vel = _along(s.fwd, d)
	if _move(s):
		_impact(s, i, S_BOOM_ROCKET)


## 0x13BE0: falls at up to 500 per frame, forward speed bleeding off by 1/256.
func _bomb(s: Shot, i: int) -> void:
	s.vel.y = mini(s.vel.y + 50, 0x1F4)
	s.vel.x -= _bleed(s.vel.x >> 8)
	s.vel.z -= _bleed(s.vel.z >> 8)
	if _move(s):
		_impact(s, i, S_BOOM_BOMB)


static func _bleed(v: int) -> int:
	return v if v != 0 else 1


## 0x13B8A: settles at 300 per frame down, forward speed bleeding off by 1/64.
func _slow_bomb(s: Shot, i: int) -> void:
	if s.vel.y > 0x12C:
		s.vel.y = mini(s.vel.y - 20, 0x12C)
	else:
		s.vel.y = mini(s.vel.y + 30, 0x12C)
	s.vel.x -= s.vel.x >> 6
	s.vel.z -= s.vel.z >> 6
	if _move(s):
		_impact(s, i, S_BOOM_BOMB)


## 0x1A7DA: boost, then steer at the target every frame.
func _missile(s: Shot, i: int) -> void:
	s.boost -= 1
	var guided := s.boost < 0
	if guided:
		s.boost = -1
		s.life -= 1
		if s.life < 0:  # 0x14DC2: out of time, falls
			s.vel = _along(s.fwd, s.speed)
			s.life = 50
			s.state = S_SPENT
			return
		var t = s.target
		if t == null or not _alive(t):
			if t != null:
				_explode(s, S_BOOM_BOMB)  # 0x18534
				return
		else:
			if t is Body:
				t.missile_warning = true
			var tv: Vector3i = Vector3i.ZERO if t is WorldMap.Structure else t.vel
			var off: Vector3i = Vector3i(t.x - s.x, t.y - s.y, t.z - s.z) + tv  # 0x142DC
			var l := _local(s, off)
			var th := _doublings(absi(l.x), l.z, 9)
			var tp := _doublings(absi(l.y), absi(l.z), 9)
			var dh: int = MISSILE_TURN[th + 1]
			var dp: int = MISSILE_TURN[tp + 1]
			if dh != 0 or dp != 0:
				if l.x < 0:
					dh = -dh
				if l.y < 0:
					dp = -dp
				if s.y >= -150:
					dp = -1
				s.heading = _word(s.heading - dh)
				s.pitch = _word(s.pitch + dp)
				_set_axes(s, s.pitch, s.heading)
	var d := s.speed
	if guided:
		var cruise := s.top + 0x6A4
		if s.target is Body:
			cruise += absi(s.target.speed)
		d += -50 if d > cruise else 50
	else:
		d += 100
	s.speed = d
	add_puff(s.x, s.y, s.z, 0x64, TRAIL_MISSILE)  # 0x1A8CE: every frame, size 0x64, list 0x1F27A
	var v := _along(s.fwd, d)
	s.x += v.x
	s.y += v.y
	s.z += v.z
	if s.y >= 0:
		_impact(s, i, S_BOOM_ROCKET)


## Steps of doubling `a` until it reaches `f` (dbge loop at 0x1A816): 9 when
## a >= f at once, -1 when it never does.
static func _doublings(a: int, f: int, n: int) -> int:
	var d := n
	while a < f:
		a <<= 1
		d -= 1
		if d < 0:
			return -1
	return d


## 0x1B42E: decoys. Each frame two records of the projectile area are looked
## at; a homing missile close by is turned onto the decoy.
func _decoy(s: Shot, i: int) -> void:
	s.life -= 1
	if s.life < 0:
		s.state = -1
		return
	var reach := 0x1180 if i < PLAYER_POOL else 0x2300
	for k in 2:
		var m := shots[s.scan]
		if m.state == S_MISSILE and m.target != s:
			if absi(m.x - s.x) <= reach and absi(m.y - s.y) <= reach and absi(m.z - s.z) <= reach:
				m.target = s
				m.life = 20
		s.scan = (s.scan + 1) % DECOY_SCAN
	if s.vel.y > 30:
		s.vel.y -= 4
	elif s.vel.y < 30:
		s.vel.y += 4
	s.y += s.vel.y
	if s.y >= 0:
		s.state = -1
		return
	s.vel.x = _toward_zero(s.vel.x, 32)
	s.vel.z = _toward_zero(s.vel.z, 32)
	s.x += s.vel.x
	s.z += s.vel.z


static func _toward_zero(v: int, step: int) -> int:
	if v > 0:
		return v - step
	if v < 0:
		return v + step
	return 0


# --- Hits and damage ------------------------------------------------------------

func _explode(s: Shot, boom: int) -> void:
	s.state = boom
	s.shape_off = BOOMS[boom][0]
	s.owner = null


## Ground impact (0x182F8, 0x1830E, 0x1833E -> 0x18352): explosion plus blast.
## Player shots' blasts reach every vehicle, computer shots' only the player's.
func _impact(s: Shot, i: int, boom: int) -> void:
	_explode(s, boom)
	_hit_by = s if i < PLAYER_POOL else null
	var r: int = BOOMS[boom][2]
	var victims: Array[Body] = _recs.duplicate()  # 0x18352: records 0-5, or 0-15 for ours
	if i < PLAYER_POOL:
		victims.append_array(units)
	for v in victims:
		if not v.active or not _same_cell(v.x, v.z, s.x, s.z):
			continue
		var dx := absi(v.x - s.x)
		var dy := absi(v.y - s.y)
		var dz := absi(v.z - s.z)
		if dx > r or dy > r or dz > r:
			continue
		var d := maxi(dx, maxi(dy, dz))
		if v.player:
			if not v.destroyed:
				_hurt_player(v, mini((r - d) >> 2, 0x7D00))
		elif v.state != S_WRECK:
			# As in the game: computer vehicles take the distance >> 10, so a
			# hit right on top does nothing and the edge of the blast the most.
			_hurt_unit(v, mini(d >> 10, 0x7D00))
	_hit_by = null
	# 0x1842E: structures in the cell take ((r - d) >> 7, at most 0x7D00) >> 3.
	var cell := _map._cell(s.x, s.z)
	for st in _map.structures_in(cell):
		if st.dead:
			continue
		var dx := absi(st.x - s.x)
		var dy := absi(s.y)
		var dz := absi(st.z - s.z)
		if dx > r or dy > r or dz > r:
			continue
		_hurt_structure(st, mini((r - maxi(dx, maxi(dy, dz))) >> 7, 0x7D00) >> 3)


## 0x173CE: our vehicles running into each other. Each record 0-4 whose state
## is below 0x26 (wrecks too) against each later one in the same cell: a hit
## when the other's origin lies within the first's +$44 on x, y and z (on z
## the far edge is left out, blt). Then d0 = |dvx| + |dvy| + |dvz| of their
## velocity words, and each of the two in turn (by state, below 14) reacts
## (0x174A2):
## - ground vehicles, states 0-4: up to 0x1C2, 0x140, 0x12C, 0xFA, 0xFA it
##   bumps (0x17550: the move undone, stopped); faster, "DESTROYED IN
##   VEHICULAR COLLISION" (0xCDCD) and thrown up (0x17A76);
## - bomber, fighter, recon unit (7, 8, 10): in the air (y + +$40 < 0)
##   "DESTROYED IN MID-AIR COLLISION" (0xCDFB), an explosion (0x151F4) and a
##   spin (0x17A54); on the ground "VEHICULAR COLLISION", the explosion, gone
##   (0x151E0);
## - Firefly (9): "MID-AIR COLLISION", the explosion, the spiral (0x17A14).
## The port marks the records (bumped, collided) for the driven vehicle's
## scene and slot_wrecks to act on.
const BUMP_LIMITS := [0x1C2, 0x140, 0x12C, 0xFA, 0xFA]


func _bumps() -> void:
	for b in _recs:
		b.bumped = false
		b.collided = ""
	for i in 5:
		var a := _recs[i]
		if not _bumpable(a):
			continue
		for j in range(i + 1, 6):
			var c := _recs[j]
			if not _bumpable(c) or not _same_cell(a.x, a.z, c.x, c.z):
				continue
			if c.x < a.x - a.size or c.x > a.x + a.size or c.y < a.y - a.size or c.y > a.y + a.size \
					or c.z < a.z - a.size or c.z >= a.z + a.size:
				continue
			var d := absi(a.vel.x - c.vel.x) + absi(a.vel.y - c.vel.y) + absi(a.vel.z - c.vel.z)
			_bump(a, d)
			_bump(c, d)


## A record that takes part: a vehicle of ours, alive or a wreck still moving.
func _bumpable(b: Body) -> bool:
	return b.active and b.design >= 0


func _bump(b: Body, d: int) -> void:
	if b.destroyed or b.collided != "":
		return  # a wreck (state 0x1F up) only takes part
	var st := Strategy.state_of(b.design)
	if st < 5:
		if d <= BUMP_LIMITS[st]:
			b.bumped = true
		else:
			b.collided = "collision"
	elif st == 9:
		b.collided = "mid-air"
	elif st == 7 or st == 8 or st == 10:
		b.collided = "mid-air" if b.y + b.height < 0 else "ground collision"


## 0x17818: projectiles inside a vehicle's box, for all sixteen vehicle
## records. Ours can be hit by records 16-45 (our own shots too: only the
## record that fired is skipped), computer vehicles only by 16-35.
func _direct_hits() -> void:
	var vehicles: Array[Body] = _recs.duplicate()
	vehicles.append_array(units)
	for v in vehicles:
		if not v.active or (v.player and v.destroyed) or v.state == S_WRECK:
			continue
		var count := PLAYER_POOL + ENEMY_POOL if v.player else PLAYER_POOL
		var lo := Vector3i(v.x - v.size, v.y - v.size, v.z - v.size)
		var span := v.size * 2
		for k in count:
			var s := shots[k]
			if s.state < 0 or s.state >= LIVE_LIMIT or s.owner == v:
				continue
			if not _same_cell(v.x, v.z, s.x, s.z):
				continue
			var ox := s.x - lo.x
			var oy := s.y - lo.y
			var oz := s.z - lo.z
			if ox < 0 or ox >= span or oy < 0 or oy >= span or oz < 0 or oz >= span:
				continue
			# 0x184E6: the shot becomes a small explosion, alternating two kinds.
			_hit_toggle = not _hit_toggle
			var dmg := s.dmg
			_explode(s, S_BOOM_LASER if _hit_toggle else S_BOOM_ROCKET)
			if v.player:
				_hurt_player(v, _word((dmg << 10) & 0xFFFF))
			else:
				_hit_by = s if k < PLAYER_POOL else null
				_hurt_unit(v, dmg)
				_hit_by = null


## 0x19A92: the shields take it first (scaled by the vehicle's armour factor);
## half of what gets through adds to the damage, 0xCFF destroys the vehicle.
func _hurt_player(p: Body, d2: int) -> void:
	var hit := ((((d2 & 0xFFFF) * p.armour) >> 16) << 6) & 0xFFFF
	var d0 := _word(p.shields - hit)
	if d0 >= 0:
		p.shields = d0
		return
	p.hull = _word(p.hull - (d0 >> 1))
	if p.hull >= HULL_LIMIT:
		p.destroyed = true
		if p == player:
			_say("vehicle destroyed")
		return
	p.systems_hit += 1
	_system_hit(p, _rand())  # 0x19AC6
	var k := players.find(p)
	if strategy != null and k >= 0 and strategy.slots[k].design >= 0:
		strategy.log_event(LOG_DAMAGED, k)  # 0x19AEC
		strategy.say("%s (%d) HIT AND DAMAGED" % [strategy.items[strategy.slots[k].design].name, k + 1])
	p.shields = 0
	if p == player:
		judder = JUDDER_FRAMES  # 0x19B0C: the screen shakes sideways (0x21A18)
	elif p == _partner():
		Net.to_guest("judder")


## 0x19AC6: a random word picks one of 16 (& 0x3C, the table at 0x19B1A);
## nine of them damage something, seven do nothing.
func _system_hit(p: Body, r: int) -> void:
	match (r & 0x3C) >> 2:
		0:  # 0x19BB0: the engine gives 0x80 less; at 0 it is dead
			p.engine_hit = true
			p.throttle_max -= 0x80
			if p.throttle_max <= 0:
				p.throttle_max = 0
				p.engine_dead = true
		1:  # 0x19B9C: a fuel leak
			p.leak += 0x15E
			p.fuel_hit = true
		2:  # 0x19C2E: the scanner
			p.scanner = (p.scanner + 1) & 0xFF
		3:  # 0x19BFE: the power generator gives 0x14 less; at 0 it is dead
			p.power_hit = true
			p.power_max -= 0x14
			if p.power_max <= 0:
				p.power_max = 0
				p.power_dead = true
			if p.power > p.power_max:
				p.power = p.power_max
		4, 5, 6:  # 0x19C34: something on a hardpoint
			_hardpoint_hit(p)
		7:  # 0x19B5A: the steering pulls sideways, 3 more each time
			p.bias[0] = _pull(p.bias[0], r, 3)
		8:  # 0x19B7C: the steering pulls up or down, 1 more each time
			p.bias[1] = _pull(p.bias[1], r, 1)


## A pull that starts at +-n (by the random word's low byte) and then grows
## away from 0 by n, as a signed byte.
static func _pull(v: int, r: int, n: int) -> int:
	if v == 0:
		v = -n if (r & 0x80) != 0 else n
	elif v < 0:
		v -= n
	else:
		v += n
	v &= 0xFF
	return v - 0x100 if v >= 0x80 else v


## 0x19C34: from hardpoint (+$0C & 7: the low bits of z) round the eight, the
## first with something in it that is not destroyed; then by its item's class
## (item word +$0C, 0x11B1C): 0 (weapons, pods, tanks) and 5 (materials, which
## jump into the same code) lose half their count, destroyed at 0, and a
## selected weapon is dropped; 1 (night sight) and 4 (cloaker) are destroyed by
## the first hit (+$0C counts down from 0) and switched off; 2 (recycle pod)
## takes nothing; 3 (mini missiles) starts a fuel leak, 0x15E. The weight of
## what is lost comes off with the count (Strategy.load_weight).
func _hardpoint_hit(p: Body) -> void:
	var by_hp := {}
	for i in p.slots.size():
		var hp: int = p.slots[i][4] if p.slots[i][4] >= 0 else i
		by_hp[hp & 7] = i
	var start := p.z & 7
	for n in 9:
		var hp := (start + n) & 7
		if not by_hp.has(hp):
			continue
		var i: int = by_hp[hp]
		var e: Array = p.slots[i]
		if e[6]:
			continue
		var cls := _exe.s16(DESIGNS + e[0] * DESIGN_SIZE + 0x0C)
		match cls:
			1, 4:
				e[5] = true
				e[6] = true
				if cls == 4:
					p.cloaked = false  # 0x19D1C
			2:
				pass
			3:
				p.leak += 0x15E  # 0x19D00
				e[5] = true
			_:
				e[5] = true
				e[2] >>= 1
				if e[2] <= 0:
					e[6] = true
					if p.sel == i:
						p.sel = -1  # 0x19CE0
		return


## The stick as the input reader (0xFD36) gives it to the driven vehicle: the
## steering's pull (+$DA x, +$DB y). A pull below 0x20 (any negative one too)
## is where it settles; from 0x20 up it wanders to random points in -32..31.
## The pull moves one step a frame toward where it is going.
func steer(p: Body, x: int, y: int) -> Vector2i:
	return Vector2i(_steer_axis(p, 0, x), _steer_axis(p, 1, y))


func _steer_axis(p: Body, i: int, v: int) -> int:
	var d0: int = p.bias[i]
	if d0 == 0:
		return v
	var d1: int = p.drift[i]
	if d0 >= 0x20:
		d0 = p.drift_to[i]
		if d1 == d0:
			d0 = (_rand() & 0x3F) - 0x20
	p.drift_to[i] = d0
	if d1 != d0:
		d1 += 1 if d1 < d0 else -1
		p.drift[i] = d1
	return clampi(v + d1, -127, 127)


## 0x17EEA: structures lose +$16; below zero they are destroyed. Classes 3
## and 19 cannot be damaged.
## A negative class word (the lifts' -1, and anything destroyed) takes
## nothing: the game's loops skip them.
func _hurt_structure(st: WorldMap.Structure, dmg: int) -> void:
	if st.dead or st.cls < 0 or st.cls == 3 or st.cls == 19:
		return
	st.health -= dmg
	if st.health >= 0:
		# 0x17FE6: still standing. A base's lifts go with its health
		# (0x1803E); a base or complex below 8 says so (0x4D4B / 0x4D82).
		if st.cls == 0:
			if strategy != null:
				strategy.base_lifts(st)
			if st.health < 8:
				Game.message(1, 0x4D4B, 0x14)  # 0x18024: "BASE BADLY DAMAGED"
		elif st.cls == 13 and st.health < 8:
			Game.message(1, 0x4D82, 0x14)  # 0x17FFC: "COMPLEX BADLY DAMAGED"
		_map.reshape(st)
		return
	_structure_destroyed(st)


## 0x17FB4: the class word goes negative, the rubble goes up (0x180B2); the
## strategy layer counts it and checks the mission it belonged to (0x18976).
func _structure_destroyed(st: WorldMap.Structure) -> void:
	st.health = -1
	st.dead = true
	_map.reshape(st)
	_say("structure destroyed")
	if strategy != null:
		strategy.structure_destroyed(st)


## 0x178D6, from every world pass (0x1CF76), working on every second one:
## the next entry of the list 0x113052 (WorldMap.repair_list: a control
## tower, factory, mine or complex and its cell) and the structures of that
## cell. With the listed structure standing, each turret there gets the
## firing period of its damage d = (+$18 - +$16 + 1) x 8 (classes 30 and 14
## d, 15 d x 8, 31 (d + 0x18) x 8) and each of our or their structures (class
## 0-31) that is below its health gets a point back (and its shape, and a
## base its lifts). With it destroyed, the turrets fire every 0x12C (30, 14)
## or 0xBB8 (31, 15) and nothing is repaired.
func repair_pass() -> void:
	_repair_odd = not _repair_odd
	if _repair_odd:
		return
	var list := _map.repair_list()
	if list.is_empty():
		return
	_repair_next = _repair_next % list.size()
	var main: WorldMap.Structure = list[_repair_next][0]
	var cell: int = list[_repair_next][1]
	_repair_next += 1
	var d7 := ((main.health_max - main.health + 1) << 3) if not main.dead else 0
	for st in _map.structures_in(cell):
		var cls: int = st.cls
		var period := -1
		if main.dead:
			if cls == 30 or cls == 14:
				period = 0x12C
			elif cls == 31 or cls == 15:
				period = 0xBB8
		elif not st.dead:
			if cls == 30 or cls == 14:
				period = d7
			elif cls == 15:
				period = d7 << 3
			elif cls == 31:
				period = (d7 + 0x18) << 3
		if period >= 0 and st.unit != null and st.unit.active and st.unit.state == S_TURRET:
			st.unit.period = period
		if main.dead or st.dead or cls < 0 or cls > 0x1F or st.health >= st.health_max:
			continue
		st.health += 1  # 0x17990
		_map.reshape(st)
		if cls == 0 and strategy != null:
			strategy.base_lifts(st)


const TRAIL_ROCKET := 0x1F282  # rockets' and mini rockets' trails: light, then thinning
const TRAIL_MISSILE := 0x1F27A  # homing missiles': two bright words, then as the rockets'
const SMOKE_GREY := 0x1F232  # a damaged computer unit's smoke: grey thinning out


## 0x1F1AC: a puff at a record's position, of the given size, its colour
## words from the list at `table`; it takes the next of the 80 in turn.
func add_puff(x: int, y: int, z: int, size: int, table: int) -> void:
	var pf := puffs[_puff_next]
	pf.at = Vector3i(x, y, z)
	pf.size = size
	pf.table = table
	pf.word = 0xFFFF  # st.b (a0): live until the pass reads its first word
	_puff_next = (_puff_next + 1) % PUFFS
	if table != TRAIL_ROCKET and table != TRAIL_MISSILE and new_smoke.size() < PUFFS:
		new_smoke.append([pf.at, size])


## 0x1D212, every world pass after the computer records: each live puff takes
## its next colour word (a zero word ends it; the first one is read in the
## pass that follows 0x1F1AC), rises 100, drifts 8 west and 20 north and grows
## by 6.
func puff_pass() -> void:
	for pf in puffs:
		if pf.table == 0:
			continue
		pf.word = _exe.u16(pf.table)
		pf.table += 2
		if pf.word == 0:
			pf.table = 0
			continue
		pf.at += Vector3i(-8, -100, 20)
		pf.size += 6


## Computer vehicles: +$78 is their hit points; below zero they are destroyed.
func _hurt_unit(u: Body, dmg: int) -> void:
	var by := _hit_by
	if by != null and _missiles.has(by) and _missiles[by][0] == u:
		_missiles[by][1] = true
	u.hp -= dmg
	if u.hp < 0:
		if by != null and u.state != S_WRECK:
			_port_message("%s DESTROYED" % _unit_name(u))
			Net.to_guest("note", ["%s DESTROYED" % _unit_name(u)])
		_destroy_unit(u)


## Port: what a computer vehicle is called in the kill message.
func _unit_name(u: Body) -> String:
	if u.state == S_TURRET:
		return "TURRET"
	return enemy._kind_name(u).to_upper() if enemy != null else "ENEMY"


## 0x19D72, by state (table 0x1556C): turrets (0x17A64) become a falling wreck
## and destroy their structure; tanks (0x17A76) a wreck; other craft fall
## (0x17A14 / 0x17A08, simplified to the same wreck); cruise missiles
## (0x17A20) burst or tumble at random.
func _destroy_unit(u: Body) -> void:
	if u.state == 24 or u.state == 25:
		if (_rand() & 0x20) == 0:
			_unit_burst(u, false)
			return
	if u.state == S_TURRET and u.home != null:
		u.home.unit = null
		if not u.home.dead:
			_structure_destroyed(u.home)  # 0x17A64: one more point of damage, 0x17ED4
	var was := u.state
	u.state = S_WRECK
	u.life = -8
	u.vel = Vector3i(0, -100, 0)
	if player.lock == u:
		player.lock = null
	_say("turret destroyed" if was == S_TURRET else "enemy destroyed")


## A unit ends in an explosion: on the ground (with a blast, as a projectile
## would) or in the air (0x18534, no blast).
func _unit_burst(u: Body, blast: bool) -> void:
	var s := _free(0, ALL_SHOTS, false)
	u.active = false
	if player.lock == u:
		player.lock = null
	if s == null:
		return
	s.x = u.x
	s.y = mini(u.y, 0)
	s.z = u.z
	s.dmg = u.dmg
	if blast:
		_impact(s, 0, S_BOOM_ROCKET)
	else:
		_explode(s, S_BOOM_BOMB)


## Aircraft reaching the ground (0x15FF8, state 35): simplified to a burst.
func _crash_unit(u: Body) -> void:
	_unit_burst(u, false)


## 0x1773E (scenery) and 0x17A92 (structures, except the one that fired):
## projectiles explode without a blast (0x18534). Structure damage (0x17EE6)
## is not ported. The game checks the scenery for a third of the records each
## frame; here every record is checked every frame.
func _shots_vs_scenery() -> void:
	for k in shots.size():
		var s := shots[k]
		if s.state < 0 or s.state >= LIVE_LIMIT or s.y >= 0:
			continue
		if _map.shot_hits_scenery(s.x, s.z, -s.y):
			_explode(s, S_BOOM_BOMB)
			continue
		if k >= PLAYER_POOL + ENEMY_POOL:
			continue
		var skip: WorldMap.Structure = s.owner if s.owner is WorldMap.Structure else null
		var st := _map.shot_hits_structure(s.x, s.z, -s.y, skip)
		if st != null:
			var dmg := s.dmg
			_explode(s, S_BOOM_BOMB)
			_hurt_structure(st, dmg)


# --- Ground defences ------------------------------------------------------------

## 0x18556: structures in the player's cell count down while the player is
## there; when one runs out with the player inside its box, the class handler
## runs. Classes 30 and 31 (enemy defences) put up a turret.
func _triggers() -> void:
	for n in 2:  # 0x18556: two records a pass, round the six (0x1854E)
		var p: Body = _recs[_trigger_next]
		_trigger_next = (_trigger_next + 1) % 6
		if p.active and not p.destroyed and not p.cloaked and p.state < 0x1E:
			_triggers_for(p)


func _triggers_for(p: Body) -> void:
	var cell := (p.x >> 19) * _map.height + (p.z >> 19)
	for st in _map.structures_in(cell):
		if not st.trigger or st.health < 0:
			continue
		st.timer -= trigger_step
		if st.timer >= 0:
			continue
		st.timer = st.reload
		if st.spawns == 0:
			continue
		if p.x < st.box[0] or p.x > st.box[1] or p.z < st.box[2] or p.z > st.box[3]:
			continue
		if st.cls == 30 or st.cls == 31:
			_spawn_turret(st, p)
		elif st.cls >= 32 and st.cls <= 39:
			enemy.structure_spawn(st, p)
		elif st.cls == 3 and strategy != null:
			if p.state == 3:  # 0x18842: a transport at our launch pad
				var e: Array = p.slots[p.sel] if p.sel >= 0 and p.sel < p.slots.size() else []
				if strategy.unload_materials(e, (p == player or p == _partner()) and p.active):
					st.timer = 0
		elif st.cls == 55:
			if p.y >= -0x280 and not p.trapped:  # 0x187E4: a booby trap
				_booby_trap(p)
		elif strategy != null and p.y >= -0x500:  # cmpi.l #$FFFFFB00, $6(a4)
			if st.cls == 20 or st.cls == 21:
				strategy.capture_site(st)  # 0x187A2 / 0x18794
			elif st.cls == 29:
				strategy.capture_complex(st)  # 0x188B4


## 0x187E4 (class 55): the vehicle low over it is thrown up (state 0x21,
## Wreck.throw), "THAT GUYS OUT OF HERE" on channel 1 for 50 frames (0x4DE6)
## and the log's "(n) DESTROYED BY BOOBY TRAP" (0xD01A).
func _booby_trap(p: Body) -> void:
	p.trapped = true
	Game.message(1, 0x4DE6, 0x32)
	if strategy != null:
		var k := players.find(p)
		if k >= 0:
			strategy.log_event(Wreck.MESSAGES["booby trap"], k)


## 0x1A21E (class 30, flak) and 0x1A19C (class 31, missiles), then 0x1A2F4.
func _spawn_turret(st: WorldMap.Structure, p: Body) -> void:
	var u: Body = null
	for k in units:
		if not k.active:
			u = k
			break
	if u == null:
		return
	u.active = true
	u.player = false
	u.target = null
	u.state = S_TURRET
	u.hp = 0  # never set for turrets: the first hit destroys them
	if st.cls == 30:
		u.shot_shape = -0x68
		u.weapon = 8
	else:
		u.shot_shape = -0x70
		u.weapon = 7
	u.ammo = -1
	u.shape_off = TURRET_SHAPE
	var shape := _map.shape_for_type(TURRET_SHAPE)
	var height := 0
	if shape >= 0:
		u.size = _exe.s32(_shapes[shape].addr + 0x1A)
		height = _exe.s32(_shapes[shape].addr + 0x22)
	u.x = st.x
	u.z = st.z
	u.y = -(height + 0x100)
	u.vel = Vector3i.ZERO
	u.speed = 0
	u.pitch = 0
	u.heading = 0
	u.roll = 0
	# 0x1A394: firing period from the structure's damage.
	var d := (st.health_max - st.health + 1) << 3
	if st.cls == 14 or st.cls == 30:
		u.period = d
	elif st.cls == 15:
		u.period = d << 3
	else:
		u.period = (d + 0x18) << 3
	u.reload = 30
	u.home = st
	u.target = p  # the record that set it off
	p.targeted = true
	var a := _axes(0, 0, 0)
	u.right = a[0]
	u.down = a[1]
	u.fwd = a[2]
	st.unit = u
	_say("enemy turret active")


func _unit(u: Body) -> void:
	match u.state:
		S_TURRET:
			_turret(u)
		S_WRECK:
			_wreck(u)
		_:
			enemy.unit(u)


## 0x14B00: turn toward the target, fire when the reload runs out. Turrets on
## enemy structures (class 16-31) shoot at the player only.
func _turret(u: Body) -> void:
	var home := u.home
	if home.dead or home.cls > 0x3A:  # cmpi.w #$3A / bhi: a destroyed class word is negative
		_destroy_unit(u)
		return
	home.timer = 24
	var t: Body = u.target
	if t == null or not t.active or (t.player and (t.destroyed or t.cloaked)) or home.cls <= 15:
		_lose(u, "target gone")
		return
	t.targeted = true
	var dx := t.x - u.x
	var dy := t.y - u.y
	var dz := t.z - u.z
	if absi(dx) > TURRET_RANGE or absi(dy) > TURRET_RANGE or absi(dz) > TURRET_RANGE:
		_lose(u, "out of range")
		return
	var a := _axes(u.pitch, u.heading, 0)
	u.right = a[0]
	u.down = a[1]
	u.fwd = a[2]
	var l := _local_body(u, _lead(u, t))
	if l.z < 0:
		u.heading = _word(u.heading + (0x100 if l.x < 0 else -0x100))
	else:
		var tp: int = TURRET_TURN[_halvings(absi(l.y), l.z) + 1]
		if l.y < 0:
			u.pitch = maxi(u.pitch - tp, -300)
		else:
			u.pitch = mini(u.pitch + tp, 0)
		var th: int = TURRET_TURN[_halvings(absi(l.x), l.z) + 1]
		u.heading = _word(u.heading + (th if l.x < 0 else -th))
	u.reload -= rate_turret
	if u.reload < 0:
		_unit_fire(u)


## Steps of halving `f` until `a` is above it (dbgt loop at 0x14BEE), from 10.
static func _halvings(a: int, f: int) -> int:
	var d := 10
	f &= 0xFFFF
	while a <= f:
		f >>= 1
		d -= 1
		if d < 0:
			return -1
	return d


## 0x14316: aim point, led by the target's velocity for some weapons.
func _lead(u: Body, t: Body) -> Vector3i:
	var off := Vector3i(t.x - u.x, t.y - u.y, t.z - u.z)
	var shift: int = LEAD_SHIFT[u.weapon] if u.weapon < LEAD_SHIFT.size() else -1
	if shift < 0:
		return off
	var d3 := _maxabs(off) >> shift
	var p1 := off + t.vel * d3
	var d0 := _maxabs(p1) >> shift
	if d3 > d0:
		d3 = d0 + ((d3 - d0) >> 1)
	else:
		d3 = d3 + ((d0 - d3) >> 1)
	return off + t.vel * d3


func _lose(u: Body, why: String) -> void:
	last_lose = why
	u.active = false
	if u.home != null:
		u.home.unit = null


## 0x1A45C -> 0x1A438: computer shots go in records 36-45.
func _unit_fire(u: Body) -> void:
	u.reload = u.period
	if u.ammo == 0:
		return
	var s := _free(PLAYER_POOL, ENEMY_POOL, false)
	if s == null:
		return
	s.shape_off = u.shot_shape
	s.owner = u.home
	match u.weapon:
		8:  # 0x1A77A then 0x1AFE4: flak bolt from a random point on the turret's axis
			var back := _along(u.fwd, -(_rand() & 0xFFF))
			s.x = u.x + back.x
			s.y = u.y + back.y
			s.z = u.z + back.z
			s.dmg = 1
			s.life = 100
			s.state = S_BOLT
			s.vel = _along(u.fwd, 0xFA0 + u.speed)
			_copy_from(s, u)
		7:  # 0x1AE64: homing missile
			s.top = 0
			s.target = u.target
			s.life = 800
			s.boost = 8
			s.state = S_MISSILE
			s.dmg = 6
			s.x = u.x
			s.y = u.y
			s.z = u.z
			s.speed = u.speed
			_copy_from(s, u)
		_:
			s.state = -1


func _copy_from(s: Shot, u: Body) -> void:
	s.right = u.right
	s.down = u.down
	s.fwd = u.fwd
	s.pitch = u.pitch
	s.heading = u.heading


## State 34 (0x150EE), simplified: the wreck tumbles up and falls back; on the
## ground it bursts and is gone (the game bounces it and leaves it burning).
func _wreck(u: Body) -> void:
	u.pitch = _word(u.pitch + 0x3C)
	u.heading = _word(u.heading + 0x64)
	u.roll = _word(u.roll + 0x32)
	var a := _axes(u.pitch, u.heading, u.roll)
	u.right = a[0]
	u.down = a[1]
	u.fwd = a[2]
	u.vel.y += 0x14
	u.y += u.vel.y
	if u.y + u.size >= 0:
		var s := _free(0, ALL_SHOTS, false)
		if s != null:
			s.x = u.x
			s.y = -u.size
			s.z = u.z
			_explode(s, S_BOOM_BOMB)
		u.active = false


# --- Helpers ----------------------------------------------------------------------

## A free record in [from, from + count). The player's launches treat state 0
## as free too (tst.w / ble at 0x1ABA0).
func _free(from: int, count: int, zero_free: bool) -> Shot:
	for k in range(from, from + count):
		var s := shots[k]
		if s.state < 0 or (zero_free and s.state == 0):
			s.vel = Vector3i.ZERO
			s.speed = 0
			s.top = 0
			s.boost = 0
			s.life = 0
			s.target = null
			return s
	return null


func _alive(t) -> bool:
	if t is Body:
		return t.active and not (t.player and t.destroyed)
	if t is WorldMap.Structure:
		return not t.dead  # a destroyed structure's class word is negative
	return t.state >= 0


static func _same_cell(ax: int, az: int, bx: int, bz: int) -> bool:
	return (ax >> 19) == (bx >> 19) and (az >> 19) == (bz >> 19)


static func _maxabs(v: Vector3i) -> int:
	return maxi(absi(v.x), maxi(absi(v.y), absi(v.z)))


static func _word(v: int) -> int:
	v &= 0xFFFF
	return v - 0x10000 if v >= 0x8000 else v


func _rand() -> int:
	return _rng.randi() & 0xFFFF


func _say(text: String) -> void:
	if on_say.is_valid():
		on_say.call(text)
	events.append(text)
	if events.size() > 6:
		events.remove_at(0)


func _sin(a: int) -> int:
	return _exe.s16(SIN_TABLE + (a & 0x7FE))


func _cos(a: int) -> int:
	return _exe.s16(COS_TABLE + (a & 0x7FE))


static func _m(a: int, b: int) -> int:
	return _word((a * b) >> 14)


## Rotation from pitch, heading and roll (0x1E604; 0x1A960 is the same with no
## roll). Returns the right, down and forward rows as unit vectors.
func _axes(p: int, h: int, r: int) -> Array:
	var sp := _sin(p)
	var cp := _cos(p)
	var sh := _sin(h)
	var ch := _cos(h)
	var sr := _sin(r)
	var cr := _cos(r)
	var srsh := _m(sr, sh)
	var shcr := _m(sh, cr)
	var crch := _m(cr, ch)
	var chsr := _m(ch, sr)
	return [
		Vector3(_word(crch - _m(sp, srsh)), _m(-sr, cp), _word(_m(sp, chsr) + shcr)) / 16384.0,
		Vector3(_word(_m(sp, shcr) + chsr), _m(cr, cp), _word(srsh - _m(sp, crch))) / 16384.0,
		Vector3(_m(-cp, sh), sp, _m(cp, ch)) / 16384.0]


## 0x1F162: d units along an axis, as whole units.
static func _along(axis: Vector3, d: int) -> Vector3i:
	return Vector3i(floori(axis.x * d), floori(axis.y * d), floori(axis.z * d))


## 0x74B0: a vector in a shot's own axes, turned into world axes.
static func _to_world(s: Shot, v: Vector3i) -> Vector3i:
	var w := s.right * v.x + s.down * v.y + s.fwd * v.z
	return Vector3i(floori(w.x), floori(w.y), floori(w.z))


## 0x78E0 / 0x78F0: a world offset in an object's own axes, scaled so the
## largest part fits in 15 bits (the game normalises first; only ratios matter).
static func _local_axes(right: Vector3, down: Vector3, fwd: Vector3, off: Vector3i) -> Vector3i:
	var f := Vector3(off)
	var l := Vector3(f.dot(right), f.dot(down), f.dot(fwd))
	var big := maxf(absf(l.x), maxf(absf(l.y), absf(l.z)))
	if big > 0x3FFF:
		l *= 0x3FFF / big
	return Vector3i(int(l.x), int(l.y), int(l.z))


func _local(s: Shot, off: Vector3i) -> Vector3i:
	return _local_axes(s.right, s.down, s.fwd, off)


func _local_body(u: Body, off: Vector3i) -> Vector3i:
	return _local_axes(u.right, u.down, u.fwd, off)


## Godot basis for drawing (same conversion as Aircraft.godot_basis()).
static func godot_basis(right: Vector3, down: Vector3, fwd: Vector3) -> Basis:
	return Basis(Vector3(right.x, -right.y, -right.z), Vector3(-down.x, down.y, down.z),
		Vector3(-fwd.x, fwd.y, fwd.z))
