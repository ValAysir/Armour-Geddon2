extends SceneTree
## Test helper: the computer's units, one kind at a time, against a parked
## Seeker (shields on), then the directors left to run on their own.

var scene: Node
var combat: Combat
var enemy: Enemy


func _init() -> void:
	scene = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	combat = scene.combat
	enemy = combat.enemy
	print("difficulty step %d, fire rate %d" % [combat.director_step, combat.rate_turret])
	for kind in 8:
		_wave(kind, 1, "Seeker")
	for kind in [0, 1, 3]:
		_wave(kind, 6, "fighter")
	for cls in [32, 33, 35, 37, 38, 39]:
		_structure(cls)
	for kind in 4:
		_raid(kind)
	_cruise()
	_free_run()
	quit()


## A quiet spot (no defences in the cell) to park the player.
func _quiet_spot() -> Vector2i:
	for cx in range(4, scene.map.width - 4):
		for cz in range(4, scene.map.height - 4):
			var cell: int = cx * scene.map.height + cz
			var busy := false
			for st in scene.map.structures:
				if st.cell == cell and st.cls >= 30:
					busy = true
					break
			if not busy and not scene.map.structure_cells.has(cell):
				return Vector2i((cx << 19) + 0x40000, (cz << 19) + 0x40000)
	return Vector2i(0x1000000, 0x1000000)


func _player(design: int, at: Vector2i) -> void:
	if not scene.driving:
		scene._toggle_drive()
	if design < 5:
		scene.plane = null
		scene._new_vehicle(design, at.x, at.y, 0)
	else:
		scene._new_plane(design, at.x, at.y, 0)
		var a: Aircraft = scene.plane
		a.y = -40000
		a._v = [0, 0, 1600 << 16]
		a.on_ground = false
		a.speed = Aircraft.MAX_THROTTLE
		a.throttle = Aircraft.MAX_THROTTLE
	enemy.enabled = false
	for u in combat.units:
		u.active = false
	_step()
	combat.player.power = Combat.POWER_MAX
	combat.player.shields = Combat.SHIELD_MAX


func _step(fire := false) -> void:
	if scene.plane != null:
		var a: Aircraft = scene.plane
		if a.target == 0:
			a.set_target(a.x, a.z + 0x200000)
		a.tick(0, 0, 0, 0)
		combat.sync_air(a)
	else:
		scene.vehicle.tick(0, 0)
		combat.sync_ground(scene.vehicle)
	combat.tick(fire, false)


## Follow one unit until it is gone or `frames` pass.
func _follow(u: Combat.Body, frames: int) -> String:
	var states: Array = [u.state]
	var closest := 1 << 40
	var shots := 0
	var prev := []
	prev.resize(Combat.ALL_SHOTS)
	prev.fill(-1)
	var p := combat.player
	var hull0 := p.hull
	var shields_used := 0
	var lowest := 0
	var end := "still there"
	var f := 0
	for i in frames:
		var sh := p.shields
		_step()
		f = i
		shields_used += maxi(sh - p.shields, 0) if p.shields < sh and p.power == 0 else 0
		for k in range(Combat.PLAYER_POOL, Combat.PLAYER_POOL + Combat.ENEMY_POOL):
			var st: int = combat.shots[k].state
			if st >= 0 and st < Combat.LIVE_LIMIT and prev[k] != st and (prev[k] < 0 or prev[k] >= Combat.LIVE_LIMIT):
				shots += 1
			prev[k] = st
		if not u.active:
			end = "gone"
			break
		if u.state == Combat.S_WRECK:
			end = "wrecked"
		if states[-1] != u.state:
			states.append(u.state)
		closest = mini(closest, Combat._maxabs(Vector3i(u.x - p.x, u.y - p.y, u.z - p.z)))
		lowest = mini(lowest, u.y)
		if p.destroyed:
			end = "player destroyed"
			break
	return "states %s, closest %d m, highest %d m, %d shots, player damage %d%%, %s after %d frames" % [
		states, int(GameClock.metres(closest)), int(GameClock.metres(-lowest)), shots,
		(p.hull - hull0) * 100 / Combat.HULL_LIMIT, end, f + 1]


func _first_unit() -> Combat.Body:
	for u in combat.units:
		if u.active:
			return u
	return null


func _wave(kind: int, design: int, who: String) -> void:
	_player(design, _quiet_spot())
	enemy.wave_slot = 0
	enemy.wave_left = 1
	enemy.wave_kind = kind
	enemy.wave_timer = 0
	enemy.enabled = true
	enemy._wave_director()
	enemy.enabled = false
	var u := _first_unit()
	if u == null:
		print("wave %d vs %s: nothing spawned" % [kind, who])
		return
	var d := Combat._maxabs(Vector3i(u.x - combat.player.x, 0, u.z - combat.player.z))
	print("wave %d vs %s (%s, weapon %d, from %d m): %s" % [kind, who, enemy._kind_name(u), u.weapon,
		int(GameClock.metres(d)), _follow(u, 6000)])


func _structure(cls: int) -> void:
	var st: WorldMap.Structure = null
	for s in scene.map.structures:
		if s.cls == cls and s.trigger and not s.dead:
			st = s
			break
	if st == null:
		print("class %d: none on the map" % cls)
		return
	_player(1, Vector2i(st.x + 0x2000, st.z + 0x2000))
	var u: Combat.Body = null
	for i in 200:
		_step()
		u = _first_unit()
		if u != null and u.state != Combat.S_TURRET:
			break
		u = null
	if u == null:
		print("class %d: nothing came out (spawns %d)" % [cls, st.spawns])
		return
	print("class %d (%s, weapon %d): %s" % [cls, enemy._kind_name(u), u.weapon, _follow(u, 4000)])


func _raid(kind: int) -> void:
	var st: WorldMap.Structure = null
	for s in scene.map.structures:
		if s.cls >= 0 and s.cls <= 15 and s.cls != 5 and not s.dead:
			st = s
			break
	_player(1, _quiet_spot())
	enemy.raid_target = st
	enemy.raid_kind = kind
	enemy.raid_left = 0
	enemy.raid_offset = Vector2i(0, 0x80000 if kind < 2 else 0x100000)
	enemy.raid_timer = 0
	enemy.enabled = true
	enemy.raid_left = 1
	enemy._raid_director()
	enemy.enabled = false
	var u := _first_unit()
	if u == null:
		print("raid %d: nothing" % kind)
		return
	var closest := 1 << 40
	var states: Array = [u.state]
	var f := 0
	for i in 8000:
		_step()
		f = i
		if not u.active:
			break
		if states[-1] != u.state:
			states.append(u.state)
		closest = mini(closest, maxi(absi(u.x - st.x), absi(u.z - st.z)))
	print("raid %d on class %d: states %s, passed within %d m of it, %s after %d frames" % [
		kind, st.cls, states, int(GameClock.metres(closest)), "gone" if not u.active else "still there", f + 1])


func _cruise() -> void:
	var st: WorldMap.Structure = null
	var classes := {}
	for s in scene.map.structures:
		classes[s.cls] = classes.get(s.cls, 0) + 1
	print("structure classes on the map: ", classes)
	for s in scene.map.structures:
		if s.cls >= 0 and s.cls < 13 and s.health > 0 and not s.dead:
			st = s
			break
	_player(1, _quiet_spot())
	var h0 := st.health
	enemy.cruise_target = st
	enemy.cruise_offset = Vector2i(0, 0x400000)
	enemy.cruise_heading = 0x400
	enemy.cruise_left = 1
	enemy.cruise_timer = -1
	enemy.enabled = true
	enemy._cruise_director()
	enemy.enabled = false
	var u := _first_unit()
	if u == null:
		print("cruise: nothing launched")
		return
	var states: Array = [u.state]
	var f := 0
	var last := Vector3i.ZERO
	for i in 6000:
		_step()
		f = i
		if not u.active:
			break
		last = Vector3i(u.x - st.x, u.y, u.z - st.z)
		if states[-1] != u.state:
			states.append(u.state)
	print("cruise missile: states %s, ended %s after %d frames, last seen at %s from the target; health %d -> %d%s" % [
		states, "gone" if not u.active else "flying", f + 1, last, h0, st.health, " (destroyed)" if st.dead else ""])


## Everything on, Seeker parked without shields, 20 minutes of game time.
func _free_run() -> void:
	_player(1, _quiet_spot())
	combat.player.power = 0
	combat.player.shields = 0
	enemy.enabled = true
	combat.events.clear()
	var seen := {}
	var hits := 0
	var hull0 := combat.player.hull
	for i in 12000:
		_step()
		for e in combat.events:
			seen[e] = seen.get(e, 0) + 1
		combat.events.clear()
		if combat.player.destroyed:
			print("free run: player destroyed at frame %d" % i)
			break
	print("free run, 20 min: events %s; player damage %d%%" % [seen, (combat.player.hull - hull0) * 100 / Combat.HULL_LIMIT])
