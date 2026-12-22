extends SceneTree
## Test (port only): the textured structures (Display.structure_texture,
## Ctrl+F4; Shapes' shader `structure`, World viewer.SMALL_STRUCTURES). A
## camera before a large structure (163): with the option off its faces are
## the game's solid colours and dither (a few palette colours); on, concrete
## and metal detail (many). Screenshots: structure_on.png, structure_off.png,
## structure_on_far.png (the base round it from higher up), structure_154.png
## and structure_179.png (close looks at painted metal and a small one).

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Distinct colours on the block's wall.
func _colours(img: Image) -> int:
	var seen := {}
	var wd := img.get_width()
	var h := img.get_height()
	for y in range(int(h * 0.42), int(h * 0.58), 2):  # the block's wall (solid in the game)
		for x in range(int(wd * 0.28), int(wd * 0.5), 2):
			seen[img.get_pixel(x, y).to_rgba32()] = true
	return seen.size()


func _look(at: Vector3, from: Vector3) -> void:
	var cam: Camera3D = w.camera
	cam.global_transform = Transform3D(Basis.looking_at(at - from, Vector3.UP), from)
	w._draw_horizon()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var saved := Display.structure_texture
	var saved_ground := Display.ground_texture
	var saved_sky := Display.sky_texture
	var saved_scale := Display.scale_index
	Display.set_scale(1)
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await _frames(2)
	w.set_process(false)
	# A large structure (shape 163).
	var hill = null  # (the structure)
	var best := -1
	for it in w.map.items:  # the one with the most structures round it (a base)
		if it.section == 1 and it.shape == 163:
			var near := 0
			for o in w.map.items:
				if o.section == 1 and absf(o.pos.x - it.pos.x) < 25000 and absf(o.pos.z - it.pos.z) < 25000:
					near += 1
			if near > best:
				best = near
				hill = it
	var sc := WorldMap.GODOT_SCALE
	var at := Vector3(hill.pos.x, 1200, hill.pos.z) * sc  # (pos is in Godot axes)
	var from := at + Vector3(2200, 700, 5200) * sc
	var counts := {}
	Display.set_ground_texture(false)  # the count is of the structure against the plain ground and sky
	Display.set_sky_texture(false)
	for on in [true, false]:
		Display.set_structure_texture(on)
		w._draw_horizon()
		_look(at, from)
		await _frames(3)
		_look(at, from)
		await _frames(2)
		var img := root.get_texture().get_image()
		img.save_png("user://selftest/structure_%s.png" % ("on" if on else "off"))
		counts[on] = _colours(img)
	print("structure 163 at %s: colours on it: textured %d, dithered %d %s" % [Vector2i(hill.pos.x, hill.pos.z),
		counts[true], counts[false], "ok" if counts[true] > 40 and counts[false] < 12 else "FAIL"])
	Display.set_ground_texture(saved_ground)
	Display.set_sky_texture(saved_sky)
	Display.set_structure_texture(true)
	w._draw_horizon()
	_look(at + Vector3(0, -3000, -10000) * sc, from + Vector3(6000, 14000, 26000) * sc)
	await _frames(3)
	_look(at + Vector3(0, -3000, -10000) * sc, from + Vector3(6000, 14000, 26000) * sc)
	await _frames(2)
	root.get_texture().get_image().save_png("user://selftest/structure_on_far.png")
	# Close looks at a structure with coloured faces (154) and a small one
	# (179, metal all over): structure_154.png, structure_179.png.
	for sid in [154, 179]:
		var it = null
		for x in w.map.items:
			if x.section == 1 and x.shape == sid:
				it = x
				break
		var size := 5000.0 if sid == 154 else 700.0
		var c := Vector3(it.pos.x, size * 0.35, it.pos.z) * sc
		_look(c, c + Vector3(size * 0.6, size * 0.25, size * 1.4) * sc)
		await _frames(3)
		_look(c, c + Vector3(size * 0.6, size * 0.25, size * 1.4) * sc)
		await _frames(2)
		root.get_texture().get_image().save_png("user://selftest/structure_%d.png" % sid)
	Display.set_structure_texture(saved)
	Display.set_scale(saved_scale)
	quit()
