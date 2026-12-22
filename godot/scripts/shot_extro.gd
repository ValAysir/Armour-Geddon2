extends SceneTree
## Test: the end sequence (AG2EXTRO): both branches run blank by blank, with
## pictures at points along them; the length of each in blanks; a key ends it.

func _run(result: int, shots: Dictionary) -> void:
	var e := AmigaExe.new()
	e.load_file(GameFiles.path("AG2EXTRO"))
	var x := CdPlayer.new(e, result)
	root.add_child(x)
	x.set_process(false)
	var finished := [false]
	x.done.connect(func(): finished[0] = true)
	x.play()
	var n := 0
	var peak := 0.0
	var sounding := 0
	var t0 := Time.get_ticks_msec()
	while not finished[0] and n < 20000:
		x.blank()
		n += 1
		if n % 5 == 0:  # 441 frames = one blank of sound, every fifth blank
			var buf := x.music.mix(441)
			var p := 0.0
			for v in buf:
				p = maxf(p, maxf(absf(v.x), absf(v.y)))
			peak = maxf(peak, p)
			if p > 0.01:
				sounding += 1
		if shots.has(n):
			x._dirty = true
			x._draw()
			x.image.save_png("user://selftest/extro_%d_%s.png" % [result, shots[n]])
	print("branch %d: %d blanks (%.1f s), done %s, %d ms to run; sound peak %.2f, audible in %d of %d samples" % [
		result, n, n / 50.0, finished[0], Time.get_ticks_msec() - t0, peak, sounding, n / 5])
	x.queue_free()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	await _run(1, {300: "title", 700: "scene1", 1100: "scene2", 1500: "scene3", 1900: "scene4", 2400: "end"})
	await _run(2, {300: "title", 1300: "scene1", 1800: "scene2", 2200: "scene3", 2600: "scene4", 3300: "end1", 4200: "end2"})
	# A key ends it.
	var e := AmigaExe.new()
	e.load_file(GameFiles.path("AG2EXTRO"))
	var x := CdPlayer.new(e, 1)
	root.add_child(x)
	x.set_process(false)
	var finished := [false]
	x.done.connect(func(): finished[0] = true)
	x.play()
	for i in 100:
		x.blank()
	x.abort()
	for i in 10:
		x.blank()
	print("aborted after 100 blanks: done %s" % finished[0])
	var t1 := Time.get_ticks_usec()
	for i in 5:
		x._dirty = true
		x._draw()
	print("one picture: %.1f ms" % ((Time.get_ticks_usec() - t1) / 5000.0))
	quit()
