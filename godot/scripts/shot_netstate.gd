extends SceneTree
## Two players: the game as values (NetState): captured, put into a fresh game,
## captured again; a difference applied; sizes and times.
##   godot --headless -s scripts/shot_netstate.gd

func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])


func _where(a: Dictionary, b: Dictionary) -> String:
	var d := NetState.diff(a, b)
	var out := ""
	for sec in d:
		if d[sec] == null:
			out += " %s gone" % sec
			continue
		for n in d[sec]:
			out += " %s.%s %s -> %s" % [sec, n, a.get(sec, {}).get(n), d[sec][n]]
	return out.substr(0, 900)


func _init() -> void:
	Game.ensure()
	Game.started = true
	var s := Game.strategy
	# Three vehicles up, one of each kind, one of them shot down later on.
	for e in [[0, 1, 0], [1, 6, 1], [2, 7, 2]]:
		s.place_vehicle(s.slots[e[0]], e[1])
		s.launch(s.slots[e[0]], e[2])
	for i in 3000:
		s.vblank(5)
		Game.world_pass()
		if i == 2997:
			Game.combat.players[1].destroyed = true
	var a := NetState.capture()
	for i in 10:
		s.vblank(5)
		Game.world_pass()
	var b := NetState.capture()
	var bytes := var_to_bytes(a)
	var d := NetState.diff(a, b)
	print("whole %d bytes, ten passes' difference %d bytes" % [bytes.size(), var_to_bytes(d).size()])
	var t := Time.get_ticks_usec()
	for i in 20:
		NetState.capture()
	var t1 := Time.get_ticks_usec()
	for i in 20:
		NetState.diff(a, b)
	print("capture %.2f ms, diff %.2f ms" % [(t1 - t) / 20000.0, (Time.get_ticks_usec() - t1) / 20000.0])
	_check("a wreck and computer units are in it", a.has("w1") and Game.combat.units.any(func(u): return u.active))
	# Another machine: a new game on the same launch site, then the values.
	Game.new_map(Game.map.launch_pick)
	Game.strategy = Strategy.new(Game.exe, Game.map)
	Game._new_combat()
	var mirror := {}
	var got: Dictionary = bytes_to_var(bytes)
	NetState.merge(mirror, got)
	NetState.apply(got, mirror, -1, [], true)
	var a2 := NetState.capture()
	_check("a fresh game takes on the whole state" + _where(a, a2), NetState.diff(a, a2).is_empty())
	var d2: Dictionary = bytes_to_var(var_to_bytes(d))
	NetState.merge(mirror, d2)
	NetState.apply(d2, mirror)
	var b2 := NetState.capture()
	_check("and the difference ten passes on" + _where(b, b2), NetState.diff(b, b2).is_empty())
	_check("nonsense for a vehicle is left out", _nonsense())
	quit()


func _nonsense() -> bool:
	var was: int = Game.strategy.slots[0].sim.x
	NetState.apply_vehicle(0, {"design": 1, "lift": 0, "sim": {"x": "far", "z": [1]}, "fuel": 7,
		"body": {"lock": {"$": "U", "i": 999}, "gun": null}})
	return Game.strategy.slots[0].sim.x == was and Game.combat.players[0].lock == null
