extends SceneTree
## Test (port only): a held fire button. The laser goes on firing; everything
## with rounds fires once a press (the mini rockets their six), ours and the
## partner's on the host.

const W := Combat.W
var bad := 0
var c: Combat


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s %s" % [what, "ok" if good else "FAIL"])


## `held`: the button in each pass; how many rounds went. k < 0: ours, else that slot as the partner's.
func _rounds(kind: int, held: Array, k := -1, lock := true) -> int:
	var b: Combat.Body = c.player if k < 0 else c.players[k]
	for s in b.slots:
		if s[1] == kind:
			b.sel = b.slots.find(s)
	var slot: Array = b.slots[b.sel]
	if slot[1] != kind:
		return -1
	slot[2] = 40
	b.reload = 0
	b.burst = -1
	if k < 0:
		c.tick(false, false)  # (let go before)
	else:
		c.fire_for(k, false, false, lock)
	var out := 0
	for h in held:
		b.lock = c.units[0] if lock else null
		c.lock_flag = lock
		for s in c.shots:
			s.state = -1
		var had: int = slot[2]
		if k < 0:
			c.tick(h, false)
		else:
			c.fire_for(k, h, false, lock)
		if kind == W.LASER:
			out += c.shots.filter(func(s): return s.state >= 0 and s.owner == b).size()
		out += had - slot[2]
	return out


func _hold(n: int) -> Array:
	var a := []
	a.resize(n)
	a.fill(true)
	return a


func _init() -> void:
	await process_frame
	Display.set_lit(false)
	Game.ensure()
	Game.started = true
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.set_process(false)
	c = w.combat
	c.enemy.enabled = false
	w._new_vehicle(1, 1756823, 2400325 + 6000, 0x100)
	var u: Combat.Body = c.units[0]
	u.active = true
	u.hp = 1000
	print("the tank's weapons: %s" % [c.player.slots.map(func(s): return W.find_key(s[1]))])
	_say("laser, held 60 passes: %d bolts" % _rounds(W.LASER, _hold(60)), _rounds(W.LASER, _hold(60)) > 3)
	_say("shells, held 200 passes: %d" % _rounds(W.SHELLS, _hold(200)), _rounds(W.SHELLS, _hold(200)) == 1)
	var twice := _hold(100) + [false] + _hold(100)
	_say("shells, let go and pressed again: %d" % _rounds(W.SHELLS, twice), _rounds(W.SHELLS, twice) == 2)
	_say("mini rockets, held: %d (one press, six)" % _rounds(W.MINI_ROCKET, _hold(100)), _rounds(W.MINI_ROCKET, _hold(100)) == 6)
	w._new_plane(6, 1756823, -2400325 + 8000, 0)
	w.plane.on_ground = false
	w.plane.y = -20000
	c.sync_air(w.plane)
	print("the fighter's: %s" % [c.player.slots.map(func(s): return W.find_key(s[1]))])
	_say("missiles, held with the lock on: %d" % _rounds(W.MISSILE, _hold(300)), _rounds(W.MISSILE, _hold(300)) == 1)
	_say("no lock: %d" % _rounds(W.MISSILE, _hold(100), -1, false), _rounds(W.MISSILE, _hold(100), -1, false) == 0)
	_say("rockets, held: %d" % _rounds(W.ROCKET, _hold(200)), _rounds(W.ROCKET, _hold(200)) == 1)
	# The partner's, as the host fires them.
	var b: Combat.Body = c.players[3]
	b.active = true
	b.destroyed = false
	b.design = c.player.design
	b.slots = c.player.slots.duplicate(true)
	_say("the partner's missiles, held: %d" % _rounds(W.MISSILE, _hold(300), 3), _rounds(W.MISSILE, _hold(300), 3) == 1)
	# Quick presses between two passes still count, each once.
	if "_fire_down" in w:
		w._sample_fire(true)
		w._sample_fire(false)
		_say("a tap between two passes fires", w._fire_input() == [true, true])
		_say("and is gone after", w._fire_input() == [false, false])
		w._sample_fire(true)
		w._fire_input()
		_say("held: no new press", w._fire_input() == [true, false])
		w._sample_fire(false)
		w._sample_fire(true)
		_say("let go and pressed between two passes: a new press", w._fire_input() == [true, true])
	else:
		_say("quick presses", false)
	print("fire button: %d failed" % bad)
	quit()
