extends SceneTree
## Test helper: weapons, damage and the ground-defence turrets, by script.

var scene: Node
var combat: Combat


func _init() -> void:
	scene = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	combat = scene.combat
	combat.auto_lock = true  # the port's pick (the 3D view leaves it to T)
	var flak := _structure(30)
	var sam := _structure(31)
	var flak2 := _structure(30, [flak])
	var flak3 := _structure(30, [flak, flak2])
	var sam2 := _structure(31, [sam])
	var sam3 := _structure(31, [sam, sam2])
	print("structures: %d flak (class 30), %d missile (class 31)" % [_count(30), _count(31)])
	print("turret shape %d, flak shape %d, missile shape %d" % [scene.map.shape_for_type(Combat.TURRET_SHAPE),
		scene.map.shape_for_type(-0x68), scene.map.shape_for_type(-0x70)])
	_under_fire(flak, "flak")
	_under_fire(sam, "missiles")
	_shoot_back(flak2, 9, "laser", 0x10000)
	_shoot_back(flak3, 15, "shells", 0x30000)
	_missile_attack(sam2)
	_decoy_test(sam3)
	_bomb_test(flak)
	quit()


func _structure(cls: int, not_these: Array = []) -> WorldMap.Structure:
	for st in scene.map.structures:
		if st.cls == cls and st.trigger and st.health >= 0 and not st in not_these:
			return st
	return null


func _count(cls: int) -> int:
	var n := 0
	for st in scene.map.structures:
		if st.cls == cls:
			n += 1
	return n


func _heading_to(fx: int, fz: int, tx: int, tz: int) -> int:
	return roundi(atan2(-(tx - fx), tz - fz) / Aircraft.UNIT) & 0x7FF


## Put a Seeker up to `offset` from the structure in the same map cell (the
## game only counts down structures in the vehicle's own cell), facing it.
func _tank_near(st: WorldMap.Structure, offset: int) -> GroundVehicle:
	if not scene.driving:
		scene._toggle_drive()
	scene.plane = null
	var in_cell := st.x & 0x7FFFF
	var dx := mini(offset, in_cell - 0x100) if in_cell > 0x40000 else -mini(offset, 0x7FFFF - in_cell - 0x100)
	scene._new_vehicle(1, st.x - dx, st.z, 0)
	var v: GroundVehicle = scene.vehicle
	v.heading = _heading_to(v.x, v.z, st.x, st.z)
	return v


func _under_fire(st: WorldMap.Structure, what: String) -> void:
	var v := _tank_near(st, 0x40000)
	var p := combat.player
	var spawned := -1
	var fired := 0
	var first_hit := -1
	var prev := []
	prev.resize(Combat.ALL_SHOTS)
	prev.fill(-1)
	for i in 600:
		v.tick(0, 0)
		combat.sync_ground(v)
		var before := p.shields + p.hull * 7
		combat.tick(false, false)
		if spawned < 0 and _turret() != null:
			spawned = i
		for k in range(Combat.PLAYER_POOL, Combat.PLAYER_POOL + Combat.ENEMY_POOL):
			var st2: int = combat.shots[k].state
			if (st2 == Combat.S_BOLT or st2 == Combat.S_MISSILE) and prev[k] != st2:
				fired += 1
			prev[k] = st2
		if first_hit < 0 and p.hull > 0:
			first_hit = i
		if p.destroyed:
			break
	print("%s: turret up after %d frames, %d shots in %d frames, first damage frame %d, damage %d%% (%d), destroyed %s, events %s" % [
		what, spawned, fired, 600, first_hit, p.hull * 100 / Combat.HULL_LIMIT, p.hull,
		p.destroyed, combat.events])


func _turret() -> Combat.Body:
	for u in combat.units:
		if u.active and u.state == Combat.S_TURRET:
			return u
	return null


## Fire weapon design `design` at a defence structure until it (and its
## turret) is destroyed. Shells sweep the gun elevation while firing.
func _shoot_back(st: WorldMap.Structure, design: int, what: String, dist: int) -> void:
	var v := _tank_near(st, dist)
	var p := combat.player
	for k in p.slots.size():
		if p.slots[k][0] == design:
			p.sel = k
	p.power = Combat.POWER_MAX
	p.shields = Combat.SHIELD_MAX
	var fired := 0
	var done := -1
	var prev := []
	prev.resize(Combat.ALL_SHOTS)
	prev.fill(-1)
	for i in 1500:
		if design == 15:
			p.gun = -((i / 8) % 36) * 8
		_frame(v, true)
		for k in Combat.PLAYER_POOL:
			var s2: int = combat.shots[k].state
			if (s2 == Combat.S_BOLT or s2 == Combat.S_SHELL) and prev[k] != s2:
				fired += 1
			prev[k] = s2
		if st.dead:
			done = i
			break
		if p.destroyed:
			break
	print("%s from %d m: structure %s after %d shots, gun %d; tank damage %d%%%s" % [what,
		int(GameClock.metres(Vector2(st.x - v.x, st.z - v.z).length())),
		("destroyed at frame %d" % done) if done >= 0 else "still standing", fired, -p.gun,
		p.hull * 100 / Combat.HULL_LIMIT, " (tank destroyed)" if p.destroyed else ""])


func _frame(v: GroundVehicle, fire: bool) -> void:
	v.tick(0, 0)
	combat.sync_ground(v)
	combat.tick(fire, false)


func _fighter_over(st: WorldMap.Structure) -> Aircraft:
	if not scene.driving:
		scene._toggle_drive()
	scene._new_plane(6, st.x - 0x70000, st.z, 0)
	var a: Aircraft = scene.plane
	a.y = -60000
	a.heading = _heading_to(a.x, a.z, st.x, st.z)
	a._set_ground_axes()
	a._v = [0, 0, 1800 << 16]
	a.on_ground = false
	a.speed = Aircraft.MAX_THROTTLE
	a.throttle = Aircraft.MAX_THROTTLE
	return a


func _missile_attack(st: WorldMap.Structure) -> void:
	var a := _fighter_over(st)
	var p := combat.player
	for k in p.slots.size():
		if p.slots[k][1] == Combat.W.MISSILE:
			p.sel = k
	var locked := -1
	var killed := -1
	var launched := 0
	var left: int = p.slots[p.sel][2]
	for i in 900:
		a.set_target(st.x, st.z) if a.target == 0 else null
		a.tick(0, 0, 0, 0)
		combat.sync_air(a)
		combat.tick(true, false)
		if locked < 0 and p.lock != null:
			locked = i
		if killed < 0 and st.dead:
			killed = i
			break
		if p.destroyed or a.crashed != "":
			break
	launched = left - p.slots[p.sel][2]
	print("fighter missiles: lock at frame %d, %d launched, missile site %s; fighter damage %d%%" % [
		locked, launched, ("destroyed at frame %d" % killed) if killed >= 0 else "still up",
		p.hull * 100 / Combat.HULL_LIMIT])


## A missile turret fires at a fighter; one decoy should pull the missile off.
func _decoy_test(st: WorldMap.Structure) -> void:
	var a := _fighter_over(st)
	var p := combat.player
	var missile: Combat.Shot = null
	var decoyed := false
	var dropped := -1
	for i in 1200:
		a.set_target(st.x, st.z) if a.target == 0 else null
		a.tick(0, 0, 0, 0)
		combat.sync_air(a)
		var drop := false
		if missile == null:
			for k in range(Combat.PLAYER_POOL, Combat.PLAYER_POOL + Combat.ENEMY_POOL):
				if combat.shots[k].state == Combat.S_MISSILE:
					missile = combat.shots[k]
		elif absi(missile.x - p.x) < 0x10000 and absi(missile.z - p.z) < 0x10000 and i % 5 == 0 \
				and not decoyed:
			drop = true
			if dropped < 0:
				dropped = i
		combat.tick(false, drop)
		if missile != null and missile.target is Combat.Shot:
			decoyed = true
		if decoyed and missile.state != Combat.S_MISSILE:
			break
	print("decoy: missile seen %s, decoys from frame %d (%d used), missile took a decoy %s, fighter damage %d%%" % [
		missile != null, dropped, 25 - p.decoys, decoyed, p.hull * 100 / Combat.HULL_LIMIT])


## Bomber over the flak structure, bombs away; report where they land.
func _bomb_test(st: WorldMap.Structure) -> void:
	if not scene.driving:
		scene._toggle_drive()
	scene._new_plane(5, st.x, st.z - 0x30000, 0)
	var a: Aircraft = scene.plane
	a.y = -20000
	a._set_ground_axes()
	a._v = [0, 0, 1400 << 16]
	a.on_ground = false
	a.speed = Aircraft.MAX_THROTTLE
	var p := combat.player
	p.sel = 0
	var impacts := []
	for i in 400:
		a.tick(0, 0, 0, 0)
		combat.sync_air(a)
		combat.tick(i % 30 == 0, false)
		for k in Combat.PLAYER_POOL:
			var s := combat.shots[k]
			if s.state == Combat.S_BOOM_BOMB and s.shape_off == Combat.BOOMS[Combat.S_BOOM_BOMB][0]:
				impacts.append(Vector2i(s.x - st.x, s.z - st.z))
	print("bombs: %d of %d dropped; impacts relative to the structure %s; bomber damage %d%%" % [
		5 - p.slots[0][2], 5, impacts, p.hull * 100 / Combat.HULL_LIMIT])
