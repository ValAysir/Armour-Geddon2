extends SceneTree
## Every radial menu with its icons, over the 3D view: pictures in
## user://selftest/radial_*.png, and that every item has an icon of its own.

var bad := 0


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	bad += 0 if ok else 1


func _init() -> void:
	await process_frame
	Game.ensure()
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var s: Strategy = Game.strategy
	var back := ColorRect.new()  # a bright ground: the hardest to read against
	back.color = Color(0.72, 0.6, 0.42)
	back.size = Vector2(320, 200)
	root.add_child(back)
	var m := RadialMenu.new()
	root.add_child(m)
	var w = load("res://scripts/world_viewer.gd")
	var sc = load("res://scripts/strategy_screen.gd")
	for on in [true, false]:
		m.open("CONTROL", w.control_items(on), w.control_icons(on))
		await _shot(m, "control_%s" % ("running" if on else "stopped"), 1 if on else 5)
		Display.lit = not Display.lit  # (the other look's icon)
	m.open("CONTROL", w.control_items(true), w.control_icons(true))
	await _shot(m, "control_open", -1)
	m.open("SAVE", sc.QUICK_ITEMS, sc.QUICK_ICONS)
	await _shot(m, "save", 1)
	m.open("QUICK LOAD?", sc.YES_NO, sc.YES_NO_ICONS)
	await _shot(m, "confirm", 0)
	for first in [0, 3]:  # designs 0-5, then 3-8
		for k in s.slots.size():
			s.slots[k].design = first + k
			s.slots[k].deployed = k % 3 != 2
		m.open_vehicles(s)
		_check("vehicle names: %s" % ", ".join(m.items), m.items.size() == s.slots.size())
		await _shot(m, "vehicles_%d" % first, 1 if first == 0 else 2)
	s.slots[4].design = -1
	s.slots[5].design = -1
	m.open_vehicles(s)
	await _shot(m, "vehicles_empty", 5)
	print("radial: %d failed" % bad)
	quit()


func _shot(m: RadialMenu, name: String, k: int) -> void:
	if k >= 0:
		var a := TAU * k / m.items.size()
		m.pick(Vector2(sin(a), -cos(a)))
	var each := m.icons.size() == m.items.size()
	for i in m.icons:
		each = each and i in RadialMenu.ICONS
	_check("%s: an icon for each of %d items, item %d picked" % [name, m.items.size(), m.chosen], each and m.chosen == k)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("user://selftest/radial_%s.png" % name)
