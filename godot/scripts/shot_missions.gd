extends SceneTree
## Test (port only): the open missions on the TACT and OPS maps, and our place
## and the current mission's on the external view's HUD. Pictures, when not
## --headless: missions_<name>.png.

var bad := 0


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("user://selftest/missions_%s.png" % name)


func _count(sc: Node, c: int, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if sc.buf[y * 320 + x] == c:
				n += 1
	return n


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1280, 800)
	Display.set_lit(false)
	Game.ensure()
	var s := Game.strategy
	var sc: Node = load("res://strategy.tscn").instantiate()
	root.add_child(sc)
	current_scene = sc
	await process_frame
	sc.set_process(false)
	sc.mode = sc.HUB
	sc._redraw()
	_say("no marks before a game", sc._mission_marks().is_empty())
	Game.started = true
	_say("a new game: mission 1, at its briefing's place %s" % [sc._mission_marks()], sc._mission_marks() == [[Vector2i(1818, 3740), 1, true]])
	# Every mission's briefing against where its targets stand.
	var far := []
	for n in range(1, 24):
		s.available = PackedInt32Array([n])
		for st in Game.map.structures:
			if st.mission == n:
				var near := 1 << 30
				for p in s.mission_places(0):
					near = mini(near, maxi(absi((st.x >> 10) - p.x), absi((st.z >> 10) - p.y)))
				if near > 250:
					far.append([n, near])
	_say("each target within 2 km of its mission's mark %s" % [far], far.is_empty())
	s.available = PackedInt32Array([16, 17, 22, 11, 10])
	sc.page = 3
	_say("five missions, 11 at three places and 10 at two, the one looked at last: %s" % [sc._mission_marks()],
		sc._mission_marks().size() == 8 and sc._mission_marks()[-1][1] == 4 and sc._mission_marks()[-1][2])
	var kept := []
	for st in Game.map.structures:
		if st.mission == 11 and absi((st.x >> 10) - 1820) < 300:
			kept.append(st)
			st.mission = 0
	_say("the first of 11's places done: two left", s.mission_places(3).size() == 2)
	for st in kept:
		st.mission = 11
	sc._blank = 0
	sc._redraw()
	_say("TACT: red marks on the map", _count(sc, 15, sc.MAP_RECT) > 100)
	await _save("tact")
	sc._ops_open(sc.PAGE_MAP)
	for i in 80:
		sc.ops_map.update(true, sc)
	sc._redraw()
	_say("OPS: red marks on the map", _count(sc, 9, Rect2i(34, 12, 252, 103)) > 60)
	await _save("ops")
	sc.mode = sc.MISSIONS
	s.say("QUICK SAVED")  # a second line at the top: the least room
	var out := []
	for lines in [true, false]:
		sc.show_info = lines
		for n in range(1, 24):
			if n in range(12, 16):
				continue
			s.available = PackedInt32Array([n])
			sc.page = 0
			sc._redraw()
			if sc.briefing.bottom > sc.briefing.size.y or sc.briefing.used < 8:
				out.append([n, sc.briefing.used, sc.briefing.bottom])
	_say("every briefing fits its box, at size 8 or more %s" % [out], out.is_empty() and sc.briefing.visible)
	sc.show_info = true
	for n in [16, 18, 11]:
		s.available = PackedInt32Array([16, n])
		sc.page = 1
		sc._redraw()
		await _save("briefing%d" % n)
	s.available = PackedInt32Array([16, 17, 22, 11, 10])
	sc.page = 3
	sc.mode = sc.HUB
	sc._redraw()
	_say("gone on the map", not sc.briefing.visible)
	s.completed_mask |= 1 << 11
	_say("that one done: the first still open is current", s.current_mission(sc.page) == 0)
	s.completed_mask = (1 << 16) | (1 << 17) | (1 << 22) | (1 << 11) | (1 << 10)
	_say("all done: none, no marks", s.current_mission(sc.page) == -1 and sc._mission_marks().is_empty())
	s.completed_mask = 0
	sc.page = 0
	root.remove_child(sc)
	sc.free()
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	w.set_process(false)
	w._new_vehicle(1, 1818 << 10, 3240 << 10, 0)
	w.views.select(Views.EXTERNAL_1)
	w._drive(w.clock.PERIOD / w.clock.passes)
	w._draw_horizon()
	var h = w.external_hud
	_say("HUD: '%s' / '%s'" % [h.place_text, h.mission_text], h.place_text == "POSITION  01818,03240" and h.mission_text == "MISSION 1  01818,03740  4.0 KM")
	await _save("hud")
	print("missions: %d failed" % bad)
	quit()
