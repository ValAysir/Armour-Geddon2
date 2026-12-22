extends SceneTree
## Test: the option keys in the 3D view: H (HUD colour), C (control mode),
## F7 (clouds), F8 (view level: draw distances and cells), F9 (time factor), F10 (detail)
## (resolution); then the pods on the tactical map.

func _key(target: Object, k: int, mods := "") -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	e.shift_pressed = mods.contains("s")
	target._unhandled_input(e)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/options_%s.png" % name)


func _clouds(w: Node) -> int:
	var n := 0
	for c in w.cloud_holder.get_children():
		if not c.is_queued_for_deletion():
			n += c.multimesh.instance_count
	return n


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	s.launch(a, 0)
	s.ride_up_all()  # off the lift
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	w.set_process(false)
	w._drive(0.1)
	# H: the HUD colour.
	var hs := []
	for i in 3:
		_key(w, KEY_H, "s")
		hs.append("%x" % w.hud)
	for i in 12:
		_key(w, KEY_H, "s")
	hs.append("%x" % w.hud)
	for i in 12:
		_key(w, KEY_H)
	hs.append("%x" % w.hud)
	print("Shift+H x3, Shift+H x12, H x12: %s; sight colour %s" % [str(hs), w.cockpit.hud_colour])
	_key(w, KEY_H, "s")
	_key(w, KEY_H, "s")
	_key(w, KEY_H, "s")
	w._drive(0.1)
	await _shot("hud_dim")
	for i in 3:
		_key(w, KEY_H)
	# C: control modes.
	var cs := []
	_key(w, KEY_C, "s")
	cs.append("%d" % w.control)
	for i in 4:
		_key(w, KEY_C)
		cs.append("%d %s" % [w.control, w.cockpit.message_text(0)])
	print("Shift+C, then C x4: %s" % str(cs))
	# F7: clouds.
	var cl := ["%d: %d" % [w.cloud_level, _clouds(w)]]
	for i in 5:
		_key(w, KEY_F7)
		cl.append("%d: %d" % [w.cloud_level, _clouds(w)])
	_key(w, KEY_F7, "s")
	cl.append("%d: %d" % [w.cloud_level, _clouds(w)])
	print("F7 x5 then Shift+F7 (level: clouds): %s" % str(cl))
	w.views.select(Views.EXTERNAL_3)
	w._drive(0.1)
	await _shot("clouds")
	w.views.select(Views.COCKPIT)
	# F8: the view level.
	var vl := []
	for k in [KEY_F8, KEY_F8, KEY_F8]:
		_key(w, k, "s")
		vl.append("%d %s" % [w.view_level, w.cockpit.message_text(0)])
	for i in 10:
		_key(w, KEY_F8)
	vl.append("%d %s" % [w.view_level, w.cockpit.message_text(0)])
	var sample: MultiMeshInstance3D = null
	for n in w.holder.get_children():
		if n is MultiMeshInstance3D and n.multimesh.instance_count > 20:
			sample = n
			break
	var far8: float = sample.material_override.get_shader_parameter("draw_limit")
	for i in 8:
		_key(w, KEY_F8, "s")
	var far0: float = sample.material_override.get_shader_parameter("draw_limit")
	print("Shift+F8 x3, F8 x10: %s; a shape's draw distance at level 8 %.0f, at level 0 %.0f (Godot units)" % [
		str(vl), far8, far0])
	w._drive(0.1)
	await _shot("view_level_0")
	for i in 2:
		_key(w, KEY_F8)
	# F9: time factor.
	var tf := []
	for i in 4:
		_key(w, KEY_F9)
		tf.append("%d %s" % [w.clock.passes, w.cockpit.message_text(0)])
	for i in 4:
		_key(w, KEY_F9, "s")
	tf.append("%d" % w.clock.passes)
	print("F9 x4, Shift+F9 x4: %s" % str(tf))
	_key(w, KEY_F9)
	var m0: int = s.minute + s.hour * 60
	var b0: int = s._blank
	w.clock.reset()
	print("time factor 2: game frames for 0.1 s: %d" % w.clock.advance(0.1))
	_key(w, KEY_F9, "s")
	# F10: the detail of the models (the shape table from 0x50806 / 0x50B70).
	w.views.select(Views.EXTERNAL_3)
	w._drive(0.1)
	await _shot("high_detail")
	_key(w, KEY_F10)
	var swapped: int = w.map._draw_map.size()
	var faces_hi := 0
	var faces_lo := 0
	for hi in w.map._draw_map:
		faces_hi += w.shapes[hi].faces.size()
		faces_lo += w.shapes[w.map._draw_map[hi]].faces.size()
	print("F10: low %s, '%s', %d shapes swapped, %d faces for %d" % [w.low_res, w.cockpit.message_text(0),
		swapped, faces_lo, faces_hi])
	w._drive(0.1)
	await _shot("low_res")
	_key(w, KEY_F10)
	print("F10 again: low %s, '%s', %d shapes swapped (the day / night forms only)" % [w.low_res,
		w.cockpit.message_text(0), w.map._draw_map.size()])
	w.views.select(Views.COCKPIT)
	# The pods on the tactical map.
	s.drop_fuel_pod(a.x + 0x200000, -3000, a.z + 0x100000, 500000)
	Game.screen = Game.SCREEN_TACT
	change_scene_to_file("res://strategy.tscn")
	for i in 6:
		await process_frame
	await _shot("tactical_pods")
	print("pods out: teleport %d, fuel %d" % [s.pods.filter(func(q): return q.state >= 0).size(),
		s.fuel_pods.filter(func(q): return q.state >= 0).size()])
	quit()
