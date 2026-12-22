extends SceneTree
## Test: the fill patterns (FORMATS "Shapes", fill routines 1, 4, 5, 7). A
## face of each kind is drawn on its own in front of a camera, and every
## pixel the GPU drew is checked against the blitter rules worked out on the
## CPU from the face's lowest screen row (d5): the 16-pixel word of the row
## and the plane bits. Screenshot: patterns.png (the four side by side).

const KINDS := [7, 5, 1, 4]
const WORDS := {1: 0xC047, 4: -1, 5: 0xC417, 7: -1}


func _word_of(kind: int) -> int:
	if kind == 7:  # the smoke puffs' words (0x1F232)
		var a := Wreck.SMOKE_A
		while Game.exe.u16(a) != 0:
			if (Game.exe.u16(a) >> 2) & 7 == 7:
				return Game.exe.u16(a)
			a += 2
	for s in Game.shapes:
		for f in s.faces:
			if f.idx.size() >= 3 and f.front != 0 and (f.front >> 2) & 7 == kind:
				return f.front
	return 0


func _expected(e: AmigaExe, kind: int, w: int, x: int, y: int, d5: int) -> int:
	var j := d5 - y
	var sel := [1, 2, 0x4000, 0x8000]
	var bit := func(wd: int) -> int: return (wd >> (15 - (x & 15))) & 1
	var idx := 0
	match kind:
		1:
			var a5 := 0x2941E + (w & 0x3FE0) + 2 * (d5 & 1)
			var off := -2 if (y & 1) == (d5 & 1) else -4
			for p in 4:
				if w & sel[p]:
					idx |= bit.call(e.u16(a5 + 8 * p + off)) << p
		4:
			var a5 := 0x2883A + (w & 0x3FE0) + 2 * (d5 & 15)
			for p in 4:
				if w & sel[p]:
					idx |= bit.call(e.u16(a5 + 0x40 * p - 2 - 2 * j)) << p
		5, 7:
			var m: int
			if kind == 7:
				m = e.u16(0x2837A + (w & 0x3E0) + 2 * (d5 & 15) - 2 - 2 * j)
			else:
				m = e.u16(0x2820E + ((w & 0x3E0) >> 2) + 2 * (d5 & 1) + (-2 if (y & 1) == (d5 & 1) else -4))
			if bit.call(m) == 0:
				return -1
			idx = 9 if kind == 5 else 0
			for p in 4:
				if w & sel[p]:
					idx = (idx & ~(1 << p)) | (((w >> (10 + p)) & 1) << p)
	return idx


func _init() -> void:
	# It compares the picture pixel for pixel with the blitter's patterns at
	# the original's own size: a 320 x 200 render target, one render pixel to
	# an original pixel (Display, pixel_scale), whatever the window.
	await process_frame  # DisplayKeys sets its own pixel_scale when it starts
	RenderingServer.global_shader_parameter_set("pixel_scale", 1.0)
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Shapes.patterns = Game.exe
	var pal := PackedColorArray()
	for i in 32:  # distinct colours, so each index can be read back
		pal.append(Color8(64 + (i & 3) * 60, 64 + ((i >> 2) & 3) * 60, 64 + ((i >> 4) & 1) * 120))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 200)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 60
	vp.add_child(cam)
	var holder := Node3D.new()
	root.add_child(holder)
	var shots := []
	for kind in KINDS:
		var w: int = WORDS[kind] if WORDS[kind] >= 0 else _word_of(kind)
		for c in holder.get_children():
			c.free()
		var s := Shapes.Shape.new()
		var corners := [Vector3(-3, 2, -10), Vector3(3.5, 2.5, -10), Vector3(3, -2.2, -10), Vector3(-2.5, -1.7, -10)]
		for i in 4:
			s.verts[i * 6] = corners[i]
		var f := Shapes.Face.new()
		f.front = w
		f.back = w
		f.idx = PackedInt32Array([0, 6, 12, 18])
		s.faces.append(f)
		var mi := MeshInstance3D.new()
		mi.mesh = Shapes.build_mesh(s, pal)
		holder.add_child(mi)
		RenderingServer.global_shader_parameter_set("pixel_scale", 1.0)  # after DisplayKeys starts
		for i in 4:
			await process_frame
		var img := vp.get_texture().get_image()
		shots.append(img)
		var d5 := 0
		for v in corners:
			d5 = maxi(d5, floori(cam.unproject_position(v).y))
		var drawn := 0
		var right := 0
		var holes := 0
		var wrong := []
		for y in img.get_height():
			for x in img.get_width():
				var got := img.get_pixel(x, y)
				var inside := Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), PackedVector2Array(
					corners.map(func(v): return cam.unproject_position(v))))
				if not inside:
					continue
				var want := _expected(Game.exe, kind, w, x, y, d5)
				if got.r8 == 0 and got.g8 == 0 and got.b8 == 0:
					if want < 0:
						right += 1
						holes += 1
					elif wrong.size() < 3:
						wrong.append("(%d,%d) none for %d" % [x, y, want])
					drawn += 1
					continue
				drawn += 1
				if want >= 0 and absi(got.r8 - pal[want].r8) <= 3 and absi(got.g8 - pal[want].g8) <= 3 and absi(got.b8 - pal[want].b8) <= 3:
					right += 1
				elif wrong.size() < 3:
					var gi := -1
					for k in 32:
						if absi(got.r8 - pal[k].r8) <= 3 and absi(got.g8 - pal[k].g8) <= 3 and absi(got.b8 - pal[k].b8) <= 3:
							gi = k
					wrong.append("(%d,%d) want %d got %d %s" % [x, y, want, gi, got.to_html(false)])
		print("routine %d, word %04x, d5 %d: %d of %d pixels as the blitter draws them (%d left see-through) %s" % [
			kind, w, d5, right, drawn, holes, wrong])
	var out := Image.create(640, 400, false, Image.FORMAT_RGB8)
	for i in shots.size():
		var im: Image = shots[i]
		im.convert(Image.FORMAT_RGB8)
		out.blit_rect(im, Rect2i(0, 0, 320, 200), Vector2i((i % 2) * 320, (i / 2) * 200))
	out.save_png("user://selftest/patterns.png")
	quit()
