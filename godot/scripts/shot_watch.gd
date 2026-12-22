extends SceneTree
## Test: the tower watch (0x136EC): ` on OPS in a game opens the 3D view on the
## current base's tower with nobody driven, "Tower View ..." at the top left;
## ` steps to the next standing tower, [ ] and the keypad turn the view, a
## fallen tower sends it back to OPS; F1 takes a vehicle that is up. Also the
## same key before a game does nothing.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/watch_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	change_scene_to_file("res://strategy.tscn")
	for i in 3:
		await process_frame
	var sc: Node = current_scene
	_key(sc, KEY_QUOTELEFT)
	for i in 3:
		await process_frame
	print("before a game: still on the screens %s" % (current_scene == sc))
	Game.started = true
	var s: Strategy = Game.strategy
	_key(sc, KEY_QUOTELEFT)
	for i in 4:
		await process_frame
	var w: Node = current_scene
	print("watch: %s, driving %s, base %d, player record idle %s" % [w.watching, w.driving, s.base,
		w.combat.player == w.combat.idle])
	for i in 10:
		w._watch_frame(0.1)
	var m: Strategy.Pod = s.base_marks[0]
	print("camera at %s, tower top %s" % [w.camera.position, Vector3(m.x, 0xE00, -m.z) * WorldMap.GODOT_SCALE])
	await _shot("alpha")
	_key(w, KEY_KP_2)
	for i in 30:
		w._watch_frame(0.1)
	print("keypad 2: look %d (0x400 behind)" % w.views.look)
	await _shot("alpha_behind")
	_key(w, KEY_QUOTELEFT)
	w._watch_frame(0.1)
	print("`: base %d" % s.base)
	await _shot("beta")
	s.bases[2].health = -1
	_key(w, KEY_QUOTELEFT)
	print("` with DELTA down: base %d" % s.base)
	s.slots[0].design = 1
	s.items[1].stock -= 1
	s.place_vehicle(s.slots[0], 1)
	s.launch(s.slots[0], 0)
	s.ride_up_all()
	_key(w, KEY_F1)
	print("F1: watching %s, driving %s, slot %d" % [w.watching, w.driving, w.slot])
	_key(w, KEY_ESCAPE)
	for i in 4:
		await process_frame
	sc = current_scene
	_key(sc, KEY_QUOTELEFT)
	for i in 4:
		await process_frame
	w = current_scene
	print("watch again: %s, base %d" % [w.watching, s.base])
	s.bases[0].health = -1
	w._watch_frame(0.1)
	for i in 4:
		await process_frame
	print("ALPHA falls: back on the screens %s, OPS %s" % [current_scene != w, current_scene.mode == current_scene.OPS])
	quit()
