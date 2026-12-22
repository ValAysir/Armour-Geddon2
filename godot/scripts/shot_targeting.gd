extends SceneTree
## Test: the player's targeting: the radar's list in the original's order
## (records 0-5, 6-15, then the nine cells' structures in the order of
## 0x1DA42), T onto one of our own vehicles (it locks), Shift+B (the base list
## 0x10FD90's first record as the second target, always the first), F after a
## base, the 0 view at a base, and ` stepping the current base 0x10FDEA past
## destroyed towers.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/targeting_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	print("base list: %d records, at %s; current %d" % [s.base_marks.size(),
		s.base_marks.map(func(m): return Vector3i(m.x, m.y, m.z)), s.base])
	var a: Strategy.VehicleSlot = s.slots[0]
	var b: Strategy.VehicleSlot = s.slots[1]
	for v in [a, b]:
		s.items[1].stock -= 1
		s.place_vehicle(v, 1)
	s.launch(a, 0)
	s.launch(b, 1)
	s.ride_up_all()
	b.x = a.x + 0x8000
	b.z = a.z + 0x10000
	b.sim = null
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w._drive(0.1)
	var c: Cockpit = w.cockpit
	var p: Combat.Body = w.combat.player
	# The structures' order: cell by cell as 0x1DA42 has them.
	var order := []
	var cx := p.x >> 19
	var cz := p.z >> 19
	for d in w.RADAR_CELLS:
		order.append(w.map.height * (cx + d.x) + cz + d.y)
	var cells := []
	var in_order := true
	var last := -1
	for t in c.targets:
		if t is WorldMap.Structure:
			var k := order.find(t.cell)
			in_order = in_order and k >= last
			last = k
			cells.append(k)
	print("radar list: %s; structure cells by table entry %s, in table order %s" % [
		"".join(c.targets.map(func(t): return "-" if t == null else ("S" if t is WorldMap.Structure else ("O" if w.combat.players.has(t) else "E")))),
		cells, in_order])
	_key(w, KEY_T)
	w._drive(0.1)
	print("T: our slot 2 record %s; lock it %s; target alive %s" % [c.target == w.combat.players[1],
		p.lock == w.combat.players[1], w._target_alive(c.target)])
	w.combat.players[1].destroyed = true
	w._drive(0.1)
	print("slot 2 destroyed: target dropped %s" % (c.target == null))
	w.combat.players[1].destroyed = false
	# Shift+B: the first base record, again and again.
	_key(w, KEY_B, "s")
	print("Shift+B: second is base 0 %s" % (w.second == s.base_marks[0]))
	_key(w, KEY_B, "s")
	print("Shift+B again: still base 0 %s (0x20E44 falls into the reset)" % (w.second == s.base_marks[0]))
	_key(w, KEY_0)
	w._drive(0.1)
	print("0: view kind %d at %s" % [w.views.kind, w.views.target2])
	await _shot("base_view")
	_key(w, KEY_1)
	_key(w, KEY_F)
	print("F after a base: second %s" % ("none" if w.second == null else "fuel pod %d" % s.fuel_pods.find(w.second)))
	# `: the tower view of the current base; again: the next standing one.
	_key(w, KEY_QUOTELEFT)
	print("`: kind %d base %d tower %d" % [w.views.kind, s.base, w.views.tower])
	_key(w, KEY_QUOTELEFT)
	print("` again: base %d" % s.base)
	s.bases[2].health = -1
	_key(w, KEY_QUOTELEFT)
	print("` with DELTA down: base %d (skips 2)" % s.base)
	await _shot("tower")
	_key(w, KEY_1)
	s.bases[0].health = -1
	_key(w, KEY_QUOTELEFT)
	print("` from the cockpit, ALPHA down: base %d, kind %d" % [s.base, w.views.kind])
	s.bases[1].health = -1
	_key(w, KEY_1)
	_key(w, KEY_QUOTELEFT)
	print("` with all down: base %d, kind %d (no change)" % [s.base, w.views.kind])
	var d := s.save_state()
	s.base = 0
	s.load_state(d)
	print("saved base: %d" % s.base)
	quit()
