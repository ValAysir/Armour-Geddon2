class_name Enemy
extends RefCounted
## The computer side: three strategic directors that send units, the spawns
## from enemy structures (classes 32-39), and the unit states 14-25. Units live
## in Combat.units (records 6-15); their shots go through Combat. See
## docs/FORMATS.md, "Computer forces", for addresses and rules.

const SIN_TABLE := 0x2508A
const COS_TABLE := 0x2528A
const AIR_TURN := [0, 0, 10, 20, 40, 79, 151, 256]  # 0x14800 / 0x14502, index -1..6
const TANK_TURN := [0, 0, 1, 2, 5, 10, 20, 30, 40, 45, 50, 55]  # 0x14ABA, index -1..10
## Waypoint lists (0x13FC4, 0x13FFC), offsets from the target or home.
const ATTACK_SQUARE := [Vector2i(1, 1), Vector2i(19200, 19200), Vector2i(19200, -19200),
	Vector2i(1, 1), Vector2i(-19200, 19200), Vector2i(-19200, -19200)]
const HOME_PATROL := [Vector2i(-64000, 64000), Vector2i(-76800, 0), Vector2i(-64000, -64000)]
const BOB := [0, -20, -40, -60, -80, -60, -40, -20, 0, 20, 40, 60, 80, 60, 40, 20]  # 0x14048
## Unit weapons (+$84): range limit (0x1A4AC) and aim gate (0x1A3F6).
const RANGE := [0x7D00, 0xFA00, 0x7D00, 0xBB80, 0xFA00, 0xFA00, 0x17700, 0xFA00, 0xFA00, 0x7FFFFFFF,
	0x7FFFFFFF]
const GATE := [256, 2048, 256, 20, 20, 151, 20, 151, 20, 17081, 1]
const ELEVATION := 0x1A68A  # bytes, gun elevation by distance >> 11
const PLAYER_SLOTS := 6

## Weapon sets: [period +$70, shot shape +$74, rounds +$88, weapon +$84,
## then the second weapon: period +$8C, shape +$8E, rounds +$8A, weapon +$86 (-1 none)].
const KIT := {
	"air_bolt": [1, -0x68, 500, 4, 0, 0, 0, -1],  # 0x19530, 0x194A4, 0x19FAC
	"air_missile": [100, -0x70, 6, 5, 2, -0x68, 250, 4],  # 0x1944A
	"air_bomb": [10, -0x98, 8, 2, 2, -0x68, 250, 4],  # 0x194D8
	"hover_missile": [100, -0x70, 4, 5, 2, -0x68, 200, 4],  # 0x1A042
	"hover_bolt": [1, -0x68, 400, 4, 0, 0, 0, -1],  # 0x19FAC
	"hover_rocket": [10, -0x88, 8, 3, 1, -0x68, 200, 4],  # 0x19FEE
	"tank_missile": [100, -0x70, 8, 5, 2, -0x68, 1000, 4],  # 0x19DF4
	"tank_shells": [100, -0xE8, 20, 6, 2, -0x68, 1000, 4],  # 0x19E5A
	"tank_bolt": [2, -0x68, 2000, 4, 0, 0, 0, -1],  # 0x19DAC
	"raid_hover1": [100, -0x70, 8, 5, 2, -0x68, 200, 4],  # 0x192CC
	"raid_hover2": [100, -0x70, 8, 5, 100, -0x88, 16, 3],  # 0x19318
	"raid_air1": [200, -0x70, 4, 5, 10, -0x98, 16, 2],  # 0x19364
	"raid_air2": [10, -0x98, 16, 2, 2, -0x68, 100, 4],  # 0x193B4
	"patrol_bomb": [10, -0xA0, 10, 0, 0, 0, 0, -1],  # 0x18C7A
	"patrol_drop": [100, -0x88, 8, 1, 0, 0, 0, -1],  # 0x18CDC
}

var c: Combat
var _exe: AmigaExe
var _map: WorldMap
var _shapes: Array[Shapes.Shape]
# Directors.
var wave_timer := 0  # 0x18E78
var wave_left := 0  # 0x18E7A
var wave_kind := 0  # 0x18E7C
var wave_slot := 0  # 0x18E7E (player record 0-5)
var raid_timer := 0xE10  # 0x19404
var raid_left := 0  # 0x19406
var raid_kind := 0  # 0x19410
var raid_offset := Vector2i.ZERO  # 0x19408 / 0x1940C
var raid_target: WorldMap.Structure = null  # 0x19426
var cruise_timer := 0  # 0x19412
var cruise_next := 0  # 0x19416
var cruise_left := 0  # 0x1941A
var cruise_offset := Vector2i.ZERO  # 0x1941C / 0x19420
var cruise_heading := 0  # 0x19424
var cruise_target: WorldMap.Structure = null  # 0x1942A
var list_cursor := 0  # 0x1942E, through the structure list
var patrol_seen := false  # 0x13EB8: someone in the patrolled box (cleared each call)
var enabled := true


func _init(combat: Combat, exe: AmigaExe, map: WorldMap, shapes: Array[Shapes.Shape]) -> void:
	c = combat
	_exe = exe
	_map = map
	_shapes = shapes


# --- Directors (0x18D5C: cruise missiles, waves, raids) ------------------------

func directors() -> void:
	if not enabled:
		return
	_cruise_director()
	_wave_director()
	_raid_director()


## Word timer counted down by the difficulty step; true when it runs out.
func _expired(t: int) -> Array:
	var step := c.director_step
	if t >= step:
		return [t - step, false]
	return [(t - step) & 0xFFFF, true]


## 0x18D68: one unit at a time against each player vehicle in turn.
func _wave_director() -> void:
	var r := _expired(wave_timer)
	wave_timer = r[0]
	if not r[1]:
		return
	wave_left -= 1
	if wave_left < 0:
		wave_slot = (wave_slot + 1) % PLAYER_SLOTS
		var t := _slot(wave_slot)
		if t == null or t.cloaked or not t.active or t.destroyed:
			wave_timer = (c._rand() & 0x3F8) + 0xFA0
			return
		wave_left = 0
		wave_kind = (c._rand() & 0x1C) >> 2
	wave_timer = (c._rand() & 0x1F8) + 0x320
	var u := _free_unit()
	var t := _slot(wave_slot)
	if u == null or t == null:
		return
	var kind := wave_kind
	if kind >= 6 and t.state >= 7:
		kind = 0
	match kind:
		0, 1, 2:
			var home := _ahead(t, 9)
			match kind:
				0:
					_air(u, home, t, "air_bolt", -0x120, 0x7F5, 0xA28)
				1:
					_air(u, home, t, "air_missile", -0x128, 0x6D2, 0xA28)
				2:
					if t.state >= 3:
						_air(u, home, t, "air_bolt", -0x128, 0x65D, 0x9C4)
					else:
						_air(u, home, t, "air_bomb", -0x120, 0x48C, 0x8FC)
			u.state = 21  # 0x18E88: straight into the attack
		3, 4, 5:
			var home := _ahead(t, 8)
			var kit: String = ["hover_missile", "hover_bolt", "hover_rocket"][kind - 3]
			var speed: int = [0x5AF, 0x48C, 0x3A3][kind - 3]
			var life: int = [0x708, 0x76C, 0x5DC][kind - 3]
			_hover(u, home, t, kit, speed, life, 0, true)
		6, 7:
			_tank(u, _ahead(t, 6), t, "tank_shells" if kind == 6 else "tank_missile")
	c._say("enemy %s approaching" % _kind_name(u))


## Player record i (0x10FFCE + 0xE6 i) as this pass sees it.
func _slot(i: int) -> Combat.Body:
	var r := c._recs if c._recs.size() == PLAYER_SLOTS else c.records()
	return r[i]


## 0x18ED0..0x18F60: a point ahead of the target along its forward axis, with
## scatter, scaled by 2^shift; not below ground (else 25600 up).
func _ahead(t: Combat.Body, shift: int) -> WorldMap.Structure:
	var f := Combat._along(t.fwd, 0x1000)
	var r := c._rand()
	var dx := f.x + (r & 0x3FF) - 0x200
	var dz := f.z + ((r & 0xFFFF) >> 6) - 0x200
	var p := WorldMap.Structure.new()
	p.cls = -1
	p.x = t.x + (dx << shift)
	p.y = t.y + (f.y << shift)
	if p.y >= 0:
		p.y = -0x6400
	p.z = t.z + (dz << shift)
	return p


## 0x1914C: raids on player structures (not class 5) from 4 or 8 km out,
## flying over to the far side.
func _raid_director() -> void:
	var r := _expired(raid_timer)
	raid_timer = r[0]
	if not r[1]:
		return
	raid_left -= 1
	if raid_left < 0:
		var d3 := _mixed_rand()
		var found: WorldMap.Structure = null
		for k in 6:
			var st := _next_listed()
			if st != null and st.cls != 5 and st.cls >= 0 and st.cls <= 15 and not st.dead:
				found = st
				break
		if found == null:
			raid_timer = 0x4B00
			raid_left = 0
			return
		raid_target = found
		raid_left = d3 & 1
		raid_kind = (d3 & 0xC) >> 2
		var a := ((d3 & 0x1FF) - 0x80) & 0x7FE
		var shift := 6 if (d3 & 8) != 0 else 5
		raid_offset = Vector2i(_exe.s16(SIN_TABLE + a) << shift, _exe.s16(COS_TABLE + a) << shift)
	if raid_target == null or raid_target.dead:
		raid_timer = 0xB40
		return
	var u := _free_unit()
	if u == null:
		return
	var st := raid_target
	var home := WorldMap.Structure.new()
	home.cls = -1
	home.x = st.x - raid_offset.x
	home.z = st.z - raid_offset.y
	u.x = st.x + raid_offset.x
	u.z = st.z + raid_offset.y
	match raid_kind:
		0:
			_hover(u, home, st, "raid_hover1", 0x6D2, 0x898, -0x3200, false)
			u.state = 14
		1:
			_hover(u, home, st, "raid_hover2", 0x5A6, 0xA8C, -0x3200, false)
			u.state = 14
		2:
			_air_at(u, home, st, "raid_air1", -0x120, 0xB5E, 0x1194, -0x6400)
			u.state = 23
		3:
			_air_at(u, home, st, "raid_air2", -0x128, 0xDA4, 0xFA0, -0x6400)
			u.state = 23
	raid_timer = 0xB40
	c._say("enemy raid on a structure")


## 0x18F62: cruise missiles at class-13 player structures, from 32 km.
func _cruise_director() -> void:
	var step := c.director_step
	cruise_timer -= step
	if cruise_timer >= 0:
		return
	cruise_left -= 1
	if cruise_left < 0:
		var d3 := _mixed_rand()
		# One time in four (d3 & 3 == 0) a base from the list at 0x10FD90 (our
		# class 0 structures in map order, built at 0x22316): entry
		# max((d3 >> 4) & 3, 1) - 1; otherwise the structure list is searched
		# for class 13 (captured complexes).
		var found: WorldMap.Structure = null
		if d3 & 3 == 0:
			var bases := c._map.structures.filter(func(st): return st.cls == 0)
			var k := maxi((d3 >> 4) & 3, 1) - 1
			if k < bases.size() and not bases[k].dead:
				found = bases[k]
		else:
			for k in 6:
				var st := _next_listed()
				if st != null and st.cls == 13 and not st.dead:
					found = st
					break
		if found == null:
			cruise_timer = 0x2580
			cruise_left = 0
			return
		cruise_target = found
		cruise_next = (d3 & 0x3FF8) + 0x2EE00
		cruise_left = d3 & 1
		var a := ((d3 & 0x1FF) - 0x80) & 0x7FE
		cruise_offset = Vector2i(_exe.s16(SIN_TABLE + a) << 8, _exe.s16(COS_TABLE + a) << 8)
		cruise_heading = (a + 0x400) & 0x7FE
	if cruise_target == null or cruise_target.dead:
		return
	var u := _free_unit()
	if u == null:
		return
	_reset(u)
	u.x = cruise_target.x + cruise_offset.x
	u.z = cruise_target.z + cruise_offset.y
	u.y = -0x9600
	u.target = cruise_target
	u.top = 0
	u.speed = 0x190
	_shape(u, 0x1B8)
	u.life = 0x94C
	u.boost = -1
	u.state = 24
	u.dmg = 16
	u.heading = cruise_heading
	u.pitch = 0
	_set_axes(u)
	cruise_timer = 0x870
	if cruise_left <= 0:
		cruise_timer = cruise_next
	c._say("cruise missile launched at a base")
	Game.message(1, 0x4D33, 0x14)  # 0x1907C: "CRUISE MISSILE DETECTED"


## Random word mixed with itself rotated (0x18F98).
func _mixed_rand() -> int:
	var r := c._rand()
	var ror := ((r >> 5) | (r << 11)) & 0xFFFF
	return r ^ ror


## The raids (0x1918C) and the cruise missiles (0x18FDA) walk the list at
## 0x113052 (WorldMap.repair_list: control towers, factories, mines and
## complexes, one an entry per cell) with one cursor, 0x1942E: the entry's
## structure, then on to the next, back to the start past the end (0x2239C).
## A destroyed structure's class word is negative, so the unsigned class
## tests pass it over.
func _next_listed() -> WorldMap.Structure:
	var list := _map.repair_list()
	if list.is_empty():
		return null
	list_cursor %= list.size()
	var st: WorldMap.Structure = list[list_cursor][0]
	list_cursor = (list_cursor + 1) % list.size()
	return st


# --- Spawns ----------------------------------------------------------------------

## Enemy structure classes 32-39 (handler table 0x186B4).
func structure_spawn(st: WorldMap.Structure, t: Combat.Body) -> void:
	var cls := st.cls
	if cls in [35, 37, 38, 39] and t.state >= 7:  # 0x19E34: ground targets only
		return
	if cls == 36:
		return  # 0x19A84 sets a flag at 0xB1 (not read)
	var u := _free_unit()
	if u == null:
		return
	match cls:
		32:
			_air(u, st, t, "air_bolt", -0x120, 0x7F5, 0xA28)
		33:
			_air(u, st, t, "air_missile", -0x128, 0x6D2, 0xA28)
		34:
			if t.state >= 3:
				_air(u, st, t, "air_bolt", -0x128, 0x65D, 0x9C4)
			else:
				_air(u, st, t, "air_bomb", -0x120, 0x48C, 0x8FC)
		35:
			_patrol(u, st, t)
		37:
			_tank(u, st, t, "tank_shells")
		38:
			_tank(u, st, t, "tank_bolt")
		39:
			_tank(u, st, t, "tank_missile")
	c._say("enemy %s launched" % _kind_name(u))


func _kind_name(u: Combat.Body) -> String:
	match u.state:
		14, 15:
			return "hover craft"
		16, 17:
			return "tank"
		18, 19, 20:
			return "patrol"
		24, 25:
			return "cruise missile"
	return "aircraft"


func _free_unit() -> Combat.Body:
	for u in c.units:
		if not u.active:
			return u
	return null


func _reset(u: Combat.Body) -> void:
	u.active = true
	u.player = false
	u.vel = Vector3i.ZERO
	u.speed = 0
	u.pitch = 0
	u.heading = 0
	u.roll = 0
	u.hp = 0
	u.reload = 0
	u.behind = false
	u.sx = 0
	u.aim_h = 0xFFFF
	u.aim_p = 0xFFFF
	u.dist = 0
	u.wp_i = 0
	u.bob_i = 0
	u.plan = []
	u.plan_i = 0
	u.weapon = -1
	u.ammo = 0


func _kit(u: Combat.Body, name: String) -> void:
	var k: Array = KIT[name]
	u.period = k[0]
	u.shot_shape = k[1]
	u.ammo = k[2]
	u.weapon = k[3]
	u.period2 = k[4]
	u.shape2 = k[5]
	u.ammo2 = k[6]
	u.weapon2 = k[7]


func _shape(u: Combat.Body, type_offset: int) -> int:
	u.shape_off = type_offset
	var id := _map.shape_for_type(type_offset)
	if id < 0:
		u.size = 0x200
		return 0
	u.size = _exe.s32(_shapes[id].addr + 0x1A)
	return _exe.s32(_shapes[id].addr + 0x22)


func _set_axes(u: Combat.Body) -> void:
	var a: Array = c._axes(u.pitch, u.heading, u.roll)
	u.right = a[0]
	u.down = a[1]
	u.fwd = a[2]


## 0x1955A + 0x19570: aircraft that climb from `home` (state 22).
func _air(u: Combat.Body, home: WorldMap.Structure, t, kit: String, shape: int, speed: int,
		life: int) -> void:
	_reset(u)
	u.x = home.x
	u.z = home.z
	_air_at(u, home, t, kit, shape, speed, life, 0)
	u.state = 22


## 0x19570 with the position already set and base height y0.
func _air_at(u: Combat.Body, home: WorldMap.Structure, t, kit: String, shape: int, speed: int,
		life: int, y0: int) -> void:
	var x := u.x
	var z := u.z
	_reset(u)
	u.x = x
	u.z = z
	_kit(u, kit)
	u.life = life
	u.hp = 9
	u.c90 = 100
	u.y = y0 - _shape(u, shape)
	var top := speed + (c._rand() & 0x1FF)
	u.speed_max = top
	u.speed = top
	u.want = top
	u.reload = u.period
	u.home = home
	u.target = t
	var r := c._rand()
	u.c94 = (r & 0x3C) + 0x28
	u.vel = Vector3i(0, 100, 0)
	u.heading = (r << 7) & 0x7FE
	_set_axes(u)


## 0x1A07C / 0x1A096: hover craft (state 15, or 14 for raids).
func _hover(u: Combat.Body, home: WorldMap.Structure, t, kit: String, speed: int, life: int, y0: int,
		at_home: bool) -> void:
	var x := home.x if at_home else u.x
	var z := home.z if at_home else u.z
	_reset(u)
	u.x = x
	u.z = z
	_kit(u, kit)
	u.life = life
	u.state = 15
	u.hp = 5
	u.c90 = 100
	u.y = y0 - _shape(u, -0x150)
	u.speed_max = speed + (c._rand() & 0x1FF)
	u.want = 2000
	u.speed = 0
	u.reload = u.period
	u.home = home
	u.target = t
	_set_axes(u)


## 0x19E96: tanks (state 16), with the go-home script 0x13DF0.
func _tank(u: Combat.Body, home: WorldMap.Structure, t, kit: String) -> void:
	_reset(u)
	_kit(u, kit)
	home.spawns -= 1
	var h := _shape(u, -0x140)
	u.y = -(h >> 1)
	u.state = 16
	u.reload = 0
	u.x = home.x
	u.z = home.z
	u.home = home
	u.target = t
	u.want = (c._rand() & 0xFF) + 0x190
	u.life = (c._rand() & 0x1FF) + 0x320
	u.heading = c._rand() & 0x7FE
	u.plan = ["tank_home"]
	_set_axes(u)


## 0x18C58: patrols from class-35 structures (state 18, script 0x13DE0).
func _patrol(u: Combat.Body, st: WorldMap.Structure, t: Combat.Body) -> void:
	_reset(u)
	_kit(u, "patrol_bomb" if t.state >= 3 else "patrol_drop")
	st.spawns -= 1
	_shape(u, -0x138)
	u.state = 18
	u.x = st.x
	u.y = st.y
	u.z = st.z
	u.home = st
	u.target = t
	u.speed_max = 200
	u.speed_min = -200
	u.wps = HOME_PATROL
	u.plan = ["attack", "gohome", "patrol"]
	_set_axes(u)


# --- Unit states -------------------------------------------------------------------

func unit(u: Combat.Body) -> void:
	match u.state:
		14:
			_s14(u)
		15:
			_s15(u)
		16:
			_s16(u)
		17:
			_s17(u)
		18:
			_s18(u)
		19:
			_s19(u)
		20:
			_s20(u)
		21:
			_s21(u)
		22:
			_s22(u)
		23:
			_s23(u)
		24, 25:
			_cruise(u)
		_:
			u.active = false


## Target still worth attacking: a live player vehicle (state < 14) or an
## intact structure of class 0-13 ("cmpi.w #$E,(a5) / bcc").
func _target_ok(t) -> bool:
	if t is Combat.Body:
		return t.active and t.state < 14 and not (t.player and t.destroyed)
	if t is WorldMap.Structure:
		return not t.dead and t.cls >= 0 and t.cls < 14
	return false


func _tvel(t) -> Vector3i:
	return t.vel if t is Combat.Body else Vector3i.ZERO


func _tspeed(t) -> int:
	return t.speed if t is Combat.Body else 0


## 0x14316: aim point led by the target's velocity for some weapons.
func _lead(u: Combat.Body, t) -> Vector3i:
	var off := Vector3i(t.x - u.x, t.y - u.y, t.z - u.z)
	if not t is Combat.Body or u.weapon < 0 or u.weapon >= Combat.LEAD_SHIFT.size():
		return off
	var shift: int = Combat.LEAD_SHIFT[u.weapon]
	if shift < 0:
		return off
	var v := _tvel(t)
	var d3 := Combat._maxabs(off) >> shift
	var d0 := Combat._maxabs(off + v * d3) >> shift
	if d3 > d0:
		d3 = d0 + ((d3 - d0) >> 1)
	else:
		d3 = d3 + ((d0 - d3) >> 1)
	return off + v * d3


## World offset in the unit's axes, scaled like 0x78F0 (largest part under
## 0x4000), plus the real forward distance (the game's d2 << d7).
func _local(u: Combat.Body, off: Vector3i) -> Array:
	var f := Vector3(off)
	var real := Vector3(f.dot(u.right), f.dot(u.down), f.dot(u.fwd))
	return [Combat._local_axes(u.right, u.down, u.fwd, off), real]


## Halve `f` first, then compare (the dbgt loops at 0x14818 / 0x144E4), from n.
static func _halve_first(a: int, f: int, n: int) -> int:
	var d := n
	while true:
		f >>= 1
		if a > f:
			return d
		d -= 1
		if d < 0:
			return -1
	return -1


## Compare first, then halve (0x14A6C), from n.
static func _compare_first(a: int, f: int, n: int) -> int:
	var d := n
	f &= 0xFFFF
	while a <= f:
		d -= 1
		if d < 0:
			return -1
		f >>= 1
	return d


# Aircraft ------------------------------------------------------------------------

## State 22 (0x148B8): climb at 100 per frame for +$94 frames, then attack.
func _s22(u: Combat.Body) -> void:
	u.c94 -= 1
	if u.c94 < 0:
		u.state = 21
		_s21(u)
		return
	u.y -= u.vel.y


## State 21 (0x146B4): attack the target; damaged, short of time or rounds,
## or with a target gone, go home (state 23).
func _s21(u: Combat.Body) -> void:
	if u.hp != 9:
		u.state = 23
		_s23(u)
		return
	u.life -= 1
	var t = u.target
	if u.life < 500 or u.ammo == 0 or not _target_ok(t) \
			or ((u.weapon == 0 or u.weapon == 2) and t.y <= -3000):
		u.state = 23
		_s23(u)
		return
	_mark(t)
	var l := _local(u, _lead(u, t))
	var s: Vector3i = l[0]
	u.aim_h = 0xFFFF
	if s.z < 0:
		if not u.behind:
			u.c0 = (c._rand() & 0x3F) + 0x80  # keep going for a while before turning back
		u.behind = true
		u.heading = Combat._word(u.heading + (u.roll >> 3))
		u.c0 -= 1
		var d4 := 0
		if u.c0 < 0:
			d4 = -0x100 if s.x >= 0 else 0x100
		_attitude(u, d4, -2, false)
		if _air_move(u, t):
			return
	else:
		u.behind = false
		u.dist = int(l[1].z) >> 2
		_air_steer(u, s)
		if _air_move(u, t):
			return
		u.reload -= c.rate_turret
		if u.reload < 0:
			_fire(u, true)


## State 23 (0x14178): head home; vanish within 7000 units of it. Undamaged
## and armed, it looks for something to attack now and then (0x140BA).
func _s23(u: Combat.Body) -> void:
	u.life -= 1
	if u.life < 0:
		c._destroy_unit(u)  # 0x17A54: falls
		return
	if u.hp != 9:
		u.c90 -= 1
		if u.c90 < 0:
			u.c90 = u.hp
			c.add_puff(u.x, u.y, u.z, 0xC8, Combat.SMOKE_GREY)  # 0x1419E: a damaged one smokes
	elif u.life >= 500 and u.ammo != 0:
		u.c90 -= 1
		if u.c90 < 0:
			_search(u, 21)
			u.c90 = (c._rand() & 0x20) + 0x10
	var home := u.home
	var l := _local(u, Vector3i(home.x - u.x, home.y - u.y, home.z - u.z))
	var s: Vector3i = l[0]
	if s.z < 0:
		u.heading = Combat._word(u.heading + (u.roll >> 3))
		_attitude(u, -0x100 if s.x >= 0 else 0x100, 0, false)
	else:
		if u.x >= home.x - 7000 and u.x <= home.x + 7000 and u.z > home.z - 7000 and u.z <= home.z + 7000:
			u.active = false
			return
		_air_steer(u, s)
	var limit := Combat._word(((u.hp - 9) << 8) + u.speed_max)
	if u.speed >= limit:
		if u.speed >= 0x246:
			u.speed -= 50
	elif u.speed <= u.speed_max:
		u.speed += 50
	_air_go(u)


## 0x14810: bank toward the target (table by how far off the nose it is) and
## pitch toward it, both within limits, then ease the attitude.
func _air_steer(u: Combat.Body, s: Vector3i) -> void:
	var d4 := _halve_first(absi(s.x), s.z, 6)
	var d1 := s.y
	if d4 >= 0:
		d1 >>= (d4 >> 2)
	var t: int = AIR_TURN[d4 + 1]
	u.aim_h = t
	if t != 0:
		if s.x >= 0:
			t = -t
		u.heading = Combat._word(u.heading + (u.roll >> 3))
	var d5 := _halve_first(absi(d1), s.z, 6)
	var tp: int = AIR_TURN[d5 + 1]
	u.aim_p = tp
	if d1 < 0:
		tp = -tp
	var p := u.pitch + tp
	if p < -0x80:
		_attitude(u, t, -0x80, true)
	else:
		_attitude(u, t, mini(p, 0x80), false)


## 0x14880..0x148B2: pull up when below 3200 units, ease roll and pitch by an
## eighth toward the wanted values, rebuild the matrix.
func _attitude(u: Combat.Body, roll_want: int, pitch_want: int, skip_low: bool) -> void:
	if not skip_low and u.y > -3200:
		pitch_want = -0x80
	u.roll = Combat._word(u.roll + ((roll_want - u.roll) >> 3))
	u.pitch = Combat._word(u.pitch + ((pitch_want - u.pitch) >> 3))
	_set_axes(u)


## 0x147AA: match the target's speed (not below 0x48C, not above the top
## speed), then move. Returns true when it has hit the ground (0x15FF8).
func _air_move(u: Combat.Body, t) -> bool:
	var d0 := _tspeed(t) if t is Combat.Body else 0
	if u.speed >= d0:
		if u.speed >= 0x48C:
			u.speed -= 50
	elif u.speed <= u.speed_max:
		u.speed += 50
	return _air_go(u)


func _air_go(u: Combat.Body) -> bool:
	u.vel = Combat._along(u.fwd, u.speed)
	u.x += u.vel.x
	u.y += u.vel.y
	u.z += u.vel.z
	if u.y >= 0:
		c._crash_unit(u)
		return true
	return false


## 0x140BA: something to attack within +-256000: the first structure listed in
## the unit's cell if it is the player's and inside, else the first of the six
## player records (state < 0x1E, not cloaked) inside; one too high for a bomb
## (weapons 0 and 2, 3000 up) is passed over for the next.
func _search(u: Combat.Body, new_state: int) -> bool:
	var x0 := u.x - 0x3E800
	var z0 := u.z - 0x3E800
	var w := 0x7D000
	var cell := (u.x >> 19) * _map.height + (u.z >> 19)
	for st in _map.structures_in(cell):
		if st.health >= 0 and not st.dead and st.cls >= 0 and st.cls <= 15 \
				and st.x - x0 >= 0 and st.x - x0 < w and st.z - z0 >= 0 and st.z - z0 < w:
			u.target = st
			u.state = new_state
			return true
		break
	for i in PLAYER_SLOTS:
		var p := _slot(i)
		if not p.active or p.destroyed or p.cloaked or p.state >= 0x1E:
			continue
		if p.x - x0 < 0 or p.x - x0 >= w or p.z - z0 < 0 or p.z - z0 >= w:
			continue
		if (u.weapon == 0 or u.weapon == 2) and p.y <= -3000:
			continue
		u.target = p
		u.state = new_state
		return true
	return false


func _mark(t) -> void:
	if t is Combat.Body:
		t.targeted = true


# Hover craft ----------------------------------------------------------------------

## State 14 (0x143EC): travel to `home`; vanish there (and give the spawn back).
func _s14(u: Combat.Body) -> void:
	u.life -= 1
	if u.life < 0:
		c._destroy_unit(u)  # 0x17A14: falls
		return
	if u.hp != 5:
		u.c90 -= 1
		if u.c90 < 0:
			u.c90 = u.hp
			c.add_puff(u.x, u.y, u.z, 0xC8, Combat.SMOKE_GREY)  # 0x14412: a damaged one smokes
	elif u.life >= 500 and u.ammo != 0:
		u.c90 -= 1
		if u.c90 < 0:
			_search(u, 15)
			u.c90 = (c._rand() & 0x20) + 0x10
	var home := u.home
	_set_axes(u)
	var off := Vector3i(home.x - u.x, home.y - u.y, home.z - u.z)
	if maxi(absi(off.x), absi(off.z)) <= 0x3200:
		home.spawns += 1
		u.active = false
		return
	_hover_move(u, off, u.speed_max >> 1)


## State 15 (0x145FE): attack; back to state 14 when damaged, short of time or
## rounds, or the target is gone.
func _s15(u: Combat.Body) -> void:
	var t = u.target
	if u.hp != 5:
		_back_to_14(u)
		return
	u.life -= 1
	if u.life < 500 or u.ammo == 0 or not _target_ok(t):
		_back_to_14(u)
		return
	_mark(t)
	_set_axes(u)
	var off := _lead(u, t)
	var d5 := maxi(absi(off.x), absi(off.z))
	var want := 0
	if t is Combat.Body:
		want = mini(absi(t.speed), u.speed_max)
	if d5 < 0x3200:
		want -= 300
	elif d5 > 0xFA00:
		want = u.speed_max
	_hover_move(u, off, want)
	u.reload -= c.rate_turret
	if u.reload < 0:
		_fire(u, true)


func _back_to_14(u: Combat.Body) -> void:
	u.state = 14
	u.c90 = 10
	_s14(u)


## 0x144A6..0x145EA: speed toward `want` by 100, nose down by speed / 32, bank
## and turn toward the offset, climb or sink toward it (at most 800 a frame,
## never below 1000 units up), move along the heading.
func _hover_move(u: Combat.Body, off: Vector3i, want: int) -> void:
	var d5 := u.speed
	if d5 > want:
		d5 = maxi(d5 - 100, want)
	else:
		d5 = mini(d5 + 100, want)
	u.speed = d5
	u.pitch = d5 >> 5
	var l := _local(u, off)
	var s: Vector3i = l[0]
	var d4 := _halve_first(absi(s.x), s.z, 6)
	var t: int = AIR_TURN[d4 + 1]
	u.aim_h = t
	if t != 0:
		if s.x >= 0:
			t = -t
		u.heading = Combat._word(u.heading + (u.roll >> 3))
	u.roll = Combat._word(u.roll + ((t - u.roll) >> 3))
	u.aim_p = AIR_TURN[_halve_first(absi(s.y), s.z, 6) + 1]
	u.dist = int(l[1].z) >> 2  # d3 << d7: a quarter of the real distance
	var dy := int(l[1].y) >> 3  # (d1 << (d7 + 2)) >> 3: an eighth of the real offset
	if dy == 0:
		dy = 1
	dy = clampi(dy, -800, 800)
	u.y = mini(u.y + dy, -1000)
	var h := u.heading & 0x7FE
	var sh := _exe.s16(SIN_TABLE + h)
	var ch := _exe.s16(COS_TABLE + h)
	u.vel = Vector3i(Combat._m(-sh, u.speed), 0, Combat._m(ch, u.speed))
	u.x += u.vel.x
	u.z += u.vel.z
	_set_axes(u)


# Tanks ------------------------------------------------------------------------------

## State 16 (0x1499E): close in to 40000, turn to face the target and fire
## when lined up; when its time runs low, the script sends it home.
func _s16(u: Combat.Body) -> void:
	u.life -= 1
	if u.life <= 200:
		_script_next(u)
		return
	var t = u.target
	_mark(t)
	var want := 0 if absi(t.x - u.x) <= 40000 and absi(t.z - u.z) <= 40000 else 0x190
	if u.speed > want:
		u.speed = maxi(u.speed - 60, want)
	elif u.speed < want:
		u.speed = mini(u.speed + 30, want)
	var v := Combat._along(u.fwd, u.speed)
	u.vel = Vector3i(v.x, 0, v.z)
	u.x += v.x
	u.z += v.z
	if not _target_ok(t) or u.ammo == 0:
		_script_next(u)
		return
	var s: Vector3i = _local(u, Vector3i(t.x - u.x, t.y - u.y, t.z - u.z))[0]
	var d4 := 10
	if s.z >= 0:
		d4 = _compare_first(absi(s.x), s.z, 10)
	var turn: int = TANK_TURN[d4 + 1]
	if turn == 0:
		u.reload -= c.rate_turret
		if u.reload < 0:
			u.dist = 0
			_fire(u, false)
		return
	u.heading = Combat._word(u.heading + (-turn if s.x >= 0 else turn))
	_set_axes(u)


## State 17 (0x148CC): drive home at 400; vanish within 2000 (giving the spawn
## back). If time runs out first, the tank is wrecked.
func _s17(u: Combat.Body) -> void:
	u.life -= 1
	if u.life < 0:
		c._destroy_unit(u)
		return
	var home := u.home
	if absi(home.x - u.x) <= 0x7D0 and absi(home.z - u.z) <= 0x7D0:
		u.active = false
		home.spawns += 1
		return
	var s: Vector3i = _local(u, Vector3i(home.x - u.x, 0, home.z - u.z))[0]
	var f8 := s.z >> 3
	if s.x > f8 or s.x <= -f8:
		u.heading = Combat._word(u.heading + (-14 if s.x >= 0 else 14))
		_set_axes(u)
	var v := Combat._along(u.fwd, 0x190)
	u.vel = Vector3i(v.x, 0, v.z)
	u.x += v.x
	u.z += v.z


# Patrols ---------------------------------------------------------------------------

## The behaviour script (+$A4, run by 0x13DCC): the next step.
func _script_next(u: Combat.Body, found = null) -> void:
	if u.plan.is_empty():
		u.active = false
		return
	var step: String = u.plan[u.plan_i % u.plan.size()]
	u.plan_i += 1
	match step:
		"tank_home":  # 0x13E46
			u.state = 17
			u.c90 = 10
			u.want = 800
		"attack":  # 0x13E28
			u.state = 19
			u.speed_min = -200
			u.speed_max = 200
			if found != null:
				u.target = found
			u.wps = ATTACK_SQUARE
			u.wp_i = 0
		"gohome":  # 0x13DF4
			u.state = 20
			u.speed_min = -300
			u.speed_max = 300
			u.wps = HOME_PATROL
			u.wp_i = 0
		"patrol":  # 0x13E0E
			u.state = 18
			u.speed_min = -200
			u.speed_max = 200
			u.wps = HOME_PATROL
			u.wp_i = 0


## State 18 (0x13EBA): patrol round home while one of the six player records
## is in the structure's box; attack the first that comes within 15000. The
## flag 0x13EB8 is cleared on each call: with nobody in the box the patrol
## goes home (gives its spawn back).
func _s18(u: Combat.Body) -> void:
	var home := u.home
	patrol_seen = false
	for i in PLAYER_SLOTS:
		var p := _slot(i)
		if not p.active or p.destroyed or p.state >= 14 or p.cloaked:
			continue
		if p.x < home.box[0] or p.x > home.box[1] or p.z < home.box[2] or p.z > home.box[3]:
			continue
		patrol_seen = true
		if absi(p.x - u.x) <= 15000 and absi(p.z - u.z) <= 15000:
			_script_next(u, p)
			return
	if not patrol_seen:
		u.active = false
		home.spawns += 1
		return
	_kin_move(u, home.x, home.z)


## State 19 (0x13E58): figure-of-eight runs over the target, firing.
func _s19(u: Combat.Body) -> void:
	var t = u.target
	if not _target_ok(t) or ((u.weapon == 0 or u.weapon == 2) and t.y <= -3000):
		_script_next(u)
		return
	_mark(t)
	_kin_move(u, t.x, t.z)
	u.reload -= c.rate_turret
	if u.reload < 0:
		u.dist = 0
		_fire(u, true)


## State 20 (0x13EAA): back to the first patrol point, then patrol.
func _s20(u: Combat.Body) -> void:
	if _kin_move(u, u.home.x, u.home.z):
		_script_next(u)


## 0x13F78..0x140B6: bob (0x1401C), x and z speeds nudged by 8 toward the
## waypoint within +$9E..+$9C (0x1406A); true when within 0x3200 of it.
func _kin_move(u: Combat.Body, bx: int, bz: int) -> bool:
	var wp: Vector2i = u.wps[u.wp_i % u.wps.size()]
	var wx := bx + wp.x
	var wz := bz + wp.y
	u.y += BOB[u.bob_i % BOB.size()]
	u.bob_i += 1
	if wx >= u.x:
		if u.sx < u.speed_max:
			u.sx += 8
	elif u.sx > u.speed_min:
		u.sx -= 8
	u.x += u.sx
	if wz >= u.z:
		if u.speed < u.speed_max:
			u.speed += 8
	elif u.speed > u.speed_min:
		u.speed -= 8
	u.z += u.speed
	u.vel = Vector3i(u.sx, 0, u.speed)
	if absi(u.x - wx) <= 0x3200 and absi(u.z - wz) <= 0x3200:
		u.wp_i += 1
		return true
	return false


# Cruise missiles ----------------------------------------------------------------------

## State 24 (0x1A8F4): fly level toward the target structure; within 640000
## become a homing missile (state 25, 0x1A7CE) that also steers in pitch.
func _cruise(u: Combat.Body) -> void:
	u.life -= 1
	if u.life < 0:
		c._destroy_unit(u)
		return
	var t = u.target
	if not t is WorldMap.Structure or t.dead:
		if u.state == 25:
			c._unit_burst(u, false)
			return
	var off := Vector3i(t.x - u.x, t.y - u.y, t.z - u.z)
	if u.state == 24 and Combat._maxabs(off) < 0x9C400:
		u.state = 25
	var s: Vector3i = _local(u, off)[0]
	var dh: int = Combat.MISSILE_TURN[Combat._doublings(absi(s.x), s.z, 9) + 1]
	var dp := 0
	if u.state == 25:
		dp = Combat.MISSILE_TURN[Combat._doublings(absi(s.y), absi(s.z), 9) + 1]
	if dh != 0 or dp != 0:
		if s.x < 0:
			dh = -dh
		if s.y < 0:
			dp = -dp
		if u.y >= -150:
			dp = -1
		u.heading = Combat._word(u.heading - dh)
		u.pitch = Combat._word(u.pitch + dp)
		_set_axes(u)
	var cruise := u.top + 0x6A4
	u.speed += -50 if u.speed > cruise else 50
	# 0x1A8CE: states 24 and 25 run into the homing missile's tail (0x1A854):
	# its trail, a puff every frame before the move.
	c.add_puff(u.x, u.y, u.z, 0x64, Combat.TRAIL_MISSILE)
	var v := Combat._along(u.fwd, u.speed)
	u.vel = v
	u.x += v.x
	u.y += v.y
	u.z += v.z
	if u.y >= 0:
		c._unit_burst(u, true)


# Unit weapons (0x1A3C6..0x1A7CC, 0x1AE38..0x1AEF4, 0x1B17A, 0x1B612) ----------------

## 0x1A41C (gated) / 0x1A408 (not): fire the unit's weapon at its target.
func _fire(u: Combat.Body, gated: bool) -> void:
	var w := u.weapon
	if w < 0 or w >= RANGE.size():
		u.reload = u.period
		return
	if gated and w >= 3:
		var g: int = GATE[w]
		if g < (u.aim_h & 0xFFFF) or g < (u.aim_p & 0xFFFF):
			return
	u.reload = u.period
	if u.ammo == 0:
		return
	if u.dist >= RANGE[w]:
		return
	var s := c._free(Combat.PLAYER_POOL, Combat.ENEMY_POOL, false)
	if s == null:
		return
	var t = u.target
	s.shape_off = u.shot_shape
	s.owner = u.home if w >= 7 else u
	match w:
		0:  # 0x1A56E: bomb when within 1500 of the target on x and z
			if absi(u.x - t.x) > 0x5DC or absi(u.z - t.z) > 0x5DC:
				s.state = -1
				return
			_drop(u, s, 8)
		2:  # 0x1A508: bomb where it would land within 6400 of the target
			var fall := int(float(u.y) / -300.0)
			var px := u.x + u.vel.x * fall
			var pz := u.z + u.vel.z * fall
			if absi(px - t.x) > 0x1900 or absi(pz - t.z) > 0x1900:
				s.state = -1
				return
			_copy(s, u)
			_drop(u, s, 10)
		1:  # 0x1B17A: only when exactly in line with the target on x and z
			if u.x != t.x or u.z != t.z:
				s.state = -1
				return
			s.state = -1
		3, 9:  # rockets (0x1A714 / 0x1A6FA -> 0x1B612)
			_spend(u)
			s.boost = 8
			_at(s, u)
			s.life = 0xFA
			s.dmg = 4
			s.speed = u.speed
			s.top = maxi(u.speed + 0x384, 0x3E8)
			s.state = Combat.S_ROCKET
			_copy(s, u)
		4, 8:  # bolts (0x1A768 / 0x1A74E -> 0x1A77A, 0x1AFE4)
			var back := Combat._along(u.fwd, -(c._rand() & 0xFFF))
			s.x = u.x + back.x
			s.y = u.y + back.y
			s.z = u.z + back.z
			s.dmg = 1
			s.life = 100
			s.state = Combat.S_BOLT
			s.vel = Combat._along(u.fwd, 0xFA0 + u.speed)
			_copy(s, u)
		5, 7:  # homing missile (0x1AE52 / 0x1AE38 -> 0x1AE64)
			_spend(u)
			s.top = 0
			s.target = t
			s.life = 800
			s.boost = 8
			s.state = Combat.S_MISSILE
			s.dmg = 6
			_at(s, u)
			s.speed = u.speed
			_copy(s, u)
		6, 10:  # shells (0x1A604 / 0x1A5EA -> 0x1A612, 0x1AF3E)
			var l := _local(u, Vector3i(t.x - u.x, t.y - u.y, t.z - u.z))
			var d := int(l[1].z)
			if d < 0 or d >= 0x38000:
				s.state = -1
				return
			_spend(u)
			u.gun = -_exe.u8(ELEVATION + (d >> 11)) - 7
			_at(s, u)
			s.dmg = 4
			s.state = Combat.S_SHELL
			s.life = 1000
			c._set_axes(s, u.gun, u.heading)
			var barrel := Combat._along(s.fwd, 0x226)
			s.x += barrel.x
			s.y += barrel.y
			s.z += barrel.z
			s.vel = Combat._to_world(s, Vector3i((c._rand() & 15) - 8, (c._rand() & 15) - 8, 1500))
		_:
			s.state = -1


## 0x1A5B4: a bomb with the unit's position and velocity.
func _drop(u: Combat.Body, s: Combat.Shot, dmg: int) -> void:
	s.dmg = dmg
	s.state = Combat.S_BOMB
	_at(s, u)
	s.vel = u.vel
	_spend(u)


func _at(s: Combat.Shot, u: Combat.Body) -> void:
	s.x = u.x
	s.y = u.y
	s.z = u.z


func _copy(s: Combat.Shot, u: Combat.Body) -> void:
	s.right = u.right
	s.down = u.down
	s.fwd = u.fwd
	s.pitch = u.pitch
	s.heading = u.heading


## 0x1A3C6: use a round; when the last is gone, change to the second weapon.
func _spend(u: Combat.Body) -> void:
	if u.ammo < 0:
		return
	u.ammo -= 1
	if u.ammo == 0:
		u.weapon = u.weapon2
		u.ammo = u.ammo2
		u.period = u.period2
		u.reload = u.period2
		u.shot_shape = u.shape2
