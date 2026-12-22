extends SceneTree
## Test helper: the manufacture, R&D and save screens (screenshots to
## user://selftest/), and a save / load round trip.

func _shot(scene: Node, name: String) -> void:
	scene._redraw()
	await process_frame
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("user://selftest/screen_%s.png" % name)


func _init() -> void:
	Game.ensure()
	Game.started = true
	var scene: Node = load("res://strategy.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var s: Strategy = scene.strategy
	# Manufacture: our factory with mine 0 linked, ordering fighters.
	s.link_mine(s.mines[0], s.factories[0])
	s.set_order(s.factories[0], 0, 6, 3)
	s.set_order(s.factories[0], 1, 11, 12)
	for i in 400:
		s.world_pass()
	scene.factory = s.factories[0]
	scene.mode = 2
	scene.item = 6
	await _shot(scene, "manufacture")
	# Clicks: next item twice, put it in slot 3, raise its count.
	for p in [Vector2i(280, 98), Vector2i(280, 98)]:
		scene.mouse = p
		scene._click()
		scene.held = Callable()
	scene.mouse = Vector2i(20, 140)
	scene._click()
	scene.mouse = Vector2i(115, 140)
	scene._click()
	scene.held = Callable()
	print("manufacture clicks: item %d, queue %s" % [scene.item, str(s.factories[0].queue)])
	scene.item = 18  # fuel pod: not developed
	await _shot(scene, "manufacture2")
	# R&D: light tank with scientists.
	scene.mode = 3
	scene.item = 1
	for i in 7:
		scene.mouse = Vector2i(260, 60)
		scene._click()
		scene.held = Callable()
	print("R&D: light tank scientists %d, pool %d, percent %d" % [
		s.items[1].scientists, s.scientists, s.research_percent(s.items[1])])
	for i in 2000:
		s.world_pass()
	await _shot(scene, "research")
	scene.item = 19
	await _shot(scene, "research2")
	# Save, change things, load back.
	scene.mode = 0
	scene.save_mode = 1
	scene._save_open()
	scene.save_slot = 3
	scene.save_name = "TEST GAME   "
	await _shot(scene, "save")
	scene._save_do()
	var stock := s.items[6].stock
	var day := s.clock_text()
	for i in 3000:
		s.world_pass()
	s.items[6].stock += 5
	scene.save_mode = 2
	scene._save_open()
	scene.save_slot = 3
	scene._save_do()
	var s2: Strategy = scene.strategy
	print("save/load: names %s; fighters %d -> %d (saved %d); queue %s; scientists on light tank %d; clock %s; message %s" % [
		str(Strategy.slot_names()), stock + 5, s2.items[6].stock, stock, str(s2.factories[0].queue),
		s2.items[1].scientists, s2.clock_text(), s2.messages[-1] if s2.messages.size() > 0 else ""])
	quit()
