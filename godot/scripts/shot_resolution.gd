extends SceneTree
## Test (port only): the 3D views drawn at Display's resolutions. The full
## screen's and the cockpit window's render targets follow the setting (1x
## the original 320 x 200, 4x 1280 x 800), with the horizon drawn at the same
## size and the fill patterns kept at an original pixel (pixel_scale).
## Screenshots: resolution_1x.png, resolution_4x.png, resolution_4x_cockpit.png.

func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_vehicle(4, 1756823, -2400325 + 8000, 0)
	w.combat.enemy.enabled = false
	w.views.kind = Views.EXTERNAL_1
	var saved := Display.scale_index
	for case in [[0, "1x", Vector2i(320, 200), Vector2i(320, 109)], [3, "4x", Vector2i(1280, 800), Vector2i(1280, 436)]]:
		Display.set_scale(case[0])
		await _frames(4)
		var ok: bool = w.main_vp.size == case[2] and w.window_vp.size == case[3] \
			and w.horizon.width == case[2].x and w.horizon.height == case[2].y \
			and is_equal_approx(Display.factor(), float(case[2].x) / 320.0)
		print("%s: full screen %s, cockpit window %s, horizon %dx%d, pixel scale %s %s" % [case[1], w.main_vp.size,
			w.window_vp.size, w.horizon.width, w.horizon.height, Display.factor(), "ok" if ok else "FAIL"])
		root.get_texture().get_image().save_png("user://selftest/resolution_%s.png" % case[1])
	w.views.kind = Views.COCKPIT
	await _frames(4)
	root.get_texture().get_image().save_png("user://selftest/resolution_4x_cockpit.png")
	Display.set_scale(saved)
	quit()
