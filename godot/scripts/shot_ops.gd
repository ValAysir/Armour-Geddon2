extends SceneTree
## Test: the OPS screen: the start menu (CONFIG with presets and sliders),
## 1 PLAYER, the MAP, STATS and MESSAGES pages, and SURRENDER.

func _shot(scene: Node, name: String) -> void:
	scene._redraw()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/ops_%s.png" % name)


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
	print("start: mode %d page %d started %s" % [scene.mode, scene.ops_page, Game.started])
	_at(scene, Vector2i(200, 86))  # DIFFICULT
	_at(scene, Vector2i(165 + 80, 30))  # first slider to 80
	_at(scene, Vector2i(165 + 10, 41))  # second slider down to 10: held at the floor 60
	for i in 40:
		scene._redraw()
	print("difficulty %s floor %d" % [str(Game.difficulty), Game.difficulty_floor])
	await _shot(scene, "config")
	_at(scene, Vector2i(80, 102))  # 1 PLAYER
	print("1 PLAYER: started %s, page %d" % [Game.started, scene.ops_page])
	var s: Strategy = Game.strategy
	# Some events for the log and the stats.
	s.capture_site(s.mines[2].site)
	s.log_event(Strategy.LOG_DAY)
	var complex: WorldMap.Structure = Game.map.structures.filter(func(st): return st.mission == 16)[0]
	s.capture_complex(complex)
	s.slots[0].design = 1
	s.launch(s.slots[0], 0)
	s.rocket_enemy = 80 << 16
	scene.ops_spinning = true
	for i in 30:
		scene._process(0.02)
	await _shot(scene, "map")
	print("map cam ", scene.ops_map.cam, " look ", scene.ops_map.look, " pitch ", scene.ops_map.pitch)
	_at(scene, Vector2i(170, 21))  # STATS
	await _shot(scene, "stats")
	_at(scene, Vector2i(230, 21))  # MESSAGES
	print("log: %d entries" % s.log_entries.size())
	await _shot(scene, "messages")
	_at(scene, Vector2i(130, 21))  # CONFIG (in game: no presets)
	_at(scene, Vector2i(220, 102))  # SURRENDER
	await _shot(scene, "surrender")
	_at(scene, Vector2i(130, 114))  # YES
	print("after surrender: started %s, mode %d page %d, new strategy %s" % [
		Game.started, scene.mode, scene.ops_page, Game.strategy != s])
	_at(scene, Vector2i(75, 21))  # TACT? no game: CONFIG list has no TACT
	print("TACT before a game: mode %d" % scene.mode)
	quit()
