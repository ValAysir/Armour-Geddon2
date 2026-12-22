extends SceneTree
## Test: the end of a game. Their rocket reaching 100 % on the management
## screens and ours (with the final mission done) in the 3D view both leave
## for the loader's card (read from the AG2 file); then a new game waits on
## OPS. Testers play on.

func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/ending_%s.png" % name)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	for r in [1, 2]:
		var c: Array = load("res://scripts/game_over.gd").card_text(r)
		print("card %d: at (%d, %d), %d bytes of text, %d centred lines" % [r, c[0], c[1], c[2].size(),
			Array(c[2]).count(0x0E)] if not c.is_empty() else "card %d: AG2 not found" % r)
	# Theirs on the screens.
	var s: Strategy = Game.strategy
	Game.screen = Game.SCREEN_OPS
	change_scene_to_file("res://strategy.tscn")
	for i in 4:
		await process_frame
	s.rocket_enemy = (100 << 16) - 1
	s._rocket_wait = 0
	var frames := 0
	while not (current_scene is Control and current_scene.get_script() == load("res://scripts/game_over.gd")) and frames < 400:
		await process_frame
		frames += 1
	print("their rocket: outcome %d, the card after %d frames: %s" % [s.outcome, frames, current_scene.name])
	await _shot("lose")
	var old := s
	var go: Node = current_scene
	go._next()  # after the card: the lose sequence
	for i in 30:
		await process_frame
	print("sequence: playing %s (branch %d), card text with the loading lines %s" % [go.extro != null,
		go.extro.outcome if go.extro != null else -1, go.card_text(2, true)[2].size() > go.card_text(2)[2].size()])
	await _shot("sequence")
	for b in [JOY_BUTTON_A, JOY_BUTTON_START]:  # the pad, through the real input path: only Start ends it
		var j := InputEventJoypadButton.new()
		j.button_index = b
		j.pressed = true
		Input.parse_input_event(j)
		for i in 5:
			await process_frame
		print("the pad's %s: sequence %s" % ["A" if b == JOY_BUTTON_A else "Start",
			"ended" if not is_instance_valid(go) or go.extro.aborted else "playing"])
		if not is_instance_valid(go):
			break
	for i in 60:
		await process_frame
		if current_scene != go:
			break
	print("after the card: %s, a new game %s, started %s, outcome %d" % [current_scene.name, Game.strategy != old,
		Game.started, Game.strategy.outcome])
	# Ours in the 3D view.
	Game.started = true
	s = Game.strategy
	s.items[1].stock = maxi(s.items[1].stock, 1)
	s.items[1].stock -= 1
	s.place_vehicle(s.slots[0], 1)
	s.launch(s.slots[0], 0)
	s.ride_up_all()  # off the lift
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.set_process(false)
	Game.combat.enemy.enabled = false
	s.completed_mask |= 1 << Strategy.MISSION_FINAL
	s.rocket_ours = 100 << 16
	s._rocket_wait = 0
	for i in 20:
		w._drive(0.1)
		if w.leaving:
			break
	for i in 4:
		await process_frame
	print("our rocket: outcome %d, left the 3D view %s, now %s" % [s.outcome, w.leaving if is_instance_valid(w) else true,
		current_scene.name])
	await _shot("win")
	current_scene._finish()
	for i in 4:
		await process_frame
	# Testers play on.
	s = Game.strategy
	Game.testers = true
	s.rocket_enemy = (100 << 16) - 1
	s._rocket_wait = 0
	for i in 100:
		s.world_pass()
	print("testers: their rocket at %d %%, outcome %d" % [s.rocket_enemy >> 16, s.outcome])
	Game.testers = false
	quit()
