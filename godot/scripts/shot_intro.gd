extends SceneTree
## Test: the intro (AG2INTRO) blank by blank, with pictures along it and its
## length; then the start scene: it plays, a key or the pad's Start skips it to OPS.

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var e := AmigaExe.new()
	e.load_file(GameFiles.path("AG2INTRO"))
	var x := CdPlayer.new(e, 0)
	root.add_child(x)
	x.set_process(false)
	var finished := [false]
	x.done.connect(func(): finished[0] = true)
	x.play()
	var shots := {150: "psygnosis", 500: "title", 1200: "text1", 2400: "satez", 3300: "text2",
		3800: "scan", 4750: "text3", 5100: "cor", 5800: "robw", 6750: "text4", 7200: "test27"}
	var n := 0
	var sounding := 0
	var marks := []
	var last_file := ""
	while not finished[0] and n < 30000:
		x.blank()
		n += 1
		if n % 10 == 0:
			var buf := x.music.mix(441)
			for v in buf:
				if absf(v.x) + absf(v.y) > 0.01:
					sounding += 1
					break
		if x._ctrl.size() > 0 and str(x._ctrl.size()) != last_file:
			last_file = str(x._ctrl.size())
			marks.append("%d@%d" % [x._ctrl.size(), n])
		if shots.has(n):
			x._dirty = true
			x._draw()
			x.image.save_png("user://selftest/intro_%s.png" % shots[n])
	print("intro: %d blanks (%.1f s), done %s; files opened (size@blank) %s; sound in %d of %d checks" % [
		n, n / 50.0, finished[0], " ".join(marks), sounding, n / 10])
	x.queue_free()
	# The start scene.
	change_scene_to_file("res://intro.tscn")
	for i in 40:
		await process_frame
	var sc = current_scene
	print("start scene: %s, playing %s" % [sc.name, sc.player != null])
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = KEY_SPACE
	sc._unhandled_input(k)
	for i in 30:
		await process_frame
	print("after a key: %s" % current_scene.name)
	# The pad, through the real input path: A does nothing, Start skips and does no more on OPS.
	change_scene_to_file("res://intro.tscn")
	for i in 40:
		await process_frame
	for b in [JOY_BUTTON_A, JOY_BUTTON_START]:
		for down in [true, false]:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			j.pressed = down
			j.pressure = 1.0 if down else 0.0
			Input.parse_input_event(j)
			for i in 15:
				await process_frame
		print("after the pad's %s: %s" % ["A" if b == JOY_BUTTON_A else "Start", current_scene.name])
	root.get_texture().get_image().save_png("user://selftest/intro_skipped.png")
	print("on the start menu: mode %d, a game started %s" % [current_scene.mode, Game.started])
	quit()
