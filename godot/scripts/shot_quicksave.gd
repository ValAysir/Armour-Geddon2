extends SceneTree
## Test (port only): the quick save. Ctrl+S / Ctrl+L and the pad's L1 menu,
## in the 3D view and on the screens: a save, a load that asks first (a
## second Ctrl+L, or YES on the pad), back in the vehicle that was driven.

var w: Node
var a: Strategy.VehicleSlot
var fails := 0


func _log(t: String) -> void:
	var f := FileAccess.open("user://selftest/quick.log", FileAccess.READ_WRITE if FileAccess.file_exists("user://selftest/quick.log") else FileAccess.WRITE)
	f.seek_end()
	f.store_line("[%d] %s" % [Time.get_ticks_msec(), t])
	f.close()


func _check(what: String, good: bool) -> void:
	print("%s %s" % [what, "ok" if good else "FAIL"])
	_log(what + (" ok" if good else " FAIL"))
	print("[%d ms] %s %s" % [Time.get_ticks_msec(), what, "ok" if good else "FAIL"])
	if not good:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(k: Key, ctrl := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.ctrl_pressed = ctrl
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame


func _btn(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)


## L1 held, item k chosen, A; L1 is still held afterwards unless `release`.
func _l1_pick(k: int, release := true) -> void:
	if not current_scene._radial_open():
		_btn(JOY_BUTTON_LEFT_SHOULDER, true)
		await _frames(2)
	current_scene.radial.chosen = k
	_btn(JOY_BUTTON_A, true)
	await _frames(2)
	_btn(JOY_BUTTON_A, false)
	await _frames(1)
	if release:
		_btn(JOY_BUTTON_LEFT_SHOULDER, false)
		await _frames(2)


func _new_scene() -> Node:
	for i in 20:
		await process_frame
	return current_scene


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	print("quick save test")
	if FileAccess.file_exists(Game.QUICK_FILE):
		DirAccess.remove_absolute(Game.QUICK_FILE)
	var scale_was: int = Display.scale_index
	Display.set_scale(1)  # 640 x 400: quicker on a software renderer
	_log("step: " + 'Game.ensure()')
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	a = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	s.launch(a, 0)
	s.ride_up_all()
	Game.launch_slot = 0
	_log("step: " + 'change_scene_to_file("res://world_viewer.tscn")')
	change_scene_to_file("res://world_viewer.tscn")
	await _frames(4)
	w = current_scene
	w.combat.enemy.enabled = false
	print("[%d ms] in the 3D view" % Time.get_ticks_msec())

	# --- The 3D view: keys ---
	await _key(KEY_L, true)
	_check("3D: Ctrl+L with no quick save: %s" % w.port_note, w.port_note == "NO QUICK SAVE")
	await _key(KEY_S, true)
	_check("3D: Ctrl+S saves (%s, file %s)" % [w.port_note, Game.quick_exists()],
		w.port_note == "QUICK SAVED" and Game.quick_exists())
	var x0: int = w.vehicle.x
	var z0: int = w.vehicle.z
	w.vehicle.x += 40000
	var scene0 := current_scene
	await _key(KEY_L, true)
	await _frames(3)
	_check("3D: one Ctrl+L only asks (%s), nothing loaded" % w.port_note,
		w.port_note == "CTRL+L AGAIN TO LOAD" and current_scene == scene0 and w.vehicle.x == x0 + 40000)
	await _key(KEY_L, true)
	w = await _new_scene()
	_check("3D: a second Ctrl+L loads: a new 3D view (%s) in slot %d" % [w != scene0, w.slot],
		w != scene0 and w.slot == 0 and w.driving)
	_check("3D: the vehicle where it was saved (%d,%d against %d,%d)" % [w.vehicle.x, w.vehicle.z, x0, z0],
		w.vehicle.x == x0 and w.vehicle.z == z0)
	w.combat.enemy.enabled = false

	# --- The 3D view: the pad's L1 menu ---
	_btn(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	_check("3D: L1 opens the control menu with QUICK SAVE and QUICK LOAD (%s)" % [w.radial.items],
		w._radial_open() and w.radial.items.slice(4, 6) == ["QUICK SAVE", "QUICK LOAD"])
	var lit: bool = Display.lit
	await _l1_pick(6)
	await _frames(4)
	_check("3D: L1, LOOK, A: %s -> %s" % [lit, Display.lit], Display.lit != lit and w._lit_built == Display.lit)
	await _l1_pick(6)
	_check("3D: and back; it offers the %s look" % ("original" if lit else "modern"), Display.lit == lit
		and w.control_items(true)[6] == "LOOK: " + ("ORIGINAL" if lit else "MODERN"))
	var names: bool = Display.names
	await _l1_pick(7)
	_check("3D: L1, NAMES, A: %s -> %s" % [names, Display.names], Display.names != names
		and w.control_items(true)[7] == "NAMES: " + ("OFF" if Display.names else "ON"))
	await _l1_pick(7)
	await _l1_pick(4)
	_check("3D: L1, QUICK SAVE, A: saved (%s)" % w.port_note, w.port_note == "QUICK SAVED")
	w.vehicle.x += 30000
	var x1: int = w.vehicle.x
	scene0 = current_scene
	await _l1_pick(5, false)
	_check("3D: L1, QUICK LOAD, A: asks YES / NO (%s %s)" % [w.radial.title, w.radial.items],
		w._radial_open() and w.radial.title == "QUICK LOAD?" and w.radial.items == ["YES", "NO"])
	await _l1_pick(1)
	await _frames(3)
	_check("3D: NO: nothing loaded, menu closed", current_scene == scene0 and w.vehicle.x == x1 and not w._radial_open())
	await _l1_pick(5, false)
	_btn(JOY_BUTTON_LEFT_SHOULDER, false)
	await _frames(2)
	_check("3D: letting L1 go at the question cancels", current_scene == scene0 and not w._radial_open())
	await _l1_pick(5, false)
	await _l1_pick(0)
	w = await _new_scene()
	_check("3D: YES loads: back in slot %d at %d (saved at %d)" % [w.slot, w.vehicle.x, x0],
		w != scene0 and w.slot == 0 and w.vehicle.x == x0)

	# --- The screens ---
	w._to_screens(Game.SCREEN_OPS)
	var sc = await _new_scene()
	_btn(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	_check("screens: L1 opens the quick save menu (%s)" % [sc.radial.items],
		sc._radial_open() and sc.radial.items == ["QUICK SAVE", "QUICK LOAD"])
	await _l1_pick(0)
	_check("screens: L1, QUICK SAVE, A: %s" % sc.strategy.messages[-1], sc.strategy.messages[-1] == "QUICK SAVED")
	var day0: int = Game.strategy.minute
	Game.strategy.minute = (day0 + 7) % 60
	await _key(KEY_L, true)
	_check("screens: one Ctrl+L only asks (%s)" % sc.strategy.messages[-1],
		sc.strategy.messages[-1] == "CTRL+L AGAIN TO QUICK LOAD" and Game.strategy.minute == (day0 + 7) % 60)
	await _key(KEY_L, true)
	await _frames(2)
	_check("screens: a second Ctrl+L loads, on the screens (%s, minute %d against %d)"
		% [sc.strategy.messages[-1], Game.strategy.minute, day0],
		sc.strategy.messages[-1] == "QUICK LOADED" and Game.strategy.minute == day0 and current_scene == sc)
	await _key(KEY_S, true)
	_check("screens: Ctrl+S saves (%s), the save panel shut" % sc.strategy.messages[-1],
		sc.strategy.messages[-1] == "QUICK SAVED" and sc.save_mode == 0)
	await _key(KEY_S)
	_check("screens: plain S still opens the save panel (%d)" % sc.save_mode, sc.save_mode == 1)
	await _key(KEY_ESCAPE)
	# A save made in the 3D view, loaded from the screens: into the vehicle.
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	w = await _new_scene()
	await _key(KEY_S, true)
	w._to_screens(Game.SCREEN_OPS)
	sc = await _new_scene()
	await _l1_pick(1, false)
	_check("screens: L1, QUICK LOAD, A asks (%s)" % sc.radial.title, sc._radial_open() and sc.radial.title == "QUICK LOAD?")
	await _l1_pick(0)
	w = await _new_scene()
	_check("screens: YES on a save made driving: into its vehicle (slot %s)" % [w.get("slot")],
		w.get("slot") == 0 and w.get("driving") == true)
	Display.set_scale(scale_was)
	Display._save()
	print("quick save: %s" % ("all ok" if fails == 0 else "%d FAILED" % fails))
	quit()
