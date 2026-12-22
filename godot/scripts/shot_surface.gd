extends SceneTree
## Test (port only): the textured ground surfaces (Display.ground_texture,
## Ctrl+F7; Shapes' shader `surface_kind`, World viewer.SURFACE_KINDS). One
## of each kind seen from above: a ground patch (78), a road (98), water
## (102) and a pad (84). With the option off they are the game's dither or
## plain colour (a few colours); on, textured (many). Screenshots:
## surface_<kind>_on.png / _off.png and surface_grid.png (all eight).

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _colours(img: Image) -> int:
	var seen := {}
	var wd := img.get_width()
	var h := img.get_height()
	for y in range(int(h * 0.55), int(h * 0.9), 2):
		for x in range(int(wd * 0.4), int(wd * 0.6), 2):
			seen[img.get_pixel(x, y).to_rgba32()] = true
	return seen.size()


func _look(at: Vector3, from: Vector3) -> void:
	var cam: Camera3D = w.camera
	cam.global_transform = Transform3D(Basis.looking_at(at - from, Vector3.UP), from)
	w._draw_horizon()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var saved := Display.ground_texture
	var saved_scale := Display.scale_index
	Display.set_scale(1)
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await _frames(2)
	w.set_process(false)
	var sc := WorldMap.GODOT_SCALE
	var kinds := {"patch": 78, "road": 98, "water": 102, "pad": 84}
	var shots := []
	var all_ok := true
	for name in ["patch", "road", "water", "pad"]:
		var it = null
		for x in w.map.items:
			if x.section == 2 and x.shape == kinds[name]:
				it = x
				break
		var at := Vector3(it.pos.x, 0, it.pos.z) * sc
		if name == "patch":  # a patch is a field of faces round its origin: look at it whole
			Display.set_sky_texture(false)
		var from := at + (Vector3(0, 70000, 50000) if name == "patch" else Vector3(0, 9000, 9000)) * sc
		var n := {}
		for on in [true, false]:
			Display.set_ground_texture(on)
			w._draw_horizon()
			_look(at, from)
			await _frames(3)
			_look(at, from)
			await _frames(2)
			var img := root.get_texture().get_image()
			img.save_png("user://selftest/surface_%s_%s.png" % [name, "on" if on else "off"])
			shots.append(img)
			n[on] = _colours(img)
		var ok: bool = n[true] > 15 and n[true] > n[false] * 3
		all_ok = all_ok and ok
		print("%s (shape %d): colours textured %d, original %d %s" % [name, kinds[name], n[true], n[false], "ok" if ok else "FAIL"])
	# A contact sheet: each kind on (left) and off (right), a row each.
	var wd: int = shots[0].get_width() / 2
	var h: int = shots[0].get_height() / 2
	var sheet := Image.create(wd * 2, h * 4, false, Image.FORMAT_RGB8)
	for i in shots.size():
		var im: Image = shots[i]
		im.convert(Image.FORMAT_RGB8)
		im.resize(wd, h)
		sheet.blit_rect(im, Rect2i(0, 0, wd, h), Vector2i((i % 2) * wd, (i / 2) * h))
	sheet.save_png("user://selftest/surface_grid.png")
	print("all kinds %s" % ("ok" if all_ok else "FAIL"))
	Display.set_ground_texture(saved)
	Display.set_scale(saved_scale)
	quit()
