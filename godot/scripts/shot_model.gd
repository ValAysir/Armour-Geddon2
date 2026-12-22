extends SceneTree
## Port (the modern look): the higher-detail stand-in models (ModernModels)
## beside the originals. A vehicle of `design` (argument, default 6: the
## fighter) on the ground near base ALPHA, seen from round about, original
## then modern. Screenshots: model_<design>_<angle>_{off,on}.png.

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var was: bool = Display.lit
	var args := OS.get_cmdline_user_args()
	var design := int(args[0]) if args.size() > 0 and args[0].is_valid_int() else 6
	var only_off := args.has("off")  # the original only: quick, nothing modern compiled
	var only_on := args.has("on")  # the modern model only, close up (a software renderer is slow to compile it)
	var scale_was: int = Display.scale_index
	Display.set_scale(1)  # 640 x 400: quicker on a software renderer
	Game.ensure()
	Game.started = true
	Game.strategy.hour = 10
	Game.strategy.minute = 30
	Game.strategy._set_daylight()
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.strategy = Game.strategy
	var x := 1756823
	var z := -2400325 + 8000
	if design >= 5:
		w._new_plane(design, x, z, 0x100)
	else:
		w._new_vehicle(design, x, z, 0x100)
	w.combat.enemy.enabled = false
	await _frames(3)
	w.views.select(Views.EXTERNAL_2)
	w.views.zoom(KEY_I)
	var angles := {"front": 0x000, "front_left": 0x100, "side": 0x200, "back_left": 0x300, "back": 0x400}
	if only_on:
		Display.set_lit(true)
		for k in (0 if design == 8 else 4):  # the airship: further out, it is three times as long
			w.views.zoom(KEY_I)
		if design == 8:
			w.views.zoom(KEY_O)
			for k in 3:
				w.views.zoom(KEY_U)  # and a little higher
		var names := ["back_left", "back"] if args.has("rear") else ["front_left", "side", "back_left", "back"]
		for name in names:  # (rear: only the views from behind)
			w.views.direction(angles[name], true, w._heading())
			await _frames(5)
			root.get_texture().get_image().save_png("user://selftest/model_%d_close_%s_on.png" % [design, name])
		Display.set_lit(was)
		Display.set_scale(scale_was)
		Display._save()
		print("model shots done")
		quit()
		return
	for name in angles:
		w.views.direction(angles[name], true, w._heading())
		for on in ([false] if only_off else [false, true]):
			Display.set_lit(on)
			await _frames(5)
			root.get_texture().get_image().save_png("user://selftest/model_%d_%s_%s.png" % [design, name, "on" if on else "off"])
	if only_off:
		for k in 3:
			w.views.zoom(KEY_I)
		for name in ["front_left", "back_left", "side", "back"]:
			w.views.direction(angles[name], true, w._heading())
			await _frames(5)
			root.get_texture().get_image().save_png("user://selftest/model_%d_close_%s_off.png" % [design, name])
		Display.set_lit(was)
		Display.set_scale(scale_was)
		Display._save()
		print("model shots done")
		quit()
		return
	# Close up, modern only.
	Display.set_lit(true)
	for k in 3:
		w.views.zoom(KEY_I)
	for name in ["front_left", "back_left", "side"]:
		w.views.direction(angles[name], true, w._heading())
		await _frames(5)
		root.get_texture().get_image().save_png("user://selftest/model_%d_close_%s.png" % [design, name])
	# From behind and above, a little further out: the booster's exhaust, the window in the deck.
	w.views.zoom(KEY_O)
	w.views.zoom(KEY_O)
	for i in 3:
		w.views.zoom(KEY_J)
	for name in {"rear_high": 0x4C0, "front_high": 0x0C0, "front_quarter": 0x160}:
		w.views.direction({"rear_high": 0x4C0, "front_high": 0x0C0, "front_quarter": 0x160}[name], true, w._heading())
		await _frames(5)
		root.get_texture().get_image().save_png("user://selftest/model_%d_close_%s.png" % [design, name])
	# In the hangar (its windows' lamp), on a slot holding it.
	if design >= 5 or design < 5:
		var st: Strategy = Game.strategy
		st.items[design].stock += 1
		st.place_vehicle(st.slots[2], design)
		Game.hangar_slot = 2
		Game.screen = Game.SCREEN_HANGAR
		w.queue_free()
		change_scene_to_file("res://strategy.tscn")
		await _frames(8)
		root.get_texture().get_image().save_png("user://selftest/model_%d_hangar.png" % design)
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	print("model shots done")
	quit()
