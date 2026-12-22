extends SceneTree
## Test helper: screenshots of the strategy hub to user://selftest/.

func _shot(scene: Node, name: String) -> void:
	scene._redraw()
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("user://selftest/strategy_%s.png" % name)


func _init() -> void:
	Game.ensure()
	Game.started = true
	var scene: Node = load("res://strategy.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var s: Strategy = scene.strategy
	scene.show_info = true
	await _shot(scene, "hub")
	# RESOURCE: reveal everything (as if missions were done), capture two mines
	# near our factory and link them.
	scene.mode = 0
	for st in scene.map.structures:
		st.known = st.known or st.cls in [4, 5, 20, 21]
	s.capture_site(s.mines[1].site)
	s.capture_site(s.mines[3].site)
	for m in [s.mines[0], s.mines[1]]:
		print("link mine %d: %s" % [m.index, s.link_mine(m, s.factories[0])])
	s.set_order(s.factories[0], 0, 6, 3)
	s.factories[2].site.dead = true
	await _shot(scene, "resource")
	# Drag in progress, too far.
	scene.drag = s.mines[3]
	scene.drag_far = true
	scene.mouse = Vector2i(150, 120)
	await _shot(scene, "drag")
	scene.drag = null
	scene.popup = s.mines[0]
	await _shot(scene, "mine_status")
	scene.popup = null
	scene.mode = 1
	scene.page = 0
	await _shot(scene, "missions")
	s.capture_complex(scene.map.structures.filter(func(st): return st.mission == 16)[0])
	scene.page = 1
	await _shot(scene, "missions2")
	quit()
