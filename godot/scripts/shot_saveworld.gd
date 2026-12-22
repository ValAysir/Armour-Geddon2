extends SceneTree
## Test: the 3D world in a save. Our vehicles' records (damage, system damage,
## shields, rounds), a bomber in the air, a computer tank after one of ours,
## a shot in flight, a turret on its structure, the wreck of a vehicle nobody
## drives, the directors' counters: saved through store_var (as on disk),
## loaded, and compared; then the world runs on from the load.

func _init() -> void:
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var c: Combat = Game.combat
	c.enemy.enabled = false
	for k in 3:
		var d := 5 if k == 2 else 1
		s.items[d].stock = maxi(s.items[d].stock, 1)
		s.items[d].stock -= 1
		s.place_vehicle(s.slots[k], d)
		s.slots[k].load[0] = [15, 20, 0] if d == 1 else s.slots[k].load[0]
	print("launch: %s %s %s" % [s.launch(s.slots[0], 0), s.launch(s.slots[1], 1), s.launch(s.slots[2], 2)])
	s.ride_up_all()  # off the lifts
	for i in 3:
		Game.world_pass()
	# Damage on record 0: a hit through the shields and some system damage.
	var b0: Combat.Body = c.players[0]
	b0.shields = 0
	c._hurt_player(b0, 0x300)
	c._system_hit(b0, 0)  # the engine
	c._system_hit(b0, 1 << 2)  # a leak
	b0.slots[0][2] = 7
	b0.power = 0x30
	# The bomber up in the air.
	var bm: Aircraft = s.slots[2].sim
	bm.y = -40000
	bm.on_ground = false
	bm.forward_speed = 900
	# A computer tank after record 1, and a shot of its in flight.
	var u: Combat.Body = c.enemy._free_unit()
	var home := WorldMap.Structure.new()
	home.cls = -1
	home.x = c.players[1].x + 0x3000
	home.z = c.players[1].z
	c.enemy._tank(u, home, c.players[1], "tank_bolt")
	u.x = c.players[1].x + 0x2000
	u.z = c.players[1].z
	var sh: Combat.Shot = c._free(Combat.PLAYER_POOL, Combat.ENEMY_POOL, false)
	sh.state = Combat.S_SHELL
	sh.owner = u
	sh.target = c.players[1]
	sh.x = u.x - 0x400
	sh.y = -300
	sh.z = u.z
	sh.vel = Vector3i(-200, 0, 0)
	sh.life = 30
	# A turret on a structure.
	var site: WorldMap.Structure = null
	for st in Game.map.structures:
		if st.cls == 30 and st.trigger and not st.dead:
			site = st
			break
	# Record 1... no: the bomber's slot is fine; destroy record 1's tank mid-wreck? Use a fourth tank.
	s.items[1].stock = maxi(s.items[1].stock, 1)
	s.items[1].stock -= 1
	s.place_vehicle(s.slots[3], 1)
	s.launch(s.slots[3], 0)
	s.ride_up_all()
	Game.world_pass()
	c._hurt_player(c.players[3], 0xFFFF)
	c._hurt_player(c.players[3], 0xFFFF)
	for i in 6:
		Game.world_pass()
	c._spawn_turret(site, c.players[0])
	var turret: Combat.Body = site.unit
	c.enemy.wave_timer = 1234
	c.enemy.wave_slot = 4
	var before := {
		"r0 hull": b0.hull, "r0 limit": b0.throttle_max, "r0 leak": b0.leak, "r0 rounds": b0.slots[0][2],
		"r0 power": b0.power, "bomber y": s.slots[2].sim.y, "bomber speed": s.slots[2].sim.forward_speed,
		"unit target": c.players.find(u.target), "unit x": u.x, "unit home x": u.home.x,
		"shot owner": c.units.find(sh.owner), "shot target": c.players.find(sh.target), "shot x": sh.x,
		"turret": c.units.find(turret), "turret home": turret.home.index if turret else -1, "turret active": turret.active,
		"wreck state": s.slots[3].wreck.state if s.slots[3].wreck else -1, "wreck y": s.slots[3].wreck.y if s.slots[3].wreck else 0,
		"r3 destroyed": c.players[3].destroyed, "wave timer": c.enemy.wave_timer, "wave slot": c.enemy.wave_slot,
		"tank 1 x": s.slots[1].sim.x,
	}
	var unit_i := c.units.find(u)
	var shot_i := c.shots.find(sh)
	var turret_i := c.units.find(turret)
	# Save as on disk, load.
	var bytes := var_to_bytes(s.save_state())
	var d: Dictionary = bytes_to_var(bytes)
	print("save: %d bytes, world part %s" % [bytes.size(), d.get("world") != null])
	# The same 200 passes without a save, for comparison.
	var heights := []
	for i in 200:
		Game.world_pass()
		if i % 50 == 49:
			heights.append(-s.slots[2].sim.y if s.slots[2].sim else 0)  # 0: it has crashed (a failed landing wrecks it)
	print("without a save: bomber height every 50 passes %s, wreck slot empty %s" % [str(heights), not s.slots[3].deployed])
	print("load: %s" % Game.load_game(d))
	var s2: Strategy = Game.strategy
	var c2: Combat = Game.combat
	var u2: Combat.Body = c2.units[unit_i]
	var sh2: Combat.Shot = c2.shots[shot_i]
	var t2: Combat.Body = c2.units[turret_i]
	var b02: Combat.Body = c2.players[0]
	var after := {
		"r0 hull": b02.hull, "r0 limit": b02.throttle_max, "r0 leak": b02.leak, "r0 rounds": b02.slots[0][2],
		"r0 power": b02.power, "bomber y": s2.slots[2].sim.y if s2.slots[2].sim else 0,
		"bomber speed": s2.slots[2].sim.forward_speed if s2.slots[2].sim else 0,
		"unit target": c2.players.find(u2.target), "unit x": u2.x, "unit home x": u2.home.x if u2.home else -1,
		"shot owner": c2.units.find(sh2.owner), "shot target": c2.players.find(sh2.target), "shot x": sh2.x,
		"turret": c2.units.find(t2), "turret home": t2.home.index if t2.home else -1, "turret active": t2.active,
		"wreck state": s2.slots[3].wreck.state if s2.slots[3].wreck else -1, "wreck y": s2.slots[3].wreck.y if s2.slots[3].wreck else 0,
		"r3 destroyed": c2.players[3].destroyed, "wave timer": c2.enemy.wave_timer, "wave slot": c2.enemy.wave_slot,
		"tank 1 x": s2.slots[1].sim.x if s2.slots[1].sim else 0,
	}
	var bad := []
	for key in before:
		if before[key] != after[key]:
			bad.append("%s %s -> %s" % [key, before[key], after[key]])
	print("compared %d values: %s" % [before.size(), "all the same" if bad.is_empty() else ", ".join(bad)])
	print("turret after load: active %s state %d home %s index %d; the map's structure %s, its unit %s" % [t2.active, t2.state,
		t2.home != null, t2.home.index if t2.home else -1, Game.map.structures[t2.home.index] == t2.home if t2.home else false,
		Game.map.structures[t2.home.index].unit if t2.home else null])
	print("links: the turret is its structure's unit again %s; the shot's owner is the restored unit %s" % [
		Game.map.structures[t2.home.index].unit == t2 if t2.home else false, sh2.owner == u2])
	# The world runs on from the load.
	var heights2 := []
	for i in 200:
		Game.world_pass()
		if i % 50 == 49:
			heights2.append(-s2.slots[2].sim.y if s2.slots[2].sim else 0)
	print("after the load: bomber height every 50 passes %s" % str(heights2))
	print("200 passes after the load: the wreck's slot empty %s, the tank still after record 1 %s (active %s), bomber height %d" % [
		not s2.slots[3].deployed, c2.players.find(u2.target) == 1, u2.active, -s2.slots[2].sim.y if s2.slots[2].sim else 0])
	quit()
