extends SceneTree
## Test: combat against the vehicles nobody is driving. Three tanks out, the
## first driven: the wave director picks an undriven one; a defence turret
## set off by an undriven one shoots at it; our own shot hits another of ours
## (friendly fire); an undriven tank is destroyed, its wreck runs, it is
## logged and its slot is empty; then on the management screens the world
## goes on (units, shots, damage); the clock runs once per frame.

func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/away_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var c: Combat = Game.combat
	for k in 3:
		s.items[1].stock = maxi(s.items[1].stock, 1)
		s.items[1].stock -= 1
		s.place_vehicle(s.slots[k], 1)
		s.slots[k].load[0] = [15, 20, 0]
	print("launch: %s %s %s" % [s.launch(s.slots[0], 0), s.launch(s.slots[1], 1), s.launch(s.slots[2], 2)])
	s.ride_up_all()  # off the lifts
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.set_process(false)
	c.enemy.enabled = false
	w._drive(0.1)
	var recs := c.records()
	print("records: %s; driven is record 0: %s" % [str(recs.map(func(b): return "%s d%d" % [b.active, b.design])),
		c.player == c.players[0]])
	var b1: Combat.Body = c.players[1]
	var v1: Strategy.VehicleSlot = s.slots[1]
	print("record 1 follows its tank: %s" % (b1.x == v1.sim.x and b1.z == v1.sim.z))
	# The clock: one game frame is 5 blanks, counted once.
	var blank0: int = s._blank
	var min0: int = s.minute
	w._drive(0.1)
	print("clock blanks used by one 3D frame: %d (5)" % ((blank0 - s._blank) if s.minute == min0 else -1))
	# Waves: the director's next record is 1, an undriven tank.
	c.enemy.enabled = true
	c.enemy.wave_timer = 0
	c.enemy.wave_left = -1
	c.enemy.wave_slot = 0
	c.enemy.wave_kind = 6
	w._drive(0.1)
	c.enemy.enabled = false
	var wave_u: Combat.Body = null
	for u in c.units:
		if u.active:
			wave_u = u
	print("wave: slot %d, a unit after %s (record 1: %s)" % [c.enemy.wave_slot,
		"record %d" % c.players.find(wave_u.target) if wave_u != null and c.players.has(wave_u.target) else str(wave_u.target if wave_u else null),
		wave_u != null and wave_u.target == b1])
	for u in c.units:
		u.active = false
	# A defence turret set off by record 2: put tank 2 in a class 30 site's box.
	var v2: Strategy.VehicleSlot = s.slots[2]
	var site: WorldMap.Structure = null
	for st in Game.map.structures:
		if st.cls == 30 and st.trigger and st.spawns != 0 and not st.dead:
			site = st
			break
	if site != null:
		v2.sim.x = site.x + 0x400
		v2.sim.z = site.z + 0x400
		v2.sim.throttle = 0
		v2.sim.speed = 0
		site.timer = 0
		var turret: Combat.Body = null
		for i in 8:
			w._drive(0.1)
			for u in c.units:
				if u.active and u.state == Combat.S_TURRET and u.home == site:
					turret = u
			if turret != null:
				break
		print("turret at site (cls %d): %s, after record %d" % [site.cls, turret != null,
			c.players.find(turret.target) if turret != null else -1])
		var sh0: int = c.players[2].shields
		var hull0: int = c.players[2].hull
		var shots_at := 0
		for i in 120:
			w._drive(0.1)
			for sh in c.shots.slice(Combat.PLAYER_POOL, Combat.PLAYER_POOL + Combat.ENEMY_POOL):
				if sh.state >= 0 and sh.owner == site:
					shots_at += 1
		print("120 frames under the turret: turret shot records seen %d; record 2 shields %d -> %d, hull %d -> %d, targeted %s" % [
			shots_at, sh0, c.players[2].shields, hull0, c.players[2].hull, c.players[2].targeted])
		for u in c.units:
			u.active = false
	else:
		print("no class 30 site found")
	# Friendly fire: a shot of ours inside record 1's box.
	var sh: Combat.Shot = c._free(0, Combat.PLAYER_POOL, false)
	sh.state = Combat.S_SHELL
	sh.owner = c.player
	sh.dmg = 20
	sh.x = b1.x
	sh.y = b1.y
	sh.z = b1.z
	b1.shields = 0
	var h0 := b1.hull
	c._direct_hits()
	print("our shell inside record 1: exploded %s, hull %d -> %d" % [sh.state >= Combat.S_BOOM_ROCKET, h0, b1.hull])
	# Record 1 destroyed while nobody drives it.
	var log0: int = s.log_entries.size()
	c._hurt_player(b1, 0xFFFF)
	c._hurt_player(b1, 0xFFFF)
	print("record 1 destroyed: %s" % b1.destroyed)
	w._drive(0.1)
	print("wreck: %s state 0x%x; log %s; message '%s'" % [v1.wreck != null, v1.wreck.state if v1.wreck else -1,
		"0x%x" % s.log_entries[-1][0] if s.log_entries.size() > log0 else "-", s.messages[-1] if s.messages.size() > 0 else ""])
	w.views.select(Views.EXTERNAL_3)
	w.yaw = 0
	for i in 4:
		w._drive(0.1)
	await _shot("wreck")
	var frames := 0
	while v1.deployed and frames < 300:
		w._drive(0.1)
		frames += 1
	print("after %d frames: slot 1 deployed %s design %d, record 1 active %s" % [frames, v1.deployed, v1.design,
		c.players[1].active])
	# The screens: the world goes on. A tank of theirs after record 2.
	c.enemy.enabled = false
	var u: Combat.Body = c.enemy._free_unit()
	var home := WorldMap.Structure.new()
	home.cls = -1
	home.x = v2.sim.x + 0x3000
	home.z = v2.sim.z
	c.enemy._tank(u, home, c.players[2], "tank_bolt")
	u.x = v2.sim.x + 0x1800
	u.z = v2.sim.z
	u.y = c.players[2].y
	print("before the screens: record 2 hull %d id %d deployed %s sim %s" % [c.players[2].hull, c.players[2].get_instance_id(), v2.deployed, v2.sim != null])
	Game.screen = Game.SCREEN_OPS
	change_scene_to_file("res://strategy.tscn")
	for i in 4:
		await process_frame
	var hub: Node = current_scene
	print("on the screens: driven record released %s; record 2 hull %d id %d design %d slot design %d" % [c.player == c.idle, c.players[2].hull, c.players[2].get_instance_id(), c.players[2].design, v2.design])
	var unit_moved := u.x
	var first_hit := -1
	var destroyed_at := -1
	var gone_at := -1
	var b2: Combat.Body = c.players[2]
	var hull_start := b2.hull
	var log_hub: int = s.log_entries.size()
	for i in 300:
		Game.world_pass()
		if first_hit < 0 and b2.hull != hull_start:
			first_hit = i
		if destroyed_at < 0 and b2.destroyed:
			destroyed_at = i
		if gone_at < 0 and not v2.deployed:
			gone_at = i
	var logged := []
	for e in s.log_entries.slice(log_hub):
		logged.append("0x%x" % e[0])
	print("on the screens, an enemy tank after record 2 (hull %d at the start): first hit at pass %d, destroyed at pass %d, slot empty at pass %d; logged %s; unit moved %d" % [
		hull_start, first_hit, destroyed_at, gone_at, str(logged), absi(u.x - unit_moved)])
	quit()
