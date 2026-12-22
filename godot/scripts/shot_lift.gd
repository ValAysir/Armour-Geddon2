extends SceneTree
## Test (port only): the lifts. A tank standing on base ALPHA's lift (it must
## stand clear of the platform, not sunk into it), then the lift held part way
## down with the tank beside the mouth (the platform and the shaft show only
## through the mouth, nothing through the ground round it). Original look,
## then the modern one (the shaft, the platform and the mouth's frame,
## models/lift.gd). Screenshots: lift_<up|down>_{off,on}.png. Arguments: off
## or on for one look only, downonly for the lift down only (a software
## renderer is slow with the modern one).

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var args := OS.get_cmdline_user_args()
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	Display.set_scale(1)
	Display.set_lit(false)
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	s.hour = 10
	s.minute = 30
	s._set_daylight()
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.strategy = s
	var lift := 0  # base ALPHA's: the map has it at 1756823, -2400325 (Godot axes: the game's z the other way)
	var lx := 1756823
	var lz := 2400325
	w._new_vehicle(1, lx, lz, 0x100)
	w.combat.enemy.enabled = false
	w.views.select(Views.EXTERNAL_2)
	w.views.zoom(KEY_O)
	for i in 3:
		w.views.zoom(KEY_U)
	for on in ([false] if args.has("off") else ([true] if args.has("on") else [false, true])):
		Display.set_lit(on)
		var tag := "on" if on else "off"
		# Up, the tank on it.
		if not args.has("downonly"):
			w.vehicle.x = lx
			w.vehicle.z = lz
			s.lift_states[lift].y = 0
			await _frames(4)
			root.get_texture().get_image().save_png("user://selftest/lift_up_%s.png" % tag)
		# Down part way, the tank at the mouth's edge facing it (the camera behind it, looking in).
		var tx := lx
		var tz := lz + 2600
		w.vehicle.x = tx
		w.vehicle.z = tz
		w.vehicle.heading = (int(round(atan2(-(lx - tx), (lz - tz)) / (TAU / 2048.0)))) & 0x7FF
		for i in 4:
			s.lift_states[lift].y = 800
			await process_frame
		root.get_texture().get_image().save_png("user://selftest/lift_down_%s.png" % tag)
		s.lift_states[lift].y = 0
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	print("lift shots done")
	quit()
