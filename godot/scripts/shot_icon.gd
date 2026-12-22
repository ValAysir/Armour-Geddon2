extends SceneTree
## Test: the controller icon on CONFIG (0xE65E): each control mode's picture,
## and a click on it (0xE760) stepping the mode.

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	var scene: Node = load("res://strategy.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var WV = load("res://scripts/world_viewer.gd")
	print("start: page %d, control mode %d" % [scene.ops_page, WV.control])
	for k in 4:
		scene._redraw()
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("user://selftest/icon_%d.png" % WV.control)
		var h := {}
		for y in range(74, 90):
			for x in range(64, 96):
				h[scene.buf[y * 320 + x] & 15] = 1
		print("mode %d: colours %s" % [WV.control, h.keys()])
		scene.mouse = Vector2i(70, 80)
		scene._click()
	print("after four clicks: mode %d" % WV.control)
	quit()
