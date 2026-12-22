extends SceneTree
## Test: the OPS MAP page (0xD508): the relief before a game (no figure), the
## line figure in a game, the three view settings, SPIN, following a vehicle.

func _shot(scene: Node, name: String) -> void:
	scene._redraw()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/opsmap_%s.png" % name)


func _frames(scene: Node, n: int) -> void:
	for i in n:
		scene._process(0.02)


func _count(scene: Node) -> Dictionary:
	scene._redraw()
	var h := {}
	for y in range(12, 115):
		for x in range(34, 286):
			var c: int = scene.buf[y * 320 + x]
			h[c] = h.get(c, 0) + 1
	return h


func _at(scene: Node, p: Vector2i) -> void:
	scene.mouse = p
	scene._click()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	var scene: Node = load("res://strategy.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var m = scene.ops_map
	print("start: view %d cam %s look %s pitch %d" % [scene.ops_view, m.cam, m.look, m.pitch])
	scene._ops_open(scene.PAGE_MAP)
	_frames(scene, 2)
	await _shot(scene, "logo_early")
	_frames(scene, 60)
	print("after 60: cam %s look %s pitch %d logo0 %s" % [m.cam, m.look, m.pitch, m.logo[0]])
	await _shot(scene, "logo")
	print("logo colours: ", _count(scene))
	scene._ops_open(scene.PAGE_CONFIG)
	_at(scene, Vector2i(80, 102))  # 1 PLAYER
	print("started %s page %d" % [Game.started, scene.ops_page])
	scene._ops_open(scene.PAGE_MAP)
	for v in 3:
		scene.ops_view = v
		_frames(scene, 5)
		print("view %d colours: %s" % [v, _count(scene)])
		await _shot(scene, "view%d" % v)
	scene.ops_view = 2
	scene.ops_spinning = true
	_frames(scene, 40)
	print("spin heading %d" % scene.ops_spin)
	await _shot(scene, "spin")
	scene.ops_spinning = false
	var s: Strategy = Game.strategy
	s.slots[0].design = 1
	s.launch(s.slots[0], 0)
	scene.ops_focus = 0
	_frames(scene, 80)
	print("follow: focus %d look %s cam %s slot (%d,%d)" % [scene.ops_focus, m.look, m.cam, s.slots[0].x, s.slots[0].z])
	await _shot(scene, "follow")
	# Smoke (0xDEAE): puffs in the shared 80 show as dots with the word at
	# 0xDA3E; none without puffs.
	var c: Combat = Game.combat
	for pf in c.puffs:
		pf.table = 0
		pf.word = 0
	var plain := PackedByteArray()
	plain.resize(320 * 200)
	plain.fill(0x10)  # the window's own black, which the map draws into
	m.draw(plain, scene)
	for k in 6:
		c.add_puff(int(m.look.x) + k * 40000, -3000, int(m.look.z) + k * 30000, 200, Combat.SMOKE_GREY)
	c.puff_pass()
	var smoky := PackedByteArray()
	smoky.resize(320 * 200)
	smoky.fill(0x10)
	m.draw(smoky, scene)
	# The dot only writes the planes of its word's low nibble, each with its bit
	# from 10-13 (0x8018), so over some colours it changes nothing: check each
	# puff's pixel against that rule, and that a plain field shows them.
	var w: int = Game.exe.u16(0xDA3E)
	var mask := w & 0xF
	var vals := (w >> 10) & 0xF
	var right := 0
	var shown := 0
	for pf in c.puffs:
		if pf.table == 0:
			continue
		var v: Vector3 = m.view(Vector3(pf.at))
		if not m.inside(v):
			continue
		var q: Vector2 = m.project(v)
		var i := int(q.y) * 320 + int(q.x)
		if smoky[i] == (plain[i] & ~mask) | (vals & mask):
			right += 1
		var blank := PackedByteArray()
		blank.resize(320 * 200)
		blank.fill(0x10)
		m._plot_word(blank, q, w)
		if blank[i] != 0x10:
			shown += 1
	print("smoke dots (word %04x): %d of 6 pixels as the planes rule gives, %d of 6 seen on a plain field %s" % [
		w, right, shown, "ok" if right == 6 and shown == 6 else "FAIL"])
	# Port: a left-drag on the map turns it; the frame's edges (plane 4 clear) are left alone.
	scene.ops_spinning = false
	var h0: int = scene.ops_spin
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(160, 60)
	scene._unhandled_input(e)
	var mv := InputEventMouseMotion.new()
	mv.relative = Vector2(-30, 0)
	mv.position = Vector2(130, 60)
	scene._unhandled_input(mv)
	e.pressed = false
	scene._unhandled_input(e)
	print("drag 30 pixels left: heading %d -> %d %s" % [h0, scene.ops_spin,
		"ok" if scene.ops_spin == (h0 + 30 * scene.MAP_DRAG_RATE) & 0x7FF else "FAIL"])
	scene.ops_view = 1
	var touched := 0
	var framed := 0
	for spin in [0, 0x100, 0x200, 0x300, 0x400, 0x500, 0x600, 0x700]:
		scene.ops_spin = spin
		var b := PackedByteArray()
		b.resize(320 * 200)
		for y in 200:
			for x in 320:
				b[y * 320 + x] = 0 if (x < 50 or x > 270) else 0x10  # frame edge: plane 4 clear
		m.draw(b, scene)
		for y in range(m.WIN.position.y, m.WIN.end.y):
			for x in range(m.WIN.position.x, m.WIN.end.x):
				if x < 50 or x > 270:
					framed += 1
					if b[y * 320 + x] != 0:
						touched += 1
	print("frame edges (plane 4 clear) under the map at 8 headings: %d of %d pixels changed %s" % [touched, framed,
		"ok" if touched == 0 else "FAIL"])
	scene.ops_spin = 0x180
	_frames(scene, 3)
	await _shot(scene, "bounds")
	print("relief in range at the camera's height (its +$28 is far above any map height): %s %s" % [
		m._relief_in_range(), "ok" if m._relief_in_range() else "FAIL"])
	quit()
