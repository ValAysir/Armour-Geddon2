extends SceneTree
## Test (port only): the textured hills (Display.rock_texture, Ctrl+F5;
## Shapes' shader `terrain`, World viewer.HILL_SHAPES). A camera before a
## large hill: with the option off its faces are the game's dither (a few
## palette colours); with it on, a smooth detail texture over each face's
## mixed colour (many colours), and the small scenery keeps its fills.
## Screenshots: rock_on.png, rock_off.png, rock_on_far.png (a range of hills
## from higher up).

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Distinct colours in the middle of the picture (the hill).
func _colours(img: Image) -> int:
	var seen := {}
	var wd := img.get_width()
	var h := img.get_height()
	for y in range(int(h * 0.35), int(h * 0.6), 2):
		for x in range(int(wd * 0.3), int(wd * 0.7), 2):
			seen[img.get_pixel(x, y).to_rgba32()] = true
	return seen.size()


func _look(at: Vector3, from: Vector3) -> void:
	var cam: Camera3D = w.camera
	cam.global_transform = Transform3D(Basis.looking_at(at - from, Vector3.UP), from)
	w._draw_horizon()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var saved := Display.rock_texture
	var saved_ground := Display.ground_texture
	var saved_sky := Display.sky_texture
	var saved_scale := Display.scale_index
	Display.set_scale(1)
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await _frames(2)
	w.set_process(false)
	# The biggest kind of hill (shape 134), the first placed.
	var hill = null
	for it in w.map.items:
		if it.section == 0 and it.shape == 134:
			hill = it
			break
	var sc := WorldMap.GODOT_SCALE
	var at := Vector3(hill.pos.x, 9000, hill.pos.z) * sc  # (pos is in Godot axes)
	var from := at + Vector3(0, 4000, 70000) * sc
	var counts := {}
	Display.set_ground_texture(false)  # the count is of the hill against the plain ground and sky
	Display.set_sky_texture(false)
	for on in [true, false]:
		Display.set_rock_texture(on)
		w._draw_horizon()
		_look(at, from)
		await _frames(3)
		_look(at, from)
		await _frames(2)
		var img := root.get_texture().get_image()
		img.save_png("user://selftest/rock_%s.png" % ("on" if on else "off"))
		counts[on] = _colours(img)
	print("hill 134 at %s: colours on the hill: textured %d, dithered %d %s" % [Vector2i(hill.pos.x, hill.pos.z),
		counts[true], counts[false], "ok" if counts[true] > 150 and counts[false] < 60 and counts[true] > counts[false] * 4 else "FAIL"])
	Display.set_ground_texture(saved_ground)
	Display.set_sky_texture(saved_sky)
	Display.set_rock_texture(true)
	w._draw_horizon()
	_look(at + Vector3(0, -9000, -150000) * sc, from + Vector3(0, 30000, 80000) * sc)
	await _frames(3)
	_look(at + Vector3(0, -9000, -150000) * sc, from + Vector3(0, 30000, 80000) * sc)
	await _frames(2)
	root.get_texture().get_image().save_png("user://selftest/rock_on_far.png")
	Display.set_rock_texture(saved)
	Display.set_scale(saved_scale)
	quit()
